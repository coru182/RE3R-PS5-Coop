-- Fuego automatico, pies y lugar de escucha de ingame/coop3.lua contra objetos de mentira.
-- Uso: lua tests/test_aim3.lua ingame/coop3.lua
local src = io.open(arg[1]):read("a")
local function cut(from, to) local a = assert(src:find(from, 1, true), from) return src:sub(a, assert(src:find(to, a, true), to) - 1) end
local CODE = "local C, gun, B, log, max, min, moves = ...\n" .. cut("local RIFLE = 2", "-- Para el informe: que le hace") .. "\nreturn trigger"
local BODY = "local C, gun, N, log, sdk, comp, addr, alive, try, settings, obj, native, main_camera, cam, Vector3f, max, min, abs, sqrt, thread = ...\n"
    .. cut("local LEGS = {", "---------------------------------------------------------------- cada cuadro") .. "\nreturn feet, measure_feet, listen, voices"
local ORDER = "local C, ATTACK = ...\nlocal PET, PRE = 'pet', 'pre'\n" .. cut("local function insist()", "local prev = 0") .. "\nreturn insist"
local bad = 0
local function check(ok, what) if not ok then bad = bad + 1 end print((ok and "OK  " or "MAL ") .. what) end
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
for _, c in ipairs({ { "la animacion", { loop = true } }, { "pedido al arma", { asks = true } }, { "orden repetida", {} } }) do
    local step, _, gun, cat, lines = world(c[2])
    for _ = 1, 30 do step(1) end
    for _ = 1, 180 do step(3) end
    local first = gun.shots
    for _ = 1, 20 do step(1) end
    local held = gun.shots
    for _ = 1, 120 do step(3) end
    check(held == first and gun.shots - held >= 12 and cat(lines, "\n"):find("anda con " .. c[1]), string.format("automatico con %s: %d tiros en 2 s", c[1], gun.shots - held))
end
do
    local step, _, gun = world({ loop = true, every = 1 })
    for _ = 1, 30 do step(1) end
    for _ = 1, 120 do step(3) end
    check(gun.shots >= 20 and gun.shots <= 25, "la cadencia no pasa de un tiro cada 5 cuadros: " .. gun.shots .. " en 2 s")
end
do
    local step, C, gun = world({ cat = 0, loop = true, asks = true })
    for _ = 1, 30 do step(1) end
    for _ = 1, 120 do step(3) end
    check(gun.shots == 1 and not C.auto, "la pistola sigue tirando de a uno")
end
-- Dos personajes con sus ajustes de pies, y un lugar de escucha que el juego vuelve a poner en la camara 1.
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
    local feet, measure, listen, voices = assert(load(BODY, "cuerpo"))(C, gun, "offline.", { info = function(s) lines[#lines + 1] = s end }, { typeof = function(t) return t end, to_int64 = function(v) return v end, to_ptr = function(v) return v end,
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
    check(v.GroundFilter == "a" and v.RayCastInterval == 1 and v.WallLimitAngle == 40 and v.RayCastSkipByDistance == false and v.BlendRate == 0.5, "los pies del jugador 2 quedan con los ajustes del 1")
    local n = S.leg2.sets
    for _ = 1, 5 do feet() end
    check(S.leg2.sets == n and S.leg1.v.RayCastSkipByDistance == true, "no los vuelve a escribir y no toca al jugador 1")
    for i = 1, 900 do S.foot[2] = i % 100 == 0 and 0.4 or 0.1 measure() end
    check(table.concat(lines, "\n"):find("jugador 1 altura 0.10 m, salto 0.000, bruscos 0; jugador 2 altura 0.40 m, salto 0.300, bruscos 34"), "mide los saltos bruscos de los pies")
end
do
    local S, C = scene()
    for _ = 1, 200 do S.tick() end
    check(math.abs(S.at.x - 1) < 0.01, "se escucha desde el medio de las dos camaras")
    S.game = false
    for _ = 1, 200 do S.tick() end
    check(math.abs(S.at.x - 1) < 0.01, "si el juego no lo mueve, no se va corriendo solo")
    S.game, C.view2.x = true, 40
    for _ = 1, 200 do S.tick() end
    check(math.abs(S.at.x - 3) < 0.01, "con los jugadores lejos no se aparta mas de 3 metros")
end
do
    local S = scene()
    S.voices()
    local seq, ask = S["offline.WwiseWeaponMotionSequence::lateUpdate"], S["offline.EquipmentManager::getMainWeaponForMotionSequence"]
    local function sound(who, on)               -- con que arma suena la animacion de cada uno
        S.thread = on or 1
        seq.pre({ 0, who })
        local w = ask.post(77)
        seq.post(0)
        return w
    end
    local before = sound(202)
    local gun = { id = 9, call = function() return { id = 88, call = function() end } end }
    S.gun.ok, S.gun.arm = true, gun
    check(before == 0 and sound(202) == 88 and sound(201) == 77, "la animacion del jugador 2 suena con su arma y la del 1 con la suya")
    seq.pre({ 0, 202 })
    S.thread = 2
    local other = ask.post(77)
    S.thread = 1
    check(other == 77 and sound(201) == 77 and ask.post(77) == 77, "otro hilo no se mezcla y no queda pegado")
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
    for _ = 1, 70 do                            -- una animacion que prohibe atacar durante 6 cuadros despues de cada tiro
        if wait > 0 then wait = wait - 1 bits.no = bits.no | 4 end
        insist()
        if ord.pre == 4 then shots = shots + 1 wait = 6 end
    end
    check(shots == 10 and ord.pet == 16, "respeta la cadencia que marca la animacion: " .. shots .. " tiros en 70 cuadros")
    C.act = 0
    insist()
    check(ord.pre == 0, "al soltar R2 deja de atacar")
end
os.exit(bad == 0 and 0 or 1)
