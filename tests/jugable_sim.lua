-- Para el simulador (tests/test_coop3.py): pide el personaje jugable, lo usa un rato y vuelve al de antes. El juego de mentira
-- no tiene las piezas que se leen directo de la memoria, asi que se arman aca.
local n, stage, held = 0, 0, {}
local function new(t) local o = sdk.create_instance(t or "System.Object"):add_ref() held[#held + 1] = o return o:get_address() end
local function s(k) return sdk.get_managed_singleton(k) end
local function say(x) log.info("[sim] " .. x) end
local mcc, old, touched, DEAD = nil, {}, 0, 0x7E5A5A5A7E5A5A5A
-- Como el juego: en cada cuadro la ficha de la camara es otra y la anterior ya no es de nadie. Si alguien le escribe algo a una
-- ficha vieja, en la consola le esta escribiendo a otra cosa que quedo en ese lugar.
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
        R.list = { { info = list:call("get_Item", 0), ty = 0, path = "sim", how = "de mentira" } }
        C.who, stage = "playable", 1
        say("pide el jugable")
    elseif stage == 1 and C.real then stage, n = 2, 0
    elseif stage == 2 and n == 60 then
        local before = R.muted or 0
        R.as(function() s("offline.camera.CameraSystem"):call("exitAllCameraShake") end)
        s("offline.camera.CameraSystem"):call("exitAllCameraShake")
        say("pedidos frenados adentro: " .. (R.muted or 0) - before)
        local e, _, own, zones, inside = __ctx.stats()
        say(string.format("objetos %d, zonas %d, adentro %s, personaje jugable %s", own, zones, tostring(inside), tostring(C.p2:get_type_definition():get_full_name())))
        local mine, theirs, seen = R.mine.status:get_address(), __ctx.get(mcc + 0x58, "q"), nil
        R.as(function() seen = __ctx.get(mcc + 0x58, "q") end)
        say(string.format("ficha de la camara: adentro la suya %s, afuera la del juego %s, lejos %.0f", tostring(seen == mine), tostring(__ctx.get(mcc + 0x58, "q") == theirs and theirs ~= mine), __ctx.get(mine + 0x6C, "f")))
        -- la prueba 34: algo que el juego crea en el lugar de una ficha vieja, mientras corre el jugador 2, tiene que quedar entero
        local broken, NEW = 0, 0x1122334455667788
        R.as(function() for _, o in ipairs(old) do for i = 0x10, 0x1A8, 8 do __ctx.set(o + i, "q", NEW) end end end)
        for _, o in ipairs(old) do for i = 0x10, 0x1A8, 8 do if __ctx.get(o + i, "q") ~= NEW then broken = broken + 1 end __ctx.set(o + i, "q", DEAD) end end
        say("roto de lo que ocupa el lugar de una ficha vieja: " .. broken)
        C.pick(1)
        R.lend(C.p1:call("get_GameObject")) R.lend()
    elseif stage == 2 and n == 240 then
        say("lecturas del control " .. tostring((R.read or 0) > 100) .. ", a mano " .. tostring(R.by_hand))
        C.who, stage = "companion", 3
    elseif stage == 3 and not R.stage and not C.real and n > 300 then
        local _, _, own, zones = __ctx.stats()
        say(string.format("volvio el de antes: %s, objetos %d, zonas %d", tostring(C.p2:get_type_definition():get_full_name()), own, zones))
        say("fichas viejas de la camara con algo escrito: " .. touched)
        stage = 4
    end
end)
