-- For the simulator (tests/test_coop.py): asks for the playable character, uses it for a while and goes back to the companion.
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
re.on_frame(function()
    local C = __coop
    local R = C and C.R
    if not R or not C.p2 then return end
    n = n + 1
    if mcc and stage < 4 then renew() end
    if stage == 0 and n > 120 then
        memory()
        local list = s("offline.SurvivorManager"):call("get_PrefabInfoList")
        R.list = { { info = list:call("get_Item", 0), ty = 0, path = "sim", how = "pretend" } }
        C.who, stage = "playable", 1
        say("asking for the playable")
    elseif stage == 1 and C.real then stage, n = 2, 0
    elseif stage == 2 and n == 60 then
        local before = R.muted or 0
        R.as(function() s("offline.camera.CameraSystem"):call("exitAllCameraShake") end)
        s("offline.camera.CameraSystem"):call("exitAllCameraShake")
        say("requests stopped inside: " .. (R.muted or 0) - before)
        local e, _, own, zones, inside = __ctx.stats()
        say(string.format("objects %d, ranges %d, inside %s, playable character %s", own, zones, tostring(inside), tostring(C.p2:get_type_definition():get_full_name())))
        local mine, theirs, seen = R.mine.status:get_address(), __ctx.get(mcc + 0x58, "q"), nil
        R.as(function() seen = __ctx.get(mcc + 0x58, "q") end)
        say(string.format("camera record: inside their own %s, outside the game's %s, far %.0f", tostring(seen == mine), tostring(__ctx.get(mcc + 0x58, "q") == theirs and theirs ~= mine), __ctx.get(mine + 0x6C, "f")))
        -- something the game creates in the place of an old record while player 2 runs has to stay intact
        local broken, NEW = 0, 0x1122334455667788
        R.as(function() for _, o in ipairs(old) do for i = 0x10, 0x1A8, 8 do __ctx.set(o + i, "q", NEW) end end end)
        for _, o in ipairs(old) do for i = 0x10, 0x1A8, 8 do if __ctx.get(o + i, "q") ~= NEW then broken = broken + 1 end __ctx.set(o + i, "q", DEAD) end end
        say("damage to what took the place of an old record: " .. broken)
        C.pick(1)
        R.lend(C.p1:call("get_GameObject")) R.lend()
    elseif stage == 2 and n == 240 then
        say("pad reads " .. tostring((R.read or 0) > 100) .. ", by hand " .. tostring(R.by_hand))
        C.who, stage = "companion", 3
    elseif stage == 3 and not R.stage and not C.real and n > 300 then
        local _, _, own, zones = __ctx.stats()
        say(string.format("the companion is back: %s, objects %d, ranges %d", tostring(C.p2:get_type_definition():get_full_name()), own, zones))
        say("old camera records written to: " .. touched)
        stage = 4
    end
end)
