-- What goes into the report (ingame/report.lua) against a pretend game: a marked moment, the looks after it, the part of the game they
-- are in, and what happens when something cannot be read. Run it from the repository.
local bad, good = 0, 0
local function check(what, ok, more)
    if ok then good = good + 1 print("OK   " .. what) else bad = bad + 1 print("FAIL " .. what .. (more and "  -> " .. tostring(more) or "")) end
end

---------------------------------------------------------------- the pretend game
local lines = {}
log = { info = function(s) lines[#lines + 1] = s end }
local function said(s) for i, l in ipairs(lines) do if l:find(s, 1, true) then return i end end return nil end
local function count(s) local n = 0 for _, l in ipairs(lines) do if l:find(s, 1, true) then n = n + 1 end end return n end
local missing, last = {}, 0x1000
local function thing(ty, m)
    last = last + 0x100
    local o, a = { m = m or {}, alive = true }, last
    function o:call(n, ...)
        local k = self.m[n:match("^[%w_]+")]
        if k == nil then missing[#missing + 1] = ty .. ":" .. n return nil end
        if type(k) == "function" then return k(self, ...) end
        return k
    end
    function o:get_address() return a end
    function o:get_type_definition() return { get_full_name = function() return ty end } end
    return o
end
local ENUMS = {
    ["offline.ScenarioDefine.ScenarioNo"] = { INVALID = 0, S02_0600 = 206, S04_0100 = 401 },
    ["offline.gamemastering.MainFlowManager.Difficulty"] = { NORMAL = 1, HARD = 2 },
    ["offline.gamemastering.Location.ID"] = { DownTown = 3, Hospital = 5 },
    ["offline.gamemastering.Map.ID"] = { st03_101_0 = 31, st05_201_0 = 52 },
}
local read = 0
sdk = { find_type_definition = function(n)
    read = read + 1
    if not ENUMS[n] then return nil end
    return { get_fields = function()
        local out = { { is_static = function() return false end, get_data = function() error("not static") end, get_name = function() return "value__" end } }
        for k, v in pairs(ENUMS[n]) do out[#out + 1] = { is_static = function() return true end, get_data = function() return v end, get_name = function() return k end } end
        return out
    end }
end }
__stats = function() return 111, 0, 2300, 0.61, 4.4 end
__session = { told = function() return "aim 100, auto false" end }

local C, H, W
local function body(x, y, z, w)
    local tr = thing("Transform", { get_Position = { x = x, y = y, z = z }, get_Rotation = { x = 0, y = w or 0, z = 0, w = math.sqrt(1 - (w or 0) ^ 2) } })
    return thing("GameObject", { get_Transform = tr })
end
local function person(ty, x, o)
    local p = { get_SurvivorType = ty, get_GameObject = body(x, 1.5, -3.25, ty == 0 and math.sqrt(0.5) or 0), get_HitPointController = thing("HitPoint", { get_CurrentHitPoint = 900, get_DefaultHitPoint = 1200 }), get_EquipWeaponType = ty == 0 and 21 or 1,
        get_IsHold = ty == 0, get_IsJack = false, get_IsEvent = false, get_isStarted = true, get_Motion = thing("Motion"), get_StayArea = W.area }
    for k, v in pairs(o or {}) do p[k] = v end
    return thing("PlayerCondition", p)
end
local function enemy(what, x, hp, live)
    return thing("EnemyController", { get_GameObject = body(x, 1.5, -3.25), get_Think = thing("offline.enemy.em0000." .. what .. "Think"), get_HitPoint = thing("HitPoint", { get_CurrentHitPoint = hp }), get_IsLive = live ~= false })
end
local singles
local function world(n)                                 -- n: how many enemies
    lines, missing = {}, {}
    W = {}
    W.area = thing("StayArea", { get_StayLocationID = function() return W.location or 3 end, get_StaySceneMapID = function() return W.map or 31 end })
    W.scenario = 206
    singles = {
        ["gamemastering.ScenarioSequenceManager"] = thing("ScenarioSequenceManager", { get_CurrentScenarioNo = function() return W.scenario end }),
        ["gamemastering.MainFlowManager"] = thing("MainFlowManager", { get_CurrentDifficulty = 2 }),
        ["EnemyManager"] = thing("EnemyManager", { get_ActiveEnemyList = function() return W.enemies end }),
    }
    W.enemies = {}
    for i = 1, n or 0 do W.enemies[i] = enemy("Em0000", 12 + i, 100 * i) end
    C = { n = 1000, p1 = person(2, 10), p2 = person(0, 12), who = "playable", real = true, view = {}, life = { now = 700, full = 1200 }, session = { stage = "in" }, eye = { kind = 3 }, pads_s = "8/1 8/2", pad_id = "8/2",
        bag = { mag = { [21] = 30, [3] = 12 }, size = { [21] = 32, [3] = 15 }, left = { [32] = 64, [33] = 0 }, heal = { {}, {} }, open = false },
        layers = function(m) return "layer 0: pl0000_es_0100, bank 1" end }
    W.gun = { ty = 21, list = { { w = 21 }, { w = 3 } } }
    local cam = function(x) return thing("Camera", { get_GameObject = body(x, 2, 0), get_FOV = 79.4 }) end
    W.cams = { cam(9), cam(11) }
    H = { single = function(k) return singles[k] end, obj = function(o) return type(o) == "table" and o or nil end, each = function(l, f) for _, x in ipairs(l or {}) do if f(x) then return end end end,
        addr = function(o) return o and o:get_address() or 0 end, alive = function(o) return o ~= nil and o.alive end, names = { [0] = "Carlos", [2] = "Jill" }, gun = function() return W.gun end, cameras = function() return W.cams[1], W.cams[2] end,
        after = function(e) return e == W.enemies[1] and 2 or 1 end, errors = { ["aim: something"] = 3 } }
    dofile("ingame/report.lua")
    return __report(C, H)
end
local function frames(R, n) for _ = 1, n do C.n = C.n + 1 R.step() end end

---------------------------------------------------------------- a marked moment
local R = world(2)
check("it is where the menu looks for it", C.report == R and R.n == 0)
check("the first one has number 1", R.mark(2) == 1 and R.n == 1)
check("who asked, when and in which part of the game", said("[mark 1] ================ marked by player 2, frame 1000, part S02_0600 of the story, difficulty HARD") == 1, lines[1])
check("player 1", said("[mark 1] player 1: Jill at 10.00 1.50 -3.25 turned 0, in DownTown/st03_101_0, health 900 of 1200, weapon 1, aims no, grabbed no, in a scene no, started yes") ~= nil, lines[2])
check("player 2, with the health the mod counts for them", said("player 2: Carlos at 12.00 1.50 -3.25 turned 90, in DownTown/st03_101_0, health 900 of 1200 (theirs 700 of 1200), weapon 21, aims yes") ~= nil, lines[4])
check("what both are doing", count("moves: layer 0: pl0000_es_0100, bank 1") == 2)
check("player 2's weapons and what they carry", said("player 2's weapons: in hand 21 with 30 of 32; 3 with 12 of 15; carries 32 x64; healing items 2; reloading no") ~= nil)
check("the screen", said("screen: split yes, player 2 in as playable (the playable one), a menu of the game no, their inventory no, down no; camera 1 at 9.00 2.00 0.00 zoom 79.4, camera 2 at 11.00 2.00 0.00 zoom 79.4, setting 3") ~= nil)
check("the enemies, with the distance to each one", said("enemies: 2 in all; Em0000Think 3.0/1.0 m, health 100, after 2, live yes; Em0000Think 4.0/2.0 m, health 200, after 1, live yes") ~= nil)
check("the controllers", said("controllers: 8/1 8/2, player 2's 8/2") ~= nil)
check("the options", said("options: aim 100, auto false") ~= nil)
check("how the mod is doing", said("the mod: co-op 0.61 ms (max 4.4), hooks 111, waits 0, memory 2300 KB, errors so far 3, one of them aim: something") ~= nil)
check("every name exists", #missing == 0, table.concat(missing, " "))
frames(R, 59) check("the looks that follow wait a second", count("later") == 0)
frames(R, 1) check("the first one", count("later") == 4 and said("[mark 1] later, player 1: Jill at") and said("[mark 1] later, player 2 moves: "))
frames(R, 60 * 4) check("five in all", count("later, player 2: Carlos") == 5 and said("[mark 1] ================ end") ~= nil)
local now = count("[mark") frames(R, 400) check("and no more", count("[mark") == now)
C.n = 5000 check("the next one has number 2", R.mark(1) == 2 and said("[mark 2] ================ marked by player 1, frame 5000") ~= nil)
frames(R, 100) R.mark(1) frames(R, 400) check("one on top of another: only the last goes on", count("[mark 2] later, player 1: ") == 1 and count("[mark 3] later, player 1: ") == 5)

---------------------------------------------------------------- when something is missing
R = world(0) C.p2, C.view, C.life, C.session.stage = nil, nil, nil, "out" W.cams = { W.cams[1] }
R.mark(1)
check("alone", said("player 2: not in the game") ~= nil and said("split no, player 2 out") ~= nil and said("camera 2 missing") ~= nil and count("player 2 moves") == 0)
check("without enemies", said("enemies: 0 in all; none") ~= nil)
frames(R, 60) check("nor breaks what follows", said("later, player 1: Jill") ~= nil and said("later, player 2: not in the game") ~= nil)
R = world(2) C.p2.m.get_GameObject = function() error("it is gone") end H.errors, W.gun = nil, nil C.bag, C.eye = nil, nil
R.mark(1)
check("if one part fails, it says so and the others are there", said("player 2: could not be read: ") ~= nil and said("it is gone") ~= nil and said("enemies: could not be read") ~= nil and said("controllers: ") ~= nil and said("player 2's weapons: none; carries nothing; healing items 0") ~= nil)
check("and it ends the same way", said("the mod: co-op") ~= nil and said("errors so far 0") ~= nil)
R = world(2) singles = {} C.p1.m.get_StayArea = false
R.mark(nil)
check("without the managers of the game", said("marked by player ?, frame 1000, part ? of the story, difficulty ?") ~= nil and said("in ?, health 900") ~= nil and said("enemies: 0 in all; none") ~= nil)
R = world(2) R.mark(2, "player 2 cannot move")
check("one that nobody asked for says why", R.n == 1 and said("[mark 1] ================ player 2 cannot move, frame 1000, part") ~= nil and said("marked by") == nil)
R = world(2) W.scenario, W.location = 999, 77
R.mark(1)
check("a number without a name is written as it is", said("part 999 of the story") ~= nil and said("in 77/st03_101_0") ~= nil)
C.p2.m.get_SurvivorType = 13 R.mark(1) check("also a character", said("player 2: character 13 at") ~= nil)
__session = nil R = world(1) R.mark(1) check("without the options, the rest", count("options:") == 0 and said("the mod:") ~= nil) __session = { told = function() return "none" end }

---------------------------------------------------------------- long ones
R = world(60) for i = 41, 60 do W.enemies[i].m.get_GameObject = body(200, 0, 0) end
R.mark(1)
local long, from = 0, said("enemies: 60 in all")
for _, l in ipairs(lines) do long = math.max(long, #l) end
check("no line is longer than what the program outside keeps", long < 600, long)
check("a long one goes on in the next", from ~= nil and lines[from + 1]:sub(1, 15) == "[mark 1]   ... ", lines[from and from + 1 or 1])
local all = "" for i = from, #lines do local t = lines[i]:match("^%[mark 1%] enemies: (.*)") or lines[i]:match("^%[mark 1%]   %.%.%. (.*)") if not t then break end all = all .. t end
local n = 0 for _ in all:gmatch("Em0000Think") do n = n + 1 end
check("only the twelve that are closest", n == 12 and all:find("3.0/1.0 m, health 100,", 1, true) ~= nil and not all:find("health 1300", 1, true), n)
check("nothing is lost where it is cut", select(2, all:gsub("live yes", "")) == 12 and not all:find("  ", 1, true))
C.layers = function() return ("x"):rep(2000) end lines = {} R.mark(1)
check("not even one without a space to cut at", (function() for _, l in ipairs(lines) do if #l >= 600 then return false end end return count("moves: xxx") == 2 end)())

---------------------------------------------------------------- where they are
R = world(0)
frames(R, 300)
check("the part of the game is written once", count("[place]") == 1 and said("[place] part S02_0600 of the story, difficulty HARD, player 1 in DownTown/st03_101_0, frame ") ~= nil)
W.map = 52 frames(R, 300) check("again when the place changes", count("[place]") == 2 and said("player 1 in DownTown/st05_201_0") ~= nil)
W.scenario = 401 frames(R, 300) check("or the story", count("[place]") == 3 and said("part S04_0100 of the story") ~= nil)
C.p1 = nil W.map = 31 frames(R, 300) check("not in the main menu", count("[place]") == 3)
C.p1 = person(2, 10) for i = 1, 400 do W.map = i frames(R, 120) end check("and it has an end", count("[place]") == 300)
R.mark(1) local was = read frames(R, 600) R.mark(1) check("the names are read once", read == was)

print(string.format("%d good, %d bad", good, bad))
os.exit(bad == 0)
