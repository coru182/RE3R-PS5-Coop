-- Parts of ingame/playable.lua against pretend objects: which character player 2 gets, and the weapons and ammunition in its own
-- inventory, which follow what player 2 has. How it comes and goes is checked in the simulated game (tests/sim_playable.lua).
local src = io.open("ingame/playable.lua"):read("a")
local function cut(from, to) local a = assert(src:find(from, 1, true), from) return src:sub(a, assert(src:find(to, a, true), to) - 1) end
local good, bad = 0, 0
local function check(s, ok) if ok then good = good + 1 print("OK  " .. s) else bad = bad + 1 print("FAIL " .. s) end end

------------------------------------------------ which character
local FROM = "local C, H, R, told, single, each, obj = ...\n" .. cut("local function candidates()", "local function show(c, on)") .. "\nreturn candidates"
local function pick(mine, list)
    local prefabs, lines = {}, 0
    for i, e in ipairs(list) do prefabs[i] = { add_ref = function(o) return o end, call = function(_, k) return k == "get_RoleType" and e[2] or k == "get_SurvivorType" and e[1] or k == "get_Status" and 3 or { call = function() return e[3] end } end } end
    local R = {}
    local f = assert(load(FROM))({ p1 = { call = function() return mine end } }, { codes = { [0] = 0, [2] = 2000, [6] = 4000 } }, R, function() lines = lines + 1 end, function() return { call = function() return prefabs end } end,
        function(l, g) for _, v in ipairs(l) do g(v) end end, function(o) return o end)
    local out = f()
    local text = {}
    for i, e in ipairs(out) do text[i] = e.ty .. " " .. e.path end
    return table.concat(text, ", "), f, function() return lines end
end
local ALL = { { 0, 1, "pl0000" }, { 2, 1, "pl2000" }, { 6, 1, "pl4000" }, { 0, 2, "npc0000" }, { 2, 2, "npc2000" } }
check("with Jill, Carlos goes first and Jill never", pick(2, ALL) == "0 pl0000, 6 pl4000")
check("with Carlos, Jill goes first and Carlos never", pick(0, ALL) == "2 pl2000, 6 pl4000")
check("if the game does not list him, his file", pick(2, { { 2, 1, "chara/pl2000" } }) == "0 chara/pl0000")
check("companions are not playable", pick(2, { { 0, 2, "npc0000" } }) == "")
local _, again, lines = pick(2, ALL)
local before = lines() again() check("the whole list goes to the log only once", before == 5 and lines() == 8)

