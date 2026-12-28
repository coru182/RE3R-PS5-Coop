-- Correccion de la punteria y fuego automatico de ingame/coop3.lua contra un personaje de mentira.
-- Uso: lua tests/test_aim3.lua ingame/coop3.lua
local src = io.open(arg[1]):read("a")
local function cut(from, to) local a = assert(src:find(from, 1, true), from) return src:sub(a, assert(src:find(to, a, true), to) - 1) end
local CODE = "local C, gun, B, target, log, sin, cos, abs, sqrt, max, min, pi = ...\n" .. cut("local fix = { by", "sdk.hook(") .. cut("local RIFLE = 2", "local jack\n") .. "\nreturn correct, trigger, fix"
local bad = 0
local function check(ok, what) if not ok then bad = bad + 1 end print((ok and "OK  " or "MAL ") .. what) end
local function world(w)
    local C, gun = { n = 0, off_yaw = 0, off_pitch = 0, yaw = 1, pitch = 0.1 }, { ok = true, ty = 21, cat = w.cat or 2, shots = 0, h = 0 }
    local B, pi = { L2 = 1, R2 = 2 }, math.pi
    local lines, shoot = {}, nil
    local yaw, pitch = 1, 0
    local eq = { call = function(_, m) if m == "requestFire" and w.asks then shoot = true end return true end }
    C.p2 = { call = function(_, m) if m == "get_Equipment" then return eq end return false end }
    local joint = { call = function(_, m)
        if m == "get_Position" then return { x = 0, y = 1.4, z = 0 } end
        return { x = math.sin(yaw) * math.cos(pitch), y = math.sin(pitch), z = math.cos(yaw) * math.cos(pitch) }
    end }
    gun.arm = { call = function() return joint end }
    local function target() local v = C.view2 return { x = v.x + v.fx * 25 }, 25 end
    local correct, trigger, fix = load(CODE, "aim")(C, gun, B, target, { info = function(s) lines[#lines + 1] = s end }, math.sin, math.cos, math.abs, math.sqrt, math.max, math.min, pi)
    local tick, was = 99, 0
    local function step(b)
        C.n = C.n + 1
        C.hold = b & 1 ~= 0
        gun.h = C.hold and gun.h + 1 or 0
        C.view2 = { x = 0.4, y = 1.5, z = -1, fx = math.sin(C.yaw) * math.cos(C.pitch), fy = math.sin(C.pitch), fz = math.cos(C.yaw) * math.cos(C.pitch) }
        C.act = b & 2 ~= 0 and 4 or 0
        correct(true)
        trigger(b)
        yaw = yaw + (C.yaw + C.off_yaw + w.yaw - yaw) * 0.15
        pitch = pitch + ((w.deaf and 0 or C.pitch + C.off_pitch) + w.pitch - pitch) * 0.15
        tick = tick + 1
        local edge = C.act == 4 and was ~= 4
        if edge and tick > 6 or w.loop and C.auto and C.act == 4 and tick >= (w.every or 7) then shoot = true end
        was = C.act
        if shoot then shoot = nil tick = 0 gun.shots, gun.last = gun.shots + 1, C.n end
    end
    local function err()
        local v = C.view2
        local a = math.atan(v.x + v.fx * 25, v.z + v.fz * 25) - yaw
        return math.abs((a + pi) % (2 * pi) - pi) * 180 / pi, math.abs(math.atan(v.y + v.fy * 25 - 1.4, 25) - pitch) * 180 / pi
    end
    return step, err, C, gun, table.concat, lines, fix
end
do
    local step, err, C = world({ yaw = -0.25, pitch = -0.12 })
    for _ = 1, 40 do step(1) end
    local a0 = err()
    local worst = 0
    for i = 1, 260 do step(1) if i > 160 then worst = math.max(worst, (err())) end end
    local a, b = err()
    check(a0 > 9 and a < 1.5 and b < 1.5 and worst < 2, string.format("corrige: de %.1f a %.1f grados al costado, %.1f en altura", a0, a, b))
    C.yaw = -3
    for _ = 1, 200 do step(1) end
    check(err() < 2, "sigue bien al girar la camara")
end
do
    local step, _, C, _, cat, lines = world({ yaw = 0.2, pitch = -0.3, deaf = true })
    for _ = 1, 600 do step(1) end
    check(C.off_pitch == 0 and cat(lines, "\n"):find("altura no sirve") and math.abs(C.off_yaw) > 0.1, "abandona la correccion que no hace nada")
end
for _, c in ipairs({ { "la animacion", { loop = true } }, { "pedido al arma", { asks = true } }, { "orden repetida", {} } }) do
    c[2].yaw, c[2].pitch = 0, 0
    local step, _, _, gun, cat, lines = world(c[2])
    for _ = 1, 30 do step(1) end
    for _ = 1, 180 do step(3) end
    local first = gun.shots
    for _ = 1, 20 do step(1) end
    local held = gun.shots
    for _ = 1, 120 do step(3) end
    check(held == first and gun.shots - held >= 12 and cat(lines, "\n"):find("anda con " .. c[1]), string.format("automatico con %s: %d tiros en 2 s", c[1], gun.shots - held))
end
do
    local step, _, _, gun = world({ yaw = 0, pitch = 0, loop = true, every = 1 })
    for _ = 1, 30 do step(1) end
    for _ = 1, 120 do step(3) end
    check(gun.shots >= 20 and gun.shots <= 25, "la cadencia no pasa de un tiro cada 5 cuadros: " .. gun.shots .. " en 2 s")
end
do
    local step, _, C, gun = world({ yaw = 0, pitch = 0, cat = 0, loop = true, asks = true })
    for _ = 1, 30 do step(1) end
    for _ = 1, 120 do step(3) end
    check(gun.shots == 1 and not C.auto, "la pistola sigue tirando de a uno")
end
os.exit(bad == 0 and 0 or 1)
