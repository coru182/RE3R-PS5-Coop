-- El jugador 2 como un personaje de los que se manejan, en lugar de un acompanante: el Carlos de su parte de la historia, con
-- todos sus movimientos. Esquiva, camina de costado, apunta, recarga y siente su retroceso. El juego supone que hay uno solo:
-- lo que corre para el jugador 2 ve su propio control, su camara y sus cosas (ver ctx.c), y lo que le pediria a la camara, a la
-- pantalla o al control del jugador 1 va a los suyos o no llega.
function __jugador(C, H)
    local X, N = __ctx, "offline."
    local floor, max, min, abs, sin, cos, sqrt, pi = math.floor, math.max, math.min, math.abs, math.sin, math.cos, math.sqrt, math.pi
    local try, comp, addr, single, each, alive, obj, B, WT = H.try, H.comp, H.addr, H.single, H.each, H.alive, H.obj, H.B, H.WT
    local PLAYER = N .. "survivor.player.PlayerCondition"
    local MOST = 3                                  -- fallas seguidas antes de dejarlo
    local R = { logs = 0, fails = 0, keep = {} }
    C.R = R
    local function told(s) if R.logs < 300 then R.logs = R.logs + 1 log.info("[jugable] " .. s) end end
    local function note(s, n) C.note = { s = s, t = C.n + (n or 150) } end
    local function q(a) return a ~= 0 and X.get(a, "q") or 0 end
    local function s(n) return addr(sdk.get_managed_singleton(n)) end
    local function def(n) return sdk.find_type_definition(N .. n) end
    local function place(c) return c:call("get_GameObject"):call("get_Transform"):call("get_Position") end

    ------------------------------------------------ lo que se cambia mientras corre el jugador 2
    -- Cada zona es un pedazo de memoria del juego con una copia para el jugador 2. Las direcciones son las de esta version.
    local Z = {}
    local function roots()
        local r = { is = s(N .. "InputSystem"), sm = s(N .. "SurvivorManager"), pm = s(N .. "PlayerManager"), cs = s(N .. "camera.CameraSystem"),
            im = s(N .. "gamemastering.InventoryManager"), em = s(N .. "EquipmentManager"), at = s("hikako.AdaptiveTriggerManager") }
        for _, k in ipairs({ "is", "sm", "pm", "cs", "im", "em" }) do if r[k] == 0 then return nil, "falta " .. k end end
        r.units, r.mcc = q(q(r.is + 0xB0) + 0x10), q(r.cs + 0xF0)
        if r.units == 0 or r.mcc == 0 then return nil, "falta la camara o el control" end
        r.key = table.concat({ r.is, r.sm, r.pm, r.cs, r.im, r.em, r.at, r.units, r.mcc }, " ")
        return r
    end
    local function give(at, o)                      -- anota un objeto como lo haria el juego, que al pisarlo suelta uno
        local a = o and addr(o) or 0
        if q(at) == a then return end
        if o then o:add_ref() end
        X.set(at, "q", a)
    end
    local function like(o)                          -- una lista propia y vacia, del mismo tipo que la del juego
        if not obj(o) then return end
        local n = sdk.create_instance(o:get_type_definition():get_full_name())
        if not n then return end
        n = n:add_ref()
        n:call(".ctor()")
        return n
    end
    local function make(n)                          -- una pieza propia, del tipo que usa el juego
        local o = sdk.create_instance(N .. n)
        if not o then return end
        o = o:add_ref()
        o:call(".ctor()")
        return o
    end
    local function lend(at, o)                      -- el jugador 2 ve su pieza; si no tiene, la del juego con una anotacion mas
        if o then return give(at, o) end
        local a = q(at)
        if a ~= 0 then sdk.to_managed_object(a):add_ref() end
    end
    -- La ficha de la camara (CameraStatus) la crea de nuevo el juego en cada cuadro y suelta la anterior. Por eso aca nunca se
    -- cambia lo de adentro de una pieza de esas: se cambia a que pieza se apunta, y la del jugador 2 es propia y no se va nunca.
    local function build(r)                         -- arma las zonas; si el juego mueve algo de lugar se arman de nuevo
        X.clear(false)
        Z = { r = r }
        Z.kind, Z.unit, Z.player, Z.pm = X.range(r.is + 0xD0, 8), X.range(r.units + 0x28, 8), X.range(r.sm + 0x50, 8), X.range(r.pm + 0x50, 0x30)
        Z.head, Z.mcc, Z.st, Z.far = X.range(r.cs + 0xE8, 8), X.range(r.mcc + 0x60, 0x58), X.range(r.mcc + 0x58, 8), X.range(r.cs + 0xB8, 8)
        Z.im, Z.em = X.range(r.im + 0x50, 0x10), X.range(r.em + 0x60, 8)
        Z.at = r.at ~= 0 and X.range(r.at + 0x50, 8) or nil
        if not R.mine then
            local pm = single("PlayerManager")
            R.mine = { players = like(pm:get_field("PlayerList")), used = like(pm:call("get_UseWeapons")), bags = like(single("gamemastering.InventoryManager"):call("get_Inventories")),
                arms = like(single("EquipmentManager"):call("get_Equipments")), status = make("camera.CameraStatus"), far = make("DampingFloat") }
            told(string.format("listas propias: jugadores %s, usadas %s, inventarios %s, equipos %s; camara propia %s, distancia propia %s", tostring(R.mine.players ~= nil), tostring(R.mine.used ~= nil), tostring(R.mine.bags ~= nil), tostring(R.mine.arms ~= nil),
                tostring(R.mine.status ~= nil), tostring(R.mine.far ~= nil)))
        end
        local m = R.mine
        lend(Z.pm, m.players)
        X.set(Z.pm + 0x8, "q", 0, 0, 0)             -- su centro del cuerpo, y las cuentas de la partida
        lend(Z.pm + 0x20, m.used)
        X.set(Z.pm + 0x28, "q", 0)                  -- nada de lo suyo va a la partida guardada del jugador 1
        X.set(Z.im, "q", 0)
        lend(Z.im + 0x8, m.bags)
        lend(Z.em, m.arms)
        X.set(Z.player, "q", 0)
        lend(Z.head)
        lend(Z.st, m.status)
        lend(Z.far, m.far)
        if Z.at then lend(Z.at) end
        told("zonas armadas: " .. tostring(select(4, X.stats())))
    end
    local function unit(k) return single("InputSystem"):call("getInputUnit", k) end
    local function plug()                           -- el control 2 va enchufado en el segundo lugar del juego
        local u = unit(2)
        if not u then return end
        R.unit = addr(u)
        -- Los dos lugares miran la misma lista de botones prohibidos. Con el menu abierto se le prohiben todos al jugador 1: el
        -- 2 mira una propia, con lo que prohibe el juego.
        try("botones prohibidos", function()
            local p = obj(u:call("get_Param"))
            if not p then return end
            R.mask = R.mask or make("InputSystem.ButtonMaskBit")
            if not R.mask then return end
            R.mask:set_field("Bits", C.mask or 0)
            if addr(obj(p:call("get_Inhibit"))) ~= addr(R.mask) then p:call("set_Inhibit", R.mask) R.param = p:add_ref() end
        end)
        if not C.pad or addr(obj(u:call("get_Device"))) == C.pad_addr then return end
        C.pass_pad = true
        local ok, e = pcall(u.call, u, "changeDevice", C.pad)
        C.pass_pad = nil
        R.plugs = (R.plugs or 0) + 1
        if R.plugs > 6 then return end
        local keys = obj(u:call("get_KeyAssignDictionary"))
        told(string.format("control 2 en el segundo lugar: %s, botones asignados %s", ok and tostring(addr(obj(u:call("get_Device"))) == C.pad_addr) or tostring(e), tostring(keys and keys:call("get_Count"))))
    end
    local function view()                           -- la camara del jugador 2, escrita como la del juego
        local v, r, f = C.view2, Z.r, X.set
        local mine, real = R.mine and R.mine.status, r and q(r.mcc + 0x58) or 0     -- la del juego cambia siempre: se busca cada vez
        if not v or not mine or real == 0 then return end
        local st = addr(mine) + 0x10
        X.fresh(Z.mcc)
        local k = C.sign or -1
        local a, b = math.atan(v.fx * k, v.fz * k), -math.asin(max(-1, min(1, v.fy * k)))
        local ca, sa, cb, sb = cos(a), sin(a), cos(b), sin(b)
        local ha, hb = a / 2, b / 2
        local qx, qy, qz, qw = cos(ha) * sin(hb), sin(ha) * cos(hb), -sin(ha) * sin(hb), cos(ha) * cos(hb)
        local x1, x2, x3, y1, y2, y3, z1, z2, z3 = ca, 0.0, -sa, sa * sb, cb, ca * sb, sa * cb, -sb, ca * cb
        local fov1 = X.get(real + 0x60, "f")
        local fov = C.fov2 or fov1
        f(Z.mcc, "f", v.x, v.y, v.z) f(Z.mcc + 0x10, "f", qx, qy, qz, qw)
        f(Z.mcc + 0x20, "f", v.x, v.y, v.z) f(Z.mcc + 0x30, "f", v.x, v.y, v.z)
        f(Z.mcc + 0x40, "f", qx, qy, qz, qw) f(Z.mcc + 0x54, "f", fov)
        f(st, "f", v.x, v.y, v.z) f(st + 0x10, "f", qx, qy, qz, qw)
        f(st + 0x20, "f", 0, 0, 0) f(st + 0x30, "f", 0, 0, 0, 1)
        f(st + 0x40, "f", b, a, 0) f(st + 0x50, "f", fov, fov, X.get(real + 0x68, "f"), X.get(real + 0x6C, "f"))
        f(st + 0x190, "f", X.get(real + 0x1A0, "f"))
        f(st + 0x60, "f", x1, x2, x3) f(st + 0x70, "f", y1, y2, y3) f(st + 0x80, "f", z1, z2, z3)
        f(st + 0x90, "f", x1, x2, x3, 0, y1, y2, y3, 0, z1, z2, z3, 0, v.x, v.y, v.z, 1)
        local V = { x1, y1, z1, 0, x2, y2, z2, 0, x3, y3, z3, 0, -(v.x * x1 + v.y * x2 + v.z * x3), -(v.x * y1 + v.y * y2 + v.z * y3), -(v.x * z1 + v.y * z2 + v.z * z3), 1 }
        f(st + 0xD0, "f", table.unpack(V))
        local P, W = {}, {}
        for i = 0, 15 do P[i + 1] = X.get(real + 0x120 + 4 * i, "f") end
        local z = math.tan(fov1 * pi / 360) / math.tan(fov * pi / 360)
        P[1], P[6] = P[1] * z, P[6] * z
        f(st + 0x110, "f", table.unpack(P))
        for i = 0, 3 do for j = 0, 3 do
            local w = 0
            for n = 0, 3 do w = w + V[i * 4 + n + 1] * P[n * 4 + j + 1] end
            W[i * 4 + j + 1] = w
        end end
        f(st + 0x150, "f", table.unpack(W))
        if R.mine.far then
            local d, at = H.free_part(v.x, v.y, v.z, v.fx * 25, v.fy * 25, v.fz * 25) * 25, addr(R.mine.far)
            f(at + 0x10, "f", d, d) f(at + 0x34, "f", d)
        end
    end
    local function same_view()                      -- para el informe: las mismas cuentas, hechas para la camara del jugador 1
        local st = q(Z.r.mcc + 0x58)
        if st == 0 then return end
        local function g(at, n) local o = {} for i = 1, n do o[i] = X.get(st + at + 4 * (i - 1), "f") end return o end
        local e, z, w, rot, pos = g(0x50, 3), g(0x90, 3), g(0xA0, 16), g(0x20, 4), g(0x10, 3)
        local a, b = math.atan(z[1], z[3]), -math.asin(max(-1, min(1, z[2])))
        local V, P, W, worst = g(0xE0, 16), g(0x120, 16), g(0x160, 16), 0
        for i = 0, 3 do for j = 0, 3 do
            local v = 0
            for n = 0, 3 do v = v + V[i * 4 + n + 1] * P[n * 4 + j + 1] end
            worst = max(worst, abs(v - W[i * 4 + j + 1]) / (1 + abs(v)))
        end end
        told(string.format("camara 1: giro %.3f y calculado %.3f, altura %.3f y calculada %.3f, fila Z %.2f/%.2f, lugar %.2f/%.2f, cuaternion %.3f/%.3f, vista por proyeccion difiere %.4f, fov %.1f y base %.1f", e[2], a, e[1], b, w[9], z[1], w[13], pos[1],
            rot[2], sin(a / 2) * cos(b / 2), worst, X.get(st + 0x60, "f"), X.get(st + 0x64, "f")))
    end
    local function own()                            -- cada cuadro: de quien es cada cosa
        local r = Z.r
        local kind = (C.menu or C.off2 or C.down or R.busy or not C.p1 or not C.pad) and 4 or 2      -- el cuarto lugar no tiene ningun control
        X.set(Z.kind, "i", kind)
        X.set(Z.unit, "q", q(r.units + 0x20 + 8 * kind))
        give(Z.player, R.cond)
        if R.bag then give(Z.im, R.bag) end
        if R.head then give(Z.head, R.head) end
        if R.centre then give(Z.pm + 0x8, R.centre) end
        if Z.at and C.pad then give(Z.at, C.pad) end
        local m = R.mine                            -- si algo suyo creo otra ficha de camara, vuelve a la propia
        if m.status and q(Z.st) ~= addr(m.status) then
            give(Z.st, m.status)
            R.taken = (R.taken or 0) + 1
            if R.taken <= 3 then told("el juego le cambio la ficha de camara al jugador 2: vuelve a la suya") end
        end
        if m.far then give(Z.far, m.far) end
        view()
    end

    ------------------------------------------------ lo que el jugador 2 le pide al resto del juego
    -- Donde entra el contexto, y que argumento es el objeto: 0 y 1, funciones del motor; 2, metodos del juego.
    local POINTS = { { 0x22CF520, 0 }, { 0x24FEB80, 1 }, { 0x24FEB00, 1 }, { 0x24FEC50, 1 }, { 0x24FE920, 1 } }
    local ITS = { { "survivor.player.PlayerCondition", "onHitDamage onHitEmergencyDodge" }, { "survivor.Equipment", "onHitMeleeAttack" } }
    -- Lo que mueve la camara, la pantalla o el control del jugador 1 no llega cuando lo pide el jugador 2.
    local QUIET = {
        { "camera.CameraSystem", "switchPlayerCamera switchPlayerSightCamera syncPlayerAngle StartDodgeForceTwirler EndDodgeForceTwirler setOverwriteParam clearOverwriteParam clearOverwriteGimmickParam switchGimmickTwirlerCamera endGimmickTwirlerCamera"
            .. " requestStopGimmickCamera requestStopGimmickSyncPlayerCamera setGimmickTwirlerLimmit exitAllCameraShake applyCameraShakeOffset applyLooseShakeParam playActionCamera stopActionCamera" },
        { "camera.PlayerCameraController", "StartDodgeForceTwirler EndDodgeForceTwirler syncPlayerAngle changeOverwriteParam" },
        { "camera.MainCameraController", "exitCameraShake" },
        { "camera.TwirlerCameraControllerRoot", "setPitch setYaw setPitchRange setYawRange resetPitchRange resetYawRange" },
        { "VibrationManager", "requestAdd requestUpdate requestStop requestTriggerHDVibration" },
        { "gui.GUIMaster", "drawReticle drawUseItemInfo openTutorial" },
        { "gamemastering.MainFlowManager", "goGameOver goGameOverSimple goGameOverWhite" },
        { "EnemyManager", "areachangePlayer movePlayerSafeRoom" },
        { "escape.EsPlayerMoveSystem", "UpdateChangeFPSMode" },
    }
    local SKIP = sdk.PreHookResult.SKIP_ORIGINAL
    local function mute() if X.inside() then R.muted = (R.muted or 0) + 1 return SKIP end end
    local function methods(class, names, f)         -- todas las versiones de esos metodos
        local want, td = {}, def(class)
        for n in names:gmatch("%S+") do want[n] = true end
        for _, m in ipairs(td and td:get_methods() or {}) do
            local n = m:get_name()
            if want[n] ~= nil then want[n] = false f(m) end
        end
        for n, left in pairs(want) do if left then told("no existe " .. class .. "." .. n) end end
    end
    local function unit_mine(args) return R.unit ~= nil and sdk.to_int64(args[2]) == R.unit end
    -- Del control 2, lo que abre el inventario, la pausa o el mapa y los accesos rapidos los atiende el inventario del mod.
    local BITS, WALK = ~(1 << 17 | 1 << 18 | 1 << 19 | 1 << 20 | 0xF << 34), 0x1F      -- WALK: las palancas, caminar y trotar
    local function install()
        if R.points then return end
        R.points = {}
        -- primero los de siempre y despues el contexto: si coinciden en una funcion, la misma entrada hace las dos cosas
        for _, g in ipairs(QUIET) do methods(g[1], g[2], function(m) sdk.hook(m, mute, nil) end) end
        methods("survivor.player.PlayerCondition", "onHitDamage", function(m) sdk.hook(m, H.hit, nil) end)
        methods("camera.CameraSystem", "entryCameraRecoil", function(m)
            sdk.hook(m, function(args)
                if not X.inside() then return end
                try("retroceso", C.jump_start, obj(sdk.to_managed_object(args[3])))
                return SKIP
            end, nil)
        end)
        methods("camera.CameraSystem", "entryCameraShake", function(m)
            sdk.hook(m, function(args)
                if not X.inside() then return end
                try("temblor", C.shake_start, obj(sdk.to_managed_object(args[3])))
                return SKIP
            end, nil)
        end)
        methods("camera.TwirlerCameraControllerRoot", "setForceTwirler", function(m)
            sdk.hook(m, function(args)              -- la media vuelta: gira su camara y no la del jugador 1
                if not X.inside() then return end
                local p = sdk.to_int64(args[3])
                if p ~= 0 then
                    R.twirl = { t = 0, n = max(1, floor(max(0.05, min(1.5, X.get(p + 0x10, "f"))) * 60)), yaw = X.get(p + 0x14, "f") }
                    R.twirls = (R.twirls or 0) + 1
                    if R.twirls <= 6 then told(string.format("media vuelta: camara a %.2f en %d cuadros, estaba en %.2f", R.twirl.yaw, R.twirl.n, C.yaw or 0)) end
                end
                return SKIP
            end, nil)
        end)
        for _, m in ipairs(sdk.find_type_definition("hikako.AdaptiveTriggerManager"):get_methods()) do      -- los gatillos, si se dejaron prendidos en el menu
            if m:get_name():find("^setAdaptiveTrigger") then sdk.hook(m, function() if X.inside() and C.set and C.set.triggers == false then return SKIP end end, nil) end
        end
        methods("InputUnit", "updateLightBarColor", function(m) sdk.hook(m, function(args) if unit_mine(args) then return SKIP end end, nil) end)
        methods("InputUnit", "update", function(m)
            sdk.hook(m, function(args) thread.get_hook_storage().mine = unit_mine(args) end, function(ret)
                if not thread.get_hook_storage().mine then return ret end
                local k, keep = q(R.unit + 0x70), C.bag and C.bag.open and WALK or BITS      -- con el inventario abierto solo camina
                if k ~= 0 then for i = 0x10, 0x20, 8 do X.set(k + i, "q", q(k + i) & keep) end end
                R.read = (R.read or 0) + 1
                return ret
            end)
        end)
        for _, p in ipairs(POINTS) do R.points[#R.points + 1] = X.hook(p[1], p[2]) or -1 end
        for _, g in ipairs(ITS) do methods(g[1], g[2], function(m) R.points[#R.points + 1] = X.hook(m:get_function(), 2) or -1 end) end
        told("enganches pedidos: " .. #R.points)
    end
    local function installed()
        local ok, bad = true, 0
        for i, k in ipairs(R.points) do
            if k < 0 or X.state(k) ~= 2 then bad = bad + 1 if i <= #POINTS then ok = false end end
        end
        return ok, bad
    end
    -- Con varios hilos, algo del jugador 1 podria correr justo mientras se ven las cosas del 2: mientras exista van de a uno.
    local THREADS = { { "via.BehaviorManager", "ParallelExecute" }, { "via.behaviortree.BehaviorTreeManager", "MultiThreadUpdate" }, { "via.behaviortree.BehaviorTreeManager", "MultiThreadAppendedUpdate" } }
    local function single_file(on)
        R.was = R.was or {}
        for i, t in ipairs(THREADS) do
            local td = sdk.find_type_definition(t[1])
            if on then
                local now = td:get_method("get_" .. t[2]):call(nil) == true
                if R.was[i] == nil then R.was[i] = now told(t[2] .. ": " .. tostring(now)) end
                if now then td:get_method("set_" .. t[2]):call(nil, false) end
            elseif R.was[i] ~= nil then
                td:get_method("set_" .. t[2]):call(nil, R.was[i])
                R.was[i] = nil
            end
        end
    end

    ------------------------------------------------ de quien es cada objeto
    local function family(tr, set, n)               -- un objeto y todo lo que cuelga de el
        if not tr or n[1] > 300 then return end
        n[1] = n[1] + 1
        local go = tr:call("get_GameObject")
        if go then set[addr(go)] = true end
        local c = obj(tr:call("get_Child"))
        while c do family(c, set, n) c = obj(c:call("get_Next")) end
    end
    local function owners()                         -- el personaje, lo que lleva puesto y sus armas, que llegan mas tarde
        if not R.go then return end
        local set, n = {}, { 0 }
        family(R.go:call("get_Transform"), set, n)
        local eq = R.cond and obj(R.cond:call("get_Equipment"))
        each(eq and obj(eq:call("get_Arms")), function(a)
            local go = a:call("get_GameObject")
            if go then family(go:call("get_Transform"), set, n) end
        end)
        if R.lent then set[R.lent] = true end
        local had, count, new = R.set or {}, 0, 0
        for a in pairs(set) do count = count + 1 if not had[a] then new = new + 1 X.owner(a, true) end end
        for a in pairs(had) do if not set[a] then X.owner(a, false) end end
        R.set = set
        if new > 0 then told(string.format("objetos del jugador 2: %d, %d nuevos", count, new)) end
    end
    function R.lend(go)                             -- mientras lo usa, el mecanismo tambien es suyo; sin nada, deja de serlo
        if R.lent then X.owner(R.lent, false) if R.set then R.set[R.lent] = nil end end
        R.lent = go and addr(go) or nil
        if R.lent then X.owner(R.lent, true) if R.set then R.set[R.lent] = true end end
    end
    function R.as(f, ...) return X.run(f, ...) end  -- hacer algo como si lo pidiera el jugador 2

    ------------------------------------------------ armas y balas
    -- El inventario del mod sigue siendo el que se ve. Las armas y las balas pasan al del personaje, que es el que mira el
    -- juego para apuntar, tirar y recargar, y lo que se gasta en uno se anota en el otro.
    local GUN = "setSlot(System.Int32, offline.EquipmentDefine.WeaponType, offline.EquipmentDefine.WeaponParts, offline.gamemastering.Item.ID, System.Int32, offline.gamemastering.InventoryManager.ItemExData)"
    local ITEM = "setSlot(System.Int32, offline.gamemastering.Item.ID, System.Int32, offline.gamemastering.InventoryManager.PrimitiveItem, offline.gamemastering.InventoryManager.ItemExData)"
    local SIZE, SLOT = 20, "getSlot(System.Int32)"
    local arms = { guns = {}, ammo = {} }
    local function extra() local o = sdk.create_instance(N .. "gamemastering.InventoryManager.ItemExData"):add_ref() o:call(".ctor()") return o end
    local function slot(i) local o = R.bag:call(SLOT, i) return o and o:call("get_IsBlank") ~= true and o or nil end
    local function stock()                          -- una sola vez por personaje
        local bag, gun = C.bag, H.gun()
        arms = { guns = {}, ammo = {} }
        gun.list = gun.list or H.arsenal()
        if #gun.list == 0 then gun.list = { { w = 21 }, { w = 4 } } end
        R.bag:call("set_CurrentSlotSize", SIZE)
        for i = 0, SIZE - 1 do if slot(i) then R.bag:call("removeSlot(System.Int32)", i) end end
        local at, ids, said = 0, {}, {}
        for i, a in ipairs(gun.list) do
            if at + 2 > SIZE - 4 then break end     -- cada arma va en dos lugares, y quedan cuatro para las balas
            bag.meet(a.w)
            local ks = bag.kinds_of(a.w)
            local ok = R.bag:call(GUN, at, a.w, 0, ks[1] or 0, floor(bag.mag[a.w]), extra())
            arms.guns[#arms.guns + 1] = { i = i, at = at, ty = a.w }
            for _, k in ipairs(ks) do if k > 0 and not ids[k] then ids[k] = true ids[#ids + 1] = k end end
            said[#said + 1] = a.w .. " " .. tostring(ok)
            at = at + 2
        end
        for _, id in ipairs(ids) do if at < SIZE then arms.ammo[#arms.ammo + 1] = { id = id, at = at } at = at + 1 end end
        told("armas en su inventario: " .. table.concat(said, ", ") .. "; balas: " .. table.concat(ids, " "))
    end
    local function balance()                        -- los dos inventarios quedan iguales; corre como el jugador 2
        local bag = C.bag
        for _, g in ipairs(arms.guns) do
            local o = slot(g.at)
            if o then
                local now = o:call("get_Number")
                if g.n and bag.mag[g.ty] ~= g.n then                -- lo cambio el inventario del mod
                    local d = floor(bag.mag[g.ty]) - now
                    if d > 0 then o:call("add", d) elseif d < 0 then o:call("reduce", -d) end
                    now = o:call("get_Number")
                end
                g.n = max(0, now)
                bag.mag[g.ty] = g.n
            end
        end
        for _, a in ipairs(arms.ammo) do
            local o = slot(a.at)
            local now = o and o:call("get_ItemID") == a.id and o:call("get_Number") or 0
            if a.n and now < a.n then bag.left[a.id] = max(0, floor(bag.left[a.id] or 0) - (a.n - now)) end
            local want = floor(min(bag.left[a.id] or 0, a.most or 20))
            if want ~= now then
                if o and want > now then o:call("add", want - now) elseif o and want > 0 then o:call("reduce", now - want)
                elseif want > 0 then R.bag:call(ITEM, a.at, a.id, want, nil, extra()) end
                o = slot(a.at)
                now = o and o:call("get_Number") or 0
            end
            if o and not a.most then a.most = max(1, o:call("get_MaxNumber") or 20) told(string.format("balas %d: hasta %s por lugar, le quedan %s", a.id, tostring(a.most), tostring(bag.left[a.id]))) end
            a.n = now
        end
    end
    function R.pick(i)                              -- desde el inventario o la cruceta
        for _, g in ipairs(arms.guns) do
            if g.i == i then
                local ok = X.run(function() return R.bag:call("equipSlot(System.Int32)", g.at) end)
                R.asked, R.picks = g.i, (R.picks or 0) + 1
                if R.picks <= 20 then told(string.format("pide el arma %d: %s", g.ty, tostring(ok))) end
                return
            end
        end
        note(C.T("IT CANNOT CARRY THAT ONE", "ESA NO LA PUEDE LLEVAR"), 90)
    end
    local function hands()                          -- lo que tiene en la mano, para el resto del mod
        local gun, eq = H.gun(), obj(R.cond:call("get_Equipment"))
        local ty = R.cond:call("get_EquipWeaponType") or 0
        local a = eq and ty > 0 and obj(eq:call("get_EquipWeapon")) or nil
        if not a then
            gun.ok = false
            R.empty = (R.empty or 0) + 1            -- las armas tardan en llegar: se la vuelve a pedir
            if R.empty % 60 == 0 and R.empty <= 600 and R.asked then R.pick(R.asked) end
            return
        end
        R.empty = 0
        if gun.ty == ty and gun.arm_addr == addr(a) then gun.ok = true return end
        gun.ty, gun.arm, gun.arm_addr, gun.ok = ty, a:add_ref(), addr(a), true
        gun.cat = WT:get_method("getCategory"):call(nil, ty)
        for i, w in ipairs(gun.list or {}) do if w.w == ty then gun.k = i end end
        R.guns = (R.guns or 0) + 1
        if R.guns <= 20 then told(string.format("tiene el arma %d en la mano, movimientos %s", ty, H.moves())) end
    end

    ------------------------------------------------ traerlo
    local function candidates()                     -- de donde puede salir, del mejor al peor
        local mine, list, same = C.p1:call("get_SurvivorType"), {}, nil
        local want = mine == 0 and 2 or 0
        each(single("SurvivorManager"):call("get_PrefabInfoList"), function(i)
            local role, ty, pf = i:call("get_RoleType"), i:call("get_SurvivorType"), obj(i:call("get_Prefab"))
            local path = pf and tostring(pf:call("get_Path")) or ""
            told(string.format("prefab: rol %s, personaje %s, estado %s, %s", tostring(role), tostring(ty), tostring(i:call("get_Status")), path))
            if role ~= 1 or not pf then return end
            local e = { info = i:add_ref(), ty = ty, path = path, how = "de la lista del juego" }
            if ty == mine then same = same or e else list[#list + 1] = e end
        end)
        table.sort(list, function(a, b) return (a.ty == want and -1 or a.ty) < (b.ty == want and -1 or b.ty) end)
        if same and not (list[1] and list[1].ty == want) then
            local p = same.path:gsub(string.format("%04d", H.codes[mine] or 0), string.format("%04d", H.codes[want] or 0))
            if p ~= same.path then table.insert(list, 1, { ty = want, path = p, how = "por su archivo" }) end
        end
        if same then same.how = "igual al del jugador 1" list[#list + 1] = same end
        return list
    end
    local function show(c, on)
        if not c then return end
        local eq = obj(c:call("get_Equipment"))
        local a = eq and obj(eq:call("get_EquipWeapon"))
        c:call("get_GameObject"):call("set_DrawSelf", on)
        local g = a and a:call("get_GameObject")
        if g then g:call("set_DrawSelf", on) end
    end
    local function bench(on)                        -- el acompanante espera escondido abajo del piso
        local npc = R.npc
        if not npc or not alive(npc) then R.npc = nil return end
        local go = npc:call("get_GameObject")
        if on then
            local p = place(npc)
            show(npc, false)
            npc:call("setPosition", Vector3f.new(p.x, p.y - 30, p.z))
            go:call("set_UpdateSelf", false)
        else
            go:call("set_UpdateSelf", true)
            local p = R.spot
            if p then npc:call("setPosition", Vector3f.new(p.x, p.y, p.z)) end
            show(npc, true)
            R.npc = nil
        end
    end
    local function stop()                           -- nada queda cambiado
        X.on(false)
        try("zonas", X.clear, true)
        try("hilos", single_file, false)
        try("botones prohibidos", function()
            local was = R.param and obj(single("InputSystem"):get_field("Inhibit"))
            if was then R.param:call("set_Inhibit", was) end
            R.param = nil
        end)
        for _, k in ipairs({ "stage", "cond", "go", "bag", "head", "centre", "set", "lent", "unit", "twirl", "asked", "empty", "hidden", "deaf", "by_hand" }) do R[k] = nil end
        Z, C.real = {}, nil
    end
    local function leave(why)
        told("sale: " .. why)
        if C.real then
            local p = C.tr2:call("get_Position")
            R.spot = { x = p.x, y = p.y, z = p.z }
            try("enemigos", H.let_go, R.cond)
        end
        if R.go and R.go:call("get_Valid") == true then
            local dead, eq = {}, R.cond and obj(R.cond:call("get_Equipment"))
            try("armas", each, eq and obj(eq:call("get_Arms")), function(a) local g = a:call("get_GameObject") if g then dead[#dead + 1] = g:add_ref() end end)
            dead[#dead + 1] = R.go
            local kill = sdk.find_type_definition("via.GameObject"):get_method("destroy")
            for _, g in ipairs(dead) do try("quitar", function() if g:call("get_Valid") == true then kill:call(nil, g) end end) end
        end
        if C.real then
            C.forget()
            if not C.leaving then C.tr2 = C.p1 and C.p1:call("get_GameObject"):call("get_Transform"):add_ref() or nil end      -- la pantalla sigue dividida
        end
        R.stage, R.t = "irse", C.n
    end
    local function fail(why)
        R.fails = R.fails + 1
        log.info("no se pudo usar el personaje jugable: " .. why)
        note(C.T("THE PLAYABLE CHARACTER DID NOT WORK HERE", "EL PERSONAJE JUGABLE NO ANDUVO ACÁ"), 240)
        if R.fails >= MOST or not R.list or #R.list == 0 then C.who = "companion" end
        leave(why)
    end
    function R.lost()                               -- se fue con la escena
        if not R.stage then return end
        told("se fue con la escena, estaba en " .. R.stage)
        stop()
        R.npc, R.list, R.again = nil, nil, C.n + 240
    end
    local function guard()                          -- el personaje principal del juego tiene que seguir siendo el jugador 1
        if not Z.r or not C.p1 or not R.cond or q(Z.r.sm + 0x50) ~= addr(R.cond) then return end
        C.p1:add_ref()
        X.set(Z.r.sm + 0x50, "q", addr(C.p1))
        told("el juego tomaba al jugador 2 como el principal: lo devuelvo")
    end
    local function create(e)
        local sm, npc = single("SurvivorManager"), R.npc and alive(R.npc) and R.npc:call("get_GameObject") or nil
        local p, rot, tag
        if npc then
            local t = npc:call("get_Transform")
            p, rot, tag = t:call("get_Position"), t:call("get_Rotation"), npc:call("get_Tag")
        else p, rot = H.side() end
        tag = tag and tostring(tag) or "NPC"
        R.spot = { x = p.x, y = p.y, z = p.z }
        local folder, pf = sm:call("getInstantiateFolder", 1), e.info and e.info:call("get_Prefab") or e.pf
        told(string.format("pido el personaje %d, carpeta %s, etiqueta %s", e.ty, tostring(folder and folder:call("get_Path")), tag))
        X.run(function()
            local go = obj(pf:call("instantiate(via.vec3, via.Quaternion, via.Folder)", Vector3f.new(p.x, p.y, p.z), rot, folder))
            if not go then return end
            R.go = go:add_ref()
            owners()
            go:call("set_Tag", tag)
            local c = obj(comp(go, PLAYER))
            if not c then return end
            R.cond = c:add_ref()
            c:call("set_SurvivorType", e.ty)
        end)
        if not R.go then return "el juego no lo creo" end
        if not R.cond then return "no es un personaje que se maneje" end
        own()
        told(string.format("creado: %s, ya arranco %s, etiqueta %s, el principal sigue siendo el 1: %s", tostring(R.go:call("get_Name")), tostring(R.cond:call("get_isStarted")), tostring(R.go:call("get_Tag")), tostring(q(Z.r.sm + 0x50) == addr(C.p1))))
    end
    local function ready()                          -- pasa a ser el jugador 2
        local c, at = R.cond, R.npc and alive(R.npc) and place(R.npc) or R.spot
        at = { x = at.x, y = at.y, z = at.z }
        local yaw, pitch = C.yaw, C.pitch
        try("enemigos", H.let_go, R.npc)
        C.forget()
        C.real, C.p2, C.type2, C.tr2 = true, c, c:call("get_SurvivorType"), R.go:call("get_Transform"):add_ref()
        C.yaw, C.pitch = yaw, pitch
        if C.bag then C.bag.open = nil end
        H.settle()
        try("banco", bench, true)
        c:call("setPosition", Vector3f.new(at.x, at.y, at.z))
        R.head, R.bag = obj(c:call("get_HeadJoint")), obj(c:call("get_Inventory")):add_ref()
        if R.head then R.head:add_ref() end
        try("centro", function()
            local j = obj(single("PlayerManager"):call("get_CurrentPlayerCOG"))
            j = j and obj(C.tr2:call("getJointByName", j:call("get_Name")))
            R.centre = j and j:add_ref() or nil
        end)
        own()
        try("armas del jugable", function() X.run(stock) X.run(balance) end)
        if arms.guns[1] then R.pick(arms.guns[1].i) end
        local h, name = c:call("get_HitPointController"), H.names[C.type2] or "Personaje"
        told(string.format("es el jugador 2: control %s, vida %s de %s, camara %s, movimientos %s", tostring(obj(c:call("get_Controller")) ~= nil), tostring(h and h:call("get_CurrentHitPoint")), tostring(h and h:call("get_DefaultHitPoint")), tostring(C.view2 ~= nil), H.moves()))
        log.info(name .. " jugable: es el jugador 2.")
        note(C.T("PLAYABLE CHARACTER READY", "PERSONAJE JUGABLE LISTO"), 180)
        R.stage, R.t, R.fails = "listo", C.n, 0
    end
    function R.step()                               -- cada cuadro, con el jugador 1 en la partida
        if C.menu then R.t = R.t and R.t + 1 return end
        R.busy = H.busy()
        R.want = C.joined and not C.leaving and C.who == "playable" and not C.story or nil
        local st, t = R.stage, C.n - (R.t or 0)
        if not st then
            if not C.p2 then R.seen = nil return end
            R.seen = R.seen or C.n
            if not R.want or C.real or C.n < (R.again or 0) or C.n - R.seen < 60 or C.down or R.busy then return end
            R.stage, R.t = "enganches", C.n
            note(C.T("CHANGING CHARACTER...", "CAMBIANDO DE PERSONAJE..."), 600)
            told("empieza")
            install()
        elseif st == "irse" then                    -- lo que se rompe del personaje todavia corre como el jugador 2
            if t < 12 then return end
            stop()
            try("banco", bench, false)
            R.again = C.n + 60
        elseif st == "listo" then
            if not R.want then return leave("a pedido") end
            guard()
            if R.busy ~= (R.hidden == true) then R.hidden = R.busy show(R.cond, not R.busy) end      -- en una escena no hay dos Carlos
        elseif R.busy then return leave("empezo una escena")
        elseif not R.want then return leave("a pedido")
        elseif st == "enganches" then
            local ok, bad = installed()
            if ok and t >= 30 then
                told(string.format("enganches puestos a los %d cuadros, faltan %d", t, bad))
                R.npc, R.list = C.p2, R.list or candidates()
                R.stage, R.t = "elegir", C.n
            elseif t > 900 then fail("no se pudieron poner los enganches") end
        elseif st == "elegir" then
            local e = table.remove(R.list, 1)
            if not e then return fail("el juego no tiene un personaje para esto") end
            R.one = e
            told(string.format("pruebo con el personaje %d, %s: %s", e.ty, e.how, e.path))
            if e.info then e.info:call("load()")
            else
                e.pf = sdk.create_instance("via.Prefab"):add_ref()
                e.pf:call(".ctor()")
                e.pf:call("set_Path", e.path)
                if e.pf:call("get_Exist") ~= true then return told("ese archivo no existe") end
                e.pf:call("set_Standby", true)
            end
            R.stage, R.t = "cargar", C.n
        elseif st == "cargar" then
            local e = R.one
            local now = e.info and e.info:call("get_Status") or not e.info and e.pf:call("get_Ready")
            if now ~= e.s then e.s = now told("carga: " .. tostring(now) .. " a los " .. t .. " cuadros") end
            if now == 3 or now == true then
                local r, why = roots()
                if not r then return fail(why) end
                single_file(true)
                build(r)
                plug()
                X.on(true)
                own()
                same_view()
                why = create(e)
                if why then return fail(why) end
                R.stage, R.t = "arrancar", C.n
            elseif t > 1500 then told("no termino de cargar") R.stage = "elegir" end
        elseif st == "arrancar" then
            guard()
            local c = R.cond
            local ch = obj(c:call("get_CostumeChanger"))
            local on, dressed = c:call("get_isStarted") == true, ch == nil or obj(ch:call("get_Body")) ~= nil and ch:call("get_NowChanging") ~= true
            if t % 60 == 0 then told(string.format("a los %d cuadros: arranco %s, con cuerpo %s", t, tostring(on), tostring(dressed))) end
            if on and (dressed and t > 20 or t > 420) then
                if not obj(c:call("get_Inventory")) or not obj(c:call("get_Equipment")) then return fail("le falta el inventario o el equipo") end
                ready()
            elseif t > 900 then fail("no arranco") end
        end
    end
    function R.frame()                              -- cada cuadro, antes de que el juego mueva a los personajes
        if R.stage ~= "arrancar" and R.stage ~= "listo" then return end
        if R.go:call("get_Valid") ~= true then
            local was = C.real
            R.lost()
            if was then C.forget() end
            return
        end
        local r, why = roots()
        if not r then return leave(why) end
        if r.key ~= Z.r.key then told("el juego movio sus datos: armo las zonas de nuevo") build(r) end
        plug()
        if C.n % 30 == 0 or C.n - R.t < 30 then owners() end
        if C.n % 60 == 0 then single_file(true) end
        own()
        if R.by_hand then local u = unit(2) if u then u:call("update") end end
    end
    function R.after() if C.real and Z.r then view() end end     -- la camara 2 ya se movio
    function R.choose()                             -- se cambio de personaje en el menu
        R.list, R.fails, R.again = nil, 0, 0
        told("pide " .. C.who)
    end

    ------------------------------------------------ manejarlo
    local prev = 0
    local function turn(d) return (d + pi) % (2 * pi) - pi end
    function R.control()                            -- cada cuadro
        local c = C.p2
        if not c then return end                    -- se esta yendo
        local b, lx, ly, rx, ry = 0, 0, 0, 0, 0
        if C.pad and not C.menu and not C.off2 then
            b = C.pad:call("get_Button") or 0
            local l, r = C.pad:call("get_AxisL"), C.pad:call("get_AxisR")
            lx, ly, rx, ry = l.x, l.y, r.x, __session.tilt(r.y)
            if C.down then b, lx, ly = 0, 0, 0 end
        end
        local down = b & ~prev
        prev = b
        try("soltarse", C.struggle, down)
        b, down = try("inventario", C.bag_keys, b, down) or b, C.keys_down or down
        local now = os.clock()
        local dt = min(0.05, max(0.005, now - (C.t or now)))
        C.t = now
        local held = c:call("get_IsJack") == true
        C.hold, C.loading, C.jog = c:call("get_IsHold") == true, c:call("get_IsReload") == true or nil, c:call("get_IsJog") == true
        C.order = C.jog and 8 or 1
        rx, ry = abs(rx) < 0.18 and 0 or rx, abs(ry) < 0.18 and 0 or ry
        if C.yaw then
            local k = __session.turn(C.hold and 1.3 or 2.6, C.hold)
            local up, side = C.jump_step(rx ~= 0 or ry ~= 0)
            local w = R.twirl                       -- la media vuelta la pide su animacion: a donde tiene que quedar y en cuanto
            if w then
                w.from = w.from or C.yaw
                w.to = w.to or C.yaw + turn(w.yaw + ((C.sign or -1) < 0 and pi or 0) - C.yaw)
                w.t = w.t + 1
                local p = min(1, w.t / w.n)
                C.yaw = w.from + (w.to - w.from) * p * p * (3 - 2 * p)
                if p == 1 or abs(rx) > 0.5 and w.t > 6 then R.twirl = nil end
            else C.yaw = C.yaw - rx * k * dt end
            C.yaw = (C.yaw + side) % (2 * pi)
            C.pitch = max(-1.0, min(0.9, C.pitch + ry * k * 0.7 * dt + up))
        end
        lx, ly = C.stick(lx, ly)
        local m, yaw = min(1, sqrt(lx * lx + ly * ly)), C.yaw or 0
        local fx, fz = sin(yaw), cos(yaw)
        C.power, C.dir, C.tap = m, nil, down
        if m > 0 and not held then
            local dx, dz = fx * ly - fz * lx, fz * ly + fx * lx
            local l = sqrt(dx * dx + dz * dz)
            C.dir = Vector3f.new(dx / l, 0, dz / l)
        end
        try("manos", hands)
        if C.n % 3 == 0 then try("balas del jugable", X.run, balance) end
        try("objetos", C.items, down)
        try("golpes", H.wounds)
        if C.n % 10 == 0 then try("atrapado", H.grabbed) end
        try("movimientos del agarre", C.held_moves, held)
        -- para el informe: que el control le llegue, y como se mueve
        if m > 0.6 and not held and R.unit and not C.menu then
            local st = q(R.unit + 0x60)
            local got = st ~= 0 and X.get(st + 0x5C, "f") or 0
            R.deaf = got < 0.1 and (R.deaf or 0) + 1 or 0
            if R.deaf == 40 and not R.by_hand then R.by_hand = true told("el juego no lee solo el control 2, lecturas " .. tostring(R.read or 0) .. ": se lee desde aca") end
        end
        local mv = C.n % 6 == 0 and H.moves() or nil
        if mv and mv ~= R.mv and (R.mvs or 0) < 120 then R.mv, R.mvs = mv, (R.mvs or 0) + 1 told("movimientos: " .. mv) end
        if C.n % 600 == 0 then
            local e, mixed, n, zones, inside = X.stats()
            local p = C.tr2:call("get_Position")
            told(string.format("resumen: entradas %s, cruces %s, objetos %s, zonas %s, adentro %s, pedidos frenados %s, lecturas del control %s, en %.1f %.1f %.1f, apunta %s, trota %s, evento %s", tostring(e), tostring(mixed), tostring(n), tostring(zones), tostring(inside),
                tostring(R.muted or 0), tostring(R.read or 0), p.x, p.y, p.z, tostring(C.hold), tostring(C.jog), tostring(c:call("get_IsEvent"))))
        end
    end
    return R
end