------------------------------------------------ their controller
do
    local PAD = "local methods, sdk, thread, unit_mine, q, R, C, X, obj = ...\n" .. cut("    local BITS, WALK = ", "    local function install()") .. cut('        methods("InputUnit", "update", function(m)', "        -- When an enemy grabs a playable character")
    local mem, hooks, kept, mine, C, still = { [0x160] = 0x600, [0x168] = 0x700, [0x170] = 0x500 }, nil, {}, true, {}, {}
    local function stick(at) return { call = function(_, k) assert(k == "reset") still[#still + 1] = at end } end
    assert(load(PAD))(function(_, _, f) f("m") end, { hook = function(_, a, b) hooks = { a, b } end, to_managed_object = function(a) return a ~= 0 and stick(a) or nil end }, { get_hook_storage = function() return kept end }, function() return mine end,
        function(a) return mem[a] or 0 end, { unit = 0x100 }, C, { set = function(a, _, v) mem[a] = v end }, function(o) return o end)
    local HOLD, FIRE, BAG, WALK = 64, 256, 1 << 17, 1
    local function read() for i = 0x10, 0x20, 8 do mem[0x500 + i] = HOLD | FIRE | BAG | WALK end hooks[1]() hooks[2](0) assert(mem[0x510] == mem[0x518] and mem[0x510] == mem[0x520]) return mem[0x510] end
    check("the game reads player 2's aiming and firing, and not the buttons the mod answers", read() == HOLD | FIRE | WALK)
    C.waits = function() return true end check("between two shells it does not read the one to fire", read() == HOLD | WALK)
    C.waits = function() return false end check("and then it does again", read() == HOLD | FIRE | WALK)
    C.bag = { open = true } check("with the inventory open they can only walk", read() == WALK and #still == 0)
    C.bag = { open = true, box = {} } check("at the item box not even that, and both sticks are at rest", read() == 0 and #still == 2 and still[1] == 0x600 and still[2] == 0x700)
    mem[0x168] = 0 check("a controller without one of them is no trouble", read() == 0 and #still == 3) mem[0x168], still = 0x700, {}
    mine = false check("player 1's controller is not touched", read() == HOLD | FIRE | BAG | WALK and #still == 0) mine = true
    C.bag = {} check("and once it is closed all of it comes back", read() == HOLD | FIRE | WALK and #still == 0)
end

------------------------------------------------ how far what the reticle marks is
do
    local FAR = "local C, R, X, single, obj, addr, def, sdk, told, max, min, sqrt, Vector3f = ...\n" .. cut("    local RAYS, FAR = ", "    local function view()") .. "\nreturn distance, reach"
    local mem, hits, keys, casts, said, max_len, C = { }, {}, {}, {}, {}, 50, { hold = true }
    local here = { x = 1, y = 2, z = 3 }
    local function handle(n) return { get_field = function() return { add_ref = function(f) return f end, name = n } end } end
    local cs = { get_field = function(_, n) return n == "MaxViewShieldLength" and max_len or handle(n) end, call = function(_, n) assert(n == "get_RayStartPosition") return here end }
    local checker = { call = function(_, _, from, to, f)
        casts[#casts + 1] = { from = from, to = to, name = f.name }
        local d = hits[f.name]
        if not d then return nil end
        local l = math.sqrt((to.x - from.x) ^ 2 + (to.y - from.y) ^ 2 + (to.z - from.z) ^ 2)
        return { get_field = function() return { x = from.x + (to.x - from.x) * d / l, y = from.y + (to.y - from.y) * d / l, z = from.z + (to.z - from.z) * d / l } end }
    end }
    local R = { cond = { call = function() return checker end }, mine = { far = 0x1000 } }
    local inside = false
    local distance = assert(load(FAR))(C, R, { run = function(f) inside = true local a, b, c, d = f() inside = false return a, b, c, d end, get = function(a) return mem[a] or 0 end, set = function(a, _, ...) for i, v in ipairs({ ... }) do mem[a + 4 * (i - 1)] = v end end },
        function() return cs end, function(o) return o end, function(o) return o end, function() return { get_method = function() return { call = function(_, _, k) assert(inside, "it asks as player 2") return keys[k] == true end } end } end, nil,
        function(s) said[#said + 1] = s end, math.max, math.min, math.sqrt, { new = function(x, y, z) return { x = x, y = y, z = z } end })
    local v = { x = 0, y = 0, z = 0, fx = 0.6, fy = 0, fz = 0.8 }
    local function now() return mem[0x1010], mem[0x1034] end
    distance(v) check("nothing in front: as far as the game looks", now() == 50 and select(2, now()) == 50)
    check("three rays, from where the game starts them and along the camera", #casts == 3 and casts[1].from.x == 1 and math.abs(casts[1].to.x - 31) < 1e-9 and math.abs(casts[1].to.z - 43) < 1e-9)
    hits.AsyncCastHandleTerrain = 10 distance(v)
    local a, b = now() check("it moves towards the wall little by little", math.abs(b - 10) < 1e-6 and a < 50 and a > 45)
    for _ = 1, 29 do distance(v) end check("half of the way in half a second", math.abs(now() - 30) < 1e-6)
    keys[2] = true for _ = 1, 12 do distance(v) end check("and four fifths in 0.2 seconds while turning", math.abs(now() - 14) < 1e-6)
    hits.AsyncCastHandleCharacter = 4 distance(v) check("an enemy in front of the wall is what counts", math.abs(select(2, now()) - 4) < 1e-6)
    hits.AsyncCastHandleCharacter = 12 distance(v) check("and behind it, it is not", math.abs(select(2, now()) - 10) < 1e-6)
    hits.AsyncCastHandleAim = 7 distance(v) check("nor is anything else that can be aimed at left out", math.abs(select(2, now()) - 7) < 1e-6)
    check("the log says what it is", table.concat(said, " / ") == "the reticle marks nothing, at 50.0 m / the reticle marks the scenery, at 10.0 m / the reticle marks an enemy, at 4.0 m / the reticle marks the scenery, at 10.0 m / the reticle marks something else, at 7.0 m")
    check("and there is something to aim at", R.far.aim == true) hits.AsyncCastHandleCharacter = 6 distance(v) check("also with a body in front of it", R.far.aim == true)
    hits.AsyncCastHandleTerrain = 5 distance(v) check("but not behind a wall", R.far.aim == false) hits.AsyncCastHandleTerrain = nil distance(v) check("without a wall there is", R.far.aim == true)
    hits.AsyncCastHandleAim = nil distance(v) check("and with nothing under the reticle there is not", R.far.aim == false)
    R.cond = nil distance(v) check("without a character it does not fail", select(2, now()) == 50 and not R.far.aim)
end

------------------------------------------------ where the game makes them look
do
    local LOOK = "local C, R, X, N, comp, single, obj, addr, told, Quaternion, max, min, sin, cos, pi, abs, q, def, sdk = ...\n" .. cut("    ------------------------------------------------ where the game makes them look", "    -- On controller 2, whatever opens")
        .. "\nreturn face, look, lend_camera, return_camera, asked, behind, spin"
    local pi, inside, said = math.pi, false, {}
    local mem, me, yaw1 = {}, 0, 2.5                -- the game's memory, where player 2's body looks and where player 1's would be turned to
    local function mover() local o = { [0x164] = 1 } o.read_byte = function(_, a) return assert(o[a]) end o.write_byte = function(_, a, v) o[a] = v end return o end
    local moves = { mover(), mover() }
    local function person(i) return { call = function(_, m) assert(m == "get_GameObject") return i end } end
    local C = { yaw = 0, pitch = 0, p1 = person(1), eye = { towards = function(t) local d = math.sqrt(t.x * t.x + t.z * t.z) if d >= 0.2 then return math.atan(t.x, t.z), math.atan(t.y - 1.5, d) end end },
        tr2 = { call = function(_, m, v) if m == "get_AxisZ" then return { x = math.sin(me), y = 0, z = math.cos(me) } end assert(m == "set_Rotation" and v.x == 0 and v.z == 0) me = 2 * math.atan(v.y, v.w) end } }
    local R = { cond = person(2) }
    local camera = { is_a = function(_, t) return t == "offline.camera.PlayerCameraController" end }
    camera.call = function() return nil end camera.get_type_definition = function() return camera end
    local there, keys = true, {}
    local face, look, lend, back, asked, behind, spin = assert(load(LOOK))(C, R, { inside = function() return inside end, run = function(f, ...) inside = true local a = f(...) inside = false return a end, get = function(a) return mem[a] end, set = function(a, t, ...) for i, v in ipairs({ ... }) do mem[a + (i - 1) * (t == "b" and 1 or 4)] = v end end }, "offline.",
        function(i, t) assert(t == "offline.escape.EsPlayerMoveSystem") return moves[i] end, function() return { call = function(_, m, k) assert(m:find("^getCameraController") and k == 0) return there and camera or nil end } end, function(o) return o end,
        function() return 0x1000 end, function(s) said[#said + 1] = s end, { new = function(w, x, y, z) return { w = w, x = x, y = y, z = z } end }, math.max, math.min, math.sin, math.cos, pi, math.abs, function(a) return mem[a] or 0 end,
        function(n) assert(n == "InputSystem") return { get_method = function(_, m) return { call = function(_, _, k) assert(inside, "asked as player 1") return keys[m:match("^%a+")] == k end } end } end, { to_managed_object = function(a) return mem[-a] end })
    local foe = { x = 3, y = 1.5 + 1, z = 4, alive = true }
    foe.add_ref = function() return foe end
    foe.call = function(_, m) if m == "isEnableKeep" then return foe.alive end assert(m == "getPosition") return foe end
    local function run(n) local a, b for _ = 1, n do a, b = look(1 / 60) if a then C.yaw, C.pitch = C.yaw + a, C.pitch + b end end return a end
    local function near(a, b) return math.abs(a - b) < 1e-9 end
    local function deg(a) return math.abs((a + pi) % (2 * pi) - pi) * 180 / pi end
    check("player 1's perfect dodge is the game's business", face(foe, 0.4, true) == false and not R.lock and moves[1][0x164] == 1 and look(1 / 60) == nil)
    inside = true
    check("player 2's does not get to player 1's camera, nor turns them to where that one looks", face(foe, 0.4, true) == true and moves[2][0x164] == 0 and moves[1][0x164] == 1 and R.lock.body == true)
    run(8) check("their camera goes there little by little", C.yaw > 0.02 and C.yaw < math.atan(3, 4) - 0.1 and C.pitch > 0)
    run(16) check("and in the time the game says it is on the enemy, up and down too", near(C.yaw, math.atan(3, 4)) and near(C.pitch, math.atan(1, 5)))
    run(6) check("their body goes along", deg(me - C.yaw) < 2) me = 0 run(30) check("only until it is over", me == 0)
    foe.x, foe.z = -4, 3 run(1) check("it goes after the enemy", near(C.yaw, math.atan(-4, 3)) or near(C.yaw, math.atan(-4, 3) + 2 * pi))
    foe.alive = false foe.x = 9 local was = C.yaw run(5) check("once that one no longer counts, it stays where it was", near(C.yaw, was)) foe.alive = true
    check("it does not last for ever", run(300) == nil and R.lock == nil)
    C.yaw, C.pitch, foe.x, foe.z = 0, 0.1, 3, 4 moves[2] = mover() face(foe, 0.4, false) run(30) check("with a knife, only sideways", near(C.yaw, math.atan(3, 4)) and C.pitch == 0.1)
    C.down = true check("on the ground it ends", look(1 / 60) == nil and R.lock == nil) C.down = nil
    C.yaw = 3 foe.x, foe.z = -0.5, -4 moves[2] = mover() moves[2][0x164] = 0 me = 1 face(foe, 0.4, true) run(30) check("it takes the short way round", C.yaw > 3 and deg(C.yaw - math.atan(-0.5, -4)) < 1e-6) check("and the body stays if the game does not want it turned", me == 1)
    foe.x, foe.z = 0.05, 0.05 moves[2] = mover() C.yaw = 1 face(foe, 0.4, true) check("right on top of it, the stick is still theirs", look(1 / 60) == nil and C.yaw == 1) R.lock = nil
    check("without an enemy there is nothing to look at, and player 1's camera does not move either", face(nil, 0.4, true) == true and not R.lock)
    check("the log says so", said[1]:find("player 1: after a perfect dodge the camera goes to that enemy in 0.40 s", 1, true) ~= nil and said[2]:find("player 2:", 1, true) ~= nil and said[3]:find("37 degrees to the side and 11 up", 1, true) ~= nil)
    -- the turns that the camera makes by itself
    inside = false
    local function turns(n) local a, b for _ = 1, n do a, b = spin(1 / 60) if a then C.yaw, C.pitch = C.yaw + a, C.pitch + b end end return a end
    local function game(from, to, n, of) for i = 1, n do from = from + (to - from) * math.min(1, i / of) end return from end      -- what the game does on every frame
    C.yaw, C.pitch, me, C.eye.level = 0, 0.3, 1.2, function() return -0.1 end
    behind() check("without pressing it, the camera does not go behind them", not R.twirl and turns(1) == nil)
    keys.isDown = 1024 behind() keys.isDown = nil turns(10)
    check("the button takes it behind them step by step, like player 1's", near(C.yaw, game(0, 1.2, 10, 30)) and near(C.pitch, game(0.3, -0.1, 10, 30)) and C.yaw > 0.5 and C.yaw < 1.19)
    turns(21) check("in half a second, at the height their character has written", near(C.yaw, 1.2) and near(C.pitch, -0.1) and not R.twirl)
    C.yaw, me = 3, -3 keys.isDown = 1024 behind() keys.isDown = nil turns(30) check("by the short way round", C.yaw > 3 and deg(C.yaw + 3) < 1e-6)
    C.yaw, me = 0, 2 keys.isDown = 1024 behind() keys.isDown = nil turns(5) keys.isOn = 2 turns(1) keys.isOn = nil check("the stick stops it", not R.twirl and C.yaw > 0 and C.yaw < 1.9 and turns(1) == nil)
    keys.isDown = 1024 R.lock = {} behind() check("not while the game has them looking at an enemy", not R.twirl) R.lock = nil
    C.eye.level = nil local eye = C.eye C.eye, C.pitch = nil, 0.3 behind() turns(30) check("and without the game's numbers, ten degrees down", near(C.pitch, -pi / 18)) C.eye, keys.isDown = eye, nil
    -- one that one of their moves asks for. The game writes where its camera's Z points, which is the other way
    local function want(at, time, yaw, pitch, free, over, curve, rate) mem[at + 0x10], mem[at + 0x14], mem[at + 0x18], mem[at + 0x24], mem[at + 0x25], mem[at + 0x28], mem[at + 0x30], mem[at + 0x34] = time, yaw, pitch, free, over, curve or 0, rate and 1 or 0, rate or 0 return at end
    mem[0x2118], mem[0x211C] = -0.4, 1.9            -- player 1's camera
    C.yaw, C.pitch = 0.5, 0.2 asked(0x2000, want(0x3000, 0.3, 0.6, 0.2, 1, 1)) turns(6)
    check("the quick turn goes as the game says", near(math.abs(C.yaw - 0.5), math.abs(game(0, pi - 0.1, 6, 18))) and C.pitch == 0.2) turns(12) check("until it looks the other way", deg(C.yaw - 0.6 - pi) < 1e-6 and not R.twirl)
    C.yaw, C.pitch = 0.5, 0.2 asked(0x2000, want(0x3000, 0.3, 0.6, -0.4, 0, 1)) keys.isOn = 2 turns(18) check("what comes with what player 1's camera has stays as theirs is, and the stick only stops the ones it can", C.pitch == 0.2 and deg(C.yaw - 0.6 - pi) < 1e-6) keys.isOn = nil
    C.yaw = 0.5 asked(0x2000, want(0x3000, 0.3, 1.9, 0.6, 1, 0)) turns(2) asked(0x2000, want(0x3100, 0.3, 1, 0, 1, 1)) turns(16) check("one that lets no other in is seen to the end", C.yaw == 0.5 and near(C.pitch, 0.6) and not R.twirl)
    mem[-0x77] = { call = function(_, m, x) assert(m == "evaluate(System.Single)") return x end } mem[-0x77].add_ref = function(o) return o end
    C.yaw, C.pitch = 0, 0 asked(0x2000, want(0x3000, 0.5, 1 - pi, -0.5, 1, 1, 0x77)) turns(15) check("with a curve, what it says from where it was", near(C.yaw, 0.5) and near(C.pitch, -0.25)) turns(16) check("and it gets there", near(C.yaw, 1) and near(C.pitch, -0.5) and not R.twirl)
    C.yaw = 0 asked(0x2000, want(0x3000, 0, 1 - pi, -0.4, 1, 1)) turns(1) check("without time, all at once", near(C.yaw, 1) and not R.twirl) asked(0x2000, 0) check("and with nothing written, none", not R.twirl)
    -- the setting that one of their moves chooses
    local at = 0x1000 + 0x1F4
    local function now(...) local v = { ... } if #v > 0 then mem[at], mem[at + 4], mem[at + 8] = v[1], v[2], v[3] end return mem[at] .. " " .. mem[at + 4] .. " " .. mem[at + 8] end
    now(13, 0, 0) inside = false check("player 1's own moves choose player 1's", lend() == nil and now() == "13 0 0" and not R.force)
    inside = true now(3, 7, 1) local w = lend() check("while player 2's move is on, that camera has none chosen", now() == "13 0 0") mem[at] = 10 back(w)
    check("what it chose is for their own camera, and player 1's gets its own back", R.force.kind == 10 and R.force.type == nil and now() == "3 7 1")
    w = lend() check("the next one finds what player 2's had", now() == "10 0 0") mem[at + 4], mem[at + 8] = 4, 1 back(w) check("which kind, too", R.force.kind == 10 and R.force.type == 4 and now() == "3 7 1")
    w = lend() now(13, 0, 0) back(w) check("and at the end, none", R.force == nil and now() == "3 7 1")
    there = false check("without that camera nothing is written", lend() == nil and now() == "3 7 1")
end

------------------------------------------------ their weapons
local GUNS = "local C, H, R, X, N, sdk, told, note, floor, max, min, def, obj, addr, WT = ...\n" .. cut("local GUN = ", "------------------------------------------------ bringing it in"):gsub("local function balance%(%)", "function R.balance()")
    :gsub("local function reloading%(", "function R.reloading("):gsub("local function hands%(%)", "function R.hands()") .. "\nreturn stock"
local slots, asked, said = {}, {}, nil
local TOP = { [65] = 3, [66] = 1 }                  -- how many of the ones that are thrown fit in one place
local function blank(i) return slots[i] == nil end
local inv = {}
inv.call = function(_, k, ...)
    local a, weapon = { ... }, k:find("WeaponType", 1, true) ~= nil
    k = k:match("^[^(]+")
    if k == "getSlot" then
        local s = slots[a[1]]
        return s and { call = function(_, f, n)
            if f == "get_IsBlank" then return false elseif f == "get_Number" then return s.n elseif f == "get_ItemID" then return s.id or 0 elseif f == "get_MaxNumber" then return s.ty and TOP[s.ty] or 60
            elseif f == "add" then s.n = math.min(s.ty and TOP[s.ty] or 60, s.n + n) elseif f == "reduce" then s.n = s.n - n if s.id and s.n <= 0 then slots[a[1]] = nil end end
        end } or { call = function() return true end }
    elseif k == "removeSlot" then local had = not blank(a[1]) slots[a[1]] = nil return had
    elseif k == "setSlot" then
        if weapon then assert(blank(a[1]), "the place was taken") slots[a[1]] = { ty = a[2], parts = a[3], bullet = a[4], n = a[5] } return true end
        slots[a[1]] = { id = a[2], n = a[3] } return true
    elseif k == "equipSlot" then asked[#asked + 1] = slots[a[1]].ty inv.hand = a[1] return true
    elseif k == "throw" then                        -- like the game's (reduceMainSlotExpend): the last one of its place empties the place and the hand
        local s = slots[inv.hand]
        s.n = s.n - 1
        if s.n <= 0 then slots[inv.hand], inv.hand = nil, nil end
    elseif k == "UpdateenableReloadMainSlot" then   -- like the game's: room in the magazine, and bullets of that kind in another slot
        local g, some = assert(slots[inv.hand], "without a weapon the game fails"), false
        for i = 16, 19 do some = some or slots[i] ~= nil and slots[i].id == g.bullet end
        inv.mark = g.n < 15 and some
    elseif k == "enableReloadMainSlot" then return inv.mark == true
    elseif k == "get_MainSlot" then return slots[inv.hand] end
end
local sdk = { create_instance = function() local o = {} o.add_ref = function() return o end o.call = function() end return o end }
local KINDS = { [21] = { 32 }, [22] = { 32 }, [3] = { 31 }, [4] = { 31 }, [7] = { 31 }, [11] = { 33 }, [31] = { 34 }, [32] = { 34 } }
local gun = {}
local bag = { mag = {}, size = {}, left = { [31] = 200, [32] = 15 }, parts = {}, kinds_of = function(ty) return KINDS[ty] end }
function bag.meet(ty) if not bag.size[ty] then bag.size[ty], bag.mag[ty] = TOP[ty] or ty == 46 and 1 or 15, TOP[ty] and 2 or ty == 46 and 1 or 15 end end
local WIDE = { [21] = true, [22] = true, [32] = true, [49] = true }
local function def(n) assert(n == "gamemastering.InventoryManager") return { get_method = function(_, m) assert(m == "isFatWeapon") return { call = function(_, _, ty, parts) return WIDE[ty] == true or parts & 1 ~= 0 end } end } end
local C, R = { n = 0, bag = bag, T = function(en) return en end, thrown = { [65] = true, [66] = true }, knife = 9 }, { bag = inv }
function bag.rearm() local l = {} for _, a in ipairs(gun.list) do if not (C.thrown[a.w] and bag.mag[a.w] and bag.mag[a.w] <= 0) then l[#l + 1] = a end end gun.list = l end
function bag.stack(ty, n) bag.mag[ty] = math.max(0, bag.mag[ty] + n) if bag.mag[ty] <= 0 then bag.rearm() end end
R.cond = { call = function(_, k)                    -- what is in the hand, as the game tells it
    local s = slots[inv.hand]
    return k == "get_EquipWeaponType" and (s and s.ty or 0) or k == "get_Equipment" and { call = function() return s and { ty = s.ty, add_ref = function(o) return o end } or nil end } or nil
end }
local WT = { get_method = function() return { call = function(_, _, ty) return ty == 46 and 9 or ty == 65 and 10 or ty == 66 and 11 or 0 end } end }
local stock = assert(load(GUNS))(C, { gun = function() return gun end, B = { SQUARE = 64, R2 = 2048 }, moves = function() return "" end }, R, { run = function(f, ...) return f(...) end }, "offline.", sdk, function(s) said = s end, function(s) C.note = s end, math.floor, math.max, math.min,
    def, function(o) return o end, function(o) return o.ty end, WT)
local function armed() local t = {} for i = 0, 19 do if slots[i] and slots[i].ty then t[#t + 1] = i .. ":" .. slots[i].ty end end return table.concat(t, " ") end
local function shells() local t = {} for i = 0, 19 do if slots[i] and slots[i].id then t[#t + 1] = i .. ":" .. slots[i].id .. "x" .. slots[i].n end end return table.concat(t, " ") end
slots[0], slots[5] = { ty = 1, n = 3 }, { id = 9, n = 2 }      -- what the character brings from the story
gun.list = { { w = 21 }, { w = 22 }, { w = 3 }, { w = 4 }, { w = 7 }, { w = 11 }, { w = 31 }, { w = 32 } }
stock() R.balance()
check("what it brings goes away, and their weapons come in, the wide ones in two places", armed() == "0:21 2:22 4:3 5:4 6:7 7:11 8:31 10:32")
check("with the ammunition they have, one kind in each place", shells() == "16:32x15 17:31x20")
R.balance() R.balance() check("up to what fits in one place", slots[17].n == 60 and R.most(31) == 60 and R.most(99) == 60)
slots[4].n = 9 slots[17].n = 54 R.balance() check("firing and reloading reach player 2's inventory", bag.mag[3] == 9 and bag.left[31] == 194)
R.pick(3) check("asking for one by its place in the list", asked[#asked] == 3)
-- one goes to player 1
gun.list = { { w = 21 }, { w = 22 }, { w = 3 }, { w = 4 }, { w = 7 }, { w = 31 }, { w = 32 } } bag.mag[11], bag.size[11] = nil, nil
R.balance() check("one that is given away leaves", armed() == "0:21 2:22 4:3 5:4 6:7 8:31 10:32" and said:find("11 out true", 1, true) ~= nil)
R.pick(6) check("the list moved, and it still asks for the right one", asked[#asked] == 31)
local n = #asked R.pick(9) check("one that is not in the list is not asked for", #asked == n)
R.balance() check("without change, nothing is touched", armed() == "0:21 2:22 4:3 5:4 6:7 8:31 10:32")
-- and comes back
bag.parts[11] = 256 bag.meet(11) bag.mag[11] = 4 gun.list = { { w = 21 }, { w = 22 }, { w = 3 }, { w = 4 }, { w = 7 }, { w = 11 }, { w = 31 }, { w = 32 } }
R.balance() check("one that is received comes in where there is room, with its rounds and parts", armed() == "0:21 2:22 4:3 5:4 6:7 7:11 8:31 10:32" and slots[7].n == 4 and slots[7].parts == 256 and bag.mag[11] == 4)
bag.left[33] = 7 R.balance() check("its ammunition has its place", shells():find("18:33x7", 1, true) ~= nil)
bag.left[33] = 2 R.balance() check("ammunition given to player 1 leaves too", slots[18].n == 2 and bag.left[33] == 2)
bag.left[33] = 0 R.balance() check("down to the last one", slots[18] == nil and bag.left[33] == 0) bag.left[33] = 2 R.balance() check("and it comes back to the same place", slots[18].n == 2)
gun.list = { { w = 3 } } R.balance() check("down to one", armed() == "4:3" and bag.mag[3] == 9)
R.pick(1) check("and that one can be asked for", asked[#asked] == 3)
-- reloading: the game only works out for player 1's inventory whether the weapon in the hand can be reloaded
gun.list = { { w = 21 }, { w = 3 } } bag.left = { [31] = 0, [32] = 40 } bag.mag[21] = 5 R.balance() R.pick(1) gun.ty = 21 said = nil
local gifts, busy = 0, 0
function bag.rescue() gifts = gifts + 1 end
local function frame(down)                          -- the pretend game: Square starts a reload if the mark is there, and after 20 frames the bullets go in
    C.n = C.n + 1
    if C.n % 3 == 0 then R.balance() end
    R.reloading(down or 0)
    if down == 64 and inv.mark and busy == 0 then busy = 20 end
    C.loading = busy > 0 or nil
    if busy > 0 then
        busy = busy - 1
        if busy == 0 then
            local g = slots[inv.hand]
            for i = 16, 19 do local b = slots[i] if b and b.id == g.bullet then local n = math.min(15 - g.n, b.n) g.n, b.n = g.n + n, b.n - n if b.n == 0 then slots[i] = nil end end end
        end
    end
end
frame() check("player 2's weapon can be reloaded", inv.mark == true and said == nil)
frame(64) frame() check("Square reloads", C.loading == true and said:find("reloading weapon 21: 5 of 15 in the magazine, 40 left, can reload true", 1, true) ~= nil)
for _ = 1, 30 do frame() end check("the bullets come out of what they had", bag.mag[21] == 15 and bag.left[32] == 30 and said:find("end of the reload of weapon 21", 1, true) ~= nil)
frame() check("with the magazine full it cannot", inv.mark == false)
said = nil frame(64) for _ = 1, 35 do frame() end check("if a reload does not start, the log says why", C.loading == nil and said:find("did not reload weapon 21: 15 of 15", 1, true) ~= nil and gifts == 0)
bag.mag[21], bag.left[32] = 0, 0 for _ = 1, 4 do frame() end frame(2048) check("empty and without bullets, the last resort is asked for", inv.mark == false and gifts == 1)
frame() frame() check("only when they try", gifts == 1)
bag.left[32] = 9 for _ = 1, 4 do frame() end frame(2048) check("not if there is something to load", gifts == 1 and inv.mark == true)
inv.hand = 9 frame(64) check("with empty hands it is not even asked", true)
-- the knife and the grenades
do
    slots, inv.hand, C.loading, C.note = {}, nil, nil, nil
    gun = { list = { { w = 21 }, { w = 11 }, { w = 46 }, { w = 65 }, { w = 66 } } }
    KINDS[46], KINDS[65], KINDS[66] = {}, {}, {}
    bag.mag, bag.size, bag.parts, bag.left = {}, {}, { [11] = 257 }, { [32] = 40 }
    stock() R.balance()
    check("the knife and the grenades have their place, and the shotgun takes two with the first of its parts", armed() == "0:21 2:11 4:46 5:65 6:66" and slots[2].parts == 257)
    check("as many grenades as fit in one place", slots[5].n == 2 and slots[6].n == 1 and bag.mag[65] == 2 and bag.mag[66] == 2)
    local function turn(n) for _ = 1, n or 1 do C.n = C.n + 1 R.hands() if C.n % 3 == 0 then R.balance() end end end
    R.pick(4) turn(3)
    check("a hand grenade in the hand", gun.ty == 65 and gun.cat == 10 and gun.ok == true and gun.k == 4)
    inv:call("throw") turn(3) check("throwing one, there is one left", bag.mag[65] == 1 and slots[5].n == 1 and gun.ok == true)
    said = nil local g = gifts R.reloading(64) check("there is nothing to reload in it", said == nil and gifts == g)
    inv:call("throw") turn(3) check("throwing the last one, it leaves the list and the hand", bag.mag[65] == 0 and #gun.list == 4 and R.asked == nil and inv.hand == nil and gun.ok == false)
    local before = #asked turn(90) check("nobody picks another weapon for them, as with player 1", #asked == before and gun.ty == nil and gun.cat == nil and armed() == "0:21 2:11 4:46 6:66")
    -- more than fit in one place
    R.pick(4) turn(3) check("a flash grenade", gun.ty == 66 and gun.cat == 11)
    before = #asked inv:call("throw") turn(12)
    check("the next one is already in the hand: they were in another place", bag.mag[66] == 1 and slots[6].n == 1 and #asked == before + 1 and gun.ok == true and gun.ty == 66)
    inv:call("throw") turn(60) check("until there are none", bag.mag[66] == 0 and slots[6] == nil and gun.ty == nil and #gun.list == 3)
    -- picking up more
    bag.mag[65] = 5 gun.list = { { w = 21 }, { w = 11 }, { w = 46 }, { w = 65 } } R.balance()
    check("the ones picked up from the floor", armed() == "0:21 2:11 4:46 5:65" and slots[5].n == 3 and bag.mag[65] == 5)
    R.pick(4) turn(3) for _ = 1, 3 do inv:call("throw") turn(3) end check("the place is filled again while there are more", bag.mag[65] == 2 and slots[5].n == 2 and gun.ty == 65)
    bag.stack(65, -1) R.balance() check("giving one away with the rest in the hand", slots[5].n == 1 and inv.hand == 5)
    -- endless ammunition: C.plenty keeps the real count apart
    bag.real, bag.mag[65] = { [65] = 1 }, 3 R.balance() check("endless: the place is full", slots[5].n == 3)
    for _ = 1, 5 do inv:call("throw") turn(3) end check("and it stays that way", bag.mag[65] == 3 and slots[5].n == 3 and bag.real[65] == 1)
    bag.real, bag.mag[65] = nil, 1 R.balance() check("and back to what they had", slots[5].n == 1 and bag.mag[65] == 1)
    inv:call("throw") turn(3) check("which counts again", bag.mag[65] == 0)
    -- more weapons than fit
    gun.list, bag.parts = {}, {} for i, w in ipairs({ 21, 22, 32, 45, 49, 1, 2, 3, 4, 7, 11 }) do gun.list[i] = { w = w } KINDS[w] = KINDS[w] or {} end
    WIDE[45] = true
    R.asked = nil gun.ty = nil R.balance() check("one more than fit: it waits", armed() == "0:21 2:11 4:22 6:32 8:45 10:49 12:1 13:2 14:3 15:4" and said:find("7 waits for room", 1, true) ~= nil)
    gun.list[12] = { w = 31 } gun.list = { table.unpack(gun.list) } R.balance() R.pick(1) turn(3)
    check("with no room at all", not armed():find(":31", 1, true) and gun.ty == 21)
    R.pick(12) turn(3) check("asking for it, one that is not in the hand makes way", gun.ty == 31 and armed():find(":31", 1, true) ~= nil and armed():find("0:21", 1, true) ~= nil and C.note == nil)
    R.pick(10) turn(3) check("and so on with the one that was waiting", gun.ty == 7)
end

------------------------------------------------ the button to break free
do
    local FREE = "local R, obj, sdk, addr, methods, told, q, SKIP = ...\n" .. cut("        -- When an enemy grabs a playable character", "        for _, p in ipairs(POINTS)")
    local hooks, mem, R = {}, {}, {}
    local one, two, cond = { id = 1 }, { id = 2 }, { id = 22 }
    local function enemy(who) return { call = function(_, m) return m == "get_JackDominator" and { call = function() return who end } or nil end } end
    local foes = { [101] = enemy(one), [102] = enemy(two), [103] = enemy(nil) }
    assert(load(FREE))(R, function(o) return o end, { hook = function(m, f) hooks[m] = f end, to_managed_object = function(a) return foes[a] end, to_int64 = function(a) return a end }, function(o) return o and o.id or 0 end,
        function(class, name, f) f(class:match("[^.]+$") .. "." .. name) end, function() end, function(a) return mem[a] or 0 end, 1)
    local icon, count = hooks["EnemyManager.StartDrawUIResistActionIcon"], hooks["EsEnemyMFsmAction_GrappleBranchBase.UpdateGacha"]
    mem[1000 + 0xB8], mem[2000 + 0xB8] = 11, 22
    check("without the playable character nothing is stopped", icon({ 0, 9, 102 }) == nil and count({ 0, 2000 }) == nil)
    R.go, R.cond = two, cond
    check("player 2 grabbed: the game's button stays out of the screen both share", icon({ 0, 9, 102 }) == 1)
    check("and player 1's presses do not count", count({ 0, 2000 }) == 1)
    check("player 1 grabbed: everything as always", icon({ 0, 9, 101 }) == nil and count({ 0, 1000 }) == nil)
    check("an enemy that holds nobody", icon({ 0, 9, 103 }) == nil)
end
print(string.format("%d good, %d bad", good, bad)) os.exit(bad == 0 and 0 or 1)
