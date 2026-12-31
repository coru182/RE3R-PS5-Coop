-- For the simulator (tests/test_coop.py): player 2 joins, which brings the playable character straight away, uses it for a while,
-- leaves, comes back and presses the buttons many times in a row.
-- The pretend game lacks the parts that are read straight from memory, so they are made here.
local n, stage, held = 0, 0, {}
local function new(t) local o = sdk.create_instance(t or "System.Object"):add_ref() held[#held + 1] = o return o:get_address() end
local function s(k) return sdk.get_managed_singleton(k) end
local function say(x) log.info("[sim] " .. x) end
local mcc, old, touched, DEAD = nil, {}, 0, 0x7E5A5A5A7E5A5A5A
-- Like the game: the camera record is a new one on every frame and the previous one belongs to nobody. On the console, whoever
-- writes to an old record is writing to something else that took its place.
local function renew()
    local X, st = __ctx, new()
    X.set(st + 0x60, "f", 50, 50, 0.1, 1000)
    for i = 0, 3 do X.set(st + 0xE0 + 20 * i, "f", 1) X.set(st + 0x120 + 20 * i, "f", 1) X.set(st + 0x160 + 20 * i, "f", 1) end
    local was = X.get(mcc + 0x58, "q")
    X.set(mcc + 0x58, "q", st)
    if was == 0 then return end
    for i = 0x10, 0x1A8, 8 do X.set(was + i, "q", DEAD) end
    old[#old + 1] = was
    if #old < 4 then return end
    local o = table.remove(old, 1)
    for i = 0x10, 0x1A8, 8 do if X.get(o + i, "q") ~= DEAD then touched = touched + 1 return end end
end
local function memory()
    local X, is, cs = __ctx, s("offline.InputSystem"):get_address(), s("offline.camera.CameraSystem"):get_address()
    local box, units, far = new(), new(), new()
    mcc = new()
    X.set(is + 0xB0, "q", box) X.set(box + 0x10, "q", units)
    for k = 0, 4 do X.set(units + 0x20 + 8 * k, "q", new("offline.InputUnit")) end
    X.set(cs + 0xF0, "q", mcc) X.set(cs + 0xB8, "q", far)
    renew()
end
local seen, asks = {}, 0
re.on_frame(function()
    local C = __coop
    local R = C and C.R
    if not R or not C.p1 then return end
    if stage == 0 then                              -- before player 2 joins, which in this case happens by itself
        memory()
        local anew = R.anew
        R.anew = function()                         -- the list of characters of the pretend game only has companions
            anew()
            asks = asks + 1
            R.list = { { info = s("offline.SurvivorManager"):call("get_PrefabInfoList"):call("get_Item", 0), ty = 0, path = "sim", how = "pretend" } }
        end
        stage = 1
        return say("ready for the playable")
    end
    renew()
    n = n + 1
    if C.p2 then seen[C.p2:get_type_definition():get_full_name()] = true end
    if C.real then C.type2 = 13 end                 -- everybody is the same character in the pretend game, and player 2 may not be the same as player 1
    if stage == 1 and C.real then
        say(string.format("the first character is the playable one: camera behind them until the screen splits %s", tostring(R.first ~= nil and not C.view2)))
        stage, n = 2, 0
    elseif stage == 2 and n == 60 then
        local before = R.muted or 0
        R.as(function() s("offline.camera.CameraSystem"):call("exitAllCameraShake") end)
        s("offline.camera.CameraSystem"):call("exitAllCameraShake")
        say("requests stopped inside: " .. (R.muted or 0) - before)
        local e, _, own, zones, inside = __ctx.stats()
        say(string.format("objects %d, ranges %d, inside %s, playable character %s", own, zones, tostring(inside), tostring(C.p2:get_type_definition():get_full_name())))
        local mine, theirs, now = R.mine.status:get_address(), __ctx.get(mcc + 0x58, "q"), nil
        R.as(function() now = __ctx.get(mcc + 0x58, "q") end)
        say(string.format("camera record: inside their own %s, outside the game's %s, far %.0f", tostring(now == mine), tostring(__ctx.get(mcc + 0x58, "q") == theirs and theirs ~= mine), __ctx.get(mine + 0x6C, "f")))
        -- something the game creates in the place of an old record while player 2 runs has to stay intact
        local broken, NEW = 0, 0x1122334455667788
        R.as(function() for _, o in ipairs(old) do for i = 0x10, 0x1A8, 8 do __ctx.set(o + i, "q", NEW) end end end)
        for _, o in ipairs(old) do for i = 0x10, 0x1A8, 8 do if __ctx.get(o + i, "q") ~= NEW then broken = broken + 1 end __ctx.set(o + i, "q", DEAD) end end
        say("damage to what took the place of an old record: " .. broken)
        C.pick(1)
        R.lend(C.p1:call("get_GameObject")) R.lend()
        -- the turn after a perfect dodge, asked for each player; and one of the moves that choose the camera's setting
        local cs, point, move = s("offline.camera.CameraSystem"), sdk.create_instance("offline.NoticePoint"):add_ref(), sdk.create_instance("offline.escape.player.action.EsPlayerAction_ForceCamKind"):add_ref()
        cs:call("StartDodgeForceTwirler", point, 0.5, true, true)
        local one = R.lock ~= nil
        R.as(function() cs:call("StartDodgeForceTwirler", point, 0.5, true, true) end)
        local two = R.lock ~= nil and string.format("%.2f %s", R.lock.n, tostring(R.lock.up))
        cs:call("EndDodgeForceTwirler")
        local still = R.lock ~= nil
        R.as(function() move:call("start(via.behaviortree.ActionArg)", nil) move:call("end(via.behaviortree.ActionArg)", nil) cs:call("EndDodgeForceTwirler") end)
        say(string.format("perfect dodge: player 1's holds camera 2 %s, player 2's %s, player 1's end lets go %s, and player 2's %s", tostring(one), tostring(two), tostring(not still), tostring(R.lock == nil)))
        -- a turn that the camera makes by itself, asked for each player
        local cam, turn = sdk.create_instance("offline.camera.PlayerCameraController"):add_ref(), sdk.create_instance("offline.camera.ForceTwirlerParam"):add_ref()
        turn:write_float(0x10, 0.4) turn:write_float(0x14, 1.5) turn:write_float(0x18, 0.25) turn:write_byte(0x24, 1)
        cam:call("setForceTwirler", turn)
        local first = R.twirl ~= nil
        R.as(function() cam:call("setForceTwirler", turn) end)
        local w = R.twirl or {}
        say(string.format("a turn of the camera: player 1's in camera 2 %s, player 2's %.2f s %s %s %s", tostring(first), w.n or 0, tostring(w.free), tostring(w.over), w.yaw and string.format("%.2f %.2f", w.yaw - ((C.sign or -1) < 0 and math.pi or 0), w.pitch) or "nothing"))
        R.twirl = nil
    elseif stage == 2 and n == 240 then
        say("pad reads " .. tostring((R.read or 0) > 100) .. ", by hand " .. tostring(R.by_hand))
        C.toggle()
        stage = 3
    elseif stage == 3 and C.session.stage == "out" then
        local _, _, own, zones = __ctx.stats()
        say(string.format("out: playable %s, objects %d, ranges %d", tostring(C.real), own, zones))
        stage, n = 4, 0
    elseif stage == 4 then                          -- whoever presses many times in a row
        if n % 7 == 0 and n < 400 then C.toggle() end
        if n == 700 then
            local _, _, own, zones = __ctx.stats()
            local one = C.real == true and C.p2 ~= nil and C.session.stage == "in" or not C.real and not C.p2 and C.session.stage == "out"
            say(string.format("after pressing many times: all or nothing %s, asked %d times", tostring(one and (C.real and zones == 11 or not C.real and own + zones == 0)), asks))
            local kinds = {}
            for k in pairs(seen) do kinds[#kinds + 1] = k end
            say("characters player 2 had: " .. table.concat(kinds, " "))
            say("old camera records written to: " .. touched)
            stage = 5
        end
    end
end)
