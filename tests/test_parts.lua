-- Parts of ingame/coop.lua against pretend objects: firing, feet, the listening point, enemies, life, doors, ammo and more.
-- Usage: lua tests/test_parts.lua ingame/coop.lua
local src = io.open(arg[1]):read("a"):gsub("C%.T%(", "__T(")
function __T(en, es) return es or en end                -- the player's texts, in Spanish
local function cut(from, to) local a = assert(src:find(from, 1, true), from) return src:sub(a, assert(src:find(to, a, true), to) - 1) end
local CODE = "local C, gun, B, log, max, min, moves = ...\n" .. cut("local RIFLE = 2", "-- For the log: what each hit does") .. "\nreturn trigger"
local BODY = "local C, gun, N, log, sdk, comp, addr, alive, try, settings, obj, native, main_camera, cam, Vector3f, max, min, abs, sqrt, thread = ...\n"
    .. cut("local LEGS = {", "---------------------------------------------------------------- noise of the shot") .. "\nreturn feet, measure_feet, listen, voices"
local NOISE = "local C, gun, heard, N, log, sdk, comp, addr, try, each, obj, mine = ...\n" .. cut("local HAND, TAG = ", "---------------------------------------------------------------- who they chase") .. "\nreturn bang, ears_on"
local HUNT = "local C, N, log, sdk, addr, each, obj, free_part, single, abs, sqrt, max, try = ...\n" .. cut("local SIGHT, DAMAGE = ", "---------------------------------------------------------------- player 1's aim") .. "\nreturn hunting, free_grab, hunt"
local ORDER = "local C, ATTACK = ...\nlocal PET, PRE = 'pet', 'pre'\n" .. cut("local function insist()", "local prev = 0") .. "\nreturn insist"
local RECOIL = "local C, gun, log, obj, abs, min, straight, max, pi, N, try = ...\n" .. cut("local SHOT_LAYER, SHOTGUN", "---------------------------------------------------------------- the weapon in the hand") .. "\nreturn kick_step"
local LENS = "local abs = ...\n" .. cut("local zoom = ", "local function split(") .. "\nreturn lens"
local LET = "local C, N, log, sdk, addr, obj, comp, sqrt = ...\n" .. cut("local let_aim\n", "---------------------------------------------------------------- player 2's life") .. "\nreturn let_aim"
local LIFE = "local C, N, NPC, NAMES, log, sdk, thread, addr, obj, try, draw, abs, max, min, floor, sqrt, imgui = ...\n" .. cut("local FALL_HP, RAISE", "---------------------------------------------------------------- every frame") .. "\nreturn life_step, life, hud.life, hud.cross"
local SHAPE = "local C, log, try, sdk, native, addr, abs, min, max, Vector3f, comp, single = ...\n" .. cut("local function shape_setup()", "local function whole(mro)")
local DOORS = "local C, log, sdk, native, abs, sqrt, addr, thread = ...\n" .. cut("C.door_setup = function()", "---------------------------------------------------------------- player 2 not walking")
local SWAP = "local C, gun, N, log, obj, comp, moves = ...\n" .. cut("C.swaps, C.swap_logs = 0, 0", "local function pose()")
local max, min = math.max, math.min
local bad = 0
local function check(ok, what) if not ok then bad = bad + 1 end print((ok and "OK  " or "FAIL ") .. what) end
local function world(w)
    local C, gun = { n = 0 }, { ok = true, ty = 21, cat = w.cat or 2, shots = 0 }
    local lines, shoot = {}, nil
    local eq = { call = function(_, m) if m == "requestFire" and w.asks then shoot = true end return true end }
    C.p2 = { call = function(_, m) if m == "get_Equipment" then return eq end return false end }
    local trigger = assert(load(CODE, "tiro"))(C, gun, { L2 = 1, R2 = 2 }, { info = function(s) lines[#lines + 1] = s end }, math.max, math.min, function() return "" end)
    local tick, was = 99, 0
    local function step(b)
        C.n = C.n + 1
        C.hold = b & 1 ~= 0
        C.act = b & 2 ~= 0 and 4 or 0
        trigger(b)
        tick = tick + 1
        local edge = C.act == 4 and was ~= 4
        if edge and tick > 6 or w.loop and C.auto and C.act == 4 and tick >= (w.every or 7) then shoot = true end
        was = C.act
        if shoot then shoot = nil tick = 0 gun.shots, gun.last = gun.shots + 1, C.n end
    end
    return step, C, gun, table.concat, lines
end
for _, c in ipairs({ { "the animation repeats", { loop = true } }, { "asked to the weapon", { asks = true } }, { "order repeated", {} } }) do
    local step, _, gun, cat, lines = world(c[2])
    for _ = 1, 30 do step(1) end
    for _ = 1, 180 do step(3) end
    local first = gun.shots
    for _ = 1, 20 do step(1) end
    local held = gun.shots
    for _ = 1, 120 do step(3) end
    check(held == first and gun.shots - held >= 12 and cat(lines, "\n"):find("works with " .. c[1], 1, true), string.format("automatic with %s: %d shots in 2 s", c[1], gun.shots - held))
end
do
    local step, _, gun = world({ loop = true, every = 1 })
    for _ = 1, 30 do step(1) end
    for _ = 1, 120 do step(3) end
    check(gun.shots >= 20 and gun.shots <= 25, "the rate is never above one shot every 5 frames: " .. gun.shots .. " in 2 s")
end
do
    local step, C, gun = world({ cat = 0, loop = true, asks = true })
    for _ = 1, 30 do step(1) end
    for _ = 1, 120 do step(3) end
    check(gun.shots == 1 and not C.auto, "the pistol still fires one at a time")
end
do  -- the shotgun: the game repeats the shot every 3 frames while the attack order lasts
    local C, gun = { n = 0 }, { ok = true, ty = 11, cat = 1, shots = 0 }
    local eq = { call = function() return true end }
    C.p2 = { call = function(_, m) return m == "get_Equipment" and eq end }
    local trigger = assert(load(CODE, "tiro"))(C, gun, { L2 = 1, R2 = 2 }, { info = function() end }, math.max, math.min, function() return "" end)
    local least, before = 999, nil
    local function run(k, b)
        for _ = 1, k do
            C.n = C.n + 1
            C.hold, C.act = true, b & 2 ~= 0 and 4 or 0
            trigger(b)
            if C.act == 4 and C.n - (gun.last or -99) >= 3 then
                if before then least = math.min(least, C.n - before) end
                gun.shots, gun.last, before = gun.shots + 1, C.n, C.n
            end
        end
    end
    run(30, 1) run(120, 3)
    check(gun.shots == 1, "the shotgun fires only once per press")
    run(5, 1) run(10, 3)
    check(gun.shots == 2, "and fires again on the next one")
    run(5, 1) run(60, 3)
    check(gun.shots == 3 and least >= 40, "pressed too early, the shot waits for its turn")
end
-- Two characters with their own foot settings, and a listening point the game puts back on camera 1.
local function scene()
    local lines, S = {}, { cam1 = { x = 0, y = 1.6, z = 0 }, game = true }
    local C, gun = { n = 0, view2 = { x = 2, y = 1.6, z = 0 } }, { shots = 0 }
    local names = { "GroundFilter", "RayCastInterval", "RayCastSkipByDistance", "WallLimitAngle", "BlendRate" }
    local list = {}
    for i, n in ipairs(names) do
        list[i] = { { get_name = function() return "get_" .. n end, call = function(_, o) return o.v[n] end }, { call = function(_, o, v) o.v[n] = v o.sets = (o.sets or 0) + 1 end } }
    end
    local function leg(v) local o = { v = v, get_type_definition = function() end, call = function() return "pie" end } o.add_ref = function() return o end return o end
    S.leg1 = leg({ GroundFilter = "a", RayCastInterval = 1, RayCastSkipByDistance = true, WallLimitAngle = 40.0, BlendRate = 1.0 })
    S.leg2 = leg({ GroundFilter = "b", RayCastInterval = 4, RayCastSkipByDistance = true, WallLimitAngle = 70.0, BlendRate = 0.5 })
    S.foot = { 0.1, 0.1 }
    local function who(i)
        local tr = { call = function(_, m)
            if m == "get_Position" then return { x = 0, y = 0, z = 0 } end
            return { add_ref = function(j) return j end, call = function() return { x = 0, y = S.foot[i], z = 0 } end }
        end }
        tr.add_ref = function() return tr end
        local go = { id = 100 + i, call = function(_, m) if m == "get_Components" then return end return tr end, leg = S["leg" .. i], ["offline.WwiseWeaponMotionSequence"] = { id = 200 + i } }
        return { id = i, call = function(_, m) if m == "get_GameObject" then return go end return true end }
    end
    C.p1, C.p2 = who(1), who(2)
    S.at = { x = 0, y = 1.6, z = 0 }
    local tr = { call = function(_, m, v) if v then S.at = v else return S.at end end }
    tr.add_ref = function() return tr end
    local go = { call = function(_, m) if m == "get_Valid" then return true elseif m == "get_Name" then return "oido" end return tr end }
    go.add_ref = function() return go end
    local e = { id = 50, call = function() return go end, get_field = function() return nil end, get_type_definition = function() return { get_full_name = function() return "offline.SoundListenerController" end } end }
    local all = { get_elements = function() return { e } end }
    local feet, measure, listen, voices = assert(load(BODY, "body"))(C, gun, "offline.", { info = function(s) lines[#lines + 1] = s end }, { typeof = function(t) return t end, to_int64 = function(v) return v end, to_ptr = function(v) return v end,
            find_type_definition = function(t) return { get_method = function(_, m) return t .. "::" .. m end } end, hook = function(m, pre, post) S[m] = { pre = pre, post = post } end },
        function(g, t) return t == "via.motion.IkLeg" and g.leg or g[t] end, function(o) return o and o.id or o == go and 7 or 0 end, function(c) return c ~= nil end, function(_, f, ...) return f(...) end,
        function() return list end, function(v) return type(v) == "table" and v or nil end, function() return { call = function() return all end } end, function() return { id = 9 } end, { on = true },
        { new = function(x, y, z) return { x = x, y = y, z = z } end }, math.max, math.min, math.abs, math.sqrt, { get_id = function() return S.thread or 1 end, get_hook_storage = function() return S end })
    S.voices, S.gun = voices, gun
    S.tick = function() C.n = C.n + 1 if S.game then S.at = { x = S.cam1.x, y = S.cam1.y, z = S.cam1.z } end listen() end
    return S, C, feet, measure, lines
end
do
    local S, _, feet, measure, lines = scene()
    feet()
    local v = S.leg2.v
    check(v.GroundFilter == "a" and v.RayCastInterval == 1 and v.WallLimitAngle == 40 and v.RayCastSkipByDistance == false and v.BlendRate == 0.5, "player 2's feet end up with player 1's settings")
    local n = S.leg2.sets
    for _ = 1, 5 do feet() end
    check(S.leg2.sets == n and S.leg1.v.RayCastSkipByDistance == true, "it does not write them again and leaves player 1 alone")
    for i = 1, 900 do S.foot[2] = i % 100 == 0 and 0.4 or 0.1 measure() end
    check(table.concat(lines, "\n"):find("player 1 height 0.10 m, jump 0.000, sudden 0; player 2 height 0.40 m, jump 0.300, sudden 34"), "it measures the sharp jumps of the feet")
end
do
    local S, C = scene()
    for _ = 1, 200 do S.tick() end
    check(math.abs(S.at.x - 1) < 0.01, "it listens from between both cameras")
    S.game = false
    for _ = 1, 200 do S.tick() end
    check(math.abs(S.at.x - 1) < 0.01, "if the game does not move it, it does not drift")
    S.game, C.view2.x = true, 40
    for _ = 1, 200 do S.tick() end
    check(math.abs(S.at.x - 3) < 0.01, "with the players far apart it stays within 3 metres")
end
do
    local S = scene()
    S.voices()
    local seq, ask = S["offline.WwiseWeaponMotionSequence::lateUpdate"], S["offline.EquipmentManager::getMainWeaponForMotionSequence"]
    local function sound(who, on)               -- which weapon the animation of each one sounds with
        S.thread = on or 1
        seq.pre({ 0, who })
        local w = ask.post(77)
        seq.post(0)
        return w
    end
    local before = sound(202)
    local gun = { id = 9, call = function() return { id = 88, call = function() end } end }
    S.gun.ok, S.gun.arm = true, gun
    check(before == 0 and sound(202) == 88 and sound(201) == 77, "player 2's animation sounds with their weapon and player 1's with theirs")
    seq.pre({ 0, 202 })
    S.thread = 2
    local other = ask.post(77)
    S.thread = 1
    check(other == 77 and sound(201) == 77 and ask.post(77) == 77, "another thread does not get mixed in and nothing stays stuck")
end
do
    local bits, ord = { no = 0 }, { pre = 0, pet = 0 }
    bits.call = function(_, m, v) if v then bits.no = v end return bits.no end
    ord.call = function() return bits end
    ord.get_field = function(_, k) return ord[k] end
    ord.set_field = function(_, k, v) ord[k] = v end
    local C = { ord = ord, order = 16, act = 4 }
    local insist = assert(load(ORDER, "orden"))(C, 4)
    local shots, wait = 0, 0
    for _ = 1, 70 do                            -- an animation that forbids attacking for 6 frames after each shot
        if wait > 0 then wait = wait - 1 bits.no = bits.no | 4 end
        insist()
        if ord.pre == 4 then shots = shots + 1 wait = 6 end
    end
    check(shots == 10 and ord.pet == 16, "respects the rate set by the animation: " .. shots .. " shots in 70 frames")
    C.act = 0
    insist()
    check(ord.pre == 0, "letting go of R2 stops the attack")
end
-- A pretend game where shots sound by tag: player 1's pistol works by itself and player 2's body lacks the part.
local function range(o)                         -- o: "none" the tag never reaches player 2, "alone" it does, "mute" the tag makes no sound
    local lines, S, C, gun, heard = {}, {}, { n = 0 }, { shots = 0, ok = true, ty = 21 }, {}
    local next_id, heardof = 0, { [1] = 0, [2] = 0 }
    local function thing(t) next_id = next_id + 1 t.id = next_id t.add_ref = function() return t end return t end
    local function list(t) return { items = t, call = function() return #t end } end
    local function box(who, has)
        local b = thing({})
        b.call = function(_, m, v)
            if m:find("^exists") then return has[v] == true end
            heardof[who] = heardof[who] + 1
            S["offline.WwiseContainerApp::onTriggered"].pre({ 0, b, 0, { call = function() return v end }, v, 0 })
        end
        return b
    end
    local rows = list({ { call = function(_, m) return m == "get_TagGroup" and "Weapon" end, get_field = function() return list({ { call = function(_, m) return ({ get_TagFrom = "", get_TagTo = "Shoot", get_TriggerName = "play_shot" })[m] end, get_field = function() end } }) end } })
    local boxes = { box(1, { [500] = true }), box(2, { [500] = true, play_shot = true }) }
    local function hand(who)
        local h = thing({ rows = who == 1 and rows or nil, cond = who == 1 and { { "Weapon", "WP0000" }, { "Owner", "Player" } } or {}, tag = 7 })
        h.get_field = function(_, f)
            if f == "TagGroupList" then return h.rows elseif f == "UserDataList" then return h.data or "datos" elseif f == "ConditionElementList" then
                local t = {} for i, c in ipairs(h.cond) do t[i] = { get_field = function(_, k) return k == "ConditionGroup" and c[1] or c[2] end } end return list(t)
            end
            return nil
        end
        h.set_field = function(_, f, v) h.data = v end
        h.call = function(_, m, a, b, c, d)
            if m == "getTagHash" then return h.tag elseif m == "updateTag" then h.tag = b
            elseif m == "loadFromUserData" then h.rows = h.data and rows
            elseif m == "setCondition" then h.cond[#h.cond + 1] = { a, b }
            elseif m:find("^setTag") then
                S["offline.WwiseTagWeaponTrigger_v2::setTag(System.String, System.String, System.UInt32, System.UInt32)"].pre({ 0, h, a, b, c, d })
                local from = h.tag
                h.tag = d
                if h.rows and from == 7 and not (o == "mute" and who == 2) then boxes[who]:call("trigger", 500) end
            end
        end
        return h
    end
    local hands = { hand(1) }
    local function who(i)
        local wgo = thing({ ["offline.WwiseContainerApp"] = boxes[i] })
        local arm = thing({}) arm.call = function(_, m) return m == "get_GameObject" and wgo or boxes[i] end
        local go = thing({ ["offline.WwiseTagWeaponTrigger_v2"] = hands[i] })
        -- asking for the general class also finds the one of the weapon, which derives from it
        go.call = function() hands[i] = hand(i) go["offline.WwiseTagWeaponTrigger_v2"], go["offline.WwiseTagTrigger_v2"] = hands[i], hands[i] return hands[i] end
        local eq = thing({}) eq.call = function() return arm end
        return { arm = arm, call = function(_, m) if m == "get_GameObject" then return go elseif m == "get_Equipment" then return eq elseif m == "get_EquipWeaponType" then return i == 1 and 1 or 21 end return true end }
    end
    C.p1, C.p2 = who(1), who(2)
    local types = { ["offline.EquipmentDefine.WeaponType"] = { WP0000 = 1, WP2000 = 21 } }
    local sdk = { typeof = function(t) return t end, to_int64 = function(v) return v end, to_managed_object = function(v) return v end, hook = function(m, pre) S[m] = { pre = pre } end,
        find_type_definition = function(t) return { get_method = function(_, m) return t .. "::" .. m end, get_fields = function()
            local f = {} for n, v in pairs(types[t]) do f[#f + 1] = { is_static = function() return true end, get_data = function() return v end, get_name = function() return n end } end return f end } end }
    local bang, look = assert(load(NOISE, "ruido"))(C, gun, heard, "offline.", { info = function(l) lines[#lines + 1] = l end }, sdk, function(g, t) return g[t] end, function(v) return v end,
        function(n, f, ...) local ok, e = pcall(f, ...) if not ok then error(n .. ": " .. tostring(e)) end return e end,
        function(l, f) for i, v in ipairs(l and l.items or {}) do if f(v, i - 1) then return v end end end, function(v) return type(v) == "table" and v or nil end, function() return C.p2.arm end)
    local function step(a, b)                   -- one frame: player 1 fires, player 2 fires
        C.n = C.n + 1
        if C.n % 60 == 30 then look() end
        if a then heard.fired = C.n hands[1].tag = 7 hands[1]:call("setTag", "Weapon", "Shoot", 70, 71) end
        if b then gun.shots = gun.shots + 1 if o == "alone" then hands[2].tag = 7 hands[2]:call("setTag", "Weapon", "Shoot", 70, 71) end end
        bang()
    end
    return step, heardof, lines, hands, C
end
for _, c in ipairs({ { "none", 1, 1 }, { "alone", 1, 1 }, { "mute", 0.7, 1 } }) do
    local step, n, lines, hands = range(c[1])
    for _ = 1, 150 do step() end
    for i = 1, 60 do step(i % 20 == 1) end
    for i = 1, 420 do step(false, i % 7 == 1) end
    for _ = 1, 10 do step() end
    local out = table.concat(lines, "\n")
    check(n[1] == 3 and n[2] >= 60 * c[2] - 1 and n[2] <= 60 * c[3] and not out:find("ERROR"), string.format("noise of the shot, tag '%s': %d noises in 60 shots", c[1], n[2]))
    if c[1] == "none" then
        local cond = {} for _, x in ipairs(hands[2].cond) do cond[x[1]] = x[2] end
        check(cond.Weapon == "WP2000" and cond.Owner == "Player" and #hands[2].cond == 2, "the new part knows which weapon it carries")
    end
end
do
    local step, n, lines = range("none")        -- player 1 has never fired yet
    for _ = 1, 150 do step() end
    for i = 1, 420 do step(false, i % 7 == 1) end
    check(n[2] >= 40, "without shots of player 1 it uses the name in the table: " .. n[2] .. " noises in 60 shots")
end
-- Pretend enemies: each one keeps who it looks for; the last request to find wins, as in the game.
local function street(foes)
    local lines, pre = {}, nil
    local C = { n = 0 }
    local function body(id, x, z)
        local tr = { x = x, z = z } tr.call = function(_, m) return m == "get_AxisZ" and { x = tr.zx or 0, y = 0, z = tr.zz or 1 } or { x = tr.x, y = 0, z = tr.z } end
        local go = { id = id, tr = tr, call = function() return tr end } go.add_ref = function() return go end
        return go
    end
    local g1, g2 = body(1, 0, 0), body(2, 10, 0)
    local function person(g) return { jack = false, call = function(p, m) if m == "get_GameObject" then return g elseif m == "get_IsJack" or m == "get_IsJackFromEnemy" then return p.jack elseif m == "get_JackDominator" then return { call = function() p.jack = false p.freed = true end }
        elseif m == "get_StayArea" then return { call = function() return 7 end } end return true end } end
    C.p1, C.p2, C.tr2 = person(g1), person(g2), g2.tr
    local list = {}
    for i, f in ipairs(foes) do
        local g = body(10 + i, f.x, f.z or 0) g.tr.zx, g.tr.zz = f.zx, f.zz
        local hc = { id = 100 + i, add_ref = function(o) return o end } f.hc = hc
        function hc.call(_, m, who, why)
            if m == "get_IsFindTarget" then return f.target ~= nil end
            if m == "find" then
                local args = { 0, hc.id, who.id, why }
                pre(args) f.target = args[3] f.finds = (f.finds or 0) + 1
            elseif m == "lose" and f.target == who.id then f.target = nil end
        end
        f.go = g
        f.flag, f.e = 0, 500 + i
        f.area = { id = 700 + i, ban = true, let = false, call = function() return false end }
        function f.area.add_ref(o) return o end
        function f.area.get_field(o, n) return o[n:find("Restrict") and "ban" or "let"] end
        function f.area.set_field(o, n, v) o[n:find("Restrict") and "ban" or "let"] = v end
        local flags = { add_ref = function(s) return s end, read_dword = function() return f.flag end, write_dword = function(_, at, v) assert(at == 0x10) f.flag = v end }
        -- its placement: the zones that start and end its role, the ones it guards, and whether seeing someone is enough to end it
        local function keep(o) o.add_ref = function() return o end return o end
        local function zone(z) return z and { call = function(_, m, at) assert(m == "isInside") return (at.x - z[1]) ^ 2 + at.z ^ 2 < z[2] ^ 2 end } end
        local function optional(z) return { call = function(_, m) if m == "get_Valid" then return z ~= nil end return zone(z) end } end
        f.ctx = keep({ ActionStartZone = optional(f.begins), ActionEndZone = optional(f.ends), ActionEndOnFinded = f.finded == true, ForceActionStartFlag = false, ForceActionEndFlag = f.forced == true })
        function f.ctx.get_field(o, n) return o[n] end
        function f.ctx.set_field(o, n, v) assert(o[n] ~= nil) o[n] = v end
        local param = keep({ get_field = function(_, n) return n == "CommonContextParam" and f.ctx or nil end })
        function param.call(_, m)
            if m == "get_UseTerritoryZone" then return f.guards ~= nil end
            return { get_elements = function() local all = {} for k, z in ipairs(f.guards) do all[k] = zone(z) end return all end }
        end
        local own = keep({ call = function() return f.pattern or 16 end })
        local think = { id = 800 + i, get_type_definition = function() return { get_full_name = function() return f.kind or "offline.enemy.em0000.Em0000Think" end } end }
        function think.call(_, m) return m == "get_UniqueBaseParam" and own or f.area end
        local roam = { id = 900 + i }
        list[i] = keep({ id = f.e, home = true })
        list[i].call = function(_, m)
            if m == "get_ConditionFlagsField" then return flags elseif m == "get_HateController" then return hc elseif m == "get_GameObject" then return g
            elseif m == "get_Think" then return think elseif m == "get_CommonParam" then return param elseif m == "get_LoiteringController" then return roam elseif m == "get_IsLive" then return not f.dead
            elseif m == "get_LOD" then return 0 end
            return true
        end
        list[i].get_field = function(o) return o.home end
        list[i].set_field = function(o, _, v) o.home = v end
        f.o = list[i]
    end
    local up, down, kept
    thread = { get_hook_storage = function() return kept end }
    local hooks, scenery = {}, {}
    for i, f in ipairs(foes) do scenery[f.e] = list[i] end
    function C.level(f, own) kept = {} C.lod[1]({ 0, 1, f.e }) return C.lod[2](own) end       -- the distance level it ends up with; own: the game's
    function C.leave(i) table.remove(list, i) end
    C.hooks, C.scenery, C.rooms = hooks, scenery, {}      -- C.rooms: who is in a safe room
    local sdk = { hook = function(m, f, g) if m == "update" then up, down = f, g elseif m == "getLOD" then C.lod = { f, g } elseif m == "updateRestrictArea()" then C.zone = { f, g } elseif m == "find" then pre = f else hooks[m] = { f, g } end end, to_int64 = function(v) return v end, to_ptr = function(v) return v end,
        PreHookResult = { SKIP_ORIGINAL = "skipped" }, to_managed_object = function(v) return scenery[v] end,
        find_type_definition = function() return { get_method = function(_, m) return m == "getCategory" and { call = function() return C.cat() end } or m == "get_PlayerInSafeRoom" and { call = function() return C.rooms[1] == true end } or m end } end }
    function C.ask(m, ret, ...) kept = {} local skip = hooks[m][1]({ 0, ... }) return skip or hooks[m][2] and hooks[m][2](ret) end       -- the game calls that method and gets this answer
    local wall = {}
    local step, grab, hunt = assert(load(HUNT, "persecucion"))(C, "offline.", { info = function(l) lines[#lines + 1] = l end }, sdk, function(v) return v and v.id or 0 end,
        function(l, f) for i, v in ipairs(l) do if f(v, i - 1) then return v end end end, function(v) return type(v) == "table" and v or nil end, function() return wall.on and 0.3 or 1 end, function(n) return { call = function(_, m) if m == "isSafeRoom" then return C.rooms[2] == true end return list end } end, math.abs, math.sqrt, math.max,
        function(name, f, ...) local ok, v = pcall(f, ...) if ok then return v end lines[#lines + 1] = "ERROR " .. name .. ": " .. tostring(v) end)
    local function run(n, forced)               -- forced: the game makes them look for player 1 on every frame
        for _ = 1, n do
            C.n = C.n + 1
            if forced then for _, f in ipairs(foes) do f.hc:call("find", g1, 5) end end
            if C.n % 10 == 5 then step() grab() end
            for _, f in ipairs(foes) do
                kept = {} up({ 0, f.e }) f.flag = 4 | (f.role or 0) down()       -- the game clears their area flag on every frame
                if f.guards then
                    f.o.home = false                                             -- and only looks for player 1 in the zone it guards
                    C.ask("lateUpdate", nil, f.e)
                    if not f.o.home then f.target = nil end
                end
                if f.role and (f.role & 0x200) ~= 0 and f.ctx.ForceActionEndFlag then f.role, f.up = f.role & ~0x200, C.n end
            end
        end
    end
    return run, g1, g2, wall, C, lines, hunt
end
do
    local f = { { x = 2, target = 1 }, { x = 8, target = 1 }, { x = 9, kind = "offline.escape.enemy.em9000.EsEm9000Think", target = 1 }, { x = 14, zx = 1, zz = 0 }, { x = 14, zx = -1, zz = 0 } }
    local run, g1, g2, _, C = street(f)
    run(60, false)
    check(f[1].target == 1 and f[2].target == 2 and f[3].target == 1, "each enemy chases the closest one, and the bosses player 1")
    check(f[1].flag == 4 and f[2].flag == 6 and f[3].flag == 4, "the ones after player 2 keep the flag of their area, and the others do not")
    check(f[4].target == nil and f[5].target == 2, "one that is not after them only reacts when they are in front")
    for i = 1, 3 do C.zone[1]({ 0, f[i].area.id }) C.zone[2]() end
    check(C.level(f[1], 2) == 0 and C.level(f[2], 2) == 0 and C.level(f[3], 2) == 0, "enemies less than 60 metres from player 2 move smoothly, bosses too")
    g2.tr.x = 90 run(20, false) check(C.level(f[1], 2) == 0, "and the ones that player 1 can have in sight")
    f[1].go.tr.x = -70 run(20, false) check(C.level(f[1], 2) == 2, "the ones far from both, as the game likes") f[1].go.tr.x = 2 g2.tr.x = 10 run(10, false)
    check(f[1].area.ban and not f[2].area.ban and f[2].area.let and f[3].area.ban, "and they can move even if player 1 is in another area")
    run(120, true)
    check(f[1].target == 1 and f[2].target == 2 and f[3].target == 1, "even if the game makes them look for player 1")
    g2.tr.x = -30
    run(60, true)
    check(f[2].target == 1 and f[5].target == 1, "if player 2 walks away they go back to player 1")
end
do                                              -- dying
    local f = { { x = 40 }, { x = 45 }, { x = 41, dead = true }, { x = 50 } }
    local run, _, g2, _, C, lines, hunt = street(f)
    run(30) check(C.level(f[1], 3) == 0 and C.level(f[3], 3) == 3, "one that was dead already is left to the game")
    f[1].dead = true check(C.level(f[1], 3) == 0, "one that dies far from player 1 is still animated on every frame")
    run(20) check(C.level(f[1], 3) == 0 and hunt.list[f[1].hc.id] == nil and not hunt.on2[f[1].e], "also once it is no longer followed")
    run(60) check(table.concat(lines, "\n"):find("Em0000Think died 40.0 m from 1 and 30.0 m from 2: distance level 0", 1, true), "it is written down once")
    local n = #lines run(200) check(#lines == n or not table.concat(lines, "\n", n + 1):find("died"), "and only once")
    run(800) check(C.level(f[1], 3) == 0, "until it has finished falling") run(200) check(C.level(f[1], 3) == 3, "and then it is up to the game again")
    f[2].dead = true run(20) check(C.level(f[2], 3) == 0, "each one has its own time") f[2].dead = nil run(20) f[2].dead = true run(1100) check(C.level(f[2], 3) == 0, "and if it got up again, it starts over")
    f[4].dead = true run(20) C.leave(4) run(20) check(C.level(f[4], 3) == 3 and next(hunt.lod) ~= nil, "one that is no longer there is forgotten")
    -- the game clears them away behind player 1's camera
    local o = f[1].e
    f[1].go.tr.x = 14 C.view2 = { x = 8, y = 1.6, z = 0, fx = 1, fy = 0, fz = 0 } C.n = C.n + 10
    check(C.ask("CheckOutOfViewForDead", 1, o) == 0, "a body that player 2 is looking at is not cleared away") C.view2.fx = -1 check(C.ask("CheckOutOfViewForDead", 1, o) == 0, "looked at again a moment later") C.n = C.n + 10
    check(C.ask("CheckOutOfViewForDead", 1, o) == 1, "with their back to it, it is") check(C.ask("CheckOutOfViewForDead", 0, o) == 0, "and the ones in front of player 1 never are")
    C.view2.fx = 1 f[1].go.tr.x = 60 C.n = C.n + 10 check(C.ask("CheckOutOfViewForDead", 1, o) == 1, "nor does it count from far away") f[1].go.tr.x = 14 f[1].dead = nil C.n = C.n + 10 check(C.ask("CheckOutOfViewForDead", 1, o) == 1, "with the living the game does as it likes")
    f[1].dead = true C.n = C.n + 10 hunt.forget() check(C.ask("CheckOutOfViewForDead", 1, o) == 1 and next(hunt.lod) == nil, "and once player 2 is gone")
    check(not table.concat(lines):find("ERROR"), "without errors")
end
do                                              -- the ones in a role: leaning on a car, eating, sitting
    local f = { { x = 30, role = 0x200, ends = { 12, 5 } }, { x = 30, role = 0x200, ends = { 40, 5 } }, { x = 17, zx = -1, zz = 0, role = 0x200, finded = true },
        { x = 14, zx = -1, zz = 0, role = 0x200 }, { x = 14, zx = -1, zz = 0, role = 0x300 }, { x = 14, zx = -1, zz = 0, role = 0x200, pattern = 8 }, { x = 30, role = 0x200, begins = { 12, 5 } } }
    local run, _, g2, _, C, lines, hunt = street(f)
    run(60)
    check(f[1].up ~= nil and f[1].ctx.ForceActionEndFlag == false, "one in a role gets up when player 2 walks into its zone, and its mark goes back to how it was")
    check(f[2].up == nil and f[2].ctx.ForceActionEndFlag == false, "if they are out of its zone it stays as it is")
    check(f[3].up ~= nil and f[3].target == 2, "one that waits until it sees someone gets up when it sees player 2, and chases them")
    check(f[7].ctx.ForceActionStartFlag == true, "the zone that starts a role counts too")
    check(f[4].up == nil, "one that waits for something else is given some time")
    run(120)
    check(f[4].up ~= nil and f[4].up > 120 and f[4].target == 2, "if player 2 stays next to it, it gets up")
    check(f[5].up == nil and f[6].up == nil, "but not the ones stuck to something or the ones coming through a window")
    g2.tr.x = -60 run(40)
    check(f[7].ctx.ForceActionStartFlag == false, "leaving the zone takes the mark off")
    g2.tr.x = 10 run(40)
    check(f[7].ctx.ForceActionStartFlag == true, "and coming back puts it on")
    hunt.forget()
    check(f[7].ctx.ForceActionStartFlag == false and next(hunt.list) == nil and next(hunt.mind) == nil, "when player 2 goes nothing is left marked")
    check(not table.concat(lines):find("ERROR"), "without errors")
end
do
    local f = { { x = 30, role = 0x200, ends = { 12, 5 }, forced = true } }
    f[1].role = 0
    local run = street(f)
    run(60)
    check(f[1].ctx.ForceActionEndFlag == true, "what the game had marked by itself is not touched")
end
do                                              -- the ones that guard a zone, and player 1 far away
    local f = { { x = 60, zx = -1, zz = 0, guards = { { 200, 2 }, { 50, 15 } } }, { x = 44, zx = 1, zz = 0, guards = { { 0, 5 } } } }
    local run, _, g2, _, C, lines = street(f)
    g2.tr.x = 50 run(120)
    check(f[1].target == 2 and f[1].o.home == true, "with player 2 in the zone it guards it thinks and goes after them, even if player 1 is far away")
    check(f[2].target == nil and f[2].o.home == false, "with player 2 out of its zone it goes on with its own")
    g2.tr.x = 30 run(60)
    check(f[1].target == nil and f[1].o.home == false, "once they leave the zone it goes back to its place")
    check(not table.concat(lines):find("ERROR"), "without errors here either")
end
do
    local f = { { x = 45, zx = -1, zz = 0 } }
    local run, _, g2 = street(f)
    g2.tr.x = 30 run(60)
    check(f[1].target == 2, "it notices player 2 at 15 metres with player 1 at 45")
    g2.tr.x = 100 run(60)
    check(f[1].target == nil, "and when it loses them it does not go for player 1, who is far away")
end
do                                              -- player 1 in a safe room
    local f = { { x = 12, target = 2 }, { x = 1, target = 1 } }
    local run, _, _, _, C = street(f)
    run(60)
    check(C.ask("isValidAttackTarget", 0, 801) == 0, "whether they can attack is up to the game")
    C.rooms[1] = true run(20)
    check(C.ask("isValidAttackTarget", 0, 801) == 1 and C.ask("isValidAttackTarget", 0, 802) == 0, "with player 1 in a safe room the ones after player 2 still attack")
    check(C.ask("onChangePlayerSafeRoom", nil, 901) == "skipped" and C.ask("onChangePlayerSafeRoom", nil, 902) == nil, "and they do not walk away")
    C.rooms[2] = true run(20)
    check(C.ask("isValidAttackTarget", 0, 801) == 0 and C.ask("onChangePlayerSafeRoom", nil, 901) == nil, "with both players inside, the game decides")
end
do                                              -- the ones that are only part of the scenery
    local run, _, g2, _, C, _, hunt = street({})
    local at = { x = 30, y = 0, z = 0 }
    local tr = { call = function() return at end }
    local go = { call = function() return tr end }
    C.scenery[1600] = { call = function() return go end }
    check(C.ask("calcDistanceLevel", 4, 1600) == 4, "the scenery stays as it is until player 2 is there")
    run(20)
    check(C.ask("calcDistanceLevel", 4, 1600) == 0, "the zombies of the scenery move smoothly near player 2")
    check(C.ask("calcDistanceLevel", 0, 1600) == 0, "and near player 1, as always")
    at.x = 80 run(40)
    check(C.ask("calcDistanceLevel", 4, 1600) == 4, "far from both, as the game likes")
    hunt.forget() at.x = 10 check(C.ask("calcDistanceLevel", 4, 1600) == 4, "and also once player 2 is gone")
end
do
    local f = { { x = 14, zx = 1, zz = 0 } }
    local run, _, _, wall, C = street(f)
    wall.on = true C.shot_at = 0 run(40)
    check(f[1].target == nil, "behind a wall it does not hear them")
    wall.on = false run(40)
    check(f[1].target == 2, "one with its back turned turns around if they fire nearby")
end
do                                              -- freeing the one who is grabbed
    local f = { { x = 1, target = 1 } }
    local run, _, _, _, C, lines = street(f)
    run(30)
    local hp, freed, cat = 500, 0, 0
    local foe = { id = f[1].e, call = function() return { call = function() return hp end } end }
    local dom = { call = function(_, m) if m == "rejectSelf" then freed = freed + 1 return end return { call = function() return foe end } end }
    C.p1 = { jack = true, call = function(p, m) if m == "get_IsJackFromEnemy" then return p.jack elseif m == "get_JackDominator" then return dom end end }
    C.p2 = { call = function(_, m) return m ~= "get_IsJackFromEnemy" and cat end }
    C.cat = function() return cat end
    for i = 1, 3 do C.rescue() hp = hp - 40 C.rescue() if i == 2 then check(freed == 0, "two pistol shots do not free them") end end
    check(freed == 1, "the third one does")
    C.rescue() hp = hp - 40 C.rescue() check(freed == 1, "and it does not ask again")
    C.p1.jack = false C.rescue() C.p1.jack = true cat = 1 C.rescue() hp = hp - 200 C.rescue()
    check(freed == 2, "with the shotgun one is enough")
    foe.id = 999 C.p1.jack = false C.rescue() C.p1.jack = true C.rescue() hp = hp - 200 C.rescue()
    check(freed == 2, "a boss does not let go after one shotgun shot") C.rescue() hp = hp - 200 C.rescue() check(freed == 3, "it does after two")
    C.p1.jack = false C.rescue() C.p1.jack = true cat = 0 for _ = 1, 12 do C.rescue() hp = hp - 40 C.rescue() end check(freed == 3, "never with the pistol")
    hp = hp - 600 C.rescue() check(freed == 4, "with an explosion it does")
end
do                                              -- changing weapon: the game's own order, and without animation if it is not followed
    local function hand(obeys, ready)
        local C, gun, N, sets, steps = { n = 100 }, { ty = 30, swap = { t = 100, old = 21 } }, "", {}, 0
        local on, got, asked = 21, ready, 0
        local eq = { call = function(_, m, v) if m == "getWeapon(offline.EquipmentDefine.WeaponType)" then return {} else sets[m] = v end end }
        C.p2 = { call = function(_, m) if m == "get_Equipment" then return eq elseif m == "get_EquipWeaponType" then return on elseif m == "get_IsJack" then return C.jack == true end end }
        local dm = { call = function(_, m) if m == "hasMotionResource" then return got end asked = asked + 1 end }
        assert(load(SWAP, "cambio"))(C, gun, N, { info = function() end }, function(v) return type(v) == "table" and v or nil end, function() return dm end, function() return "0:x" end)
        local orders = 0
        local function run(n) for _ = 1, n do C.n = C.n + 1 local o = C.swap(function() steps = steps + 1 end) if o == 16 then orders = orders + 1 if obeys and sets.set_MainType then obeys = obeys - 1 if obeys <= 0 then on = 30 end end end end return orders, steps, asked end
        return run, C, gun, sets, function() got = true end
    end
    local run, C, gun, sets, load_it = hand(2, false)
    local o, st, asked = run(5) check(o == 0 and asked == 1 and not sets.set_MainType, "waits for the motions of the new weapon with the old one in hand")
    load_it() o, st = run(10) check(o == 2 and st == 1 and sets.set_MainType == 30 and not gun.swap and C.swaps == 1, "gives the order to change and goes on once the game puts it in the hand")
    run, C, gun = hand(nil, true) o, st = run(60)
    check(st == 1 and not gun.swap and o >= 6 and o <= 12 and not C.plain, "if it is not followed, puts it there without animation")
    gun.swap = { t = C.n, old = 21 } run(60) check(C.plain == true, "and the second time it does not even try")
    run, C, gun = hand(nil, true) run(3) C.jack = true o, st = run(1) check(st == 1 and not gun.swap, "a grab cuts it")
end
do
    local f = { { x = 8, target = 1 } }
    local run, g1, _, wall, C = street(f)
    wall.on = true
    run(60, true)
    check(f[1].target == 1, "with a wall in between it does not change")
    wall.on = false
    run(60, true)
    f[1].hc:call("find", g1, 2)
    run(30, false)
    check(f[1].target == 1, "if player 1 hits it, it goes for player 1")
    C.p2.jack = true
    run(300) local early = C.p2.freed
    run(90)
    check(not early and C.p2.freed, "a grab that never ends is let go after 6 seconds")
end
do  -- recoil: the shot layer is only weakened for the weapon that needs it, and given back
    local function range(cat, ty, bend, overwritten)
        local C, gun, lines = { n = 0, hold = true }, { ok = true, ty = ty, cat = cat, shots = 0, h = 30 }, {}
        local L = { rate = 1, jumps = 0 }
        local node = { call = function() return "Hold_Shoot" end }
        local layer = { call = function(_, m, v)
            if m == "get_BlendRate" then return L.rate elseif m == "set_BlendRate" then L.rate = v
            elseif m == "set_Frame" then L.jumps = L.jumps + 1 elseif m == "get_HighestWeightMotionNode" then return node
            elseif m == "get_EndFrame" then return 40 end return 0 end }
        local motion = { call = function(_, m) if m == "getLayerCount" then return 6 end return layer end }
        C.p2 = { call = function(_, m) if m == "get_Motion" then return motion end return C.jack == true end }
        local step = assert(load(RECOIL, "retroceso"))(C, gun, { info = function(s) lines[#lines + 1] = s end }, function(v) return v end, math.abs, math.min,
            function() return C.n - (gun.last or -99) < 20 and bend(L) or 1 end, math.max, math.pi, "offline.", function(_, f, ...) return f(...) end)
        local function run(k) for _ = 1, k do C.n = C.n + 1 step() if overwritten then L.rate = 1 end end end
        local function shoot() gun.shots, gun.last = gun.shots + 1, C.n run(80) end
        run(5)
        return L, C, gun, run, shoot, lines
    end
    local L, C, _, run, shoot = range(1, 12, function(l) return 1 - l.rate / 1.5 end)
    check(L.rate == 0.6, "with the shotgun it lowers the strength before the first shot")
    shoot() check(L.rate == 0.3, "if it still strays it lowers it more")
    shoot() shoot() check(L.rate == 0.3 and L.jumps == 0, "and if that is enough it stays there")
    C.jack = true run(1) check(L.rate == 1, "a grab gives it back")
    C.jack = nil run(1) C.hold = false run(70) check(L.rate == 1, "lowering the weapon gives it back")
    L, _, _, _, shoot = range(1, 12, function() return 0.1 end)
    shoot() shoot() shoot() shoot() check(L.jumps > 0, "if nothing is enough it skips the motion")
    L, _, _, _, shoot = range(0, 3, function() return 0.97 end)
    shoot() shoot() check(L.rate == 1 and L.jumps == 0, "a pistol that aims well is not touched")
    L, _, _, _, shoot = range(2, 21, function() return 0.1 end)
    shoot() shoot() check(L.rate == 1 and L.jumps == 0, "rifles are not touched")
    local _, _, _, _, again, lines = range(1, 12, function() return 0.95 end, true)
    again() check(table.concat(lines):find("restored the weight [1-9]") ~= nil, "says so if the game restores the strength")
end
local world2
do  -- player 2's life: hits lower it, they go down, they are helped up
    function world2()
        local hooks, W = {}, { me = 0 }
        local C = { n = 1000 }
        local store = {}
        local function person(id, x)
            local p = { id = id, x = x, hp = 1200, inv = true, go = { id = id + 50 } }
            local tr = { call = function() return { x = p.x, y = 0, z = 0 } end } p.tr = tr
            p.go.call = function() return tr end
            p.h = { id = id + 70, call = function(_, m, v)
                if m == "get_DefaultHitPoint" then return 1200 elseif m == "get_CurrentHitPoint" then return p.hp elseif m == "get_Invincible" then return p.inv
                elseif m == "set_CurrentHitPoint" then p.hp = v elseif m == "set_Invincible" then p.inv = v end end }
            p.call = function(_, m)
                if m == "get_GameObject" then return p.go elseif m == "get_HitPointController" then return p.h elseif m == "get_CurrentHitPoint" then return p.hp
                elseif m == "get_JackDominator" then return p.dom elseif m == "get_isStarted" then return true elseif m == "get_IsJackFromEnemy" or m == "get_IsJack" then return p.grab == true end return false end
            p.dom = { call = function(_, m, v) if m == "rejectSelf" then p.grab = nil p.freed = (p.freed or 0) + 1 elseif m == "set_ForbitJack" then p.forbid = v end end }
            return p
        end
        C.p1, C.p2 = person(1, 0), person(2, 10) C.tr2 = C.p2.tr
        local sdk = { PreHookResult = { SKIP_ORIGINAL = "salteado" }, to_int64 = function(v) return v end, to_ptr = function(v) return v end, to_managed_object = function(v) return v end,
            hook = function(m, pre, post) hooks[m] = { pre, post } end, find_type_definition = function() return { get_method = function(_, m) return m end } end }
        local step, life, paint = assert(load(LIFE, "vida"))(C, "offline.", "npc", {}, { info = function() end }, sdk, { get_hook_storage = function() return store end },
            function(v) return v and v.id or 0 end, function(v) return type(v) == "table" and v or nil end, function(_, f, ...) return f(...) end,
            { text = function(t) W.words = (W.words or "") .. t .. "|" end, ellipse = function(_, _, rx, ry, c, _, _, span) W.ring = true W.span = span or W.span if rx <= 0 or ry <= 0 or c < 0 or c > 0xFFFFFFFF then W.bad = true end end, filled_rect = function(_, _, w, _, c) W.boxes = (W.boxes or 0) + 1 if w < 0 or c < 0 or c > 0xFFFFFFFF then W.bad = true end end },
            math.abs, math.max, math.min, math.floor, math.sqrt, { push_font_size = function() end, pop_font_size = function() end, calc_text_size = function(t) return { x = #t * 12 } end })
        function W.run(k) for _ = 1, k do C.n = C.n + 1 step() end end
        function W.hit(d, from, to) return hooks.onHitDamage[1]({ 0, to or 2, { call = function(_, m)
            if m == "get_Damage" then return d elseif m == "get_AttackOwnerObject" then return from or { id = 999 } end return false end } }) end
        function W.kill(h) hooks.checkDead[1]({ 0, h }) return hooks.checkDead[2](1) end
        W.run(200)
        return C, life, W, paint, step
    end
    local C, life, W, paint = world2()
    check(life.now == 1200 and C.p2.inv == false and C.immune == true, "starts with full life and can be hit, and it is remembered that it could not")
    W.hit(300) W.run(5) check(life.now == 900 and C.p2.hp == 1200, "a hit takes life away and the game's own stays full")
    check(W.hit(300, C.p1.go) == "salteado" and W.hit(300, C.p2.go) == "salteado", "the players' shots do nothing to them")
    W.run(5) W.hit(300, nil, 1) W.run(5) check(life.now == 900, "hits on others do not count")
    C.p2.hp = 1150 W.run(5) check(life.now == 850 and C.p2.hp == 1200, "fire or poison take life away too")
    W.hit(100) C.p2.hp = 1199 W.run(1) check(life.now == 750, "a hit is not counted twice")
    check(W.kill(72) == 0 and W.kill(71) == 1, "no attack kills them; it does kill the others")
    C.p1.hp = 500 W.run(2) C.p1.hp = 800 W.run(2) check(life.now == 1050, "if player 1 heals, both heal")
    C.p2.grab = true W.run(200) C.p2.grab = nil W.run(2) check(life.now == 850, "a long grab without a word takes life away too")
    C.p2.grab = true W.run(50) W.hit(100) W.run(100) C.p2.grab = nil W.run(2) check(life.now == 750, "and with a word only what the hit takes")
    W.hit(5000) W.run(2) check(C.down and C.p2.hp > 1, "goes down without the game taking them for dead")
    W.words = "" paint("JILL", "CARLOS") check(W.words:find("CARLOS FUERA DE COMBATE", 1, true) and W.words:find("JILL te puede levantar, o esperá 30 s", 1, true), "both halves say they are down, and for how long")
    check(W.hit(50) == "salteado", "no hits while down")
    C.p1.x = 9 W.run(100) check(C.down ~= nil, "does not get up at once")
    W.run(160) check(not C.down and life.now == 600 and C.p2.hp == 1200, "player 1 next to them helps them up with half the life")
    W.run(130) C.p1.x = -40 W.hit(5000) W.run(1700) W.words = "" paint("JILL", "CARLOS") check(C.down ~= nil and W.words:find("o esperá 2 s", 1, true), "from far away they stay down, and it counts what is left")
    W.run(200) check(not C.down and life.now == 360, "and after half a minute they get up alone")
    __session = { set = { alone = 60 } }        -- what is chosen in the menu
    W.run(130) W.hit(5000) W.run(3500) check(C.down ~= nil, "with a minute chosen in the menu, a minute") W.run(200) check(not C.down, "and no more than that")
    __session.set.alone = 0
    W.run(130) W.hit(5000) W.run(20000) W.words = "" paint("JILL", "CARLOS") check(C.down ~= nil and W.words:find("JILL tiene que venir", 1, true), "never: only player 1 can help them up")
    __session.set.alone = 30 W.run(1) check(not C.down, "if it is changed while they wait, it counts from when they went down") __session = nil
    W.run(130) W.hit(5000) W.run(2) C.p1.x = 9 W.run(100) C.p1.grab = true W.run(300)
    W.words = "" paint("JILL", "CARLOS") check(C.down and life.raise >= 100 and W.words:find("LEVANTANDO A CARLOS", 1, true), "if player 1 is grabbed, the progress is neither lost nor goes on")
    C.p1.grab = nil W.run(60) check(not C.down and life.now == 600, "and once free they finish helping them up")
    W.run(130) W.hit(5000) W.run(2) C.p1.x = 9 W.run(100) C.p1.x = -40 W.run(250) check(C.down and life.raise == 0, "if they walk away, the progress is lost")
    C.p1.x = 9 W.run(160) W.hit(240) W.run(2) for _ = 1, 400 do paint("JILL", "CARLOS") end check(not W.bad, "the bar is always drawn with valid values")
    local before = life.now C.menu = true W.hit(10) W.run(5) check(life.now == before, "nothing happens in the menu")
end
do  -- breaking free: X several times, and a while without being grabbed again
    local C, life, W, paint, step = world2()
    local function run(k, press) for i = 1, k do C.n = C.n + 1 step() C.struggle(press and i % 5 == 0 and 32 or 0) end end
    C.p2.grab = true run(200) W.ring = nil paint("JILL", "CARLOS")
    check(not C.p2.freed and W.ring, "without pressing they do not break free, and the X shows")
    C.p2.grab = nil run(130) C.p2.grab = true
    local now = life.now
    run(45, true) check(C.p2.freed == 1 and not C.p2.grab, "pressing X breaks free")
    for _ = 1, 9 do paint("JILL", "CARLOS") end W.ring = nil for _ = 1, 20 do paint("JILL", "CARLOS") end W.ring = nil paint("JILL", "CARLOS")
    check(not W.ring and not W.bad, "and the X goes away")
    C.fight = 0.5 for _ = 1, 40 do paint("JILL", "CARLOS") end check(math.abs(W.span - 180) < 0.01, "the ring shows the progress") C.fight = nil
    run(2) check(C.p2.forbid == true and life.now == now, "nobody grabs them for a while and no life is lost")
    run(130) check(C.p2.forbid == false and C.fight == nil, "later they can be grabbed again")
    W.hit(5000) run(2) check(C.down and C.p2.forbid == true, "nobody grabs them while down")
    C.p2.grab = true run(100) C.p1.x = 9 run(160) C.p2.grab = nil run(150)
    check(not C.down and life.now == 600, "a grab from before takes no life when they get up")
end
do  -- the angle of camera 2 does not follow player 1's zoom
    local lens = assert(load(LENS, "angulo"))(math.abs)
    for _ = 1, 40 do lens(83.6, false) end
    local top = true
    for i = 1, 60 do top = top and lens(math.max(50, 83.6 - i * 2), i > 2) == 83.6 end
    for i = 1, 20 do top = top and lens(math.min(83.6, 50 + i * 2), false) == 83.6 end
    check(top, "player 2's camera does not zoom in when player 1 aims")
    for _ = 1, 300 do lens(45.5, false) end
    check(lens(82, false) == 83.6, "nor stays zoomed in after a grab or a scene")
    for _ = 1, 130 do lens(70, false) end
    check(lens(70, false) == 70, "but follows a change that stays")
end
do  -- player 2 in front does not lower player 1's weapon; another companion does
    local lines = {}
    local function mark(v) return { v = v, call = function(s, m, x) if m == "set_IsForbidAim" then s.v = x end return s.v end } end
    local function body(id, up) local g = { id = id } g.tr = { call = function(_, m) return m == "get_GameObject" and g or m == "get_Parent" and up or m == "get_Position" and { x = 0, y = 0, z = 0 } or nil end }
        g.call = function(_, m) return m == "get_Transform" and g.tr or m == "get_Name" and "body" end return g end
    local g1, g2 = body(1), body(2)
    local part, other, W = body(3, g2.tr), body(4), { own = mark(true) }
    local work = { call = function(_, m) return m == "get_TargetGameObject" and W.t or m == "get_TargetAimCandidate" and W.c or nil end }
    local ctl = { call = function() return W.c ~= nil and W.c.v end, get_field = function() return work end }
    local C = { n = 0, tr2 = g2.tr, p2 = { call = function() return g2 end } }
    C.p1 = { call = function(_, m) return m == "get_GameObject" and g1 or m == "get_ForbidAimController" and ctl or m == "get_IsHold" and W.aims or false end }
    local sdk = { find_type_definition = function() return { get_method = function() return { call = function() return W.press end } end } end }
    local go = assert(load(LET, "apuntar"))(C, "offline.", { info = function(s) lines[#lines + 1] = s end }, sdk, function(v) return v and v.id or 0 end,
        function(v) return type(v) == "table" and v or nil end, function(g) return g == g2 and W.own or nil end, math.sqrt)
    go() check(W.own.v == false, "the mark that forbids aiming is taken off player 2")
    W.t, W.c = part, mark(true) go() check(W.c.v == false, "also if the mark is on a part of the body")
    W.t, W.c = other, mark(true) go() check(W.c.v == true, "the other companions are not touched")
    W.c = nil W.press = true for _ = 1, 20 do go() end
    local n = 0 for _, l in ipairs(lines) do if l:find("L2 of player 1 without aiming", 1, true) then n = n + 1 end end
    check(n == 1, "logs once why they do not aim")
end
do  -- the shape of the interface on half a screen
    local ids, lines, by = 0, {}, {}
    local function mem(o)                       -- an object with its own memory
        ids = ids + 1 o.id = ids * 4096 by[o.id] = o o.m = o.m or {}
        for _, k in ipairs({ "byte", "dword", "qword", "float" }) do o["read_" .. k] = function(s, a) return s.m[a] or 0 end o["write_" .. k] = function(s, a, v) s.m[a] = v s.w = true end end
        o.get_address = function(s) return s.id end o.add_ref = function(s) return s end
        o.get_type_definition = function(s) return { is_a = function(_, t) return s.is[t] == true end } end
        return o
    end
    local CTL = { ["via.gui.Control"] = true, ["via.gui.TransformObject"] = true }
    local function panel(name, x, y, p) p = p or {}
        local o = mem({ is = CTL, s = { x = 1, y = 1, z = 1 }, kids = {} }) o.m[0x4C] = 8
        o.call = function(s, m, v) if m == "set_Scale" then s.s = v end
            return m == "get_ResolutionAdjust" and p.anchor ~= nil or m == "get_ResAdjustAnchor" and p.anchor or m == "get_ResAdjustScale" and (p.how or 2) or m == "get_ResAdjustCondition" and 0 or m == "get_Name" and name
                or (m == "get_Position" or m == "get_GlobalPosition") and { x = x, y = y } or m == "get_Scale" and s.s or m == "get_Parent" and s.up or m == "get_Component" and s.g or nil end
        return o
    end
    local function kids(o, ...) local last for _, c in ipairs({ ... }) do c.up, c.g = o, o.g if last then last.m[0x38] = c.id else o.m[0x118] = c.id end last = c end end
    local function fill(g, ow, ot)              -- what the engine does at 0x2711d40, with an output of the same shape
        local k = 1920 / ow
        g.m[0x80], g.m[0x84] = ow, ot
        for _, t in ipairs({ 0x90, 0x130 }) do for i = 0, 9 do g.m[t + i * 16], g.m[t + i * 16 + 4] = i == 9 and k or 1, i == 9 and k or 1 end end
        for n = 0, 8 do g.m[0x1D0 + n * 16], g.m[0x1D4 + n * 16] = (n // 3) * 960, (n % 3) * 540 end
    end
    local all = {}
    local function gui(name, o)
        local v, g = mem({ is = { ["via.gui.Control"] = true } }), mem({ is = {} })
        v.g = g v.m[0x1D8], v.m[0x1E0], v.m[0x1E4] = o.world and 1 or 0, 1920, 1080
        g.call = function(_, m) return (m == "get_Valid" or m == "get_Ready") and true or m == "get_View" and v or m == "get_GameObject" and { call = function() return name end } or m == "get_RenderOutputID" and 1 or nil end
        fill(g, 3840, 2160) all[#all + 1] = g
        return g, v
    end
    local bullets, v1 = gui("GUI_RemainingBullet", {}) kids(v1, panel("main", 1700, 900, { anchor = 8 }))
    local edge, v2 = gui("GUI_Purpose", {}) kids(v2, panel("main", 960, 100, { anchor = 3 })) local far = panel("texto", 300, 100) kids(by[v2.m[0x118]], far)
    local ours = gui("re3coop_1", {}) local blood = gui("GUI_BloodFilter", {}) local world3d = gui("GUI_Monitor", { world = true })
    local odd = gui("GUI_Raro", {}) odd.m[0x1D0 + 128] = 55
    local resist, v3 = gui("GUI_ResistAction", {}) local main, x = panel("PanelMain", 0, 0), panel("boton", 960, 720) kids(v3, main) kids(main, x)
    local C = { n = 100 }
    local lists = { ["via.gui.GUI"] = all, ["offline.gui.EsResistActionBehavior"] = { { get_field = function() return main end } } }
    local sdk = { to_ptr = function(q) return q end, to_managed_object = function(q) return by[q] end, typeof = function(n) return n end }
    local function wrap(l) return { get_elements = function() return l or {} end } end
    local errs, searches = 0, 0
    -- What the game keeps of the icons in use: a Dictionary, whose entries are 24 bytes each. An icon hangs its label from itself.
    local book = mem({ is = {} })
    local icons = { get_field = function(_, f) if f == "_count" then return book.n or 0 elseif f == "_entries" then return book end end }
    local function appears(place, filled)                                   -- a new icon with its label, as they are when the game has just made them
        local made = {}
        for j, name in ipairs({ "GUI_FloatIcon", "GUI_ItemInfo" }) do
            local g, v = gui(name, {}) kids(v, panel("main", 1500, 500, { anchor = j == 1 and 4 or 0 }))
            if not filled then for a = 0x80, 0x25C, 4 do g.m[a] = nil end end
            made[j] = { gui = g, v = v }
        end
        for _, o in ipairs(made) do
            local t = { o = o } o.t = t
            o.call = function(_, m) return m == "get_Transform" and t or nil end
            t.call = function(_, m) return m == "get_Child" and o == made[1] and made[2].t or m == "get_GameObject" and o or nil end
        end
        local b = mem({ is = {} }) b.call = function(_, m) return m == "get_GameObject" and made[1] or nil end
        book.m[0x30 + place * 24], book.n = b.id, math.max(book.n or 0, place + 1)
        return made[1].gui, made[2].gui, made
    end
    -- The engine right before drawing: it fills the tables of the ones whose size is not the one of the output.
    local function draws(g) if g.m[0x80] ~= 3840 then fill(g, 3840, 2160) return "filled" end return "kept" end
    assert(load(SHAPE, "forma"))(C, { info = function(s) lines[#lines + 1] = s end }, function(_, f, ...) local ok, e = pcall(f, ...) if not ok then errs = errs + 1 print(e) end end, sdk,
        function() return { call = function(_, _, t) searches = searches + 1 return wrap(lists[t]) end } end, function(o) return o and o.id or 0 end, math.abs, math.min, math.max, { new = function(a, b, c) return { x = a, y = b, z = c } end },
        function(go, t) return t == "via.gui.GUI" and go.gui or nil end, function(n) return n == "gui.GUIMaster" and { get_field = function(_, f) return f == "FloatIconParentDictionary" and icons or nil end } or nil end)
    local function near(a, b) return math.abs(a - b) < 1e-6 end
    local function at(g, i, a, b) return near(g.m[0x90 + i * 16], a) and near(g.m[0x94 + i * 16], b) and near(g.m[0x130 + i * 16], a) and near(g.m[0x134 + i * 16], b) end
    local function run(n) for _ = 1, n do C.n = C.n + 1 C.shape() end end
    run(10)
    check(errs == 0 and at(bullets, 3, 1.44, 0.72) and at(bullets, 9, 0.72, 0.36) and at(bullets, 6, 2, 1) and at(bullets, 0, 1, 1), "the interface is widened for half a screen and keeps its shape")
    check(bullets.m[0x1D0 + 128] == 1920 and v1.m[0x4E] == 1 and by[v1.m[0x118]].m[0x4E] == 1, "anchors stay and a new layout is asked for")
    check(at(edge, 3, 1, 0.5), "what would go past the edge is made smaller")
    check(not ours.w and not blood.w and not world3d.w and not odd.w, "leaves alone our own, the filters, the ones in the world and unknown tables")
    check(near(x.s.x, 1.44) and near(x.s.y, 0.72) and main.s.x == 1 and C.icon == 0.72 and C.icon_y == 720, "the loose X is corrected only once, in its place")
    run(200) check(at(bullets, 3, 1.44, 0.72) and near(x.s.x, 1.44), "it does not build up")
    fill(bullets, 1920, 1080) run(20) check(at(bullets, 3, 1.44, 0.72) and at(bullets, 9, 1.44, 0.72), "if the engine fills the tables again, they are corrected again")
    C.unshape() check(at(bullets, 3, 1, 1) and at(bullets, 9, 1, 1) and at(edge, 3, 1, 1) and x.s.x == 1 and x.s.y == 1, "on a full screen everything goes back to how it was")
    run(1) check(at(bullets, 3, 1.44, 0.72) and near(x.s.x, 1.44), "when it splits again it is corrected in the first frame")
    -- Icons: new interfaces that appear at any moment.
    run(70) local before = searches
    local icon, label, made = appears(0)
    C.n = C.n + 1 C.icons()
    check(draws(icon) == "kept" and draws(label) == "kept", "a new icon and its label have their tables before the engine gets to them")
    check(at(icon, 3, 1.44, 0.72) and at(icon, 9, 0.72, 0.36) and at(icon, 6, 2, 1) and at(icon, 0, 1, 1) and at(label, 3, 1.44, 0.72), "and they are right the first time they are drawn")
    check(icon.m[0x1D0 + 128] == 1920 and icon.m[0x1D4 + 64] == 540 and icon.m[0x84] == 2160 and by[made[1].v.m[0x118]].m[0x4E] == 1, "with the anchors of the engine and a new layout asked for")
    check(searches == before, "without searching the scene")
    for _ = 1, 200 do C.n = C.n + 1 C.icons() if C.n % 5 == 0 then C.shape() end end
    check(at(icon, 3, 1.44, 0.72) and at(label, 9, 0.72, 0.36), "nor does it build up")
    local late = appears(1, true) C.n = C.n + 1 C.icons() check(at(late, 3, 1.44, 0.72), "one the engine had already filled is corrected too")
    C.unshape() check(at(icon, 3, 1, 1) and at(label, 9, 0.5, 0.5) and at(late, 3, 1, 1), "with the menu open the icons are as the game had them")
    local back, name = appears(2) draws(back) draws(name)                    -- made while the whole screen was the menu's
    C.n = C.n + 1 C.shape() C.icons()
    check(at(icon, 3, 1.44, 0.72) and at(back, 3, 1.44, 0.72) and at(name, 3, 1.44, 0.72), "and when it closes, all of them are right in that same frame")
    local gone = book.m[0x30] book.m[0x30] = nil by[gone] = nil C.n = C.n + 1 C.icons()
    local again = appears(0) C.n = C.n + 1 C.icons() check(draws(again) == "kept" and at(again, 3, 1.44, 0.72), "the place of an icon that went away serves the next one")
    local slow, _, parts = appears(3) slow.call = function(_, m) return m == "get_Valid" end C.n = C.n + 1 C.icons()
    check(not slow.m[0x80], "one that is still loading waits") local v4 = parts[1].v
    slow.call = function(_, m) return (m == "get_Valid" or m == "get_Ready") and true or m == "get_View" and v4 or m == "get_RenderOutputID" and 1 or nil end
    C.n = C.n + 1 C.icons() check(draws(slow) == "kept" and at(slow, 3, 1.44, 0.72), "and is ready the moment it loads")
    check(errs == 0, "no errors in the shape of the interface")
end
do  -- doors
    -- The door below follows the code of the game (EsGimmickDoorBase): requestOpenByLever, updateCount, updatePeeked, checkPushDoorByPlayer,
    -- updateOpen and checkNeedClose, and the trigger that opens it for player 1. It looks at how player 1 comes, whoever asks. The leaf is
    -- closed along X from its hinge, and turns away from whoever opens it.
    local JOG, WALK, DT = 3.6 / 60, 1.5 / 60, 1 / 60
    local function world()
        local W = { lines = {}, C = { n = 0, name1 = "JILL" }, doors = {}, asks = 0, lent = 0 }
        local C, kept, hook, gone = W.C, {}, nil, {}
        local function person(x, z, type)
            local me = { x = x, y = 0, z = z, is = {}, type = type }
            local tr = { call = function(_, m) return m == "get_Position" and me end }
            local go = { id = type + 100, call = function(_, m) if m == "get_Transform" then return tr end return m == "get_Valid" and not gone[me] end }
            -- as in the game: the character has no get_Position, the position is in its Transform
            me.go, me.tr = go, tr
            me.bumps, me.o = 0, { call = function(_, m) if m == "get_GameObject" then return go elseif m == "get_SurvivorType" then return type elseif m == "set_DoorLockedStop" then me.bumps = me.bumps + 1 return end return me.is[m] or false end }
            return me
        end
        local one, two = person(30, 0, 2), person(0.7, 0, 0)
        W.one, W.two, W.gone, C.real = one, two, gone, true
        C.R = { as = function(f, ...) W.me = two local a = f(...) W.me = one return a end }     -- for the game, the player is player 2 while it runs
        W.me = one
        C.p1, C.p2, C.tr2 = one.o, two.o, two.tr
        function W.door(x, z, o)
            local d = { x = x, z = z, v = 0, sp = 0, f = { _PeekedRno = 1, WaitTimerWalk = 0.4, WaitTimerRun = 0.1, WaitTimerDodge = 0, _TimerContactPl = 0 }, o = o or {}, two = o and o.two }
            local id = #W.doors + 500
            local timer = { limit = 0, at = 0, call = function(s, m, v) assert(m == "setTimeLimit") s.limit = v end }
            local leaf = { get_field = function(_, k) return k == "Speed" and d.sp or d.v end, set_field = function(_, k, v) assert(k == "Speed") d.sp = v end }
            d.f._PeekedTimer, d.f._PeekedWork = timer, { get_elements = function() return { leaf } end }
            local tr = { call = function(_, m) return m == "get_AxisZ" and { x = 0, y = 0, z = 1 } end }
            local go = { call = function(_, m) return m == "get_Name" and "Door_1" or m == "get_Transform" and tr end }
            local function charge(dive, me) d.f._RequestedForceOpen, d.f._RequestedDodgeOpen, d.sp = true, dive, dive and (me.type == 0 and 0.0875 or 0.05) or 0.0275 end
            d.obj = { id = id, add_ref = function(s) return s end, get_type_definition = function() return { get_name = function() return "GimmickDoor" end } end,
                get_field = function(_, k) return d.f[k] end, set_field = function(_, k, v) d.f[k] = v end,
                call = function(_, m, a)
                    if m == "requestForceOpen" or m == "requestOpenByLever" then
                        local me = W.me
                        W.asks, d.opened, d.side, d.f._RequestedForceOpen, d.f._RequestedDodgeOpen, d.sp = W.asks + 1, true, a, false, false, 0.01
                        if m == "requestForceOpen" then W.plain = true charge(false, me)
                        elseif me.is.get_IsJog or me.is.get_IsDodge then me.arm = "shoulder" charge(me.is.get_IsDodge == true, me)
                        else me.arm = "hand" end
                        return true
                    end
                    if m == "requestDoorOpenKeep" then d.f._TimerContactPl = 0.2 return end
                    if m == "calcSide(via.vec3)" then return a.z >= z and 1 or 0 end
                    return m == "get_Center" and { x = x + (d.two and 1 or 0.5), y = 0, z = z } or m == "get_GameObject" and go or m == "get_MyDoorType" and (d.two and 1 or 0) or m == "get_Valid"
                        or m == "get_IsOpened" and d.opened == true or m == "get_IsLocked" and d.o.locked or m == "isValidTriggerUnlock" and d.o.latch or false
                end }
            local function nearest()
                local args = { [1] = 1, [2] = id }
                kept = {} hook[1](args)
                local go = hook[2](one.go.id)
                if go ~= one.go.id then W.lent = W.lent + 1 end
                return go == two.go.id and two or one
            end
            function d.leaf(who, px, pz)        -- in the frame of the leaf: how far from the hinge, and how far from its face
                local a, s = d.v * math.pi / 2, (d.opened and d.side or pz >= z and 1 or 0) == 0 and 1 or -1
                local rx, rz = px - x, (pz - z) * s
                return rx * math.cos(a) + rz * math.sin(a), rx * math.sin(a) - rz * math.cos(a)
            end
            local function push(who)            -- how far from the hinge they lean on it, or nothing
                local along, across = d.leaf(who, who.x, who.z)
                return along > 0 and along <= 1 and across > 0 and across < 0.45 and along
            end
            function d.game()                   -- a frame of the door
                local f = d.f
                if not d.opened then return end
                f._TimerContactPl = f._TimerContactPl - DT
                if math.sqrt((one.x - x - 0.5) ^ 2 + (one.z - z) ^ 2) < 0.9 then f._TimerContactPl = 0.2 end
                if f._PeekedRno == 1 then f._PeekedRno, timer.at, timer.limit = 2, 0, one.is.get_IsJog and f.WaitTimerRun or f.WaitTimerWalk
                elseif f._PeekedRno == 2 then
                    timer.at = timer.at + DT
                    if timer.at >= timer.limit then
                        f._PeekedRno, d.sp = 3, 0.01
                        if one.is.get_IsJog or one.is.get_IsDodge then charge(one.is.get_IsDodge == true, one) end
                    end
                elseif f._PeekedRno == 3 then
                    if one.is.get_IsDodge and not f._RequestedDodgeOpen then charge(true, one) end
                    local q = push(nearest())
                    if q then d.sp = math.min(d.sp + 0.001 * q, f._RequestedDodgeOpen and 0.0875 or f._RequestedForceOpen and 0.0275 or 0.016)
                    else d.sp = math.max(d.sp - 0.00055, (f._RequestedForceOpen or d.v > 0.7) and 0.001 or 0) end
                    d.v = d.v + d.sp if d.v >= 1 then d.v, d.sp = 1, 0 end
                    if f._TimerContactPl <= 0 then f._PeekedRno, d.sp = 4, 0.03 end
                else
                    if push(nearest()) then f._PeekedRno, d.sp, f._RequestedForceOpen = 3, 0.01, false return end
                    d.v = d.v - d.sp if d.v <= 0 then d.v, d.sp, d.opened, f._PeekedRno = 0, 0, false, 1 end
                end
            end
            -- The trigger of player 1: the stick points at it, within 45 degrees, from 65 centimetres.
            function d.asks(who, dx, dz)
                local across = who.z - z
                return not d.opened and math.abs(across) < 0.65 and math.abs(who.x - x - 0.5) < 0.6 and dz * (across < 0 and 1 or -1) > 0.7071
            end
            W.doors[#W.doors + 1] = d
            return d
        end
        local sdk = { typeof = function(n) return n end, find_type_definition = function() return { get_method = function(_, n) assert(n == "getNearestPlCharactor") return n end } end,
            hook = function(_, a, b) hook = { a, b } end, to_int64 = function(v) return v end, to_ptr = function(v) return v end }
        local list = { call = function() return { get_elements = function() local r = {} for i, d in ipairs(W.doors) do r[i] = d.obj end return r end } end }
        assert(load(DOORS, "doors"))(C, { info = function(s) W.lines[#W.lines + 1] = s end }, sdk, function() return list end, math.abs, math.sqrt, function(o) return o.id end, { get_hook_storage = function() return kept end })
        -- Each one walks towards dx, dz until the leaf stops them: their body never goes through it. how is what the game says they are doing.
        local function goes(me, dx, dz, how)
            me.is = how and { [how] = true } or {}
            local k = how == "get_IsJog" and JOG or how == "get_IsDodge" and 0.1 or WALK
            for _, d in ipairs(W.doors) do
                local along, now = d.leaf(me, me.x, me.z)
                local _, after = d.leaf(me, me.x + dx * k, me.z + dz * k)
                if now > 0 and after < 0.3 and after < now and along > 0 and along < 1.1 then return end
            end
            me.x, me.z = me.x + dx * k, me.z + dz * k
        end
        function W.run(n, dx, dz, how, who)
            for _ = 1, n do
                C.n = C.n + 1 W.now = 2
                C.dir = who ~= one and (dx ~= 0 or dz ~= 0) and { x = dx, z = dz } or nil
                C.doors() W.now = 1
                for _, d in ipairs(W.doors) do if who == one and d.asks(one, dx, dz) then d.obj:call("requestOpenByLever", d.obj:call("calcSide(via.vec3)", one)) end d.game() end
                goes(who or two, dx, dz, how)
            end
        end
        return W, C, one, two
    end
    -- The same path with each player: the door has to do the same. other: what player 1 is doing somewhere else.
    local function path(how, me, other)
        local W, C, one, two = world()
        local d = W.door(0, 3)
        local who = me == 1 and one or two
        if me == 1 then two.x, two.z = -40, 0 one.x, one.z = 0.7, 0 end
        if other then one.is = { [other] = true } end
        local asked, half, full, from
        for i = 1, 400 do
            W.run(1, 0, 1, how, me == 1 and one or nil)
            if d.opened and not asked then asked, from = i, 3 - who.z end
            if d.v >= 0.5 and not half then half = i end
            if d.v >= 1 and not full then full = i end
            if full then break end
        end
        return { asked = asked, from = from, half = half and half - asked or -1, full = full and full - asked or -1, W = W, d = d, arm = who.arm, bare = (me == 1 and two or one).arm }
    end
    for how, word in pairs({ get_IsJog = "running", get_IsWalk = "walking" }) do
        local a, b, c = path(how, 1), path(how, 2), path(how, 2, how == "get_IsJog" and "get_IsWalk" or "get_IsJog")
        check(b.arm == (how == "get_IsJog" and "shoulder" or "hand") and b.arm == a.arm and b.bare == nil, string.format("%s, it is player 2 who puts the %s on it", word, b.arm or "nothing"))
        check(math.abs(c.half - a.half) <= 2 and math.abs(c.full - a.full) <= 2, string.format("%s, and it does not matter what player 1 does elsewhere: %d and %d", word, c.half, c.full))
        check(b.from and b.from > 0.4 and b.from < 0.66, string.format("%s, player 2 opens it from %.2f m, not from afar", word, b.from or -1))
        check(b.half > 0 and b.full > 0 and math.abs(b.half - a.half) <= 2 and math.abs(b.full - a.full) <= 2, string.format("%s, it opens as with player 1: half in %d and %d frames, all of it in %d and %d", word, a.half, b.half, a.full, b.full))
        check(b.W.lent > 10 and a.W.lent == 0, "and it is player 2 who pushes it")
    end
    do
        local W, C, one, two = world()
        local a, b, c = W.door(0, 3), W.door(20, 3, { locked = true }), W.door(40, 3)
        W.run(20, 0, 1, "get_IsJog") check(W.asks == 0, "from more than a metre away nothing opens")
        two.z = 2.4 W.run(30, 0, -1) check(W.asks == 0, "nor walking the other way") two.z = 2.4
        W.run(30, 0, 0) check(W.asks == 0, "nor standing still next to it")
        W.run(30, 1, 0) check(W.asks == 0, "nor going past it") two.x = 0.7
        C.dir = { x = 0, z = 1 } two.is.get_IsJack = true for _ = 1, 30 do C.n = C.n + 1 C.dir = { x = 0, z = 1 } C.doors() end check(W.asks == 0, "nor while grabbed") two.is = {}
        two.z = 2.4 for _ = 1, 150 do if a.v < 1 then W.run(1, 0, 1, "get_IsWalk") end end two.z = 2.95 W.run(60, 0, 0) check(a.v == 1 and W.asks == 1 and a.side == 0, "opened once, from their side")
        W.run(300, 0, 0) check(a.v == 1, "it stays open while player 2 is in the doorway, with player 1 30 m away")
        two.z = 6 W.run(120, 0, 0) check(a.v == 0 and not a.opened, "and closes when they leave")
        two.z = 3.6 W.run(60, 0, -1, "get_IsJog") check(a.opened and a.side == 1 and W.asks == 2, "from the other side too, right away")
        -- halfway
        W, C, one, two = world() a = W.door(0, 3) two.z = 2.4 W.run(14, 0, 1, "get_IsJog") two.z = 1.8 local v = a.v W.run(8, 0, 0) check(a.v < 0.9, "if they back off halfway it does not go on by itself as if by magic")
        W.run(200, 0, 0) check(a.v == 0, "it closes") 
        -- closing on them
        two.z = 2.4 W.run(80, 0, 1, "get_IsWalk") a.f._PeekedRno, a.sp, a.v = 4, 0.03, 0.6 two.x, two.z = 0.5, 3.2 W.run(3, 0, 0) check(a.f._PeekedRno == 3, "one that is closing stops against player 2, as it does with player 1")
        -- with player 1 opening it
        W, C, one, two = world() a = W.door(0, 3) one.x, one.z, two.z = 0.7, 2.2, 1 W.run(40, 0, 1, "get_IsJog", one) local mine = W.asks one.z = 6 two.z = 2.6 W.run(60, 0, 1, "get_IsWalk") check(W.asks == mine and a.opened and a.v > 0.9, "going through behind player 1 it stays open")
        two.x = -5 one.x, one.z = 0.7, 2.9 W.run(1, 0, 0) local n = W.lent W.run(60, 0, 0) check(W.lent == n, "and with player 1 nearer it is player 1 it feels")
        -- diving
        W, C, one, two = world() a = W.door(0, 3) two.z = 2.4 W.run(4, 0, 1, "get_IsDodge") W.run(16, 0, 1, "get_IsDodge") check(a.v == 1 and a.f._RequestedDodgeOpen, "diving into it throws it open")
        -- jammed, and far
        W, C, one, two = world() b = W.door(0, 3, { locked = true }) one.x = 5 two.z = 2.4 W.run(30, 0, 1) check(W.asks == 0 and C.note and C.note.s == "CERRADA", "a jammed one stays closed and says so")
        check(two.bumps == 1 and one.bumps == 0, "and they bump into it once") W.run(60, 0, 1) check(two.bumps == 1, "not again right away") W.run(60, 0, 1) check(two.bumps == 2, "but after two seconds of pushing")
        W, C, one, two = world() b = W.door(0, 3) one.x = -60 two.z = 2.4 W.run(30, 0, 1) check(W.asks == 0 and C.note and C.note.s == "JILL ESTÁ LEJOS", "does not open far from player 1")
        -- cannot get any nearer than 0.9 m
        W, C, one, two = world() b = W.door(0, 3) two.z = 2.1 for _ = 1, 40 do W.run(1, 0, 1) two.z = b.opened and two.z or 2.1 end check(W.asks == 1, "if something keeps them a little farther away, insisting opens it")
        -- two leaves
        W, C, one, two = world() b = W.door(0, 3, { two = true }) two.x, two.z = 2.1, 2.4 W.run(10, 0, 1) check(W.asks == 1, "one with two leaves opens along all its width") 
        two.x = 4 W.run(60, 0, 0) W.asks = 0 b.opened, b.f._PeekedRno = false, 1 W.run(30, 0, 1) check(W.asks == 0, "and not beyond it")
        -- a companion as player 2 has no motions of a player for it
        W, C, one, two = world() C.real = false b = W.door(0, 3) two.z = 2.5 W.run(12, 0, 1, "get_IsJog") check(W.asks == 1 and W.plain and not two.arm, "a companion opens it without them")
        W, C, one, two = world() C.real = false b = W.door(0, 3, { locked = true }) two.z = 2.4 W.run(30, 0, 1) check(two.bumps == 0, "nor bumps into a jammed one")
        -- without player 2
        W, C, one, two = world() b = W.door(0, 3) two.z = 2.5 W.run(12, 0, 1, "get_IsJog") local n = W.lent check(n > 0, "player 2 pushes it") C.p2 = nil W.run(30, 0, 0) check(W.lent == n, "and when player 2 leaves, the door goes back to player 1")
        W, C, one, two = world() b = W.door(0, 3) two.z = 2.5 W.run(12, 0, 1, "get_IsJog") n = W.lent W.gone[two] = true W.run(5, 0, 0) check(W.lent == n, "nor is a character that no longer exists handed over")
        C.n = C.n + 1 b.game() check(true, "and a frame without this step changes nothing")
    end
end
do  -- light, triggers and vibration of player 2's controller
    local FEEL = "local C, N, log, sdk, ValueType, gun, life, mine, each, single, obj, addr = ...\n" .. cut("C.feel_setup = function()", "local ready = 0")
    local lines, sent, color, motor = {}, {}, nil, {}
    local function set(p) return { get_field = function(_, k) return ({ Power = p, Frequency = 0.1, StartPos = 0.2, EndPos = 0.6 })[k] end } end
    local function parts(p) return { call = function(_, m, n) assert(m == "GetProperData" and n == 3) return set(p) end } end
    local arm = { id = 9, call = function() return 3 end, get_field = function(_, k) return ({ HoldAdaptiveTriggerUserData = set(0.25), FireAdaptiveTriggerUserData = parts(0.5), ActiveAdaptiveTriggerUserData = parts(0.75) })[k] end }
    local pad = { get_type_definition = function() return { is_a = function() return true end, get_full_name = function() return "DualSense" end } end }
    function pad:call(m, a, b) if m == "set_LightBarColor" then color = a.v elseif m == "setMotorPower" then motor[a] = b else sent[a] = b end end
    local C, gun, life, jack = { n = 0, pad = pad, pad_addr = 77 }, { ty = 21, shots = 0 }, { now = 1200, full = 1200 }, false
    C.p2 = { call = function() return jack end }
    local sdk = { find_type_definition = function(t) return t end, get_managed_singleton = function() return nil end }
    assert(load(FEEL, "control"))(C, "offline.", { info = function(s) lines[#lines + 1] = s end }, sdk, { new = function() return { write_dword = function(s, _, v) s.v = v end } end }, gun, life, function() return arm end,
        function(l, f) for i, v in ipairs(l) do f(v, i) end end, function() return { get_field = function() return { { get_field = function() return "Fine" end, read_dword = function() return 0x0040C000 end } } end } end, function(v) return v end, function(v) return v.id end)
    local function run(n) for _ = 1, n do C.n = C.n + 1 C.feel() end end
    run(2) check(color == 0xFF40C000 and sent[0] == 0.25 and sent[1] == 0, "the light with the game's colour, L2 with the weapon's data and R2 loose")
    C.hold = true run(2) check(sent[1] == 0.5 and #lines < 12, "aiming, R2 with the ones for firing")
    gun.since, gun.shots = 1, 1 run(1) check(sent[1] == 0.75 and motor[0] == 0.5, "in a burst, the ones for a burst and the kick of the shot") run(20) check(sent[1] == 0.5 and motor[0] == 0, "and it stops by itself")
    life.now = 500 run(1) check(color == 0xFF0080FF and motor[1] == 0.9, "with less life the colour changes and the hit vibrates")
    C.down = 1 run(1) check(sent[0] == 0 and sent[1] == 0, "down, the triggers are loose") local a = color run(20) check(color ~= a, "and the light blinks")
    C.down, C.menu = nil, true run(3) check(motor[0] == 0 and motor[1] == 0 and sent[0] == 0, "nothing stays on during the pause")
end
local STAY = "local C, log, single, free_part, Vector3f, sqrt, ipairs, addr, max, sin, cos, pi, comp, N, sdk, each, try, min = ...\n" .. cut("C.stay_setup = function()", "---------------------------------------------------------------- player 2's pace")
do  -- player 2 left far behind
    local lines, jack, event, loose = {}, false, false, 0
    local step, ground = { [5] = 11, [7] = 11 }, { [1] = true, [2] = true }
    -- The scenery: walls of several maps around player 2, each at an angle, and the maps the game has on.
    local walls, maps, crossing, leaf = {}, {}, false, nil
    local function map(i)
        maps[i] = maps[i] or { on = true, why = 1 }
        local m = maps[i]
        if not m.f then
            local function folder(id, up, name) return { id = id, add_ref = function(o) return o end, call = function(_, k) if k == "get_Parent" then return up elseif k == "get_Name" then return name elseif k == "get_Draw" then return m.on or m.lazy == true elseif k == "get_Active" then return m.on end return true end } end
            m.f = folder(1000 + i, folder(1, nil, "World"), "st0" .. i)
            m.go = { call = function(_, k) return k == "get_Folder" and m.sub or true end }
            m.sub = folder(2000 + i, folder(3000 + i, m.f, "Collision"), "Compound")
            m.c = { add_ref = function(o) return o end, call = function(_, k) if k == "get_Valid" then return not m.gone end return step[i] end, get_field = function(_, k) if k == "RefFolder" then return m.f end return m.on and m.why or 0 end }
        end
        return m
    end
    local who = { { x = 0, y = 0, z = 0, map = 5 }, { x = 10, y = 0, z = 0, map = 5 } }
    local wallx, high
    local function person(i)
        local me = who[i]
        local tr = { call = function(_, m) return m == "get_Position" and me or m == "get_AxisX" and { x = 1, y = 0, z = 0 } or { x = 0, y = 0, z = 1 } end }
        return { call = function(_, m, v)
            if m == "get_StayArea" then return { call = function(_, k) return k == "get_LastAvailitySceneMapID" and me.map or 0 end } elseif m == "get_GameObject" then return { call = function() return tr end }
            elseif m == "setPosition" then me.x, me.y, me.z, me.map, me.moved = v.x, v.y, v.z, who[1].map, (me.moved or 0) + 1
            elseif m == "get_IsEvent" then return event end
            return i == 2 and m == "get_IsJack" and jack or i == 1 and m == "get_IsJackFromGimmick" and crossing end }, tr
    end
    local C, _ = { n = 0, name1 = "JILL", loose = function() loose = loose + 1 end }, nil
    C.p1 = person(1) C.p2, C.tr2 = person(2)
    function C.ray(x, y, z, dx, dy, dz)
        local l, best, d = math.sqrt(dx * dx + dy * dy + dz * dz), nil, nil
        if dx == 0 and dz == 0 then best, d = map(who[2].map), 1.2
        else
            for _, w in ipairs(walls) do
                local a = math.atan(dx, dz) - w.at
                a = math.abs(math.atan(math.sin(a), math.cos(a)))
                if a <= (w.wide or 0.3) and map(w.map).on and w.far <= l + 0.2 and (not d or w.far < d) then best, d = map(w.map), w.far end
            end
            if leaf and leaf <= l and (not d or leaf < d) then best, d = map(5), leaf end
        end
        if best then return { get_field = function() return best.go end }, d, l, { x = x + dx / l * d, y = y + dy / l * d, z = z + dz / l * d } end
    end
    local function free(x, y, z, dx, dy, dz) if y == 1.2 then local h, d, l = C.ray(x, y, z, dx, dy, dz) return h and (d - 0.2) / l or 1 end if dy ~= 0 then local i = math.abs(x - who[1].x) < 2 and 1 or 2 return ground[i] and (dy == -4 and 0.2 or high and high(x) or 0.5) or 1 end return wallx and dx * wallx > 0 and 0.3 or 1 end
    -- Here the game never makes its list of maps again, which is what is tried after this: only what is done when something goes off.
    assert(load(STAY, "lejos"))(C, { info = function(s) lines[#lines + 1] = s end }, function() return { call = function(_, _, id) return (step[id] or maps[id]) and map(id).c end, get_field = function() end } end, free,
        { new = function(x, y, z) return { x = x, y = y, z = z } end }, math.sqrt, ipairs, function(o) return o.id end, math.max, math.sin, math.cos, math.pi,
        function(go, t) assert(t == "offline.StaticCompoundController") return go.map and { get_field = function() return go.map end } end, "offline.",
        { hook = function() end, find_type_definition = function() return { get_method = function() end } end }, nil, nil, math.min)
    local two = who[2]
    local function run(n) for _ = 1, n do C.n = C.n + 1 if C.n % 5 == 1 then C.stay() end end end
    run(200) check(not two.moved, "with the area loaded they stay where they are")
    who[1].map, two.x = 7, 30 run(200) check(not two.moved, "even if the other one is in another area")
    event = true step[5] = 8 run(100) check(not two.moved, "a scene does not move them") event = false
    jack = true run(100) check(not two.moved, "nor while grabbed") jack = false
    run(30) check(two.moved == 1 and math.abs(two.x - 0.9) < 0.01 and loose == 1 and C.note.s == "VUELVE CON JILL", "if their area is unloaded they come back alone")
    run(300) check(two.moved == 1, "and only once")
    two.x, two.map = 20, 9 run(100) check(two.moved == 1, "an area that was never active is not enough to move them")
    ground[2] = false run(30) check(two.moved == 2, "with no floor left, they come back")
    ground[1] = false two.x = 20 run(400) check(two.moved == 2, "if the floor check does not work for player 1 either, it is not used") ground = { true, true }
    step[5], two.map = nil, 5 run(30) check(two.moved == 3, "if the game no longer has the map, they come back")
    two.x = 70 run(300) check(two.moved == 4, "more than 60 metres away they come back")
    check(math.abs(two.y) < 0.01, "on the same floor")
    wallx = 1 C.bring() check(math.abs(two.x + 0.9) < 0.01, "if there is a wall to the right, it goes to the left") wallx = nil
    high = function(x) return x > 0.1 and 0.15 or x < -0.1 and 1 or 0.7 end C.bring() check(math.abs(two.x) < 0.01 and math.abs(two.z + 0.9) < 0.01 and math.abs(two.y + 0.32) < 0.01, "with a crate on one side and a hole on the other, behind, on the step below")
    high = function() return 1 end C.bring() check(math.abs(two.x) < 0.01 and math.abs(two.z) < 0.01, "if nowhere will do, where player 1 stands")
    ground = {} C.bring() check(math.abs(two.x - 0.9) < 0.01, "and if the floor is not seen, on the right") ground, high = { true, true }, nil
    -- The floor stays and the wall next to them goes: it was of another map (what happened at the shutter with "Here" on it).
    local one = who[1]
    local function set(w, far)                     -- player 2 with their surroundings on, and player 1 in the next area
        for i in pairs(maps) do maps[i].on, maps[i].why = true, 1 end
        walls, leaf, crossing, jack, event = w, nil, false, false, false
        step[5], step[7] = 11, 11
        one.x, one.z, one.map, two.x, two.y, two.z, two.map = 0, 0, 7, far or 26, 0, 0, 5
        lines = {} run(300) two.moved = 0
    end
    local near5 = { { at = 1, far = 5, map = 6, wide = 0.5 }, { at = 4, far = 6, map = 5 } }
    set(near5) run(200) check(two.moved == 0, "with everything around them on, they stay")
    maps[6].on = false run(25) check(two.moved == 1 and math.abs(two.x - 0.9) < 0.01 and C.note.s == "VUELVE CON JILL", "when the wall next to them is switched off they go with player 1, right away")
    check(table.concat(lines, "\n"):find("st06 (map 6), 5.0 m from it, was switched off", 1, true), "and the log says what it was") run(400) check(two.moved == 1, "once")
    set({ { at = 1, far = 5, map = 6, wide = 0.5 }, { at = 1, far = 9, map = 5, wide = 0.5 } }) maps[6].on = false run(25) check(two.moved == 1, "also if there was another wall behind")
    set(near5) maps[5].on = false run(25) check(two.moved == 1, "or if it is the floor")
    map(9).go = { map = 9, call = function(_, k) if k == "get_Folder" then return { id = 77, add_ref = function(o) return o end, call = function() return true end } end return true end }
    set({ { at = 1, far = 5, map = 9, wide = 0.5 } }) maps[9].on = false run(25) check(two.moved == 1 and table.concat(lines, "\n"):find("st09 (map 9), 5.0 m from it", 1, true), "walls and floors say themselves which map they are of")
    set({ { at = 1, far = 5, map = 9, wide = 0.5 } }) maps[9].gone = true run(25) check(two.moved == 1, "and it can also be gone altogether") maps[9].gone = nil
    map(200).go = { call = function(_, k) return k == "get_Folder" and maps[200].f or true end } maps[200].lazy = true
    set({ { at = 1, far = 5, map = 200, wide = 0.5 } }) maps[200].on = false run(25) check(two.moved == 1 and table.concat(lines, "\n"):find("st0200, of no map", 1, true), "something of no map counts by its own folder, which may stay drawn and be empty")
    set(near5) maps[6].why = 4 run(60) maps[6].on = false run(200) check(two.moved == 0, "what was only there through an open door does not count when the door closes")
    set(near5) leaf = 2 maps[6].on = false run(200) check(two.moved == 0, "nor what is behind something they cannot see through")
    set({ { at = math.pi / 2, far = 12, map = 6, wide = 0.1 } }) maps[6].on = false run(200) check(two.moved == 0, "nor one thing alone in the distance")
    set({ { at = math.pi / 2, far = 12, map = 6, wide = 0.6 } }) maps[6].on = false run(25) check(two.moved == 1, "a whole side does")
    set(near5) crossing = true maps[6].on = false run(300) check(two.moved == 0, "while player 1 is going through a passage it waits") crossing = false run(10) check(two.moved == 1, "and right after they go")
    set(near5) jack = true maps[6].on = false run(300) check(two.moved == 0, "grabbed, too") jack = false run(10) check(two.moved == 1, "and once free they go")
    set(near5) C.pass = { now = {} } maps[6].on = false run(300) check(two.moved == 0, "and in the middle of a passage of their own") C.pass = {} run(10) check(two.moved == 1, "until it ends") C.pass = nil
    set(near5) event = true run(30) maps[6].on = false run(200) event = false run(200) check(two.moved == 0, "what a scene changes is not taken for that")
    set(near5, 3) one.map = 5 maps[6].on = false run(200) check(two.moved == 0, "next to player 1, on the same map, there is nowhere to go")
    set(near5) for i = 1, 60 do two.x = 26 + i * 0.05 run(5) end maps[6].on = false run(25) check(two.moved == 1, "walking, too")
    check(table.concat(lines, "\n"):find("around player 2: ", 1, true) == nil, "each map is logged once")
end
do  -- what player 2's place needs stays on
    local ON, READY, ANY = 3, 2, 6
    local function list(t) return { call = function(_, m, i) if m == "get_Count" then return #t end return t[i + 1] end } end
    local function data(t) return { get_field = function(_, k) return t[k] end } end
    local function each(l, f) for i = 0, (l and l:call("get_Count") or 0) - 1 do local v = l:call("get_Item", i) if v and f(v, i) then return v end end end
    -- The game's side, as in EnvironmentStandbyManager. near: the places next to each one, by map * 8 + area. far: maps that go with others without
    -- being next to them. The list of what is needed is made again when player 1 changes place or it is asked for; each map gets there a step per frame,
    -- and what is not in the list goes off.
    local function game(near, far, hops, where)
        local W = { at = { { 1, 0 }, { 1, 0 } }, x = { 0, 5 }, asks = 0, made = 0, lines = {}, moved = 0, off = {}, m = {}, errors = 0, n = 0 }
        local tables, all, hook = {}, {}, nil
        local function loc(i) return where and where[i] or 1 end
        for _, k in ipairs(far) do
            local t = tables[loc(k[1])] or { Location = loc(k[1]), all = {} }
            tables[loc(k[1])] = t
            t.all[#t.all + 1] = data({ Enable = k.no == nil, BothWays = k.both == true, MyselfMap = k[1], MyselfArea = k[2], TargetMap = k[3], TargetArea = k[4] or 0 })
        end
        local books = {}
        for _, t in pairs(tables) do books[#books + 1] = data({ Location = t.Location, List = list(t.all) }) end
        local function add(i)
            if W.m[i] then return end
            local m = { step = 0, now = { Target = 0, Reason = 0 }, ext = { Target = 0, Reason = 0 } }
            m.c = { id = i, add_ref = function(o) return o end, get_field = function(_, k) if k == "MyLocation" then return loc(i) elseif k == "CurrentFolderActivateReason" then return m.step == 11 and 1 or 0 end end,
                call = function(_, k) if k == "get_Valid" then return true elseif k == "get_CurrentStep" then return m.step end end }
            m.e = { get_field = function(_, k) if k == "RefController" then return not m.bare and m.c or nil end return data(k == "CurrentStatus" and m.now or m.ext) end,
                call = function(_, k, to, why) assert(k == "setExternalRequest") if not W.deaf then m.ext = { Target = to, Reason = why } end end }
            W.m[i], all[i] = m, m.e
        end
        for k, l in pairs(near) do add(k // 8) for _, q in ipairs(l) do add(q[1]) end end
        for _, k in ipairs(far) do add(k[1]) add(k[3]) end
        function W.needs(map, area)                 -- EnvironmentStandbyManager.listup_body
            local out, ring, seen, last = {}, {}, { [map * 8 + area] = true }, { { map, area } }
            for h = 1, max(1, hops and hops[map] or 1) do
                local after = {}
                for _, q in ipairs(last) do for _, to in ipairs(near[q[1] * 8 + q[2]] or {}) do
                    if not seen[to[1] * 8 + to[2]] then seen[to[1] * 8 + to[2]] = true after[#after + 1] = to end
                end end
                ring[h], last = after, after
            end
            local function with(q, how, why)
                for _, k in ipairs(far) do
                    if not k.no and loc(k[1]) == loc(map) then
                        if k[1] == q[1] and (q[2] == ANY or q[2] == k[2]) then out[k[3]] = { how, why } end
                        if k.both and k[3] == q[1] and (q[2] == ANY or q[2] == (k[4] or 0)) then out[k[1]] = { how, why } end
                    end
                end
            end
            for _, r in ipairs(ring) do for _, q in ipairs(r) do out[q[1]] = { READY, 5 } end end
            for _, q in ipairs(ring[1]) do with(q, READY, 4) end
            with({ map, area }, ON, 2)
            for _, q in ipairs(ring[1]) do out[q[1]] = { ON, 3 } end
            out[map] = { ON, 1 }
            return out
        end
        local function person(i)
            local tr = { call = function(_, m) return m == "get_Position" and { x = W.x[i], y = 0, z = 0 } or m == "get_AxisX" and { x = 1, y = 0, z = 0 } or { x = 0, y = 0, z = 1 } end }
            return { call = function(_, m, v)
                if m == "get_StayArea" then return { call = function(_, k) return W.at[i][k == "get_LastAvailitySceneMapID" and 1 or 2] end }
                elseif m == "get_GameObject" then return { call = function() return tr end }
                elseif m == "setPosition" then W.x[i], W.at[i], W.moved = v.x, { W.at[1][1], W.at[1][2] }, W.moved + 1
                elseif m == "get_IsEvent" then return W.scene == true end
                return false
            end }, tr
        end
        local C = { n = 0, real = true, ray = function() end }
        C.p1 = person(1) C.p2, C.tr2 = person(2)
        W.C = C
        local env = { call = function(_, m, i) if m == "requestToRecheckArea" then W.asks, W.again = W.asks + 1, true return end assert(m == "getStandbyController") return W.m[i] and not W.m[i].bare and W.m[i].c end,
            get_field = function(_, k) assert(k == "EnvironmentStandbyControllerList") return { get_element = function(_, i) return all[i] end, get_elements = function() local l = {} for _, e in pairs(all) do l[#l + 1] = e end return l end } end }
        local town = { get_field = function(_, k) assert(k == "AdditionalStandbyTableList") return list(books) end, call = function(_, m, id, area)
            if m == "getRecommandStandbyHopcount" then return hops and hops[id] or 1 end
            assert(m == "getNeighboringAreaInfo")
            local l = {}
            for i, q in ipairs(near[id * 8 + area] or {}) do l[i] = data({ MapID = q[1], Area = q[2] }) end
            return near[id * 8 + area] and data({ NeighboringList = list(l) })
        end }
        assert(load(STAY, "zonas"))(C, { info = function(s) W.lines[#W.lines + 1] = s end }, function(n) return n == "EnvironmentStandbyManager" and env or n == "MansionManager" and town or error(n) end,
            function(_, _, _, _, dy) return dy ~= 0 and 0.5 or 1 end, { new = function(x, y, z) return { x = x, y = y, z = z } end }, math.sqrt, ipairs, function(o) return o.id end, math.max, math.sin, math.cos, math.pi, function() end, "offline.",
            { find_type_definition = function(n) return { get_method = function(_, m) return n .. "." .. m end } end, hook = function(m, before, after) assert(m == "offline.EnvironmentStandbyManager.updateLoadMapInfo" and not before) hook = after end },
            each, function(what, f, ...) local r = table.pack(pcall(f, ...)) if not r[1] then W.errors = W.errors + 1 print("ERROR " .. what .. ": " .. tostring(r[2])) return end return table.unpack(r, 2, r.n) end, math.min)
        local place
        local function frame()                      -- the co-op goes first, and then the game's update
            C.n = C.n + 1
            if C.n % 5 == 1 then C.stay() end
            local now = W.at[1][1] * 8 + W.at[1][2]
            if not W.held and (now ~= place or W.again) then
                place, W.made = now, W.made + 1
                for _, m in pairs(W.m) do m.now = { Target = 0, Reason = 0 } end
                for i, v in pairs(W.needs(W.at[1][1], W.at[1][2])) do W.m[i].now = { Target = v[1], Reason = v[2] } end
                assert(hook("same") == "same")
            end
            W.again = false
            for i, m in pairs(W.m) do
                if m.ext.Reason ~= 0 then
                    if m.ext.Target == 3 and m.now.Target ~= 3 or m.ext.Target == 2 and m.now.Target == 0 then m.now = m.ext end
                    m.ext = { Target = 0, Reason = 0 }
                end
                local to = m.now.Target == ON and 11 or m.now.Target == READY and 8 or 0
                if m.step == 11 and to < 11 then W.off[#W.off + 1] = i end
                m.step = m.step > to and to or min(to, m.step + 1)
            end
        end
        function W.run(n) for _ = 1, n do frame() end end
        function W.on() local l = {} for i, m in pairs(W.m) do if m.step == 11 then l[#l + 1] = i end end table.sort(l) return table.concat(l, " ") end
        function W.log(s) return table.concat(W.lines, "\n"):find(s, 1, true) ~= nil end
        return W
    end
    -- The street of the gate, with the numbers of the console: what is seen at the end of it, from one side of the gate, is not of the places next to the other side.
    local function street(where)
        local near = {}
        for id, l in pairs({ [135] = { 134, 136, 137, 139, 140 }, [139] = { 135, 136, 137, 140, 141, 142 }, [140] = { 139, 141, 142 }, [141] = { 139, 140, 142, 143, 144, 147 }, [142] = { 140, 141, 143, 144, 146 } }) do
            local t = {}
            for i, to in ipairs(l) do t[i] = { to, 0 } end
            near[id * 8] = t
        end
        local W = game(near, { { 140, 0, 143 }, { 140, 0, 144 }, { 141, 0, 161 } }, nil, where)
        W.at = { { 140, 0 }, { 140, 0 } }
        return W
    end
    local function both(where, without) local W = street(where) if without then W.m[without].bare = true end W.run(200) W.asks, W.made = 0, 0 return W end
    local W = both()
    check(W.on() == "139 140 141 142 143 144" and #W.off == 0 and not W.log("kept on"), "both in the same place: the game's own list, and nothing else")
    W.at[1], W.x[1] = { 139, 0 }, -7
    W.run(600)
    check(#W.off == 0 and W.on() == "135 136 137 139 140 141 142 143 144" and W.moved == 0, "player 1 goes through the gate: the end of the street, which player 2 is looking at, stays on")
    check(W.log("kept on for player 2, on map 140: 143, 144"), "and the log says so")
    check(W.asks == 0 and W.made == 1, "without asking the game for anything it was not doing already")
    W.at[1] = { 140, 0 } W.run(300) check(#W.off == 3 and W.on() == "139 140 141 142 143 144", "back together, what was only for player 1's place goes off as always") W.off = {}
    W.at[2] = { 141, 0 } W.run(100) check(W.on() == "139 140 141 142 143 144 147 161" and W.asks == 1, "player 2 goes ahead: what comes next is loaded for them too")
    W.x[2] = 70 W.run(60) check(W.moved == 1 and W.on() == "139 140 141 142 143 144" and #W.off == 2, "too far apart they come back, and nothing stays on for where they were")
    W = both() W.at[1] = { 139, 0 } W.run(100) W.C.p2 = nil W.run(60)
    check(W.on() == "135 136 137 139 140 141 142" and W.asks == 1, "when player 2 leaves, what was on for them goes off")
    W.run(600) check(W.asks == 1, "and it is not asked for again and again")
    W = both() W.deaf = true W.at[1] = { 139, 0 } W.run(100)
    check(W.moved == 1 and W.log("back to player 1: map 143, which is part of its place, was switched off") or W.log("back to player 1: map 144, which is part of its place, was switched off"), "if the game switches it off all the same, they go with player 1")
    W.run(600) check(W.moved == 1, "once")
    W = both() W.held = true W.at[2] = { 141, 0 } W.run(300)
    check(W.asks >= 9 and W.asks <= 11 and W.on() == "139 140 141 142 143 144", "while the game does not change maps it is asked for every half a second")
    W.held = false W.run(60) check(W.on() == "139 140 141 142 143 144 147 161", "until it does") local n = W.asks W.run(300) check(W.asks == n, "and then no more")
    W = both() W.scene = true W.at[1], W.at[2] = { 139, 0 }, { 141, 0 } W.run(300)
    check(W.m[143].step == 11 and W.m[161].step == 11 and W.m[147].step == 0, "in a scene what is there stays, and nothing is loaded for them")
    W.scene = false W.run(100) check(W.m[147].step == 11, "which is done once it ends") n = W.asks W.run(300) check(W.asks == n, "with a single request")
    W = both({ [135] = 2, [136] = 2, [137] = 2, [134] = 2 }) W.at[1] = { 135, 0 } W.run(100)
    check(W.on() == "134 135 136 137 139 140" and W.moved == 0, "in another part of the story nothing is kept on")
    W.at[1] = { 134, 0 } W.run(100) check(W.moved == 1, "and they go with player 1 when their area is unloaded")
    W = both(nil, 143) W.at[1] = { 139, 0 } W.run(300) check(W.on() == "135 136 137 139 140 141 142 144" and W.errors == 0 and W.moved == 0, "a map the game does not have at the moment is left out")
    -- Any two places of any town: on and ready, what the game would have for each of the two, and player 1's as the game wants it.
    local r = 7
    local function dice(k) r = (r * 1103515245 + 12345) % 2147483648 return (r >> 8) % k end
    local wrong, cases, more, errors = 0, 0, 0, 0
    for _ = 1, 60 do
        local near, far, hops = {}, {}, {}
        for id = 1, 14 do
            hops[id] = dice(3)
            for _, area in ipairs({ 0, 1, ANY }) do
                local l = {}
                for i = 1, dice(4) do l[i] = { 1 + dice(14), ({ 0, 0, 1, ANY })[1 + dice(4)] } end
                if #l > 0 then near[id * 8 + area] = l end
            end
        end
        for i = 1, 5 do far[i] = { 1 + dice(14), dice(2), 1 + dice(14), dice(2), both = dice(2) == 0, no = dice(5) == 0 or nil } end
        far[#far + 1] = { 1, 0, 14 }
        for id = 1, 14 do near[id * 8] = near[id * 8] or {} end
        local W = game(near, far, hops)
        for _ = 1, 6 do
            W.at = { { 1 + dice(14), dice(2) }, { 1 + dice(14), dice(2) } }
            W.run(60)
            local a, b = W.needs(W.at[1][1], W.at[1][2]), W.needs(W.at[2][1], W.at[2][2])
            cases = cases + 1
            for i, m in pairs(W.m) do
                local one, two = a[i] or { 0, 0 }, b[i] or { 0, 0 }
                if m.now.Target ~= max(one[1], two[1]) or one[1] >= two[1] and m.now.Reason ~= one[2] then wrong = wrong + 1 end
                if two[1] > one[1] then more = more + 1 if m.now.Reason ~= 4 and m.now.Reason ~= 5 then wrong = wrong + 1 end end
            end
        end
        errors = errors + W.errors
    end
    check(wrong == 0 and errors == 0 and more > 300, string.format("any two places: what each of them needs, and player 1's first (%d cases, %d maps for player 2 alone)", cases, more))
end
do  -- the pace
    local GAIT = "local C, N, log, comp, addr, abs, min, max, floor, sqrt, pi, os = ...\n" .. cut("C.gait_setup = function()", "---------------------------------------------------------------- passages with an animation")
    for _, tag in ipairs({ true, false }) do
        local clock, lines = 0, {}
        local function mem(id, v) return { id = id, v = v, read_float = function(s, a) return s.v[a] or 0 end, write_float = function(s, a, x) s.v[a] = x end } end
        local pc = mem(1, { [0xC8] = 0.1, [0xCC] = 0.5, [0xD0] = 0.1, [0xD4] = 0.2, [0xD8] = 0.1, [0xDC] = 0.3, [0xE0] = 0.1, [0xE4] = 0.9 })
        local u, shared = {}, mem(50, { [0x20] = 0.1, [0x24] = 0.1 })
        local function set(n) return { get_field = function(_, k) if n == "MoveRotationSpeed" and k ~= "Strafe" then return shared end u[n .. k] = u[n .. k] or mem(#n * 100 + #k, { [0x20] = 0.1, [0x24] = 0.1 }) return u[n .. k] end } end
        local base, play, layer, jog = 1, 1, 1, { true, true }
        local pos = { { x = 0, z = 0, a = 0 }, { x = 0, z = 0, a = 0 } }
        local function tr(i) return { call = function(_, m) return m == "get_AxisZ" and { x = math.sin(pos[i].a), z = math.cos(pos[i].a) } or pos[i] end } end
        local mo = { call = function(_, m) return m == "get_PlaySpeed" and play or { call = function(_, _, v) layer = v end } end }
        local msc = { call = function(_, m, v) if m == "set_PlaySpeed" then base = v elseif m == "get_Motion" then return mo end end }
        local function who(i) return { call = function(_, m) return m == "get_GameObject" and { call = function() return tr(i) end } or m == "get_IsJog" and jog[i] or m == "get_NpcMotionSpeedController" and msc or false end } end
        local C = { n = 0, p1 = who(1), p2 = who(2), tr2 = tr(2), ctrl = { call = function() return { get_field = function(_, n) return set(n) end } end } }
        assert(load(GAIT, "paso"))(C, "offline.", { info = function(s) lines[#lines + 1] = s end }, function() return pc end, function(o) return o and o.id or 0 end, math.abs, math.min, math.max, math.floor, math.sqrt, math.pi, { clock = function() return clock end })
        local order = 1.2                       -- what the game adds to a companion on its own
        if not tag then order = 1 end
        local function run(n) for _ = 1, n do C.n, clock = C.n + 1, clock + 1 / 60 C.gait()
            play = tag and base * order or 1 base = 1
            for i, v in ipairs({ 3, 3.5 }) do if jog[i] then pos[i].z = pos[i].z + v * (i == 2 and play * layer or 1) / 60 end end end end
        run(1500)
        local z = pos[2].z run(60)
        local v = pos[2].z - z
        check(math.abs(v - 3) < 0.05, string.format("player 2 ends up jogging at player 1's speed (%s): %.2f m/s", tag and "through the game" or "through the layer", v))
        jog[2] = false run(5) check(layer == 1 and C.pace.want == nil, "and standing or aiming stays at normal speed")
        check(shared.v[0x24] == 0.9 and u.CharacterRotationSpeedHold.v[0x24] == 0.2 and u.CharacterRotationSpeedJog.v[0x24] == 0.5, "turns with player 1's settings")
    end
end
do  -- player 2 not walking
    local WALK = "local C, N, log, obj, moves, free_part, Vector3f, sqrt = ...\n" .. cut("C.walk_setup = function()", "---------------------------------------------------------------- player 2 left far behind")
    local calls, st, p, wall = {}, { get_IsEvent = true, get_EventIdleNo = 3, get_CharacterControllerEnabled = false, get_GroundFixerEnabled = true }, { x = 0, y = 0, z = 0 }, false
    local sub = { call = function(_, m, a) calls[#calls + 1] = m .. tostring(a or "") end }
    local C = { dir = { x = 0, z = 1 }, p1 = { call = function() return false end } }
    C.p2 = { call = function(_, m, a)
        if m == "setPosition" then p.x, p.z = a.x, a.z return end
        if m == "get_WallHitChecker" or m == "get_RestrictionCollector" then return sub end
        if m:sub(1, 4) == "get_" then return st[m] end
        calls[#calls + 1] = m
        if m == "setEventMode" then st.get_IsEvent = a elseif m == "set_CharacterControllerEnabled" then st.get_CharacterControllerEnabled = a end
    end }
    assert(load(WALK, "caminar"))(C, "offline.", { info = function() end }, function(o) return o end, function() return "" end, function() return wall and 0.2 or 1 end, { new = function(x, y, z) return { x = x, y = y, z = z } end }, math.sqrt)
    local function run(n, on) for _ = 1, n do C.walk(p, on ~= false, 1 / 60) end end
    run(20) run(5, false) run(20) check(#calls == 0, "standing still for a short while touches nothing")
    st.get_IsJog = true run(120) check(#calls == 0, "pushing a wall with its animation touches nothing") st.get_IsJog = nil
    run(40) local all = table.concat(calls, " ")
    check(st.get_IsEvent == false and st.get_CharacterControllerEnabled == true and all:find("Layer%)4") and not all:find("Layer%)8") and p.z == 0, "stuck: removes the story's restrictions and leaves its own")
    run(60) check(p.z > 0.2, "if they still do not walk they are moved by hand")
    local z = p.z wall = true run(30) check(p.z == z, "moved by hand they do not go through walls either") wall = false
    st.get_IsWalk = true run(1) z = p.z run(30) check(p.z == z, "once they walk by themselves they are let go")
    calls = {} C.p1 = { call = function() return true end } st.get_IsEvent = true C.loose() check(#calls == 0, "touches nothing in the middle of a scene")
end
do  -- the stick and how the body turns
    local STICK = "local C, log, obj, moves, sqrt, Vector3f, sin, cos = ...\n" .. cut("C.stick_setup = function()", "local function control()")
    local face, C = { x = 0, z = 1 }, {}
    C.tr2 = { call = function() return face end }
    assert(load(STICK, "palanca"))(C, { info = function() end }, function(o) return o end, function() return "" end, math.sqrt, nil, math.sin, math.cos)
    local x, y = C.stick(0.1, 0.9) check(x == 0.1 and y == 0.9, "near the axes the direction does not jump")
    x, y = C.stick(0, 0) check(y == 0.9, "going through the middle does not stop them")
    for _ = 1, 5 do x, y = C.stick(0, 0) end check(x == 0 and y == 0, "letting go does")
    check(C.stick(0.1, 0.1) == 0, "a brush does not move them")
    local v, on = { x = 1, z = 0 }, false
    for _ = 1, 50 do on = on or C.lags(v, 1 / 60) end check(not on, "while it turns by itself it is left alone")
    for _ = 1, 20 do on = on or C.lags(v, 1 / 60) end check(on, "if it has not turned after a second it gets help")
    face = { x = 1, z = 0 } check(not C.lags(v, 1 / 60), "and once there it is let go")
end
do  -- passages with an animation, and health
    local PASS = "local C, N, life, log, sdk, thread, native, addr, abs, min, max, floor, sqrt, Vector3f, moves, gun, comp, try, obj, B = ...\n" .. cut("C.pass_setup = function()", "---------------------------------------------------------------- Carlos with Jill's weapons")
    local hooks, lines, kept = {}, {}, {}
    local function vec(x, y, z) return { x = x, y = y, z = z } end
    local function go(id, p) local o = { id = id } o.call = function(_, m) if m == "get_Name" then return "persiana" elseif m == "get_Transform" then return { call = function(_, k) return k == "get_AxisZ" and vec(0, 0, 1) or p end } end end return o end
    local p1, p2 = vec(50, 0, 0), vec(0.2, 0, -0.4)
    local g1, g2, st = go(1, p1), go(2, p2), { on1 = false, jack = false }
    local C = { n = 0, tr2 = { call = function(_, m) return m == "get_AxisZ" and vec(0, 0, 1) or p2 end }, ctrl = { call = function() end } }
    local gim = { id = 9, yes = true, long = 3, off = 0.5 } gim.add_ref = function(s) return s end
    gim.get_field = function(_, n)
        if n == "StartLength" then return gim.long elseif n == "_DistMoveStartOffset" then return gim.off elseif n == "_colWidth" then return 1 elseif n == "_AreaLimit" then return { get_field = function() return 0 end } end
        return gim.rno
    end
    gim.set_field = function(_, n, v) if n == "_Type" then gim.ty = v else gim.rno = v end end
    __ctx = { set = function(at, _, x) st.lane = at == 516 and x or "mal" end, inside = function() return st.as == true end }
    gim.get_type_definition = function() return { get_full_name = function() return st.kind or "offline.gimmick.action.GimmickLadder" end } end
    local gg = go(9, vec(0, 0, 0))
    local function fire(name, ...) local h = hooks[name] local args = { 0, ... } local r = h[1] and h[1](args) return args, r, h[2] end
    gim.call = function(_, m, a)
        if m == "get_Valid" then return true elseif m == "isSleepTrigger" then return gim.sleep == true elseif m == "get_IsOccupied" then return false
        elseif m == "get_GameObject" then return gg
        elseif m == "startJack" then
            if not gim.yes then return false end
            gim.side = a
            gim.who = fire("execPlayerJack", 9, 77, 0)[4]
            fire("startJackSub", 9, 500)
            gim.cam, gim.flag = select(2, fire("setOverwriteGimmickParam", 1, 1)), select(2, fire("setFlag", 1, 1))
            if gim.who == 2 then st.jack = not gim.dud end
            return true
        elseif m == "startCreep" or m == "startJump" then gim.rno = 1 end
    end
    C.p1 = { id = 11, call = function(_, m) if m == "get_GameObject" then return g1 elseif m == "get_IsJackFromGimmick" then return st.on1 elseif m == "get_JackDominator" then return { call = function() return { call = function() return gim end } end } end return false end }
    C.p2 = { id = 12, call = function(_, m, a) if m == "get_GameObject" then return g2 elseif m == "get_IsJack" then return st.jack elseif m == "setPosition" then p2.x, p2.y, p2.z = a.x, a.y, a.z elseif m == "get_JackDominator" then return { call = function() st.jack = false end } elseif m:find("Force") then st[m] = a end end }
    local life = { now = 1200, full = 1200 }
    local gun, loaded = { ok = true, ty = 31 }, {}
    local dm = { call = function(_, m, w) if m == "addMotionResource" then loaded[w] = true end return loaded[w] == true end }
    local sdk = { PreHookResult = { SKIP_ORIGINAL = 1 }, to_ptr = function(v) return v end, to_int64 = function(v) return v end, typeof = function(n) return n end, to_managed_object = function(v)
        if v ~= 77 then return { get_field = function() return { id = v == 500 and 12 or 11 } end } end
        return { get_field = function(_, n)         -- what the game prepares for the animation: where to stand and where to face
            local kind = n == "InterpRot" and (st.flat and "TargetRotSet" or "TargetRotNullOffset") or n == "InterpPos" and "TargetPosNullOffset"
            return kind and { get_type_definition = function() return { get_full_name = function() return "offline.gimmick.action.InterpolationUtil." .. kind end } end, set_field = function(_, f, x) st.point = kind .. f .. tostring(x) end }
        end }
    end }
    sdk.hook = function(m, a, b) hooks[m] = { a, b } end
    sdk.find_type_definition = function() return { get_method = function(_, m) if m:find("getHitPointVital") then return { call = function(_, _, v) return v > 800 and 0 or v > 400 and 1 or 2 end } end return m end } end
    local scene = { call = function(_, _, n) return n:find(st.scene or "Creep") and { get_elements = function() return { gim } end } or nil end }
    local on = 1                                -- the thread
    assert(load(PASS, "pasos"))(C, "offline.", life, { info = function(s) lines[#lines + 1] = s end }, sdk, { get_hook_storage = function() return kept end, get_id = function() return on end }, function() return scene end, function(o) return o and o.id or 0 end,
        math.abs, math.min, math.max, math.floor, math.sqrt, { new = vec }, function() return "" end, gun, function(o, n) return st.comp and st.comp(o, n) or dm end, function(_, f, ...) return f(...) end, function(o) return o end, { L2 = 512 })
    local function run(n) for _ = 1, n do C.n = C.n + 1 C.passes() end end
    local function push() C.tap = 32 run(1) C.tap = 0 end
    local function clean() C.pass.no, C.pass.known, C.pass.used, C.pass.trails, C.pass.list, C.pass.at = {}, {}, {}, {}, {}, -1000 end
    C.dir = vec(0, 0, -1) run(60) check(not C.gate, "away from the passage there is no X")
    C.dir = vec(0, 0, 1) run(300) check(C.gate and not gim.side and p2.z == -0.4, "pushing brings up the X, and nothing happens until it is pressed")
    push() check(gim.side == 0 and gim.who == 2 and gim.rno == 1 and st.jack, "the X runs the game's animation with player 2")
    check(gim.cam == 1 and gim.flag == 1, "without touching player 1's camera or story") check(st.lane == 0.2, "and they stand where they are, not where player 1 is")
    local front = "isFront(offline.InputDefine.Kind, System.Single, System.Boolean)"
    fire("updateGimmick", 9) local now = hooks[front][2](0) hooks.updateGimmick[2]() check(now == 1 and hooks[front][2](0) == 0, "it goes on by itself, and player 1's stick is as it was")
    fire("updateGimmick", 9) on = 2 local other = hooks[front][2](0) fire("updateGimmick", 5) hooks.updateGimmick[2]() on = 1 now = hooks[front][2](0) hooks.updateGimmick[2]()
    check(other == 0 and now == 1 and hooks[front][2](0) == 0, "and another mechanism that the game updates at the same time in another thread does not get mixed in")
    check(fire("execPlayerJack", 9, 77, 0)[4] == 0 and select(2, fire("setOverwriteGimmickParam", 1, 1)) == nil and select(2, fire("setFlag", 1, 1)) == nil, "other than that player 1 uses it as always")
    run(100) p2.z = 3.4 st.jack = false run(20) check(C.pass.now == nil and C.pass.move == nil and p2.z == 3.4, "at the end they are on the other side")
    C.dir = vec(0, 0, -1) run(80) push() check(gim.side == 1 and st.jack, "and can come back")
    st.jack = false run(120) check(p2.z < 0.1 and not C.pass.move, "if the animation is cut they walk across anyway")
    gim.yes, C.dir, C.yaw = false, nil, 0 run(80) check(C.gate ~= nil and p2.z < 0.1, "standing still and looking at it also brings up the X")
    C.near = {} run(1) check(not C.gate, "with an item next to them the X is for the item") C.near = nil
    C.dir = vec(0, 0, 1) run(10) push() run(4) local soon = p2.z run(130) check(soon > 0 and p2.z > 2.9 and not C.pass.move, "if the game refuses they start walking at once")
    C.hold, C.dir = true, vec(0, 0, -1) run(100) check(not C.gate, "no X while aiming") C.hold = nil
    clean() gim.yes, gim.dud = true, true run(60) push() run(20) local kept_z = p2.z run(140) check(kept_z > 2.9 and p2.z < 0.1 and gim.rno == 0, "if it accepts and never starts, too, and the passage is left free")
    gim.sleep, gim.side, gim.dud, C.dir = true, nil, nil, vec(0, 0, 1) clean() run(200) check(not C.gate, "one closed by the story is not offered")
    -- half-open shutters
    gim.sleep, gim.long, st.scene, p2.z = nil, 1.4, "TerrainJump", -0.9 clean() run(130) check(C.gate and C.gate.z > -0.5 and C.gate.z < 1, "on a shutter the X goes on the shutter") push()
    check(gim.side == 0 and gim.ty == 0 and gim.rno == 1 and st.jack and p2.z == -0.9, "the half-open shutter uses Jill's animation, without a jump") run(30) p2.z = 2 st.jack = false run(80) check(p2.z == 2 and not C.pass.move, "and they end up on the other side without being moved")
    C.dir = vec(0, 0, -1) run(30) push() run(120) check(st.jack and p2.z < -1, "if the animation runs but does not move them, they are carried while it runs") st.jack = false run(80)
    for _, bad in ipairs({ { nil, 0.5 }, { -1, 0.5 }, { 0 / 0, 0.5 }, { 1 / 0, 0.5 } }) do       -- the game had the shutter and the mod was leaving it out
        gim.long, gim.off, gim.side, p2.z, C.dir = bad[1], bad[2], nil, -0.9, vec(0, 0, 1) clean() run(130) push()
        check(gim.side == 0 and C.pass.now and C.pass.now.to.z >= 1.2, "with a strange size (" .. tostring(bad[1]) .. ") it can be crossed all the same") st.jack = false run(100)
        check(p2.z > 1.2, "and they get there")
    end
    gim.long, gim.off, gim.yes, p2.z, C.dir = 1.4, 0.5, false, -0.9, nil clean() C.yaw = 0 run(130) push() run(20) check(p2.z > -0.9 and p2.z < 0.5, "without an animation they walk") run(100) check(p2.z > 1.2, "until they are well inside")
    C.yaw, C.dir = math.pi, nil run(60) push() run(120) check(p2.z < -1.2, "and come out again") C.yaw, gim.yes = 0, true
    -- one the search does not bring, but player 1 used
    st.scene, gim.side, p2.z = "none", nil, -0.6 clean() run(130) check(not C.gate, "without seeing it there is nothing to cross")
    st.kind, C.dir = "offline.escape.gimmick.action.EsGimmickTerrainJump", nil p1.x, p1.y, p1.z = 0, 0, -0.5 run(1) st.on1 = true run(40) p1.z = 3.6 st.on1 = false run(1) p1.x = 60 gim.sleep = true
    C.dir = vec(0, 0, 1) run(40) push() check(gim.side == 0 and st.jack and C.pass.now.to.z == 3.6, "one player 1 used is learned, even if it closes later") p2.z = 3.6 st.jack = false run(80)
    st.kind, gim.sleep = nil, nil clean()
    -- a ladder: player 1 goes first
    p2.x, p2.z = 20, 0 p1.x, p1.z, p1.y = 20, 0.3, 0 C.dir = nil run(1) st.on1 = true run(50) p1.y, p1.z = 4, 1 st.on1 = false run(1) p1.x = 60
    C.dir = vec(0, 0, 1) run(200) check(p2.y < 1 and C.gate, "against the ladder the X comes up, and it does not climb by itself") push() run(80) check(p2.y > 3.9, "where player 1 went through, player 2 goes later")
    C.dir = vec(0, 0, -1) run(200) check(p2.y > 3.9 and C.gate, "pushing does not take them down") push() run(80) check(p2.y < 1, "the X does")
    check(not st.point, "with Jill's skeleton or a companion the game turns them as it wants")
    local lent2 = { real = true, R = { lend = function(g) st.lent = g or false end, as = function(f, ...) st.as = true return f(...) end } }
    for k, v in pairs(lent2) do C[k] = v end
    st.scene, gim.side, p2.x, p2.y, p2.z, st.lane = "Creep", nil, 0.2, 0, -0.4, nil clean() C.dir = vec(0, 0, 1) run(100) push()
    check(gim.side == 0 and st.lent == gg and st.as and gim.who == 2 and not st.lane, "with the playable character the mechanism runs as theirs") p2.z = 3.4 st.jack = false run(80) check(st.lent == false, "and at the end it is given back")
    check(st.point == "TargetRotNullOffset_NullOfsnil", "and faces the way it is crossed, without the point of the skeleton that looks back in Carlos's")
    st.point = nil fire("execPlayerJack", 9, 77, 0) check(not st.point, "player 1 turns as always")
    st.flat, gim.side, C.dir = true, nil, vec(0, 0, -1) run(80) push() check(gim.side == 1 and gim.who == 2 and not st.point, "a passage that says by itself where to face is left alone")
    st.flat, st.jack = nil, false p2.z = -0.4 run(80)
    C.real, C.R, __ctx, st.scene = nil, nil, nil, "none" clean() run(130)
    -- salud
    local bank = "onUpdateTargetBankType"
    local function pick(id) kept = {} st.set_IsForceCaution, st.set_IsForceDanger = nil, nil hooks[bank][1]({ 0, id }) local a, b = st.set_IsForceCaution, st.set_IsForceDanger hooks[bank][2]() return a, b end
    check(pick(500) == nil, "fine, they walk as usual")
    life.now = 700 check(pick(500) == true and st.set_IsForceCaution == false, "hurt, it uses the motions for hurt, and only while they are picked")
    life.now = 100 check(select(2, pick(500)) == true and C.vital == 2, "badly hurt, the ones for badly hurt") check(pick(501) == nil, "player 1 is not touched")
    -- the game picks the set only when it is told to: with the health of player 2, and when a weapon arrives in their hand
    local hand, picks, old2 = 22, 0, C.p2
    local ctl = { call = function(_, m) if m == "updateTargetBankType()" then picks = picks + 1 end end }
    C.p2 = { id = 12, call = function(_, m) if m == "get_EquipWeaponType" then return hand elseif m == "get_TargetBankController" then return ctl end end }
    local function run2(n) picks = 0 for _ = 1, n do C.n = C.n + 1 C.posture() end return picks end
    life.now, gun.ty = 1200, 22
    check(run2(60) == 1, "the set of motions is asked for once") life.now = 700 check(run2(60) == 1, "and again when the health changes") life.now = 1200 check(run2(60) == 1, "or gets better")
    hand = 0 check(run2(60) == 0, "with empty hands it is left alone") hand = 22 check(run2(60) == 1, "and with a weapon again it is asked for") C.p2.id = 13 check(run2(60) == 1, "a new character starts afresh")
    C.p2 = old2
end
do  -- Carlos with Jill's weapons
    local CARLOS = "local C, gun, N, log, sdk, thread, comp, addr, obj, try, abs, min, max, sqrt, straight = ...\n" .. cut("C.carlos_setup = function()", "---------------------------------------------------------------- lights")
    -- Places as a position and a quaternion, worked out in a different way from the mod's.
    local function vec(x, y, z, w) return { x = x, y = y, z = z, w = w } end
    local function spin(x, y, z, deg) local l, a = math.sqrt(x * x + y * y + z * z), math.rad(deg) / 2 local k = math.sin(a) / l return vec(x * k, y * k, z * k, math.cos(a)) end
    local function turn(q, v)
        local x, y, z = q.y * v.z - q.z * v.y + q.w * v.x, q.z * v.x - q.x * v.z + q.w * v.y, q.x * v.y - q.y * v.x + q.w * v.z
        return vec(v.x + 2 * (q.y * z - q.z * y), v.y + 2 * (q.z * x - q.x * z), v.z + 2 * (q.x * y - q.y * x))
    end
    local function times(a, b) return vec(a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y, a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x, a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w, a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z) end
    local function pose(x, y, z, q) return { p = vec(x, y, z), q = q } end
    local function on(a, b) local v = turn(a.q, b.p) return { p = vec(a.p.x + v.x, a.p.y + v.y, a.p.z + v.z), q = times(a.q, b.q) } end
    local function back(a) local q = vec(-a.q.x, -a.q.y, -a.q.z, a.q.w) local v = turn(q, a.p) return { p = vec(-v.x, -v.y, -v.z), q = q } end
    local BASE = { vec(1, 0, 0), vec(0, 1, 0), vec(0, 0, 1) }
    local function rows(a) local o = {} for i = 1, 3 do local v = turn(a.q, BASE[i]) o[#o + 1], o[#o + 2], o[#o + 3] = v.x, v.y, v.z end o[10], o[11], o[12] = a.p.x, a.p.y, a.p.z return o end
    local function thing(where, more)                -- a joint or a transform
        local o = {} o.add_ref = function(s) return s end
        o.call = function(_, m, v)
            local a = where()
            if m == "get_Position" then return a.p end
            local k = m:match("^get_Axis(%u)$")
            if k then return turn(a.q, BASE[k:byte() - 87]) end
            return more and more(m, v)
        end
        return o
    end
    local function world()
        local w = { hand = pose(3, 1.2, -2, spin(0.2, 1, 0.1, 70)), loaded = { [3] = true, [4] = true, [7] = true }, weapons = {}, asks = {}, feeds = {}, ends = {}, lines = {}, hooks = {}, kept = {}, layers = {}, button = 0, turns = {} }
        local function weapon(ty, at, hundred, one)
            local g = { id = 900 + ty, ty = ty, add_ref = function(s) return s end }
            local joints = { _100 = hundred, _101 = one }
            local t = thing(function() return on(w.hand, at) end, function(m, v)
                if m == "get_LocalPosition" then return at.p elseif m == "get_LocalRotation" then return at.q elseif m == "get_ParentJoint" then return w.from or "r_weapon"
                elseif m == "getJointByName" and joints[v] then return thing(function() return on(on(w.hand, at), joints[v]) end) end
            end)
            g.call = function(_, m, n) if m == "get_Valid" then return not g.absent elseif m == "get_GameObject" then if g.absent then error("the game raised an exception (System.InvalidOperationException)") end return { call = function() return t end } elseif m:find("executeReload") then w.feeds[#w.feeds + 1] = { ty, n, w.as, w.C.n } elseif m == "executeEndReload" then w.ends[#w.ends + 1] = { ty, w.as } if w.obeys then w.over = true end elseif m == "getReloadableBulletNumber" then return w.room or 4 elseif m == "get_Motion" then return ty == 11 and w.pump and { call = function(_, k) return k == "getLayerCount" and 1 or w.pump end } or nil
                elseif m == "get_WeaponParts" then return w.parts and w.parts[g.ty] elseif m == "get_MuzzleJoint" then return w.muzzle and thing(function() return w.muzzle end) end end
            g.at, g.hundred, g.one = at, hundred, one
            w.weapons[ty] = g
        end
        weapon(7, pose(0.005, 0.005, 0.008, spin(1, 0.3, 0.2, 100)), pose(0.02, -0.05, 0.03, spin(0.1, 0.4, 1, 60)), pose(0.015, -0.045, 0.01, spin(0.1, 0.5, 1, 50)))
        weapon(31, pose(0.01, -0.004, 0.02, spin(1, 0.5, -0.2, 80)), pose(0.02, -0.2, -0.05, spin(1, 0, 0, 170)), pose(0.018, -0.05, 0.012, spin(0.2, 0.5, 1, 55)))
        weapon(11, pose(0, 0, 0, spin(0, 1, 0, 10)), pose(0.3, 0, 0, spin(1, 0, 0, 20)))
        w.weapons[4], w.weapons[32] = setmetatable({ id = 904, ty = 4 }, { __index = w.weapons[7] }), setmetatable({ id = 932, ty = 32 }, { __index = w.weapons[31] })
        local C, gun = { n = 0, real = true, layers = function() return "" end, R = {} }, {}
        C.R.as = function(f, ...) w.as = true local r = f(...) w.as = nil return r end
        C.pad = { call = function() return w.button end }
        w.C, w.gun = C, gun
        local sdk = { hook = function(m, a, b) w.hooks[m] = { a, b } end, to_int64 = function(v) return v end, to_ptr = function(v) return v end, to_managed_object = function(v) return v end,
            get_managed_singleton = function() return { call = function(_, m) return m == "get_ViewShieldPoint" and w.point[w.as and 2 or 1] or w.sight end } end,
            find_type_definition = function() return { get_method = function(_, m) return m:find("^isOn") and { call = function(_, _, k) return k == 256 and w.trigger == true or k == 1 << 51 and w.dodge == (w.as and 2 or 1) or k == 1 and w.stick == true end } or m end } end,
            create_instance = function(ty) assert(ty == "via.motion.MotionInfo") local o = { add_ref = function(s) return s end } o.call = function(_, m) return m == "get_MotionName" and o.name or o.long end return o end }
        w.straight = 0.95
        -- what each joint turns while aiming, for each weapon (LookAtBase.Work)
        w.work = { add_ref = function(s) return s end, get_field = function() return { get_field = function() return { call = function(_, _, ty) return w.turns[ty] end } end } end,
            call = function(_, m, v) if m == "get_UserData" then return w.now elseif m == "changeUserData" then w.now, w.changes = v, (w.changes or 0) + 1 elseif m == "get_WorkBlendRate" then return 1 end return true end }
        w.setup = function() assert(load(CARLOS, "carlos"))(C, gun, "offline.", { info = function(s) w.lines[#w.lines + 1] = s end }, sdk, { get_hook_storage = function() return w.kept end },
            function(o, n) return o and (n:find("DynamicMotion") and w.dm or n:find("PlayerLookAt") and { get_field = function() return w.work end }) end, function(o) return o and o.id or 0 end, function(o) return o end, function(_, f, ...) return f(...) end, math.abs, math.min, math.max, math.sqrt, function() return w.straight end) end
        w.dm = { call = function(_, m, g) if m == "hasMotionResource" then return w.loaded[g] == true end w.asks[#w.asks + 1] = g if w.arrives then w.loaded[g] = true end end }
        for i = 0, 6 do                             -- the last one is not the character's: it is the weapon's own
            local l = { rate = 1, frame = 0, long = 40 }
            l.call = function(_, m, v)
                if m == "get_BlendRate" then return l.rate elseif m == "set_BlendRate" then l.rate = v elseif m == "get_Frame" then return l.frame elseif m == "get_EndFrame" then return l.long elseif m == "set_Frame" then l.moves = (l.moves or 0) + 1 if not l.stubborn then l.frame = v end
                elseif m == "get_HighestWeightMotionNode" then return l.name and { call = function() return l.name end } end
            end
            w.layers[i] = l
        end
        function w.person(i, kind)
            local c = { id = 10 + i, kind = kind, ty = 0, group = 0, no = 0 }
            c.eq = { call = function(_, m, g) if m == "getWeapon" then return not w.unarmed and w.weapons[g] or nil end return w.weapons[c.ty] end }
            c.bank = { call = function(_, m)
                if m ~= "updateTargetBankType()" then return c.group end
                c.picks = (c.picks or 0) + 1
                w.kept = {}
                w.hooks.getTargetBankType[1]({ 0, 5, c.id })
                c.group = w.hooks.getTargetBankType[2](0x1000000 | (c.ty == 31 and 0x100 or 0) | c.ty)
            end }
            c.call = function(_, m)
                if m == "get_SurvivorType" then return c.kind elseif m == "get_EquipWeaponType" then return c.ty elseif m == "get_IsHold" then return c.hold == true elseif m == "get_IsReload" then return c.reload == true
                elseif m == "get_Inventory" then return { call = function() return { call = function() return c.rounds or 0 end } end } elseif m == "get_EnableAttack" then return c.free ~= false
                elseif m == "get_IsJack" then return c.jack == true elseif m == "get_Equipment" then return c.eq elseif m == "get_TargetBankController" then return c.bank
                elseif m == "get_Motion" then
                    return { call = function(_, k, n, i, o)
                        local b = w.banks
                        if k == "getActiveMotionBankCount" then return b and #b + 1 elseif k == "getActiveMotionBank" then return { call = function() return b[n][1] end } end
                        for _, e in pairs(b or {}) do
                            if e[1] == n and k == "getMotionCount(System.UInt32)" then return #e - 1 end
                            if e[1] == n and k:find("getMotionInfoByIndex") then o.name, o.long = e[i + 2], n + 40 + i return true end
                        end
                        return k == "getLayerCount" and 6 or w.layers[n]
                    end }
                elseif m == "get_GameObject" then return { call = function() return thing(function() return w.hand end, function(_, n) return thing(function() return w.hand end) end) end } end
            end
            c.bits = { call = function(_, m, v) if m == "set_Inhibit" then c.no = v end return m == "get_Acceptable" and (c.keeps or 0) or c.no end, waits = 0, read_dword = function(b, a) assert(a == 0x1C) return b.waits end, write_dword = function(b, a, v) assert(a == 0x1C) b.waits = v end }
            c.ord = { call = function(_, m) return m == "get_Condition" and c or c.bits end }
            local mem = {}
            c.arm = { mem = mem, on = 1, add_ref = function(s) return s end, read_byte = function(s) return s.on end, read_qword = function(_, a) assert(a == 0x58) return c.id end,
                read_float = function(_, a) return mem[a] or 0 end, write_float = function(_, a, v) assert(a >= 0x90 and a < 0xD0) mem[a] = v end, get_field = function() return { read_float = function() return 1 end } end }
            C["p" .. i] = c
            return c
        end
        function w.equip(c, ty) c.ty = ty c.bank:call("updateTargetBankType()") end
        function w.ask(c)                           -- what the game does for the left arm: its order, and then ours has a chance
            local g = w.weapons[c.ty]
            local r = rows(g and g.hundred and on(on(w.hand, g.at), g.hundred) or pose(0, 0, 0, vec(0, 0, 0, 1)))
            for k = 0, 3 do for i = 0, 2 do c.arm.mem[0x90 + 16 * k + 4 * i] = r[3 * k + 1 + i] end end
            w.hooks.applyMatrix[1]({ 0, c.arm })
        end
        function w.run(n, f) for _ = 1, n do C.n = C.n + 1 C.carlos() if f then f() end for i = 1, 2 do local c = C["p" .. i] if c then w.ask(c) end end end end
        function w.off(c, a)                        -- how far the order is from a place, axes included
            local r, d = rows(a), 0
            for k = 0, 3 do for i = 0, 2 do d = math.max(d, math.abs((c.arm.mem[0x90 + 16 * k + 4 * i] or 0) - r[3 * k + 1 + i])) end end
            return d
        end
        function w.said(x) for _, l in ipairs(w.lines) do if l:find(x, 1, true) then return true end end return false end
        return w
    end
    local w = world() w.setup()
    local C, p7, p31 = w.C, w.weapons[7], w.weapons[31]
    local jill, carlos = w.person(1, 2), w.person(2, 0)
    -- the motions and the left hand of a magnum
    w.equip(jill, 31) w.equip(carlos, 7) carlos.hold, jill.hold = true, true w.run(10)
    local mine, hers = on(on(w.hand, p7.at), p7.hundred), on(on(w.hand, p31.at), p31.hundred)
    check(w.off(carlos, mine) < 1e-9 and carlos.group == 0x1000007, "with a pistol nothing is changed")
    w.run(30) check(w.off(carlos, mine) < 1e-9 and w.said("left hand from r_weapon"), "and where his left hand goes is measured")
    w.equip(carlos, 31) check(carlos.group == 0x1000007, "Carlos uses a magnum with the motions of his pistol, from the first frame, and the health stays") w.run(3)
    check(w.off(carlos, mine) < 1e-6, "and his left hand goes where it goes with the pistol: " .. string.format("%.7f", w.off(carlos, mine)))
    for i = 1, 5 do w.hand = pose(i, 1 + i / 10, -i, spin(i, 1, 2 - i, 40 * i)) w.run(1) check(w.off(carlos, on(on(w.hand, p7.at), p7.hundred)) < 1e-6, "however he moves, " .. i) end
    hers = on(on(w.hand, p31.at), p31.hundred) check(w.off(jill, hers) < 1e-9 and jill.group == 0x100011F, "Jill's magnum is not touched")
    carlos.arm.on = 0 w.run(1) check(w.off(carlos, hers) < 1e-9, "nor is an arm the game leaves free, as when reloading") carlos.arm.on = 1
    w.equip(carlos, 32) w.run(40) check(carlos.group == 0x1000020 and w.off(carlos, on(on(w.hand, p31.at), p31.hundred)) < 1e-9, "the one from the shop was made for both of them: it is left as it is") w.equip(carlos, 31) w.run(2)
    local n = carlos.picks w.run(300) check(carlos.picks == n, "and nothing is asked again on every frame")
    w.loaded[7] = nil w.run(6) check(carlos.group == 0x1000004, "if he gives that pistol away another one is used") w.loaded[4], w.loaded[3] = nil, nil w.run(6)
    check(carlos.group == 0x100011F and w.asks[1] == 7, "without any, the magnum's own motions while a pistol's are asked for") w.arrives = true w.run(70) check(carlos.group == 0x1000004, "and they are used when they arrive")
    -- a weapon that is in his hands before it is in the scene, as when he comes back
    w = world() w.setup() carlos = w.person(2, 0) w.weapons[7].absent = true w.equip(carlos, 7) local calm, why = pcall(w.run, 5) w.weapons[7].absent = nil carlos.hold = true w.run(40)
    check(calm and w.said("left hand from r_weapon"), "a weapon that has not arrived yet is waited for: " .. tostring(why))
    -- a magnum before any pistol
    w = world() w.setup() C, p7, p31 = w.C, w.weapons[7], w.weapons[31] carlos = w.person(1, 0) carlos.hold = true w.equip(carlos, 31) w.run(1)
    local G18 = { 0.0637, -0.0468, -0.0178, -0.9625, 0.2373, -0.1313, -0.1620, -0.8914, -0.4234, -0.2175, -0.3862, 0.8964 }      -- measured on the console
    local function far_from(c, joint, f)            -- the same as w.off, with the place as twelve numbers
        local d = 0
        for k = 0, 3 do
            local v = turn(joint.q, vec(f[k == 3 and 1 or 3 * k + 4], f[k == 3 and 2 or 3 * k + 5], f[k == 3 and 3 or 3 * k + 6]))
            for i, n in ipairs({ "x", "y", "z" }) do d = math.max(d, math.abs(c.arm.mem[0x90 + 16 * k + 4 * (i - 1)] - v[n] - (k == 3 and joint.p[n] or 0))) end
        end
        return d
    end
    check(far_from(carlos, w.hand, G18) < 1e-3, string.format("without having measured a pistol, where his left hand goes with the G18, from the first frame: %.5f", far_from(carlos, w.hand, G18))) check(carlos.group == 0x1000007, "and it works for player 1 too")
    w.equip(carlos, 7) w.run(30) w.equip(carlos, 31) w.run(3) check(w.off(carlos, on(on(w.hand, p7.at), p7.hundred)) < 1e-6, "once a pistol is measured, the exact one")
    w = world() w.from = "another" w.setup() C, p7, p31 = w.C, w.weapons[7], w.weapons[31] carlos = w.person(1, 0) carlos.hold = true w.equip(carlos, 31) w.run(3)
    local bigger = on(back(p7.one), p7.hundred)
    check(w.off(carlos, on(on(on(w.hand, p31.at), p31.one), bigger)) < 1e-6, "if it hangs from another joint, Jill's place, moved by what separates hers from his")
    w = world() w.from = "another" w.setup() C, p31 = w.C, w.weapons[31] carlos = w.person(2, 0) w.unarmed = true w.equip(carlos, 31) w.run(3) check(w.off(carlos, on(on(w.hand, p31.at), p31.one)) < 1e-6, "if he carries no pistol, just Jill's")
    w = world() w.from = "another" w.setup() C, p31 = w.C, w.weapons[31] p31.one = nil carlos = w.person(2, 0)
    local lone = w.weapons[31].call p31.call = function(s, m, v) local r = lone(s, m, v) if m ~= "get_GameObject" then return r end return { call = function() local t = r:call() return setmetatable({ call = function(_, k, x) if k == "getJointByName" and x == "_101" then return nil end return t:call(k, x) end }, { __index = t }) end } end
    w.equip(carlos, 31) w.run(40) check(w.off(carlos, on(on(w.hand, p31.at), p31.hundred)) < 1e-9, "and with nothing to go by, what the game says")
    w = world() w.setup() C = w.C carlos = w.person(2, 0) w.weapons[7].hundred = pose(5, 5, 5, spin(1, 0, 0, 0)) carlos.hold = true w.equip(carlos, 7) w.run(40) check(w.said("could not be measured") and not w.said("left hand from"), "a place out of reach is not believed")
    -- for the log: what R1 does with each weapon in the hand
    w = world() w.setup() C = w.C jill, carlos = w.person(1, 2), w.person(2, 0) w.equip(jill, 47) w.equip(carlos, 46) w.run(5) jill.keeps, carlos.bits.waits = 2048, 16384
    local function each_frame() for _, c in ipairs({ jill, carlos }) do w.hooks.updatePrecedeOrder[1]({ 0, c.ord }) end end
    local function dodge(i, x, z)                   -- looking to the right of the map, they end up there
        w.hand, w.dodge = pose(0, 0, 0, spin(0, 1, 0, 90)), i w.run(3, each_frame) w.dodge = nil w.run(12, each_frame) w.hand = pose(x, 0, z, spin(0, 1, 0, 200)) w.run(60, each_frame)
    end
    dodge(1, -1.5, 0) check(w.said("player 1 presses R1 with weapon 47, not aiming, stick still: possible in 45 of 45 frames and asked for in 0, -1.5 m forwards and -0.0 to the left") or w.said("player 1 presses R1 with weapon 47, not aiming, stick still: possible in 45 of 45 frames and asked for in 0, -1.5 m forwards and 0.0 to the left"), "what R1 does with a knife in the hand: Jill steps back")
    w.stick, carlos.hold, w.layers[0].name, w.layers[2].name = true, true, "pl0000_es_0600_Tackle_F", "pl0000_02_FIN_KF01" dodge(2, 1.8, -0.4)
    check(w.said("player 2 presses R1 with weapon 46, aiming, stick pushed: possible in 0 of 45 frames and asked for in 45, 1.8 m forwards and 0.4 to the left; before, 0:pl0000_es_0600_Tackle_F 2:pl0000_02_FIN_KF01; after, 0:pl0000_es_0600_Tackle_F 2:pl0000_02_FIN_KF01"), "and Carlos charges, each with their own button and stick")
    local function presses() local n = 0 for _, l in ipairs(w.lines) do if l:find("presses R1", 1, true) then n = n + 1 end end return n end
    for _ = 1, 5 do dodge(2, 1, 0) end check(presses() == 3, "twice for each way of doing it and no more: " .. presses()) w.equip(carlos, 7) w.run(3) dodge(2, 1, 0) check(presses() == 4, "another weapon is another thing")
    carlos.jack, w.stick = true, nil dodge(2, 1, 0) check(presses() == 4, "R1 is for something else when a zombie has him") carlos.jack = nil C.real = false dodge(2, 1, 0) check(presses() == 4, "and a companion has no R1")
    -- and the motions each of them has for it
    w = world() w.setup() C = w.C carlos, jill = w.person(2, 0), nil w.equip(carlos, 46) w.banks = { [0] = { 5, "pl0000_0160_KFF_Gazing_Idle_F_Loop", "pl0000_es_0421_KFF_Escape_Step_01" }, { 9 }, { 12, "pl0000_es_0421_KFF_Escape_Step_01", "pl0000_es_0600_Tackle_F" } }
    w.run(590) check(not w.said("getting out of the way"), "not right away") w.run(30)
    check(w.said("player 2 has 2 motions for getting out of the way, in 3 banks") and w.said("pl0000_es_0421_KFF_Escape_Step_01 46, pl0000_es_0600_Tackle_F 53"), "the names of the motions for dodging, once each, with how long they are")
    local many = #w.lines w.run(700) check(#w.lines == many, "and only once")
    w = world() w.setup() C = w.C carlos = w.person(2, 0) w.equip(carlos, 46) w.banks = { [0] = { 5 }, { 9, "pl0000_es_0600_Tackle_F" } }
    for i = 1, 1000 do w.banks[0][i + 1] = i == 1000 and "pl0000_es_0425_KFF_BackStep" or i == 401 and "pl0000_es_0600_Tackle_L" or "pl0000_" .. i end
    w.run(640) check(w.said("player 2 has 3 motions for getting out of the way, in 2 banks") and w.said("pl0000_es_0600_Tackle_L 445, pl0000_es_0425_KFF_BackStep 1044, pl0000_es_0600_Tackle_F 49"), "in a long bank too, some in each frame")
    -- and how fast a weapon fires is only measured between two shots of the same one
    w = world() w.setup() C = w.C carlos = w.person(2, 0) carlos.hold = true w.equip(carlos, 7) w.run(5) C.paced(w.weapons[7].id) w.run(8) w.equip(carlos, 4) w.run(4) C.paced(w.weapons[4].id) w.run(60) w.equip(carlos, 7) w.run(5)
    check(not w.said("at the fastest"), "one shot with each of two weapons says nothing about how fast they are") C.paced(w.weapons[7].id) w.run(40) C.paced(w.weapons[7].id) w.run(5) w.equip(carlos, 4) w.run(5) check(w.said("every 40 frames at the fastest"), "and two shots of the same one do")
    -- the bullets
    w = world() w.setup() C = w.C carlos = w.person(2, 0) w.equip(carlos, 31) w.run(5)
    local function load_it(to, mark)
        carlos.reload, w.layers[3].name, w.layers[3].long = true, "pl0000_1200_HG_Hold_Reload", 100
        for f = 1, to do w.layers[3].frame = f w.run(1, function() if f == mark then C.fed(w.weapons[31].id) end end) end
        carlos.reload, w.layers[3].name = false, nil w.run(3)
    end
    load_it(100, 55) check(#w.feeds == 0, "if the weapon says when the bullets go in, nothing is added") local from = C.n load_it(100) check(#w.feeds == 1 and w.feeds[1][1] == 31 and w.feeds[1][2] == -1 and w.feeds[1][3], "if it says nothing, they are put in, as player 2")
    check(w.feeds[1][4] - from == 75, "when they go in with Jill, and only once: " .. w.feeds[1][4] - from)
    load_it(30) check(#w.feeds == 1, "cut short, they do not") w.equip(carlos, 7) load_it(100) check(#w.feeds == 1, "and the other weapons are left alone") w.equip(carlos, 32) load_it(100) check(#w.feeds == 1, "the one from the shop too") w.equip(carlos, 7)
    local function pistol() carlos.reload, w.layers[3].name = true, "pl0000_1200_HG_Hold_Reload" for f = 1, 80 do w.layers[3].frame = f w.run(1, function() if f == 47 then C.fed(w.weapons[7].id) end end) end carlos.reload, w.layers[3].name = false, nil w.run(3) end
    pistol() w.equip(carlos, 31) from = C.n load_it(100) check(#w.feeds == 2 and w.feeds[2][4] - from == 75, "whenever they go in with his pistol: " .. (w.feeds[2] or { 0, 0, 0, 0 })[4] - from)
    check(w.said("player 2 (Carlos) reloaded weapon 7") and w.said("they went in at 46") and w.said("put in at 74"), "and the log tells how each one was")
    -- the shotgun: the pretend game fires on every frame with R2 held, unless its own ban says no
    w = world() w.setup() C = w.C carlos = w.person(2, 0) jill = w.person(1, 2) carlos.hold = true w.equip(carlos, 11) w.equip(jill, 11) w.run(40)
    local shots, last, gaps, seen_by_pad = 0, nil, {}, 0
    local function pull(c, banned)
        return function()
            c.no = 0
            if banned ~= false then w.hooks.updatePrecedeOrder[1]({ 0, c.ord }) end
            if c.no & 4 ~= 0 then return end
            if C.paced(w.weapons[11].id) then return end
            shots, w.layers[4].frame = shots + 1, 0
            if last then gaps[#gaps + 1] = C.n - last end
            last = C.n
        end
    end
    w.gun.arm = {}
    w.run(1, pull(carlos)) check(shots == 1 and C.waits(), "the shotgun fires at once") w.run(73, pull(carlos)) check(shots == 1, "and holding R2 brings nothing more for a second")
    w.run(150, pull(carlos)) check(shots == 4 and gaps[1] == 74 and gaps[2] == 74 and gaps[3] == 74, "then one shell at a time, at Jill's pace: " .. table.concat(gaps, " "))
    w.run(80) check(not C.waits(), "and R2 is free again") check(math.abs(w.layers[4].rate - 0.3) < 1e-6, "the motion of the shot is weakened while aiming")
    carlos.hold = false w.run(1) check(w.layers[4].rate == 1, "and given back when lowering the weapon") carlos.hold = true w.run(1) carlos.jack = true w.run(1) check(w.layers[4].rate == 1, "or when grabbed") carlos.jack = nil w.run(1)
    w.equip(carlos, 7) w.run(1) check(w.layers[4].rate == 1, "or when changing weapon") w.equip(carlos, 11) w.run(80)
    w.layers[4].rate = 0 w.run(5) check(w.layers[4].rate == 0, "if the game turns that layer off it stays off") w.layers[4].rate = 0.8 w.run(5) check(math.abs(w.layers[4].rate - 0.24) < 1e-6, "and what it puts back is weakened again") w.layers[4].rate = 1 w.run(1)
    w.straight, shots = 0.5, 0 w.run(90, pull(carlos)) check(math.abs(w.layers[4].rate - 0.15) < 1e-6, "if the barrel strays too far it is weakened more, never to nothing")
    w.run(80) shots, gaps, last = 0, {}, nil w.run(30, pull(carlos, false)) check(shots == 2 and gaps[1] == 20, "and even if the game did not listen, not two shells together")
    w.run(80) shots = 0 carlos.kind = 2 w.run(61) w.run(10, pull(carlos)) check(shots == 10, "with Jill's motions the game decides")
    C.real = nil carlos.kind = 0 w.run(61) shots = 0 w.run(10, pull(carlos)) check(shots == 10, "and a companion has its own way")
    C.p2 = nil w.run(1) check(not C.waits(), "when they leave nothing is left waiting")
    -- how fast each one fires: the pretend game's motion of the shot forbids the next one for a while, and near the end keeps the order
    local function shooter(c, ty, own, keeps)
        w.equip(c, ty)
        local o = { n = 0, gaps = {}, own = own }
        function o.go(held)
            local d = C.n - (o.last or -999)
            c.no, c.keeps = d < o.own and 4 or 0, keeps and d >= keeps and d < o.own and 4 or 0
            w.hooks.updatePrecedeOrder[1]({ 0, c.ord })
            if type(held) == "function" then held = held() end
            if c.no & 4 ~= 0 or not (held or c.bits.waits & 4 ~= 0) then return end
            if C.paced(w.weapons[ty].id) then return end
            c.bits.waits = c.bits.waits & ~4
            if o.last then o.gaps[#o.gaps + 1] = C.n - o.last end
            o.n, o.last = o.n + 1, C.n
        end
        return o
    end
    local function pad() return w.button ~= 0 and not C.waits() end           -- what the game sees of controller 2
    w = world() w.setup() C = w.C carlos, jill = w.person(2, 0), w.person(1, 2) carlos.hold, jill.hold = true, true
    local his = shooter(carlos, 31, 12) w.run(5) w.button = 2048 w.run(233, function() his.go(pad) end)
    check(his.n == 5 and his.gaps[1] == 58 and his.gaps[4] == 58, "with a magnum his motion would let him fire every 12 frames: he does it every " .. tostring(his.gaps[1]))
    w.button = 0 w.run(60, function() his.go(pad) end) check(his.n == 5 and carlos.bits.waits == 0, "and only while R2 is held")
    check(w.said("player 2 (Carlos) fires weapon 31: the next shot is forbidden for 12 frames"), "the log has how long his own motion forbids it")
    local hers = shooter(jill, 31, 44, 30) w.run(5) w.run(1, function() hers.go(true) end) w.run(60, function() hers.go() end)
    check(w.said("player 1 (not Carlos) fires weapon 31: the next shot is forbidden for 44 frames, a press counts from 30"), "and Jill's, and from when a press counts")
    w.button = 2048 his.last = nil w.run(110, function() his.go(pad) end) check(his.gaps[5] == 58, "one shot of hers is not enough: something could have cut it short") w.button = 0 w.run(70, function() his.go(pad) end)
    w.run(1, function() hers.go(true) end) w.run(60, function() hers.go() end) check(w.said("weapon 31: 44 frames between shots for Carlos too"), "with two alike it is known")
    his.last, his.gaps = nil, {} w.button = 2048 w.run(100, function() his.go(pad) end) check(his.gaps[1] == 44 and his.gaps[2] == 44, "and Carlos fires as fast as her: " .. tostring(his.gaps[1])) w.button = 0 w.run(60, function() his.go(pad) end)
    local function tap(at, to)                      -- one shot and then a press, some frames later
        his.last, his.n = nil, 0
        for f = 1, 90 do w.button = (f == 1 or f >= at and f < to) and 2048 or 0 w.run(1, function() his.go(pad) end) end
        return his.n, his.gaps[#his.gaps]
    end
    local n, g = tap(38, 41) check(n == 1 and carlos.bits.waits == 0, "a press that is over before he can fire is lost, as with Jill")
    n, g = tap(38, 50) check(n == 2 and g == 44, "and one that is still on counts at once: " .. n .. " " .. tostring(g))
    his = shooter(carlos, 7, 12) his.last = nil w.button = 2048 w.run(5) w.run(100, function() his.go(pad) end) check(his.gaps[1] == 12, "his own pistol fires as his motions say") w.button = 0
    w.equip(carlos, 31) w.run(1) his = shooter(carlos, 31, 12) w.run(3) w.button = 2048 w.run(1, function() his.go(pad) end) check(C.waits(), "after a shot of the magnum R2 waits") w.equip(carlos, 7) w.run(1) check(not C.waits(), "but not if he changes weapon")
    w = world() w.setup() C = w.C w.parts = { [11] = 3 } carlos, jill = w.person(2, 0), w.person(1, 2) carlos.hold, jill.hold = true, true
    his = shooter(carlos, 11, 0) w.run(5) w.button = 2048 w.run(120, function() his.go(pad) end) check(his.gaps[1] == 36 and his.gaps[2] == 36, "the shotgun with the semi-automatic barrel fires faster: " .. tostring(his.gaps[1])) w.button = 0 w.run(60, function() his.go(pad) end)
    check(w.said("player 2 (Carlos) fires weapon 11 with upgrades 3: the next shot is forbidden for no frames"), "and the log says which upgrades it has")
    hers = shooter(jill, 11, 40) w.run(5) for _ = 1, 2 do w.run(1, function() hers.go(true) end) w.run(60, function() hers.go() end) end
    w.button = 2048 his.last, his.gaps = nil, {} w.run(120, function() his.go(pad) end) check(his.gaps[1] == 40, "and at Jill's pace once it is known: " .. tostring(his.gaps[1])) w.button = 0 w.run(60, function() his.go(pad) end)
    w.parts[11] = 0 w.run(61) w.button = 2048 his.last, his.gaps = nil, {} w.run(130, function() his.go(pad) end) check(his.gaps[1] == 74, "without it, the slow one again: " .. tostring(his.gaps[1]))
    -- the reload of the shotgun, as measured on the console: shells at 47, 64, 86 and 105, and then a second motion that ends 15 frames before
    -- it is over. Jill's is 72 frames long, Carlos's 190. Only the mod can shorten his; pulling the trigger is what cuts either of them short.
    local R2, shell, who = 2048, { [47] = true, [64] = true, [86] = true, [105] = true }, nil
    local l3
    local function comes(i, kind)                   -- a character with an empty shotgun
        who = w.person(i, kind or 0) who.hold, who.rounds, who.long, carlos = true, 0, kind == 2 and 72 or 190, who
        w.equip(who, 11) w.run(20)
    end
    local function fresh(i, kind) w = world() w.setup() C, shots, w.obeys, l3 = w.C, 0, true, w.layers[3] comes(i, kind) end
    local function fires()                          -- the game with this weapon: the order that waits, or the trigger held, if it can attack
        who.no = 0
        w.hooks.updatePrecedeOrder[1]({ 0, who.ord })
        local held = who.id == 12 and w.button & R2 ~= 0 and not C.waits() or who.id == 11 and w.trigger
        if who.no & 4 ~= 0 or who.reload or who.free == false or not (who.bits.waits & 4 ~= 0 or held) then return end
        if who.rounds <= 0 or C.paced(w.weapons[11].id) then return end
        shots, who.rounds, w.shot_at = shots + 1, who.rounds - 1, C.n
        who.bits.waits = who.bits.waits & ~4
    end
    local function loads(press, let_go, direct)     -- a whole reload: how long it takes. R2 between two frames. Direct: Jill leaves it without a second motion, that many frames later
        local n, out, full, was = 0, nil, nil, w.trigger
        w.leaves = nil
        who.reload, l3.name, l3.long, l3.frame, l3.moves, w.over, w.room = true, "pl_1200_SG_Hold_Reload", 190, 0, 0, nil, 4 - who.rounds
        local pump = w.pump
        if pump then pump.name, pump.long, pump.frame, pump.moves = "wp_1200_Reload", 190, 0, 0 end
        while who.reload and n < 400 do
            n = n + 1
            local pull = press and n >= press and n < let_go or false
            if who.id == 12 then w.button = pull and R2 or 0 else w.trigger = pull end
            if who.kind == 2 and pull and not was and who.rounds > 0 then w.over = true if direct then w.leaves = n + direct end end
            was = pull
            l3.frame = l3.frame + 1
            if pump then                            -- the weapon follows him, one frame later
                pump.frame = pump.frame + 1
                if out == n - 1 then pump.name, pump.long, pump.frame = "wp_1201_Reload", w.pump_long, 0 end
            end
            w.run(1, function()
                if out then who.reload = l3.frame < l3.long - 15
                elseif w.leaves then who.reload = n < w.leaves
                else
                    if shell[n] and who.rounds < 4 then who.rounds = who.rounds + 1 C.fed(w.weapons[11].id) full = who.rounds == 4 and n end
                    if w.over or full and n >= full + 11 then out, l3.name, l3.long, l3.frame = n, "pl_1201_SG_Hold_Reload", who.long, 0 end
                end
                fires()
            end)
        end
        local held = let_go and let_go > n
        who.reload, l3.name, w.button, w.trigger = false, nil, held and who.id == 12 and R2 or 0, held and who.id == 11 or false
        return n
    end
    local function near(a, b, by) return math.abs(a - b) <= (by or 2) end
    fresh(1, 2) local n = loads() check(near(n, 172) and l3.moves == 0, "Jill fills it up from empty in 172 frames, and nobody touches her: " .. n)
    fresh(1, 2) who.rounds = 1 n = loads() check(near(n, 153), "and with one in, in 153: " .. n)
    fresh(2) n = loads() check(near(n, 172) and who.rounds == 4 and l3.moves == 1 and #w.ends == 0, "Carlos too: his second motion is moved forward, once: " .. n)
    w.run(5, fires) check(shots == 0, "and nothing is fired by itself") check(w.said("on the way out from 116, moved 1 times from frame 1 to 120 and then at 121"), "with the details in the log")
    fresh(2) who.rounds = 1 n = loads() check(near(n, 153) and l3.moves == 1, "with one in as well: " .. n)
    fresh(1) n = loads() check(near(n, 172) and l3.moves == 1, "and as player 1")
    fresh(2) l3.stubborn = true n = loads() check(near(n, 291) and l3.moves == 5, "if the game does not let it be moved, it is not insisted on: " .. n .. " " .. l3.moves)
    fresh(2) C.real = nil n = loads() check(l3.moves == 0, "a companion reloads in its own way")
    -- the weapon has a motion of its own, where the pump moves
    local function with_pump(long) fresh(2) w.pump, w.pump_long = w.layers[6], long end
    with_pump(190) n = loads() check(near(n, 172) and w.pump.moves == 1 and near(w.pump.frame, l3.frame), "if the weapon's own motion is as long as his, it goes along: " .. w.pump.frame .. " and " .. l3.frame)
    w.run(1) check(w.said("the weapon's own wp_1201_Reload at 124 of 190, moved 1 times"), "with the details in the log too")
    with_pump(72) n = loads() check(near(n, 172) and w.pump.moves == 0 and near(w.pump.frame, 56), "if it is as long as Jill's, it is already in step: " .. w.pump.frame)
    with_pump(190) w.pump.stubborn = true loads() check(w.pump.moves == 5, "and it is not insisted on either: " .. w.pump.moves)
    fresh(1, 2) w.pump, w.pump_long = w.layers[6], 72 loads() w.run(1) check(w.pump.moves == 0 and w.said("the weapon's own wp_1201_Reload at 4 of 72"), "Jill's is only looked at")
    -- cutting it short to fire
    fresh(2) n = loads(70, 75) check(near(n - 70, 57) and who.rounds == 2 and w.ends[1][2] and l3.moves == 1, "pulling the trigger ends the reload, as player 2, with what was in: " .. n - 70 .. " frames later")
    check(#w.ends <= 2, "it is asked for until it is on its way out: " .. #w.ends)
    w.run(10, fires) check(shots == 1 and who.rounds == 1, "and one shell is fired, even if it was only a tap") w.run(200, fires) check(shots == 1 and who.bits.waits == 0, "only one, and no order stays behind")
    fresh(2) n = loads(5, 9) check(near(n, 172) and #w.ends == 0, "a tap with nothing in yet does nothing, as with Jill")
    fresh(2) n = loads(5, 999) check(near(n - 48, 57) and who.rounds <= 1, "held, it counts from the first shell: " .. n - 48)
    fresh(2) w.button = R2 w.run(1) n = loads(1, 999) check(near(n, 172) and #w.ends == 0, "holding it from before is not asking for it: the magazine is filled")
    fresh(2) who.hold = false n = loads(70, 75) check(near(n, 172) and #w.ends == 0, "nor is pulling it without aiming")
    fresh(2) w.obeys = false n = loads(20, 999) check(near(n, 172) and #w.ends == 30, "if the game did not listen, it is not asked forever: " .. #w.ends)
    fresh(2) n = loads(130, 135) check(near(n, 172) and #w.ends == 0, "on its way out there is nothing to ask") w.run(5, fires) check(shots == 1, "but he fires as soon as he can")
    fresh(2) loads(70, 75) who.free = false w.run(60, fires) who.free = true w.run(60, fires) check(shots == 0 and who.bits.waits == 0, "if he could not fire in the end, the shot does not come later")
    local function his(press, let_go) w.run(1) C.p1, w.trigger = nil, false comes(2) return loads(press or 70, let_go or 75) - (press or 70) end
    fresh(1, 2) n = loads(70, 75) check(near(n - 70, 57) and #w.ends == 0 and l3.moves == 0, "Jill's own way is left alone: " .. n - 70)
    fresh(1, 2) who.long = 50 n = loads(70, 999) w.run(3, fires) check(near(n - 70, 35) and shots > 0, "if she needs less") n = his() check(near(n, 35), "so does he, from then on: " .. n)
    fresh(1, 2) n = loads(70, 999, 12) w.run(3, fires) check(near(n - 70, 12, 1) and shots > 0, "also if she skips that second motion") n = his() check(near(n, 12, 3) and w.said("cut short in 13 frames: the same for Carlos"), "he goes to the end of his: " .. n)
    fresh(1, 2) who.long = 50 loads(120, 999) w.run(3, fires) check(shots > 0, "she fires") n = his() check(near(n, 57), "but not from a press of hers when it was full: " .. n)
    fresh(1, 2) loads(70, 78, 12) w.run(40, fires) check(shots == 0, "she does not") n = his() check(near(n, 57), "nor if she did not fire: something else ended it: " .. n)
    fresh(2) w.equip(who, 7) n = loads(70, 75) check(#w.ends == 0 and l3.moves == 0, "and the other weapons are left alone")
    fresh(1) n = loads(70, 75) check(near(n - 70, 57) and not w.ends[1][2], "and Carlos as player 1, with his own controller and as himself")
    check(w.said("player 2 (Carlos)") == false, "each player has their own lines")
    -- what turns while aiming
    fresh(2) local function set(n) return { id = 7000 + n, add_ref = function(s) return s end, call = function() return "x/look_" .. n .. ".user" end } end
    local pistols, rifles, head = set(1), set(2), set(3)
    w.turns, w.now = { [7] = pistols, [4] = pistols, [21] = rifles }, head
    w.run(61) check(w.now == rifles and w.changes == 1, "a weapon that is not in the list turns like another one of his, and it is asked for once") w.now = head w.run(1) check(w.now == rifles, "and again when the game puts its own")
    w.equip(carlos, 7) w.now = pistols w.run(5) check(w.now == pistols and w.changes == 2, "one that is in the list is left alone")
    w.turns[31] = set(4) w.equip(carlos, 31) w.now = w.turns[31] w.run(3) check(w.now == pistols and w.said("weapon 31 turns to aim like look_4.user, changed for the one of weapon 7: look_1.user"), "a magnum turns like the pistol whose motions it uses")
    carlos.hold = false w.now = head w.run(5) check(w.now == head, "and without aiming nothing is touched")
    fresh(2, 2) w.turns, w.now = { [7] = pistols }, head w.run(30) check(w.now == head and not w.changes, "nor for Jill")
    -- how far the barrel is from the reticle
    w = world() w.setup() C = w.C jill, carlos = w.person(1, 2), w.person(2, 0) jill.hold, carlos.hold = true, true
    w.muzzle, w.point, w.sight, C.view2 = pose(0, 1, 0, vec(0, 0, 0, 1)), { vec(0, 1, 5), vec(1, 2, 10) }, vec(0, 0, 1), { x = 0, y = 1.5, z = 0, fx = 0, fy = 0.5, fz = 0.866 }
    w.equip(jill, 7) w.equip(carlos, 7) w.run(60)
    check(w.said("player 1 aims weapon 7 at 5.0 m, the camera 0 degrees up and the barrel 0: off by 0.0 to the side and 0.0 up"), "the log says whether the barrel points at the reticle, with player 1's camera for player 1")
    check(w.said("player 2 aims weapon 7 at 10.1 m, the camera 30 degrees up and the barrel 0: off by 5.7 to the side and 5.7 up"), "and with player 2's for player 2")
    w.run(900) local k = 0 for _, l in ipairs(w.lines) do if l:find("player 2 aims weapon 7 at", 1, true) then k = k + 1 end end check(k == 3, "without filling the log: " .. k)
end
do  -- the camera's jump and shake
    local C, gun, lines = {}, { cat = 3, ty = 31, shots = 1 }, {}
    local curve = { call = function(_, _, t) return t < 0.1 and t * 10 or 1 - 0.75 * (t - 0.1) / 0.9 end }
    local jump = { Pitch = 0.08, Yaw = 0.02, Curve = curve, CurveTime = 1, InputTime = 0.5 }
    local param = { get_field = function(_, n) return jump[n] end }
    local V = { [0x10] = 2, [0x14] = 3, [0x64] = 0.25 }
    for i = 0, 5 do V[0x1C + 8 * i], V[0x20 + 8 * i] = -0.01, 0.01 end
    local tremor = { read_dword = function(_, a) return V[a] or 0 end, read_float = function(_, a) return V[a] or 0 end }
    gun.arm = { call = function() return { call = function(_, m) return m == "get_CameraShake" and tremor or param end } end }
    assert(load(RECOIL, "salto"))(C, gun, { info = function(s) lines[#lines + 1] = s end }, function(o) return o end, math.abs, math.min, nil, math.max, math.pi, "offline.", function(_, f, ...) return f(...) end)
    local function total(moved) C.jump_start() local a, b, top = 0, 0, 0 for i = 1, 120 do local u, s = C.jump_step(moved and i >= moved) a, b = a + u, b + s if a > top then top = a end end return top, a, b end
    local top, last, side = total()
    check(math.abs(top - 0.08) < 0.002, string.format("the camera goes up what the weapon's curve says, in radians: %.2f degrees", top * 180 / math.pi))
    check(math.abs(last - 0.02) < 0.001 and math.abs(side + 0.005) < 0.001, "and stays where the curve leaves it")
    local _, cut_at = total(40) check(cut_at > 0.04 and cut_at < 0.07, "moving the stick cuts the way back")
    _, cut_at = total(5) check(cut_at > 0.04, "but not during the kick")
    jump.Pitch = -0.08 top = total() check(math.abs(top - 0.08) < 0.002, "always upwards")
    jump.Pitch = 40 top = total() check(top > 0.05 and top < 0.12, "a number that makes no sense is not used") jump.Pitch = 0.08
    gun.arm = nil top = total() check(math.abs(top * 180 / math.pi - 5) < 0.01, "if the weapon does not say, a jump by class") check(C.jump_step() == 0, "and then it stays still")
    check(C.shake_step() == nil, "no shake without a shot")
    gun.arm = { call = function() return { call = function() return tremor end } end } C.shake_start()
    local most, frames = 0, 0 while frames < 60 do local e = C.shake_step() if not e then break end frames = frames + 1 for i = 1, 6 do most = math.max(most, math.abs(e[i])) end end
    check(frames == 15 and most > 0.001 and most <= 0.01, "the shake lasts what the weapon says and does not go over")
end
do  -- luces
    local LIGHTS = "local C, native, sdk, addr, log = ...\n" .. cut("C.light_setup = function()", "---------------------------------------------------------------- every frame")
    local C, all = {}, {}
    local function light(id, on)
        local o = { id = id, on = on, draw = false } o.add_ref = function(s) return s end
        o.call = function(_, m, a) if m == "get_Enabled" then return o.on elseif m == "set_Enabled" then o.on = a elseif m == "get_Valid" then return true elseif m == "get_GameObject" then return { call = function(_, _, v) o.draw = v end } end end
        return o
    end
    all = { light(1, true), light(2, false) }
    assert(load(LIGHTS, "luces"))(C, function() return { call = function() return { get_elements = function() return all end } end } end, { typeof = function(n) return n end }, function(o) return o.id end, { info = function() end })
    C.lights(true) check(all[1].on == false and all[1].draw == true and all[2].draw == false, "split: the light always stays on; the one that did not use the switching is not touched")
    all[3] = light(3, true) C.lights(true) check(all[3].on == false, "the lights of a new area too")
    C.lights(false) check(all[1].on and all[3].on and not all[2].on, "on a full screen everything goes back to how it was")
end
do  -- ammo and items
    local BAG = "local C, N, B, RELOAD, gun, life, hud, cam, log, sdk, thread, single, each, native, addr, moves, free_part, draw, WT, floor, min, sqrt, sin, cos, pi, abs, max = ...\n"
        .. cut("C.bag_setup = function()", 're.on_pre_application_entry("UpdateBehavior"')
    local rung = {}
    local lines, C, hooks, store = {}, { n = 0, yaw = 0, thrown = { [65] = true, [66] = true }, gifts = { [48] = true }, knife = 9, name1 = "JILL", chime = function(m, what, kind, a) rung[#rung + 1] = m .. " " .. what .. " " .. tostring(kind) .. " " .. tostring(a and a.id) end }, {}, {}
    local B = { UP = 1, DOWN = 2, LEFT = 4, RIGHT = 8, TRIANGLE = 16, SQUARE = 64, L2 = 512, R2 = 2048 }
    local cat, gun = { [21] = 2, [11] = 1, [1] = 0 }, { ok = true, ty = 21, cat = 2, list = { { w = 21 }, { w = 11 }, { w = 1 } }, arm = {}, arm_addr = 77 }
    local life = { now = 300, full = 1200 }
    local asked, grab, wall, anim = 0, false, false, "0:espera"
    local eq = { id = 55, call = function(_, m) if m == "requestReload" then asked = asked + 1 end end }
    C.p2 = { call = function(_, m) if m == "get_IsJack" then return grab end return eq end }
    local p = { x = 0, y = 0, z = 0 }
    C.tr2 = { call = function() return p end }
    local KINDS, GAIN = { [21] = { 34 }, [11] = { 32 }, [1] = { 31 } }, { [2] = 400, [3] = 800 }
    local order = {}
    local function item(id, n, z, o)
        o = o or {} o.here = true
        local pos = { call = function(_, m) if m == "vanishItemAndSave" then order[#order + 1] = id o.here = false end if m == "get_AccessItemCallback" then return o.story end return m == "checkEnableItemPick" and not o.shut end }
        pos.add_ref = function(s) return s end
        o.add_ref = function(s) return s end
        o.get_field = function(_, f) return f == "Type" and id or f == "Count" and n or f == "WeaponType" and o.ty or 0 end
        o.call = function(_, m) if m == "get_Valid" then return o.here elseif m == "get_Position" then return { x = 0, y = 0.8, z = z } elseif m == "get_ItemPositionsBehavior" then return pos
            elseif m == "get_GameObject" then return { call = function() return true end } end return false end
        return o
    end
    local all, texts = {}, {}
    local hud = { WHITE = 1, AMBER = 2, words = function(s) texts[#texts + 1] = s end, button = function() end, ring = function() end, square = function() end, mark = function() end, tone = function() return 1 end, wide = function(s, px) return #s * px * 0.5 end }
    local pics = {}
    local draw = { filled_rect = function() end, ellipse = function() end, filled_quad = function() end, icon = function(k, id) pics[#pics + 1] = k .. ":" .. id end }
    local function made(id, n) return { call = function(_, m) return m == "get_ItemResult_1" and id or m == "get_ItemCount_1" and n or m == "get_ItemCountRandom_1" and 0 or false end } end
    local MIX = { ["2:2"] = made(3, 1), ["2:40"] = made(3, 1), ["41:41"] = made(31, 8), ["41:42"] = made(32, 4) }
    local im = { call = function(_, m, a, b) return m == "getMainWeaponBulletIDList" and KINDS[a] or m == "enableCombineListedItem" and MIX[a .. ":" .. b] ~= nil or m == "combineListedItem" and MIX[a .. ":" .. b] or m == "getItemType" and (GAIN[a] and 1 or 0) or m == "getItemEffectiveValue" and GAIN[a] or m == "getItemName" and "cosa " .. a or m == "getWeaponName" and "weapon " .. a or m == "getWeaponDetail" and "a <b>long</b> text\r\nabout weapon " .. a or m == "getItemDetail" and "text of thing " .. a end }
    local bul = { call = function(_, m, a) if m == "getInfinity" then return false end return ({ [21] = 30, [11] = 4, [1] = 15 })[a] end }
    local sdk = { hook = function(m, a, b) hooks[m] = { a, b } end, find_type_definition = function() return { get_method = function(_, m) return m end } end, to_int64 = function(v) return v end, to_ptr = function(v) return v end, typeof = function(n) return n end }
    local disk = {}
    local function copy(v) if type(v) ~= "table" then return v end local o = {} for k, x in pairs(v) do o[k] = copy(x) end return o end
    local function flat(v) if type(v) ~= "table" then return tostring(v) end local o = {} for k, x in pairs(v) do o[#o + 1] = tostring(k) .. "=" .. flat(x) end table.sort(o) return "{" .. table.concat(o, ",") .. "}" end
    json = { load_file = function(f) return copy(disk[f]) end, dump_file = function(f, v) disk[f], disk.n = copy(v), (disk.n or 0) + 1 return true end, dump_string = flat }
    local hp, near1 = 500, 1
    C.p1 = { call = function(_, m) if m == "get_GameObject" then return { call = function() return { call = function() return { x = near1, y = 0, z = 0 } end } end } end
        return { call = function(_, k, v) if k == "set_CurrentHitPoint" then hp = v end return k == "get_DefaultHitPoint" and 1200 or hp end } end }
    local function start() assert(load(BAG, "bolso"))(C, "offline.", B, 8, gun, life, hud, {}, { info = function(s) lines[#lines + 1] = s end }, sdk, { get_hook_storage = function() return store end },
        function(n) return n == "EquipmentManager" and { call = function() return bul end } or im end, function(l, f) for _, v in ipairs(l) do f(v) end end,
        function() return { call = function() return { get_elements = function() return all end } end } end, function(o) return o.id end, function() return anim end, function() return wall and 0.2 or 1 end,
        draw, { get_method = function() return { call = function(_, _, t) return cat[t] end } end }, math.floor, math.min, math.sqrt, math.sin, math.cos, math.pi, math.abs, math.max) end
    start()
    C.pick = function(i) gun.ty = gun.list[i].w gun.cat = cat[gun.ty] end
    local bag, prev, act = C.bag, 0, nil
    local function run(b, n) for _ = 1, n or 1 do C.n = C.n + 1 act = C.reload(b, b & ~prev) C.items(b & ~prev) prev = b end return act end
    run(0) check(bag.mag[21] == 30 and bag.left[34] == 60, "the rifle starts with a magazine and two spare ones")
    for _ = 1, 30 do C.fire() end
    check(bag.mag[21] == 0 and C.fire() == false, "without ammo the weapon does not fire")
    check(run(512 | 2048) == 8 and C.loading, "empty and with the trigger held it reloads by itself")
    anim = "4:pl_Hold_Shoot" run(512 | 2048, 40) check(run(512 | 2048) == 8 and asked == 0, "while the shot shows, the order to reload stays")
    anim = "3:pl_Hold_Reload" check(run(512 | 2048) == 0, "when the animation starts it is let go, and meanwhile it does not fire")
    run(0, 60) check(C.loading and bag.mag[21] == 0 and asked == 0, "if the animation started nothing else is needed")
    store = {} hooks.enableReload[1]({ 0, 55 }) check(hooks.enableReload[2](9) == 1, "while bullets are missing the weapon keeps reloading")
    hooks.executeReload[1]({ 0, 77 }) check(bag.mag[21] == 30 and bag.left[34] == 30, "the bullets go from the reserve to the magazine")
    hooks.enableReload[1]({ 0, 55 }) check(hooks.enableReload[2](9) == 0, "and once full it stops reloading")
    store = {} hooks.enableReload[1]({ 0, 56 }) check(hooks.enableReload[2](9) == 9, "nothing changes for player 1")
    run(0, 30) check(not C.loading and run(64) == nil, "it ends, and with a full magazine Square does nothing")
    anim = "0:espera" C.fire() run(0) run(64) run(0, 95) check(asked == 1, "if the order moves nothing the weapon is asked") run(0, 40)
    check(not C.loading and bag.mag[21] == 30 and bag.left[34] == 29, "and without an animation the bullets go in anyway")
    C.fire() run(64) grab = true run(0) grab = false check(not C.loading and bag.mag[21] == 29, "a grab cuts the reload")
    gun.ty, gun.cat = 11, 1 run(0) for _ = 1, 3 do C.fire() end
    run(64) hooks.executeReload[1]({ 0, 77 }) check(bag.mag[11] == 2 and bag.left[32] == 7, "the shotgun loads one shell at a time")
    hooks.executeReload[1]({ 0, 77 }) hooks.executeReload[1]({ 0, 77 }) run(0, 30)
    gun.ty, gun.cat = 1, 0 run(0) for _ = 1, 15 do C.fire() end run(64) hooks.executeReload[1]({ 0, 77 }) run(0, 30)
    check(bag.mag[1] == 15 and bag.left[31] == 15, "the pistol uses its reserve too")
    local far, ammo, herb, key, story = item(34, 10, 3), item(34, 12, 1), item(2, 1, 1), item(200, 1, 1), item(34, 5, 1, { story = {} })
    all = { far } run(0, 70) check(C.near == nil and #C.seen == 1, "from afar it is only marked") run(32) check(#order == 0, "and not picked up")
    all = { ammo } run(0, 70) wall = true run(0, 12) run(32) check(#order == 0 and not C.near, "it is not picked up through a wall") wall = false run(0, 12)
    C.hold = true run(32) check(#order == 0, "nor while aiming") C.hold = nil run(0)
    rung = {} run(32) run(0) run(32) check(#order == 1 and bag.left[34] == 41 and not ammo.here, "picks up the ammo only once and takes it out of the world")
    check(table.concat(rung, "/") == "SHORTCUT DECIDE 10 34", "with the sound of the game for picking things up")
    ammo.here = true ammo.shut = true run(0, 70) run(32) check(#order == 1, "what the game does not let them pick up stays") ammo.shut = nil
    all = { herb } run(0, 70) run(32) check(#bag.heal == 1, "keeps the plant") run(0) run(4) check(life.now == 700 and #bag.heal == 0, "and uses it with D-pad left")
    run(0) run(4) check(C.note.s == "SIN CURAS", "says so without healing items")
    local function keys(b) local d = b & ~prev local nb = C.bag_keys(b, d) prev = b return nb, C.keys_down end
    local function show() texts, pics = {}, {} C.bag_draw() return table.concat(texts, "/") end
    local function tap(...) for _, b in ipairs({ ... }) do keys(0) keys(b) end end
    local UP, DOWN, LEFT, RIGHT, OK, NO, SQ, TRI = 1, 2, 4, 8, 32, 128, 64, 16
    bag.heal = { { v = 400, id = 2 }, { v = 400, id = 2 }, { v = 800, id = 3 } } life.now = 100 tap(TRI)
    local seen = show()
    check(bag.open and bag.cur == 2 and seen:find("INVENTARIO") and seen:find("weapon 1/a long text about weapon 1", 1, true) and seen:find("DANGER"), "Triangle opens the inventory on the weapon in hand, with its text and the condition")
    table.sort(pics) check(table.concat(pics, " ") == "1:2 1:2 1:3 1:31 1:32 1:34 2:1 2:1 2:11 2:11 2:21 2:21", "a picture per slot, each healing item in its own, and the weapons on the D-pad")
    keys(0) local nb, nd = keys(LEFT | 2048) check(bag.cur == 1 and nb == 2048 and nd == 2048, "the D-pad moves the cursor and does not reach the game")
    tap(OK) check(bag.mode == "menu" and show():find("Equipar/", 1, true) and gun.ty ~= 11, "X opens the menu of that thing") tap(NO) check(not bag.mode and bag.open, "Circle closes it without leaving")
    tap(OK, OK) check(gun.ty == 11 and not bag.mode, "and Equip changes weapon")
    bag.mag[21] = 5 bag.left[34] = 40 tap(LEFT, OK) check(bag.menu.list[1][1] == "Equipar", "on a stored weapon it offers to equip it") tap(DOWN, OK) check(bag.mode == "mix", "Combine asks for the other thing")
    show() tap(RIGHT, OK) check(bag.mode == "mix" and C.note.s:find("NO SE PUEDEN"), "two weapons cannot be combined")
    local cell for i = 0, bag.total - 1 do if bag.grid[i] and bag.grid[i].ammo == 34 then cell = i end end
    while bag.cur ~= cell do tap(RIGHT) end tap(OK) check(bag.mag[21] == 30 and bag.left[34] == 15 and not bag.mode and bag.cur == 0, "a weapon with its ammo ends up loaded")
    local function at(id) for i = 0, bag.total - 1 do if type(bag.grid[i]) == "table" and bag.grid[i].heal == id then return i end end end
    bag.cur = at(2) tap(OK) check(bag.menu.list[1][1] == "Usar", "on a healing item it offers to use it") tap(DOWN, DOWN, OK, RIGHT, OK) check(#bag.heal == 2 and bag.heal[1].id == 3 and bag.heal[2].id == 3 and bag.heal[2].v == 800, "two plants give the mix the game says")
    bag.left[41] = 2 tap(0) keys(0) bag.cur = bag.total - 1 local pow, pow2 for i = 0, bag.total - 1 do if type(bag.grid[i]) == "table" and bag.grid[i].stuff == 41 then pow, pow2 = pow or i, i end end
    check(pow and pow2 ~= pow, "each gunpowder takes a slot") local had = bag.left[31] or 0 bag.cur = pow tap(OK, OK) bag.cur = pow2 tap(OK) check(bag.left[31] == had + 8 and bag.left[41] == 0, "and two make ammo")
    bag.cur = 0 tap(OK, DOWN, DOWN, OK) check(bag.mode == "mix" or bag.mode == "pad", "the shortcut is in the menu")
    bag.mode, bag.to = "pad", 1 tap(LEFT, OK) check(bag.pads[4] == "a21" and not bag.mode, "the chosen arrow gets that weapon") bag.cur = at(3) tap(OK, DOWN, DOWN, DOWN, OK, UP, OK) check(bag.pads[1] == "o3", "a healing item can be assigned too")
    show() tap(RIGHT) keys(0)
    bag.heal = { { v = 400, id = 2 }, { v = 400, id = 2 } } keys(0) bag.cur = at(2) near1 = 9 hp = 500 tap(OK, DOWN, OK) check(hp == 500 and #bag.heal == 2 and C.note.s:find("LEJOS"), "from the menu it is given to player 1, who has to be close")
    keys(0) near1 = 1 tap(OK, DOWN, OK) check(hp == 900 and life.heal == 900 and #bag.heal == 1, "next to them it heals them, without healing player 2 as well")
    keys(0) bag.cur = at(2) local _, sq = keys(SQ) check(bag.mode == "move" and sq & 64 == 0, "Square moves and does not reload") tap(NO)
    hp = 1200 bag.cur = at(2) tap(OK, DOWN, OK) check(#bag.heal == 1, "and if they do not need it, it is not used up")
    tap(NO) check(not bag.open, "Circle leaves") gun.ty = 11 local _, q = 0, nil keys(0) nb, nd = keys(LEFT) check(gun.ty == 21 and nb == 0 and nd == 0, "outside, the arrow brings out the assigned weapon") show()
    keys(0) nb, nd = keys(256 | DOWN) check(nb & DOWN ~= 0 and nd & DOWN ~= 0, "with L1 the D-pad does what it always did") keys(0)
    C.keep() C.keep() check(disk.n == 1, "saves what they have only when it changes")
    do                                              -- infinite ammo, from the menu
        local l, n34 = bag.left, bag.left[34]
        local function kept(id) for _, x in ipairs(disk["player2.json"].left) do if x[1] == id then return x[2] end end return 0 end
        C.plenty(0) check(l[34] == n34 and bag.saved == nil, "without infinite ammo nothing changes")
        C.plenty(1) C.plenty(1) check(l[34] == 990 and l[32] == 990 and l[31] == 990, "with infinite ammo the reserve of each weapon is full")
        l[34] = 700 C.plenty(1) check(l[34] == 990, "and fills up again")
        C.keep() check(kept(34) == n34, "the save keeps what they really had")
        C.plenty(0) check(l[34] == n34 and bag.saved == nil, "and turning it off brings that back")
    end
    do local old, m, l = C.bag, C.bag.mag[21], C.bag.left[34] start() check(C.bag ~= old and C.bag.mag[21] == m and C.bag.left[34] == l and C.bag.first[34] and #C.bag.heal == 1, "and loading again they have the same")
        local good = disk["player2.json"] disk["player2.json"] = { version = 1, left = 5 } start() check(next(C.bag.left) == nil and #C.bag.heal == 0, "a broken file does no harm") disk["player2.json"] = good start() bag = C.bag end
    tap(16) keys(0) keys(512) check(not bag.open and C.keys_down & 512 ~= 0, "aiming closes it")
    keys(0) keys(16) keys(0) keys(16) check(not bag.open and not show():find("INVENTARIO"), "so does Triangle again") keys(0)
    gun.ty, gun.cat = 11, 1 for _, k in ipairs({ 21, 11, 1 }) do bag.mag[k] = 0 end bag.left = {} C.near, prev = nil, 0
    run(64) check(bag.left[31] == 15 and C.note.s:find("CARGADOR"), "without a bullet for any weapon they get one pistol magazine") run(0) run(64) check(bag.left[31] == 15 and C.note.s == "SIN BALAS", "and only one")
    bag.heal = {} run(0)
    all = { key } run(0, 70) run(32) check(#order == 2 and C.note.s:find("JILL"), "a story item is left for player 1")
    all = { story } run(0, 70) run(32) check(#order == 2, "and so is one that triggers something when picked up")
    do                                              -- the knife and the grenades
        for ty, k in pairs({ [46] = 9, [65] = 10, [66] = 11, [49] = 7 }) do cat[ty] = k end
        C.tables, C.type2 = { [0] = { { w = 21 }, { w = 11 }, { w = 1 }, { w = 46 }, { w = 65 }, { w = 49 } } }, 0
        function arsenal() local o = {} for _, a in ipairs(C.tables[0]) do if not (C.thrown[a.w] and (bag.mag[a.w] or 1) <= 0) then o[#o + 1] = a end end return o end
        local forever = bul.call
        bul.call = function(o, m, a) if m == "getInfinity" then return a == 49 end return a == 65 and 3 or a ~= 49 and forever(o, m, a) or nil end
        all, gun.list = {}, arsenal()
        local bomb, flash = item(0, 2, 1, { ty = 65 }), item(0, 1, 1, { ty = 66 })
        all = { bomb } run(0, 70) run(32) check(#order == 2 and bomb.here, "a companion does not pick up grenades") run(0)
        C.real = true all = { flash } run(0, 70) run(32) check(#order == 2 and flash.here, "nor does a character that cannot use them") run(0)
        all, rung = { bomb }, {} run(0, 70) check(C.near ~= nil and C.near.arm == true and C.near.id == 65, "one that can sees them") run(32)
        check(#order == 3 and not bomb.here and bag.mag[65] == 4 and #gun.list == 6 and rung[1] == "SHORTCUT DECIDE 10 65", "and picks them up: with the two they started with, four") run(0)
        check(bag.got and bag.got.s == "weapon 65" and bag.got.e.arm and bag.got.e.n == 2, "it shows what it was and how many") bag.got = nil
        gun.ty, gun.cat, gun.ok = 65, 10, true tap(16) seen = show()
        local cells = {} for i = 0, bag.total - 1 do local q = bag.grid[i] if type(q) == "table" and q.arm then cells[q.ty] = q end end
        check(cells[46].hide and not cells[65].hide and cells[65].n == 4 and cells[65].full and cells[49].n == "∞" and not cells[49].full, "in the inventory: no number on the knife, how many grenades, and what never runs out")
        tap(128) keys(0) bag.pad_t, C.hold = nil, true check(show() == "4", "the counter of a grenade has one number")
        gun.ty, gun.cat = 21, 2 check(show():find("^%d+/%d+$") ~= nil, "a gun, two")
        gun.ty, gun.cat = 46, 9 check(show() == "", "the knife has none") gun.ty, gun.cat = 49, 7 check(show() == "", "nor what never runs out") C.hold = nil
        -- endless ammunition
        gun.ty = 21 bag.stack(65, -4) check(bag.mag[65] == 0 and #gun.list == 5, "without grenades they leave the list")
        C.plenty(1) check(bag.mag[65] == 3 and #gun.list == 6 and bag.real[65] == 0, "with endless ammunition they are back") bag.mag[65] = 1 C.plenty(1) check(bag.mag[65] == 3, "and fill up again")
        C.plenty(0) check(bag.mag[65] == 0 and #gun.list == 5 and bag.real == nil, "and without it, what they really had")
        local filled = 0
        local main = { call = function(_, m) if m == "fill" then filled = filled + 1 end return m == "get_IsWeapon" or m == "get_WeaponType" and 65 or 9 end }
        local was = C.p1 C.p1 = { call = function() return { call = function(_, m) return m == "get_MainSlot" and main or 0 end } end } C.plenty(2) C.p1 = was check(filled == 1, "player 1's do not run out either, with both") C.plenty(0)
        -- a weapon that takes two places only with one of its parts on
        bag.pads, bag.paired, gun.list = {}, nil, { { w = 21 }, { w = 11 }, { w = 1 }, { w = 46 }, { w = 65 } } cat[22] = 2 table.insert(gun.list, 2, { w = 22 }) tap(16)
        check(table.concat(bag.pads, " ") == "a21 a11 a1 a46", "the first time, the D-pad gets a weapon of each kind") tap(128)
        bag.pads, bag.paired, gun.list = {}, nil, { { w = 21 }, { w = 22 }, { w = 1 } } tap(16) check(table.concat(bag.pads, " ") == "a21 a1 a22", "and then the others") tap(128)
        gun.list = arsenal() bag.parts[11] = 1 tap(16) local wide for i = 0, bag.total - 1 do local q = bag.grid[i] if type(q) == "table" and q.ty == 11 then wide = q end end check(wide.parts == 1, "each weapon knows its parts, for its picture") tap(128) bag.parts[11] = nil
    end
end
do                                                  -- which controller belongs to each player
    local list, active, C = {}, nil, { own_shake = function() end, own_wave = function() end }
    local function dev(id, merged, user, kind) local d d = { at = id * 10, get_address = function() return d.at end, add_ref = function() return d end,
        call = function(_, m) return ({ get_DeviceKind = 1, get_Merged = merged == true, get_DeviceKindDetails = kind or 8, get_UniqueId = id, get_UserIndex = user })[m] end } return d end
    local all = { call = function(_, m, i) return m == "get_Count" and #list or list[(i or 0) + 1] end }
    local is = { call = function() return active end }
    local find = assert(load("local C, sdk, log, single, addr, try = ...\n" .. cut("local PADS = ", "-- A DualSense vibrates with one") .. "\nreturn find_pad"))(C,
        { find_type_definition = function(n) return n end, call_native_func = function() return all end }, { info = function() end }, function() return is end,
        function(o) return o and o:get_address() or 0 end, function(_, f, ...) return pcall(f, ...) end)
    local p1, p2, both = dev(28), dev(29), dev(1, true)
    list, active = { both, p1 }, p1 find() check(C.pad == nil and C.pad1 == p1, "with a single controller there is no player 2")
    list = { both, p2, p1 } find() check(C.pad == p2 and C.pad1 == p1, "the second controller is the one that does not drive the game")
    active = p2 find() check(C.pad == p2 and C.pad1 == p1, "and it does not change even if the game switches to the other one") active = p1
    list = { both, p1 } for _ = 1, 9 do find() end check(C.pad == nil and C.pad1 == p1, "if it turns off, player 1's does not take its place")
    list = { both, p1, p2 } find() check(C.pad == p2, "and when it comes back it is still the same one")
    local new = dev(30) list = { both, p1, new } find() check(C.pad == nil, "one with another number does not come in at once") for _ = 1, 4 do find() end check(C.pad == new and C.pad1 == p1, "but after two seconds it is player 2's")
    local back = dev(31) list, active = { both, new }, p1 find() list, active = { both, new, back }, back for _ = 1, 9 do find() end check(C.pad == new and C.pad1 == back, "and if the one that comes back is player 1's, each one keeps their own")
    -- the controllers of a headset, which count as one more of player 1's user
    local a, b, sense, other = dev(40, false, 0), dev(41, false, 1), dev(42, false, 0, 10), dev(43, false, 0)
    for _, k in ipairs({ "pad", "pad1", "pad_id", "pad1_id", "no_pad", "pads_s" }) do C[k] = nil end
    list, active = { both, a, sense, b }, a find() check(C.pad == b and C.pad1 == a, "the controllers of a headset do not take player 2's place, even if they are first in the list")
    for _, k in ipairs({ "pad", "pad1", "pad_id", "pad1_id", "no_pad" }) do C[k] = nil end
    list = { both, a, sense } find() check(C.pad == sense, "with nothing better, any other controller will do") list = { both, a, sense, b } find() check(C.pad == b and C.pad1 == a, "but the good one takes over as soon as it is turned on")
    active = sense for _ = 1, 9 do find() end check(C.pad == b, "and keeps it") active = a
    for _, k in ipairs({ "pad", "pad1", "pad_id", "pad1_id", "no_pad" }) do C[k] = nil end
    list = { both, other, a, b } find() check(C.pad == b, "one of player 1's own user is not player 2's either")
    list = { both, other, a } for _ = 1, 9 do find() end check(C.pad == other, "unless theirs is gone and it is the only one left") list = { both, other, a, b } find() check(C.pad == b, "until it comes back")
end
do                                              -- what coop.lua hands over to each of the other scripts is what they use
    for _, name in ipairs({ "camera", "give", "box", "playable", "report" }) do
        local given, used, short, spare = {}, {}, {}, {}
        local call = assert(src:match("__" .. name .. ", C, (%b{})"), name):gsub("function%b().- end%f[%W]", "0")
        local depth, k = 0, 1
        while k <= #call do                     -- the keys of the table itself, not those of what is inside
            local c = call:sub(k, k)
            local key = depth == 1 and call:match("^[{,]%s*([%w_]+)%s*=[^=]", k)
            if key then given[key] = true end
            if c:find("[%({]") then depth = depth + 1 if k == 1 then key = call:match("^{%s*([%w_]+)%s*=[^=]", k) if key then given[key] = true end end elseif c:find("[%)}]") then depth = depth - 1 end
            k = k + 1
        end
        local file = io.open("ingame/" .. name .. ".lua"):read("a"):gsub("%-%-[^\n]*", "")
        for key in file:gmatch("%f[%w_]H%.([%w_]+)") do used[key] = true end
        for key in pairs(used) do if not given[key] then short[#short + 1] = key end end
        for key in pairs(given) do if not used[key] then spare[#spare + 1] = key end end
        check(next(used) and #short == 0 and #spare == 0, name .. ".lua is handed what it uses, and nothing else" .. (#short > 0 and "; missing: " .. table.concat(short, " ") or "") .. (#spare > 0 and "; not used: " .. table.concat(spare, " ") or ""))
    end
end
os.exit(bad == 0 and 0 or 1)
