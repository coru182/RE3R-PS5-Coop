-- Co-op for RE3, written from scratch. Player 2 is one of the game's own companions, driven with the second
-- controller: on every frame it gets the orders its own AI would normally decide.
-- Log lines that start with @ also show up as a notification on the console.
local N = "offline."
local floor, max, min, abs, sin, cos, sqrt, pi = math.floor, math.max, math.min, math.abs, math.sin, math.cos, math.sqrt, math.pi
local MOVE, JOG, IDLE, HOLD, HOLD_WALK = 4, 8, 1, 16, 64
local ATTACK, RELOAD = 4, 8
local B = { UP = 1, DOWN = 2, LEFT = 4, RIGHT = 8, TRIANGLE = 16, SQUARE = 64, R1 = 1024, L2 = 512, R2 = 2048, L3 = 4096, R3 = 8192 }
local NAMES = { [0] = "Carlos", [2] = "Jill", [4] = "Jill", [6] = "Nicholai", [7] = "Mikhail", [13] = "Tyrell", [14] = "Murphy" }
local C = { n = 0, p1 = nil, p2 = nil, pad = nil, order = IDLE, act = 0 }      -- state
__coop = C
C.T = __session and __session.text or function(en) return en end               -- what the players read, in English and Spanish (session.lua)
C.chime = __session and __session.chime or function() end                       -- a sound of the game's menus (session.lua)

---------------------------------------------------------------- helpers
local told = {}
local function try(name, f, ...)                -- an error does not stop the rest; each one is logged up to 3 times
    local ok, a, b = pcall(f, ...)
    if ok then return a, b end
    local e = name .. ": " .. tostring(a)
    told[e] = (told[e] or 0) + 1
    if told[e] <= 3 then log.info("ERROR " .. e) end
end
local function comp(go, t) return go and go:call("getComponent(System.Type)", sdk.typeof(t)) end
local function addr(o) return o and o:get_address() or 0 end
local SMT = sdk.find_type_definition("via.SceneManager")
local function native(m) return sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), SMT, m) end
local function single(n) return sdk.get_managed_singleton(N .. n) end
local function each(list, f)
    for i = 0, (list and list:call("get_Count") or 0) - 1 do
        local v = list:call("get_Item", i)
        if v and f(v, i) then return v end
    end
end
local function alive(cond)
    if not cond then return false end
    local ok, r = pcall(function() local g = cond:call("get_GameObject") return g ~= nil and g:call("get_Valid") == true end)
    return ok and r
end

---------------------------------------------------------------- player 1 and controllers
local function player1()
    local pm = single("PlayerManager")
    local c = pm and pm:call("get_CurrentPlayerCondition")
    local h = c and c:call("get_HitPointController")
    if h and h:call("get_DefaultHitPoint") > 0 and h:call("get_CurrentHitPoint") > 0 and alive(c) then return c end
end
local PADS = sdk.find_type_definition("via.hid.GamePad")
local function find_pad()
    local is = single("InputSystem")
    local first = is and is:call("get_ActiveUserDevice")
    local active = addr(first)
    local devs, pick, seen, one, new, better = sdk.call_native_func(nil, PADS, "get_ConnectingDevices"), nil, {}, nil, nil, nil
    -- Whoever holds controller 1 may have something else connected that counts as one more, such as the controllers of a headset. One of the
    -- same user as controller 1, or that is not a DualShock 4 or a DualSense, is player 2's only if there is no other.
    local user = (C.pad1 or first) and (C.pad1 or first):call("get_UserIndex")
    local function good(d) local k = d:call("get_DeviceKindDetails") return k >= 5 and k <= 9 and k ~= 7 and (user == nil or d:call("get_UserIndex") ~= user) end
    for i = 0, (devs and devs:call("get_Count") or 0) - 1 do
        local d = devs:call("get_Item", i)
        if d and d:call("get_DeviceKind") == 1 and d:call("get_Merged") ~= true and d:call("get_DeviceKindDetails") > 4 then
            local id, free = d:call("get_UniqueId"), addr(d) ~= active and active ~= 0
            seen[#seen + 1] = string.format("%s%s, kind %s, user %s", tostring(id), addr(d) == active and " (active)" or "", tostring(d:call("get_DeviceKindDetails")), tostring(d:call("get_UserIndex")))
            if C.pad_id then
                if id == C.pad_id then pick = d
                elseif free and id ~= C.pad1_id then
                    if not new or not good(new) and good(d) then new = d end
                    if good(d) then better = better or d end
                end
            elseif free and (not pick or not good(pick) and good(d)) then pick = d end
            if d ~= pick and (addr(d) == active or not one) then one = d end
        end
    end
    local s = table.concat(seen, "; ")
    if s ~= C.pads_s then C.pads_s = s log.info("controllers: " .. s) end
    if pick and C.pad_id and better and not good(pick) then      -- the real one has just been turned on
        log.info("controller " .. tostring(C.pad_id) .. " leaves player 2 for a better one")
        pick, C.pad_id = better, nil
    end
    -- A controller that turns off can come back with another number: if player 2's is missing and there is one that is not player 1's, it is that one.
    C.no_pad = not pick and new and (C.no_pad or 0) + 1 or nil
    if C.no_pad and C.no_pad >= 4 then pick, C.pad_id, C.no_pad = new, nil, nil end
    if pick and not C.pad_id and #seen >= 2 then
        C.pad_id = pick:call("get_UniqueId")
        log.info("player 2's controller: " .. tostring(C.pad_id))
    end
    C.pad = C.pad_id and pick and pick:add_ref() or nil
    C.pad1 = one and one:add_ref() or nil
    C.pad1_id = one and one:call("get_UniqueId") or C.pad1_id
    C.pad_addr = C.pad and addr(C.pad) or -1
    if C.pad then try("vibration", C.own_shake, active, devs) try("channel", C.own_wave) end
end
-- A DualSense vibrates with one of the game's four vibration waves, and both were listening to the first: player 1's shots and
-- reloads were felt on the other one too. Player 2's controller listens to the last wave, which nobody uses.
function C.own_wave()
    if not C.pad:get_type_definition():is_a("via.hid.DualSenseDevice") then return end
    local k = C.pad:call("get_VibrationWaveIndex")
    if k == 3 then return end
    C.pad:call("set_VibrationWaveIndex", 3)
    C.waves = (C.waves or 0) + 1
    if C.waves <= 4 then log.info(string.format("vibration of controller 2: it listened to channel %s, now to %s", tostring(k), tostring(C.pad:call("get_VibrationWaveIndex")))) end
end
-- The game's vibration and triggers go to a single controller, "the active one", which can become player 2's or the one that
-- merges them all: then player 1's shots were felt on the other. They are always kept on player 1's.
function C.own_shake(active, devs)
    local first
    for i = 0, devs:call("get_Count") - 1 do
        local d = devs:call("get_Item", i)
        if d and d:call("get_Merged") ~= true and d:call("get_DeviceKind") == 1 and addr(d) ~= C.pad_addr and (addr(d) == active or not first) then first = d end
    end
    if not first then return end
    for _, n in ipairs({ N .. "VibrationManager", "hikako.AdaptiveTriggerManager" }) do
        local m = sdk.get_managed_singleton(n)
        local now = m and m:call("get_TargetDevice")
        if type(now) == "userdata" and addr(now) ~= addr(first) and (addr(now) == C.pad_addr or now:call("get_Merged") == true) then
            C.shakes = (C.shakes or 0) + 1
            if C.shakes <= 6 then log.info(string.format("%s went to %s controller: moved to player 1's", n:match("[^.]+$"), addr(now) == C.pad_addr and "player 2's" or "everyone's")) end
            m:call("set_TargetDevice", first)
        end
    end
end
-- The game switches by itself to the controller touched last: player 2's must not take over player 1.
local blocked = 0
local function keep_pad(args)
    if C.pad and not C.pass_pad and sdk.to_int64(args[3]) == C.pad_addr then
        blocked = blocked + 1
        return sdk.PreHookResult.SKIP_ORIGINAL
    end
end
sdk.hook(sdk.find_type_definition(N .. "InputSystem"):get_method("assignInputUnit"), keep_pad, nil)
sdk.hook(sdk.find_type_definition(N .. "InputUnit"):get_method("changeDevice"), keep_pad, nil)
for _, n in ipairs({ N .. "VibrationManager", "hikako.AdaptiveTriggerManager" }) do
    sdk.hook(sdk.find_type_definition(n):get_method("onChangeActivePadHandler"), function(args)     -- (the previous one, the new one)
        if C.pad and sdk.to_int64(args[4]) == C.pad_addr then blocked = blocked + 1 return sdk.PreHookResult.SKIP_ORIGINAL end
    end, nil)
end

---------------------------------------------------------------- bringing the character
local NPC = N .. "survivor.npc.NpcCondition"
local spawn = { stage = "choose", t = 0 }
local function adopt(cond, how)
    if C.claim then C.claim(cond, how == "created" and spawn.info ~= nil) end      -- session.lua: whose character it is
    C.p2 = cond:add_ref()
    C.type2 = cond:call("get_SurvivorType")
    C.ctrl = cond:call("get_NpcController") C.ctrl = C.ctrl and C.ctrl:add_ref()
    C.ord = cond:call("get_NpcActionOrderer") C.ord = C.ord and C.ord:add_ref()
    C.ord_addr = addr(C.ord)
    C.tr2 = cond:call("get_GameObject"):call("get_Transform"):add_ref()
    C.yaw = nil
    log.info(string.format("player 2 (%s): character %s, controller %s, orders %s", how, tostring(C.type2), tostring(C.ctrl ~= nil), tostring(C.ord ~= nil)))
    try("behavior", function()
        local th = cond:call("get_Think")
        local bt = th and th:call("get_BehaviorTree")
        log.info("behavior: " .. tostring(th and th:get_type_definition():get_full_name()) .. ", tree " .. tostring(bt ~= nil))
        if bt then bt:call("set_Enabled", false) end
    end)
    log.info("Player 2 is " .. (NAMES[C.type2] or "the companion") .. ". Move it with the second controller.")
    spawn.stage = "ready"
end
local function nothing(why)                     -- nobody to bring: say it once and keep trying
    if not C.warned then log.info(why) end
    C.warned = true
    if C.nobody then C.nobody() end
    spawn.stage, spawn.t, spawn.tries = "none", os.clock(), (spawn.tries or 0) + 1
end
local function list_prefabs(sm)
    local best, rank
    local mine = C.p1:call("get_SurvivorType")
    local ORDER = { [0] = 1, [2] = 2, [13] = 3, [7] = 4, [6] = 5 }
    local k = 0
    each(sm:call("get_PrefabInfoList"), function(i)
        local role, ty = i:call("get_RoleType"), i:call("get_SurvivorType")
        local pf = i:call("get_Prefab")
        k = k + 1
        if not C.warned then log.info(string.format("prefab: role %s, character %s, status %s, %s", tostring(role), tostring(ty), tostring(i:call("get_Status")), tostring(pf and pf:call("get_Path")))) end
        if role == 2 and ty ~= mine then
            local r = ORDER[ty] or 50 + ty
            if not rank or r < rank then best, rank = i, r end
        end
    end)
    log.info("prefabs: " .. k)
    return best
end
-- What the game does right after creating a companion: tell it who it is and register it. It does not start without this.
local function enroll(cond)
    if not cond or spawn.done or not spawn.info then return end
    spawn.done = true
    local ty = spawn.info:call("get_SurvivorType")
    local before = cond:call("get_isStarted")
    cond:call("set_SurvivorType", ty)
    single("SurvivorManager"):call("onChangeNpc", cond)
    log.info(string.format("registered as character %s, had already started: %s", tostring(ty), tostring(before)))
end
sdk.hook(sdk.find_type_definition(N .. "SurvivorPrefabInfo"):get_method("onFinishInstantiateAction"), function(args)
    if spawn.stage ~= "wait" or sdk.to_int64(args[2]) ~= addr(spawn.info) then return end
    try("register", function() enroll(comp(sdk.to_managed_object(args[3]), NPC)) end)
end, nil)
local function health()                         -- for the log: the state the character is in
    local go = C.p2:call("get_GameObject")
    local ch = C.p2:call("get_CostumeChanger")
    local body = ch and ch:call("get_Body")
    log.info(string.format("character %s: started %s, orders %s, updates %s/%s, draws %s/%s, clothes changing %s, body %s, health %s, event %s, hook %d", tostring(C.p2:call("get_SurvivorType")),
        tostring(C.p2:call("get_isStarted")), tostring(C.ord and C.ord:call("get_isStarted")), tostring(go:call("get_UpdateSelf")), tostring(go:call("get_Update")),
        tostring(go:call("get_DrawSelf")), tostring(go:call("get_Draw")), tostring(ch and ch:call("get_NowChanging")), tostring(body ~= nil),
        tostring(C.p2:call("get_CurrentHitPoint")), tostring(C.p2:call("get_IsEvent")), C.ran or 0))
    if go:call("get_UpdateSelf") == false then go:call("set_UpdateSelf", true) log.info("it was asleep: waking it up") end
    if go:call("get_DrawSelf") == false then go:call("set_DrawSelf", true) log.info("it was hidden: showing it") end
end
local function spawn_step()
    local sm = single("SurvivorManager")
    if not sm or spawn.stage == "ready" then return end
    if spawn.stage == "none" then
        if os.clock() - spawn.t < min(30, 5 * spawn.tries) then return end
        spawn = { stage = "choose", t = 0, tries = spawn.tries }
    end
    local npc = sm:call("get_Npc")
    if alive(npc) and spawn.stage ~= "wait" then return adopt(npc, "already in the game") end
    if spawn.stage == "choose" then
        local i = list_prefabs(sm)
        if not i then nothing("There is no character available in this part of the game.") return end
        spawn.info, spawn.t, spawn.stage = i:add_ref(), os.clock(), "load"
        log.info("loading character " .. tostring(i:call("get_SurvivorType")))
        i:call("load()")
    elseif spawn.stage == "load" then
        local s = spawn.info:call("get_Status")
        if s ~= spawn.s then spawn.s = s log.info("loading: status " .. tostring(s)) end
        if s == 3 then
            local p, q = C.beside()
            local f = sm:call("getInstantiateFolder", 2)
            log.info("asking for the character, folder " .. tostring(f and f:call("get_Path")))
            spawn.stage, spawn.t, spawn.done, spawn.seen = "wait", os.clock(), nil, nil
            spawn.info:call("request(via.vec3, via.Quaternion, via.Folder)", p, q, f)
        elseif os.clock() - spawn.t > 40 then
            nothing("The character did not finish loading.")
        end
    elseif spawn.stage == "wait" then
        local go = spawn.info:call("get_GameObject")
        local c = go and go:call("get_Valid") == true and comp(go, NPC)
        if c and not spawn.seen then spawn.seen = os.clock() end
        if c then enroll(c) end
        if c and (c:call("get_isStarted") == true or os.clock() - spawn.seen > 5) then return adopt(c, "created")   -- just created, not started yet
        elseif os.clock() - spawn.t > 20 then
            log.info("object created: " .. tostring(go and go:call("get_Name")))
            nothing("The character did not appear.")
        end
    end
end

---------------------------------------------------------------- player 2's orders
local ORD = sdk.find_type_definition(N .. "survivor.SurvivorActionOrderer")
local PET, PRE = "<Petient>k__BackingField", "<Precede>k__BackingField"
local ran = 0
local function after(field, get)
    local own = setmetatable({}, { __mode = "k" })
    return function(args)
        local st = thread.get_hook_storage()
        st.mine = C.p2 ~= nil and sdk.to_int64(args[2]) == C.ord_addr
        C.any = (C.any or 0) + 1
    end, function(ret)
        if thread.get_hook_storage().mine and C.ord then
            ran = ran + 1
            C.ran = ran
            C.ord:set_field(field, get())
        end
        return ret
    end
end
do
    local a, b = after(PET, function() return C.order end)
    sdk.hook(ORD:get_method("updatePetientOrder"), a, b)
    a, b = after(PRE, function() return C.act end)
    sdk.hook(ORD:get_method("updatePrecedeOrder"), a, b)
end

local function think()                          -- before the frame: what its AI would have asked for
    if not C.ord then return end
    C.ord:set_field("ThinkPetientBits", C.order)
    C.ord:set_field("ThinkPrecedeBits", C.act)
    -- The AI that is turned off was also the one saying where to look. Without this the gaze stays on a fixed
    -- point of the map and twists the body and the weapon while aiming.
    if not C.yaw or not C.tr2 then return end
    local d = C.hold and Vector3f.new(sin(C.yaw), 0, cos(C.yaw)) or C.dir or C.tr2:call("get_AxisZ")
    C.ord:call("set_WatchDir", d)
    C.ord:call("set_CharDir", d)
    C.ord:call("set_MoveDir", C.dir or d)
end
local tilt = { sign = 1 }
local function lean()                           -- how high the arms aim: the game uses player 1's camera
    if not C.p2 or not C.yaw or C.real then return end
    local cs = single("camera.CameraSystem")
    if not tilt.sure or C.n % 60 == 0 then
        local d, g = cs:call("get_CameraDirection"), cs:call("get_CameraPitch")
        if abs(d.y) > 0.05 and abs(g) > 0.02 then
            tilt.sign = d.y * g > 0 and 1 or -1
            if not tilt.sure then tilt.sure = true log.info(string.format("height of camera 1: %.2f, direction %.2f, sign %d", g, d.y, tilt.sign)) end
        end
    end
    local up = C.p2:call("get_UserVariablesUpdater")
    if not up then return end
    local act, com = up:call("get_ActionVariablesHub"), up:call("get_CommonVariablesHub")
    up:call("set_JogStickPower", C.power or 0)      -- how far the stick is pushed: the game does not write it for a companion
    act:call("set_Pitch", C.hold and C.pitch * tilt.sign * 180 / pi or 0)
    -- The firing animation repeats by itself while R2 is held if this variable is true. The game sets it for the
    -- player; nobody writes it for a companion, and only one shot comes out each time.
    if C.auto ~= C.auto_set then act:call("set_CanRapidFire", C.auto == true) C.auto_set = C.auto end
    local z = C.tr2:call("get_AxisZ")
    com:call("set_CameraDir", ((C.yaw - math.atan(z.x, z.z)) / (2 * pi)) % 1)
end
local function insist()                         -- after: if the game did not get to decide the order, ours stays
    if not C.ord then return end
    C.had, C.did = C.ord:get_field(PET), C.ord:get_field(PRE)
    if C.had ~= C.order then C.ord:set_field(PET, C.order) end
    -- The firing animation forbids attacking until the next shot is possible: that sets the weapon's rate of fire. The
    -- prohibitions add up frame by frame and are cleared by the step that decides the order, which does not run for this
    -- character while the AI is off: they have to be respected and cleared here.
    local bits = C.ord:call("get_PrecedeBits")
    local no = bits and bits:call("get_Inhibit") or 0
    local act = C.act
    if act & no ~= 0 then act = 0 C.refused = (C.refused or 0) + 1 end
    if no ~= 0 then bits:call("set_Inhibit", 0) end
    if C.did ~= act then C.ord:set_field(PRE, act) end
end
local prev = 0
local gun = { t = 0, list = nil, k = 0, shots = 0 }
local WT = sdk.find_type_definition(N .. "EquipmentDefine")
-- Each character has its own table of weapons: where each one sits in the hand. A weapon that is not in the table is created
-- anyway, but stays far from the hand. That is why only the ones of the character are offered.
local PLAYER = { [0] = 0, [2] = 2000, [4] = 2900, [5] = 2910, [6] = 4000, [7] = 5000, [13] = 8010 }
local RANK = { [2] = 1, [0] = 2, [1] = 3, [3] = 4, [9] = 5, [10] = 6, [11] = 7, [7] = 8 }     -- rifle, pistol, shotgun, magnum, knife, hand grenade, flash grenade, rocket launcher
C.knife = 9                                     -- from this kind on they are not guns: only for a character with the player's own actions
C.thrown = { [65] = true, [66] = true }         -- what runs out when it is thrown: the same two the game asks about (Equipment.use)
C.gifts = { [45] = true, [48] = true, [49] = true }     -- from the shop: player 2 only has them if player 1 hands them over
C.theirs = { [0] = { [3] = true, [21] = true, [46] = true, [65] = true, [66] = true }, [2] = { [1] = true, [2] = true, [47] = true, [65] = true, [66] = true } }
function C.must(ty)                             -- it has to be given to them: also, with the option for it (C.bare), all but the ones each one has in the story
    local own = C.bare and C.theirs[C.type2]
    return C.gifts[ty] or own and not own[ty] or nil
end
local function arsenal(who)                      -- the ones a character can use; without who, the ones player 2 has: all of its own but those given away
    local id = who or C.type2
    local function has(a)
        local bag = C.bag or { gone = {}, gifts = {}, mag = {} }
        if bag.gone[a.w] or C.must(a.w) and not bag.gifts[a.w] then return false end
        if (a.k or 0) >= C.knife and C.who == "companion" then return false end
        return not (C.thrown[a.w] and bag.mag[a.w] and bag.mag[a.w] <= 0)
    end
    local function mine(all)
        local out = {}
        for _, a in ipairs(all) do if who or has(a) then out[#out + 1] = a end end
        return #out > 0 and out or all
    end
    C.tables = C.tables or {}
    if C.tables[id] then return mine(C.tables[id]) end
    local em = single("EquipmentManager")
    local pp = em:call("get_EquippedPositionUserData"):call("getPlayerParam", PLAYER[id] or 0)
    if not pp then log.info("no weapon table for character " .. tostring(id)) return {} end
    local exists, seen, all, out = {}, {}, {}, {}
    each(em:call("get_PrefabInfoList"), function(i) exists[i:get_field("<Type>k__BackingField")] = true end)
    local male = (id == 2 or id == 4 or id == 5) and 4 or 1
    each(pp:get_field("Param"), function(costume)
        each(costume:get_field("Param"), function(e)
            local w = e:get_field("WeaponType")
            if w and w > 0 and not seen[w] then
                seen[w] = true
                local cat = WT:get_method("getCategory"):call(nil, w)
                local mov = em:call("getCharacterMotionPrefabInfo", w, male) ~= nil
                all[#all + 1] = string.format("%d(kind %s%s%s)", w, tostring(cat), exists[w] and "" or ", no model", mov and "" or ", no motions")
                if exists[w] and RANK[cat] then out[#out + 1] = { w = w, k = cat, r = RANK[cat] + (mov and 0 or 10) + w / 1000 } end
            end
        end)
    end)
    -- weapons without motions for this character are held as if the hands were empty: only if there is nothing else
    local good = {}
    for _, a in ipairs(out) do if a.r < 10 then good[#good + 1] = a end end
    if #good > 0 then out = good end
    table.sort(out, function(a, b) return a.r < b.r end)
    for k = 1, #all, 12 do log.info("weapons of the character: " .. table.concat(all, " ", k, math.min(#all, k + 11))) end
    if #out > 0 then C.tables[id] = out end
    return mine(out)
end
local function weapon()                         -- asks for the next weapon of the list; D-pad up calls it again
    if not gun.list then
        gun.list = try("weapons", arsenal) or {}
        if #gun.list == 0 then gun.list = { { w = 21 }, { w = 1 } } end
        log.info("weapons to try: " .. #gun.list)
    end
    gun.k = gun.k % #gun.list + 1
    gun.ty, gun.ok, gun.t, gun.set, gun.told, gun.arm = gun.list[gun.k].w, false, 0, 0, 0, nil
    gun.two, gun.h, gun.lost = nil, 0, 0
    gun.natural, gun.mine, gun.way, gun.works = nil, nil, nil, nil
    local old = C.p2:call("get_EquipWeaponType") or 0
    gun.stale = gun.stale or gun.swap ~= nil and gun.swap.set ~= nil        -- a change was left halfway: the game is waiting for the other one
    gun.swap = not C.plain and old > 0 and old ~= gun.ty and { t = C.n, old = old } or nil      -- with the game's animation
    log.info("asking for weapon " .. gun.ty .. "; player 2 has " .. old)
    C.p2:call("addWeapon", gun.ty, 0)
end
function C.pick(i)                              -- a specific one, from the inventory
    if C.real then return C.R.pick(i) end
    gun.k = i - 1
    weapon()
end
local function motions()                        -- the motions of each weapon are loaded separately: without them it is held with the ones for empty hands
    local dm = comp(C.p2:call("get_GameObject"), N .. "survivor.SurvivorDynamicMotionController")
    if not dm then log.info("the character does not load weapon motions") return end
    local has = dm:call("hasMotionResource", gun.ty)
    log.info(string.format("motions of weapon %d: %s", gun.ty, has == true and "loaded" or "missing, asking for them"))
    if has ~= true then dm:call("addMotionResource", gun.ty) end
end
-- The game keeps two places for the weapon in the hand: the one of playable characters and the one of companions.
-- Player 2 uses the motions of the playable ones, so it gets the first. L2 + left or right changes it.
local GRIP = { [true] = "companion", [false] = "player" }
local function set_grip(u)
    gun.arm:set_field("EnableUnique0Equiped", u)
    gun.arm:call("setupJointConstraint()")
end
local function places()                         -- for the log: the two places of the weapon in the hand
    local s = gun.arm:call("get_AttachSetting")
    local a, b = s and s:call("get_Equiped"), s and s:call("get_Unigue0Equiped")
    gun.two = a ~= nil and b ~= nil
    for k, e in pairs({ player = a, companion = b }) do
        local v = {}
        for i, at in ipairs({ 0x10, 0x14, 0x18, 0x20, 0x24, 0x28, 0x2C }) do v[i] = string.format("%.3f", e:read_float(at)) end
        log.info(string.format("grip %s: %s, position and rotation %s", k, tostring(e:get_field("ParentJointName")), table.concat(v, " ")))
    end
end
local function straight()                       -- how well the barrel lines up with the gaze: 1 is straight
    local j, v = gun.arm:call("get_MuzzleJoint"), C.view2
    if not j or not v then return end
    local z = j:call("get_AxisZ")
    return z.x * v.fx + z.y * v.fy + z.z * v.fz
end
local LEFT = { "l_arm_wrist", "L_Wrist", "L_Hand", "l_hand" }
local function off_hand()                       -- distance from the left hand to the line of the barrel, in metres
    local j = gun.arm:call("get_MuzzleJoint")
    if not C.left then
        for _, n in ipairs(LEFT) do C.left = C.left or C.tr2:call("getJointByName", n) end
        if not C.left then return end
        C.left:add_ref()
        log.info("left hand: " .. tostring(C.left:call("get_Name")))
    end
    if not j then return end
    local a, z, h = j:call("get_Position"), j:call("get_AxisZ"), C.left:call("get_Position")
    local x, y, w = h.x - a.x, h.y - a.y, h.z - a.z
    local t = x * z.x + y * z.y + w * z.z
    return sqrt((x - z.x * t) ^ 2 + (y - z.y * t) ^ 2 + (w - z.z * t) ^ 2)
end
local function obj(v) return type(v) == "userdata" and v or nil end
local function gaze()                           -- the order to look at a point, used by the head and the arms
    local w = obj(C.p2:call("get_LookAt"))
    w = w and obj(w:get_field("WorkList"))
    return w and w:call("get_Count") > 0 and obj(w:call("get_Item", 0)) or nil
end
local function moves()                          -- the animations that rule each layer of the body
    local m, names = obj(C.p2:call("get_Motion")), {}
    for i = 0, m and min(7, m:call("getLayerCount") - 1) or -1 do
        local l = obj(m:call("getLayer", i))
        local n = l and obj(l:call("get_HighestWeightMotionNode"))
        if n then names[#names + 1] = i .. ":" .. tostring(n:call("get_MotionName")) end
    end
    return table.concat(names, " ")
end
-- The game changes weapon in three steps: it writes down the new one, orders the character to change it, and in the middle of
-- that animation puts it in the hand. The same is done here. If the order moves nothing, it goes to the hand without animation.
C.swaps, C.swap_logs = 0, 0
function C.swap(step)                           -- every frame; returns the order to change, or nothing
    local s = gun.swap
    if not s then return end
    local eq = obj(C.p2:call("get_Equipment"))
    local function told(t) if C.swap_logs < 30 then C.swap_logs = C.swap_logs + 1 log.info(string.format("weapon change %d to %d: %s", s.old, gun.ty, t)) end end
    local function finish(t) told(t) gun.swap, gun.t = nil, 0 step() end
    if not eq or C.down or C.p2:call("get_IsJack") == true then return finish("cut short") end
    if not s.set then
        local arm = eq:call("getWeapon(offline.EquipmentDefine.WeaponType)", gun.ty)
        local dm = comp(C.p2:call("get_GameObject"), N .. "survivor.SurvivorDynamicMotionController")
        if arm and dm and not s.asked then
            s.asked = true
            if dm:call("hasMotionResource", gun.ty) ~= true then dm:call("addMotionResource", gun.ty) end
        end
        if C.n - s.t > 60 then return finish("the weapon or its motions did not arrive") end
        if not arm or dm and dm:call("hasMotionResource", gun.ty) ~= true and C.n - s.t < 30 then return end
        s.before = moves()
        eq:call("set_MainType", gun.ty)
        eq:call("set_MainParts", 0)
        s.set, gun.stale = C.n, nil
    end
    local d = C.n - s.set
    if C.p2:call("get_EquipWeaponType") == gun.ty then
        C.swaps = C.swaps + (d > 0 and 1 or 0)
        return finish(string.format("after %d frames, motions %s", d, moves()))
    end
    if (d == 6 or d == 16) and C.swap_logs < 20 then told(string.format("frame %d, motions %s", d, moves())) end
    if d >= 45 then
        s.fail = true
        C.failed = (C.failed or 0) + 1
        if C.failed >= 2 and C.swaps == 0 then C.plain = true end
        return finish("the order did not change the weapon, going without animation; before " .. s.before)
    end
    return d % 15 < 3 and 16 or 0               -- Precede.CHANGE_WEAPON, on and off: without pauses it would restart the animation
end
local function pose()                           -- for the log: how the weapon is held while aiming
    local bank = C.p2:call("get_TargetBankController")
    bank = obj(bank) and bank:call("get_CurrentTargetBankType") or bank
    local w = gaze()
    if w then log.info(string.format("look: active %s, strength %s", tostring(w:call("get_IsActiveLookAt")), tostring(w:call("get_WorkBlendRate")))) end
    log.info(string.format("aiming: grip %s, barrel %s, left hand at %s, motions %s, group %s", GRIP[gun.arm:get_field("EnableUnique0Equiped") == true], tostring(straight()), tostring(off_hand()), moves(), tostring(bank)))
end
local function grip_step()
    if not gun.ok or not gun.arm then return end
    gun.h = C.hold and (gun.h or 0) + 1 or 0
    -- KFL and BH are the motions for a knife and for empty hands: with a gun, the arms have to come down and aim again
    if gun.h == 25 and gun.redo < 2 then
        local m = moves()
        if m:find("KFL_Hold") or m:find("_BH%d") then
            gun.redo, gun.calm = gun.redo + 1, C.n + 15
            if (C.nr or 0) < 12 then C.nr = (C.nr or 0) + 1 log.info("weapon held wrong, " .. gun.ty .. ", aiming again: " .. m) end
        end
    end
    local d = C.n - (gun.last or -999)
    if gun.cat ~= 2 and (d == 10 or d == 30 or d == 60) and (C.nk or 0) < 24 then
        C.nk = (C.nk or 0) + 1
        log.info(string.format("weapon %d, %d frames after the shot: barrel %s, motions %s", gun.ty, d, tostring(straight()), moves()))
    end
    if gun.h == 35 and (C.np or 0) < 8 then C.np = (C.np or 0) + 1 pose() end
end
---------------------------------------------------------------- recoil
-- This character's shotgun shot throws the weapon up almost vertically. The body's look-at, which keeps the barrel on
-- the point, answers by folding it in half. The layer with that motion is weakened, only while aiming.
local SHOT_LAYER, SHOTGUN = 4, 1
local KICK = { 0.6, 0.3, 0, 0 }                      -- strength at each level; the last one also skips the motion
local kick = { level = { [11] = 2, [31] = 2, [32] = 2 }, lost = 0, told = 0 }
-- The camera of whoever fires jumps with each shot: it goes up and sideways as a curve of each weapon says, and at the end it stays
-- where the curve leaves it. The game only does it for player 1. The same jump is asked for here, with its random part, and player
-- 2's camera adds what changes from one frame to the next. The angles come in radians.
local JUMP = { [0] = 1.2, [1] = 4, [2] = 0.5, [3] = 5 }     -- degrees, if the game does not say
local jump = { seen = {} }
local function few(t)                           -- for the log: the first three times of each weapon
    local k = (t.seen[gun.ty or 0] or 0) + 1
    t.seen[gun.ty or 0] = k
    return k <= 3
end
function C.jump_start(r)                        -- r: the game's request; without it, the weapon is asked
    if not r then
        local d = gun.arm and obj(gun.arm:call("get_DeviateParam"))
        r = d and obj(d:call("get_CameraRecoli"))
    end
    local curve = r and obj(r:get_field("Curve"))
    local long = r and r:get_field("CurveTime") or 0
    local up, side, n, top, down = {}, {}, 0, 0, 0
    if curve and long > 0 then
        n = max(1, min(90, math.ceil(long * 60)))
        local p, y = r:get_field("Pitch"), r:get_field("Yaw")
        for i = 1, n do
            local k = curve:call("evaluate", i / n)
            up[i], side[i] = p * k, -y * k
            top, down = max(top, up[i]), max(down, -up[i])
        end
        if down > top then top = down for i = 1, n do up[i] = -up[i] end end      -- a shot always goes up
    end
    local own = top > 0.0005 and top < 0.6
    if not own then
        up, side, n, top = {}, {}, 24, (JUMP[gun.cat] or 1) * pi / 180
        for i = 1, n do up[i], side[i] = top * (i < 4 and i / 3 or 1 - 0.7 * (i - 3) / (n - 3)), 0 end
    end
    jump.up, jump.side, jump.i, jump.free = up, side, 0, (own and r:get_field("InputTime") or 0.1) * 60
    if few(jump) then
        log.info(string.format("camera kick, weapon %s: %.2f degrees, settles at %.2f and %.2f to the side, in %d frames, %s", tostring(gun.ty), top * 180 / pi, up[n] * 180 / pi, side[n] * 180 / pi, n, own and "the game's" or "ours"))
    end
end
function C.jump_step(moved)                     -- every frame: how much the camera moves; moving the stick cuts what is left
    if not jump.up then return 0, 0 end
    local i = jump.i + 1
    local u, v = jump.up[i], jump.side[i]
    if not u or moved and i > jump.free then jump.up = nil return 0, 0 end
    jump.i = i
    return u - (jump.up[i - 1] or 0), v - (jump.side[i - 1] or 0)
end
-- It also shakes: every few frames it picks a random offset and turn within what the weapon says, and it fades out.
local shake = { seen = {} }
function C.shake_start(p)                       -- p: the game's request; without it, the weapon is asked
    local real = p ~= nil                       -- both carry the same, in a different order
    if not p then
        local d = gun.arm and obj(gun.arm:call("get_DeviateParam"))
        p = d and obj(d:call("get_CameraShake"))
    end
    if not p then return end
    local at, timer = real and 0x18 or 0x1C, not real or p:get_type_definition():is_a(N .. "camera.CameraShakeTimer")
    local e = { t = 0, a = max(1, p:read_dword(0x10)), b = max(1, p:read_dword(0x14)), life = timer and p:read_float(real and 0x90 or 0x64) or 0.2, fade = true }
    for i = 0, 5 do
        local x, y = p:read_float(at + 8 * i), p:read_float(at + 8 * i + 4)
        local most = i < 3 and 0.08 or 0.05     -- metres and radians: just in case
        e[i + 1] = { max(-most, min(most, x)), max(-most, min(most, y)) }
    end
    if not (e.life > 0.02 and e.life < 2) then e.life = 0.2 end
    if e.a > 60 or e.b > 60 then e.a, e.b = 2, 3 end
    shake.now = e
    if few(shake) then log.info(string.format("camera shake, weapon %s: %.2f s, every %d to %d frames, rotation %.4f to %.4f, shift %.4f to %.4f", tostring(gun.ty), e.life, e.a, e.b, e[4][1], e[4][2], e[1][1], e[1][2])) end
end
function C.shake_step()                         -- every frame: sideways, up and forward, and the three turns
    local e = shake.now
    if not e then return end
    local k = e.t / (e.life * 60)
    if k >= 1 then shake.now = nil return end
    if not e.to or e.t >= e.due then
        e.from, e.to, e.at = e.to or { 0, 0, 0, 0, 0, 0 }, {}, e.t
        e.due = e.t + math.random(min(e.a, e.b), max(e.a, e.b))
        for i = 1, 6 do e.to[i] = e[i][1] + (e[i][2] - e[i][1]) * math.random() end
    end
    e.t = e.t + 1
    local f, out = min(1, (e.t - e.at) / (e.due - e.at)), {}
    for i = 1, 6 do out[i] = (e.from[i] + (e.to[i] - e.from[i]) * f) * (1 - k) end
    return out
end
local function kick_layers(m)                   -- for the log: everything that moves the body in that frame
    local out = {}
    for i = 0, m:call("getLayerCount") - 1 do
        local l = obj(m:call("getLayer", i))
        local n = l and obj(l:call("get_HighestWeightMotionNode"))
        if n then
            out[#out + 1] = string.format("%d:%s mode %s weight %s frame %s/%s", i, tostring(n:call("get_MotionName")), tostring(l:call("get_BlendMode")),
                tostring(l:call("get_BlendRate")), tostring(l:call("get_Frame")), tostring(l:call("get_EndFrame")))
        end
    end
    return table.concat(out, " / ")
end
C.layers = kick_layers
local function kick_judge()                     -- after each shot: if the barrel strayed far, the next time it is held back more
    local low, ty, level = kick.low, kick.ty, kick.used
    kick.low = nil
    if not low or not ty then return end
    if kick.told < 24 then
        kick.told = kick.told + 1
        log.info(string.format("recoil of weapon %d: level %d, most bent %.2f, the game restored the weight %d times", ty, level, low, kick.lost))
    end
    if low < 0.8 and level < #KICK and (kick.level[ty] or 0) <= level then
        kick.level[ty] = level + 1
        log.info(string.format("recoil of weapon %d: still bent, going to level %d", ty, level + 1))
    end
end
local function kick_step()
    local d = C.n - (gun.last or -999)
    if kick.shot and gun.shots > kick.shot then C.jump_start() try("shake", C.shake_start) end
    if kick.shot ~= gun.shots or d == 26 then kick_judge() kick.shot = gun.shots end
    local on = gun.ok and gun.cat ~= 2 and (C.hold or d < 60) and C.p2:call("get_IsJack") ~= true
    local level = on and (kick.level[gun.ty] or gun.cat == SHOTGUN and 1) or 0
    if not on and not kick.full then return end
    local m = obj(C.p2:call("get_Motion"))
    local l = m and m:call("getLayerCount") > SHOT_LAYER and obj(m:call("getLayer", SHOT_LAYER))
    if not l then return end
    local now = l:call("get_BlendRate")
    if level > 0 then
        if kick.set and abs(now - kick.set) > 0.01 then kick.lost = kick.lost + 1 end
        if not kick.full and now > 0.01 then kick.full = now end
        if kick.full then
            kick.set = kick.full * KICK[level]
            l:call("set_BlendRate", kick.set)
        end
        if level == #KICK and d >= 1 and d <= 3 then l:call("set_Frame", l:call("get_EndFrame")) end
    elseif kick.full then
        l:call("set_BlendRate", kick.full)
        kick.full, kick.set = nil, nil
    end
    if not on then return end
    if d == 3 and (kick.seen or 0) < 14 then kick.seen = (kick.seen or 0) + 1 log.info(string.format("layers of weapon %d when firing: %s", gun.ty, kick_layers(m))) end
    if d >= 4 and d <= 25 and (gun.h or 0) >= 25 then
        local s = straight()
        if s then kick.low, kick.ty, kick.used = min(kick.low or 1, s), gun.ty, level end
    end
end
---------------------------------------------------------------- the weapon in the hand
local function look()                           -- for the log: how the weapon sits in the hand
    local a = gun.arm
    local go = a:call("get_GameObject")
    local p, q = go:call("get_Transform"):call("get_Position"), C.tr2:call("get_Position")
    log.info(string.format("weapon %d: status %s, draws %s/%s, %.2f m from the character, place in the hand %s, attached %s", gun.ty, tostring(a:call("get_Status")), tostring(go:call("get_DrawSelf")),
        tostring(go:call("get_Draw")), sqrt((p.x - q.x) ^ 2 + (p.y - q.y - 1.1) ^ 2 + (p.z - q.z) ^ 2), tostring(a:call("get_OverwriteAttachSetting") ~= nil), tostring(a:get_field("<AttachJoint>k__BackingField") ~= nil)))
end
local function weapon_step()                    -- the weapon takes a while to load: it goes to the hand once it exists
    if gun.swap and C.n - gun.swap.t > 150 then gun.swap = nil end     -- in case something fails halfway
    if not gun.ty or gun.swap then return end
    gun.t = gun.t + 1
    if gun.ok then
        if gun.told < 3 and gun.t % 8 == 0 then gun.told = gun.told + 1 look() end
        -- after a grab or a hit the character can end up with empty hands: give the weapon back
        local gone = C.p2:call("get_IsJack") ~= true and C.p2:call("get_EquipWeaponType") ~= gun.ty
        gun.lost = gone and gun.lost + 1 or 0
        if gun.lost >= 3 then
            gun.ok, gun.t, gun.set, gun.lost = false, 0, 0, 0
            log.info("it lost weapon " .. gun.ty .. " from its hand: giving it back")
        end
        return
    end
    local eq = C.p2:call("get_Equipment")
    local arm = eq and eq:call("getWeapon(offline.EquipmentDefine.WeaponType)", gun.ty)
    if arm and gun.stale then gun.stale = nil C.p2:call("setEquip", gun.ty, 0) end
    if arm and C.p2:call("get_EquipWeaponType") == gun.ty and C.p2:call("get_IsEquipWeapon") == true then
        gun.ok, gun.t, gun.arm, gun.arm_addr, gun.calm, gun.redo = true, 0, arm:add_ref(), addr(arm), C.n + 20, 0
        gun.cat = WT:get_method("getCategory"):call(nil, gun.ty)
        try("motions", motions)
        try("grips", places)
        if gun.two then try("grip", set_grip, false) end
        log.info("Player 2 has a weapon: " .. gun.ty)          -- no message on screen: it happens on every change
        return
    end
    if gun.t % 4 == 1 and arm then C.p2:call("setEquip", gun.ty, 0) gun.set = gun.set + 1 end
    if gun.t > 24 then
        log.info(string.format("weapon %d was not put on: exists %s, times %d, in the hand %s", gun.ty, tostring(arm ~= nil), gun.set, tostring(C.p2:call("get_EquipWeaponType"))))
        gun.ty, gun.fails = nil, (gun.fails or 0) + 1
        if gun.fails < #gun.list then weapon() end
    end
end
-- Where the shot goes: the game uses player 1's camera. While player 2's weapon fires it is told to shoot from the
-- barrel towards the point their own camera looks at, and afterwards everything goes back to how it was.
local function target()
    local v = C.view2
    if not v then return end
    local far = 25
    each(single("EnemyManager"):call("get_ActiveEnemyList"), function(e)
        if e:call("get_IsLive") ~= true then return end
        local p = e:call("get_GameObject"):call("get_Transform"):call("get_Position")
        local x, y, z = p.x - v.x, p.y + 1.1 - v.y, p.z - v.z
        local d = x * v.fx + z * v.fz + y * v.fy
        local side = sqrt((x - v.fx * d) ^ 2 + (z - v.fz * d) ^ 2)
        if d > 1 and d < far and side < 0.8 then far = d end
    end)
    return Vector3f.new(v.x + v.fx * far, v.y + v.fy * far, v.z + v.fz * far), far
end
-- Where the head and the arms turn while aiming: the game has an order that makes a companion look at a point.
-- It is given while player 2 holds L2 and withdrawn on release.
local mark = {}
local ORDER = N .. "survivor.npc.NpcOrderDefine."
local function point_at()
    local nm = single("gamemastering.NpcManager")
    if not nm then return end
    if not C.hold then
        if mark.on then
            mark.on = nil
            local cur = nm:call("getOrderParam(offline.survivor.npc.NpcOrderDefine.OrderGroup, System.Int32)", 6, 2)
            if addr(cur) == addr(mark.order) then nm:call("removeOrderParam(offline.survivor.npc.NpcOrderDefine.OrderGroup, System.Int32)", 6, 2) end
        end
        return
    end
    local to = target()
    if not to then return end
    if not mark.spot then
        local spot, order = sdk.create_instance(ORDER .. "LookAtOrder.ForceTargetPosition"), sdk.create_instance(ORDER .. "LookAtForceTargetOrderParam")
        if not spot or not order then return end
        mark.spot, mark.order = spot:add_ref(), order:add_ref()
        order:call(".ctor(offline.survivor.npc.NpcOrderDefine.LookAtOrder.ForceTargetBase)", spot)
    end
    -- SettedPosition is an optional point: first whether there is a value, and 16 bytes later the three coordinates
    mark.spot:write_float(0x20, to.x) mark.spot:write_float(0x24, to.y) mark.spot:write_float(0x28, to.z)
    mark.spot:write_byte(0x10, 1)
    local cur = nm:call("getOrderParam(offline.survivor.npc.NpcOrderDefine.OrderGroup, System.Int32)", 6, 2)
    if not cur then
        mark.order:call("init(via.GameObject)", C.p2:call("get_GameObject"))
        nm:call("addOrderParam", mark.order)
        if not mark.told then
            mark.told = true
            log.info(string.format("look order: group %s, class %s, valid %s", tostring(mark.order:call("get_OrderGroup")), tostring(mark.order:call("get_CommandToInt")), tostring(mark.order:call("get_IsValid"))))
        end
    end
    mark.on = true
end
-- For the log: how far the barrel is from the point the camera looks at. Turning the body to correct it was tried and makes it
-- worse: the game already lines the arms up with that point, the correction builds up and the character ends up twisted.
local function turn(a) return (a + pi) % (2 * pi) - pi end
local function measure()
    if not gun.ok or not C.hold or (gun.h ~= 30 and gun.h ~= 90 and gun.h ~= 240) or (C.nm or 0) >= 24 then return end
    local j = gun.arm:call("get_MuzzleJoint")
    local to, far = target()
    if not j or not to then return end
    C.nm = (C.nm or 0) + 1
    local z, p = j:call("get_AxisZ"), j:call("get_Position")
    local x, y, w = to.x - p.x, to.y - p.y, to.z - p.z
    log.info(string.format("aim, frame %d: barrel %.1f degrees to the side and %.1f up, target at %.1f m", gun.h, turn(math.atan(x, w) - math.atan(z.x, z.z)) * 180 / pi,
        (math.atan(y, sqrt(x * x + w * w)) - math.asin(max(-1, min(1, z.y)))) * 180 / pi, far))
end
local heard = {}                                -- what sounds with each shot (see "noise of the shot")
sdk.hook(sdk.find_type_definition(N .. "implement.Gun"):get_method("executeFire"), function(args)
    if heard.gun1 and sdk.to_int64(args[2]) == heard.gun1 then heard.fired = C.n end
    local st = thread.get_hook_storage()
    st.par = nil
    if C.paced and C.paced(sdk.to_int64(args[2])) then return sdk.PreHookResult.SKIP_ORIGINAL end      -- see "Carlos with Jill's weapons"
    if not gun.arm or sdk.to_int64(args[2]) ~= gun.arm_addr then return end
    if C.real then gun.shots, gun.last, C.shot_at = gun.shots + 1, C.n, C.n return end      -- fires like player 1: only counted
    if (gun.cat == 1 or gun.ty == 31 or gun.ty == 32) and gun.shots > 0 and C.n - gun.last < 20 then
        gun.extra = (gun.extra or 0) + 1
        if gun.extra <= 5 then log.info(string.format("weapon %d: shot repeated after %d frames, skipped", gun.ty, C.n - gun.last)) end
        return sdk.PreHookResult.SKIP_ORIGINAL
    end
    if C.fire and not C.fire() then return sdk.PreHookResult.SKIP_ORIGINAL end
    gun.shots, gun.last, C.shot_at = gun.shots + 1, C.n, C.n
    try("aim", function()
        local to, far = target()
        local par = gun.arm:call("get_FireBulletParam")
        local w = gaze()
        if gun.shots <= 6 then log.info(string.format("shot %d: weapon %d, kind of shot %s, target at %s m, own aim %s", gun.shots, gun.ty, tostring(par and par:get_field("_FireBulletType")), tostring(far), tostring(w and true))) end
        if not to or not par or not w then return end
        w:call("set_FixedLookAtPosition", to)
        gun.arm:set_field("UseFireTargetPosition", true)
        st.old = par:get_field("_FireBulletType")
        st.par = par
        par:set_field("_FireBulletType", 1)
    end)
end, function(ret)
    local st = thread.get_hook_storage()
    if st.par then st.par:set_field("_FireBulletType", st.old) st.par = nil end
    return ret
end)
-- The character fires when its animation asks for it. If the order alone brings no shot, the weapon is asked.
-- Rifles keep firing while R2 is held. There are three ways and the first that works is used: let the animation repeat by
-- itself, ask the weapon for each shot, or let go and give the attack order again.
local RIFLE = 2
local PACE = 5                                  -- frames between shots, at least
local WAYS = { "the animation repeats", "asked to the weapon", "order repeated" }
local function burst()
    if C.n - (gun.last or 0) < PACE then C.act = 0 end
    local since = C.n - max(gun.last or 0, gun.turn or 0)
    gun.way = gun.way or 1
    if gun.shots > gun.count and gun.shots - gun.base >= 2 and not gun.works then
        gun.works = gun.way
        log.info("automatic: works with " .. WAYS[gun.way])
    end
    if gun.shots > gun.count then gun.count = gun.shots end
    if not gun.works and since > (gun.way == 1 and 16 or 40) then
        if gun.way == 3 then return end
        gun.way, gun.turn = gun.way + 1, C.n
        log.info("automatic: trying with " .. WAYS[gun.way])
    end
    if gun.way == 2 and C.n - max(gun.last or 0, gun.asked or 0) >= 6 then
        gun.asked = C.n
        C.p2:call("get_Equipment"):call("requestFire")
    elseif gun.way == 3 and (C.n - gun.since) % 10 < 4 then
        C.act = 0
    end
end
-- The shotgun and the magnums fire one shot at a time. While the attack order lasts, the game restarts this character's
-- shotgun shot every 3 frames: up to 5 came out per press and the animation was never seen.
local function one_shot() return gun.cat == 1 or gun.ty == 31 or gun.ty == 32 end
local GAP = { [1] = 62, [3] = 40 }              -- frames between two shots: the shotgun has to finish pumping
local function trigger(b, down)
    C.auto = gun.ok and gun.cat == RIFLE and C.hold and b & B.R2 ~= 0
    if not gun.ok or not C.p2 then return end
    local on = b & B.L2 ~= 0 and b & B.R2 ~= 0
    if not on then
        if gun.since and gun.cat == RIFLE and (C.nb2 or 0) < 15 and gun.shots > gun.base then
            C.nb2 = (C.nb2 or 0) + 1
            log.info(string.format("burst: %d shots in %d frames, the game held back %d", gun.shots - gun.base, C.n - gun.since, (C.refused or 0) - (gun.ref or 0)))
        end
        gun.since = nil
        if (gun.tries or 0) < 5 then gun.mine = nil end     -- the next time its own animation gets another chance
        return
    end
    if not gun.since then
        gun.since, gun.base, gun.count, gun.turn, gun.ref = C.n, gun.shots, gun.shots, C.n, C.refused or 0
        if not gun.works then gun.way = nil end
        if (C.nr or 0) < 10 then
            C.nr = (C.nr or 0) + 1
            local eq = C.p2:call("get_Equipment")
            log.info(string.format("fires: weapon %d, can fire %s, aims %s, grabbed %s", gun.ty, tostring(eq:call("get_EnableFire")), tostring(C.p2:call("get_IsHold")), tostring(C.p2:call("get_IsJack"))))
        end
    end
    if C.p2:call("get_IsJack") == true then return end
    if one_shot() then
        if gun.shots == gun.base and gun.shots > 0 and C.n - gun.last < (GAP[gun.cat] or 40) then C.act, gun.since = 0, C.n return end     -- the request waits for its turn
        if gun.shots > gun.base then C.act = 0 end
    end
    if C.n - gun.since == 5 and (C.nq or 0) < 6 then C.nq = (C.nq or 0) + 1 log.info("5 frames after firing, motions " .. moves()) end
    if gun.shots > gun.base and not gun.mine then
        if not gun.natural then gun.natural = true log.info("fires with its own animation") end
        if gun.cat == RIFLE then burst() end
        return
    end
    if gun.natural then return end
    local wait = gun.mine and 0 or 20
    local gap = gun.cat == RIFLE and 7 or 18
    if C.n - gun.since >= wait and C.n - (gun.asked or 0) >= gap and (gun.cat == RIFLE or gun.since ~= gun.used) then
        if not gun.mine then
            gun.mine, gun.tries = true, (gun.tries or 0) + 1
            log.info("the order alone does not fire: asking the weapon")
        end
        gun.asked, gun.used = C.n, gun.since
        C.p2:call("get_Equipment"):call("requestFire")
    end
end
-- For the log: what each hit does to the enemies, to compare the shots of both players.
local foes, hits = {}, { [1] = 0, [2] = 0 }
local function wounds()
    if hits[1] >= 25 and hits[2] >= 25 then return end
    local em = single("EnemyManager")
    each(em and em:call("get_ActiveEnemyList"), function(e)
        local h = e:call("get_HitPoint")
        if not h then return end
        local id, hp, w = addr(e), h:call("get_CurrentHitPoint"), h:call("get_CurrentWincePoint")
        local was = foes[id]
        foes[id] = hp
        if not was or hp >= was then return end
        local who = C.n - (gun.last or -99) < 12 and 2 or 1
        if hits[who] >= 25 then return end
        hits[who] = hits[who] + 1
        local t = e:call("get_Think")
        local d = t and t:call("get_LastDamage")
        log.info(string.format("hit on player %d, frame %d: health %d to %d, stamina %s, last hit %s, shake %s, area %s", who, C.n, was, hp, tostring(w),
            tostring(d and d:call("get_Damage")), tostring(d and d:call("get_Wince")), tostring(d and d:call("get_PartsCategory"))))
    end)
end
local jack
local function grabbed()                        -- for the log: when a zombie grabs them and for how long
    local j = C.p2:call("get_IsJack") == true
    if j ~= jack then
        jack = j
        C.nj = (C.nj or 0) + 1
        local hp = C.p2:call("get_HitPointController")
        if C.nj < 20 then log.info(string.format("player 2 %s, by an enemy %s, health %s", j and "grabbed" or "free", tostring(C.p2:call("get_IsJackFromEnemy")), tostring(hp and hp:call("get_CurrentHitPoint")))) end
    end
end
local cam = {}
-- The stick: the dead zone is round, so the direction does not jump near the axes, and if it goes through the middle while
-- changing sides the last value stays for a few frames, instead of stopping and starting again.
C.stick_setup = function()
    local DEAD, GRACE = 0.2, 4
    local last, off = nil, 0
    function C.stick(x, y)
        local m = sqrt(x * x + y * y)
        if m > DEAD then
            off, last = 0, { x, y }
            return x, y
        end
        off = off + 1
        if last and off <= GRACE then return last[1], last[2] end
        last = nil
        return 0, 0
    end
    local late, help, logs = 0, 0, 0
    function C.lags(v, dt)                          -- if after a second the body does not face where it walks, it gets help
        if not v then late, help = 0, 0 return false end
        local z = C.tr2:call("get_AxisZ")
        local far = z.x * v.x + z.z * v.z < 0.5
        if help > 0 then help = far and help - dt or 0 return help > 0 end
        late = far and late + dt or 0
        if late < 1 then return false end
        late, help = 0, 1
        logs = logs + 1
        if logs <= 10 then log.info("player 2's body does not turn by itself: helping it; motions " .. moves()) end
        return true
    end
    local t, n = 0, 0
    function C.held_moves(held)                     -- for the log: how they move in a grab, and how player 1 does
        t = held and t + 1 or 0
        if n < 24 and (t == 8 or t == 60 or t == 150) and C.p2:call("get_IsJackFromEnemy") == true then n = n + 1 log.info(string.format("grab of player 2, frame %d: %s", t, moves())) end
        local own = C.p1 and C.p1:call("get_IsJackFromEnemy") == true
        C.held1 = own and (C.held1 or 0) + 1 or 0
        if (C.held1 == 8 or C.held1 == 60) and (C.held_n or 0) < 8 then
            C.held_n = (C.held_n or 0) + 1
            local m = obj(C.p1:call("get_Motion"))
            if m then log.info(string.format("grab of player 1, frame %d: %s", C.held1, C.layers(m))) end
        end
    end
end
C.stick_setup()
local function control()
    if not C.p2 then return end
    local b, lx, ly, rx, ry = 0, 0, 0, 0, 0
    if C.pad and not C.menu and not C.off2 then
        b = C.pad:call("get_Button") or 0
        local l, r = C.pad:call("get_AxisL"), C.pad:call("get_AxisR")
        lx, ly, rx, ry = l.x, l.y, r.x, __session.tilt(r.y)
        if C.down then b, lx, ly = 0, 0, 0 end         -- down: only the camera can move
    end
    local down = b & ~prev
    prev = b
    try("break_free", C.struggle, down)
    b, down = try("inventory", C.bag_keys, b, down) or b, C.keys_down or down
    if C.bag and C.bag.box then b, down, lx, ly, rx, ry = 0, 0, 0, 0, 0, 0 end      -- at the item box they stay still, as player 1 does
    if b ~= 0 and b ~= C.b_seen then C.b_seen = b C.nb = (C.nb or 0) + 1 if C.nb < 40 then log.info("button of player 2: " .. b) end end
    local dt = min(0.05, max(0.005, os.clock() - (C.t or os.clock())))
    C.t = os.clock()
    local held = C.p2:call("get_IsJack") == true        -- the game is in charge during a grab or a scenery animation
    if held then b, down, lx, ly = 0, 0, 0, 0 end
    lx, ly = C.stick(lx, ly)
    rx, ry = abs(rx) < 0.18 and 0 or rx, abs(ry) < 0.18 and 0 or ry
    if C.yaw then
        local aims = b & B.L2 ~= 0
        local k = __session.turn(aims and 1.3 or 2.6, aims)
        C.yaw = (C.yaw - rx * k * dt) % (2 * pi)
        local up, side = C.jump_step(rx ~= 0 or ry ~= 0)
        C.yaw = (C.yaw + side) % (2 * pi)
        C.pitch = max(-1.0, min(0.9, C.pitch + ry * k * 0.7 * dt + up))
    end
    local yaw = C.yaw or 0
    local m = min(1, sqrt(lx * lx + ly * ly))
    -- The arms come down while changing weapon: if it keeps aiming it stays with the motions of the previous weapon.
    C.tap = down                                    -- what was just pressed, for the passages with the Cross button
    -- Only a playable character has dodging, strafing and the quick turn (playable.lua).
    if down & B.R1 ~= 0 and not C.real and (C.dodges or 0) < 2 then
        C.dodges = (C.dodges or 0) + 1
        C.note = { s = C.T("ONLY THE PLAYABLE CHARACTER CAN DODGE (L3 + R3: OPTIONS)", "SOLO EL PERSONAJE JUGABLE ESQUIVA (L3 + R3: OPCIONES)"), t = C.n + 180 }
    end
    local hold = b & B.L2 ~= 0 and not (gun.ty and not gun.ok) and C.n >= (gun.calm or 0)
    C.hold = hold
    try("measure", measure)
    local fx, fz = sin(yaw), cos(yaw)
    if m > 0 then
        local dx, dz = fx * ly - fz * lx, fz * ly + fx * lx
        local l = sqrt(dx * dx + dz * dz)
        local v = Vector3f.new(dx / l, 0, dz / l)
        C.dir = v
        C.ctrl:call("setOverrideMoveDir", v)
        -- Nobody turns player 1's body: its own motions do, following the difference with the stick. It is only told where to
        -- face while aiming. When it was told all the time, the body and the motion fought each other and it moved in jerks.
        if hold then C.ctrl:call("setOverrideCharDir", Vector3f.new(fx, 0, fz))
        elseif C.lags(v, dt) then C.ctrl:call("setOverrideCharDir", v)
        else C.ctrl:call("set_IsOverrideCharDir", false) end
        C.jog = m > (C.jog and 0.6 or 0.75)
        C.order = hold and HOLD_WALK or (C.jog and JOG or MOVE)
    else
        C.dir, C.jog = nil, false
        C.lags(nil)
        C.ctrl:call("set_IsOverrideMoveDir", false)
        if hold then C.ctrl:call("setOverrideCharDir", Vector3f.new(fx, 0, fz)) else C.ctrl:call("set_IsOverrideCharDir", false) end
        C.order = hold and HOLD or IDLE
    end
    C.power = m
    C.act = (hold and b & B.R2 ~= 0) and ATTACK or 0
    if down & B.UP ~= 0 or (not C.armed and C.n % 15 == 0 and C.p2:call("get_isStarted") == true) then C.armed = true try("weapon", weapon) end
    if C.n % 15 == 0 then try("put weapon", weapon_step) end
    try("grip", grip_step)
    try("recoil", kick_step)
    try("look", point_at)
    local load = try("reload", C.reload, b, down)          -- while reloading or out of ammo, the trigger does not get through
    try("shot", trigger, load and b & ~B.R2 or b, load and down & ~B.R2 or down)
    if load then C.act = load end
    local swap = try("change weapon", C.swap, weapon_step)
    if swap then C.act = swap end
    try("items", C.items, down)
    try("hits", wounds)
    if C.n % 10 == 0 then try("grabbed", grabbed) end
    try("grab motions", C.held_moves, held)
    local p = C.tr2:call("get_Position")
    try("walk", C.walk, p, m > 0.5 and not hold and not jack and not C.down, dt)
    if C.n % 150 == 0 and (m > 0 or b ~= 0) and (C.nt or 0) < 80 then
        C.nt = (C.nt or 0) + 1
        try("state", function()
            local q = C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position")
            log.info(string.format("P2 %.2f %.2f %.2f, order %d/%d, walks %s, jogs %s, aims %s, hook %d of %d, before %s/%s, active %s; P1 %.2f %.2f %.2f; controllers held back %d", p.x, p.y, p.z, C.order, C.act,
                tostring(C.p2:call("get_IsWalk")), tostring(C.p2:call("get_IsJog")), tostring(C.p2:call("get_IsHold")), ran, C.any or 0, tostring(C.had), tostring(C.did), tostring(C.ord:call("get_Enabled")), q.x, q.y, q.z, blocked))
        end)
    end
end

---------------------------------------------------------------- second camera
local PLAIN = { ["System.Single"] = true, ["System.Boolean"] = true, ["System.Int32"] = true, ["System.UInt32"] = true, ["System.Byte"] = true, ["System.UInt16"] = true, ["System.Int16"] = true,
    ["via.vec2"] = true, ["via.vec3"] = true, ["via.vec4"] = true, ["via.Color"] = true }
local function plain(t)
    local n = t:get_full_name()
    if PLAIN[n] then return true end
    if n:find("ResourceHolder$") and not n:find("RenderTarget") then return true end
    local p = t:get_parent_type()
    return p ~= nil and p:get_full_name() == "System.Enum"
end
local PAIRS = {}
local function settings(td)                     -- the settings of a type: get_X with set_X and getX with setX, looked up only once
    local key = td:get_full_name()
    if PAIRS[key] then return PAIRS[key] end
    local out = {}
    while td and td:get_full_name() ~= "via.Component" do
        local get = {}
        for _, m in ipairs(td:get_methods()) do
            local n = m:get_name()
            if n:sub(1, 3) == "get" and m:get_num_params() == 0 then get[n:sub(4)] = m end
        end
        for _, m in ipairs(td:get_methods()) do
            local n = m:get_name()
            local g = n:sub(1, 3) == "set" and m:get_num_params() == 1 and get[n:sub(4)]
            local t = g and m:get_param_types()[1]
            if t and plain(t) then
                local tn = t:get_full_name()
                out[#out + 1] = { g, m, not tn:find("^via%.vec") and tn ~= "via.Color" and not tn:find("ResourceHolder$") }
            end
        end
        td = td:get_parent_type()
    end
    PAIRS[key] = out
    return out
end
local function copy(from, to)                   -- passes the common settings of one component to another of the same type
    local k, bad = 0, 0
    for _, a in ipairs(settings(from:get_type_definition())) do
        local ok = pcall(function()
            local v = a[1]:call(from)
            if v ~= nil then a[2]:call(to, v) k = k + 1 end
        end)
        if not ok then bad = bad + 1 end
    end
    return k, bad
end
local function follow(from, to)                 -- the game changes the exposure with the place: only what changed is passed
    for _, a in ipairs(settings(from:get_type_definition())) do
        if a[3] then
            local v = a[1]:call(from)
            if v ~= nil and v ~= a[1]:call(to) then a[2]:call(to, v) end
        end
    end
end
-- Ray tracing does not take two cameras: each ExperimentalRayTrace updates the skin of the same characters on its own
-- thread, without taking turns, and the game crashes. That is why only what is in the image list is copied.
local function rect(l, t, r, b)
    local v = ValueType.new(sdk.find_type_definition("via.Rect"))
    v:set_field("l", l + 0.0) v:set_field("t", t + 0.0) v:set_field("r", r + 0.0) v:set_field("b", b + 0.0)
    return v
end
local function main_camera()
    local v = native("get_MainView")
    local c = v and v:call("get_PrimaryCamera")
    local go = c and c:call("get_GameObject")
    if cam.go and (not go or addr(go) == addr(cam.go)) then
        if cam.mgo and cam.mgo:call("get_Valid") == true then return cam.mgo, cam.mcam, cam.mro end
        return nil
    end
    if not go then return nil end
    return go, c, comp(go, "via.render.RenderOutput")
end
-- Tested on the console: these effects look right when copied from the main camera. MotionBlur and DepthOfField are left out,
-- the only ones present when that half came out black or white. Left and right on player 2's D-pad change the picture.
local MODES = {
    { "full", { "SSAOControl", "SSSSSControl", "SubsurfaceSettings", "FXAA", "Fog", "SSRControl", "LightShaftFilterControl", "SoftBloom", "FFTBloom" } },
    { "simple", {} },
}
C.mode, C.modes = 1, #MODES
local function numbers(tag, c, ro)
    try("data " .. tag, function()
        local t = c:call("get_GameObject"):call("get_Transform")
        local p, q, r = t:call("get_Position"), t:call("get_Rotation"), ro:call("get_Region")
        log.info(string.format("%s: position %.2f %.2f %.2f, rotation %.3f %.3f %.3f %.3f, fov %s, near %s, far %s, aspect %s, type %s/%s", tag, p.x, p.y, p.z, q.x, q.y, q.z, q.w, tostring(c:call("get_FOV")),
            tostring(c:call("get_NearClipPlane")), tostring(c:call("get_FarClipPlane")), tostring(c:call("get_AspectRatio")), tostring(c:call("get_CameraType")), tostring(c:call("get_ProjectionType"))))
        log.info(string.format("%s: output %s, region %.2f %.2f %.2f %.2f, quality %s, scale %s, class %s, mode %s, interlaced %s, own %s, crop %s, manual aspect %s, dlss %s, scene %s", tag, tostring(ro:call("get_RenderOutputID")),
            r:get_field("l"), r:get_field("t"), r:get_field("r"), r:get_field("b"), tostring(ro:call("get_ImageQuality")), tostring(ro:call("get_HorizontalScreenScale")), tostring(ro:call("getOutputType")), tostring(ro:call("getRenderMode")),
            tostring(ro:call("get_Interleave")), tostring(ro:call("get_UseCustomSceneLayer")), tostring(ro:call("get_ClipingEnable")), tostring(ro:call("get_ManualAspectUse")), tostring(ro:call("get_UseDLSS")), tostring(ro:call("get_Cutscene"))))
    end)
end
local function build(mgo, mcam)
    local want = { ToneMapping = true, LDRPostProcess = true }
    for _, n in ipairs(MODES[C.mode][2]) do want[n] = true end
    local go = sdk.find_type_definition("via.GameObject"):get_method("create(System.String, via.Folder)"):call(nil, "re3coop_camara2", mgo:call("get_Folder"))
    cam.go = go:add_ref()
    cam.tr = go:call("get_Transform"):add_ref()
    local c = go:call("createComponent(System.Type)", sdk.typeof("via.Camera"))
    cam.c = c:add_ref()
    log.info(string.format("camera 2: settings %d, failures %d", copy(mcam, c)))
    local ro = go:call("createComponent(System.Type)", sdk.typeof("via.render.RenderOutput"))
    cam.ro = ro:add_ref()
    ro:call("set_RenderOutputID", 2)            -- 1 is the main camera for the game: it has to stay player 1's
    ro:call("set_Region", rect(0.5, 0, 1, 1))
    local all = mgo:call("get_Components")
    for _, x in ipairs(all and all:get_elements() or {}) do
        local n = x:get_type_definition():get_full_name()
        local s = n:match("^via%.render%.(%w+)$")
        if s and want[s] then
            try("camera " .. s, function()
                local y = go:call("createComponent(System.Type)", sdk.typeof(n))
                if y then log.info(string.format("camera 2: %s, settings %d, failures %d", s, copy(x, y))) end
                if y and s == "ToneMapping" then cam.tone = { x:add_ref(), y:add_ref() } end
            end)
        end
    end
    local pv = native("get_MainView"):call("get_PrimaryCamera")
    log.info("main camera after creating the second one: " .. tostring(pv and pv:call("get_GameObject"):call("get_Name")))
end
local rays = { t = 0, n = 0 }
local function rays_off()                       -- true when ray tracing is off and a few frames have gone by
    local m = sdk.get_managed_singleton("hikako.raytracing.RayTracingManager")
    local on = m ~= nil and m:call("get_IsRayTracingOn") == true
    if rays.on ~= on then rays.on = on log.info("ray tracing: " .. (on and "on" or "off")) end
    if on and C.n - rays.t > 60 then
        if rays.n < 3 then
            rays.t, rays.n = C.n, rays.n + 1
            log.info("turning ray tracing off")
            m:call("set_IsRayTracingOn", false)
        elseif not rays.told then
            rays.told = true
            log.info("@" .. C.T("Turn ray tracing off in Options, Graphics. The screen cannot be split with it on.", "Apagá el trazado de rayos en Opciones, Gráficos. Con eso prendido no se puede dividir la pantalla."))
        end
    end
    return not on and (rays.n == 0 or C.n - rays.t > 45)
end
function C.rays_back()                          -- without player 2 and without their camera: as the game had it
    if rays.n == 0 then return end
    local m = sdk.get_managed_singleton("hikako.raytracing.RayTracingManager")
    if m and m:call("get_IsRayTracingOn") ~= true then m:call("set_IsRayTracingOn", true) log.info("turning ray tracing back on") end
    rays = { t = 0, n = 0 }
end
local function interfaces()                     -- the game spreads its interface over outputs 1 and 2: with the screen split, all of it goes to player 1
    local sc = native("get_CurrentScene")
    local all, k = sc and sc:call("findComponents(System.Type)", sdk.typeof("via.gui.GUI")), 0
    for _, g in ipairs(all and all:get_elements() or {}) do
        if g:call("get_RenderOutputID") == 2 then
            local go = g:call("get_GameObject")
            if go and not tostring(go:call("get_Name")):find("^re3coop") then g:call("set_RenderOutputID", 1) k = k + 1 end
        end
    end
    if k > 0 and (C.ni or 0) < 10 then C.ni = (C.ni or 0) + 1 log.info("interfaces moved to player 1's half: " .. k) end
end
---------------------------------------------------------------- shape of the interface
-- The engine fits every interface to the size of the whole output, not to the part that is drawn: on half a screen everything
-- comes out at half its width. Each via.gui.GUI keeps the scales of each way of fitting in two tables (filled by 0x2711d40),
-- corrected here. Anchor points are not touched: whatever hangs from a corner stays in that corner.
local function shape_setup()     -- in its own function: Lua allows 200 locals per function
    local FITTED, FIT, SAFE, ANCHORS = 0x80, 0x90, 0x130, 0x1D0     -- via.gui.GUI: size of the output, scales, scales of the safe area, anchors
    local NODE_ALL, NODE_DIRTY, CHILD, NEXT = 0x4C, 0x4E, 0x118, 0x38       -- via.gui.PlayObject
    local VIEW_TYPE, VIEW_SIZE = 0x1D8, 0x1E0       -- via.gui.View: 0 = screen, 1 = in the world; size it was designed for
    local BIG, SMALL = 0.72, 0.5                    -- height that is kept: comfortable, and the one that always fits
    local FULL = { "Filter", "Fade", "Pillar", "Eyelid", "Danger", "Blood", "Background", "Movie" }     -- they cover the whole screen: left alone
    local hud = { list = {}, order = {}, at = 0, logged = 0, seen = {}, nodes = {}, known = {}, model = {}, icon = {} }     -- known: the height each interface got, by its name
    local function node(o, at)
        local q = o:read_qword(at)
        return q ~= 0 and sdk.to_managed_object(sdk.to_ptr(q)) or nil
    end
    local function is(o, t) return o:get_type_definition():is_a(t) end
    local function dirty(o, left)                   -- the same walk the engine does after filling the tables
        o:write_byte(NODE_DIRTY, o:read_byte(NODE_DIRTY) | 1)
        local c = is(o, "via.gui.Control") and node(o, CHILD)
        while c and left > 0 do
            left = left - 1
            if c:read_byte(NODE_ALL) & 8 ~= 0 then left = dirty(c, left) end
            c = node(c, NEXT)
        end
        return left
    end
    local function on_screen(g)
        if g:call("get_Valid") ~= true or g:call("get_Ready") ~= true then return end
        local v = g:call("get_View")
        if v and v:read_dword(VIEW_TYPE) == 0 and v:read_float(VIEW_SIZE) > 1 then return v end
    end
    local function name_of(g)
        local go = g:call("get_GameObject")
        return go and tostring(go:call("get_Name")) or "?"
    end
    local function factor(i, k)                     -- 0 to 2 stretch on purpose; 3 to 5 fit inside, 6 to 8 cover, 9 keeps the pixels
        if i < 3 then return 1, 1 elseif i >= 6 and i < 9 then return 2, 1 end
        return 2 * k, k
    end
    local function measure(h, v)                    -- with the comfortable size, would something leave the screen?
        local g, w = h.g, v:read_float(VIEW_SIZE)
        local notes, wide, left = {}, false, 120
        local function walk(o, anchor, depth)
            local c = node(o, CHILD)
            while c and left > 0 do
                left = left - 1
                if is(c, "via.gui.TransformObject") then
                    local a = anchor
                    if c:call("get_ResolutionAdjust") == true then
                        local n = c:call("get_ResAdjustAnchor")
                        if not a and n >= 0 and n <= 8 then a = g:read_float(ANCHORS + n * 16) end
                        if #notes < 6 then
                            local p = c:call("get_Position")
                            notes[#notes + 1] = string.format("%s:%d/%d/%d@%.0f,%.0f", tostring(c:call("get_Name")), c:call("get_ResAdjustCondition"), c:call("get_ResAdjustScale"), n, p.x, p.y)
                        end
                    elseif depth == 1 and #notes < 6 then
                        local p = c:call("get_Position")
                        notes[#notes + 1] = string.format("%s:not adjusted@%.0f,%.0f", tostring(c:call("get_Name")), p.x, p.y)
                    end
                    if a then
                        local x = c:call("get_GlobalPosition").x
                        local to = a + (x - a) * 2 * BIG
                        if x > 0 and x < w and (to < w * 0.02 and x > w * 0.02 or to > w * 0.98 and x < w * 0.98) then wide = true end
                    end
                    if depth < 5 and is(c, "via.gui.Control") then walk(c, a, depth + 1) end
                end
                c = node(c, NEXT)
            end
        end
        walk(v, nil, 1)
        h.k = wide and SMALL or BIG
        return notes
    end
    local function sane(g, v)                       -- the tables have to be the expected ones; otherwise nothing is written
        local w, t = v:read_float(VIEW_SIZE), v:read_float(VIEW_SIZE + 4)
        local ow, ot = g:read_float(FITTED), g:read_float(FITTED + 4)
        if not (ow >= 320 and ow <= 16384 and ot >= 200 and ot <= 16384 and w <= 16384 and t > 1 and t <= 16384) then return false end
        for _, m in ipairs({ { FIT + 144, w / ow }, { FIT + 148, t / ot }, { ANCHORS + 128, w }, { ANCHORS + 132, t }, { ANCHORS + 64, w / 2 } }) do
            if not (abs(g:read_float(m[1]) - m[2]) <= 0.01 * m[2]) then return false end
        end
        return true
    end
    -- The engine fills the tables of an interface right before drawing it, if the size it keeps is not the one of the output. What it
    -- puts there depends only on the output and on the size the interface was designed for, so a new one can be given the same as another.
    local ENTRIES = 29                              -- the scales (10), the ones of the safe area (10) and the anchors (9) are together, 16 bytes each
    local function design(v) return v:read_float(VIEW_SIZE) * 65536 + v:read_float(VIEW_SIZE + 4) end
    local function learn(g, v)                      -- keeps what the engine put there
        local key, m = design(v), { w = g:read_float(FITTED), t = g:read_float(FITTED + 4) }
        local old = hud.model[key]
        if old and old.w == m.w and old.t == m.t then return end
        for i = 0, ENTRIES - 1 do m[i] = { g:read_float(FIT + i * 16), g:read_float(FIT + i * 16 + 4) } end
        hud.model[key] = m
    end
    local function fill(g, v)                       -- one the engine has not got to yet
        local m = hud.model[design(v)]
        if not m then return false end
        for i = 0, ENTRIES - 1 do g:write_float(FIT + i * 16, m[i][1]) g:write_float(FIT + i * 16 + 4, m[i][2]) end
        g:write_float(FITTED, m.w) g:write_float(FITTED + 4, m.t)
        return true
    end
    local function shape(h, on)                     -- corrects the tables of an interface, or gives back the ones it had
        if h.off then return end
        local g, touched = h.g, false
        if on and h[3] and g:read_float(FIT + 48) == h[3][3] and g:read_float(FIT + 52) == h[3][4] then return end
        local v
        if on then v = on_screen(g) elseif g:call("get_Valid") == true then v = g:call("get_View") end
        if not v then return end
        if on and g:read_float(FITTED) <= 0 and not (hud.known[h.name] and fill(g, v)) then return end      -- the engine has not filled them yet
        if on and not h.k then
            local name = h.name
            if not sane(g, v) then
                h.off = true
                if not hud.seen[name] and hud.logged < 70 then
                    hud.seen[name], hud.logged = true, hud.logged + 1
                    log.info(string.format("interface %s: tables are not as expected, left alone; output %.0f x %.0f, design %.0f x %.0f, scales %.3f %.3f, corner %.0f %.0f", name, g:read_float(FITTED), g:read_float(FITTED + 4),
                        v:read_float(VIEW_SIZE), v:read_float(VIEW_SIZE + 4), g:read_float(FIT + 144), g:read_float(FIT + 148), g:read_float(ANCHORS + 128), g:read_float(ANCHORS + 132)))
                end
                return
            end
            local notes = hud.known[name] and { "as before" } or measure(h, v)
            h.k = hud.known[name] or h.k
            hud.known[name] = h.k
            h.quick = h.quick or name:find("Icon") ~= nil or name:find("ItemInfo") ~= nil or name:find("Resist") ~= nil
            for _, t in ipairs(FULL) do if name:find(t) then h.off = true end end
            if not hud.seen[name] and hud.logged < 70 then
                hud.seen[name], hud.logged = true, hud.logged + 1
                log.info(string.format("interface %s: %s, output %.0f x %.0f, design %.0f, scales %.2f %.2f, height %.2f; %s", name, h.off and "full screen, left alone" or "corrected",
                    g:read_float(FITTED), g:read_float(FITTED + 4), v:read_float(VIEW_SIZE), g:read_float(FIT + 48), g:read_float(FIT + 52), h.k, table.concat(notes, " ")))
            end
            if h.off then return end
        end
        if on and sane(g, v) then learn(g, v) end
        for t = 0, 1 do
            for i = 3, 9 do
                local at, n = (t == 0 and FIT or SAFE) + i * 16, t * 10 + i
                local x, y, m = g:read_float(at), g:read_float(at + 4), h[n]
                local same = m and x == m[3] and y == m[4]              -- what was written here is still there
                if on and not same then                                 -- never written, or the engine filled it again
                    local fx, fy = factor(i, h.k)
                    g:write_float(at, x * fx) g:write_float(at + 4, y * fy)
                    h[n] = { x, y, g:read_float(at), g:read_float(at + 4) }
                    touched = true
                elseif not on and m then
                    if same then g:write_float(at, m[1]) g:write_float(at + 4, m[2]) touched = true end
                    h[n] = nil
                end
            end
        end
        if touched then dirty(v, 400) end
    end
    -- What does not use the tables (no ResolutionAdjust), like the icons over things in the world: its panel is scaled around
    -- its own position. here: the panel may be in the corner; then what it has inside is scaled.
    local LOOSE = {
        { "offline.gui.EsResistActionBehavior", "PanelMain", here = true }, { "offline.gui.EsReticleBehavior", "<PanelMain>k__BackingField", here = true, centre = true },
        { "offline.gui.FloatIconBehavior", "PanelRoot" }, { "offline.gui.EsFloatIconItemInfoBehavior", "PanelMain" },
        { "offline.gui.ZombieFinishIconBehavior", "PanelRoot" }, { "offline.gui.CombatIconBehavior", "PanelMain" },
    }
    local function put(m, on)
        if m.o:call("get_Component") == nil then m.x = nil return end   -- it is no longer in any interface
        local s = m.o:call("get_Scale")
        local same = m.x and s.x == m.x and s.y == m.y
        if on and not same then
            m.ox, m.oy, m.oz = s.x, s.y, s.z
            m.o:call("set_Scale", Vector3f.new(s.x * 2 * BIG, s.y * BIG, s.z))
            s = m.o:call("get_Scale")
            m.x, m.y = s.x, s.y
        elseif not on and m.x then
            if same then m.o:call("set_Scale", Vector3f.new(m.ox, m.oy, m.oz)) end
            m.x = nil
        end
    end
    local function loose(on)
        for a, m in pairs(hud.nodes) do
            put(m, on)
            if not on then hud.nodes[a] = nil end
        end
    end
    local function adjusts(o, depth)                -- it, or something inside it, uses the tables
        if o:call("get_ResolutionAdjust") == true then return true end
        local c = depth > 0 and is(o, "via.gui.Control") and node(o, CHILD)
        for _ = 1, 40 do
            if not c then break end
            if is(c, "via.gui.TransformObject") and adjusts(c, depth - 1) then return true end
            c = node(c, NEXT)
        end
        return false
    end
    -- Player 2's X is drawn at the same height and size as player 1's. The game draws it at y = 720 in full
    -- screen; it ends closer to the point it was shrunk from.
    local function icon(o, g, own)
        local h, k, from = hud.list[addr(g)], 1, 720
        if own then
            for _, c in ipairs({ o, node(o, CHILD) }) do
                if own[addr(c)] then k, from = BIG, c:call("get_GlobalPosition").y break end
            end
        elseif h and h.k and not h.off then
            local a = o
            while a and is(a, "via.gui.TransformObject") and a:call("get_ResolutionAdjust") ~= true do a = a:call("get_Parent") end
            if not a or not is(a, "via.gui.TransformObject") then a = node(o, CHILD) end
            if a and is(a, "via.gui.TransformObject") and a:call("get_ResolutionAdjust") == true then
                local how, n = a:call("get_ResAdjustScale"), a:call("get_ResAdjustAnchor")
                if how == 0 or how == 2 then k = h.k end
                if n >= 0 and n <= 8 then from = g:read_float(ANCHORS + n * 16 + 4) end
            end
        end
        C.icon, C.icon_y = k, max(300, min(900, from + (720 - from) * k))
    end
    local function look(scene, t, was)
        local all = scene:call("findComponents(System.Type)", sdk.typeof(t[1]))
        for _, b in ipairs(all and all:get_elements() or {}) do
            local o = b and b:get_field(t[2])
            local g = o and o:call("get_Component")
            local v = g and on_screen(g)
            if v then
                local free, up = not adjusts(o, 2), o:call("get_Parent")
                while free and up and is(up, "via.gui.TransformObject") do
                    if up:call("get_ResolutionAdjust") == true then free = false end
                    up = up:call("get_Parent")
                end
                local p, got = o:call("get_Position"), 0
                local function take(c, depth)
                    local q = c:call("get_Position")
                    if t.here and abs(q.x) < 1 and abs(q.y) < 1 and depth > 0 and is(c, "via.gui.Control") then
                        local d = node(c, CHILD)
                        for _ = 1, 40 do
                            if not d then break end
                            if is(d, "via.gui.TransformObject") then take(d, depth - 1) end
                            d = node(d, NEXT)
                        end
                        return
                    end
                    if t.centre then            -- what is not in the middle would drift away from it
                        local w = c:call("get_GlobalPosition")
                        if abs(w.x - v:read_float(VIEW_SIZE) / 2) >= 40 or abs(w.y - v:read_float(VIEW_SIZE + 4) / 2) >= 40 then return end
                    end
                    hud.nodes[addr(c)] = was[addr(c)] or { o = c:add_ref() }
                    got = got + 1
                end
                if free then take(o, 2) end
                if not hud.seen[t[1]] then
                    hud.seen[t[1]] = true
                    log.info(string.format("%s (%s): panel %s at %.0f %.0f, %s, parts corrected %d", t[1]:match("[^.]+$"), name_of(g), tostring(o:call("get_Name")), p.x, p.y, free and "loose" or "uses the tables", got))
                end
                if t[1]:find("Resist") then icon(o, g, free and hud.nodes) end
            end
        end
    end
    local function find_loose(scene)
        local was = hud.nodes
        hud.nodes = {}
        for _, t in ipairs(LOOSE) do try("icon " .. t[1]:match("[^.]+$"), look, scene, t, was) end
        for a, m in pairs(was) do if not hud.nodes[a] then try("loose icon", put, m, false) end end
    end
    -- The icons over things and their labels are a new interface each time they appear. The game keeps the ones in use in two lists,
    -- which are read on every frame: a new one is given its tables, already corrected, before the engine draws it for the first time.
    local ICONS = { "FloatIconParentDictionary", "ZombieFinishIconParentDictionary" }
    local function adopt(g)                         -- an interface that may be new
        local a = addr(g)
        local h = hud.list[a]
        if not h then
            h = { g = g:add_ref(), name = name_of(g) }
            hud.list[a], hud.order[#hud.order + 1] = h, h
        end
        hud.known[h.name] = hud.known[h.name] or BIG
        h.quick = true
        if g:call("get_RenderOutputID") == 31 then g:call("set_RenderOutputID", 1) end
        return h
    end
    local function family(go, depth, out)           -- the interfaces of an icon: its own and the ones that hang from it
        local g = go and comp(go, "via.gui.GUI")
        if g then out[#out + 1] = adopt(g) end
        local t = go and depth > 0 and go:call("get_Transform")
        t = t and t:call("get_Child")
        for _ = 1, 12 do
            if not t then break end
            family(t:call("get_GameObject"), depth - 1, out)
            t = t:call("get_Next")
        end
        return out
    end
    function C.icons()                              -- on every frame with the screen split
        local m = single("gui.GUIMaster")
        for _, name in ipairs(m and ICONS or {}) do
            local d = m:get_field(name)
            local n, e = d and d:get_field("_count") or 0, d and d:get_field("_entries")
            for i = 0, e and n - 1 or -1 do         -- 24 bytes each from 0x20: two numbers, what it is on, and the icon, or 0 if the place is free
                local q = e:read_qword(0x30 + i * 24)
                local k = hud.icon[q]
                if q ~= 0 and not k then
                    local b = sdk.to_managed_object(sdk.to_ptr(q))
                    local go = b and b:call("get_GameObject")
                    k = go and family(go, 2, {}) or {}
                    if #k > 0 then
                        k.b = b:add_ref()           -- while it is held its address is not used for another one
                        hud.icon[q] = k
                        if (hud.found or 0) < 12 then
                            hud.found = (hud.found or 0) + 1
                            local names = {}
                            for j, h in ipairs(k) do names[j] = h.name .. (h.g:call("get_Ready") ~= true and " (loading)" or h.g:read_float(FITTED) > 0 and " (already drawn)" or "") end
                            log.info(string.format("new icon: %s, %d frames after splitting", table.concat(names, " + "), C.n - hud.since))
                        end
                    end
                end
                if q ~= 0 then
                    k.at = C.n
                    for _, h in ipairs(k) do shape(h, true) end
                end
            end
        end
        for q, k in pairs(hud.icon) do if k.at ~= C.n then hud.icon[q] = nil end end
    end
    local function fresh(scene)                     -- a label that does not hang from its icon, in case there is one
        local lone
        for _, k in pairs(hud.icon) do lone = lone or #k < 2 end
        local all = lone and scene:call("findComponents(System.Type)", sdk.typeof(LOOSE[4][1]))
        for _, b in ipairs(all and all:get_elements() or {}) do
            local go = b and b:call("get_GameObject")
            local g = go and comp(go, "via.gui.GUI")
            if g then shape(adopt(g), true) end
        end
    end
    function C.shape()                              -- on every frame with the screen split; a few at a time
        if not hud.on then hud.since = C.n end
        if C.n - hud.at >= 60 or not hud.on then
            hud.at, hud.on = C.n, true
            local scene = native("get_CurrentScene")
            local all, list = scene and scene:call("findComponents(System.Type)", sdk.typeof("via.gui.GUI")), {}
            hud.order = {}
            for _, g in ipairs(all and all:get_elements() or {}) do
                local id = g:call("get_RenderOutputID")
                local name = (id == 1 or id == 31) and g:call("get_RenderTarget") == nil and name_of(g)
                if name and not name:find("^re3coop") then
                    local a = addr(g)
                    list[a] = hud.list[a] or { g = g:add_ref(), name = name }
                    hud.order[#hud.order + 1] = list[a]
                end
            end
            for _, k in pairs(hud.icon) do          -- the icons in use stay, whatever the search says
                for _, h in ipairs(k) do
                    local a = addr(h.g)
                    if not list[a] then list[a], hud.order[#hud.order + 1] = h, h end
                end
            end
            hud.list, hud.i = list, 0
            if scene then try("icons", find_loose, scene) end
        end
        -- Right after splitting everything is wrong at once: what is already known is corrected in the first frames, the rest is measured little by little.
        if C.n - hud.since < 30 then
            local new = 24
            for _, h in ipairs(hud.order) do
                if h.k or hud.known[h.name] then try("interface", shape, h, true)
                elseif new > 0 and C.n - hud.since >= 5 then new = new - 1 try("interface", shape, h, true) end
            end
        else
            for _, h in ipairs(hud.order) do if h.quick then try("interface", shape, h, true) end end
            for _ = 1, min(8, #hud.order) do
                hud.i = hud.i % #hud.order + 1
                try("interface", shape, hud.order[hud.i], true)
            end
        end
        local here = native("get_CurrentScene")
        if here then try("new icons", fresh, here) end
        try("icons", loose, true)
    end
    function C.unshape()                            -- the full screen is back: everything as the game had it
        if not hud.on then return end
        hud.on = false
        for _, h in ipairs(hud.order) do try("interface", shape, h, false) end
        try("icons", loose, false)
    end
end
shape_setup()
local function whole(mro)                       -- the main camera takes the whole screen again
    C.unshape()
    mro:call("set_Region", rect(0, 0, 1, 1))
    mro:call("set_RenderOutputID", C.id0 or 31)
end
-- Player 1's camera zooms in while aiming. Player 2's uses the same angle, but only the one of when they are not aiming.
local zoom = { n = 0 }
local function lens(fov, aims)
    zoom.n = not aims and zoom.last and abs(fov - zoom.last) < 0.01 and zoom.n + 1 or 0
    zoom.last = fov
    -- The normal angle is the widest one. A narrower one may come from a grab or a scene: it is only taken if it lasts.
    if not zoom.base or fov > zoom.base or zoom.n >= (fov < zoom.base * 0.75 and 900 or 120) then zoom.base = fov end
    return zoom.base
end
local function split(on, menu)
    if on and menu and cam.go and cam.mode == C.mode then    -- with a menu open only the menu shows; camera 2 waits
        if not cam.on then return end
        local _, _, mro = main_camera()
        if not mro or cam.go:call("get_Valid") ~= true then return end
        cam.on, C.view = false, nil
        whole(mro)
        cam.ro:call("set_Region", rect(0, 0, 0, 0))
        cam.go:call("set_DrawSelf", false)
        log.info("menu open: full screen")
        return
    end
    if menu and not cam.go then return end
    if on and not (cam.go and cam.mode ~= C.mode) then
        local mgo, mcam, mro = main_camera()
        if not mro then return end
        if cam.go and cam.go:call("get_Valid") ~= true then cam, C.view = {}, nil log.info("camera 2 went away with the scene") end
        if cam.fail or not cam.go and (C.n < (C.wait or 0) or not rays_off()) then return end
        if not cam.go then
            cam.mode = C.mode
            local ok, e = pcall(build, mgo, mcam)
            if not ok then
                cam.fail = true
                log.info("ERROR camera 2: " .. tostring(e))
                log.info("@" .. C.T("The second camera could not be made. Please report it and attach the log.", "No se pudo armar la segunda cámara. Por favor, avisá y adjuntá el informe."))
                if cam.go then cam.go:call("set_DrawSelf", false) end
                return
            end
        end
        if not cam.mro then cam.mgo, cam.mcam, cam.mro = mgo:add_ref(), mcam:add_ref(), mro:add_ref() end
        local id = mro:call("get_RenderOutputID")
        if id ~= 1 then
            if not C.id0 then C.id0 = id log.info("original output of the main camera: " .. tostring(id)) end
            mro:call("set_RenderOutputID", 1)
        end
        if mro:call("get_Region"):get_field("r") > 0.6 then mro:call("set_Region", rect(0, 0, 0.5, 1)) end
        cam.c:call("set_NearClipPlane", mcam:call("get_NearClipPlane")) cam.c:call("set_FarClipPlane", mcam:call("get_FarClipPlane"))
        cam.fov = lens(mcam:call("get_FOV"), C.p1:call("get_IsHold") == true or C.p1:call("get_IsJack") == true)
        if not cam.on or C.n % 60 == 0 then try("interfaces", interfaces) end
        C.shape()
        if cam.tone and C.n % 10 == 0 then try("tones", follow, cam.tone[1], cam.tone[2]) end
        if not cam.on then
            cam.on, C.view, cam.since = true, 0.5, C.n
            cam.ro:call("set_Region", rect(0.5, 0, 1, 1))
            cam.go:call("set_DrawSelf", true)
            log.info("screen split, picture " .. C.mode .. ": " .. MODES[C.mode][1])
            cam.show = C.n + 40
        end
        if cam.show and C.n > cam.show then cam.show = nil numbers("camera 1", mcam, mro) numbers("camera 2", cam.c, cam.ro) end
    elseif cam.go then
        cam.on, C.view = false, nil
        local _, _, mro = main_camera()
        if mro then whole(mro) end
        if cam.go:call("get_Valid") == true then cam.ro:call("set_Region", rect(0, 0, 0, 0)) cam.go:call("set_DrawSelf", false) end
        log.info("full screen")
        if cam.go:call("get_Valid") == true then sdk.find_type_definition("via.GameObject"):get_method("destroy"):call(nil, cam.go) end
        cam = {}
        C.wait = C.n + 30
    end
end
-- If there is a wall between the character and its camera, the camera moves closer. It uses the same ray the character looks for walls with.
local wall = { k = 1 }
function C.ray(x, y, z, dx, dy, dz)              -- the scenery on the way, up to 20 centimetres beyond: what it is, how far, out of how much, and where
    if not wall.filter then
        local h = single("camera.CameraSystem"):get_field("AsyncCastHandleTerrain")        -- the scenery filter of player 1's camera
        local f = h and h:get_field("_FilterInfo")
        wall.filter = f and f:add_ref()
        if f then log.info(string.format("wall filter: layer %s, mask %x", tostring(f:call("get_Layer")), f:call("get_MaskBits")))
        elseif C.n > (wall.told or 600) then wall.told = math.huge log.info("no wall filter") end
    end
    local who = C.p2 or C.p1                        -- before player 2 is there, player 1's
    local w = wall.filter and who and who:call("get_WallHitChecker")
    local l = sqrt(dx * dx + dy * dy + dz * dz)
    if not w or l < 0.05 then return end
    local m = (l + 0.2) / l
    local h = w:call("castRay(via.vec3, via.vec3, via.physics.FilterInfo)", Vector3f.new(x, y, z), Vector3f.new(x + dx * m, y + dy * m, z + dz * m), wall.filter)
    local q = h and h:get_field("Position")
    if q then return h, sqrt((q.x - x) ^ 2 + (q.y - y) ^ 2 + (q.z - z) ^ 2), l, q end
end
local function free_part(x, y, z, dx, dy, dz)   -- how much of the camera's arm is free, from 0 to 1
    if wall.off then return 1 end
    local ok, e = pcall(function()
        local h, d, l = C.ray(x, y, z, dx, dy, dz)
        if not h then return 1 end
        if (wall.n or 0) < 8 and C.n > (wall.t or 0) then wall.n, wall.t = (wall.n or 0) + 1, C.n + 120 log.info(string.format("wall at %.2f m of %.2f", d, l)) end
        return max(0.15, min(1, (d - 0.2) / l))
    end)
    if ok then return e end
    wall.off = true
    log.info("camera without wall check: " .. tostring(e))
    return 1
end
function C.facing(fx, fy, fz)                    -- the turn of a camera that looks that way
    local a, b = math.atan(fx * C.sign, fz * C.sign) / 2, -math.asin(max(-1, min(1, fy * C.sign))) / 2
    return Quaternion.new(cos(a) * cos(b), cos(a) * sin(b), sin(a) * cos(b), -sin(a) * sin(b))
end
local function aim_camera()
    if not cam.on or not C.tr2 then return end
    if not C.sign then                          -- where a camera looks: compared with player 1's
        local go = main_camera()
        if not go then return end
        local d, z = single("camera.CameraSystem"):call("get_CameraDirection"), go:call("get_Transform"):call("get_AxisZ")
        local k = d.x * z.x + d.y * z.y + d.z * z.z
        C.sign = k > 0 and 1 or -1
        log.info(string.format("the camera looks towards %s Z (%.2f)", C.sign > 0 and "+" or "-", k))
    end
    if not C.yaw then
        local d = single("camera.CameraSystem"):call("get_CameraDirection")
        C.yaw, C.pitch = math.atan(d.x, d.z), -0.12
    end
    local p = C.tr2:call("get_Position")
    local cp = cos(C.pitch)
    local fx, fy, fz = sin(C.yaw) * cp, sin(C.pitch), cos(C.yaw) * cp
    local rx, rz = -cos(C.yaw), sin(C.yaw)
    -- Where the game would have it, with the settings of their own character (camera.lua). Without them, over the shoulder.
    local e, x, y, z, dx, dy, dz = C.real and C.eye and C.eye.step(C.facing(fx, fy, fz), C.yaw, fx, fy, fz, p) or nil, p.x, p.y + 1.5, p.z, 0, 0, 0
    if e then x, y, z, dx, dy, dz = e.ax, e.ay, e.az, e.x - e.ax, e.y - e.ay, e.z - e.az
    else
        local want, side = C.hold and 1.05 or 2.1, 0.42
        C.dist = (C.dist or want) + (want - (C.dist or want)) * 0.18
        dx, dy, dz = rx * side - fx * C.dist, -fy * C.dist, rz * side - fz * C.dist
    end
    local k = free_part(x, y, z, dx, dy, dz)
    wall.k = k < wall.k and k or wall.k + (k - wall.k) * (e and C.eye.away() or 0.12)      -- it moves closer at once and away slowly
    C.view2 = { x = x + dx * wall.k, y = y + dy * wall.k, z = z + dz * wall.k, fx = fx, fy = fy, fz = fz }
    local v, q = C.view2, C.shake_step()
    if q then                                   -- the shake of the shot moves what is seen, not where it aims
        v = { x = v.x + rx * q[1] + fx * q[3], y = v.y + q[2] + fy * q[3], z = v.z + rz * q[1] + fz * q[3] }
        local yaw, pitch = C.yaw + q[5], C.pitch + q[4]
        fx, fy, fz = sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)
    end
    cam.tr:call("set_Position", Vector3f.new(v.x, v.y, v.z))
    cam.tr:call("set_Rotation", C.facing(fx, fy, fz))
    C.fov2 = e and e.fov or cam.fov
    if C.fov2 then cam.c:call("set_FOV", C.fov2) end
end

---------------------------------------------------------------- feet
-- Feet are placed by via.motion.IkLeg: it casts rays to the ground and raises them to whatever they touch. The game sets it up
-- differently for a companion, seen from afar, and for the player. The differences are logged and player 2 gets player 1's settings.
local LEGS = { "via.motion.IkLeg", "via.motion.IkLeg2" }
local FEET = {}
for n in ([[GroundContactUpDistance GroundContactDownDistance GroundFilter GroundDetailFilter WallLimitAngle FootRollLimit GroundAdjustTwoRayCast
    SkipIkIfNoHitDetail RayCastInterval RayCastSkipByDistance RayCastSkipDistance RayCastSkipDetail AdjustFootDamping AdjustFootBottomRate
    AdjustFootUpwardRate AdjustFootContactUpwardRate ForceContactUpwardAdjust AdjustFootRotRate DistanceLimitRate CenterDampingRate
    CenterAdjustRate CenterAdjustUpwardRate FootLockInterpolationFrame FootSkipFrame]]):gmatch("%S+") do FEET[n] = true end
local step = { t = 0, k = 0 }
local function show(v) return obj(v) and string.format("%x", addr(v)) or tostring(v) end
local function near(a, b)
    if obj(a) and obj(b) then return addr(a) == addr(b) end
    return a == b or type(a) == "number" and type(b) == "number" and abs(a - b) < 1e-4
end
local function other(from, to, tag)             -- logs how two components of the same kind differ
    local d = {}
    for _, a in ipairs(settings(from:get_type_definition())) do
        local v, w = a[1]:call(from), a[1]:call(to)
        local n = a[1]:get_name():gsub("^get_?", "")
        if type(v) ~= "userdata" or n:find("Filter$") then
            if not near(v, w) then d[#d + 1] = n .. " " .. show(v) .. "/" .. show(w) end
        end
    end
    if #d == 0 then log.info(tag .. ": the same for both players") end
    for i = 1, #d, 8 do log.info(tag .. ", player 1/player 2: " .. table.concat(d, ", ", i, min(i + 7, #d))) end
end
local function feet()
    if not C.p2 or C.p2:call("get_isStarted") ~= true then return end
    local a, b = C.p1:call("get_GameObject"), C.p2:call("get_GameObject")
    step.k = step.k + 1
    if step.k == 1 then
        for _, t in ipairs({ N .. "IkController", N .. "PressController" }) do
            local x, y = comp(a, t), comp(b, t)
            if x and y then try("feet", other, x, y, t) end
        end
    end
    for _, t in ipairs(LEGS) do
        local x, y = comp(a, t), comp(b, t)
        if step.k == 1 then log.info(string.format("%s: player 1 %s, player 2 %s", t, tostring(x ~= nil), tostring(y ~= nil))) end
        if x and y then
            local first, k = not step[t], 0
            if first then step[t] = true other(x, y, t) end
            for _, s in ipairs(settings(x:get_type_definition())) do
                local n = s[1]:get_name():gsub("^get_?", "")
                if FEET[n] and (first or not n:find("Filter$")) then
                    local v = s[1]:call(x)
                    -- the distance is measured from player 1's camera
                    if n == "RayCastSkipByDistance" then v = false end
                    if v ~= nil and not near(v, s[1]:call(y)) then s[2]:call(y, v) k = k + 1 end
                end
            end
            if k > 0 and (step.told or 0) < 6 then step.told = (step.told or 0) + 1 log.info("foot settings given to player 2: " .. k) end
        end
        if t == LEGS[1] then step.legs = { x and x:add_ref(), y and y:add_ref() } end
    end
end
-- For the log: how far the feet rise over the spot they stand on and which is the sharpest jump from one frame to the next.
local function measure_feet()
    if (step.logs or 0) >= 24 then return end
    step.m = step.m or {}
    for i = 1, 2 do
        local c, leg = i == 1 and C.p1 or C.p2, step.legs and step.legs[i]
        local m = step.m[i]
        if not alive(c) then return end
        if m and m.id ~= addr(c) then m = nil end
        if leg and not m then
            local tr = c:call("get_GameObject"):call("get_Transform")
            m = { id = addr(c), tr = tr:add_ref(), high = 0, jump = 0, n = 0, joints = {} }
            for _, g in ipairs({ "get_LeftFootJointName", "get_RightFootJointName" }) do
                local n = leg:call(g)
                local j = n and tr:call("getJointByName", n)
                if j then m.joints[#m.joints + 1] = j:add_ref() end
            end
            step.m[i] = m
        end
        if m then
            local r = m.tr:call("get_Position").y
            for k, j in ipairs(m.joints) do
                local h = j:call("get_Position").y - r
                m.high = max(m.high, h)
                if m[k] then
                    local d = abs(h - m[k])
                    m.jump = max(m.jump, d)
                    if d > 0.08 then m.n = m.n + 1 end
                end
                m[k] = h
            end
        end
    end
    step.t = step.t + 1
    if step.t >= 900 then
        step.t, step.logs = 0, (step.logs or 0) + 1
        local a, b = step.m[1], step.m[2]
        if a and b then
            log.info(string.format("feet in 15 s: player 1 height %.2f m, jump %.3f, sudden %d; player 2 height %.2f m, jump %.3f, sudden %d", a.high, a.jump, a.n, b.high, b.jump, b.n))
            for _, m in ipairs({ a, b }) do m.high, m.jump, m.n = 0, 0, 0 end
        end
    end
end

---------------------------------------------------------------- hearing
-- The game listens from a single place, player 1's camera: player 2's weapon sounds far away, from one side or muffled
-- by a wall. With the screen split it listens from a point between both cameras, not too far from the first.
local EAR = N .. "SoundListenerController"
local AWAY = 3                                  -- metres, at most
local ear = { list = {}, x = 0, y = 0, z = 0 }
local function find_ears()                      -- there are several of these components and nobody knows which one rules: all of them are moved
    local sc, main = native("get_CurrentScene"), main_camera()
    local all, old = sc and sc:call("findComponents(System.Type)", sdk.typeof(EAR)), {}
    for _, e in ipairs(ear.list) do old[e.id] = e end
    ear.list = {}
    for _, c in ipairs(all and main and all:get_elements() or {}) do
        local go = c:get_type_definition():get_full_name() == EAR and c:call("get_GameObject")
        if go and addr(go) ~= addr(main) then
            local e = old[addr(c)] or { id = addr(c), go = go:add_ref(), tr = go:call("get_Transform"):add_ref(), x = 0, y = 0, z = 0 }
            ear.list[#ear.list + 1] = e
            if not old[e.id] and (ear.names or 0) < 9 then
                ear.names = (ear.names or 0) + 1
                local w = c:get_field("Listener")
                local p = e.tr:call("get_Position")
                log.info(string.format("ear %d: %s, type %s, listener %s, position %.1f %.1f %.1f, active %s", #ear.list, tostring(go:call("get_Name")), tostring(c:get_field("ListenerType")),
                    tostring(w and w:call("getListenerIndex") or nil), p.x, p.y, p.z, tostring(c:call("get_Enabled"))))
            end
        end
    end
    if #ear.list == 0 and not ear.told then ear.told = true log.info("ear: no listening point of its own found, left alone") end
end
local function shift(ax, ay, az, bx, by, bz)     -- from a towards b: half the way, up to a limit
    local x, y, z = bx - ax, by - ay, bz - az
    local d = sqrt(x * x + y * y + z * z)
    local k = d > 0 and min(0.5, AWAY / d) or 0
    return x * k, y * k, z * k
end
local function hear(e, v)
    local p = e.tr:call("get_Position")
    local base, l = { x = p.x, y = p.y, z = p.z }, e.last
    -- if the game did not move it in this frame, what is read is what was written in the previous one
    if l and abs(l.x - p.x) + abs(l.y - p.y) + abs(l.z - p.z) < 1e-3 then base = l.base end
    local x, y, z = shift(base.x, base.y, base.z, v.x, v.y, v.z)
    e.x, e.y, e.z = e.x + (x - e.x) * 0.1, e.y + (y - e.y) * 0.1, e.z + (z - e.z) * 0.1
    e.last = { x = base.x + e.x, y = base.y + e.y, z = base.z + e.z, base = base }
    e.tr:call("set_Position", Vector3f.new(e.last.x, e.last.y, e.last.z))
end
local function listen()
    if not cam.on or not C.view2 or not C.p2 then ear.list = {} return end
    if C.n % 120 == 0 or #ear.list == 0 and C.n % 15 == 0 then find_ears() end
    for i = #ear.list, 1, -1 do
        local e = ear.list[i]
        if e.go:call("get_Valid") == true then hear(e, C.view2) else table.remove(ear.list, i) end
    end
    if #ear.list > 0 and gun.shots ~= ear.shots and (ear.logs or 0) < 12 and C.n - (ear.at or -99) > 30 and gun.ok and gun.arm and alive(gun.arm) then
        ear.shots, ear.at, ear.logs = gun.shots, C.n, (ear.logs or 0) + 1
        local g = gun.arm:call("get_GameObject"):call("get_Transform"):call("get_Position")
        local d = {}
        for i, e in ipairs(ear.list) do d[i] = string.format("%.1f", sqrt((g.x - e.last.x) ^ 2 + (g.y - e.last.y) ^ 2 + (g.z - e.last.z) ^ 2)) end
        log.info("ear: player 2's weapon sounds at " .. table.concat(d, ", ") .. " m")
    end
end

---------------------------------------------------------------- sound of the weapons
-- Animations carry the sounds of the weapon and WwiseWeaponMotionSequence plays them on the main weapon, but always on player
-- 1's: getMainWeaponForMotionSequence does not look at whose animation it is. While player 2's step runs, the answer is
-- player 2's weapon.
local SEQ, FSM = N .. "WwiseWeaponMotionSequence", N .. "WwiseWeaponMotionFsmTrigger"
local voice = { asked = 0 }
local function mine() return gun.ok and gun.arm and alive(gun.arm) and gun.arm or nil end
sdk.hook(sdk.find_type_definition(SEQ):get_method("lateUpdate"), function(args)
    local id = thread.get_id()
    if voice.seq and sdk.to_int64(args[2]) == voice.seq then voice.who = id elseif voice.who == id then voice.who = nil end
end, function(ret)
    if voice.who == thread.get_id() then voice.who = nil end
    return ret
end)
sdk.hook(sdk.find_type_definition(N .. "EquipmentManager"):get_method("getMainWeaponForMotionSequence"), nil, function(ret)
    if not voice.who or voice.who ~= thread.get_id() then return ret end
    voice.asked = voice.asked + 1
    local a = mine()
    if voice.asked <= 12 then log.info("sound of player 2's animation, frame " .. C.n .. ", with its weapon " .. tostring(a ~= nil)) end
    return sdk.to_ptr(a and addr(a:call("get_GameObject")) or 0)
end)
sdk.hook(sdk.find_type_definition(FSM):get_method("getWeaponWwiseContainer"), function(args)
    thread.get_hook_storage().fsm = voice.fsm and sdk.to_int64(args[2]) == voice.fsm
end, function(ret)
    if not thread.get_hook_storage().fsm then return ret end
    local a = mine()
    return sdk.to_ptr(a and addr(a:call("get_ContainerApp")) or 0)
end)
local function noises(go)                       -- for the log: which sound components an object has
    local t, all = {}, go:call("get_Components")
    for _, c in ipairs(all and all:get_elements() or {}) do
        local n = c:get_type_definition():get_full_name()
        if n:find("Wwise") then t[#t + 1] = n:match("[^.]+$") end
    end
    return table.concat(t, " ")
end
local function voices()                         -- once a second: who each component belongs to
    if not C.p2 or not C.p1 or C.p2:call("get_isStarted") ~= true then voice.seq, voice.fsm = nil, nil return end
    local go = C.p2:call("get_GameObject")
    local s, f = comp(go, SEQ), comp(go, FSM)
    if voice.id ~= addr(go) then
        voice.id = addr(go)
        local a = C.p1:call("get_GameObject")
        log.info("sound, player 1: " .. noises(a))
        log.info("sound, player 2: " .. noises(go))
        if not s and comp(a, SEQ) then
            s = go:call("createComponent(System.Type)", sdk.typeof(SEQ))
            log.info("player 2 did not have the sound of the weapon animations: added " .. tostring(s ~= nil))
        end
    end
    voice.seq, voice.fsm = s and addr(s), f and addr(f)
    local w = mine()
    if w and voice.arm ~= addr(w) then
        voice.arm = addr(w)
        log.info("sound, player 2's weapon: " .. noises(w:call("get_GameObject")) .. ", sound box " .. tostring(w:call("get_ContainerApp") ~= nil))
    end
end

---------------------------------------------------------------- noise of the shot
-- The game plays the shot by sending a tag (group and name) to a component of the body, WwiseTagWeaponTrigger_v2, which looks it
-- up in its table and plays it on the weapon. Companions do not have it. Player 2 gets one, with player 1's table.
-- If nothing reaches it even so, each shot repeats what was seen in player 1's shots.
local HAND, TAG = N .. "WwiseTagWeaponTrigger_v2", N .. "WwiseTagTrigger_v2"
local SHOT = "setTag(System.String, System.String, System.UInt32, System.UInt32)"
heard.at, heard.log, heard.know, heard.total, heard.shots1, heard.logs, heard.names, heard.last, heard.ids = {}, {}, {}, {}, 0, 0, {}, 0, {}
local WAY = { "player 1's tag", "player 1's sound", "the name in the table" }
local function text(v)
    v = type(v) == "userdata" and v:call("ToString()") or v
    return type(v) == "string" and v or nil
end
local function note(who, where, key, e)
    local l = heard.log
    e.n, e.who, e.where, e.key = C.n, who, where, key
    l[#l + 1] = e
    if #l > 60 then table.remove(l, 1) end
    if who == 1 and where ~= "body" then heard.total[key] = (heard.total[key] or 0) + 1 end
end
local function on_tag(args)
    local a = heard.at[sdk.to_int64(args[2])]
    if not a or heard.own then return end
    try("tag", function()
        local g, n = sdk.to_int64(args[5]) & 0xFFFFFFFF, sdk.to_int64(args[6]) & 0xFFFFFFFF
        for h, i in pairs({ [g] = 3, [n] = 4 }) do
            if not heard.names[h] then heard.names[h] = text(sdk.to_managed_object(args[i])) end
        end
        local from = a.who == 1 and a.o:call("getTagHash", g) or 0
        note(a.who, a.where, "tag " .. a.where .. " " .. (heard.names[g] or g) .. "=" .. (heard.names[n] or n), { g = g, name = n, from = from })
    end)
end
for _, t in ipairs({ HAND, TAG }) do sdk.hook(sdk.find_type_definition(t):get_method(SHOT), on_tag) end
sdk.hook(sdk.find_type_definition(N .. "WwiseContainerApp"):get_method("onTriggered"), function(args)
    local a = heard.at[sdk.to_int64(args[2])]
    if not a then return end
    try("sound made", function()
        local r = obj(sdk.to_managed_object(args[4]))
        local id = r and r:call("get_TriggerId") or sdk.to_int64(args[5]) & 0xFFFFFFFF
        note(a.who, a.where, "sound " .. a.where .. " " .. id, { id = id })
    end)
end)
local function rows(o, f)                       -- walks through the table of a component
    each(o and obj(o:get_field("TagGroupList")), function(g)
        each(obj(g:get_field("TagTriggerList")), function(t) f(text(g:call("get_TagGroup")), t) end)
    end)
end
local function size(o) local l = o and obj(o:get_field("TagGroupList")) return l and l:call("get_Count") or 0 end
local function looks_shot(s)
    s = (s or ""):lower()
    return (s:find("shot") or s:find("shoot") or s:find("fire")) and not (s:find("empty") or s:find("dry") or s:find("end") or s:find("stop") or s:find("shell")) and true or false
end
local function describe(name, o)                -- for the log: the rows that look like firing
    local all, some = 0, {}
    rows(o, function(g, t)
        all = all + 1
        local from, to, tr = text(t:call("get_TagFrom")), text(t:call("get_TagTo")), text(t:call("get_TriggerName"))
        if #some < 16 and (looks_shot(tr) or looks_shot(to)) then
            local cond = {}
            each(obj(t:get_field("CondtionSettingList")), function(c)
                local u, w = obj(c:get_field("UserData")), {}
                each(u and obj(u:get_field("ConditionNameList")), function(v) if #w < 4 then w[#w + 1] = tostring(text(v)) end end)
                cond[#cond + 1] = tostring(u and text(u:get_field("ConditionGroup"))) .. "=" .. table.concat(w, "/")
            end)
            some[#some + 1] = string.format("%s: %s>%s sounds %s (%s)", tostring(g), tostring(from), tostring(to), tostring(tr), table.concat(cond, ", "))
        end
    end)
    log.info(string.format("table of %s: %d rows, %d for shots", name, all, #some))
    for i = 1, #some, 3 do log.info("  " .. table.concat(some, " | ", i, math.min(#some, i + 2))) end
end
local function conditions(o)                    -- who it is and which weapon they carry, going by the component
    local t, d = {}, {}
    each(o and obj(o:get_field("ConditionElementList")), function(c)
        local g, n = text(c:get_field("ConditionGroup")), text(c:get_field("ConditionName"))
        if g and n then t[g] = n d[#d + 1] = g .. "=" .. n end
    end)
    return t, table.concat(d, " ")
end
local WTYPE
local function weapon_name(ty)
    if not WTYPE then
        WTYPE = {}
        for _, f in ipairs(sdk.find_type_definition(N .. "EquipmentDefine.WeaponType"):get_fields()) do
            local v = f:is_static() and f:get_data(nil)
            if type(v) == "number" then WTYPE[v] = f:get_name() end
        end
    end
    return WTYPE[ty]
end
local function mirror(from, to, ty1, ty2)       -- gives player 2's component the conditions it lacks
    local a, b = conditions(from), conditions(to)
    local w1, w2 = weapon_name(ty1), weapon_name(ty2)
    for g, n in pairs(a) do
        if w1 and w2 and n:upper() == w1 then n = n == w1 and w2 or w2:lower() end
        if b[g] == nil or (w2 and n:upper() == w2 and b[g] ~= n) then to:call("setCondition", g, n) end
    end
end
local function ears_on()                        -- once a second: which components to watch
    if not C.p2 or not C.p1 or C.p2:call("get_isStarted") ~= true then heard.at, heard.gun1, heard.hand = {}, nil, nil return end
    local at, g1, g2 = {}, C.p1:call("get_GameObject"), C.p2:call("get_GameObject")
    local function add(o, who, where) if obj(o) and not at[addr(o)] then at[addr(o)] = { who = who, where = where, o = o:add_ref() } end return obj(o) end
    local e1 = obj(C.p1:call("get_Equipment"))
    local w1, w2 = e1 and obj(e1:call("get_EquipWeapon")), mine()
    local h1, h2 = add(comp(g1, HAND), 1, "hand"), comp(g2, HAND)
    if h1 and not h2 and heard.made ~= addr(g2) then
        heard.made = addr(g2)
        h2 = obj(g2:call("createComponent(System.Type)", sdk.typeof(HAND)))
        if h2 then h2:set_field("UserDataList", h1:get_field("UserDataList")) end
        log.info("giving player 2 the part that makes shots sound: " .. tostring(h2 ~= nil))
    elseif h1 and h2 and size(h2) == 0 and size(h1) > 0 and (heard.loads or 0) < 3 then
        heard.loads = (heard.loads or 0) + 1
        h2:call("loadFromUserData")
    end
    add(h2, 2, "hand")
    heard.hand = obj(h2)
    add(comp(g1, TAG), 1, "body") add(comp(g1, N .. "WwiseContainerApp"), 1, "body")
    add(comp(g2, TAG), 2, "body") add(comp(g2, N .. "WwiseContainerApp"), 2, "body")
    local t1, t2
    if w1 then
        local g = w1:call("get_GameObject")
        t1 = add(comp(g, TAG), 1, "weapon") add(comp(g, N .. "WwiseContainerApp"), 1, "weapon")
    end
    if w2 then
        local g = w2:call("get_GameObject")
        t2 = add(comp(g, TAG), 2, "weapon") add(comp(g, N .. "WwiseContainerApp"), 2, "weapon")
    end
    heard.at, heard.gun1, heard.tag2 = at, w1 and addr(w1), t2
    local ty1, ty2 = C.p1:call("get_EquipWeaponType"), gun.ty
    if h1 and h2 and size(h2) > 0 then mirror(h1, h2, ty1, ty2) end
    if t1 and t2 then mirror(t1, t2, ty1, ty2) end
    if w2 and h2 and size(h2) > 0 and heard.seen ~= addr(w2) then
        heard.seen, heard.way, heard.tries, heard.pick, heard.good, heard.bad, heard.mute = addr(w2), nil, 0, nil, 0, 0, nil
        if not heard.shown then
            heard.shown = true
            describe("player 1's shot", h1)
            describe("player 1's weapon", t1)
        end
        describe("player 2's weapon", t2)
        local _, a = conditions(h1) local _, b = conditions(h2) local _, c = conditions(t1) local _, d = conditions(t2)
        log.info("conditions, body: " .. a .. " // " .. b)
        log.info("conditions, weapon: " .. c .. " // " .. d)
        log.info(string.format("player 2's part: %d groups (player 1 has %d), ready %s", size(h2), size(h1), tostring(h2:get_field("IsReady"))))
    end
end
local function learn()                          -- 4 frames after a shot of player 1: what sounded and which tags there were
    local f, keys, d = heard.fired, {}, {}
    if not f or C.n < f + 4 then return end
    heard.fired = nil
    heard.shots1 = heard.shots1 + 1
    for _, e in ipairs(heard.log) do
        if e.who == 1 and e.n >= f - 1 and not keys[e.key] then
            keys[e.key] = true
            d[#d + 1] = e.key
            local k = heard.know[e.key] or { hits = 0, e = e, seen = heard.total[e.key] or 0 }
            k.hits, heard.know[e.key] = k.hits + 1, k
        end
    end
    if heard.way == 3 and not heard.again then heard.again, heard.way = true, nil end     -- now there is something to copy from
    if heard.shots1 <= 4 then log.info("shot " .. heard.shots1 .. " of player 1: " .. (#d > 0 and table.concat(d, ", ") or "no sound seen")) end
end
local function known(kind)                      -- what goes with almost every shot of player 1 and hardly ever shows up alone
    local t = {}
    for key, k in pairs(heard.know) do
        local extra = (heard.total[key] or 0) - k.seen + 1
        if k.e[kind] and k.e.where ~= "body" and k.hits >= heard.shots1 * 0.6 and k.hits >= extra * 0.5 then t[#t + 1] = k.e end
    end
    table.sort(t, function(a, b) return a.n < b.n or a.n == b.n and a.key < b.key end)
    return t
end
local function box2() local w = mine() return w and obj(w:call("get_ContainerApp")) end
local function picked()                         -- last resort: a firing sound that exists in the weapon
    if heard.pick == nil then
        heard.pick = false
        local b = box2()
        for _, o in ipairs({ heard.tag2 or false, heard.hand or false }) do
            rows(o or nil, function(_, t)
                local n = text(t:call("get_TriggerName"))
                if not heard.pick and b and looks_shot(n) and b:call("exists(System.String)", n) == true then heard.pick = n end
            end)
        end
        log.info("sound chosen from the table: " .. tostring(heard.pick))
    end
    return heard.pick
end
local PLAY = {
    function()
        local done = {}
        for _, e in ipairs(known("g")) do
            local o = e.where == "hand" and heard.hand or e.where == "weapon" and heard.tag2 or nil
            if o then
                if o:call("getTagHash", e.g) ~= e.from then o:call("updateTag", e.g, e.from) end
                o:call(SHOT, heard.names[e.g], heard.names[e.name], e.g, e.name)
                done[#done + 1] = e.key
            end
        end
        return done
    end,
    function()
        local done, b = {}, box2()
        for _, e in ipairs(known("id")) do
            if b and e.where == "weapon" and b:call("exists(System.UInt32)", e.id) == true then b:call("trigger(System.UInt32)", e.id) done[#done + 1] = e.key end
        end
        return done
    end,
    function()
        local n, b = picked(), box2()
        if n and b then b:call("trigger(System.String)", n) return { n } end
        return {}
    end,
}
local function since(n, where, kind)            -- how much there was from player 2 since that frame
    local k, d = 0, {}
    for _, e in ipairs(heard.log) do
        if e.who == 2 and e.n >= n and e[kind] and (not where or e.where == where) then k = k + 1 d[#d + 1] = e.key end
    end
    return k, d
end
local function natural(n)                       -- whether player 2's shot got the same as player 1's
    local want = known("g")
    if #want == 0 then return since(n, "weapon", "id") > 0 end
    for _, w in ipairs(want) do
        local ok = false
        for _, e in ipairs(heard.log) do ok = ok or e.who == 2 and e.n >= n and e.key == w.key end
        if not ok then return false end
    end
    return since(n, "weapon", "id") > 0 or not heard.works
end
local function play()
    local way = heard.way or 1
    while way <= #PLAY do
        heard.own = true
        local ok, d = pcall(PLAY[way])
        heard.own = nil
        if not ok then log.info("ERROR noise: " .. tostring(d)) d = {} end
        if #d > 0 then
            heard.way, heard.asked = way, C.n
            if heard.said ~= way then heard.said = way log.info("noise of the shot with " .. WAY[way] .. ": " .. table.concat(d, ", ")) end
            return
        end
        way = way + 1
    end
end
local function bang()                           -- every frame
    if not C.p2 or not gun.ok then return end
    learn()
    if heard.shots1 > 0 and not heard.works and #known("id") > 0 then heard.works = true end      -- the sound callbacks work
    if heard.asked and C.n >= heard.asked + 3 then                     -- the request, did it sound?
        local _, d = since(heard.asked, "weapon", "id")
        local new = false
        for _, k in ipairs(d) do new = new or not heard.ids[k] end
        heard.asked, heard.tries = nil, new and 0 or (heard.tries or 0) + 1
        if heard.logs < 8 then heard.logs = heard.logs + 1 log.info("noise of the shot: after asking for it, played " .. (#d > 0 and table.concat(d, ", ") or "nothing")) end
        if heard.works and heard.tries >= 3 and (heard.way or 1) < #PLAY then heard.way, heard.tries = (heard.way or 1) + 1, 0 end
    end
    if gun.shots > heard.last then
        heard.last = gun.shots
        if heard.mute then play() elseif not heard.wait then heard.wait = C.n end
    end
    if heard.wait and C.n >= heard.wait + 4 then
        local n, ok = heard.wait - 1, natural(heard.wait - 1)
        heard.wait = nil
        local _, a = since(n, nil, "g") local _, b = since(n, nil, "id")
        if (heard.told or 0) < 6 then
            heard.told = (heard.told or 0) + 1
            log.info(string.format("player 2's shot, %s: %s", ok and "sounds by itself" or "the noise is missing", table.concat(a, ", ") .. " / " .. table.concat(b, ", ")))
        end
        if ok then heard.good, heard.bad = (heard.good or 0) + 1, 0
        else
            for _, k in ipairs(b) do heard.ids[k] = true end
            heard.bad = (heard.bad or 0) + 1
            if heard.shots1 > 0 or heard.bad >= 6 then heard.mute = heard.bad >= 2 play() end
        end
    end
end

---------------------------------------------------------------- who they chase
-- Enemies only look at player 1: the game's sight sensor does not check companions, and in some parts they are
-- forced to look for player 1. Here each one chases the closest player. When the game asks an enemy assigned to player 2
-- to find player 1, the target of that request is changed.
local SIGHT, DAMAGE = 5, 2
local BAN, LET = "<PlayerRestrictArea>k__BackingField", "<PlayerLimitedArea>k__BackingField"
local hunt = { list = {}, k = 0, logs = 0 }
-- The game only lets enemies attack in the same map area as player 1: on every frame it sets or clears a flag on
-- them (EnemyDefine.ConditionStateBitFlag.SAME_AREA). It always stays set on the ones chasing player 2.
-- It also forbids them to move depending on player 1's area (EnemyAreaRestriction) and makes them think less the further
-- away player 1 is (EnemyDefine.LOD). For the ones after player 2, neither depends on where player 1 is.
-- Distance also decides how often an enemy is animated: the ones far from player 1 look choppy. The ones that either of them can
-- have in sight (hunt.lod) are always treated as if they were close, no matter who they chase, and also while they die.
hunt.on2, hunt.zone, hunt.lod, hunt.mind, hunt.roam, hunt.crowd, hunt.bodies = {}, {}, {}, {}, {}, {}, {}
hunt.FLUID = 62                                 -- metres: a little more than how far player 2 can go (C.stay_setup)
hunt.FALL = 1200                                -- frames a dead one still counts as close: it has finished falling by then
hunt.SIGHT, hunt.LEAVE = 24, 34                 -- metres: from how far they notice player 2, and when they give up on them
sdk.hook(sdk.find_type_definition(N .. "EnemyManager"):get_method("getLOD"), function(args)
    thread.get_hook_storage().e = hunt.lod[sdk.to_int64(args[3])]
end, function(ret)
    if thread.get_hook_storage().e then return sdk.to_ptr(0) end
    return ret
end)
sdk.hook(sdk.find_type_definition(N .. "enemy.EnemyAreaRestriction"):get_method("updateRestrictArea()"), function(args)
    thread.get_hook_storage().e = hunt.zone[sdk.to_int64(args[2])]
end, function(ret)
    local h = thread.get_hook_storage().e
    if h and h.who == 2 then
        if h.area:get_field(BAN) == true then hunt.freed = (hunt.freed or 0) + 1 h.area:set_field(BAN, false) end
        if h.area:get_field(LET) == false then hunt.freed = (hunt.freed or 0) + 1 h.area:set_field(LET, true) end
    end
    return ret
end)
sdk.hook(sdk.find_type_definition(N .. "EnemyController"):get_method("update"), function(args)
    thread.get_hook_storage().e = hunt.on2[sdk.to_int64(args[2])]
end, function(ret)
    local h = thread.get_hook_storage().e
    if h and h.who == 2 and h.flags then
        local v = h.flags:read_dword(0x10)          -- BitFlag.Flag
        if v & 2 == 0 then hunt.marked = (hunt.marked or 0) + 1 h.flags:write_dword(0x10, v | 2) end
    end
    return ret
end)
local function told_hunt(s) if hunt.logs < 60 then hunt.logs = hunt.logs + 1 log.info(s) end end
-- Player 1's place also decides who is awake. The game keeps one position for all the enemies (EnemyManager.LastPlayerPosition):
-- with it they know if someone walked into the zone that gets up the ones leaning on a car, eating or sitting (they play a
-- "role" until then), and if someone is in the zone they guard. With nobody in that one they do not think, forget who
-- they were after and go back to their place. Both zones are looked at again here with player 2's position.
-- Besides, nobody attacks while player 1 is in a safe room, and the ones that are only part of the scenery (Em0000FeatherBody)
-- are animated less often the further they are from player 1's camera.
do
    local ROLE, PINNED = 0x200, 0x100               -- ConditionStateBitFlag: PLAYING_ROLE and TRANSFIX_PLAY_SE (stuck to something)
    local QUIET = { [0] = true, [1] = true, [6] = true, [7] = true, [16] = true, [17] = true }      -- RolePattern: idle, loitering, lounge, eating, pose, preparation
    local ZONES = { { "ActionStartZone", "ForceActionStartFlag" }, { "ActionEndZone", "ForceActionEndFlag" } }
    local HOME = "<IsInsideTerritory>k__BackingField"
    local CLOSE, PATIENCE, CROWD = 6, 120, 26       -- metres and frames next to one that is not waiting for anything else; metres for the scenery
    local function inside(zone, at) return zone ~= nil and zone:call("isInside", at) == true end
    local function chosen(z) z = obj(z) return z and z:call("get_Valid") == true and obj(z:call("get_Value")) or nil end
    function hunt.meet(h, e, t)                     -- what is needed of each one, only once
        local p, own, roam = obj(e:call("get_CommonParam")), t and obj(t:call("get_UniqueBaseParam")), obj(e:call("get_LoiteringController"))
        local c = p and obj(p:get_field("CommonContextParam"))
        h.o, h.param, h.ctx, h.own = e:add_ref(), p and p:add_ref(), c and c:add_ref(), own and own:add_ref()
        if t then h.t = addr(t) hunt.mind[h.t] = h end
        if roam then h.r = addr(roam) hunt.roam[h.r] = h end
    end
    local function set(h, i, on)                    -- the game's own mark for "enough waiting"; it goes back to how it was
        h[i] = on or nil
        h.ctx:set_field(ZONES[i][2], on)
    end
    function hunt.part(h)                           -- that enemy is no longer followed
        for i = 1, 2 do if h[i] then set(h, i, false) end end
        if h.t and hunt.mind[h.t] == h then hunt.mind[h.t] = nil end
        if h.r and hunt.roam[h.r] == h then hunt.roam[h.r] = nil end
    end
    function hunt.wake(h, v, at, want, d2)          -- gets up the ones in a role as player 1 would
        if not h.ctx then return end
        local role = v & ROLE ~= 0
        local bored = role and want == 2 and d2 < CLOSE and v & PINNED == 0 and QUIET[h.own and h.own:call("get_RolePattern") or -1] or false
        h.next = bored and (h.next or C.n) or nil
        for i, z in ipairs(ZONES) do
            local why = role and (inside(chosen(h.ctx:get_field(z[1])), at) and "player 2 is in its zone"
                or i == 2 and want == 2 and h.ctx:get_field("ActionEndOnFinded") == true and "it has found player 2"
                or h.next and C.n - h.next >= PATIENCE and "player 2 is right next to it")
            if why and not h[i] and h.ctx:get_field(z[2]) ~= true then
                set(h, i, true)
                hunt.woken, h.alert = (hunt.woken or 0) + 1, C.n + 900
                told_hunt(string.format("%s %s its role: %s, at %.1f m", h.kind, i == 1 and "starts" or "ends", why, d2))
            elseif h[i] and not why then set(h, i, false) end
        end
    end
    function hunt.guard(h, at)                      -- h.home: true or false if player 2 is in the zone it guards or not; nil: it guards none
        h.home = nil
        if not h.param or h.param:call("get_UseTerritoryZone") ~= true then return end
        local all = h.param:call("get_TerritoryZone")
        h.home = false
        for _, z in ipairs(all and all:get_elements() or {}) do if inside(obj(z), at) then h.home = true break end end
    end
    function hunt.about(h, at)                      -- for the log: what the ones in a role are waiting for
        if not h.ctx then return "" end
        local function zone(n) local z = chosen(h.ctx:get_field(n)) return z == nil and "none" or inside(z, at) and "inside" or "outside" end
        return string.format(", role %s, start zone %s, end zone %s, ends when it finds %s, when hit %s, guards %s, memory %s/%s",
            tostring(h.own and h.own:call("get_RolePattern")), zone("ActionStartZone"), zone("ActionEndZone"), tostring(h.ctx:get_field("ActionEndOnFinded")),
            tostring(h.ctx:get_field("ActionEndOnDamage")), tostring(h.home), tostring(h.hc and h.hc:call("get_FindState")), tostring(h.hc and h.hc:call("get_Enabled")))
    end
    sdk.hook(sdk.find_type_definition(N .. "EnemyController"):get_method("lateUpdate"), function(args)
        thread.get_hook_storage().e = hunt.on2[sdk.to_int64(args[2])]
    end, function(ret)
        local h = thread.get_hook_storage().e
        if h and h.who == 2 and h.home and h.o:get_field(HOME) == false then hunt.kept = (hunt.kept or 0) + 1 h.o:set_field(HOME, true) end
        return ret
    end)
    local resting = sdk.find_type_definition(N .. "EnemyManager"):get_method("get_PlayerInSafeRoom")
    function hunt.room()                            -- player 1 is in a safe room and player 2 is not
        hunt.safe = false
        if resting:call(nil) ~= true then return end
        local a, m = obj(C.p2:call("get_StayArea")), single("MansionManager")
        hunt.safe = a ~= nil and m ~= nil and m:call("isSafeRoom", a:call("get_StaySceneMapID"), a:call("get_StaySceneMapArea")) ~= true
    end
    local function after2(map, args) local h = hunt.safe and map[sdk.to_int64(args[2])] return h and h.who == 2 and h or nil end
    sdk.hook(sdk.find_type_definition(N .. "enemy.em0000.Em0000ThinkBase"):get_method("isValidAttackTarget"), function(args)
        thread.get_hook_storage().e = after2(hunt.mind, args)
    end, function(ret)
        local h = thread.get_hook_storage().e
        if h and h.hc and h.hc:call("get_IsFindTarget") == true then return sdk.to_ptr(1) end
        return ret
    end)
    sdk.hook(sdk.find_type_definition(N .. "EnemyLoiteringController"):get_method("onChangePlayerSafeRoom"), function(args)
        if after2(hunt.roam, args) then return sdk.PreHookResult.SKIP_ORIGINAL end
    end, nil)
    sdk.hook(sdk.find_type_definition(N .. "enemy.em0000.Em0000FeatherBody"):get_method("calcDistanceLevel"), function(args)
        thread.get_hook_storage().f = args[2]
    end, function(ret)
        local at = hunt.at
        if not at or sdk.to_int64(ret) & 0xFF == 0 then return ret end
        local f = thread.get_hook_storage().f
        local id = sdk.to_int64(f)
        local s = hunt.crowd[id]
        if not s or C.n >= s.n then
            local p = sdk.to_managed_object(f):call("get_GameObject"):call("get_Transform"):call("get_Position")
            s = { n = C.n + 20 + id // 16 % 10, near = (p.x - at.x) ^ 2 + (p.y - at.y) ^ 2 + (p.z - at.z) ^ 2 < CROWD ^ 2 }
            hunt.crowd[id] = s
        end
        if s.near then return sdk.to_ptr(0) end
        return ret
    end)
    -- The dead are cleared away as soon as player 1's camera has its back to them. Not in front of player 2's.
    local BODY = 25                                 -- metres
    sdk.hook(sdk.find_type_definition(N .. "EnemyController"):get_method("CheckOutOfViewForDead"), function(args)
        thread.get_hook_storage().e = args[2]
    end, function(ret)
        local v = C.view2
        if not v or not hunt.at or sdk.to_int64(ret) & 0xFF == 0 then return ret end
        local e = thread.get_hook_storage().e
        local id = sdk.to_int64(e)
        local s = hunt.bodies[id]
        if not s or C.n >= s.n then
            local o = sdk.to_managed_object(e)
            s = { n = C.n + 10, seen = false }
            if o:call("get_IsLive") == false then
                local p = o:call("get_GameObject"):call("get_Transform"):call("get_Position")
                local x, z = p.x - v.x, p.z - v.z
                local r = sqrt(x * x + z * z)
                s.seen = r < BODY and x * v.fx + z * v.fz > 0.4 * r
            end
            hunt.bodies[id] = s
        end
        if s.seen then hunt.left = (hunt.left or 0) + 1 return sdk.to_ptr(0) end
        return ret
    end)
    function hunt.dying(h, e, a, b)                 -- for the log: whether the game goes on animating it on every frame
        if h.told_fall or C.n - h.fell < 60 or (hunt.falls or 0) >= 20 then return end
        hunt.falls, h.told_fall = (hunt.falls or 0) + 1, true
        local p, t = e:call("get_GameObject"):call("get_Transform"):call("get_Position"), obj(e:call("get_Think"))
        local m = t and obj(t:call("get_MotionIntervalController"))
        log.info(string.format("%s died %.1f m from 1 and %.1f m from 2: distance level %s, animated every %s frames", h.kind, sqrt((p.x - a.x) ^ 2 + (p.z - a.z) ^ 2), sqrt((p.x - b.x) ^ 2 + (p.z - b.z) ^ 2),
            tostring(e:call("get_LOD")), tostring(m and m:call("get_IntervalFrame"))))
    end
    function hunt.forget()                          -- player 2 is gone: everything goes back to player 1
        for _, h in pairs(hunt.list) do hunt.part(h) end
        hunt.g1, hunt.at, hunt.safe = nil, nil, false
        hunt.list, hunt.on2, hunt.zone, hunt.lod, hunt.mind, hunt.roam, hunt.crowd, hunt.bodies = {}, {}, {}, {}, {}, {}, {}, {}
    end
end
sdk.hook(sdk.find_type_definition(N .. "EnemyHateController"):get_method("find"), function(args)
    local h = hunt.list[sdk.to_int64(args[2])]
    if not h or hunt.own or not hunt.g1 then return end
    local who, why = sdk.to_int64(args[3]), sdk.to_int64(args[4]) & 0xFF
    if why == DAMAGE then                       -- whoever hits it gets its attention for a while
        local to = who == hunt.a1 and 1 or who == hunt.a2 and 2 or nil
        if to then h.want, h.lock = to, C.n + 240 end
    elseif h.who == 2 and who == hunt.a1 then
        hunt.turned = (hunt.turned or 0) + 1
        args[3] = sdk.to_ptr(hunt.a2)
    end
end)
local function choose(h, d1, d2, seen)          -- which of the two: the closest, without changing all the time
    if C.down then return 1 end                 -- nobody chases a player who is down
    if h.lock and C.n < h.lock then return h.want end
    if h.home == false then return 1 end        -- player 2 is not in the zone it guards
    if h.who == 2 then return (d2 > hunt.LEAVE or d1 < d2 * 0.7) and 1 or 2 end
    return d2 < hunt.SIGHT and d2 < d1 * 0.8 and seen() and 2 or 1
end
local function hunting()                        -- every 10 frames, a third of the enemies at a time
    if not C.p2 or not C.p1 or C.p2:call("get_isStarted") ~= true then hunt.forget() return end
    local g1, g2 = C.p1:call("get_GameObject"), C.p2:call("get_GameObject")
    hunt.g1, hunt.g2, hunt.a1, hunt.a2 = g1:add_ref(), g2:add_ref(), addr(g1), addr(g2)
    local a, b = g1:call("get_Transform"):call("get_Position"), C.tr2:call("get_Position")
    local busy1, busy2 = C.p1:call("get_IsJack") == true, C.p2:call("get_IsJack") == true
    hunt.k, hunt.at = (hunt.k + 1) % 3, b
    try("the safe room", hunt.room)
    local on2, all, fluid, fallen = 0, 0, 0, 0
    local live, lod = {}, {}
    local function close(p)
        return (p.x - b.x) ^ 2 + (p.y - b.y) ^ 2 + (p.z - b.z) ^ 2 < hunt.FLUID ^ 2 or (p.x - a.x) ^ 2 + (p.y - a.y) ^ 2 + (p.z - a.z) ^ 2 < hunt.FLUID ^ 2
    end
    each(single("EnemyManager"):call("get_ActiveEnemyList"), function(e, i)
        if e:call("get_IsLive") ~= true then        -- dead: as smooth as it was, until it has finished falling
            local o = addr(e)
            local h = hunt.lod[o]
            if h then h.fell = h.fell or C.n end
            if h and C.n - h.fell < hunt.FALL then
                lod[o], fallen = h, fallen + 1
                try("one that died", hunt.dying, h, e, a, b)
            end
            return
        end
        local hc = obj(e:call("get_HateController"))
        if not hc then return end
        local id = addr(hc)
        local h = hunt.list[id]
        if not h then
            local t = obj(e:call("get_Think"))
            local kind = t and t:get_type_definition():get_full_name() or ""
            h = { who = 1, kind = kind:match("[^.]+$") or "?", boss = kind:find("Em[79]%d%d%d") ~= nil }     -- Nemesis and the bosses stay with player 1
            h.flags = obj(e:call("get_ConditionFlagsField")) h.flags = h.flags and h.flags:add_ref()
            h.e, h.hc = addr(e), hc:add_ref()
            hunt.list[id] = h
            if not h.boss then
                try("meeting an enemy", hunt.meet, h, e, t)
                hunt.on2[h.e] = h
                h.area = t and obj(t:call("get_AreaRestricter")) or nil
                if h.area then h.area = h.area:add_ref() h.z = addr(h.area) hunt.zone[h.z] = h end
            end
        end
        live[id], all = true, all + 1
        if h.who == 2 then on2 = on2 + 1 end
        local tr = e:call("get_GameObject"):call("get_Transform")
        local p = tr:call("get_Position")
        if close(p) then lod[h.e], fluid = h, fluid + 1 end
        if h.boss or i % 3 ~= hunt.k then return end
        local d1, d2 = sqrt((p.x - a.x) ^ 2 + (p.z - a.z) ^ 2), sqrt((p.x - b.x) ^ 2 + (p.z - b.z) ^ 2)
        local marks = h.flags and h.flags:read_dword(0x10) or 0
        try("the zone it guards", hunt.guard, h, b)
        if abs(p.y - b.y) > 2.5 and h.who == 1 then try("its role", hunt.wake, h, marks, b, 1, d2) return end
        if (busy1 and d1 < 2) or (busy2 and d2 < 2) then return end      -- nothing is touched in the middle of a grab
        local awake = hc:call("get_IsFindTarget") == true
        local why = "chooses player 1"
        local want = choose(h, d1, d2, function()
            local z = tr:call("get_AxisZ")
            local front = ((b.x - p.x) * z.x + (b.z - p.z) * z.z) / max(0.1, d2)
            if not awake and C.n >= (h.alert or 0) then     -- it notices them when next to it, when it sees them, or when it hears them: jogging or shooting
                local ear = C.n - (C.shot_at or -999) < 90 and hunt.SIGHT or C.order == 8 and 8 or 3
                if d2 > ear and (front < 0.2 or d2 > 20) then why = string.format("does not notice, facing %.1f", front) return false end
                if d2 <= 1.8 then return true end
            end
            local x, y, dz = b.x - p.x, b.y - p.y, b.z - p.z
            if free_part(p.x, p.y + 1.4, p.z, x, y, dz) >= 0.85 or free_part(p.x, p.y + 1.7, p.z, x, y, dz) >= 0.85 then return true end
            why = "something is in between"
            return false
        end)
        try("its role", hunt.wake, h, marks, b, want, d2)
        if d2 < 12 and C.n >= (h.told or 0) and (hunt.near or 0) < 90 then      -- for the log: why the one nearby does not react
            hunt.near, h.told = (hunt.near or 0) + 1, C.n + 600
            local r = h.area
            log.info(string.format("near player 2: %s at %.1f m (%.1f from 1), goes after %d%s, seeks %s, marks %x%s, distance level %s, in place %s, area %s/%s/%s/%s", h.kind, d2, d1, want, want == 1 and " because it " .. why or "",
                tostring(awake), marks, try("about its role", hunt.about, h, b) or "", tostring(e:call("get_LOD")), tostring(e:call("get_IsInsideTerritory")), tostring(r and r:call("get_EnemyRestrictArea")), tostring(r and r:call("get_EnemyLimitedArea")),
                tostring(r and r:get_field(BAN)), tostring(r and r:get_field(LET))))
        end
        if want == h.who and (want == 1 or C.n < (h.again or 0)) then return end
        hunt.own = true
        local ok, err = pcall(function()
            if want == 2 or d1 < hunt.SIGHT then hc:call("find", want == 2 and g2 or g1, SIGHT) end     -- far from player 1 it just stops looking
            if want ~= h.who then hc:call("lose", want == 2 and g1 or g2) end
        end)
        hunt.own = nil
        if not ok then error(err) end
        h.again = C.n + 60
        if want ~= h.who then
            told_hunt(string.format("%s chases player %d: %.1f m from 1 and %.1f m from 2, already seeking %s", h.kind, want, d1, d2, tostring(awake)))
            h.who = want
        end
    end)
    for id, h in pairs(hunt.list) do
        if not live[id] then
            hunt.list[id] = nil
            try("an enemy that is gone", hunt.part, h)
            if hunt.on2[h.e] == h then hunt.on2[h.e] = nil end
            if h.z and hunt.zone[h.z] == h then hunt.zone[h.z] = nil end
        end
    end
    hunt.lod = lod
    if C.n % 600 < 10 and all > 0 and (hunt.sums or 0) < 60 then
        hunt.sums = (hunt.sums or 0) + 1
        local near, total = 0, 0
        for id, s in pairs(hunt.crowd) do if C.n > s.n + 300 then hunt.crowd[id] = nil else total = total + 1 if s.near then near = near + 1 end end end
        for id, s in pairs(hunt.bodies) do if C.n > s.n + 300 then hunt.bodies[id] = nil end end
        log.info(string.format("enemies: %d, after player 2 %d, requests redirected %d, area marks set %d, areas freed %d, smooth %d and %d dying, bodies left in sight %d, got up %d, kept awake %d, scenery %d of %d%s",
            all, on2, hunt.turned or 0, hunt.marked or 0, hunt.freed or 0, fluid, fallen, hunt.left or 0, hunt.woken or 0, hunt.kept or 0, near, total, hunt.safe and ", player 1 in a safe room" or ""))
    end
end
local function free_grab()                      -- if a grab on player 2 does not end by itself, they are let go
    if not C.p2 or C.p2:call("get_IsJackFromEnemy") ~= true then hunt.held = nil return end
    hunt.held = hunt.held or C.n
    if C.n - hunt.held < (C.down and 30 or 360) then return end
    hunt.held = C.n
    local j = obj(C.p2:call("get_JackDominator"))
    told_hunt("the grab of player 2 lasts too long: released, " .. tostring(j ~= nil))
    if j then j:call("rejectSelf") end
end
-- The other player can free the one being grabbed by shooting: the game has no such thing, being for one player, and the enemy does not let go.
-- A shotgun, a magnum or a grenade launcher does it in one shot; a pistol takes three and a rifle five. Bosses
-- do not mind the pistol: it takes two shots of a strong weapon, ten of a rifle or an explosion.
do
    local HEAVY = { [1] = 2, [2] = 10, [3] = 2, [4] = 1, [5] = 2, [6] = 10, [7] = 1, [8] = 10, [10] = 1, [15] = 1 }    -- grenades (10) and barrels (15): one
    local NEED = { [0] = 3, [2] = 5 }           -- by EquipmentDefine.WeaponCategory: pistol and automatic ones; the rest, one
    local held = {}
    function C.rescue()                         -- every frame
        for i, p in ipairs({ C.p1, C.p2 }) do
            local s
            if p:call("get_IsJackFromEnemy") == true and not (i == 2 and C.down) then
                local j = obj(p:call("get_JackDominator"))
                local own = j and obj(j:call("get_JackOwner"))
                local e = own and obj(own:call("get_EnemyController"))
                local hp = e and obj(e:call("get_HitPoint"))
                if hp then
                    s = held[i]
                    local id, now = addr(e), hp:call("get_CurrentHitPoint")
                    if not s or s.id ~= id then
                        s = { id = id, hp = now, sum = 0, n = 0, boss = hunt.on2[id] == nil }
                    end
                    if now < s.hp then
                        local by = i == 1 and C.p2 or C.p1
                        local cat = sdk.find_type_definition(N .. "EquipmentDefine"):get_method("getCategory"):call(nil, by:call("get_EquipWeaponType"))
                        -- the explosion of a barrel or a grenade arrives with another weapon in hand: on a boss it is told by the damage
                        local need = NEED[cat] or 1
                        if s.boss then need = s.hp - now >= 400 and 1 or HEAVY[cat] or math.huge end
                        s.n, s.sum = s.n + 1, s.sum + 1 / need
                        if s.sum > 0.99 and not s.done then
                            s.done = true
                            told_hunt(string.format("player %d is saved with shots: %d, health of the enemy %s%s", i, s.n, tostring(now), s.boss and ", it was a boss" or ""))
                            j:call("rejectSelf")
                        end
                    end
                    s.hp = now
                end
            end
            held[i] = s
        end
    end
end

---------------------------------------------------------------- player 1's aim
-- The game does not let the player aim with a companion in front: it casts a ray from the camera and, if it hits an
-- object with an AimCandidate marked "do not aim", it lowers the weapon. That mark is taken off player 2 and left on everyone else.
local let_aim
do
    local aim = { logs = 0 }
    local HOLD = 64                                 -- InputDefine.Kind.HOLD
    local IS_ON = sdk.find_type_definition(N .. "InputSystem"):get_method("isOn(" .. N .. "InputDefine.Kind)")
    local function told_aim(s) if aim.logs < 30 then aim.logs = aim.logs + 1 log.info(s) end end
    local function unmark(c, how)
        if not c or c:call("get_IsForbidAim") ~= true then return false end
        c:call("set_IsForbidAim", false)
        told_aim("player 2 no longer lowers player 1's weapon: " .. how)
        return true
    end
    function let_aim()                        -- every 5 frames
        local g1, g2 = C.p1:call("get_GameObject"), C.p2:call("get_GameObject")
        unmark(comp(g2, N .. "AimCandidate"), "own mark")
        local f = obj(C.p1:call("get_ForbidAimController"))
        local no = f ~= nil and f:call("get_IsForbid") == true
        local a, b = g1:call("get_Transform"):call("get_Position"), C.tr2:call("get_Position")
        if no then
            local w = obj(f:get_field("ForbitCheckAim"))
            local t = w and obj(w:call("get_TargetGameObject"))
            local mine = false
            if t then
                local up = t:call("get_Transform")
                for _ = 1, 8 do                     -- the mark may be on a part of the body
                    if not up then break end
                    if addr(up:call("get_GameObject")) == addr(g2) then mine = true break end
                    up = obj(up:call("get_Parent"))
                end
            end
            if mine then unmark(obj(w:call("get_TargetAimCandidate")), "mark on a body part") end
            if not aim.no then told_aim(string.format("the game does not let player 1 aim: in front is %s, player 2 %s, distance %.1f m",
                t and tostring(t:call("get_Name")) or "?", tostring(mine), sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2))) end
        end
        aim.no = no
        -- if they hold L2 and do not aim, log why
        local press = IS_ON ~= nil and IS_ON:call(nil, HOLD) == true
        aim.wait = press and C.p1:call("get_IsHold") ~= true and (aim.wait or 0) + 1 or 0
        if aim.wait == 8 then
            local eq = obj(C.p1:call("get_Equipment"))
            told_aim(string.format("L2 of player 1 without aiming: weapon %s, can aim %s, forbidden %s, changing weapon %s, grabbed %s, player 2 at %.1f m", tostring(C.p1:call("get_EquipWeaponType")),
                tostring(eq and eq:call("get_EnabledHoldMainWeapon")), tostring(no), tostring(C.p1:call("get_IsChangeWeapon")), tostring(C.p1:call("get_IsJack")), sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)))
        end
    end
end

---------------------------------------------------------------- player 2's life
-- The game never lowers a companion's life: hits only move its body. Life is kept here, with the damage each
-- hit carries, and the game's own stays full so that no attack kills them or ends the game.
local FALL_HP, RAISE, SAFE = 100, 150, 120      -- the game's life while down; frames to be helped up, and without damage after getting up
local life = { hit = 0, logs = 0 }
C.life = life
local function told_life(s) if life.logs < 40 then life.logs = life.logs + 1 log.info(s) end end
local function same_side(info)                  -- player 1's shots and their own do nothing to them
    local who = addr(obj(info:call("get_AttackOwnerObject")))
    return who ~= 0 and (who == addr(C.p1 and C.p1:call("get_GameObject")) or who == addr(C.p2:call("get_GameObject")))
end
function life.on_hit(args)
    if not life.me or not C.p2 or sdk.to_int64(args[2]) ~= life.me then return end
    return try("hit on player 2", function()
        local info = obj(sdk.to_managed_object(args[3]))
        if not info then return end
        if C.down or C.n < (life.safe or 0) or same_side(info) then return sdk.PreHookResult.SKIP_ORIGINAL end
        local d = abs(info:call("get_Damage"))
        if d == 0 then d = abs(info:call("get_OriginalDamage")) end
        life.hit, life.last = life.hit + d, C.n
        told_life(string.format("hit on player 2: %d, deadly %s, grabbed %s", d, tostring(info:call("get_IsKill")), tostring(C.p2:call("get_IsJack"))))
    end)
end
sdk.hook(sdk.find_type_definition(NPC):get_method("onHitDamage"), life.on_hit)
-- An attack that would "kill" changes the grab scene for the death one: for player 2 it never kills.
sdk.hook(sdk.find_type_definition(N .. "HitPointController"):get_method("checkDead"), function(args)
    thread.get_hook_storage().mine = life.hp_addr ~= nil and sdk.to_int64(args[2]) == life.hp_addr
end, function(ret)
    if thread.get_hook_storage().mine then return sdk.to_ptr(0) end
    return ret
end)
local function life_new(h)
    life.me, life.hp_addr = addr(C.p2), addr(h)
    life.full = h:call("get_DefaultHitPoint")
    if life.full <= 1 then life.full = 1200 end
    life.now, life.base, life.hit, life.grab, life.heal, life.last, life.safe = life.full, life.full, 0, nil, nil, nil, C.n + SAFE
    C.down = nil
    h:call("set_CurrentHitPoint", life.base)
    C.immune = h:call("get_Invincible") == true     -- the companions of the story are: it is given back to them (session.lua)
    h:call("set_Invincible", false)
    told_life(string.format("health of player 2: %d", life.full))
end
local function life_step()                      -- every frame
    if not C.p2 or C.menu or C.p2:call("get_isStarted") ~= true then return end
    local h = obj(C.p2:call("get_HitPointController"))
    if not h then return end
    if life.me ~= addr(C.p2) or life.hp_addr ~= addr(h) then return life_new(h) end
    -- what the game does take away (fire, poison) counts too, without adding it twice
    local loss = max(life.hit, life.base - h:call("get_CurrentHitPoint"))
    life.hit = 0
    local easy = __session and __session.wound      -- how much the hits take, going by the menu
    local grab = C.p2:call("get_IsJackFromEnemy") == true
    if C.down then life.grab = nil          -- what happens while down is not charged when they get up
    elseif grab then life.grab = life.grab or max(C.n, life.safe)
    elseif life.grab then
        if C.n - life.grab > 90 and (life.last or -1) < life.grab and loss <= 0 then loss = floor(life.full / 6) told_life("grab without a damage notice: taking " .. loss) end
        life.grab = nil
    end
    if easy then loss = easy(loss) end
    if loss > 0 and not C.down and C.n >= life.safe then
        life.now = max(0, life.now - loss)
        if life.now == 0 then
            C.down, life.raise = C.n, 0
            told_life("player 2 is down")
        end
    end
    local h1 = C.p1:call("get_CurrentHitPoint")
    if life.heal and h1 - life.heal > 40 and not C.down and life.now < life.full then      -- what heals player 1 heals both
        life.now = min(life.full, life.now + h1 - life.heal)
        told_life(string.format("both are healed: +%d", h1 - life.heal))
    end
    life.heal = h1
    if C.down then
        local a, b = C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position"), C.tr2:call("get_Position")
        life.away = sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
        life.close = h1 > 0 and abs(a.y - b.y) < 1.5 and life.away < 2.2
        -- if a zombie grabs player 1 during the rescue, the progress waits; it is only lost, slowly, by walking away
        local held = C.p1:call("get_IsJack") == true
        if life.close and not held then life.raise = life.raise + 1
        elseif not life.close then life.raise = max(0, life.raise - 0.5) end
        if life.held ~= held and life.close then told_life(string.format("helping player 2 up: %d of %d, player 1 grabbed %s", floor(life.raise), RAISE, tostring(held))) end
        life.held = held
        local wait = __session and __session.set and __session.set.alone or 30      -- seconds until they get up alone, from the menu; 0 is never
        life.wait = wait > 0 and wait * 60 - (C.n - C.down) or nil
        local alone = life.wait ~= nil and life.wait < 0
        if life.raise >= RAISE or alone then
            life.now, life.safe, C.down = floor(life.full * (alone and 0.3 or 0.5)), C.n + SAFE, nil
            told_life("player 2 got up, " .. (alone and "alone" or "with help"))
        end
    end
    life.base = C.down and min(FALL_HP, life.full) or life.full
    if h:call("get_CurrentHitPoint") ~= life.base then h:call("set_CurrentHitPoint", life.base) end
end
---------------------------------------------------------------- breaking free
-- The game gives a companion no way to break free. Pressing X several times asks for the same rejection the player uses, which
-- pushes the enemy. After that, and while down, nobody can grab them for a while.
do
    local NEED, FIRST, FREE = 8, 30, 120        -- presses needed, minimum frames of the grab and frames without another one
    local X = 32 | 131072                       -- via.hid.GamePadButton RDown and Decide
    local f = { quiet = 0, logs = 0 }
    function C.struggle(down)                   -- every frame, with the buttons just pressed
        local j = obj(C.p2:call("get_JackDominator"))
        if not j then C.fight = nil return end
        local on = C.p2:call("get_IsJackFromEnemy") == true
        if on and not C.down then
            f.t, f.n = f.t or C.n, (f.n or 0) + (down & X ~= 0 and 1 or 0)
            C.fight = min(1, f.n / NEED)
            if f.n >= NEED and C.n - f.t >= FIRST and C.n >= (f.again or 0) then
                f.again, f.quiet, life.safe = C.n + 30, C.n + FREE, max(life.safe or 0, C.n + FREE)
                f.logs = f.logs + 1
                if f.logs <= 15 then log.info(string.format("player 2 breaks free after %d frames", C.n - f.t)) end
                j:call("rejectSelf")
            end
        else f.t, f.n, f.again, C.fight = nil, nil, nil, nil end
        local quiet = C.down ~= nil or C.n < max(f.quiet, life.safe or 0)
        if quiet and not on then j:call("set_ForbitJack", true) f.set = true
        elseif f.set and not quiet then j:call("set_ForbitJack", false) f.set = nil end
    end
end

-- What is seen over the game: the hit, being down, breaking free and the messages. Life is seen in the inventory and on the controller's light.
local hud = {}
local function hud_setup()       -- in its own function: Lua allows 200 locals per function
    local b2 = { hurt = 0 }
    local WHITE, AMBER, RED = 0xE0E0E0, 0x3CB4E6, 0x3838D8     -- blue, green, red
    local function tone(c, a) return floor(max(0, min(1, a)) * 255) << 24 | c end
    local function words(s, x, y, c, a, px, mid)    -- text with a shadow; mid: centred on x, or "right" for it to end there
        imgui.push_font_size(px)
        if mid then x = x - imgui.calc_text_size(s).x / (mid == "right" and 1 or 2) end
        draw.text(s, x + 2, y + 2, tone(0, a * 0.8))
        draw.text(s, x, y, tone(c, a))
        imgui.pop_font_size()
    end
    local function gauge(x, y, w, h, k, c, a)
        draw.filled_rect(x - 2, y - 2, w + 4, h + 4, tone(0, a * 0.65))
        if k > 0 then draw.filled_rect(x, y, w * min(1, k), h, tone(c, a)) end
    end
    local function wound(k)                     -- how visible the hit player 2 just took is
        if b2.k and k < b2.k - 0.001 then b2.hurt = 1 else b2.hurt = max(0, b2.hurt - 0.05) end
        b2.k = k
        return b2.hurt
    end
    local function edge(c, a)                   -- coloured edge on player 2's half, fading inwards
        for i = 0, 7 do
            local d, t = i * 12, tone(c, a * (1 - i / 8) ^ 2)
            draw.filled_rect(960 + d, d, 960 - 2 * d, 12, t) draw.filled_rect(960 + d, 1068 - d, 960 - 2 * d, 12, t)
            draw.filled_rect(960 + d, d + 12, 12, 1056 - 2 * d, t) draw.filled_rect(1908 - d, d + 12, 12, 1056 - 2 * d, t)
        end
    end
    -- The X to break free, with the measures and times of the one the game shows player 1 (taken from video): thin
    -- ring, thick progress from the top and a button that beats every 10 frames. C.icon and C.icon_y are its scale and height.
    local function button(x, y, k, a, beat)
        local h, px = (27 + 7 * (beat or 0)) * k, (37 + 3 * (beat or 0)) * k
        draw.ellipse(x, y, h, h, tone(0x484848, a * 0.7))
        draw.ellipse(x, y, h, h, tone(0xD8D8DC, a * 0.95), 1 - 2 / h)
        imgui.push_font_size(px)
        draw.text("X", x - imgui.calc_text_size("X").x * 0.75, y - 0.555 * px, tone(0xD8D8DC, a), 1.5)
        imgui.pop_font_size()
    end
    local function ring(x, y, k, a)             -- the circle, with the same button
        local h = 27 * k
        draw.ellipse(x, y, h, h, tone(0x484848, a * 0.7))
        draw.ellipse(x, y, h, h, tone(0xD8D8DC, a * 0.95), 1 - 2 / h)
        draw.ellipse(x, y, h * 0.56, h * 0.56, tone(0xD8D8DC, a), 1 - 3.4 / h)
    end
    local function square(x, y, k, a)           -- and the square
        local h, q = 27 * k, 12 * k
        draw.ellipse(x, y, h, h, tone(0x484848, a * 0.7))
        draw.ellipse(x, y, h, h, tone(0xD8D8DC, a * 0.95), 1 - 2 / h)
        local c = tone(0xD8D8DC, a)
        draw.filled_rect(x - q, y - q, 2 * q, 1.8, c) draw.filled_rect(x - q, y + q - 1.8, 2 * q, 1.8, c)
        draw.filled_rect(x - q, y - q + 1.8, 1.8, 2 * q - 3.6, c) draw.filled_rect(x + q - 1.8, y - q + 1.8, 1.8, 2 * q - 3.6, c)
    end
    local function mark(s, x, y, c, px, kx)         -- letters without a shadow
        imgui.push_font_size(px) draw.text(s, x, y, c, kx) imgui.pop_font_size()
    end
    local function wide(s, px)
        imgui.push_font_size(px)
        local w = imgui.calc_text_size(s).x
        imgui.pop_font_size()
        return w
    end
    local press = { a = 0, v = 0, t = 0 }
    local function mash()
        local p, on = press, C.fight ~= nil
        p.a = max(0, min(1, p.a + (on and 1 / 8 or -1 / 10)))
        if p.a == 0 then p.v, p.t = 0, 0 return end
        if on then p.v = p.v + max(-0.05, min(0.05, C.fight - p.v)) end
        p.t = p.t + 1
        local k, beat = C.icon or 0.72, 1 - abs(p.t % 10 - 5) / 5
        local x, y = 1440, C.icon_y or 540 + 180 * k
        draw.ellipse(x, y, 50 * k, 50 * k, tone(0xD8D8DC, p.a * 0.8), 0.945)
        draw.ellipse(x, y, 52 * k, 52 * k, tone(0xD8D8DC, p.a), 0.875, 270, 360 * p.v)
        button(x, y, k, p.a, beat)
    end
    local function life_draw(name1, name2)
        if not life.now or not C.p2 or C.menu then return end
        local hurt = wound(life.now / life.full)
        if hurt > 0 then edge(0x1818B0, hurt * 0.5) end
        mash()
        if C.note then
            local left = C.note.t - C.n
            if left <= 0 then C.note = nil elseif not C.down and not (C.bag and C.bag.open) then words(C.note.s, 1440, 800, WHITE, min(1, left / 15), 26, true) end
        end
        if not C.down then return end
        local k = life.raise / RAISE
        draw.filled_rect(960, 0, 960, 1080, tone(0, 0.3))
        edge(0x1818B0, 0.4)
        words(C.T("DOWN", "FUERA DE COMBATE"), 1440, 470, RED, 1, 44, true)
        words((k > 0 and C.T("%s is helping you up", "%s te levanta") or life.wait and C.T("%s can help you up, or wait %d s", "%s te puede levantar, o esperá %d s")
            or C.T("%s has to come next to you", "%s tiene que venir a tu lado")):format(name1, max(0, math.ceil((life.wait or 0) / 60))), 1440, 530, WHITE, 0.9, 26, true)
        gauge(1290, 578, 300, 6, k, WHITE, 1)
        -- on player 1's half, who is the one that can help them up
        words(life.close and C.T("HELPING %s UP", "LEVANTANDO A %s"):format(name2) or C.T("%s IS DOWN  %d m", "%s FUERA DE COMBATE  %d m"):format(name2, floor((life.away or 0) + 0.5)), 480, 150, life.close and WHITE or RED, 1, 28, true)
        if k > 0 or life.close then gauge(330, 192, 300, 6, k, WHITE, 1) end
    end
    local function cross()                          -- player 2's crosshair, in the middle of their half
        for _, m in ipairs({ { 1, 0 }, { 0, 0xF0F0F0 } }) do
            local o, c = m[1], tone(m[2], m[1] == 1 and 0.6 or 0.9)
            draw.filled_rect(1424 - o, 539 - o, 10 + 2 * o, 2 + 2 * o, c) draw.filled_rect(1446 - o, 539 - o, 10 + 2 * o, 2 + 2 * o, c)
            draw.filled_rect(1439 - o, 524 - o, 2 + 2 * o, 10 + 2 * o, c) draw.filled_rect(1439 - o, 546 - o, 2 + 2 * o, 10 + 2 * o, c)
        end
    end
    hud.life, hud.cross, hud.words, hud.button, hud.AMBER, hud.WHITE, hud.RED, hud.ring, hud.wide, hud.tone, hud.mark, hud.square = life_draw, cross, words, button, AMBER, WHITE, RED, ring, wide, tone, mark, square
end
hud_setup()

---------------------------------------------------------------- doors
-- Player 2 pushes a door as player 1 does. The game opens a closed one when player 1 is 65 centimetres from it with the stick
-- pointing at it (a TriggerKey of the door, and calcPlDistZ): walking they put a hand on it, and running they charge into it, which
-- also throws it open harder (requestOpenByLever). It lets a moment go by, and from there on the leaf turns with the push: the
-- farther from the hinge they lean on it, the faster it picks up speed (PeekedWork.checkPushDoorByPlayer). With nobody
-- against it it slows down, and with nobody near its middle it closes. All of that is asked about the nearest player, and the
-- only one the door knows is player 1 (collectPlCharactors). So player 2 makes the same request from the same distance, as
-- themselves, and is the one the door is told about when they are nearer. Every door that swings is an
-- EsGimmickDoorBase, with one leaf or two. Automatic ones already open to anybody, and jammed ones stay as they are.
C.door_setup = function()
    local DOOR = "offline.escape.gimmick.action.EsGimmickDoorBase"
    local REST, DELAY, OPEN, CLOSE = 1, 2, 3, 4     -- EsGimmickDoorBase.PeekedRoutine
    local GAP, STUCK, EDGE = 0.65, 1.1, 0.25        -- metres: to the door to open it, the same when they cannot get any nearer, and past its edge
    local PUSH, LONG = 2, 30                        -- frames pointing at it, from the first distance and from the second
    local SLOW, FAST, CHARGE = 0.01, 0.0275, { [0] = 0.0875 }       -- how fast it starts to turn (updatePeeked): walking, running, and diving, by character
    local AIM, FAR, REACH = 0.7071, 50, 1.6         -- 45 degrees, as the game; metres to player 1; and to the middle of the door to be the one who pushes it
    local w = { list = {}, near = {}, at = -1000, n = -1, push = 0, calm = 0, told = 0, lent = 0 }
    local function told(s, ...) if w.told < 60 then w.told = w.told + 1 log.info(string.format(s, ...)) end end
    local function name(d) local go = d:call("get_GameObject") return go and tostring(go:call("get_Name")) or "?" end
    local function leaves(d) local a = d:get_field("_PeekedWork") return a and a:get_elements() or {} end
    local function find()
        local sc = native("get_CurrentScene")
        local all, list, old = sc and sc:call("findComponents(System.Type)", sdk.typeof(DOOR)), {}, {}
        for _, e in ipairs(w.list) do old[e.at] = e end
        for _, d in ipairs(all and all:get_elements() or {}) do
            local e = old[addr(d)] or { d = d:add_ref(), at = addr(d), seen = 0 }
            if e.seen < 3 then                      -- one that has just loaded may not have its place yet, and then it does not move
                local q, go, two = d:call("get_Center"), d:call("get_GameObject"), d:call("get_MyDoorType") == 1
                local z = go and go:call("get_Transform"):call("get_AxisZ")
                local l = z and sqrt(z.x * z.x + z.z * z.z) or 0
                if q and l > 0.01 then e.seen, e.x, e.y, e.z, e.nx, e.nz = e.seen + 1, q.x, q.y, q.z, z.x / l, z.z / l end
                e.half, e.touch = two and 1 or 0.5, two and 1.2 or 0.9      -- half its width, and how near its middle counts as touching it
            end
            if e.x then list[#list + 1] = e end
        end
        if #list ~= #w.list then told("doors in the scene: %d", #list) end
        w.list = list
    end
    local function note(s) C.note = { s = s, t = C.n + 90 } end
    local function manner()                         -- how player 2 comes, as the door looks at it: walking, running or diving
        if C.p2:call("get_IsDodge") == true or C.p2:call("get_IsPunch") == true then return "diving" end
        return C.p2:call("get_IsJog") == true and "running" or "walking"
    end
    local function open(e, p, one, gap)
        local d = e.d
        local away = sqrt((one.x - p.x) ^ 2 + (one.z - p.z) ^ 2)
        local side = d:call("calcSide(via.vec3)", p)
        local busy, asleep, locked = d:call("get_IsOccupied") == true, d:call("isSleepTrigger") == true, d:call("get_IsLocked") == true
        local latch, own = d:call("isValidTriggerUnlock", side) == true, d:get_field("_bCustomJackPremise") == true
        local did, how = "no", manner()
        w.calm = C.n + 60
        if locked or latch then
            note(C.T("LOCKED", "CERRADA"))
            if C.real then C.p2:call("set_DoorLockedStop", true) end        -- they bump into it, as player 1 does
            w.calm = C.n + 120
        elseif away > FAR then note(C.T("%s IS FAR AWAY", "%s ESTÁ LEJOS"):format(C.name1 or C.T("PLAYER 1", "EL JUGADOR 1")))
        elseif not busy and not asleep and not own then
            if C.real then did = tostring(C.R.as(d.call, d, "requestOpenByLever", side)) else did = tostring(d:call("requestForceOpen", side)) end
            w.calm, e.asked, e.waits = C.n + 5, true, nil
        end
        told("door %s: player 2 pushes it %s from %.2f m, side %s, stuck %s, lock %s, busy %s, off %s, own %s, player 1 at %.1f m, opens it: %s", name(d), how, gap, tostring(side), tostring(locked), tostring(latch),
            tostring(busy), tostring(asleep), tostring(own), away, did)
    end
    -- For the log: how the same door goes with each one, to compare them.
    local function watch(e, at, who, gap)
        local d = e.d
        if at ~= e.step then
            if at == DELAY then
                e.since, e.full = C.n, nil
                told("door %s (%s, %d leaves): opened with player %d at %.2f m; waits walking %.2f, running %.2f, diving %.2f", name(d), d:get_type_definition():get_name(), #leaves(d), who, gap,
                    d:get_field("WaitTimerWalk") or -1, d:get_field("WaitTimerRun") or -1, d:get_field("WaitTimerDodge") or -1)
            elseif at == CLOSE and e.since then told("door %s: closes, %d frames after being pushed", name(d), C.n - e.since)
            elseif at == OPEN and e.step == CLOSE then told("door %s: pushed again while it was closing, by player %d", name(d), who) end
            e.step = at
        end
        if at == OPEN and e.since and not e.full then
            local q = leaves(d)[1]
            if q and q:get_field("Value") >= 0.99 then e.full = true told("door %s: fully open %d frames after being pushed, player %d next to it", name(d), C.n - e.since, who) end
        end
    end
    -- What the door reads of player 1 and has to be put right for player 2: how long it waits, how fast it starts to turn after that, and
    -- that someone who dives or charges into it throws it open at any moment.
    local LIMIT = { walking = "WaitTimerWalk", running = "WaitTimerRun", diving = "WaitTimerDodge" }
    local function turns(d, how)
        local v = how == "diving" and (CHARGE[C.p2:call("get_SurvivorType")] or 0.05) or how == "running" and FAST or SLOW
        d:set_field("_RequestedForceOpen", how ~= "walking") d:set_field("_RequestedDodgeOpen", how == "diving")
        for _, one in ipairs(leaves(d)) do one:set_field("Speed", v) end
    end
    local function follow(e, at)
        local d = e.d
        if e.asked and at ~= REST then
            local t, limit = d:get_field("_PeekedTimer"), d:get_field(LIMIT[manner()])
            if at == DELAY and t and limit then t:call("setTimeLimit", limit) end
            e.asked, e.waits = nil, at == DELAY
        end
        if at == OPEN and (e.waits or d:get_field("_RequestedDodgeOpen") ~= true and manner() == "diving") then e.waits = nil turns(d, manner()) end
    end
    function C.doors()
        for k in pairs(w.near) do w.near[k] = nil end
        w.n, w.go = C.n, nil
        if not C.p2 or not C.tr2 or not C.p1 then return end
        if C.n - w.at >= 60 then w.at = C.n find() end
        local p, one, v = C.tr2:call("get_Position"), C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position"), C.dir
        if v and (C.down or C.menu or C.n < w.calm or C.p2:call("get_IsJack") == true) then v = nil end
        local best, gap, far = nil, 0, 1e9
        for _, e in ipairs(w.list) do
            local x, z, ox, oz = p.x - e.x, p.z - e.z, one.x - e.x, one.z - e.z
            local r, o = abs(e.y - p.y) < 2.5 and sqrt(x * x + z * z) or 1e9, abs(e.y - one.y) < 2.5 and sqrt(ox * ox + oz * oz) or 1e9
            if (r < 2.5 or o < 1.5) and e.d:call("get_Valid") == true then
                local mine, opened, at = r < REACH and r < o, e.d:call("get_IsOpened") == true, e.d:get_field("_PeekedRno")
                local across = x * e.nx + z * e.nz
                if mine then w.near[e.at] = true end
                if opened and r < e.touch then e.d:call("requestDoorOpenKeep") end
                if opened and mine then follow(e, at) else e.asked, e.waits = nil, nil end
                watch(e, at, r < o and 2 or 1, abs(r < o and across or ox * e.nx + oz * e.nz))
                if v and not opened and r < far and abs(across) < STUCK and abs(x * e.nz - z * e.nx) < e.half + EDGE and (v.x * e.nx + v.z * e.nz) * (across < 0 and 1 or -1) > AIM then
                    best, gap, far = e, abs(across), r
                end
            end
        end
        if next(w.near) then w.go = C.p2:call("get_GameObject") end
        w.push = best and best == w.best and w.push + 1 or best and 1 or 0
        w.best = best
        if best and (gap < GAP and w.push >= PUSH or w.push >= LONG) then w.push = 0 open(best, p, one, gap) end
    end
    local T = sdk.find_type_definition(DOOR)
    local m = T and T:get_method("getNearestPlCharactor")
    if m then
        local ok, why = pcall(sdk.hook, m, function(args)
            if w.go and w.n == C.n and w.near[sdk.to_int64(args[2])] then thread.get_hook_storage().mine = true end
        end, function(ret)
            local go = thread.get_hook_storage().mine and C.p2 and w.go
            if not go or go:call("get_Valid") ~= true then return ret end
            if w.lent == 0 then told("the door takes player 2 as the one who pushes it") end
            w.lent = w.lent + 1
            return sdk.to_ptr(addr(go))
        end)
        if not ok then log.info("doors do not feel player 2: " .. tostring(why)) end
    end
end
C.door_setup()
---------------------------------------------------------------- player 2 not walking
-- After a scene or a change of area the character may be left with restrictions of the story: it aims and fires
-- but does not take the order to walk. They are removed and, if that is not enough, it is moved by hand until it walks again.
C.walk_setup = function()
    local WAIT, SPEED = 0.6, 2.5                    -- seconds without moving, and metres per second by hand
    local LAYERS = { 3, 4, 5, 6, 7 }                -- SurvivorDefine.Restriction.Layer: grabs, scene, manager, interaction and mechanisms
    local s = { bad = 0, logs = 0 }
    local function told(t) if s.logs < 24 then s.logs = s.logs + 1 log.info(t) end end
    local function get(o, m) local ok, v = pcall(function() return o:call(m) end) if ok then return v end end
    function C.loose(say)                           -- removes what holds it back; with say, logs how it was
        local c = C.p2
        local w, r, j = get(c, "get_WallHitChecker"), get(c, "get_RestrictionCollector"), obj(get(c, "get_JackDominator"))
        if say then
            told(string.format("does not walk: event %s, waiting for a scene %s, bumping %s, walls %s, jog %s, walk %s, floor %s, restrictions %s, grabbed %s/%s; motions %s", tostring(get(c, "get_IsEvent")),
                tostring(get(c, "get_EventIdleNo")), tostring(get(c, "get_CharacterControllerEnabled")), tostring(w and get(w, "get_IsContact")), tostring(w and get(w, "get_PermitJog")), tostring(w and get(w, "get_PermitWalk")),
                tostring(get(c, "get_GroundFixerEnabled")), tostring(r and get(r, "get_MergedTarget")), tostring(get(c, "get_IsJack")), tostring(j and get(j, "get_JackedOrJacking")), moves()))
        end
        if C.p1 and C.p1:call("get_IsEvent") == true then return end     -- in the middle of a scene the game is in charge
        if get(c, "get_IsEvent") == true then c:call("setEventMode", false) end
        if (get(c, "get_EventIdleNo") or 0) ~= 0 then c:call("set_EventIdleNo", 0) end
        if r then for _, l in ipairs(LAYERS) do r:call("unregister(" .. N .. "SurvivorDefine.Restriction.Layer)", l) end end
        if get(c, "get_CharacterControllerEnabled") == false then c:call("set_CharacterControllerEnabled", true) end
        if get(c, "get_GroundFixerEnabled") == false then c:call("set_GroundFixerEnabled", true) end
        if j and get(c, "get_IsJackFromEnemy") ~= true and get(j, "get_JackedOrJacking") == true then j:call("rejectSelf") end
        if w then w:call("resetCondition") end
        s.from, s.bad, s.hand = nil, 0, nil
    end
    function C.walk(p, on, dt)                      -- every frame; on: the stick asks to walk
        if not on then s.from, s.hand = nil, nil return end
        local goes = C.p2:call("get_IsWalk") == true or C.p2:call("get_IsJog") == true
        if s.hand then
            if goes then s.hand, s.bad = nil, 0 told("walks by itself again") return end
            local v, k = C.dir, SPEED * dt
            if v and free_part(p.x, p.y + 1, p.z, v.x * 0.5, 0, v.z * 0.5) >= 0.95 then C.p2:call("setPosition", Vector3f.new(p.x + v.x * k, p.y, p.z + v.z * k)) end
            return
        end
        if not s.from then s.from = { x = p.x, z = p.z, t = 0 } end
        s.from.t = s.from.t + dt
        if s.from.t < WAIT then return end
        local d = sqrt((p.x - s.from.x) ^ 2 + (p.z - s.from.z) ^ 2)
        s.from = nil
        if goes or d > 0.05 then s.bad = 0 return end
        local n = s.bad + 1
        if n == 1 then C.loose(true) else told("still not walking: moving it by hand") s.hand = true end
        s.bad = n
    end
end
C.walk_setup()
---------------------------------------------------------------- player 2 left far behind
-- The game loads areas with player 1 in mind: when they walk away it drops the place where player 2 is, or part of what they see. What player
-- 2's place needs is added to what the game keeps on, and while they are not too far apart nothing goes off. If something does all the same, they
-- go with player 1. Each character knows which map it is on (StayAreaController) and the game knows the step of each map: if player 2's
-- is no longer active, or there is no floor, they come back. But a place is made of several maps, and the wall in front
-- of player 2 may be of another one than the floor they stand on: what they have around is watched too.
C.stay_setup = function()
    local ACTIVE = 11                               -- EnvironmentStandbyController.Step
    local WAIT, SLOW, CALM, MOST = 3, 12, 180, 60   -- checks in a row (one every 5 frames), the same for what may still come back, frames between two returns, and metres
    local REACH, CLOSE, KEEP = 15, 8, 90            -- metres that are watched around player 2, metres where one thing is enough, and frames that what was seen counts
    local OWN, SEEN = 1 | 8, 1 | 4 | 8              -- EnvironmentStandbyController.FolderActivateReason: SceneActivate and LinkDraw; and also 4, seen through an open door
    local s = { was = {}, bad = 0, calm = 0, logs = {}, seen = {}, known = {}, count = 0, turn = 0, lists = 0 }
    local function told(t, what)                    -- each kind of line has its own allowance: the ones that repeat do not leave the rest without
        what = what or "all"
        s.logs[what] = (s.logs[what] or 0) + 1
        if s.logs[what] <= 40 then log.info(t) end
    end
    local function map(c)                           -- the last valid map and its step; step -1: the game no longer has it
        local a, m = c:call("get_StayArea"), single("EnvironmentStandbyManager")
        local id = a and a:call("get_LastAvailitySceneMapID") or 0
        if not m or id <= 0 then return 0 end
        local e = m:call("getStandbyController", id)
        return id, e and e:call("get_CurrentStep") or -1
    end
    local function floor_at(p) return free_part(p.x, p.y + 1, p.z, 0, -4, 0) < 0.98 end
    local function near(id, f)                      -- the maps with a number close to that one: those of a place go one after another
        local m = single("EnvironmentStandbyManager")
        for i = max(1, id - 20), m and id + 20 or 0 do
            local ok, e = pcall(m.call, m, "getStandbyController", i)
            if ok and e then f(i, e, e:get_field("CurrentFolderActivateReason") or 0) end
        end
    end
    -- What the game keeps on is what player 1's place needs: their map, the ones next to it and the ones seen from it. The ones a bit further are
    -- ready, but not on. That list is made again when player 1 changes map, and what is no longer in it goes off, even if player 2 is looking at it.
    -- Player 2's place gets the same (as in EnvironmentStandbyManager.listup_body), right after the game has made the list and before anything goes
    -- off. It only adds: whatever player 1 needs stays as it is, and is loaded first.
    local ON, READY, ANY = 3, 2, 6                  -- EnvironmentStandbyController.Target: Active and Standby; and Map.Area: all of them
    local LATER, SPARE, LOADED = 4, 5, 8            -- AreaLoadReason: NextAdditional and Standby; and the step from which a map is in memory
    local also = { was = {}, t = 0, short = 0 }
    local function contexts() local m = single("EnvironmentStandbyManager") return m and m:get_field("EnvironmentStandbyControllerList") end
    local function target(e, k) local v = e:get_field(k) return v and v:get_field("Target") or 0 end
    local function place(c)                         -- where someone is: the map, the area inside it, and which part of the story it is of
        local a, m = c:call("get_StayArea"), single("EnvironmentStandbyManager")
        local id = a and a:call("get_LastAvailitySceneMapID") or 0
        local e = m and id > 0 and m:call("getStandbyController", id)
        if e then return id, a:call("get_LastAvailitySceneMapArea") or 0, e:get_field("MyLocation") end
    end
    local function apart()                          -- metres between both
        local a, b = C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position"), C.tr2:call("get_Position")
        return sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
    end
    local function theirs()                         -- player 2's map and area in one number, if their place can be kept on: close enough, and in the same part of the story
        if not C.p1 or not C.p2 or not C.tr2 or apart() > MOST then return end
        local _, _, here = place(C.p1)
        local id, area, there = place(C.p2)
        if id and here == there then return id * 8 + area, there end
    end
    local function links(g, loc)                    -- maps that go with others without being next to them, such as what is seen far away: { of this one, in this area, that one }
        local all = g:get_field("AdditionalStandbyTableList")
        local key = tostring(loc) .. " " .. (all and all:call("get_Count") or 0)
        if also.links and also.links.key == key then return also.links end
        local l = { key = key }
        each(all, function(t)
            if t:get_field("Location") ~= loc then return end
            each(t:get_field("List"), function(c)
                if c:get_field("Enable") ~= true then return end
                local a, b = c:get_field("MyselfMap"), c:get_field("TargetMap")
                l[#l + 1] = { a, c:get_field("MyselfArea"), b }
                if c:get_field("BothWays") == true then l[#l + 1] = { b, c:get_field("TargetArea"), a } end
            end)
        end)
        also.links = l
        return l
    end
    local function needs(id, area, loc)             -- what a place needs: each map, on or ready
        local g = single("MansionManager")
        local l, need, seen, line = links(g, loc), { [id] = ON }, { [id * 8 + area] = true }, { { id, area } }
        local function with(q, how) for _, k in ipairs(l) do if k[1] == q[1] and (q[2] == ANY or k[2] == q[2]) then need[k[3]] = max(need[k[3]] or 0, how) end end end
        with(line[1], ON)
        for hop = 1, min(2, max(1, g:call("getRecommandStandbyHopcount", id) or 1)) do
            local after = {}
            for _, q in ipairs(line) do
                local e = g:call("getNeighboringAreaInfo", q[1], q[2])
                each(e and e:get_field("NeighboringList"), function(k)
                    local to, at = k:get_field("MapID"), k:get_field("Area")
                    if seen[to * 8 + at] then return end
                    seen[to * 8 + at] = true
                    after[#after + 1] = { to, at }
                    need[to] = max(need[to] or 0, hop == 1 and ON or READY)
                    if hop == 1 then with({ to, at }, READY) end
                end)
            end
            line = after
        end
        return need
    end
    local function add()                            -- the game has just made its list
        local key, loc = theirs()
        also.key, also.need = key, nil
        if not key then also.was = {} return end
        local all, new, scene = contexts(), {}, C.p1:call("get_IsEvent") == true
        also.need = needs(key // 8, key % 8, loc)
        for i, how in pairs(also.need) do
            local e = all:get_element(i)
            local c = e and e:get_field("RefController")
            if c and c:call("get_Valid") == true and max(target(e, "CurrentStatus"), target(e, "ExternalStatus")) < how then
                if scene and (c:call("get_CurrentStep") or 0) < LOADED then also.key = nil      -- a scene has its own things to load: nothing new until it ends
                else
                    e:call("setExternalRequest", how, how == ON and LATER or SPARE)
                    if how == ON then new[#new + 1] = i end
                end
            end
        end
        for i in pairs(also.was) do if also.need[i] ~= ON then also.was[i] = nil end end
        table.sort(new)
        if #new > 0 then told(string.format("kept on for player 2, on map %d: %s", key // 8, table.concat(new, ", ")), "kept") end
    end
    sdk.hook(sdk.find_type_definition(N .. "EnvironmentStandbyManager"):get_method("updateLoadMapInfo"), nil, function(ret) try("maps of player 2", add) return ret end)
    local function again(key)                       -- player 2 has changed place, or left: the list has to be made once more
        if key == also.key or C.n < also.t then return end
        also.t = C.n + 30
        single("EnvironmentStandbyManager"):call("requestToRecheckArea")
    end
    local function short()                          -- a map of their place that was on, and that the game does not keep on in spite of all this
        local all = also.need and contexts()
        for i, how in pairs(all and also.need or {}) do
            local e = how == ON and all:get_element(i)
            local c = e and e:get_field("RefController")
            if c and c:call("get_CurrentStep") == ACTIVE then also.was[i] = true
            elseif also.was[i] and (not c or target(e, "CurrentStatus") < ON) then return i end
        end
    end
    -- The map something is of, with the folder that the game switches on and off, or else the folder it is in. The walls and floors of a map are
    -- one object, which says its number (StaticCompoundController); of the rest, the map is one of the folders above it.
    local function home(go, id)
        local f = go:call("get_Folder")
        local still = f and comp(go, N .. "StaticCompoundController")
        local n = still and still:get_field("AssignMapID") or 0
        local k = n > 0 and n or addr(f)
        if f and not s.known[k] then
            if s.count > 150 then s.known, s.count = {}, 0 end
            local e
            near(n > 0 and n or id, function(i, c)
                local r = c:get_field("RefFolder")
                local q, up = r and (i == n and r or n == 0 and f), 0
                while q and up < 16 and not e do
                    if addr(q) == addr(r) then e = { c = c, f = r, i = i } end
                    q, up = q:call("get_Parent"), up + 1
                end
            end)
            e = e or { f = f }
            s.known[k], s.count = { own = f:add_ref(), f = e.f:add_ref(), c = e.c and e.c:add_ref(), name = tostring(e.f:call("get_Name")) .. (e.i and " (map " .. e.i .. ")" or ", of no map") }, s.count + 1
            told("around player 2: " .. s.known[k].name, "around")
        end
        return f and s.known[k]
    end
    local function why_on(of) return of.c:get_field("CurrentFolderActivateReason") or 0 end
    local function off(of, live)                    -- live: it was active when it was seen
        if of.c and (of.c:call("get_Valid") ~= true or why_on(of) & SEEN == 0) then return true end
        return of.f:call("get_Valid") ~= true or of.f:call("get_Draw") ~= true or live and of.f:call("get_Active") ~= true
    end
    local function look(p, id)                      -- two rays in each check, out of twelve directions and the floor
        for _ = 1, 2 do
            local i = s.turn % 13 + 1
            local e, a = s.seen[i], i * pi / 6
            s.turn = i
            if not (e and C.n - e.t <= KEEP and off(e.of, e.live)) then
                local h, _, _, q = C.ray(p.x, p.y + 1.2, p.z, i < 13 and sin(a) * REACH or 0, i < 13 and 0 or -2.5, i < 13 and cos(a) * REACH or 0)
                local go = h and h:get_field("GameObject")
                local of = go and go:call("get_Valid") == true and home(go, id)
                if of and (off(of) or of.c and why_on(of) & OWN == 0) then of = nil end
                s.seen[i] = of and { of = of, live = of.f:call("get_Active") == true, x = q.x, y = q.y, z = q.z, t = C.n } or nil
            end
        end
    end
    local function lost(p)                          -- what was around them and is not drawn any more, with nothing in front of it
        local n, best, r = 0, nil, 1e9
        for i = 1, 13 do
            local e = s.seen[i]
            if e and C.n - e.t <= KEEP and off(e.of, e.live) then
                local dx, dy, dz = e.x - p.x, e.y - p.y - 1.2, e.z - p.z
                if free_part(p.x, p.y + 1.2, p.z, dx * 0.9, dy * 0.9, dz * 0.9) >= 0.9 then
                    local d = sqrt(dx * dx + dy * dy + dz * dz)
                    n, e.t = n + 1, C.n
                    if d < r then best, r = e, d end
                end
            end
        end
        if n > 1 or r < CLOSE then return best.of.name, r end
    end
    -- Next to player 1, where there is room and floor at about their height: first on the sides, then behind, in front and in between,
    -- and then the same closer. If nowhere will do, where they stand; and if the rays do not see their floor either, on the right.
    local SIDES = { { 1, 0, "on the right" }, { -1, 0, "on the left" }, { 0, -1, "behind" }, { 0, 1, "in front" }, { 0.7, -0.7, "behind, on the right" }, { -0.7, -0.7, "behind, on the left" },
        { 0.7, 0.7, "in front, on the right" }, { -0.7, 0.7, "in front, on the left" } }
    local function spot(p, x, z)
        for _, far in ipairs({ 0.9, 0.6 }) do
            for _, k in ipairs(SIDES) do
                local dx, dz = (x.x * k[1] + z.x * k[2]) * far, (x.z * k[1] + z.z * k[2]) * far
                if free_part(p.x, p.y + 1, p.z, dx * 1.3, 0, dz * 1.3) >= 0.95 then
                    local d = free_part(p.x + dx, p.y + 1, p.z + dz, 0, -1.6, 0) * 1.6 + 0.2         -- from a metre above, how far the floor is
                    if d > 0.6 and d < 1.75 then return Vector3f.new(p.x + dx, p.y + 1 - d, p.z + dz), k[3] end
                end
            end
        end
        if floor_at(p) then return Vector3f.new(p.x, p.y, p.z), "in the same place" end
        return Vector3f.new(p.x + x.x * 0.9, p.y, p.z + x.z * 0.9), "on the right, without seeing the floor"
    end
    function C.beside()                             -- also how they are turned and where they look
        local t = C.p1:call("get_GameObject"):call("get_Transform")
        local p, x, z = t:call("get_Position"), t:call("get_AxisX"), t:call("get_AxisZ")
        local to, how = spot(p, x, z)
        told(string.format("next to player 1: %s, %.2f m higher", how, to.y - p.y))
        return to, t:call("get_Rotation"), z
    end
    function C.bring()
        if not C.real then C.loose() end
        C.p2:call("setPosition", (C.beside()))
        s.bad, s.calm, s.seen, also.short = 0, C.n + CALM, {}, 0
    end
    function C.stay()                               -- every 5 frames
        if not C.p1 or C.menu then return end
        if not C.p2 or not C.tr2 then return again() end
        if C.p1:call("get_IsEvent") == true then s.bad, s.seen = 0, {} return end       -- a scene changes the maps as it likes
        again((theirs()))
        local one, p, far = C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position"), C.tr2:call("get_Position"), apart()
        local id1 = map(C.p1)
        local id, at = map(C.p2)
        if at == ACTIVE then s.was[id] = true end
        if id ~= s.id or at ~= s.at then
            s.id, s.at = id, at
            told(string.format("area of player 2: map %d, step %s; player 1 on map %d, at %.1f m", id, tostring(at), id1, far))
        end
        if id1 ~= s.id1 then s.id1, s.list = id1, C.n + 120 end
        if s.list and C.n >= s.list and s.lists < 25 then       -- for the log: what the game keeps on for each place of player 1
            local on, n, all = {}, { 0, 0, 0 }, contexts()
            s.list, s.lists = nil, s.lists + 1
            near(id1, function(i, _, m) if m ~= 0 then on[#on + 1] = i .. (m & 1 ~= 0 and "" or m & 8 ~= 0 and " (only drawn)" or " (through a door)") end end)
            for _, e in ipairs(all and all:get_elements() or {}) do local k = target(e, "CurrentStatus") if n[k] then n[k] = n[k] + 1 end end
            log.info(string.format("with player 1 on map %d the maps switched on are %s; player 2 on map %d, at %.1f m; in all, %d on and %d ready", id1, table.concat(on, ", "), id, far, n[ON], n[READY]))
        end
        local what, r = lost(p)
        look(p, id > 0 and id or id1)
        local off1 = short()
        also.short = off1 and also.short + 1 or 0
        if C.n < s.calm then s.bad = 0 return end
        local why
        if far > MOST then why = "too far away"
        elseif id ~= id1 and at ~= ACTIVE and s.was[id] then why = "its area was unloaded"
        elseif what and (far > 4 or id ~= id1) then why = string.format("%s, %.1f m from it, was switched off", what, r)
        elseif also.short >= SLOW and (far > 4 or id ~= id1) then why = string.format("map %d, which is part of its place, was switched off", off1)
        elseif far > 4 and not floor_at(p) and floor_at(one) then why = "no floor" end
        s.bad = why and s.bad + 1 or 0
        -- not in the hands of a zombie, nor while either of them goes through a passage: right after
        if s.bad < WAIT or C.p2:call("get_IsJack") == true or C.p1:call("get_IsJackFromGimmick") == true or C.pass and (C.pass.now or C.pass.move) then return end
        told(string.format("back to player 1: %s, at %.1f m, map %d step %s, player 1 on map %d", why, far, id, tostring(at), id1), "back")
        C.bring()
        C.note = { s = C.T("BACK WITH %s", "VUELVE CON %s"):format(C.name1 or C.T("PLAYER 1", "EL JUGADOR 1")), t = C.n + 120 }
    end
end
C.stay_setup()
---------------------------------------------------------------- player 2's pace
-- Player 2 walks with the motions of the playable characters, but turns and speeds up with the settings of a companion. They get
-- player 1's turn dampers. The speed of each is measured too and, if player 2 is faster, the speed of the walking and
-- jogging motions is lowered until both match.
C.gait_setup = function()
    local FROM = { char = 0xC8, hold = 0xD0, move = 0xD8, jog = 0xE0 }      -- DampingParam of PlayerController: what is left and in how long
    local TO = 0x20                                 -- NpcRotationParamUserData.Speed
    local PAIRS = { { "CharacterRotationSpeed", "Jog", "char" }, { "CharacterRotationSpeed", "Default", "char" }, { "CharacterRotationSpeed", "Hold", "hold" },
        { "MoveRotationSpeed", "Jog", "jog" }, { "MoveRotationSpeed", "Move", "jog" }, { "MoveRotationSpeed", "Strafe", "move" } }
    local LEAST, SPAN = 0.6, 0.4                    -- the slowest it can be set to, and seconds of each measure
    local w = { { fast = {}, turn = {} }, { fast = {}, turn = {} }, base = 1, factor = 1, logs = 0, stuck = 0 }
    C.pace = w
    local function told(t) if w.logs < 40 then w.logs = w.logs + 1 log.info(t) end end
    local function turns()                          -- the turn settings
        local from, to = comp(C.p1:call("get_GameObject"), N .. "survivor.player.PlayerController"), C.ctrl:call("get_Param")
        if not from or not to then return end
        local done = {}                             -- two cases may share the same file: the first one counts
        for _, q in ipairs(PAIRS) do
            local set = to:get_field(q[1])
            local u = set and set:get_field(q[2])
            local id = addr(u)
            if id ~= 0 and not done[id] then
                done[id] = true
                local at = FROM[q[3]]
                local a, t, a0, t0 = from:read_float(at), from:read_float(at + 4), u:read_float(TO), u:read_float(TO + 4)
                if a >= 0 and a <= 1 and t >= 0 and t < 10 and a0 >= 0 and a0 <= 1 and t0 >= 0 and t0 < 10 and (a ~= a0 or t ~= t0) then
                    u:write_float(TO, a) u:write_float(TO + 4, t)
                    told(string.format("turn of player 2, %s %s: from %.3f in %.3f s to %.3f in %.3f s", q[1], q[2], a0, t0, a, t))
                end
            end
        end
    end
    local function kind(c)
        if c:call("get_IsHold") == true or c:call("get_IsJack") == true or c:call("get_IsEvent") == true then return end
        return c:call("get_IsJog") == true and "jog" or c:call("get_IsWalk") == true and "walk" or nil
    end
    local function hurt(k, v) return k and (v or 0) > 0 and k .. v or k end      -- a hurt character is slower: measured separately
    local function keep(l, v) l[#l + 1] = v if #l > 30 then table.remove(l, 1) end end
    local function high(l)                          -- among the highest, without the extreme: a single measure can be wrong
        if not l or #l < 3 then return end
        local o = {}
        for i, v in ipairs(l) do o[i] = v end
        table.sort(o)
        return o[max(1, floor(#o * 0.8))]
    end
    local function meter(m, k, tr, dt, play)        -- measures in stretches; the first of each run is the start and does not count
        local p, z = tr:call("get_Position"), tr:call("get_AxisZ")
        local yaw = math.atan(z.x, z.z)
        if k ~= m.k then m.k, m.t, m.d, m.a, m.first = k, 0, 0, 0, true
        elseif k then
            local d = sqrt((p.x - m.x) ^ 2 + (p.z - m.z) ^ 2)
            if d > 1 then m.k = nil return end      -- it was moved somewhere else
            m.t, m.d, m.a = m.t + dt, m.d + d, m.a + abs((yaw - m.yaw + pi) % (2 * pi) - pi)
            if m.t >= SPAN then
                local v, a = m.d / m.t, m.a / m.t
                if not m.first and v > 0.3 then
                    if a < 0.35 then m.fast[k] = m.fast[k] or {} keep(m.fast[k], v / play)
                    elseif k:sub(1, 3) == "jog" then keep(m.turn, a) end
                end
                m.t, m.d, m.a, m.first = 0, 0, 0, false
            end
        end
        m.x, m.z, m.yaw = p.x, p.z, yaw
    end
    function C.gait()                               -- every frame, before the game moves the characters
        if not C.p1 or not C.p2 or not C.tr2 or not C.ctrl or C.menu then return end
        if C.n % 120 == 7 then turns() end
        local now = os.clock()
        local dt = now - (w.at or now)
        w.at = now
        if dt <= 0 or dt > 0.1 then return end
        local msc = C.p2:call("get_NpcMotionSpeedController")
        local mo = msc and msc:call("get_Motion")
        local play = mo and mo:call("get_PlaySpeed") or 1
        if play < 0.1 or play > 4 then play = 1 end
        local k = hurt(kind(C.p2), C.vital)
        meter(w[1], hurt(kind(C.p1), C.p1:call("get_HitPointVital")), C.p1:call("get_GameObject"):call("get_Transform"), dt, 1)
        meter(w[2], k, C.tr2, dt, play * (w.layer or 1))
        -- the game multiplies what is asked by its own (orders, tiredness, water): worked out by comparing what was asked with what was left
        if w.base == 1 or abs(play - 1) > 0.001 then w.factor = min(2, max(0.5, play / w.base)) end
        local a, b = high(w[1].fast[k]), high(w[2].fast[k])
        -- little by little: a sudden change looks like a jerk
        local to = k and (a and b and max(LEAST, min(1, a / b)) or w.goal) or nil
        if to then w.goal, w.eased = to, (w.eased or 1) + max(-0.003, min(0.003, to - (w.eased or 1))) end
        local want = to and w.eased
        w.base = want and want / w.factor or 1
        if msc and want then msc:call("set_PlaySpeed", w.base) end
        -- if the game does not let the request through, the body layer is slowed down
        w.stuck = want and want < 0.97 and abs(play - 1) < 0.001 and w.stuck + 1 or 0
        if w.stuck == 30 and not w.byhand then w.byhand = true told("the speed asked for does not reach the character: slowing down the body layer") end
        local layer = w.byhand and want or nil
        if layer or w.layer then
            local l = mo and mo:call("getLayer", 0)
            if l then l:call("set_Speed", layer or 1) end
            w.layer = l and layer or nil
        end
        if C.n % 600 == 0 and (w[2].fast.jog or w[1].fast.jog) then
            local function s(v) return v and string.format("%.2f", v) or "?" end
            told(string.format("pace, in m/s: player 1 jogs %s and walks %s, player 2 jogs %s and walks %s; turning while jogging, in degrees/s: %s and %s; speed asked %s, left at %.2f", s(high(w[1].fast.jog)), s(high(w[1].fast.walk)),
                s(high(w[2].fast.jog)), s(high(w[2].fast.walk)), s((high(w[1].turn) or 0) * 180 / pi), s((high(w[2].turn) or 0) * 180 / pi), s(want), play))
        end
    end
end
C.gait_setup()
---------------------------------------------------------------- passages with an animation
-- Half-open shutters and narrow gaps: the game crosses them with an animation of its own that only player 1 knows how to ask
-- for. The X appears next to one, and nothing happens until it is pressed. It asks for the same animation and, while the game
-- sets it up, the character is changed. It goes on by itself to the other side, without touching player 1's camera, stick, buttons
-- or story flags. If the game refuses, and in the other passages (ladders, jumps), the character walks to the far end.
C.pass_setup = function()
    local AT = N .. "escape.gimmick.action."
    local KINDS = { { AT .. "EsGimmickCreep", "startCreep", 900 }, { AT .. "EsGimmickWalkCramped", "startWalk", 900 },
        { AT .. "EsGimmickTerrainJump", nil, 420 } }            -- what it starts with, and the frames it may last; half-open shutters are of the last kind
    local X = 32 | 131072
    local REACH, SIDE = 1.6, 1.25                               -- metres to the entrance, and from a shutter to each of its entrances
    local w = { list = {}, used = {}, known = {}, trails = {}, no = {}, at = -1000, calm = 0, told = 0 }
    C.pass = w
    local function told(s) if w.told < 90 then w.told = w.told + 1 log.info(s) end end
    local function name(o) local go = o and o:call("get_GameObject") return go and tostring(go:call("get_Name")) or "?" end
    local function flat(a, b) return sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
    local function copy(p) return { x = p.x, y = p.y, z = p.z } end
    local function place(c) return copy(c:call("get_GameObject"):call("get_Transform"):call("get_Position")) end

    -- While the game works on player 2's passage, what it asks of player 1 does not reach them. The game updates several mechanisms at
    -- once, each in its own thread: w.own says in which one.
    local function class(n) return sdk.find_type_definition(n) end
    local function own() return w.own ~= nil and w.own == thread.get_id() end
    local function mute() if own() or C.real and __ctx.inside() then return sdk.PreHookResult.SKIP_ORIGINAL end end
    -- Where to face comes from a point of the skeleton of whoever crosses, and the motion is Jill's: in hers that point looks ahead
    -- and in Carlos's it looks back, so he turned around and went in backwards. Without the point the game turns the whole body.
    local function facing(param)
        local p = obj(sdk.to_managed_object(param))
        local r = p and obj(p:get_field("InterpRot"))
        if r and r:get_type_definition():get_full_name():find("TargetRotNullOffset", 1, true) then r:set_field("_NullOfs", nil) end
    end
    sdk.hook(class(N .. "gimmick.action.PlayerJackBase"):get_method("execPlayerJack"), function(args)
        if not own() or not C.p2 then return end
        args[4] = sdk.to_ptr(addr(C.p2:call("get_GameObject")))
        if C.real then try("facing", facing, args[3]) end
    end, nil)
    -- where along the width they stand: the game takes it from where player 1 is. The place travels as "there is a value" and three numbers
    sdk.hook(class(KINDS[3][1]):get_method("startJackSub"), function(args)
        if own() and w.lane and not C.real then __ctx.set(sdk.to_int64(args[3]) + 0x10, "f", w.lane) end
    end, nil)
    for _, m in ipairs({ { "camera.CameraSystem", "setOverwriteGimmickParam" }, { "escape.player.EsChangeGimmickTwirlerCamera", "StartCamera" },
        { "escape.player.EsChangeGimmickTwirlerCamera", "EndCamera" }, { "escape.gimmick.action.EsGimmickTownBehviorBase", "setFlag" } }) do
        sdk.hook(class(N .. m[1]):get_method(m[2]), mute, nil)
    end
    for m, v in pairs({ isFront = 1, isBack = 0 }) do       -- the stick: always forward
        sdk.hook(class(N .. "InputSystem"):get_method(m .. "(" .. N .. "InputDefine.Kind, System.Single, System.Boolean)"), nil, function(ret)
            if own() then return sdk.to_ptr(v) end
            return ret
        end)
    end
    for _, k in ipairs(KINDS) do
        sdk.hook(class(k[1]):get_method("updateGimmick"), function(args)
            if w.now and w.now.id == sdk.to_int64(args[2]) then w.own = thread.get_id() end
        end, function(ret) if own() then w.own = nil end return ret end)
    end

    -- Each passage is a straight line: e.p is where the mechanism is, (ux, uz) the way it is crossed, and e[1] and e[2] its entrances, A
    -- and B as startJack numbers them.
    local function along(e, d, c) c = c or 0 return { x = e.p.x + e.ux * d + e.uz * c, y = e.p.y, z = e.p.z + e.uz * d - e.ux * c } end
    local function deep(e, p) return (p.x - e.p.x) * e.ux + (p.z - e.p.z) * e.uz end          -- how far past the mechanism
    local function aside(e, p) return (p.x - e.p.x) * e.uz - (p.z - e.p.z) * e.ux end         -- and how far to the side
    local function ends(g, i, e)
        if i == 2 then
            local function child(n)
                local c = class(N .. "Util"):get_method("findChild(via.GameObject, System.String)"):call(nil, g:call("get_GameObject"), n)
                return c and copy(c:call("get_Transform"):call("get_Position"))
            end
            return child("StartOffset"), child("ReverseOffset")
        end
        local l, o = g:get_field("StartLength"), i == 3 and g:get_field("_DistMoveStartOffset") or 0
        e.n = string.format("length %s and %s", tostring(l), tostring(o))
        if l then return along(e, -o), along(e, l + o) end
    end
    local function entry(g, i)
        local t = g:call("get_GameObject"):call("get_Transform")
        local z = t:call("get_AxisZ")
        if z.x * z.x + z.z * z.z < 0.25 then z = t:call("get_AxisX") end
        if z.x * z.x + z.z * z.z < 0.25 then error("unknown which way it is crossed " .. name(g)) end
        local d = max(0.01, sqrt(z.x * z.x + z.z * z.z))
        local e = { g = g:add_ref(), id = addr(g), kind = i, start = KINDS[i][2], p = copy(t:call("get_Position")), ux = z.x / d, uz = z.z / d }
        local k = w.known[e.id] or {}
        w.known[e.id] = k
        local ok, a, b = pcall(ends, g, i, e)
        local r = ok and a and b and flat(a, b) or -1
        local how = "from the game"
        if k.trail then how, a, b = "where player 1 went through", k.trail[1], k.trail[2]
        elseif not (r > 0.8 and r < 15) then        -- it could not be read, or it cannot be
            how = ok and "by guess" or "by guess, " .. tostring(a)
            a, b = along(e, -SIDE), along(e, SIDE)
        end
        e.trail, e[1], e[2] = k.trail ~= nil, a, b
        if k.how ~= how then
            k.how = how
            told(string.format("passage %s: at %.2f %.2f %.2f, crossed towards %.2f %.2f, %s, entrances %s: %.1f %.1f and %.1f %.1f, off %s, busy %s", name(g), e.p.x, e.p.y, e.p.z, e.ux, e.uz, e.n or "no length", how, a.x, a.z, b.x, b.z,
                tostring(i ~= 2 and g:call("isSleepTrigger")), tostring(g:call("get_IsOccupied"))))
        end
        return e
    end
    local function find()
        local sc = native("get_CurrentScene")
        local list, had, n = {}, {}, {}
        local function add(g, i)
            local ok, e = pcall(entry, g, i)
            if ok then list[#list + 1] = e had[e.id] = true
            elseif w.bad ~= e then w.bad = e told("a passage could not be read: " .. tostring(e)) end
        end
        for i, k in ipairs(KINDS) do
            local all = sc and sc:call("findComponents(System.Type)", sdk.typeof(k[1]))
            local els = all and all:get_elements() or {}
            n[i] = #els
            for _, g in ipairs(els) do add(g, i) end
        end
        for id, u in pairs(w.used) do               -- the ones player 1 used and the search did not bring
            if u.g:call("get_Valid") ~= true then w.used[id] = nil elseif not had[id] then add(u.g, u.i) end
        end
        local s = table.concat(n, "/") .. ", usable " .. #list
        if s ~= w.counts then w.counts = s told("passages with an animation in the scene, crouching, sideways and shutters: " .. s) end
        w.list = list
    end

    local function slide(from, to, why)             -- walking from one end to the other, with nothing in the way
        local d = max(0.1, flat(from, to))
        told(string.format("passage on foot, %s: %.1f m", why, d))
        w.move, w.now = { a = copy(from), b = to, t = 0, n = max(30, floor(d / 2.4 * 60)), v = d > 0.5 and Vector3f.new((to.x - from.x) / d, 0, (to.z - from.z) / d) or nil }, nil
    end
    local function carry(m)                         -- one frame of that path; it starts and stops smoothly
        m.t = m.t + 1
        local k = min(1, m.t / m.n)
        local s = 0.75 * k + 0.25 * k * k * (3 - 2 * k)
        C.p2:call("setPosition", Vector3f.new(m.a.x + (m.b.x - m.a.x) * s, m.a.y + (m.b.y - m.a.y) * s + 0.05, m.a.z + (m.b.z - m.a.z) * s))
        return k == 1
    end
    local function moving()
        local m = w.move
        if C.down or C.p2:call("get_IsJack") == true then w.move = nil return end
        if m.v and not C.real then                  -- and the legs go along
            C.dir, C.power, C.jog, C.order = m.v, 1, true, JOG
            C.ctrl:call("setOverrideMoveDir", m.v)
            C.ctrl:call("setOverrideCharDir", m.v)
        end
        if carry(m) then w.move, w.calm = nil, C.n + 45 end
    end
    local function beyond(e, side, p)               -- where it ends; a shutter is thin: they always end up well on the other side
        local b = e[3 - side]
        if e.kind ~= 3 or e.trail then return b end
        local s = side == 1 and 1 or -1
        local to = along(e, s * max(SIDE, s * deep(e, b)), max(-0.5, min(0.5, aside(e, p))))
        to.y = p.y
        return to
    end
    local function lane(e, p)                       -- the same sum startJack does with player 1's place
        local a, r = e.g:get_field("_AreaLimit"), e.g:get_field("_colWidth")
        local l, m = a and a:get_field("leftLimit"), a and a:get_field("rightLimit")
        return l and m and r and max(0.5 - (r + m), min(r - l - 0.5, aside(e, p))) or nil
    end
    local function start(e, side, p)
        w.calm = C.n + 20
        if e.g:call("get_Valid") ~= true then w.at = -1000 return end
        if C.p1:call("get_IsJackFromGimmick") == true and flat(place(C.p1), p) < 4 then return told("player 1 is going through: wait for them") end
        local to = beyond(e, side, p)
        if (w.no[e.id] or 0) >= 2 then return slide(p, to, "the game does not give the animation") end
        local j = C.p2:call("get_JackDominator")
        if j then j:call("set_ForbitJack", false) end
        local good, x = pcall(lane, e, p)
        w.lane = good and x or nil
        local function go()
            if e.g:call("startJack", side - 1) ~= true then return false end
            if e.start then e.g:call(e.start, side - 1)
            else e.g:set_field("_Type", side - 1) e.g:set_field("_Rno", 1) end      -- what startJump does, without player 1's part
            return true
        end
        local ok, did
        w.own = thread.get_id()
        if C.real then                              -- while they use it, the mechanism runs as player 2's
            C.R.lend(e.g:call("get_GameObject"))
            ok, did = pcall(C.R.as, go)
        else ok, did = pcall(go) end
        w.own = nil
        told(string.format("passage %s, side %d, %.2f m from the mechanism and %s to the side: the game accepts it %s", name(e.g), side, deep(e, p), w.lane and string.format("%.2f", w.lane) or tostring(x), tostring(did)))
        if ok and did then w.now = { e = e, id = e.id, side = side, t = C.n, from = copy(p), to = to } return end
        if C.real then C.R.lend() end
        w.no[e.id] = (w.no[e.id] or 0) + 1
        slide(p, to, "the game does not accept it")
    end
    local function follow(p)
        local n = w.now
        local e, t, held = n.e, C.n - n.t, C.p2:call("get_IsJack") == true
        local r = max(0.1, flat(n.from, n.to))
        local gone = ((p.x - n.from.x) * (n.to.x - n.from.x) + (p.z - n.from.z) * (n.to.z - n.from.z)) / (r * r)
        if held and not n.on then n.on = C.n end
        if t == 10 or t == 40 or t == 80 or t == 150 then
            told(string.format("passage after %d frames: %s, stage %s, covered %d%%, motions %s", t, held and "in the animation" or "loose", tostring(e.g:get_field("_Rno")), floor(gone * 100), moves()))
        end
        if e.kind == 3 and held then                -- the animation runs and something keeps it from moving on: it is carried meanwhile
            if gone > (n.best or -1) + 0.04 then n.best, n.best_t = gone, C.n end
            if not n.help and gone < 0.8 and C.n - n.best_t > 40 then
                n.help = { a = copy(p), b = n.to, t = 0, n = max(30, floor(flat(p, n.to) / 2.4 * 60)) }
                told(string.format("the animation does not move it, covered %d%%: carrying it while it plays", floor(gone * 100)))
            end
            if n.help and n.help.t < n.help.n then carry(n.help) end
        end
        n.off = held and 0 or (n.off or 0) + 1
        local late = t >= KINDS[e.kind][3]
        if not late and (not n.on and t < 30 or n.on and n.off < 6) then return end
        if held then
            local j = C.p2:call("get_JackDominator")
            if j then j:call("rejectSelf") end
        end
        -- the passage has to stay free for player 1 even if the animation did not end as the game expects
        if late or not n.on then e.g:set_field("_Rno", 0) w.no[n.id] = (w.no[n.id] or 0) + 1 end
        if C.real then C.R.lend() end
        w.now, w.calm = nil, C.n + 45
        if not n.on then slide(p, n.to, "the animation did not start")
        elseif gone < 0.6 then slide(p, n.to, string.format("the animation ended after %d frames without getting there", t))
        else told(string.format("passage done after %d frames, covered %d%%", t, floor(gone * 100))) end
    end

    local function learn()                          -- where player 1 went through
        local c, r = C.p1, w.rec
        local on = c:call("get_IsJackFromGimmick") == true
        if on and not r then
            local j = c:call("get_JackDominator")
            local o = j and j:call("get_JackOwner")
            local g = o and o:call("get_GimmickBody")
            local kind = g and g:get_type_definition():get_full_name():match("[^.]+$") or "?"
            w.rec = { a = place(c), kind = kind, g = g and g:add_ref(), t = C.n, skip = g == nil or kind:find("Door") ~= nil }
            if g and not r and not w["seen_" .. kind] then      -- for the log: how the game does it
                w["seen_" .. kind] = true
                w.look = C.n + 30
            end
        elseif on then
            if c:call("get_IsEvent") == true then r.skip = true end
            if w.look == C.n then
                local m = c:call("get_Motion")
                if m and C.layers then told(string.format("player 1 in %s: %s", r.kind, C.layers(m))) end
            end
        elseif r then
            w.rec = nil
            local b = place(c)
            local d = flat(r.a, b)
            if r.skip or (d < 0.8 and abs(b.y - r.a.y) < 1) or d > 25 then return end
            for i, k in ipairs(KINDS) do
                if r.g and k[1]:match("[^.]+$") == r.kind then
                    local ok, e = pcall(entry, r.g, i)
                    if ok then
                        local back = deep(e, b) < deep(e, r.a)
                        w.known[e.id].trail = { back and b or r.a, back and r.a or b }
                        w.used[e.id], w.at = { g = r.g, i = i }, -1000
                    end
                end
            end
            for i, o in ipairs(w.trails) do
                if flat(o[1], r.a) < 1 and flat(o[2], b) < 1 or flat(o[2], r.a) < 1 and flat(o[1], b) < 1 then table.remove(w.trails, i) break end
            end
            w.trails[#w.trails + 1] = { r.a, b, kind = r.kind, once = r.kind:find("JumpDown") ~= nil or r.kind:find("FallThrough") ~= nil }
            if #w.trails > 60 then table.remove(w.trails, 1) end
            told(string.format("player 1 went through %s: from %.1f %.1f to %.1f %.1f, %.1f m, %.1f up, in %d frames", r.kind, r.a.x, r.a.z, b.x, b.z, d, b.y - r.a.y, C.n - r.t))
        end
    end
    local function near(e, p, v)                    -- which side they are on, if they are at the entrance and look towards the other one
        local a, b = e[1], e[2]
        local dx, dz = b.x - a.x, b.z - a.z
        local r = sqrt(dx * dx + dz * dz)
        local far = r < 0.8 and abs(b.y - p.y) < abs(a.y - p.y) or r >= 0.8 and (p.x - a.x) * dx + (p.z - a.z) * dz > r * r / 2
        if far and e.once then return end
        local c, s = far and b or a, far and -1 or 1
        if flat(c, p) < REACH and abs(c.y - p.y) < (e.g and not e.trail and 2.5 or 1.3) and (r < 0.8 or (dx * v.x + dz * v.z) * s / r > 0.5) then return far and 2 or 1 end
    end
    local function looks()                          -- where they want to go: the stick, and if it is still, the camera or the body
        if C.dir then return { C.dir } end
        local z = C.tr2:call("get_AxisZ")
        return { C.yaw and { x = math.sin(C.yaw), z = math.cos(C.yaw) } or z, z }
    end
    local function around(p, v)                     -- for the log: which mechanisms are nearby when they push and do not move
        if not v or w.why and flat(w.why, p) > 0.15 then w.why = nil end
        if not v or (w.whys or 0) >= 8 then return end
        w.why = w.why or { x = p.x, z = p.z, t = C.n }
        if C.n - w.why.t ~= 60 then return end
        w.whys = (w.whys or 0) + 1
        local sc = native("get_CurrentScene")
        local all, out = sc and sc:call("findComponents(System.Type)", sdk.typeof(N .. "gimmick.action.GimmickBody")), {}
        for _, g in ipairs(all and all:get_elements() or {}) do
            local go = g:call("get_GameObject")
            local d = go and flat(place(g), p) or 99
            if d < 3 and #out < 10 then out[#out + 1] = string.format("%s %s a %.1f m", g:get_type_definition():get_full_name():match("[^.]+$"), tostring(go:call("get_Name")), d) end
        end
        told(string.format("pushes and does not advance at %.1f %.1f %.1f, X in sight %s, near: %s", p.x, p.y, p.z, tostring(w.shown == C.n - 1), #out > 0 and table.concat(out, ", ") or "no mechanism"))
    end
    function C.passes()                            -- every frame
        if not C.p1 or not C.p2 or not C.tr2 or C.menu then return end
        local p, me = C.tr2:call("get_Position"), C.real == true
        if w.me ~= me then w.me, w.no, w.move, w.now = me, {}, nil, nil end
        learn()
        C.gate = nil
        if w.move then return moving() end
        if w.now then return follow(p) end
        if C.n - w.at >= 120 then w.at = C.n find() end
        if C.down or C.hold or C.n < w.calm or C.p2:call("get_IsJack") == true then return end
        try("around", around, p, C.dir)
        local e, side, t, back
        for _, v in ipairs(looks()) do
            for _, o in ipairs(e and {} or w.list) do side = near(o, p, v) if side then e = o break end end
            for _, o in ipairs(t and {} or w.trails) do back = near(o, p, v) if back then t = o break end end
        end
        if e and not e.trail and e.kind ~= 2 and e.g:call("isSleepTrigger") == true then e = nil end        -- still closed, and player 1 has not been through
        if not e and not t or C.near then return end
        local a, b = e and e[side] or t[back], e and e[3 - side] or t[3 - back]
        local k = min(0.5, 0.7 / max(0.1, flat(a, b)))
        C.gate, w.shown = { x = a.x + (b.x - a.x) * k, y = p.y + 1, z = a.z + (b.z - a.z) * k }, C.n
        if (C.tap or 0) & X == 0 then return end
        C.gate = nil
        if e then start(e, side, p) else slide(p, b, t.kind) end
    end
end
C.pass_setup()
---------------------------------------------------------------- movement set: health
-- The game picks the motions by weapon and health (fine, hurt or badly hurt), but not on every frame: only when it is told
-- that one of them changed. Player 2's health changes at other times, and then the game has to be asked to pick again.
C.vital_setup = function()
    local FULL = 1200
    local judge = sdk.find_type_definition(N .. "SurvivorManager"):get_method("getHitPointVital(System.Int32)")
    local at, seen = nil, {}
    local function vital()                          -- the life the game sees on a companion is always full: the real one is lent
        if C.down or not life.now or not life.full then return 0 end
        local v = floor(life.now / life.full * FULL)
        if v ~= at then
            at, C.vital = v, judge:call(nil, v) or 0
            if C.vital ~= C.vital_told then C.vital_told = C.vital log.info(string.format("health of player 2: %d of %d, state %s", life.now, life.full, tostring(C.vital))) end
        end
        return C.vital
    end
    sdk.hook(sdk.find_type_definition(N .. "survivor.motion.SurvivorTargetBankController"):get_method("onUpdateTargetBankType"), function(args)
        local st = thread.get_hook_storage()
        st.c = nil
        if not C.p2 then return end
        local id, mine = sdk.to_int64(args[2]), addr(C.p2)
        if seen.p ~= mine then seen = { p = mine } end
        if seen[id] == nil then seen[id] = addr(sdk.to_managed_object(args[2]):get_field("SurvivorCondition")) == mine end
        if not seen[id] then return end
        local v = vital()
        if v == 1 or v == 2 then
            st.c = C.p2
            st.c:call(v == 2 and "set_IsForceDanger" or "set_IsForceCaution", true)
        end
    end, function(ret)
        local c = thread.get_hook_storage().c
        if c then c:call("set_IsForceDanger", false) c:call("set_IsForceCaution", false) end
        return ret
    end)
    local asked
    function C.posture()                            -- every frame, after reading the controller
        if not C.p2 or not gun.ty then return end
        local hand = C.p2:call("get_EquipWeaponType") or 0
        local key = string.format("%s %s %s", addr(C.p2), tostring(hand ~= 0), tostring(vital()))
        if key == asked then return end
        asked = key
        local bank = hand ~= 0 and obj(C.p2:call("get_TargetBankController"))
        if bank then bank:call("updateTargetBankType()") end
    end
end
C.vital_setup()
---------------------------------------------------------------- Carlos with Jill's weapons
-- In his own chapters Carlos has a rifle and a pistol, and what is bought in the shop is for both of them. The game also has motions of his
-- for Jill's shotgun and her magnum, but they were left unfinished: with the shotgun nothing says when the next shell can be fired and he
-- loads it twice before he is ready, and with the magnum nobody says when the bullets go in, it fires as fast as a pistol and there is no
-- good place for his left hand. What is missing is done here, for whichever of the two players is Carlos; with the rest he keeps what the
-- game gives him. How both players handle each weapon goes to the log, to compare them.
C.carlos_setup = function()
    local SHOTGUN, MAGNUM, PISTOL, GUNS = 11, { [31] = true }, { [3] = true, [4] = true, [7] = true }, { 7, 4, 3 }
    local PACE, SEMI = { [SHOTGUN] = 74, [31] = 58 }, 36      -- frames between two shots, measured with Jill; the shotgun with its first upgrade, the semi-automatic barrel, is a guess
    local LAYER, ATTACK, TRIGGER = 4, 4, 256        -- the layer with the motion of the shot; the order to fire; its button
    local men, by, logs = { {}, {} }, {}, 0         -- one for each player, and the same ones by the address of the character, if it is Carlos
    local watch = 0                                 -- until when the orders to fire are looked at
    local function told(s) if logs < 200 then logs = logs + 1 log.info("[carlos] " .. s) end end
    local function named(m) return m.parts and m.parts ~= 0 and string.format("%d with upgrades %d", m.ty, m.parts) or tostring(m.ty) end
    local function as(m, f, ...) if m.i == 2 and C.R and C.R.as then return C.R.as(f, ...) end return f(...) end      -- each player asks as themselves
    ------------------------------------------------ the magnum: the motions
    -- The magnum uses the motions of a pistol of his, all of them: standing, aiming, firing and reloading. The set is a number made of pieces:
    -- the last 8 bits are the weapon, the 4 before them its parts, and further up health and clothes.
    local function lend(m, c)                       -- which pistol: one whose motions the character has loaded
        local rush = MAGNUM[m.ty]
        m.look = C.n + (rush and 5 or 30)
        local dm = comp(c:call("get_GameObject"), N .. "survivor.SurvivorDynamicMotionController")
        if not dm or m.lent and dm:call("hasMotionResource", m.lent) == true then return end
        local has
        for _, g in ipairs(GUNS) do has = has or dm:call("hasMotionResource", g) == true and g or nil end
        if not has and rush and (m.asks or 0) < 6 and C.n >= (m.again or 0) then
            m.asks, m.again = (m.asks or 0) + 1, C.n + 60
            dm:call("addMotionResource", GUNS[(m.asks - 1) % #GUNS + 1])
            if m.asks == 6 then told("the motions of no pistol arrived: the magnum keeps its own") end
        end
        if has == m.lent then return end
        m.lent = has
        told(string.format("player %d: the magnum uses the motions of %s", m.i, has and "pistol " .. has or "its own"))
        local bank = rush and obj(c:call("get_TargetBankController"))
        if bank then bank:call("updateTargetBankType()") end
    end
    sdk.hook(sdk.find_type_definition(N .. "survivor.motion.SurvivorTargetBankController.SurvivorMotionBankSetting"):get_method("getTargetBankType"), function(args)
        thread.get_hook_storage().m = by[sdk.to_int64(args[3])]
    end, function(ret)
        local m = thread.get_hook_storage().m
        if not m or not m.lent then return ret end
        local v = sdk.to_int64(ret)
        if not MAGNUM[v & 0xFF] then return ret end
        return sdk.to_ptr(v - (v & 0xFFF) + m.lent)
    end)
    ------------------------------------------------ the magnum: the left hand
    -- Each weapon has two points for the left hand, _100 for big arms like Carlos's and _101 for Jill's, and before the arm is solved the game
    -- copies the one that applies to its order. On the magnum Carlos's is out of place. With a pistol in his hand, its point is measured from
    -- the joint that holds the weapon: that is where his left hand goes with the magnum too. A place is twelve numbers: the position and three axes.
    -- Until a pistol is measured it is what his weapon 7 measures, taken from the console, so that the magnum is held well from the start.
    local grip, wide, spots = { 0.0637, -0.0468, -0.0178, -0.9625, 0.2373, -0.1313, -0.1620, -0.8914, -0.4234, -0.2175, -0.3862, 0.8964, joint = "r_weapon" }, nil, {}
    local function place(t)
        local p, x, y, z = t:call("get_Position"), t:call("get_AxisX"), t:call("get_AxisY"), t:call("get_AxisZ")
        return { p.x, p.y, p.z, x.x, x.y, x.z, y.x, y.y, y.z, z.x, z.y, z.z }
    end
    local function held(t)                          -- how a weapon sits on the joint that holds it
        local p, q = t:call("get_LocalPosition"), t:call("get_LocalRotation")
        local x, y, z, w = q.x, q.y, q.z, q.w
        return { p.x, p.y, p.z, 1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w),
            2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w), 2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y) }
    end
    local function out(a, b)                        -- b is seen from a: where it is for whoever sees a
        local o = {}
        for k = 0, 9, 3 do
            for i = 1, 3 do o[k + i] = (k == 0 and a[i] or 0) + a[3 + i] * b[k + 1] + a[6 + i] * b[k + 2] + a[9 + i] * b[k + 3] end
        end
        return o
    end
    local function into(a, b)                       -- the other way round: b, seen from a
        local o = {}
        for k = 0, 9, 3 do
            local z = k == 0 and 1 or 0
            local x, y, w = b[k + 1] - z * a[1], b[k + 2] - z * a[2], b[k + 3] - z * a[3]
            for i = 1, 3 do o[k + i] = a[3 * i + 1] * x + a[3 * i + 2] * y + a[3 * i + 3] * w end
        end
        return o
    end
    local function good(f)                          -- three axes of length one, and at arm's reach
        if not f or not (f[1] ^ 2 + f[2] ^ 2 + f[3] ^ 2 < 0.2) then return false end
        for k = 3, 9, 3 do if not (abs(f[k + 1] ^ 2 + f[k + 2] ^ 2 + f[k + 3] ^ 2 - 1) < 0.05) then return false end end
        return true
    end
    local function numbers(f)
        local o = {}
        for i = 1, 12 do o[i] = string.format("%.4f", f[i]) end
        return table.concat(o, " ")
    end
    local AXES, AT = { 0x90, 0xA0, 0xB0 }, 0xC0     -- the order for the arm (TargetMatrix)
    local function order(o, f)                      -- reads it, or writes it
        local r = f or {}
        for i = 0, 2 do
            if f then o:write_float(AT + 4 * i, f[1 + i]) else r[1 + i] = o:read_float(AT + 4 * i) end
            for k = 1, 3 do
                if f then o:write_float(AXES[k] + 4 * i, f[3 * k + 1 + i]) else r[3 * k + 1 + i] = o:read_float(AXES[k] + 4 * i) end
            end
        end
        return r
    end
    local function joint(t) return tostring(t:call("get_ParentJoint")) end
    local function spot(m, c, t)                    -- where his left hand goes on the magnum, seen from the magnum
        local s = spots[m.ty]
        if s and (s.sure or not grip) then return s end
        local how
        if grip and joint(t) == grip.joint then s, how = into(held(t), grip), "as with the pistol" s.sure = true
        elseif s or C.n < (m.later or 0) then return s
        else                                        -- it hangs from another joint: Jill's point, moved by what separates hers from his on a pistol
            m.later = C.n + 30
            local j = obj(t:call("getJointByName", "_101"))
            if not j then return end
            s, how = into(place(t), place(j)), "from Jill's"
            local eq = obj(c:call("get_Equipment"))
            for _, g in ipairs(eq and not wide and GUNS or {}) do
                local a = obj(eq:call("getWeapon", g))
                local r = a and a:call("get_GameObject"):call("get_Transform")
                local n, w = r and obj(r:call("getJointByName", "_101")), r and obj(r:call("getJointByName", "_100"))
                local d = n and w and into(place(n), place(w))
                if good(d) and not wide then wide = d end
            end
            if wide then s, how = out(s, wide), "from Jill's, for bigger arms" end
        end
        if not good(s) then return spots[m.ty] end
        spots[m.ty] = s
        told(string.format("player %d, weapon %d: left hand %s: %s", m.i, m.ty, how, numbers(s)))
        return s
    end
    local function left(m, c, o)                    -- right before the arm is asked to go to its place
        if o:read_byte(0x78) == 0 or not m.root then return end      -- IKEnable
        m.ik = m.ik or o:add_ref()
        if MAGNUM[m.ty] then
            local s = spot(m, c, m.root)
            if s then order(o, out(place(m.root), s)) end
        elseif PISTOL[m.ty] and m.aim >= 20 and m.taught ~= m.arm and C.n >= (m.later or 0) then
            local k = out(held(m.root), into(place(m.root), order(o)))
            if not good(k) then
                m.later = C.n + 200
                told(string.format("player %d, weapon %d: the left hand could not be measured: %s", m.i, m.ty, numbers(k)))
                return
            end
            m.taught, grip, spots = m.arm, k, {}
            grip.joint = joint(m.root)
            told(string.format("player %d, weapon %d: left hand from %s: %s", m.i, m.ty, grip.joint, numbers(k)))
        end
    end
    sdk.hook(sdk.find_type_definition(N .. "survivor.SurvivorIKLeftArmController"):get_method("applyMatrix"), function(args)
        local o = sdk.to_managed_object(args[2])
        local m = o and by[o:read_qword(0x58)]      -- Condition
        if m then try("left hand", left, m, C["p" .. m.i], o) end
    end, nil)
    ------------------------------------------------ reloading
    -- The bullets go in when the weapon's own motion says so. The magnum in Carlos's hands never does: they go in when they would with Jill.
    -- The shotgun is loaded shell by shell, and when it is full, or when Jill pulls the trigger with something to fire, a second motion takes
    -- over: the weapon goes up, the pump is worked and she aims again. Carlos's is not cut to size: it loads the whole weapon once more before
    -- getting there, three seconds in which he cannot fire. It is moved forward to where the loading is over, and so is the motion of the
    -- weapon itself, where the pump moves, if it is as long as his.
    local is_on = sdk.find_type_definition(N .. "InputSystem"):get_method("isOn(offline.InputDefine.Kind)")
    local function pulled(m)                        -- the trigger of that player's controller
        if m.i == 1 then return is_on:call(nil, TRIGGER) == true end
        return C.pad ~= nil and not C.menu and not (C.bag and C.bag.open) and (C.pad:call("get_Button") or 0) & 2048 ~= 0
    end
    local function rounds(c)                        -- what is in the magazine
        local b = obj(c:call("get_Inventory"))
        local o = b and obj(b:call("get_MainSlot"))
        return o and o:call("get_Number") or 0
    end
    function C.fed(arm)                             -- the weapon says that bullets go in
        for _, m in ipairs(men) do
            local r = m.load
            if r and m.arm == arm and not r.ours then r.fed = true if #r.marks < 10 then r.marks[#r.marks + 1] = C.n - r.t end end
        end
    end
    local function feed(m, r) r.ours = C.n - r.t as(m, function() m.gun:call("executeReload(System.Int32)", -1) end) end
    local AT = 0.75                                 -- how much of the motion has gone by when they go in, with Jill
    local OUT, LEFT, quick = 56, 15, nil            -- that second motion: the frames it takes Jill, those left of it when she can fire, and what it takes her from the trigger, once seen
    local function along(m, r, f, to)               -- he is at frame f of to: and the weapon?
        local b = obj(m.gun:call("get_Motion"))
        local l = b and b:call("getLayerCount") > 0 and obj(b:call("getLayer", 0))
        local n = l and obj(l:call("get_HighestWeightMotionNode"))
        if not n then return end
        local g, long = l:call("get_Frame"), l:call("get_EndFrame")
        if r.moved and (r.also or 0) < 5 and abs(long - to) <= 10 and g < 30 and g < f - 3 then
            r.also = (r.also or 0) + 1
            l:call("set_Frame", f + 0.0)
        end
        if C.n - r.t == r.out + 4 then r.own = string.format(", the weapon's own %s at %.0f of %.0f", tostring(n:call("get_MotionName")), g, long) end
    end
    local function leave(m, r, l, f, to)            -- it is on, at its frame f of to
        if not r.out then
            r.out, r.at = C.n - r.t, f
            r.goal = to - LEFT - (r.from and quick and max(4, quick - C.n + r.from) or OUT - f)
        elseif r.moved and not r.kept then r.kept = f end
        if m.real and f < r.goal - 1 and (r.moved or 0) < 5 then
            r.moved = (r.moved or 0) + 1
            l:call("set_Frame", r.goal + 0.0)
            f = r.goal
        end
        along(m, r, f, to)
    end
    local function reload(m, c)
        local r = m.load
        if m.gun and c:call("get_IsReload") == true then
            local pull = pulled(m)
            if not r then
                r = { t = C.n, ty = m.ty, name_of = named(m), far = 0, marks = {}, had = rounds(c), was = pull, held = pull }
                r.room = as(m, function() return m.gun:call("getReloadableBulletNumber") end) or 0
                m.load, m.fire = r, nil
            end
            if not pull then r.new = nil elseif not r.was then r.new, r.pull = true, r.pull or C.n - r.t end
            r.was = pull
            if r.new and not r.from and m.ty == SHOTGUN and c:call("get_IsHold") == true and rounds(c) > 0 then r.from = C.n end
            local b = obj(c:call("get_Motion"))
            for i = 1, b and min(7, b:call("getLayerCount") - 1) or 0 do
                local l = obj(b:call("getLayer", i))
                local n = l and obj(l:call("get_HighestWeightMotionNode"))
                local name = n and tostring(n:call("get_MotionName")) or ""
                if name:find("Reload", 1, true) then
                    local f, to = l:call("get_Frame"), max(1, l:call("get_EndFrame"))
                    if name ~= r.name then r.name, r.far = name, 0 end
                    r.far = max(r.far, f / to)
                    if m.ty == SHOTGUN and name:find("_1201_", 1, true) then leave(m, r, l, f, to) end
                end
            end
            if MAGNUM[m.ty] and m.real and not r.fed and not r.ours and r.far >= AT then feed(m, r) end
            if r.from and m.real and not r.out and (r.asks or 0) < 30 then       -- the game's own way to end it, the one it uses when the magazine is full
                r.asks = (r.asks or 0) + 1
                as(m, function() m.gun:call("executeEndReload") end)
            end
            return
        end
        if not r then return end
        m.load = nil
        if MAGNUM[r.ty] and r.ty == m.ty and m.gun and m.real and not r.fed and not r.ours and r.far >= 0.6 then feed(m, r) end
        local took = r.from and C.n - r.from
        if took and m.real then m.fire, watch = C.n + 40, max(watch, C.n + 60) end
        m.cut = took and not m.on and #r.marks < r.room and took <= 90 and { t = C.n, took = took } or nil      -- she cut it short, if a shot comes now
        m.loads = m.loads or {}
        m.loads[r.ty] = (m.loads[r.ty] or 0) + 1
        if m.loads[r.ty] > (r.pull and 8 or 3) then return end
        m.after = { t = C.n, ty = r.ty }
        told(string.format("player %d (%s) reloaded weapon %s in %d frames with %s, up to %.0f%%, from %d to %d with room for %d: %s%s%s%s", m.i, m.on and "Carlos" or "not Carlos", r.name_of, C.n - r.t, tostring(r.name), r.far * 100, r.had, rounds(c), r.room,
            #r.marks > 0 and "they went in at " .. table.concat(r.marks, " ") or r.ours and "put in at " .. r.ours or "none went in", (r.held and ", trigger held from before" or "") .. (r.pull and ", trigger pulled at " .. r.pull or ""),
            r.out and string.format(", on the way out from %d%s", r.out, r.moved and string.format(", moved %d times from frame %.0f to %.0f and then at %s", r.moved, r.at, r.goal, r.kept and string.format("%.0f", r.kept) or "?") or "") .. (r.own or "") .. (r.also and ", moved " .. r.also .. " times" or "") or "",
            took and string.format(", cut short at %d and over %d frames later", r.from - r.t, took) or ""))
    end
    ------------------------------------------------ how fast they fire
    -- With R2 held the game asks for a shot on every frame, and the motion of the shot is what forbids the next one until it is over. Carlos's
    -- does not with the shotgun: all the shells came out at once. And with the magnum his is a pistol's, which lets him fire much faster than
    -- Jill. The game itself is told that firing is forbidden, for as long as it is with Jill: that is measured when she fires the same weapon.
    local limits = {}                               -- the pace of whoever is not Carlos, by weapon and upgrades
    local function pace(m)
        local l = limits[m.ty * 8 + (m.parts or 0)]
        return l and l.sure or m.ty == SHOTGUN and (m.parts or 0) & 1 ~= 0 and SEMI or PACE[m.ty]
    end
    local function bans(m, b)                       -- the game's own prohibition after a shot, before anything is added to it
        local s, d = m.ban, C.n - m.ban.t
        if b:call("get_Inhibit") & ATTACK ~= 0 then
            s.on = true
            if not s.from and b:call("get_Acceptable") & ATTACK ~= 0 then s.from = d end
            if d < 200 then return end
        elseif not s.on and d < 10 then return end
        m.ban = nil
        local k = m.ty * 8 + (m.parts or 0)
        m.bans = m.bans or {}
        m.bans[k] = (m.bans[k] or 0) + 1
        if m.bans[k] <= 3 then told(string.format("player %d (%s) fires weapon %s: the next shot is forbidden for %s frames%s", m.i, m.on and "Carlos" or "not Carlos", named(m), s.on and d or "no", s.from and ", a press counts from " .. s.from or "")) end
        if m.on or not s.on or d < 5 or d > 150 then return end
        local l = limits[k] or {}
        limits[k] = l
        if l.last and abs(d - l.last) <= 2 and not l.sure then      -- twice the same: it was not cut short by anything
            l.sure = d
            if PACE[m.ty] then told(string.format("weapon %s: %d frames between shots for Carlos too", named(m), d)) end
        end
        l.last = d
    end
    local function shoots(m)                        -- for the log: how fast each weapon fires, and how soon after a reload
        local d = C.n - (m.fired or -999)
        if m.cut then
            if C.n - m.cut.t <= 15 and m.cut.took < (quick or 999) then
                quick = m.cut.took
                told(string.format("the reload of the shotgun is cut short in %d frames: the same for Carlos", quick))
            end
            m.cut = nil
        end
        m.fired, m.ban, watch = C.n, { t = C.n }, C.n + 210
        m.gaps = m.gaps or {}
        local g = m.gaps[m.ty] or { n = 0, d = 999 }
        m.gaps[m.ty] = g
        g.n = g.n + 1
        if d > 1 and d < g.d then g.d, g.new = d, true end
        local a = m.after
        m.after = nil
        if a and a.ty == m.ty and C.n - a.t < 60 then told(string.format("player %d fires weapon %d %d frames after the reload", m.i, m.ty, C.n - a.t)) end
    end
    function C.paced(arm)                           -- a weapon fires: true if that shot must not come out
        for _, m in ipairs(men) do
            if m.arm == arm and (m.ty ~= SHOTGUN or not m.real) then
                shoots(m)
                if m.real and PACE[m.ty] then m.till, m.fire = C.n + pace(m), m.fire and C.n - 1 end
            end
            if m.real and m.ty == SHOTGUN and m.arm == arm then
                local d = C.n - (m.shot or -999)
                if d < 20 then
                    m.extra = (m.extra or 0) + 1
                    if m.extra <= 5 then told(string.format("player %d: shell repeated after %d frames, skipped", m.i, d)) end
                    return true
                end
                shoots(m)
                if m.fire then m.fire = C.n - 1 end
                m.shot, m.till, m.shots = C.n, C.n + pace(m), (m.shots or 0) + 1
                if m.shots <= 12 then told(string.format("player %d: shell %d, %s frames after the one before, forbidden %d times", m.i, m.shots, d < 999 and tostring(d) or "many", m.kept or 0)) end
                return false
            end
        end
        return false
    end
    function C.waits() return C.n < (men[2].till or 0) end          -- for player 2's controller, which does not even show R2 as held
    local WAITS = 0x1C                              -- the orders that are kept until they can be carried out (PrecedeActionOrderBits.Accept)
    -- For the log: what R1 does with each player and each weapon in the hand. The game has an order for dodging and another for charging, and
    -- which of the two is carried out, and towards where, is up to the motions of each character: Jill steps back and Carlos charges.
    local DODGE, STICK, AWAY = 1 << 51, 1, 2048 | 16384       -- the button and the stick, as the game names them, and the two orders
    local function uses(kind) return is_on:call(nil, kind) == true end
    local function spot_of(c) return c:call("get_GameObject"):call("get_Transform") end
    local function names(c)                         -- the motion on each layer; a line of the log has room for 600 letters
        local b, o = obj(c:call("get_Motion")), {}
        for i = 0, min(6, b and b:call("getLayerCount") or 0) - 1 do
            local l = obj(b:call("getLayer", i))
            local n = l and obj(l:call("get_HighestWeightMotionNode"))
            if n then o[#o + 1] = i .. ":" .. tostring(n:call("get_MotionName")) end
        end
        return table.concat(o, " ")
    end
    local function duck(m, c, hold)
        if m.i == 2 and not m.real then return end  -- a companion has no R1
        local j, push = m.duck, as(m, uses, DODGE)
        if j then
            if C.n - j.t == 10 then j.to = names(c) end
            if C.n - j.t >= 45 then
                m.duck = nil
                local p = spot_of(c):call("get_Position")
                local x, z = p.x - j.x, p.z - j.z
                told(string.format("player %d presses R1 with weapon %s: possible in %d of 45 frames and asked for in %d, %.1f m forwards and %.1f to the left; before, %s; after, %s",
                    m.i, j.key, j.may, j.asked, x * j.ax + z * j.az, x * j.az - z * j.ax, j.from, j.to or "none"))
            end
        elseif push and not m.push and (m.ducks or 0) < 24 and c:call("get_IsJack") ~= true then
            local key = string.format("%s, %s, stick %s", named(m), hold and "aiming" or "not aiming", as(m, uses, STICK) and "pushed" or "still")
            m.did = m.did or {}
            if (m.did[key] or 0) < 2 then
                local t = spot_of(c)
                local p, a = t:call("get_Position"), t:call("get_AxisZ")
                m.did[key], m.ducks = (m.did[key] or 0) + 1, (m.ducks or 0) + 1
                m.duck, watch = { t = C.n, key = key, may = 0, asked = 0, x = p.x, z = p.z, ax = a.x, az = a.z, from = names(c) }, max(watch, C.n + 46)
            end
        end
        m.push = push
    end
    -- And which motions each character has for getting out of the way: one bank per frame, once for each, some seconds after they appear.
    local NAMES = { "Escape", "Dodge", "Tackle", "Punch", "Avoid", "BackStep" }
    local function moves(m, c)
        local r = m.moves
        if r == false or m.i == 2 and not m.real then return end
        if not r then r = { t = C.n + 600, bank = 0, seen = {} } m.moves = r end
        if C.n < r.t then return end
        local b = obj(c:call("get_Motion"))
        if b and r.bank < min(400, b:call("getActiveMotionBankCount") or 0) then
            local k = obj(b:call("getActiveMotionBank", r.bank))
            local id = k and k:call("get_BankID")
            r.bank = r.bank + 1
            if not id then return end
            r.info = r.info or sdk.create_instance("via.motion.MotionInfo"):add_ref()
            local from, all = r.from or 0, b:call("getMotionCount(System.UInt32)", id) or 0      -- 400 in each frame
            if all > from + 400 then r.from, r.bank = from + 400, r.bank - 1 else r.from = nil end
            for i = from, min(from + 400, all) - 1 do
                local s = b:call("getMotionInfoByIndex(System.UInt32, System.UInt32, via.motion.MotionInfo)", id, i, r.info) == true and tostring(r.info:call("get_MotionName"))
                for _, w in ipairs(s and not r.seen[s] and NAMES or {}) do
                    if s:find(w, 1, true) then
                        r.seen[s] = true
                        r[#r + 1] = string.format("%s %.0f", s, r.info:call("get_MotionEndFrame") or 0)
                        break
                    end
                end
            end
            return
        end
        m.moves = false
        told(string.format("player %d has %d motions for getting out of the way, in %d banks", m.i, #r, r.bank))
        for i = 1, min(#r, 100), 10 do told(table.concat(r, ", ", i, min(i + 9, #r))) end
    end
    sdk.hook(sdk.find_type_definition(N .. "survivor.SurvivorActionOrderer"):get_method("updatePrecedeOrder"), function(args)
        if C.n > watch then return end
        local o = sdk.to_managed_object(args[2])
        local c = o and obj(o:call("get_Condition"))
        local id = c and addr(c)
        local m = id and (men[1].id == id and men[1] or men[2].id == id and men[2])
        local b = m and (C.n < (m.till or 0) or m.fire or m.ban or m.duck) and obj(o:call("get_PrecedeBits"))
        if not b then return end
        if m.duck then
            m.duck.may = m.duck.may + (b:call("get_Acceptable") & AWAY ~= 0 and 1 or 0)
            m.duck.asked = m.duck.asked + (b:read_dword(WAITS) & AWAY ~= 0 and 1 or 0)
        end
        if m.ban then bans(m, b) end
        if m.fire and C.n > m.fire then             -- it was fired, or it is too late: the order does not stay behind
            if m.given then b:write_dword(WAITS, b:read_dword(WAITS) & ~ATTACK) end
            m.fire, m.given = nil, nil
        end
        if C.n < (m.till or 0) then
            b:call("set_Inhibit", b:call("get_Inhibit") | ATTACK)
            m.kept = (m.kept or 0) + 1
        elseif m.fire and not m.given and c:call("get_EnableAttack") == true then       -- the shot that cut the reload short
            b:write_dword(WAITS, b:read_dword(WAITS) | ATTACK)
            m.given = C.n
        end
    end, nil)
    ------------------------------------------------ the shotgun
    -- The motion of its shot turns his whole body, with the weapon at his waist, and is added on top of the one for aiming. It is weakened.
    local function soften(m, c, hold)
        local d = C.n - (m.shot or -999)
        local on = m.real and m.ty == SHOTGUN and (hold or d < PACE[SHOTGUN]) and c:call("get_IsJack") ~= true
        if not on and not m.full then return end
        local b = obj(c:call("get_Motion"))
        local l = b and b:call("getLayerCount") > LAYER and obj(b:call("getLayer", LAYER))
        if not l then return end
        local now = l:call("get_BlendRate")
        local ours = m.set and abs(now - m.set) < 0.01
        if not on or now <= 0.01 then               -- it is over, or the game has that layer off
            if ours then l:call("set_BlendRate", m.full) end
            m.full, m.set = nil, nil
            return
        end
        if not ours then                            -- the game's own, which it may put back
            m.back = (m.back or 0) + (m.set and 1 or 0)
            m.full = now
        end
        m.soft = m.soft or 0.3
        m.set = m.full * m.soft
        l:call("set_BlendRate", m.set)
        if d == 3 and (m.shots or 0) <= 4 then told(string.format("player %d, layers when firing: %s", m.i, C.layers(b))) end
        if m.i == 2 and gun.arm and d >= 4 and d <= 25 and m.aim >= 25 then
            local s = straight()
            if s then m.low = min(m.low or 1, s) end
        elseif d == 26 and m.low then               -- the barrel still strayed too far: more next time, but never to nothing, or the shot itself could be lost
            if (m.shots or 0) <= 12 then told(string.format("player %d: motion of the shot at %.2f, most bent %.2f, the game put its own back %d times", m.i, m.soft, m.low, m.back or 0)) end
            if m.low < 0.8 then m.soft = 0.15 end
            m.low = nil
        end
    end
    ------------------------------------------------ where the barrel points
    -- While aiming, the game turns his back and his arms until the barrel points at what the reticle marks. How much each joint turns is written
    -- down for each weapon, and with one that is not in the list only the head would turn: he gets what another weapon of his has. The magnum,
    -- which uses the motions of a pistol, turns like that pistol.
    local VALUE, OTHERS = "getValue(offline.EquipmentDefine.WeaponType)", { 21, 22, 7, 4, 3 }
    local function eyes(m, c)                       -- the part of the game that does it (LookAtBase.Work)
        if m.eyes == nil then
            local o = obj(comp(c:call("get_GameObject"), N .. "survivor.player.PlayerLookAt"))
            local w = o and obj(o:get_field("Main"))
            m.eyes = w and w:add_ref() or false
        end
        return m.eyes or nil
    end
    local function path(d) local x = d and tostring(d:call("get_Path")) or "nothing" return x:match("([^/]+)$") or x end
    local function gaze(m, c)
        local w = eyes(m, c)
        if not w then return end
        local key = m.ty * 1000 + (m.lent or 0)
        if m.key ~= key and C.n >= (m.retry or 0) then
            m.key, m.data = key, nil
            local g = obj(w:get_field("UserDataHolder"))
            g = g and obj(g:get_field("Hold"))
            local own, from = g and obj(g:call(VALUE, m.ty)), MAGNUM[m.ty] and m.lent or nil
            local d = g and from and obj(g:call(VALUE, from)) or nil
            for _, k in ipairs(g and not own and not d and OTHERS or {}) do
                d = obj(g:call(VALUE, k))
                if d then from = k break end
            end
            if d and (not own or addr(d) ~= addr(own)) then m.data = d:add_ref() end
            if not d and not own then m.key, m.retry = nil, C.n + 60 end
            m.keys = m.keys or {}
            if not m.keys[key] then
                m.keys[key] = true
                told(string.format("player %d, weapon %d turns to aim like %s%s", m.i, m.ty, path(own), m.data and string.format(", changed for the one of weapon %d: %s", from, path(m.data)) or ""))
            end
        end
        if m.data and addr(obj(w:call("get_UserData"))) ~= addr(m.data) then w:call("changeUserData", m.data) end      -- the game puts its own each time he starts aiming
    end
    local function deg(a) return a * 180 / math.pi end
    local function barrel(m, c)                     -- for the log: how far the barrel is from the reticle, with each weapon, level and tilted
        if m.aim % 60 ~= 40 or C.n - (m.fired or -999) < 45 or c:call("get_IsReload") == true then return end
        local j, v = m.gun and obj(m.gun:call("get_MuzzleJoint")), m.i == 2 and C.view2 or nil
        if not j or m.i == 2 and not (v and C.real) then return end
        local cs = sdk.get_managed_singleton(N .. "camera.CameraSystem")
        local up = math.asin(max(-1, min(1, v and v.fy or cs:call("get_CameraDirection").y)))
        local k = abs(up) > 0.26 and m.ty + 1000 or m.ty
        m.looks = m.looks or {}
        m.looks[k] = (m.looks[k] or 0) + 1
        if m.looks[k] > 3 then return end
        local to, z, p, e = as(m, function() return cs:call("get_ViewShieldPoint") end), j:call("get_AxisZ"), j:call("get_Position"), eyes(m, c)
        local x, y, w = to.x - p.x, to.y - p.y, to.z - p.z
        local mine = math.asin(max(-1, min(1, z.y)))
        told(string.format("player %d aims weapon %d at %.1f m, the camera %.0f degrees up and the barrel %.0f: off by %.1f to the side and %.1f up; turning %s, strength %.2f, like %s", m.i, m.ty, sqrt(x * x + y * y + w * w), deg(up), deg(mine),
            deg((math.atan(x, w) - math.atan(z.x, z.z) + math.pi) % (2 * math.pi) - math.pi), deg(math.atan(y, sqrt(x * x + w * w)) - mine), tostring(e and e:call("get_IsActiveLookAt")), e and e:call("get_WorkBlendRate") or -1, path(e and obj(e:call("get_UserData")))))
    end
    ------------------------------------------------ every frame
    local function report(m, c)                     -- for the log: how each weapon ends up being held
        m.seen = m.seen or {}
        m.seen[m.ty] = (m.seen[m.ty] or 0) + 1
        if m.seen[m.ty] > 2 then return end
        local t = c:call("get_GameObject"):call("get_Transform")
        local l, r = obj(t:call("getJointByName", "l_arm_wrist")), obj(t:call("getJointByName", "r_arm_wrist"))
        local function far(a, b) return a and b and string.format("%.1f", sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) * 100) or "?" end
        l, r = l and place(l), r and place(r)
        local rate = m.ik and obj(m.ik:get_field("IKBlendRate"))
        local bank = obj(c:call("get_TargetBankController"))
        told(string.format("player %d aims weapon %d: wrists %s cm apart, the left one %s cm from its place, strength %s, group %X, motions %s", m.i, m.ty, far(l, r), far(l, m.ik and order(m.ik)),
            rate and string.format("%.2f", rate:read_float(0x10)) or "?", bank and bank:call("get_CurrentTargetBankType") or 0, C.layers(obj(c:call("get_Motion")))))
        if not m.root or not (MAGNUM[m.ty] or PISTOL[m.ty]) then return end
        for _, n in ipairs({ "_100", "_101" }) do
            local j = obj(m.root:call("getJointByName", n))
            told(string.format("weapon %d, %s from %s: %s", m.ty, n, joint(m.root), j and numbers(out(held(m.root), into(place(m.root), place(j)))) or "it has none"))
        end
    end
    local function step(i, c)
        local m, id = men[i], c and addr(c)
        if m.id ~= id then
            if m.id then by[m.id] = nil end
            m = { i = i, id = id, aim = 0, ty = 0 }
            men[i] = m
        end
        if not id then return end
        if m.on == nil or C.n % 60 == i then
            m.on = c:call("get_SurvivorType") == 0
            by[id] = m.on and m or nil
        end
        m.real = m.on and (i == 1 or C.real == true)                -- a companion fires and reloads in its own way
        local eq, ty, hold = obj(c:call("get_Equipment")), c:call("get_EquipWeaponType") or 0, c:call("get_IsHold") == true
        local a = eq and ty > 0 and obj(eq:call("get_EquipWeapon")) or nil
        if a and a:call("get_Valid") == false then a = nil end      -- it has not arrived yet, or it is on its way out
        if ty ~= m.ty or m.arm ~= (a and addr(a)) or a and not m.root then
            local g = m.gaps and m.gaps[m.ty]
            if g and g.new then g.new = nil told(string.format("player %d fires weapon %s every %d frames at the fastest, %d shots", m.i, named(m), g.d, g.n)) end
            g = a and obj(a:call("get_GameObject"))
            local t = g and obj(g:call("get_Transform"))
            m.ty, m.arm, m.aim, m.gun, m.root = ty, a and addr(a), 0, a and a:add_ref() or nil, t and t:add_ref() or nil
            m.till, m.fire, m.ban, m.parts, m.fired = nil, m.fire and C.n - 1, nil, nil, nil
        end
        if a and (not m.parts or C.n % 60 == i) then m.parts = (a:call("get_WeaponParts") or 0) & 7 end
        m.aim = hold and m.aim + 1 or 0
        if m.on then
            if C.n >= (m.look or 0) then lend(m, c) end
            if hold then gaze(m, c) end
        else m.till, m.fire = nil, m.fire and C.n - 1 end
        reload(m, c)
        duck(m, c, hold)
        moves(m, c)
        if m.on then
            soften(m, c, hold)
            if m.aim == 45 and C.n - (m.shot or -999) > 90 then report(m, c) end
        end
        barrel(m, c)
    end
    function C.carlos() for i = 1, 2 do try("Carlos's weapons", step, i, C["p" .. i]) end end
end
C.carlos_setup()
---------------------------------------------------------------- lights
-- The game turns off the lights the camera cannot see, with a single flag per light and a single camera in mind. Two cameras overwrite
-- each other and, when the players are far apart, one's lights flicker. That switching is removed while the screen is split.
C.light_setup = function()
    local TYPE = "via.render.VolumeOccludee"
    local w = { list = {}, n = 0, logs = 0 }
    local function told(s) if w.logs < 20 then w.logs = w.logs + 1 log.info(s) end end
    function C.lights(on)                           -- every half second: new areas bring new lights
        if not on then
            if w.n == 0 then return end
            for _, o in pairs(w.list) do pcall(function() if o:call("get_Valid") ~= false then o:call("set_Enabled", true) end end) end
            told("lights: back to how the game handles them, " .. w.n)
            w.list, w.n = {}, 0
            return
        end
        local sc = native("get_CurrentScene")
        local all, list, n, new = sc and sc:call("findComponents(System.Type)", sdk.typeof(TYPE)), {}, 0, 0
        for _, o in ipairs(all and all:get_elements() or {}) do
            local id = addr(o)
            local had = w.list[id]
            if o:call("get_Enabled") == true then
                o:call("set_Enabled", false)
                local go = o:call("get_GameObject")
                if go then go:call("set_DrawSelf", true) end
                had, new = had or o:add_ref(), new + 1
            end
            if had then list[id], n = had, n + 1 end
        end
        w.list, w.n = list, n
        if new > 0 then told(string.format("lights: %d turned off by camera, %d new", n, new)) end
    end
end
C.light_setup()
---------------------------------------------------------------- every frame
---------------------------------------------------------------- light, triggers and vibration of player 2's controller
-- The game only gives them to player 1's controller. The light uses its own colours for each state of health, and the triggers
-- the data each weapon brings: one for holding it (L2), one for firing and one for automatic fire (R2).
C.feel_setup = function()
    local PAD5 = "setAdaptiveTriggerFeedback(via.hid.AdaptiveTriggerMotor, System.Single, System.Single, System.Single, System.Single)"
    local COLORS = { FINE = 0xFF00FF00, CAUTION = 0xFF0080FF, DANGER = 0xFF0000FF }      -- alpha, blue, green, red
    local f = { logs = 0 }
    local function told(s) if f.logs < 30 then f.logs = f.logs + 1 log.info("[controller 2] " .. s) end end
    local function setting(ty, m) local o = sdk.get_managed_singleton(ty) return o ~= nil and o:call(m) == true end
    local function colors()                         -- the game's own: InputSystem.LightBarColorParams, name and colour
        if f.colors then return end
        f.colors = true
        local ok, e = pcall(function()
            each(single("InputSystem"):get_field("LightBarColorParams"), function(p)
                local k, c = tostring(p:get_field("Name")):upper(), p:read_dword(0x18)
                if COLORS[k] and c & 0xFFFFFF ~= 0 then COLORS[k] = c | 0xFF000000 end
                told(string.format("color of %s: %08X", k, c))
            end)
        end)
        if not ok then told("own colors: " .. tostring(e)) end
    end
    local function light(kind)
        local c = kind and COLORS[kind] or 0xFF000000
        if not f.ps or c == f.c and C.n - f.ct < 60 then return end
        if c ~= f.c and kind and f.kind ~= kind then f.kind = kind told("light: " .. kind) end
        f.c, f.ct = c, C.n
        f.val = f.val or ValueType.new(sdk.find_type_definition("via.Color"))
        f.val:write_dword(0, c)
        C.pad:call("set_LightBarColor", f.val)
    end
    local function trigger(i, d, what)              -- i: 0 = L2, 1 = R2; d: strength, frequency, start and end
        local s = d and string.format("%.2f %.2f %.2f %.2f", d[1], d[2], d[3], d[4]) or "loose"
        if not f.dual or f[i] == s then return end
        f[i] = s
        C.pad:call(PAD5, i, d and d[1] or 0.0, d and d[2] or 0.0, d and d[3] or 0.0, d and d[4] or 0.0)
        if d then told(string.format("trigger %s, weapon %s, %s: %s", i == 0 and "L2" or "R2", tostring(gun.ty), what, s)) end
    end
    local function data(o) return o and { o:get_field("Power"), o:get_field("Frequency"), o:get_field("StartPos"), o:get_field("EndPos") } or nil end
    local function weapon()                         -- the data of the weapon in hand, read once per weapon
        local a = mine()
        if not a then return nil end
        if f.arm ~= addr(a) then
            f.arm = addr(a)
            local parts = a:call("get_WeaponParts") or 0
            local function set(k) local u = obj(a:get_field(k)) return u and data(obj(u:call("GetProperData", parts))) end
            f.set = { hold = data(obj(a:get_field("HoldAdaptiveTriggerUserData"))), fire = set("FireAdaptiveTriggerUserData"), burst = set("ActiveAdaptiveTriggerUserData") }
            told(string.format("weapon %s: hold %s, fire %s, burst %s", tostring(gun.ty), tostring(f.set.hold ~= nil), tostring(f.set.fire ~= nil), tostring(f.set.burst ~= nil)))
        end
        return f.set
    end
    local function shake(k, n) if not f.still and (not f.k or k >= f.k) then f.k, f.stop = k, C.n + n end end
    function C.feel()                               -- every frame
        if not C.pad then f.pad = nil return end
        if f.pad ~= C.pad_addr then
            f.pad, f.c, f.ct, f[0], f[1], f.on = C.pad_addr, nil, 0, nil, nil, nil
            local t = C.pad:get_type_definition()
            f.ps, f.dual = t:is_a("via.hid.PSGamePadDevice"), t:is_a("via.hid.DualSenseDevice")
            told(t:get_full_name() .. ", light " .. tostring(f.ps) .. ", triggers " .. tostring(f.dual))
        end
        if C.n % 60 == 0 or f.free == nil then
            f.free, f.still = setting("hikako.AdaptiveTriggerManager", "get_isOptionSettingAdaptiveTriggerOff"), setting("offline.VibrationManager", "get_isOptionSettingVibrationOff")
            local o = C.set                         -- and what the menu says for this controller
            if o then f.free, f.still = f.free or o.triggers == false, f.still or o.vibration == false end
        end
        local play = C.p2 ~= nil and life.now ~= nil and not C.menu
        if play then
            colors()
            local k = life.now / life.full
            if C.down then light(C.n % 40 < 20 and "DANGER" or nil) else light(k > 0.6 and "FINE" or k > 0.3 and "CAUTION" or "DANGER") end
            if f.life and life.now < f.life then shake(0.9, 14) end
            if f.shots and gun.shots > f.shots then f.shot = C.n shake(0.5, 4) end
            f.life, f.shots = life.now, gun.shots
        end
        local s = play and not C.real and not f.free and not C.down and not C.loading and not (C.bag and C.bag.open) and C.p2:call("get_IsJack") ~= true and weapon() or nil
        trigger(0, s and s.hold, "hold")
        local burst = s and C.hold and s.burst and gun.since and f.shot and C.n - f.shot < 12
        trigger(1, s and C.hold and (burst and s.burst or s.fire) or nil, burst and "burst" or "fire")
        if f.k and (C.n >= f.stop or not play) then f.k = nil end
        if f.k ~= f.on then f.on = f.k C.pad:call("setMotorPower", 0, f.k or 0.0) C.pad:call("setMotorPower", 1, f.k or 0.0) end
    end
end
C.feel_setup()
local ready = 0
local function busy()                           -- scenes and moments in which the screen has to be a single one
    return C.p1:call("get_IsEvent") == true
end
local function menu_open()                      -- player 1's inventory, map or pause
    local g = single("gui.GUIMaster")
    return g ~= nil and (g:call("get_IsOpenInventory") == true or g:call("get_IsOpenPause") == true or g:call("get_IsOpenMap") == true)
end
---------------------------------------------------------------- player 2's ammo and items
-- A companion has no inventory: the game gives it endless ammo. The count is kept here: magazine, reserve per kind of
-- bullet and healing items. Square reloads, X picks up what is close, D-pad left heals and Triangle opens the inventory.
-- If not a single bullet is left for any weapon they get one pistol magazine, so they are never unarmed.
-- The playable character also has what the game gives him: a knife, which never wears out, and grenades. Grenades have no
-- ammunition: bag.mag is how many there are, and with the last one thrown they are out of the list until there are more.
C.bag_setup = function()
    local MAGS, USUAL = 2, { [0] = 15, [1] = 4, [2] = 30, [3] = 6, [9] = 1, [10] = 3, [11] = 3, [7] = 1 }      -- spare magazines at the start, and what each class holds if the game does not say
    local FIRST = 2                                                     -- grenades of each kind at the start
    local X, REACH, SEE = 32 | 131072, 1.5, 4                           -- button, and metres at which it picks up and marks
    local bag = { mag = {}, left = {}, size = {}, kinds = {}, first = {}, heal = {}, pads = {}, gone = {}, gifts = {}, parts = {}, shelf = {}, endless = {}, told = 0 }     -- gone: weapons given to player 1, and to which character; gifts: the ones only player 1 could give
    local w = { list = {}, at = -1000, calm = 0 }
    local rel
    -- It sounds like player 1's inventory, in the same cases: the menus of the game it takes the sounds from, and what is done with
    -- the item (gui.EsInventorySlotBehavior.DecideType).
    local ALL, GRID, ORDER, CROSS = "INVENTORY_COMMON", "INVENTORY_ITEMGRID", "INVENTORY_ITEMCOMMAND", "SHORTCUT"
    local PLAIN, USE, EQUIP, ASSIGN, CHOOSE, MIX, GET = 0, 1, 2, 6, 7, 8, 10
    C.bag = bag
    local function told(s) if bag.told < 60 then bag.told = bag.told + 1 log.info(s) end end
    local function note(s) C.note = { s = s, t = C.n + 90 } end
    ------------------------------------------------ ammo
    local function kinds(ty)                        -- which items are ammo for a weapon
        if bag.kinds[ty] then return bag.kinds[ty] end
        local out = {}
        pcall(function() each(single("gamemastering.ItemManager"):call("getMainWeaponBulletIDList", ty, 0), function(id) out[#out + 1] = id end) end)
        bag.kinds[ty] = out
        return out
    end
    local function class(ty) return WT:get_method("getCategory"):call(nil, ty) end
    local function spare(ty)
        local s = 0
        for _, id in ipairs(kinds(ty)) do s = s + (bag.left[id] or 0) end
        return s
    end
    local function blade(ty) return class(ty) == C.knife end
    local function meet(ty)                         -- the first time they have a weapon
        if bag.size[ty] then return end
        local n
        pcall(function()
            local d = single("EquipmentManager"):call("get_WeaponBulletData")
            bag.endless[ty] = d:call("getInfinity", ty, 0) == true or nil
            n = not bag.endless[ty] and d:call("getNumber", ty, bag.parts[ty] or 0) or nil
        end)
        bag.size[ty] = n and n > 0 and n < 1000 and n or USUAL[class(ty)] or 10
        bag.mag[ty] = C.thrown[ty] and (bag.mag[ty] or FIRST) or bag.size[ty]
        local id = kinds(ty)[1]
        if id and not bag.first[id] then bag.first[id] = true bag.left[id] = (bag.left[id] or 0) + MAGS * bag.size[ty] end
        told(string.format("weapon %d: magazine of %s, rounds %s, reserve %s", ty, tostring(n), table.concat(kinds(ty), " "), tostring(spare(ty))))
    end
    local function fill(ty, most)                   -- moves bullets from the reserve to the magazine
        local n = min(most or math.huge, bag.size[ty] - bag.mag[ty], spare(ty))
        if n <= 0 then return 0 end
        bag.mag[ty] = floor(bag.mag[ty] + n)
        local rest = n
        for _, id in ipairs(kinds(ty)) do
            local k = min(rest, bag.left[id] or 0)
            bag.left[id], rest = floor((bag.left[id] or 0) - k), rest - k
        end
        return n
    end
    local function rescue()                         -- not a bullet for any weapon: one pistol magazine
        local hand
        for _, a in ipairs(gun.list or {}) do
            meet(a.w)
            if kinds(a.w)[1] and bag.mag[a.w] + spare(a.w) > 0 then return end
            if not hand and class(a.w) == 0 and kinds(a.w)[1] then hand = a.w end
        end
        if not hand then return end
        local id = kinds(hand)[1]
        bag.left[id] = (bag.left[id] or 0) + bag.size[hand]
        note(C.T("NO AMMUNITION: ONE HANDGUN MAGAZINE", "SIN BALAS: UN CARGADOR DE PISTOLA"))
        told("no ammunition for any weapon: gets " .. bag.size[hand] .. " for the handgun")
        return true
    end
    local function rearm()                          -- the list of weapons, after one more or one less
        gun.list = arsenal()
        for i, a in ipairs(gun.list) do if a.w == gun.ty then gun.k = i end end
    end
    local function stack(ty, n)                     -- more grenades, or less of them
        meet(ty)
        local was = bag.mag[ty]
        bag.mag[ty] = max(0, floor(was + n))
        if bag.real and bag.real[ty] then bag.real[ty] = max(0, floor(bag.real[ty] + n)) end
        if (was <= 0) ~= (bag.mag[ty] <= 0) then rearm() end
    end
    bag.meet, bag.kinds_of, bag.rescue, bag.rearm, bag.stack, bag.blade = meet, kinds, rescue, rearm, stack, blade     -- for the playable character, which has its own inventory
    -- Infinite ammo, from the menu: the real count is remembered apart (bag.saved); it is what gets saved and comes back when it is turned off.
    -- The grenades do the same with bag.real; the ones already used up are back while it lasts.
    local PLENTY = 990
    function C.plenty(how)                          -- every second; 0: no, 1: player 2, 2: both
        if how == 0 then
            if bag.saved then for id, n in pairs(bag.saved) do bag.left[id] = n end bag.saved = nil end
            if bag.real then for ty, n in pairs(bag.real) do bag.mag[ty] = n end bag.real = nil rearm() end
            return
        end
        if not bag.saved then bag.saved = {} end
        if C.real then
            local new
            bag.real = bag.real or {}
            for _, a in ipairs(C.tables and C.tables[C.type2] or {}) do
                if C.thrown[a.w] then
                    meet(a.w)
                    if not bag.real[a.w] then bag.real[a.w] = bag.mag[a.w] end
                    new = new or bag.mag[a.w] <= 0
                    bag.mag[a.w] = max(bag.mag[a.w], bag.size[a.w])
                end
            end
            if new then rearm() end
        end
        for _, a in ipairs(gun.list or {}) do
            meet(a.w)
            for _, id in ipairs(kinds(a.w)) do
                if not bag.saved[id] then bag.saved[id] = bag.left[id] or 0 end
                if (bag.left[id] or 0) < PLENTY then bag.left[id] = PLENTY end
            end
        end
        if how < 2 then return end
        local inv = C.p1 and C.p1:call("get_Inventory")
        local main = inv and inv:call("get_MainSlot")
        if not main or main:call("get_IsWeapon") ~= true then return end
        if C.thrown[main:call("get_WeaponType")] then main:call("fill") return end      -- grenades: they do not run out in the hand
        local id, spares = main:call("get_BulletID"), false
        for i = 0, (inv:call("get_CurrentSlotSize") or 0) - 1 do
            local o = inv:call("getSlot(System.Int32)", i)
            if o and o:call("get_IsItem") == true and o:call("get_ItemID") == id then spares = true o:call("fill") end
        end
        if not spares and main:call("get_Number") <= 0 then main:call("fill") end      -- without a reserve: the magazine comes back full
    end
    function C.fire()                               -- each shot: false if there is no ammo
        local ty = gun.ty
        if not ty or not bag.size[ty] then return true end
        if bag.mag[ty] <= 0 then return false end
        bag.mag[ty] = bag.mag[ty] - 1
        return true
    end
    ------------------------------------------------ reloading
    -- The order to reload is the same as player 1's. When the animation reaches the right point, the weapon calls
    -- executeReload: that is when the bullets go in (one at a time for the shotgun). If it never calls, they go in anyway after a while.
    -- Right after firing, the animation of the shot does not let another one start: the order lasts until the reloading one is seen.
    local ASK = 90                                  -- frames of insisting before asking the weapon
    local function wants() return rel ~= nil and bag.mag[rel.ty] < bag.size[rel.ty] and spare(rel.ty) > 0 end
    sdk.hook(sdk.find_type_definition(N .. "implement.Gun"):get_method("executeReload"), function(args)
        if C.fed then C.fed(sdk.to_int64(args[2])) end
        if not rel or not gun.arm or sdk.to_int64(args[2]) ~= gun.arm_addr then return end
        rel.own, rel.last = (rel.own or 0) + 1, C.n
        fill(rel.ty, gun.cat == 1 and 1 or nil)
    end, nil)
    sdk.hook(sdk.find_type_definition(N .. "survivor.Equipment"):get_method("enableReload"), function(args)
        thread.get_hook_storage().mine = C.p2 ~= nil and bag.eq ~= nil and sdk.to_int64(args[2]) == bag.eq
    end, function(ret)
        if thread.get_hook_storage().mine then return sdk.to_ptr(wants() and 1 or 0) end
        return ret
    end)
    local function finish(why)
        told(string.format("reload of weapon %d: %s after %d frames, notices of the weapon %d, magazine %d, reserve %s", rel.ty, why, C.n - rel.t, rel.own or 0, bag.mag[rel.ty], tostring(spare(rel.ty))))
        rel, C.loading = nil, nil
    end
    function C.reload(b, down)                      -- every frame; returns the order that replaces the one to fire, or nothing
        if not gun.ok or not gun.ty then if rel then finish("cut short") end return end
        local ty = gun.ty
        meet(ty)
        if rel and (rel.ty ~= ty or C.down or C.p2:call("get_IsJack") == true) then finish("cut short") end
        if rel then
            local t, one = C.n - rel.t, gun.cat == 1
            if not rel.seen then
                local m = moves()
                if m:find("Reload", 1, true) then
                    rel.seen = C.n
                    told(string.format("reloading after %d frames, motions %s", t, m))
                elseif t == ASK then
                    told("the reload order moved nothing: asking the weapon; motions " .. m)
                    C.p2:call("get_Equipment"):call("requestReload")
                end
            end
            -- without a word from the weapon the bullets go in anyway: soon if there never was an animation, and well after if there was
            local late = rel.seen and rel.seen - rel.t + 130 or ASK + 30
            if not rel.own and t >= late and (not one or (t - late) % 40 == 0) then fill(ty, one and 1 or nil) if not one then rel.done = true end end
            if rel.own and not wants() and C.n - rel.last >= 25 then finish("done")
            elseif rel.own and wants() and C.n - rel.last >= 90 then finish("halfway")
            elseif not rel.own and (rel.done or not wants()) then finish("done without animation")
            elseif t > 600 then finish("timed out") end
            if rel then return not rel.seen and not rel.own and t < ASK and RELOAD or 0 end
        end
        local empty = bag.mag[ty] <= 0
        local pull = b & B.R2 ~= 0 and b & B.L2 ~= 0
        if (down & B.SQUARE ~= 0 or empty and pull) and bag.mag[ty] < bag.size[ty] and not C.down and C.p2:call("get_IsJack") ~= true then
            local gift = spare(ty) <= 0 and rescue()
            if spare(ty) > 0 then
                bag.eq = addr(C.p2:call("get_Equipment"))
                rel = { ty = ty, t = C.n }
                C.loading = true
                return RELOAD
            elseif down & (B.SQUARE | B.R2) ~= 0 and not gift then note(C.T("NO AMMUNITION", "SIN BALAS")) end
        end
        if empty and pull then return 0 end
    end
    ------------------------------------------------ items
    local function name(id)
        local s = single("gamemastering.ItemManager"):call("getItemName", id)
        s = s and tostring(s) or ""
        return #s > 0 and #s < 60 and s or "item " .. id
    end
    local function arm_name(ty)
        local ok, s = pcall(function() return single("gamemastering.ItemManager"):call("getWeaponName", ty, 0) end)
        s = ok and s and tostring(s) or ""
        return #s > 0 and #s < 60 and s or C.T("weapon ", "arma ") .. ty
    end
    local function ammo_for(id)
        for _, a in ipairs(gun.list or {}) do
            for _, k in ipairs(kinds(a.w)) do if k == id then return a.w end end
        end
    end
    local function value(id)                        -- life points it gives back, or nothing if it is not a healing item
        local im = single("gamemastering.ItemManager")
        local v = im:call("getItemType", id) == 1 and im:call("getItemEffectiveValue", id) or 0
        return v > 0 and v or nil
    end
    local function gain(id, n)                      -- something enters the inventory
        local v = value(id)
        if v then for _ = 1, min(n, 9) do bag.heal[#bag.heal + 1] = { v = v, id = id } end
        else
            bag.left[id] = (bag.left[id] or 0) + n
            if bag.saved and bag.saved[id] then bag.saved[id] = bag.saved[id] + n end
        end
    end
    bag.gain, bag.named = gain, name                -- for handing things over (give.lua)
    -- What comes out of mixing two things is in the game's own list: plants with plants and powders with powders.
    local function mix(a, b)
        bag.mixes = bag.mixes or {}
        local k = a .. ":" .. b
        if bag.mixes[k] == nil then
            local im, r = single("gamemastering.ItemManager"), nil
            for _, q in ipairs({ { a, b }, { b, a } }) do
                if not r and im:call("enableCombineListedItem", q[1], q[2]) == true then r = im:call("combineListedItem", q[1], q[2]) end
            end
            local out = false
            if r and r:call("get_IsWeaponResult") ~= true and (r:call("get_ItemResult_1") or 0) > 0 then
                out = { id = r:call("get_ItemResult_1"), n = max(1, r:call("get_ItemCount_1") or 1), more = r:call("get_IsCreateRandomCount") == true and max(0, r:call("get_ItemCountRandom_1") or 0) or 0 }
            end
            bag.mixes[k] = out
        end
        return bag.mixes[k] or nil
    end
    local KEY, LAST = 3, 320                        -- gamemastering.item.Type.Key, and the last item number
    local function raw(id)                          -- neither heals nor is ammo, but can be mixed: gunpowder, red or blue plant
        bag.raw = bag.raw or {}
        if bag.raw[id] == nil then
            local im, yes = single("gamemastering.ItemManager"), false
            if im:call("getItemType", id) ~= KEY then
                for k = 1, LAST do if im:call("enableCombineListedItem", id, k) == true then yes = true break end end
            end
            bag.raw[id] = yes
        end
        return bag.raw[id]
    end
    local function has_hands(ty)                    -- the character player 2 is has where to hold it and how to use it
        for _, a in ipairs(C.tables and C.tables[C.type2] or {}) do if a.w == ty then return true end end
        return false
    end
    local function find()
        local sc = native("get_CurrentScene")
        local all, list = sc and sc:call("findComponents(System.Type)", sdk.typeof(N .. "gimmick.action.SetItem")), {}
        for _, o in ipairs(all and all:get_elements() or {}) do
            local q = o:call("get_Valid") == true and o:call("get_Position")
            if q then
                local id, n = o:get_field("Type"), o:get_field("Count")
                local pos = o:call("get_ItemPositionsBehavior")
                -- what opens doors, weapons and what moves the story is left for player 1: only they have somewhere to keep it. Grenades are
                -- weapons for the game, and player 2 carries theirs
                local ty = o:get_field("WeaponType") or 0
                local bomb = C.real and C.thrown[ty] and has_hands(ty)
                local plain = (id > 0 or bomb) and n > 0 and o:get_field("AdditionalItemId") == 0 and pos ~= nil and pos:call("get_AccessItemCallback") == nil
                bomb = bomb and plain
                local ammo, heal = not bomb and plain and ammo_for(id), not bomb and plain and value(id)
                local stuff = not bomb and plain and not ammo and not heal and raw(id)
                list[#list + 1] = { o = o:add_ref(), id = bomb and ty or id, n = n, x = q.x, y = q.y, z = q.z, pos = pos and pos:add_ref(), ammo = ammo, heal = heal, arm = bomb and true or nil, ty = bomb and ty or nil,
                    ok = (bomb or ammo or heal or stuff) and true or false }
            end
        end
        if #list ~= #w.list then told("items in the scene: " .. #list) end
        w.list = list
    end
    local function there(e)                         -- it is still there and can be picked up
        local o = e.o
        if o:call("get_Valid") ~= true or o:call("get_ColliderSleep") == true then return false end
        local go = o:call("get_GameObject")
        return go ~= nil and go:call("get_Draw") == true and (not e.pos or e.pos:call("checkEnableItemPick") == true)
    end
    local function clear(e, p)                      -- nothing in between, measured from the chest
        local dx, dy, dz = e.x - p.x, e.y + 0.1 - p.y - 1.3, e.z - p.z
        local l = sqrt(dx * dx + dy * dy + dz * dz)
        return l < 0.5 or free_part(p.x, p.y + 1.3, p.z, dx, dy, dz) * l > l - 0.45
    end
    local function take(e)
        -- First it is taken out of the world the same way the game does it, which also writes it down in the save and on the map.
        -- Only then does player 2 get it: if something fails, there are not two of it.
        e.o:call("unregisterSetItem")
        e.pos:call("vanishItemAndSave")
        e.pos:call("setCleared")
        w.calm, w.at = C.n + 20, C.n - 40
        for i, o in ipairs(w.list) do if o == e then table.remove(w.list, i) break end end
        if e.arm then bag.stack(e.ty, e.n) else gain(e.id, e.n) end
        C.chime(CROSS, "DECIDE", GET, e)
        local s = e.arm and arm_name(e.ty) or name(e.id)
        bag.got = { e = e, s = s, t = C.n }
        told(string.format("picks up %s (%d) x%d, %s", s, e.id, e.n, e.arm and "to throw, now " .. bag.mag[e.ty] or e.ammo and "ammunition for weapon " .. e.ammo or e.heal and "healing item, " .. e.heal or "to combine"))
        w.check = { t = C.n, e = e }
    end
    local function drink(id)                        -- id: that healing item; without id, the one that suits best
        local function no(s) note(s) C.chime(ORDER, "ERROR") end
        if #bag.heal == 0 then return no(C.T("NOTHING TO HEAL WITH", "SIN CURAS")) end
        if life.now >= life.full then return no(C.T("FULL HEALTH", "VIDA COMPLETA")) end
        table.sort(bag.heal, function(x, y) return x.v < y.v end)
        local need, k = life.full - life.now, nil           -- the smallest that is enough; if none is, the biggest
        for i, h in ipairs(bag.heal) do if id == nil and h.v >= need or h.id == id then k = i break end end
        local h = table.remove(bag.heal, k or #bag.heal)
        local v = h.v
        life.now = floor(min(life.full, life.now + v))
        C.chime(ORDER, "DECIDE", USE, h)
        told(string.format("player 2 heals %d, %d left", v, #bag.heal))
        note(C.T("HEALED", "CURADO"))
    end
    -- To player 1, if they are close: the other way round, what heals player 1 also heals both; this does not, so life.heal is corrected.
    local function give(id)
        if #bag.heal == 0 or not C.p1 then return end
        local h = C.p1:call("get_HitPointController")
        local now, full = h:call("get_CurrentHitPoint"), h:call("get_DefaultHitPoint")
        local a, b = C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position"), C.tr2:call("get_Position")
        local who = C.name1 or C.T("PLAYER 1", "EL JUGADOR 1")
        local function no(s) note(s:format(who)) C.chime(ORDER, "ERROR") end
        if (a.x - b.x) ^ 2 + (a.z - b.z) ^ 2 > 9 or abs(a.y - b.y) > 2 then return no(C.T("%s IS FAR AWAY", "%s ESTÁ LEJOS")) end
        if now <= 0 or now >= full then return no(C.T("%s DOES NOT NEED IT", "%s NO LO NECESITA")) end
        for i, q in ipairs(bag.heal) do
            if q.id == id then
                table.remove(bag.heal, i)
                local to = floor(min(full, now + q.v))
                h:call("set_CurrentHitPoint", to)
                life.heal = to
                C.chime(ORDER, "DECIDE", USE, q)
                note(C.T("YOU HEALED %s", "CURASTE A %s"):format(who))
                told(string.format("player 2 heals player 1: from %d to %d, %d left", now, to, #bag.heal))
                return
            end
        end
    end
    ------------------------------------------------ what they have is kept
    -- What they pick up disappears from the world and that stays in the save, so their things have to last too. They are written
    -- when they change; the program outside saves the file, without holding the game back.
    local FILE = "player2.json"
    local function pack()
        local o = { version = 1, left = {}, mag = {}, first = {}, heal = {} }
        for id, n in pairs(bag.left) do
            n = bag.saved and bag.saved[id] or n        -- with infinite ammo, what they really had
            if n > 0 then o.left[#o.left + 1] = { id, floor(n) } end
        end
        for ty, n in pairs(bag.mag) do o.mag[#o.mag + 1] = { ty, floor(bag.real and bag.real[ty] or n), floor(bag.size[ty] or 0) } end
        for id in pairs(bag.first) do o.first[#o.first + 1] = id end
        for _, l in ipairs({ o.left, o.mag }) do table.sort(l, function(x, y) return x[1] < y[1] end) end
        table.sort(o.first)
        for _, h in ipairs(bag.heal) do o.heal[#o.heal + 1] = { h.id, floor(h.v) } end
        o.pads = {}
        for i = 1, 4 do if bag.pads[i] then o.pads[#o.pads + 1] = { i, bag.pads[i] } end end
        o.where, o.paired = {}, bag.paired == true
        for k, i in pairs(bag.where or {}) do o.where[#o.where + 1] = { k, floor(i) } end
        table.sort(o.where, function(x, y) return x[1] < y[1] end)
        o.gone, o.parts, o.gifts = {}, {}, {}
        for ty, who in pairs(bag.gone) do o.gone[#o.gone + 1] = { ty, who } end
        for ty, bits in pairs(bag.parts) do o.parts[#o.parts + 1] = { ty, bits } end
        for ty in pairs(bag.gifts) do o.gifts[#o.gifts + 1] = ty end
        table.sort(o.gifts)
        o.shelf = {}
        for i, v in ipairs(bag.shelf) do o.shelf[i] = { v[1], v[2], v[3] } end
        for _, l in ipairs({ o.gone, o.parts }) do table.sort(l, function(x, y) return x[1] < y[1] end) end
        return o
    end
    local function unpack_file()
        local o = json.load_file(FILE)
        if type(o) ~= "table" or o.version ~= 1 then return end
        for _, v in ipairs(o.left) do bag.left[v[1]] = v[2] end
        for _, v in ipairs(o.mag) do if v[3] > 0 then bag.mag[v[1]], bag.size[v[1]] = C.thrown[v[1]] and v[2] or min(v[2], v[3]), v[3] end end
        for _, id in ipairs(o.first) do bag.first[id] = true end
        for _, v in ipairs(o.heal) do bag.heal[#bag.heal + 1] = { id = v[1], v = v[2] } end
        for _, v in ipairs(o.pads or {}) do bag.pads[v[1]], bag.paired = v[2], true end
        bag.paired, bag.where = bag.paired or o.paired == true or nil, {}
        for _, v in ipairs(o.where or {}) do bag.where[v[1]] = floor(v[2]) end
        for _, v in ipairs(o.gone or {}) do bag.gone[v[1]] = floor(v[2]) end
        for _, v in ipairs(o.parts or {}) do bag.parts[v[1]] = floor(v[2]) end
        for _, ty in ipairs(o.gifts or {}) do bag.gifts[floor(ty)] = true end
        for i, v in ipairs(o.shelf or {}) do bag.shelf[i] = { floor(v[1]), floor(v[2]), floor(v[3]) } end
        bag.kept = json.dump_string(pack())
        told(string.format("player 2's things kept from before: %d weapons, %d kinds of ammunition, %d healing items", #o.mag, #o.left, #o.heal))
    end
    local function empty()
        bag.left, bag.mag, bag.size, bag.first, bag.heal, bag.pads, bag.gone, bag.gifts, bag.parts, bag.shelf = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
        bag.where, bag.paired, bag.saved, bag.real = {}, nil, nil, nil
    end
    local ok, why = pcall(unpack_file)
    if not ok then empty() told("could not read " .. FILE .. ": " .. tostring(why)) end
    function C.keep()                               -- every 5 seconds
        local o = pack()
        local s = json.dump_string(o)
        if s ~= bag.kept and json.dump_file(FILE, o) ~= false then bag.kept = s end
    end
    function C.start_over()                         -- from the menu, while they are out: their things, as the first time they joined
        empty()
        C.keep()
        log.info("player 2's things start over")
        return true
    end
    ------------------------------------------------ inventory
    -- It works like the game's: slots, a menu per item, combining by choosing the other one, and the four shortcuts on the
    -- D-pad. The game goes on while it is open: player 2 can walk, and aiming closes it. With the item box open they stay still, as player 1
    -- does, and the left stick moves the cursor too.
    local L1, CIRCLE, L3 = 256, 128, 4096
    local PADS = B.UP | B.DOWN | B.LEFT | B.RIGHT
    local KEYS = B.TRIANGLE | B.SQUARE | PADS | X | L3
    local DIR = { B.UP, B.RIGHT, B.DOWN, B.LEFT }
    local COLS, SEEN, LEAST = 4, 5, 8              -- slots per row, rows in sight, and slots that are always shown
    local FULL_TIME = 90
    local CROSS_TIME, CROSS_BYE = 60, 14            -- the game's D-pad: 60 frames since it is pressed, and what it takes to fade
    local function pieces() return __pieces end     -- the game's own, if they could be put together
    local function plain(s)                         -- texts of the game: without tags or line breaks
        return (s:gsub("<[^>]*>", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
    end
    -- Texts of the menu, from the game and in the console's language: the identifiers the game keeps in via.gui.MsgID.
    local MSG = {
        title = "42efbf9d7e873049965f3fc04b9e349a", ok = "5ea264ffc88c414ca33f8c1753df21f7", back = "4924a468d5789a4f9eb7ec58431b147f", close = "af70ae88b1074f4ea2b845e4de90d23f",
        use = "16b1b40b5bff8b4f971fe2d9fd6e4a37", equip = "f3096a14d5225f4e9feb40ed5e1b152f", mix = "28c4cdcc7448ce4d881efba6a106ca1e", pad = "bb0e231e44cc5f42ab84587374faae48",
        use_help = "3f8cb9bd9a78dd46889fa8578cad5116", equip_help = "c344dd847fcd2b43a09c457314668d1e", mix_help = "f85c1324ec949648804023e1c7b709b6", pad_help = "76430b361f94184c8bdbd030ea526c53",
        mixing = "f95231aaa53fe04c86d397886f9f180b", padding = "99d8f518d3171b439f793fc55ff3fe98",
        move = "6b5f4bcfa921b4438411c4f0d06725a1", moving = "caa5b4b502e7fd48b144d97bd0349d6e",
        pad_new = "373eaa4d0dc36d4698660e361901e2ad", pad_swap = "52067166c62f414f8a0aa49c98840722", pad_move = "4c09e0647328684294e61981ed6ea2c0", pad_erase = "74cc595fff502a468ed0ee214c43bf7c",
        endless = "7340e5c75141dc4db74727e5c3f52855",
        store = "f201050148aaf7458f68c41309523c00", store_help = "777324027c085d4aa5a52679c96286e1", store_menu = "edeb48f57e5de9419a71534580ee7957",
        take = "8975532313697b49b049b39060d4a182", take_help = "49d6dba3721ffe40a8dfbb89e6db7013", take_menu = "0dfe64a77c9f054ebcfd9d62f1057be4",
    }
    local function say(k, own)                      -- own: what is shown if the game does not have it
        bag.say = bag.say or {}
        local e = bag.say[k]
        if not e or not e.game and e.t < 3 and C.n - e.at > 120 then
            local ok, s = pcall(function()
                local id = ValueType.new(sdk.find_type_definition("System.Guid"))
                for i = 0, 15 do id:write_byte(i, tonumber(MSG[k]:sub(i * 2 + 1, i * 2 + 2), 16)) end
                return sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)"):call(nil, id)
            end)
            local raw = ok and s and tostring(s) or ""
            s = plain(raw)
            e = { game = s ~= "" and s or nil, raw = raw, t = (e and e.t or 0) + 1, at = C.n }
            bag.say[k] = e
            told(string.format("text %s: %s", k, raw ~= "" and raw or ok and "empty" or "could not be asked for"))
        end
        return e.game or own
    end
    local function buttons(...)                     -- the texts of the buttons as they are, which bring their picture; nothing if one of them is missing
        local o = {}
        for _, k in ipairs({ ... }) do
            say(k)
            local s = bag.say[k].raw
            if not s:find("<", 1, true) then return end
            o[#o + 1] = s
        end
        return table.concat(o, "    ")
    end
    local function about(q)                         -- the description the game has, and as it is for the original piece
        bag.about = bag.about or {}
        if not bag.about[q.key] then
            local ok, s = pcall(function() return single("gamemastering.ItemManager"):call(q.arm and "getWeaponDetail" or "getItemDetail", q.id, 0) end)
            s = ok and s and tostring(s) or ""
            bag.about[q.key] = { plain(s), s }
            if not ok then told("no description of " .. q.key) end
        end
        return bag.about[q.key][1], bag.about[q.key][2]
    end
    local function big(key, arm, id)                -- what takes two slots in the game's inventory
        bag.big = bag.big or {}
        local parts = arm and bag.parts[id] or 0    -- some take two only with one of their parts on
        key = key .. "+" .. parts
        if bag.big[key] == nil then
            local ok, v = pcall(function()
                local t = sdk.find_type_definition(N .. "gamemastering.InventoryManager")
                if arm then return t:get_method("isFatWeapon"):call(nil, id, parts) end
                return t:get_method("isFatItem"):call(nil, id)
            end)
            bag.big[key] = ok and v == true
        end
        return bag.big[key]
    end
    local function named(id)
        bag.names = bag.names or {}
        bag.names[id] = bag.names[id] or name(id)
        return bag.names[id]
    end
    function bag.endless_sign() return say("endless", "∞") end
    local function weapon_row(i)
        local a = gun.list[i]
        local ty = a.w
        meet(ty)
        bag.names = bag.names or {}
        bag.names["a" .. ty] = bag.names["a" .. ty] or arm_name(ty)
        local n = floor(bag.mag[ty])                -- like the game's: no number on a knife, and the sign of infinity on what never runs out
        if bag.endless[ty] then n = bag.endless_sign() end
        return { arm = i, ty = ty, id = ty, parts = bag.parts[ty], key = "a" .. ty, s = bag.names["a" .. ty], n = n, hide = blade(ty) or nil, full = not bag.endless[ty] and n >= bag.size[ty],
            wide = big("a" .. ty, true, ty) }
    end
    local function pair_up()                        -- the first time, the D-pad gets a weapon of each kind, and then the others
        if bag.paired then return end
        bag.paired = true
        local line, seen = {}, {}
        for _, a in ipairs(gun.list) do local k = class(a.w) if not seen[k] then seen[k] = a.w line[#line + 1] = a.w end end
        for _, a in ipairs(gun.list) do if seen[class(a.w)] ~= a.w then line[#line + 1] = a.w end end
        for i = 1, min(4, #line) do bag.pads[i] = "a" .. line[i] end
    end
    local function rows()                           -- weapons, ammo by kind, and each healing item and each thing to mix in its slot
        local out, had = {}, {}
        pair_up()
        local function put(q)
            q.wide = q.wide or false
            for i = 1, 4 do if bag.pads[i] == q.key and not had[q.key .. "@"] then q.pad = i had[q.key .. "@"] = true end end
            out[#out + 1] = q
        end
        for i in ipairs(gun.list or {}) do put(weapon_row(i)) end
        for i = 1, #out do
            for _, id in ipairs(kinds(out[i].ty)) do
                if not had[id] and (bag.left[id] or 0) > 0 then
                    had[id] = true
                    put({ ammo = id, id = id, key = "o" .. id, s = named(id), n = floor(bag.left[id]) })
                end
            end
        end
        for _, h in ipairs(bag.heal) do put({ heal = h.id, id = h.id, key = "o" .. h.id, s = named(h.id), n = 1, hide = true }) end
        local rest = {}
        for id, n in pairs(bag.left) do if n > 0 and not had[id] then rest[#rest + 1] = id end end
        table.sort(rest)
        for _, id in ipairs(rest) do
            if ammo_for(id) == nil and raw(id) then for _ = 1, min(bag.left[id], 9) do put({ stuff = id, id = id, key = "o" .. id, s = named(id), n = 1, hide = true }) end
            else put({ ammo = id, id = id, key = "o" .. id, s = named(id), n = floor(bag.left[id]) }) end
        end
        return out
    end
    -- Each thing stays in its slot, as in the game's: new things go to the first free place, and big ones take two of the
    -- same row. bag.where keeps the place by name and order ("o2#1", "o2#2": two of the same).
    local function layout()
        local g, last, list, n, live = {}, 0, rows(), {}, {}
        bag.where = bag.where or {}
        local where = bag.where
        local function free(i, wide) return not g[i] and (not wide or i % COLS < COLS - 1 and not g[i + 1]) end
        local function put(q, i)
            g[i], where[q.uid] = q, i
            if q.wide then g[i + 1] = "covered" end
            last = max(last, i + (q.wide and 1 or 0))
        end
        for _, q in ipairs(list) do
            n[q.key] = (n[q.key] or 0) + 1
            q.uid = q.key .. "#" .. n[q.key]
            live[q.uid] = true
        end
        for k in pairs(where) do if not live[k] then where[k] = nil end end
        for _, q in ipairs(list) do
            local i = where[q.uid]
            if i and free(i, q.wide) then put(q, i) live[q.uid] = false end
        end
        for _, q in ipairs(list) do
            if live[q.uid] then
                local i = 0
                while not free(i, q.wide) do i = i + 1 end
                put(q, i)
            end
        end
        bag.grid, bag.total = g, max(LEAST, (last // COLS + 1) * COLS)
        bag.cur = max(0, min(bag.cur or 0, bag.total - 1))
        if g[bag.cur] == "covered" then bag.cur = bag.cur - 1 end
    end
    local function vacate(q)                        -- that one was used up: the equal ones that follow keep their place
        local key, i = q.uid:match("^(.*)#(%d+)$")
        i = floor(tonumber(i))
        while bag.where[key .. "#" .. i + 1] do bag.where[key .. "#" .. i] = bag.where[key .. "#" .. i + 1] i = i + 1 end
        bag.where[key .. "#" .. i] = nil
    end
    bag.vacate, bag.arm_name = vacate, arm_name
    local function relocate(from, to)               -- move: what was there goes to the place left free
        local g, a = bag.grid, bag.grid[from]
        if type(a) ~= "table" then return false end
        if from == to then return true end
        if a.wide and to % COLS == COLS - 1 then to = to - 1 end
        if g[to] == "covered" and to - 1 ~= from then to = to - 1 end
        local used, out = {}, {}
        for i = 0, bag.total - 1 do used[i] = g[i] ~= nil end
        used[from] = false
        if a.wide then used[from + 1] = false end
        for i = to, to + (a.wide and 1 or 0) do
            local b = g[i] == "covered" and g[i - 1] or g[i]
            if b and b ~= a and not (out[1] and out[1][1] == b) then
                local at = g[i] == "covered" and i - 1 or i
                out[#out + 1] = { b }
                used[at] = false
                if b.wide then used[at + 1] = false end
            end
            used[i] = true
        end
        for _, o in ipairs(out) do
            local w = o[1].wide
            for _, i in ipairs({ from, from + 1, from - 1 }) do
                if i >= 0 and not used[i] and i // COLS == from // COLS and (not w or i % COLS < COLS - 1 and not used[i + 1]) then
                    o[2], used[i] = i, true
                    if w then used[i + 1] = true end
                    break
                end
            end
            if not o[2] then return false end       -- it does not fit: nothing is moved
        end
        for _, o in ipairs(out) do bag.where[o[1].uid] = o[2] end
        bag.where[a.uid], bag.cur = to, to
        layout()
        return true
    end
    local function on()                             -- what is selected: a slot, or a row of the item box
        if bag.box and bag.box.at then return bag.box.list[bag.box.at] end
        local q = bag.grid[bag.cur]
        return type(q) == "table" and q or nil
    end
    local function seek(key) for i = 0, bag.total - 1 do if type(bag.grid[i]) == "table" and bag.grid[i].key == key then return i end end end
    local function move(down)                       -- D-pad around the grid, wrapping at the edges
        local i, n = bag.cur, bag.total
        local step = down & B.LEFT ~= 0 and -1 or down & B.RIGHT ~= 0 and 1 or down & B.UP ~= 0 and -COLS or COLS
        i = (i + step) % n
        if bag.grid[i] == "covered" then i = (step == 1 and i + 1 or i - 1) % n end
        bag.cur = floor(i)
        C.chime(GRID, abs(step) == 1 and "CURSOR_LR" or "CURSOR_UD")
    end
    local function match(a, b)                      -- what happens when two slots are combined: "refill", what comes out, or nothing
        if not a or not b or a == b or type(a) ~= "table" or type(b) ~= "table" then return end
        if b.arm then a, b = b, a end
        if a.arm then
            if not b.ammo or bag.mag[a.ty] >= bag.size[a.ty] then return end
            for _, id in ipairs(kinds(a.ty)) do if id == b.id then return "refill", a, b end end
            return
        end
        if a.ammo or b.ammo then return end
        local r = mix(a.id, b.id)
        if r then return r end
    end
    local function spend(q)
        vacate(q)
        if q.heal then for i, h in ipairs(bag.heal) do if h.id == q.id then table.remove(bag.heal, i) return end end end
        bag.left[q.id] = (bag.left[q.id] or 0) - 1
    end
    local function combine(a, b)
        local r, arm, ammo = match(a, b)
        if not r then return false end
        local key
        if r == "refill" then
            local n = fill(arm.ty)
            told(string.format("combines ammunition %d with weapon %d: %d go in", ammo.id, arm.ty, n))
            key = arm.key
        else
            local place = bag.where[b.uid]
            spend(a) spend(b)
            local n = r.n + (r.more > 0 and math.random(0, r.more) or 0)
            gain(r.id, n)
            told(string.format("combines %d with %d: makes %d x%d", a.id, b.id, r.id, n))
            key = "o" .. r.id
            local had = 1
            while bag.where[key .. "#" .. had] do had = had + 1 end
            if place then bag.where[key .. "#" .. had] = place end      -- it stays where the other one was
        end
        layout()
        bag.cur = seek(key) or bag.cur
        bag.flash, bag.flash_t = bag.cur, C.n
        return true
    end
    local function wearable(key)                    -- what a shortcut holds, to show it and to use it
        if not key then return end
        local id = tonumber(key:sub(2))
        if key:sub(1, 1) == "a" then
            for i, a in ipairs(gun.list or {}) do if a.w == id then return weapon_row(i) end end
            return
        end
        local n = 0
        for _, h in ipairs(bag.heal) do if h.id == id then n = n + 1 end end
        return n > 0 and { heal = id, id = id, key = key, s = named(id), n = n, hide = n == 1, wide = false } or nil
    end
    local function pads() local o = {} for i = 1, 4 do o[i] = wearable(bag.pads[i]) end return o end
    local function commands(q)
        local o = {}
        local function put(s, what, help, pic) o[#o + 1] = { s, what, help, pic = pic } end     -- pic: the game's picture of that order
        if bag.box then                             -- with the item box open the game has a single order, and so does this
            if bag.box.at then put(say("take", C.T("Take out", "Sacar")), "box", say("take_menu", C.T("Take it out of the item box.", "Sacarlo del baúl.")), 9)
            else put(say("store", C.T("Store", "Guardar")), "box", say("store_menu", C.T("Put it in the item box.", "Guardarlo en el baúl.")), 9) end
            o[1].most, o[1].num = C.box.many(q)
            return o
        end
        if q.arm and q.ty ~= gun.ty then put(say("equip", C.T("Equip", "Equipar")), "equip", say("equip_help", C.T("Take it in hand.", "La toma en la mano.")), 3) end
        if q.heal then
            local use, one = say("use", C.T("Use", "Usar")), C.name1 or C.T("PLAYER 1", "JUGADOR 1")
            put(use, "use", say("use_help", C.T("Restores health.", "Recupera salud.")), 2)
            put(use .. ": " .. one, "give", q.s .. ": " .. one, 2)
        end
        put(say("mix", C.T("Combine", "Combinar")), "mix", say("mix_help", C.T("With its ammunition, its weapon or another herb.", "Con sus balas, su arma u otra planta.")), 6)
        if q.arm or q.heal then put(say("pad", C.T("Shortcut", "Acceso rápido")), "pad", say("pad_help", C.T("Goes on one arrow of the D-pad.", "Queda en una flecha de la cruceta.")), 5) end
        o[#o + 1] = C.share and C.share.row(q)
        return o
    end
    local function press(down)                      -- X and Circle, depending on where they are
        local yes, no, q = down & X ~= 0, down & CIRCLE ~= 0, on()
        if bag.mode == "menu" then
            local m = bag.menu
            if down & B.UP ~= 0 then m.at = (m.at - 2) % #m.list + 1 elseif down & B.DOWN ~= 0 then m.at = m.at % #m.list + 1 end
            if down & (B.UP | B.DOWN) ~= 0 and #m.list > 1 then C.chime(ORDER, "CURSOR_UD") end
            if no or not q then bag.mode = nil return C.chime(ORDER, "CANCEL") end
            local o = m.list[m.at]
            if o.most and down & (B.LEFT | B.RIGHT) ~= 0 then       -- how many. As in the game's: at the ends it goes round only with a new press
                local held = bag.held or 0
                local n = o.num + (down & B.LEFT ~= 0 and -1 or 1) * (held > 140 and 5 or 1)
                if n < 1 then n = (held > 0 or o.num > 1) and 1 or o.most elseif n > o.most then n = (held > 0 or o.num < o.most) and o.most or 1 end
                o.num = n
            end
            if not yes then return end
            local what = o[2]
            bag.mode = nil
            if what == "mix" or what == "pad" then C.chime(ORDER, "DECIDE", what == "mix" and CHOOSE or ASSIGN, q) end
            if what == "equip" then
                if C.loading then return C.chime(ORDER, "ERROR") end
                C.pick(q.arm)
                C.chime(ORDER, "DECIDE", EQUIP, q)
            elseif what == "use" or what == "give" then
                local n = #bag.heal
                if what == "use" then drink(q.heal) else give(q.heal) end
                if #bag.heal < n then vacate(q) end
            elseif what == "mix" then bag.mode, bag.from = "mix", bag.cur
            elseif what == "pad" then bag.mode, bag.to = "pad", q.pad or 1
            elseif what == "share" then C.share.over(q, o.num or 1)
            elseif what == "box" then C.box.over(q, o.num or 1) end
        elseif bag.mode == "mix" then
            local a = bag.grid[bag.from]
            if no or yes and bag.cur == bag.from then bag.mode, bag.cur = nil, bag.from C.chime(GRID, "CANCEL")
            elseif yes then
                if combine(a, q) then bag.mode = nil C.chime(GRID, "DECIDE", MIX, a, q)
                else note(C.T("THEY CANNOT BE COMBINED", "NO SE PUEDEN COMBINAR")) C.chime(GRID, "ERROR") end
            elseif down & PADS ~= 0 then move(down) end
        elseif bag.mode == "pad" then           -- the arrow picks the place; X assigns it, and what was there goes to the old place
            for i = 1, 4 do if down & DIR[i] ~= 0 then bag.to = i end end
            if down & PADS ~= 0 then C.chime(CROSS, down & (B.UP | B.DOWN) ~= 0 and "CURSOR_UD" or "CURSOR_LR") end
            if no or not q then bag.mode = nil C.chime(CROSS, "CANCEL")
            elseif yes then
                C.chime(CROSS, "DECIDE")
                local old
                for i = 1, 4 do if bag.pads[i] == q.key then old = i end end
                if old == bag.to then bag.pads[old] = nil                   -- choosing the one it already has clears it
                else
                    if old then bag.pads[old] = bag.pads[bag.to] end
                    bag.pads[bag.to] = q.key
                end
                bag.mode, bag.done, bag.done_t = nil, bag.to, C.n
                told(string.format("shortcut %d: %s", bag.to, bag.pads[bag.to] or "cleared"))
            end
        elseif bag.mode == "move" then
            local a = bag.grid[bag.from]
            if no then bag.mode, bag.cur = nil, bag.from C.chime(GRID, "CANCEL")
            elseif yes or down & B.SQUARE ~= 0 then
                if relocate(bag.from, bag.cur) then bag.mode = nil C.chime(GRID, "DECIDE", PLAIN, a, q) else C.chime(GRID, "ERROR") end
            elseif down & PADS ~= 0 then move(down) end
        elseif bag.box and down & PADS ~= 0 then C.box.move(down, move)
        elseif bag.box and yes and q and C.box.why(q) then C.box.stays(q) C.chime(GRID, "ERROR")
        elseif down & PADS ~= 0 then move(down)
        elseif yes and q then bag.mode, bag.menu = "menu", { list = commands(q), at = 1 } C.chime(GRID, "DECIDE", PLAIN, q)
        elseif no or down & B.TRIANGLE ~= 0 then C.bag_close()
        elseif down & B.SQUARE ~= 0 and q and not bag.box then bag.mode, bag.from = "move", bag.cur C.chime(GRID, "DECIDE", CHOOSE, q) end
    end
    function C.bag_open()                           -- with Triangle, or next to the item box (box.lua)
        bag.open, bag.fade, bag.mode, bag.flash = true, 0, nil, nil
        bag.push, bag.walked = nil, true            -- the stick they came walking with does not move the cursor until it is let go of
        C.chime(ALL, "OPEN")
        layout()
        bag.cur = gun.ty and seek("a" .. gun.ty) or bag.cur
    end
    function C.bag_close()
        if bag.open then bag.open = nil C.chime(ALL, "CLOSE") end
        if bag.box then C.box.shut() end
    end
    local function quick(down)                      -- outside the inventory, the D-pad brings out what is assigned
        for i = 1, 4 do
            if down & DIR[i] ~= 0 then
                pair_up()
                local q = wearable(bag.pads[i])
                bag.pad_i, bag.pad_t = i, C.n
                if q and q.arm and q.ty ~= gun.ty and not C.loading then C.pick(q.arm) elseif q and q.heal then drink(q.heal) end
                return
            end
        end
    end
    local function lever()                          -- the left stick as if it were the D-pad: one direction at a time, and it holds on to the one it has
        local v, was = C.pad and C.pad:call("get_AxisL"), bag.push
        local x, y = v and v.x or 0, v and v.y or 0
        local wide, tall = abs(x), abs(y)
        if max(wide, tall) < 0.4 then bag.walked = nil end
        if bag.walked then return 0 end
        if was then
            local along, across = was == B.LEFT and -x or was == B.RIGHT and x or was == B.UP and y or -y, was & (B.LEFT | B.RIGHT) ~= 0 and tall or wide
            if along >= 0.4 and across < along * 1.5 then return was end
        end
        if max(wide, tall) < 0.6 then return 0 end
        return wide > tall and (x < 0 and B.LEFT or B.RIGHT) or y > 0 and B.UP or B.DOWN
    end
    function C.bag_keys(b, down)                    -- every frame; what is used here does not reach the rest
        C.keys_down = nil
        local jack = C.p2:call("get_IsJack") == true
        if C.menu or C.down or b & B.L2 ~= 0 or jack then C.bag_close() end
        if not bag.open then
            if down & B.TRIANGLE ~= 0 and b & B.L2 == 0 and not C.menu and not C.down and gun.list and not jack then C.bag_open()
            elseif b & L1 == 0 and down & PADS ~= 0 and not C.menu and not C.down and gun.list and not jack then quick(down) end
            local mask = ~(B.TRIANGLE | (b & L1 == 0 and PADS or 0))    -- with L1 held the D-pad does what it did before
            C.keys_down = down & mask
            return b & mask
        end
        layout()
        if bag.box then
            local push = b & PADS == 0 and lever() or 0
            if push ~= 0 and push ~= bag.push then down = down | push end
            b, bag.push = b | push, push ~= 0 and push or nil
        end
        -- held while choosing how many, or with the item box open, along its list or around the slots: it goes on by itself
        local side = b & (bag.mode == "menu" and B.LEFT | B.RIGHT or bag.box and (bag.box.at and B.UP | B.DOWN or PADS) or 0)
        bag.held = side ~= 0 and side == bag.side and (bag.held or 0) + 1 or 0
        bag.side = side
        press(bag.held > 20 and bag.held % (bag.mode == "menu" and 3 or 5) == 0 and down | side or down)
        C.keys_down = down & ~KEYS
        return b & ~KEYS
    end
    ------------------------------------------------ how it looks
    -- Each part is first asked of the game's pieces; the ones missing are drawn with the same look and in the same place.
    local S, X0, Y0, STEP = 86, 1030, 153, 96.3
    local GRAY = 0xB4B8B4
    local function wrap(s, px, most)                -- lines that fit in that width
        bag.lines = bag.lines or {}
        local k = px .. s
        if bag.lines[k] then return bag.lines[k] end
        local out, line = {}, ""
        for word in s:gmatch("%S+") do
            local try = line == "" and word or line .. " " .. word
            if line ~= "" and hud.wide(try, px) > most then out[#out + 1] = line line = word else line = try end
        end
        if line ~= "" then out[#out + 1] = line end
        bag.lines[k] = out
        return out
    end
    local function rule(x, y, w, a)                 -- a thin line that fades at the ends
        for i = 0, 7 do
            local e = w / 24
            draw.filled_rect(x + i * e, y, e, 1.5, hud.tone(GRAY, a * (i + 1) / 9))
            draw.filled_rect(x + w - (i + 1) * e, y, e, 1.5, hud.tone(GRAY, a * (i + 1) / 9))
        end
        draw.filled_rect(x + w / 3, y, w / 3, 1.5, hud.tone(GRAY, a))
    end
    local function box(x, y, w, h, c, line)         -- with the four corners cut
        local k = 6
        draw.filled_rect(x + 3, y, w - 6, h, c) draw.filled_rect(x, y + k, 3, h - 2 * k, c) draw.filled_rect(x + w - 3, y + k, 3, h - 2 * k, c)
        draw.filled_rect(x + k, y, w - 2 * k, 1.5, line) draw.filled_rect(x + k, y + h - 1.5, w - 2 * k, 1.5, line)
        draw.filled_rect(x, y + k, 1.5, h - 2 * k, line) draw.filled_rect(x + w - 1.5, y + k, 1.5, h - 2 * k, line)
        for _, q in ipairs({ { x + 2, y + 2 }, { x + w - 4, y + 2 }, { x + 2, y + h - 4 }, { x + w - 4, y + h - 4 } }) do draw.filled_rect(q[1], q[2], 2, 2, line) end
    end
    local function pad_icon(x, y, k, lit, a)        -- the D-pad, with the assigned arrow lit
        for i, d in ipairs({ { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }) do
            draw.filled_rect(x + d[1] * 8 * k - 3 * k, y + d[2] * 8 * k - 3 * k, 6 * k, 6 * k, hud.tone(i == lit and 0xFFFFFF or 0x787878, a * (i == lit and 1 or 0.8)))
        end
    end
    local function number(q, x, y, a)               -- x, y: the bottom right corner
        local s = tostring(q.n)
        draw.filled_rect(x - max(30, hud.wide(s, 22) + 12), y - 27, max(30, hud.wide(s, 22) + 12), 26, hud.tone(0, a * 0.5))
        hud.words(s, x - 7, y - 26, q.n == 0 and 0x4848E0 or q.full and 0x8CE68C or 0xE8E8E8, a, 22, "right")
    end
    local function cell(x, y, q, here, a, dim)
        local w = q and q.wide and S + STEP or S
        box(x, y, w, S, hud.tone(q and 0x1E1E1E or 0x141414, a * 0.8), hud.tone(here and 0xF4F4F4 or GRAY, a * (here and 1 or q and 0.65 or 0.4)))
        if here then for i = 0, 5 do draw.filled_rect(x + 2, y + 6 + i * (S - 12) / 6, w - 4, (S - 12) / 6, hud.tone(0xD4DCDC, a * (0.62 - i * 0.07))) end end
        if not q then hud.mark("X", x + 15, y + 6, hud.tone(0x9CA89C, a * 0.45), 62, 1.42) return end
        if __draw and __draw.icons == false then
            for i, s in ipairs(wrap(q.s, 15, w - 12)) do if i <= 3 then hud.words(s, x + w / 2, y + 10 + i * 17, hud.WHITE, a, 15, true) end end
        else draw.icon(q.arm and 2 or 1, q.id, x + 3, y + 3, w - 6, S - 6, hud.tone(0xFFFFFF, a)) end
        if q.pad or q.ty and q.ty == gun.ty then
            draw.filled_rect(x + 2, y + 6, w - 4, 20, hud.tone(0x101010, a * 0.45))
            if q.pad then pad_icon(x + 16, y + 16, 0.9, q.pad, a) end
            if q.ty and q.ty == gun.ty then hud.mark("E", x + w - 19, y + 5, hud.tone(0xF4F4F4, a), 22, 0.8) end
        end
        if not q.hide then number(q, x + w - 2, y + S - 4, a) end
        if dim then draw.filled_rect(x, y, w, S, hud.tone(0, a * 0.6)) end
    end
    local function wave(t)                          -- a beat, from 0 to 1
        local function bump(c, w, h) local d = (t - c) / w return h * math.exp(-d * d) end
        return bump(0.2, 0.05, 0.12) + bump(0.36, 0.014, -0.12) + bump(0.4, 0.016, 1) + bump(0.445, 0.018, -0.3) + bump(0.64, 0.07, 0.2)
    end
    local function pulse(a)                         -- the condition: a band with the colour of the life, with thin lines and the trace that runs
        local k = life.now / life.full
        local s = k > 0.6 and "FINE" or k > 0.3 and "CAUTION" or "DANGER"
        if pieces() and pieces().vital(s) then return end
        local c, speed = 0x4CB45A, 5
        if s == "DANGER" then c, speed = 0x2828D0, 9 elseif s == "CAUTION" then c, speed = 0x1E96E6, 7 end
        local x, y, w, h = 960, 760, 480, 144
        for i = 0, 11 do                            -- it fades to the right
            draw.filled_rect(x + i * w / 12, y, w / 12, h, hud.tone(c, a * 0.2 * (1 - i / 12)))
        end
        for r = 1, 17 do for i = 0, 3 do draw.filled_rect(x + i * w / 4, y + r * 8, w / 4, 1, hud.tone(c, a * 0.24 * (1 - i / 4))) end end
        bag.beat = ((bag.beat or 0) + speed) % (w + 150)
        local base, tall, dx, last = y + 98, 76, 4, nil
        for px = 60, w - 40, dx do
            local v = base - wave(px / 150 % 1) * tall
            local gone = bag.beat - px              -- how long since the tip went by
            if gone < 0 then gone = gone + w + 150 end
            local b = max(0.12, 1 - gone / 260) * min(1, (w - 40 - px) / 90)
            if last then draw.filled_rect(x + px, min(v, last) - 1, dx, max(2, abs(v - last) + 2), hud.tone(c, a * b)) end
            last = v
        end
        hud.words(s, x + 64, y + h - 42, c, a, 26)
    end
    local function cross(list, here, set, a, x, y)  -- the four shortcuts
        for i, d in ipairs({ { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }) do
            local q = list[i]
            if q then q = setmetatable({ pad = false, wide = false, ty = false }, { __index = q }) end
            cell(x + d[1] * 93 - S / 2, y + d[2] * 93 - S / 2, q, here == i, a)
        end
        pad_icon(x, y, 2, set and here, a)
    end
    local function menu(a, at)                      -- what can be done with what is selected; at: where, if it is not in its usual place
        local x, y, w = 1500, 506, 360
        if at then x, y, w = 936 + at[1], at[2] - 21, 220 end
        for i, m in ipairs(bag.menu.list) do
            local here = i == bag.menu.at
            for k = 0, 5 do draw.filled_rect(x + k * w / 6, y + (i - 1) * 46, w / 6, 42, hud.tone(here and 0xC8D0D0 or 0x181818, a * (here and 0.7 or 0.8) * (1 - k / 7))) end
            if here then draw.filled_rect(x, y + (i - 1) * 46, 3, 42, hud.tone(0xFFFFFF, a)) end
            hud.words(m[1], x + 24, y + 5 + (i - 1) * 46, hud.WHITE, a, 26)
            if m.most then hud.words((m.num > 1 and "< " or "  ") .. m.num .. (m.num < m.most and " >" or "  "), x + w - 20, y + 5 + (i - 1) * 46, hud.WHITE, a, 26, "right") end
        end
    end
    -- The list of the item box, to the right of the slots, where the D-pad is the rest of the time.
    local DRAWN = { n = 9, x = 486, y = Y0, w = 446, h = 62 }       -- the rows in sight and where the first one is on their half, when it is drawn here
    local function chest(a, p)
        local b, shape = bag.box, p and p.box_rows() or DRAWN
        local n, x, w, h = #b.list, 960 + shape.x, shape.w, shape.h
        b.shape = shape
        if b.at then b.top = max(min(b.top, b.at - 1), b.at - shape.n) end
        b.top = max(0, min(b.top, n - shape.n))
        hud.words(C.T("ITEM BOX", "BAÚL"), x + w / 2, 84, hud.WHITE, a, 32, true)
        rule(x, 134, w, a * 0.7)
        local view, here = {}, b.at and b.at - b.top or nil
        for i = 1, shape.n do view[i] = b.list[b.top + i] end
        if not (p and p.box({ list = view, at = here, lock = bag.mode == "menu" })) then
            for i, q in pairs(view) do
                local y, dim = shape.y + (i - 1) * h, q.why and 0.45 or 1
                if i == here then for k = 0, 7 do draw.filled_rect(x + k * w / 8, y, w / 8, h - 3, hud.tone(0xD4DCDC, a * 0.5 * (1 - k / 9))) end end
                draw.filled_rect(x, y + h - 2, w, 1, hud.tone(GRAY, a * 0.35))
                if not __draw or __draw.icons ~= false then draw.icon(q.arm and 2 or 1, q.id, x + 4, y + 3, (q.wide and 2 or 1) * (h - 8), h - 8, hud.tone(0xFFFFFF, a * dim)) end
                hud.words(q.s, x + 122, y + h / 2 - 15, hud.WHITE, a * dim, 24)
                if not q.hide then number(q, x + w - 4, y + h / 2 + 13, a * dim) end
            end
        end
        if n > shape.n then
            local tall = shape.n * h
            draw.filled_rect(x + w + 6, shape.y, 3, tall, hud.tone(GRAY, a * 0.25))
            draw.filled_rect(x + w + 6, shape.y + tall * b.top / n, 3, tall * shape.n / n, hud.tone(0xE0E0E0, a * 0.8))
        elseif n == 0 then hud.words(C.T("Empty", "Vacío"), x + w / 2, shape.y + 24, 0xB0B0B0, a, 24, true) end
    end
    local function berth()                          -- where the menu goes on their half with the item box open: over the slots, so that the list stays in sight
        local b = bag.box
        if b.at then return { 282, b.shape.y + (b.at - b.top - 0.5) * b.shape.h } end
        local q, c = bag.grid[bag.cur], bag.cur % COLS
        local wide = type(q) == "table" and q.wide
        local x, y = X0 - 960 + c * STEP + S / 2, Y0 + (bag.cur // COLS - bag.top) * STEP + S / 2
        if c + (wide and 1 or 0) < 2 then return { x + 71 + (wide and STEP or 0), y + 19 } end      -- to its right, as usual
        if c >= 2 then return { x - 244, y + 19 } end           -- or to its left
        return { x - 19, y + 68 }                   -- or below, for the one in the middle that takes two
    end
    local function panel()
        bag.fade = min(1, (bag.fade or 1) + 0.125)
        local a, p = bag.fade, pieces()
        local total = bag.total // COLS
        local row = bag.cur // COLS
        bag.top = max(0, min(bag.top or 0, total - SEEN))
        if row < bag.top then bag.top = row elseif row >= bag.top + SEEN then bag.top = row - SEEN + 1 end
        local from, n = bag.top * COLS, min(total, SEEN) * COLS
        local mixing, fits = bag.mode == "mix", {}
        if mixing then for i = 0, n - 1 do fits[i] = i + from ~= bag.from and match(bag.grid[bag.from], bag.grid[i + from]) ~= nil end end
        local flash = bag.flash and C.n - bag.flash_t < 40 and bag.flash - from or nil
        draw.filled_rect(960, 0, 960, 1080, hud.tone(0x080808, a * 0.62))
        hud.words(say("title", C.T("INVENTORY", "INVENTARIO")), X0 + 187, 84, hud.WHITE, a, 32, true)
        rule(X0 - 12, 134, 400, a * 0.7)
        local moving, b = bag.mode == "move", bag.box
        if b then chest(a, p) end
        local view, cur, spot = {}, not (b and b.at) and bag.cur - from or nil, b and bag.mode == "menu" and berth() or nil
        for i = 0, n - 1 do view[i] = bag.grid[i + from] end
        if not (p and p.slots({ list = view, total = n, cursor = cur, spot = spot, gun = gun.ty, mix = mixing and bag.from - from or nil, fits = fits, carry = moving and bag.from - from or nil, carried = moving and bag.grid[bag.from] or nil, menu = bag.mode == "menu" and bag.menu or nil, flash = flash, flash_new = flash ~= nil and C.n - bag.flash_t <= 1 })) then
            for pass = 1, 2 do                      -- the selected one last, so its border is on top
                for i = 0, n - 1 do
                    local q, here = view[i], i == cur
                    if q ~= "covered" and here == (pass == 2) then
                        cell(X0 + i % COLS * STEP, Y0 + i // COLS * STEP, q, here or (mixing or moving) and i == bag.from - from or i == flash, a, mixing and q and not fits[i] and i ~= bag.from - from)
                    end
                end
            end
        end
        if total > SEEN then                        -- there are more rows than fit
            local h = SEEN * STEP - STEP + S
            draw.filled_rect(X0 + 385, Y0, 3, h, hud.tone(GRAY, a * 0.25))
            draw.filled_rect(X0 + 385, Y0 + h * bag.top / total, 3, h * SEEN / total, hud.tone(0xE0E0E0, a * 0.8))
        end
        local list, set = pads(), bag.mode == "pad"
        local label
        if set and on() then                        -- what is going to happen with that arrow, in the game's words
            local key, other = on().key, false
            for i = 1, 4 do other = other or bag.pads[i] == key end
            if bag.pads[bag.to] == key then label = say("pad_erase", C.T("Remove", "Borrar")) elseif other then label = say("pad_move", C.T("Change", "Cambiar"))
            elseif list[bag.to] then label = say("pad_swap", C.T("Replace", "Reemplazar")) else label = say("pad_new", C.T("Assign", "Asignar")) end
        end
        local done = not set and bag.done and C.n - bag.done_t < 20 and bag.done or nil
        if not b and not (p and p.quick({ list = list, here = set and bag.to or nil, set = set, done = done, label = label })) then cross(list, set and bag.to, set, a, 1700, 330) end
        if bag.mode == "menu" and not (p and p.commands()) then menu(a, spot) end
        pulse(a)
        local q = on()
        local short, long = "", ""
        if q then short, long = about(q) end
        if not (p and p.caption(q and q.s or "", long)) and q then
            hud.words(q.s, 1460, 760, hud.WHITE, a, 28)
            rule(1448, 800, 440, a * 0.7)
            for i, s in ipairs(wrap(short, 21, 420)) do if i <= 5 then hud.words(s, 1460, 784 + i * 27, 0xD0D0D0, a, 21) end end
        end
        local help = C.note and C.note.s or bag.mode == "menu" and bag.menu.list[bag.menu.at][3]
            or b and q and (C.box.why(q) or C.box.where(q) or b.at and say("take_help", C.T("Choose what to take out.", "Elegí qué sacar.")) or say("store_help", C.T("Choose what to store.", "Elegí qué guardar."))) or mixing and say("mixing", C.T("Choose what to combine it with.", "Elegí con qué combinarlo."))
            or moving and say("moving", C.T("Choose where to move it.", "Elegí a dónde moverlo.")) or set and say("padding", C.T("Choose an arrow and confirm.", "Elegí una flecha y confirmá.")) or nil
        local keys
        if bag.mode then keys = buttons("ok", "back") elseif q and b then keys = buttons("ok", "close") elseif q then keys = buttons("move", "ok", "close") else keys = buttons("close") end
        if keys and p and p.guide(help, keys) then return end
        if help then hud.words(help, 1440, 944, 0xD8D8D8, a, 23, true) end
        local x = 1880                              -- the buttons, from right to left
        local function key(s, f) x = x - hud.wide(s, 24) hud.words(s, x, 1000, hud.WHITE, a, 24) x = x - 26 f(x, 1016, 0.62, a) x = x - 40 end
        key(bag.mode and say("back", C.T("Cancel", "Cancelar")) or say("close", C.T("Close", "Cerrar")), hud.ring)
        if q or bag.mode then key(say("ok", C.T("Confirm", "Confirmar")), hud.button) end
        if q and not bag.mode and not b then key(say("move", C.T("Move", "Mover")), hud.square) end
    end
    function C.items(down)                          -- every frame
        C.near, C.seen = nil, nil
        if not C.p2 or not C.tr2 or not gun.list then return end
        if C.n - w.at >= 60 then w.at = C.n find() end
        if w.check and C.n - w.check.t == 30 then
            local e = w.check.e
            told("after 30 frames the item " .. (e.o:call("get_Valid") == true and "is still in the scene" or "is gone") .. ", slot taken " .. tostring(e.pos:call("isItemSet")))
            w.check = nil
        end
        if C.down or C.menu or C.p2:call("get_IsJack") == true then return end
        if down & B.LEFT ~= 0 then drink() end
        local p, yaw = C.tr2:call("get_Position"), C.yaw or 0
        local fx, fz = sin(yaw), cos(yaw)
        local best, near, seen = nil, REACH, {}
        for _, e in ipairs(w.list) do
            local dx, dy, dz = e.x - p.x, e.y - p.y, e.z - p.z
            local r = sqrt(dx * dx + dz * dz)
            if r < SEE and dy > -0.8 and dy < 2.2 and there(e) then
                if C.n - (e.t or -99) >= 10 then e.t, e.free = C.n, clear(e, p) end
                if e.free then
                    if e.ok then seen[#seen + 1] = e end
                    if r < near and (r < 0.6 or dx * fx + dz * fz > 0.2 * r) then best, near = e, r end
                end
            end
        end
        -- Next to the item box, what is not for player 2 does not get in its way, and what they can take goes first only if they face it more.
        local c = C.chest and C.chest.close and C.chest
        if best and c and (not best.ok or near > 0.01 and ((best.x - p.x) * fx + (best.z - p.z) * fz) / near < c.front) then best = nil end
        C.near, C.seen = best and best.ok and best or nil, seen
        if best and down & X ~= 0 and C.n >= w.calm and not C.hold then
            if best.ok then take(best)
            else
                w.calm = C.n + 60
                note(C.T("%s HAS TO TAKE IT", "LO TIENE QUE LEVANTAR %s"):format(C.name1 or C.T("PLAYER 1", "EL JUGADOR 1")))
                told(string.format("not picked up: item %d x%d, weapon %s, another inside %s, has room %s, tells the game %s", best.id, best.n, tostring(best.o:get_field("WeaponType")),
                    tostring(best.o:get_field("AdditionalItemId")), tostring(best.pos ~= nil), tostring(best.pos ~= nil and best.pos:call("get_AccessItemCallback") ~= nil)))
            end
        elseif not best and not c and down & X ~= 0 and not C.hold then       -- for the log: why it does not offer what is close
            for _, e in ipairs(w.list) do
                local r = sqrt((e.x - p.x) ^ 2 + (e.z - p.z) ^ 2)
                if r < 1.8 and abs(e.y - p.y) < 2.5 and (w.why or 0) < 12 then
                    w.why = (w.why or 0) + 1
                    told(string.format("X next to item %d: at %.2f m, height %.2f, can be picked up %s, in sight %s", e.id, r, e.y - p.y, tostring(there(e)), tostring(e.free)))
                end
            end
        end
    end
    ------------------------------------------------ on screen
    local function spot(e)                          -- where a point of the world shows on the right half
        local v, c = C.view2, cam.c
        if not v or not c then return end
        local x, y, z = e.x - v.x, e.y + 0.08 - v.y, e.z - v.z
        local h = sqrt(v.fx * v.fx + v.fz * v.fz)
        local d = x * v.fx + y * v.fy + z * v.fz
        if d < 0.3 or h < 0.1 then return end
        local rx, rz = -v.fz / h, v.fx / h          -- the camera's right
        local ux, uy, uz = -v.fx * v.fy / h, h, -v.fz * v.fy / h
        if bag.tall == nil then bag.tall = c:call("get_VerticalEnable") ~= false end
        local k = (bag.tall and 540 or 480) / math.tan((c:call("get_FOV") or 70) * pi / 360) / d
        local sx, sy = 1440 + (x * rx + z * rz) * k, 540 - (x * ux + y * uy + z * uz) * k
        if sx > 1000 and sx < 1880 and sy > 60 and sy < 960 then return sx, sy end
    end
    local function counter()                        -- the ammo: when aiming, firing or reloading, and a while longer, like player 1's
        local ty = gun.ty
        if not gun.ok or not ty or not bag.size[ty] or bag.endless[ty] or blade(ty) then return end
        if C.hold or C.loading or bag.last ~= bag.mag[ty] or bag.last_ty ~= ty then
            if bag.last_ty then bag.aim_t = C.n end
            bag.last, bag.last_ty = bag.mag[ty], ty
        end
        local t = C.n - (bag.aim_t or -999)
        if t > FULL_TIME then return end
        local mag, rest, full = floor(bag.mag[ty]), floor(spare(ty)), bag.mag[ty] >= bag.size[ty]
        local kind = class(ty)
        if pieces() and pieces().ammo(mag, rest, full, t > FULL_TIME - 25, kind) then return end
        local a, x, y = min(1, (FULL_TIME - t) / 20), 1650, 948
        for i = 0, 9 do draw.filled_rect(x - 110 + i * 24, y - 6, 24, 58, hud.tone(0, a * 0.5 * (1 - abs(i - 4.5) / 5))) end
        if kind == 7 or kind > C.knife then return hud.words(tostring(mag), x + 24, y - 4, hud.WHITE, a, 42, "right") end      -- rockets and grenades: only how many are left
        hud.words(tostring(mag), x, y - 4, mag <= 0 and 0x4848E0 or full and 0x8CE68C or hud.WHITE, a, 42, "right")
        draw.filled_rect(x + 11, y + 2, 1.5, 40, hud.tone(0xD8D8D8, a * 0.8))
        hud.words(tostring(rest), x + 24, y, hud.WHITE, a, 26)
    end
    local function chevron(x, y, a)                 -- the tip down
        for i = 0, 5 do
            for _, s in ipairs({ -1, 1 }) do draw.filled_rect(x + s * (6 - i) - 1.2, y + i, 2.4, 2, hud.tone(0xE0E0E0, a)) end
        end
    end
    local function dot(x, y) draw.ellipse(x, y, 7, 7, 0x60000000) draw.ellipse(x, y, 4.5, 4.5, 0xE0E0E0E4) chevron(x, y + 11, 0.6) end      -- something of theirs, still a few steps away
    local function label(e, x, y, got, bye)         -- the label of the item, next to the X
        local v = { key = e, kind = e.arm and 2 or 1, id = e.id, name = e.arm and arm_name(e.id) or named(e.id), n = e.n, wide = big((e.arm and "a" or "o") .. e.id, e.arm, e.id), got = got ~= nil, bye = bye }
        if pieces() and pieces().card(v, x - 960, y) then return end
        local a = got and bye and max(0, 1 - (got - 30) / 20) or 1
        local up = got and bye and (got - 30) * 0.8 or 0
        local cx, cy = min(x + 34, 1640), y - 74 - up
        for i = 0, 7 do draw.filled_rect(cx + 62 + i * 26, cy + 4, 26, 34, hud.tone(0, a * 0.55 * (1 - i / 8))) end
        box(cx, cy, 60, 60, hud.tone(0x1E1E1E, a * 0.8), hud.tone(0xF0F0F0, a * (got and got < 14 and 1 or 0.6)))
        if got and got < 14 then draw.filled_rect(cx + 2, cy + 2, 56, 56, hud.tone(0xFFFFFF, a * 0.5 * (1 - got / 14))) end
        draw.icon(v.kind, e.id, cx + 3, cy + 3, 54, 54, hud.tone(0xFFFFFF, a))
        hud.words(v.name, cx + 72, cy + 7, hud.WHITE, a, 22)
        if e.n > 1 then hud.words(tostring(e.n), cx + 56, cy + 34, hud.WHITE, a, 20, "right") end
    end
    function C.bag_draw()
        if not C.p2 or C.menu or C.down then return end
        if bag.open and bag.grid and gun.list then panel() return end
        counter()
        local pt = C.n - (bag.pad_t or -999)
        if pt < CROSS_TIME + CROSS_BYE then                      -- the D-pad, for a moment after using it
            local v = { list = pads(), here = bag.pad_i, hud = true, hit = pt <= 1 and bag.pad_hit ~= bag.pad_t, bye = pt >= CROSS_TIME }
            bag.pad_hit = bag.pad_t
            if not (pieces() and pieces().quick(v)) then cross(v.list, v.here, false, min(1, (CROSS_TIME + CROSS_BYE - pt) / CROSS_BYE), 1716, 540) end
        end
        bag.got = bag.got or C.share and C.share.notice() or nil
        local got = bag.got
        if got then
            local t = C.n - got.t
            local x, y = spot(got.e)
            if t > 55 or not x then bag.got = nil else
                got.x, got.y = got.x or x, got.y or y
                if t < 10 then hud.button(x, y, 0.6, 1 - t / 10) end
                label(got.e, x, y, t, t >= 30)
            end
        end
        if C.hold then return end
        if C.gate then                              -- a passage crossed with the X
            local x, y = spot(C.gate)
            if x then hud.button(x, y, 0.6, 1) chevron(x, y + 24, 0.9) end
        end
        if C.chest then                             -- the item box
            local x, y = spot(C.chest)
            if x and C.chest.near then hud.button(x, y, 0.6, 1) chevron(x, y + 24, 0.9) elseif x then dot(x, y) end
        end
        for _, e in ipairs(C.seen or {}) do
            local x, y = spot(e)
            if x and e == C.near then
                hud.button(x, y, 0.6, 1)
                chevron(x, y + 24, 0.9)
                if not bag.got then label(e, x, y) end
            elseif x then dot(x, y) end
        end
    end
end
C.bag_setup()
function C.forget()                             -- player 2's character is gone, or another one replaces it
    if C.bag_close then C.bag_close() end
    if C.eye then C.eye.reset() end
    C.p2, C.ctrl, C.ord, C.tr2, C.ord_addr, C.view2 = nil, nil, nil, nil, nil, nil
    voice.seq, voice.fsm = nil, nil
    heard.at, heard.gun1, heard.hand, heard.tag2, heard.seen, heard.made, heard.wait, heard.asked, heard.mute, heard.last = {}, nil, nil, nil, nil, nil, nil, nil, nil, 0
    try("the enemies", hunt.forget)
    hunt.held = nil
    life.me, life.hp_addr, life.now, C.down = nil, nil, nil, nil
    C.story, C.immune = nil, nil
    C.fight, C.hold, C.loading, C.dir, C.jog, C.act, C.order = nil, false, nil, nil, false, 0, IDLE
    spawn = { stage = "choose", t = 0 }
    C.warned, C.armed, C.left, C.auto_set = nil, nil, nil, nil
    gun = { t = 0, k = 0, shots = 0 }
    kick.full, kick.set, kick.low, kick.shot = nil, nil, nil, nil
    step = { t = 0, k = 0 }
end
local function let_go(c)                       -- nobody keeps looking at that character or chasing it
    C.hold = false
    point_at()
    local g, em = c and c:call("get_GameObject"), single("EnemyManager")
    hunt.own = true
    try("let_go", each, g and em and em:call("get_ActiveEnemyList"), function(e) local h = obj(e:call("get_HateController")) if h then h:call("lose", g) end end)
    hunt.own = nil
end
-- The session (session.lua): joining and leaving, the options and their menu.
if __session then
    try("session", __session.start, C, { try = try, alive = alive, single = single, each = each, addr = addr, obj = obj, let_go = let_go,
        busy = function() return C.p1 ~= nil and busy() end, coming = function() return spawn.stage == "wait" end })
end
-- The playable character (playable.lua): what it needs from here.
if __playable then
    try("playable", __playable, C, { try = try, comp = comp, addr = addr, single = single, each = each, obj = obj, B = B, WT = WT, codes = PLAYER, names = NAMES, arsenal = arsenal, moves = moves,
        wounds = wounds, grabbed = grabbed, hit = life.on_hit, busy = busy, side = C.beside, gun = function() return gun end,
        settle = function() spawn.stage, C.armed = "ready", true end, let_go = let_go })
end
-- Player 2's camera and reticle, with the numbers of the game (camera.lua).
if __camera then try("the camera of player 2", __camera, C, { try = try, comp = comp, addr = addr, single = single, obj = obj, each = each, main = main_camera }) end
-- Handing things over between both players (give.lua).
if __give then try("give", __give, C, { try = try, single = single, addr = addr, obj = obj, names = NAMES, arsenal = arsenal, gun = function() return gun end }) end
-- The item box, which is the same one for both (box.lua).
if __box and C.share then try("item box", __box, C, { try = try, native = native, comp = comp, addr = addr, single = single, obj = obj, free = free_part, gun = function() return gun end }) end
if not C.R then C.who = "companion" end
-- What goes into the report when a player marks a moment (report.lua).
if __report then
    try("report", __report, C, { single = single, obj = obj, each = each, addr = addr, alive = alive, gun = function() return gun end, errors = told, names = NAMES,
        cameras = function() local _, c = main_camera() return c, cam.on and cam.c or nil end,
        after = function(e) local hc = obj(e:call("get_HateController")) local h = hc and hunt.list[addr(hc)] return h and h.who end })
end
re.on_pre_application_entry("UpdateBehavior", function()
    C.n = C.n + 1
    local R = C.R
    if C.n % 15 == 0 or C.p1 and not alive(C.p1) then       -- or as soon as the game no longer has them, on going back to its main menu
        local c = try("player 1", player1)
        ready = c and ready + 1 or 0
        C.p1 = c and c:add_ref() or nil
        if C.p2 and not alive(C.p2) then
            log.info("player 2 is gone")
            if R then R.lost() end
            C.forget()
        end
        if ready == 12 then __in_game() __draw.play = true end
    end
    if C.n % 30 == 0 and ready > 0 then try("controllers", find_pad) end
    try("session", __session.step, ready >= 16 and C.p1 ~= nil)
    if ready >= 16 and C.p1 then
        -- Player 2 is the playable character, which playable.lua brings. A companion is only for when that one fails.
        if C.joined and C.who == "companion" and not C.sweeping and (C.n % 15 == 0 or spawn.stage == "wait") and not (R and R.stage) and not try("scene", busy) then try("character", spawn_step) end
        if C.p2 and C.n % 240 == 0 and (C.nh or 0) < 6 then C.nh = (C.nh or 0) + 1 try("health", health) end
        try("life", life_step)
        try("control", C.real and R.control or control)
        try("doors", C.doors)
        try("passages", C.passes)
        try("light and triggers", C.feel)
        try("posture", C.posture)
        C.carlos()
        if C.share then try("give", C.share.step) end
        if C.box then try("item box", C.box.step) end
        try("pace", C.gait)
        if C.n % 5 == 1 then try("area", C.stay) end
        if C.p2 and gun.list and C.n % 60 == 3 then try("endless ammunition", C.plenty, C.set.endless) end
        if C.n % 300 == 7 and C.p2 and gun.list then try("save", C.keep) end
        try("think", think)
        if R then try("playable", R.step) end
    end
    if R and R.stage then try("context", R.frame) end
    if C.report then try("report", C.report.step) end
end)
re.on_application_entry("UpdateBehavior", function() try("order", insist) try("height", lean) end)
re.on_application_entry("LateUpdateBehavior", function()
    -- A menu that opens or closes changes the screen in that very frame: a few frames late, it shows squeezed into one half, and
    -- the icons of the game come back made for the whole screen.
    local menu = ready > 0 and try("menu", menu_open) or false
    if menu ~= C.shown or C.n % 5 == 0 then
        C.menu, C.shown = menu, menu
        try("screen", split, ready >= 16 and C.p1 ~= nil and C.tr2 ~= nil and not try("scene", busy), menu)
    end
    if cam.on then try("new icons", C.icons) end
    if C.n % 30 == 10 and not C.menu then try("lights", C.lights, cam.on == true) end
    try("camera 2", aim_camera)
    if C.real then try("camera of player 2", C.R.after) end
    if C.eye and cam.on then try("camera of player 1", C.eye.watch) end
    try("ear", listen)
    if C.p2 and C.p1 and ready >= 16 then
        if C.n % 60 == 30 then try("sound", voices) end
        if not C.real then                          -- a companion's feet and the noise of its shots
            if C.n % 60 == 0 then try("feet", feet) end
            if C.n % 60 == 30 then try("noise", ears_on) end
            try("noise of the shot", bang)
        end
        try("rescue", C.rescue)
        if C.n % 10 == 5 then try("hunt", hunting) try("long grab", free_grab) end
        if C.n % 5 == 2 then try("aim of player 1", let_aim) end
        if not C.real then try("measure feet", measure_feet) end
    end
end)
re.on_frame(function()
    if C.n == 1 and __session then __session.news("Mod ready. Load your save.", "Mod listo. Cargá tu partida.") end
    if C.n % 1800 == 0 and C.n > 0 then
        local h, m, k, a, x = __stats()
        local now = os.clock()
        local fps = C.beat and 1800 / max(0.001, now - C.beat) or 0
        C.beat = now
        log.info(string.format("pulse: frame %d, %.0f per second, co-op %.2f ms (max %.1f), hooks %d, waits %d, memory %d KB", C.n, fps, a, x, h, m, k))
    end
    if __pieces then try("pieces", __pieces.step, cam.on == true and C.p2 ~= nil and not C.menu) end
    if C.board then try("co-op menu", C.board.draw) end
    if not cam.on then return end
    if not cam.since or C.n - cam.since < 12 then return end   -- right after splitting, drawing takes a few frames to settle into the halves
    try("interface", function()
        local ty = C.p1 and C.p1:call("get_SurvivorType")
        C.name1, C.name2 = (NAMES[ty] or C.T("Player 1", "Jugador 1")):upper(), (NAMES[C.type2] or C.T("Player 2", "Jugador 2")):upper()
        if not C.menu and menu_open() then C.menu = true end    -- when the pause opens, what is drawn goes away in that same frame
        hud.life(C.name1, C.name2)
        C.bag_draw()
        -- The game's own reticle. The cross drawn here is only for when that one is not available; knives and grenades have none in the game either.
        if not C.menu and not (C.eye and C.eye.reticle(gun)) and C.hold and (gun.cat or 0) < C.knife then hud.cross() end
    end)
end)
