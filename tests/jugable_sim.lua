-- Para el simulador (tests/test_coop3.py): pide el personaje jugable, lo usa un rato y vuelve al de antes. El juego de mentira
-- no tiene las piezas que se leen directo de la memoria, asi que se arman aca.
local n, stage, held = 0, 0, {}
local function new(t) local o = sdk.create_instance(t or "System.Object"):add_ref() held[#held + 1] = o return o:get_address() end
local function s(k) return sdk.get_managed_singleton(k) end
local function say(x) log.info("[sim] " .. x) end
local function memory()
    local X, is, cs = __ctx, s("offline.InputSystem"):get_address(), s("offline.camera.CameraSystem"):get_address()
    local box, units, mcc, st, far = new(), new(), new(), new(), new()
    X.set(is + 0xB0, "q", box) X.set(box + 0x10, "q", units)
    for k = 0, 4 do X.set(units + 0x20 + 8 * k, "q", new("offline.InputUnit")) end
    X.set(cs + 0xF0, "q", mcc) X.set(cs + 0xB8, "q", far) X.set(mcc + 0x58, "q", st)
    X.set(st + 0x60, "f", 50, 50)
    for i = 0, 3 do X.set(st + 0xE0 + 20 * i, "f", 1) X.set(st + 0x120 + 20 * i, "f", 1) X.set(st + 0x160 + 20 * i, "f", 1) end
end
re.on_frame(function()
    local C = __coop
    local R = C and C.R
    if not R or not C.p2 then return end
    n = n + 1
    if stage == 0 and n > 120 then
        memory()
        local list = s("offline.SurvivorManager"):call("get_PrefabInfoList")
        R.list = { { info = list:call("get_Item", 0), ty = 0, path = "sim", how = "de mentira" } }
        R.want, stage = true, 1
        say("pide el jugable")
    elseif stage == 1 and C.real then stage, n = 2, 0
    elseif stage == 2 and n == 60 then
        local before = R.muted or 0
        R.as(function() s("offline.camera.CameraSystem"):call("exitAllCameraShake") end)
        s("offline.camera.CameraSystem"):call("exitAllCameraShake")
        say("pedidos frenados adentro: " .. (R.muted or 0) - before)
        local e, _, own, zones, inside = __ctx.stats()
        say(string.format("objetos %d, zonas %d, adentro %s, personaje jugable %s", own, zones, tostring(inside), tostring(C.p2:get_type_definition():get_full_name())))
        C.pick(1)
        R.lend(C.p1:call("get_GameObject")) R.lend()
    elseif stage == 2 and n == 240 then
        say("lecturas del control " .. tostring((R.read or 0) > 100) .. ", a mano " .. tostring(R.by_hand))
        R.want, stage = nil, 3
    elseif stage == 3 and not R.stage and not C.real and n > 300 then
        local _, _, own, zones = __ctx.stats()
        say(string.format("volvio el de antes: %s, objetos %d, zonas %d", tostring(C.p2:get_type_definition():get_full_name()), own, zones))
        stage = 4
    end
end)
