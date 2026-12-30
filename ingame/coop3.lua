-- Coop propio para RE3, escrito desde cero. Jugador 2 = un personaje acompanante del propio juego, manejado
-- con el segundo control: cada cuadro se le dictan las ordenes que normalmente decide su inteligencia.
-- Las lineas que empiezan con @ salen como aviso en la consola.
local N = "offline."
local floor, max, min, abs, sin, cos, sqrt, pi = math.floor, math.max, math.min, math.abs, math.sin, math.cos, math.sqrt, math.pi
local MOVE, JOG, IDLE, HOLD, HOLD_WALK = 4, 8, 1, 16, 64
local ATTACK, RELOAD = 4, 8
local B = { UP = 1, DOWN = 2, LEFT = 4, RIGHT = 8, TRIANGLE = 16, SQUARE = 64, R1 = 1024, L2 = 512, R2 = 2048, L3 = 4096, R3 = 8192 }
local NAMES = { [0] = "Carlos", [2] = "Jill", [4] = "Jill", [6] = "Nicholai", [7] = "Mikhail", [13] = "Tyrell", [14] = "Murphy" }
local C = { n = 0, p1 = nil, p2 = nil, pad = nil, order = IDLE, act = 0 }      -- estado
__coop = C
C.T = __session and __session.text or function(en) return en end               -- lo que leen los jugadores, en ingles y en castellano (session.lua)

---------------------------------------------------------------- utiles
local told = {}
local function try(name, f, ...)                -- un error no frena el resto; cada uno se anota hasta 3 veces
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

---------------------------------------------------------------- jugador 1 y controles
local function player1()
    local pm = single("PlayerManager")
    local c = pm and pm:call("get_CurrentPlayerCondition")
    local h = c and c:call("get_HitPointController")
    if h and h:call("get_DefaultHitPoint") > 0 and h:call("get_CurrentHitPoint") > 0 then return c end
end
local PADS = sdk.find_type_definition("via.hid.GamePad")
local function find_pad()
    local is = single("InputSystem")
    local active = is and addr(is:call("get_ActiveUserDevice")) or 0
    local devs, pick, seen, one = sdk.call_native_func(nil, PADS, "get_ConnectingDevices"), nil, {}, nil
    for i = 0, (devs and devs:call("get_Count") or 0) - 1 do
        local d = devs:call("get_Item", i)
        if d and d:call("get_DeviceKind") == 1 and d:call("get_Merged") ~= true and d:call("get_DeviceKindDetails") > 4 then
            local id = d:call("get_UniqueId")
            seen[#seen + 1] = tostring(id) .. (addr(d) == active and " (activo)" or "")
            if C.pad_id then if id == C.pad_id then pick = d end
            elseif addr(d) ~= active and active ~= 0 then pick = pick or d end
            if d ~= pick and (addr(d) == active or not one) then one = d end
        end
    end
    local s = table.concat(seen, ", ")
    if s ~= C.pads_s then C.pads_s = s log.info("controles: " .. s) end
    if pick and not C.pad_id and #seen >= 2 then
        C.pad_id = pick:call("get_UniqueId")
        log.info("control del jugador 2: " .. tostring(C.pad_id))
    end
    C.pad = C.pad_id and pick and pick:add_ref() or nil
    C.pad1 = one and one:add_ref() or nil
    C.pad_addr = C.pad and addr(C.pad) or -1
    if C.pad then try("vibracion", C.own_shake, active, devs) try("canal", C.own_wave) end
end
-- Un DualSense vibra con uno de los cuatro canales de vibracion del juego, y los dos escuchaban el primero: los tiros y las
-- recargas del jugador 1 se sentian tambien en el otro. El control del jugador 2 pasa a escuchar el ultimo, que nadie usa.
function C.own_wave()
    if not C.pad:get_type_definition():is_a("via.hid.DualSenseDevice") then return end
    local k = C.pad:call("get_VibrationWaveIndex")
    if k == 3 then return end
    C.pad:call("set_VibrationWaveIndex", 3)
    C.waves = (C.waves or 0) + 1
    if C.waves <= 4 then log.info(string.format("vibracion del control 2: escuchaba el canal %s, pasa al %s", tostring(k), tostring(C.pad:call("get_VibrationWaveIndex")))) end
end
-- La vibracion y los gatillos del juego van a un solo control, "el activo", que puede pasar a ser el del jugador 2 o el que
-- junta a todos: entonces los tiros del jugador 1 se sentian en el otro. Se dejan siempre en el del jugador 1.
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
            if C.shakes <= 6 then log.info(string.format("%s iba al control %s: lo paso al del jugador 1", n:match("[^.]+$"), addr(now) == C.pad_addr and "del jugador 2" or "de todos")) end
            m:call("set_TargetDevice", first)
        end
    end
end
-- El juego cambia solo al control que se toco ultimo: el del jugador 2 no puede quedarse con el jugador 1.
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
    sdk.hook(sdk.find_type_definition(n):get_method("onChangeActivePadHandler"), function(args)     -- (el de antes, el nuevo)
        if C.pad and sdk.to_int64(args[4]) == C.pad_addr then blocked = blocked + 1 return sdk.PreHookResult.SKIP_ORIGINAL end
    end, nil)
end

---------------------------------------------------------------- traer al personaje
local NPC = N .. "survivor.npc.NpcCondition"
local spawn = { stage = "elegir", t = 0 }
local function adopt(cond, how)
    if C.claim then C.claim(cond, how == "creado" and spawn.info ~= nil) end      -- session.lua: de quien es ese personaje
    C.p2 = cond:add_ref()
    C.type2 = cond:call("get_SurvivorType")
    C.ctrl = cond:call("get_NpcController") C.ctrl = C.ctrl and C.ctrl:add_ref()
    C.ord = cond:call("get_NpcActionOrderer") C.ord = C.ord and C.ord:add_ref()
    C.ord_addr = addr(C.ord)
    C.tr2 = cond:call("get_GameObject"):call("get_Transform"):add_ref()
    C.yaw = nil
    log.info(string.format("jugador 2 (%s): personaje %s, control %s, ordenes %s", how, tostring(C.type2), tostring(C.ctrl ~= nil), tostring(C.ord ~= nil)))
    try("inteligencia", function()
        local th = cond:call("get_Think")
        local bt = th and th:call("get_BehaviorTree")
        log.info("inteligencia: " .. tostring(th and th:get_type_definition():get_full_name()) .. ", arbol " .. tostring(bt ~= nil))
        if bt then bt:call("set_Enabled", false) end
    end)
    log.info("Aparecio " .. (NAMES[C.type2] or "el acompanante") .. ". Movelo con el segundo control.")
    spawn.stage = "listo"
end
local function nothing(why)                     -- no hay a quien traer: se avisa una vez y se sigue probando
    if not C.warned then log.info(why) end
    C.warned = true
    if C.nobody then C.nobody() end
    spawn.stage, spawn.t, spawn.tries = "nada", os.clock(), (spawn.tries or 0) + 1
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
        if not C.warned then log.info(string.format("prefab: rol %s, personaje %s, estado %s, %s", tostring(role), tostring(ty), tostring(i:call("get_Status")), tostring(pf and pf:call("get_Path")))) end
        if role == 2 and ty ~= mine then
            local r = ORDER[ty] or 50 + ty
            if not rank or r < rank then best, rank = i, r end
        end
    end)
    log.info("prefabs: " .. k)
    return best
end
local function side_of_p1()
    local t = C.p1:call("get_GameObject"):call("get_Transform")
    local p, x = t:call("get_Position"), t:call("get_AxisX")
    return Vector3f.new(p.x + x.x * 0.9, p.y, p.z + x.z * 0.9), t:call("get_Rotation")
end
-- Lo que hace el juego apenas crea un acompanante: decirle quien es y registrarlo. Sin eso no arranca.
local function enroll(cond)
    if not cond or spawn.done or not spawn.info then return end
    spawn.done = true
    local ty = spawn.info:call("get_SurvivorType")
    local before = cond:call("get_isStarted")
    cond:call("set_SurvivorType", ty)
    single("SurvivorManager"):call("onChangeNpc", cond)
    log.info(string.format("registrado como personaje %s, ya habia arrancado: %s", tostring(ty), tostring(before)))
end
sdk.hook(sdk.find_type_definition(N .. "SurvivorPrefabInfo"):get_method("onFinishInstantiateAction"), function(args)
    if spawn.stage ~= "esperar" or sdk.to_int64(args[2]) ~= addr(spawn.info) then return end
    try("registrar", function() enroll(comp(sdk.to_managed_object(args[3]), NPC)) end)
end, nil)
local function health()                         -- para el informe: en que estado quedo el personaje
    local go = C.p2:call("get_GameObject")
    local ch = C.p2:call("get_CostumeChanger")
    local body = ch and ch:call("get_Body")
    log.info(string.format("personaje %s: arranco %s, ordenes %s, actualiza %s/%s, dibuja %s/%s, ropa cambiando %s, cuerpo %s, vida %s, evento %s, hook %d", tostring(C.p2:call("get_SurvivorType")),
        tostring(C.p2:call("get_isStarted")), tostring(C.ord and C.ord:call("get_isStarted")), tostring(go:call("get_UpdateSelf")), tostring(go:call("get_Update")),
        tostring(go:call("get_DrawSelf")), tostring(go:call("get_Draw")), tostring(ch and ch:call("get_NowChanging")), tostring(body ~= nil),
        tostring(C.p2:call("get_CurrentHitPoint")), tostring(C.p2:call("get_IsEvent")), C.ran or 0))
    if go:call("get_UpdateSelf") == false then go:call("set_UpdateSelf", true) log.info("estaba dormido: lo despierto") end
    if go:call("get_DrawSelf") == false then go:call("set_DrawSelf", true) log.info("estaba escondido: lo muestro") end
end
local function spawn_step()
    local sm = single("SurvivorManager")
    if not sm or spawn.stage == "listo" then return end
    if spawn.stage == "nada" then
        if os.clock() - spawn.t < min(30, 5 * spawn.tries) then return end
        spawn = { stage = "elegir", t = 0, tries = spawn.tries }
    end
    local npc = sm:call("get_Npc")
    if alive(npc) and spawn.stage ~= "esperar" then return adopt(npc, "ya estaba en la partida") end
    if spawn.stage == "elegir" then
        local i = list_prefabs(sm)
        if not i then nothing("En esta parte del juego no hay un personaje disponible.") return end
        spawn.info, spawn.t, spawn.stage = i:add_ref(), os.clock(), "cargar"
        log.info("cargo el personaje " .. tostring(i:call("get_SurvivorType")))
        i:call("load()")
    elseif spawn.stage == "cargar" then
        local s = spawn.info:call("get_Status")
        if s ~= spawn.s then spawn.s = s log.info("carga: estado " .. tostring(s)) end
        if s == 3 then
            local p, q = side_of_p1()
            local f = sm:call("getInstantiateFolder", 2)
            log.info("pido el personaje, carpeta " .. tostring(f and f:call("get_Path")))
            spawn.stage, spawn.t, spawn.done, spawn.seen = "esperar", os.clock(), nil, nil
            spawn.info:call("request(via.vec3, via.Quaternion, via.Folder)", p, q, f)
        elseif os.clock() - spawn.t > 40 then
            nothing("El personaje no termino de cargar.")
        end
    elseif spawn.stage == "esperar" then
        local go = spawn.info:call("get_GameObject")
        local c = go and go:call("get_Valid") == true and comp(go, NPC)
        if c and not spawn.seen then spawn.seen = os.clock() end
        if c then enroll(c) end
        if c and (c:call("get_isStarted") == true or os.clock() - spawn.seen > 5) then return adopt(c, "creado")   -- recien creado todavia no arranco
        elseif os.clock() - spawn.t > 20 then
            log.info("objeto creado: " .. tostring(go and go:call("get_Name")))
            nothing("El personaje no aparecio.")
        end
    end
end

---------------------------------------------------------------- ordenes del jugador 2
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

local function think()                          -- antes del cuadro: lo que habria pedido su inteligencia
    if not C.ord then return end
    C.ord:set_field("ThinkPetientBits", C.order)
    C.ord:set_field("ThinkPrecedeBits", C.act)
    -- Su inteligencia apagada era tambien la que le decia hacia donde mirar. Sin esto la mirada queda fija en un
    -- punto del mapa y al apuntar tuerce el cuerpo y el arma.
    if not C.yaw or not C.tr2 then return end
    local d = C.hold and Vector3f.new(sin(C.yaw), 0, cos(C.yaw)) or C.dir or C.tr2:call("get_AxisZ")
    C.ord:call("set_WatchDir", d)
    C.ord:call("set_CharDir", d)
    C.ord:call("set_MoveDir", C.dir or d)
end
local tilt = { sign = 1 }
local function lean()                           -- la altura a la que apuntan los brazos: el juego usa la camara del jugador 1
    if not C.p2 or not C.yaw or C.real then return end
    local cs = single("camera.CameraSystem")
    if not tilt.sure or C.n % 60 == 0 then
        local d, g = cs:call("get_CameraDirection"), cs:call("get_CameraPitch")
        if abs(d.y) > 0.05 and abs(g) > 0.02 then
            tilt.sign = d.y * g > 0 and 1 or -1
            if not tilt.sure then tilt.sure = true log.info(string.format("altura de la camara 1: %.2f, direccion %.2f, signo %d", g, d.y, tilt.sign)) end
        end
    end
    local up = C.p2:call("get_UserVariablesUpdater")
    if not up then return end
    local act, com = up:call("get_ActionVariablesHub"), up:call("get_CommonVariablesHub")
    up:call("set_JogStickPower", C.power or 0)      -- cuanto empuja la palanca: a un acompanante el juego no se lo escribe
    act:call("set_Pitch", C.hold and C.pitch * tilt.sign * 180 / pi or 0)
    -- La animacion de disparo se repite sola con R2 apretado si esta variable esta en verdadero. En el jugador la pone el
    -- juego; en un acompanante nadie la escribe y sale un tiro por vez.
    if C.auto ~= C.auto_set then act:call("set_CanRapidFire", C.auto == true) C.auto_set = C.auto end
    local z = C.tr2:call("get_AxisZ")
    com:call("set_CameraDir", ((C.yaw - math.atan(z.x, z.z)) / (2 * pi)) % 1)
end
local function insist()                         -- despues: si el juego no llego a decidir la orden, queda la nuestra
    if not C.ord then return end
    C.had, C.did = C.ord:get_field(PET), C.ord:get_field(PRE)
    if C.had ~= C.order then C.ord:set_field(PET, C.order) end
    -- La animacion de disparo prohibe volver a atacar hasta que se puede tirar de nuevo: eso marca la cadencia del arma. Las
    -- prohibiciones se suman cuadro a cuadro y las borra el paso que decide la orden, que con la inteligencia apagada no
    -- corre para este personaje: hay que respetarlas y borrarlas aca.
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
-- Cada personaje tiene su tabla de armas: en que parte de la mano va cada una. Un arma que no esta en la tabla se crea
-- igual, pero queda lejos de la mano. Por eso se elige solo entre las del personaje.
local PLAYER = { [0] = 0, [2] = 2000, [4] = 2900, [5] = 2910, [6] = 4000, [7] = 5000, [13] = 8010 }
local RANK = { [2] = 1, [0] = 2, [1] = 3, [3] = 4 }     -- rifle, pistola, escopeta, magnum
local function arsenal()
    local em = single("EquipmentManager")
    local pp = em:call("get_EquippedPositionUserData"):call("getPlayerParam", PLAYER[C.type2] or 0)
    if not pp then log.info("sin tabla de armas para el personaje " .. tostring(C.type2)) return {} end
    local exists, seen, all, out = {}, {}, {}, {}
    each(em:call("get_PrefabInfoList"), function(i) exists[i:get_field("<Type>k__BackingField")] = true end)
    local male = (C.type2 == 2 or C.type2 == 4 or C.type2 == 5) and 4 or 1
    each(pp:get_field("Param"), function(costume)
        each(costume:get_field("Param"), function(e)
            local w = e:get_field("WeaponType")
            if w and w > 0 and not seen[w] then
                seen[w] = true
                local cat = WT:get_method("getCategory"):call(nil, w)
                local mov = em:call("getCharacterMotionPrefabInfo", w, male) ~= nil
                all[#all + 1] = string.format("%d(tipo %s%s%s)", w, tostring(cat), exists[w] and "" or ", sin modelo", mov and "" or ", sin movimientos")
                if exists[w] and RANK[cat] then out[#out + 1] = { w = w, r = RANK[cat] + (mov and 0 or 10) + w / 1000 } end
            end
        end)
    end)
    -- las armas sin movimientos para este personaje las sostiene como si no tuviera nada: solo si no hay otra
    local good = {}
    for _, a in ipairs(out) do if a.r < 10 then good[#good + 1] = a end end
    if #good > 0 then out = good end
    table.sort(out, function(a, b) return a.r < b.r end)
    for k = 1, #all, 12 do log.info("armas del personaje: " .. table.concat(all, " ", k, math.min(#all, k + 11))) end
    return out
end
local function weapon()                         -- pide la siguiente arma de la lista; flecha arriba vuelve a llamar
    if not gun.list then
        gun.list = try("armas", arsenal) or {}
        if #gun.list == 0 then gun.list = { { w = 21 }, { w = 1 } } end
        log.info("armas para probar: " .. #gun.list)
    end
    gun.k = gun.k % #gun.list + 1
    gun.ty, gun.ok, gun.t, gun.set, gun.told, gun.arm = gun.list[gun.k].w, false, 0, 0, 0, nil
    gun.two, gun.h, gun.lost = nil, 0, 0
    gun.natural, gun.mine, gun.way, gun.works = nil, nil, nil, nil
    local old = C.p2:call("get_EquipWeaponType") or 0
    gun.stale = gun.stale or gun.swap ~= nil and gun.swap.set ~= nil        -- quedo un cambio a medias: el juego espera la otra
    gun.swap = not C.plain and old > 0 and old ~= gun.ty and { t = C.n, old = old } or nil      -- con la animacion del juego
    log.info("pido el arma " .. gun.ty .. "; el jugador 2 tiene la " .. old)
    C.p2:call("addWeapon", gun.ty, 0)
end
function C.pick(i)                              -- una en particular, desde el inventario
    if C.real then return C.R.pick(i) end
    gun.k = i - 1
    weapon()
end
local function motions()                        -- los movimientos propios de cada arma se cargan aparte: sin ellos la sostiene con los de no tener nada
    local dm = comp(C.p2:call("get_GameObject"), N .. "survivor.SurvivorDynamicMotionController")
    if not dm then log.info("el personaje no carga movimientos de armas") return end
    local has = dm:call("hasMotionResource", gun.ty)
    log.info(string.format("movimientos del arma %d: %s", gun.ty, has == true and "cargados" or "faltan, los pido"))
    if has ~= true then dm:call("addMotionResource", gun.ty) end
end
-- El juego guarda dos lugares para el arma en la mano: el de los personajes que se manejan y el de los acompanantes.
-- El jugador 2 usa los movimientos de los que se manejan, asi que va el primero. L2 + izquierda o derecha lo cambia.
local GRIP = { [true] = "acompanante", [false] = "jugador" }
local function set_grip(u)
    gun.arm:set_field("EnableUnique0Equiped", u)
    gun.arm:call("setupJointConstraint()")
end
local function places()                         -- para el informe: los dos lugares del arma en la mano
    local s = gun.arm:call("get_AttachSetting")
    local a, b = s and s:call("get_Equiped"), s and s:call("get_Unigue0Equiped")
    gun.two = a ~= nil and b ~= nil
    for k, e in pairs({ jugador = a, acompanante = b }) do
        local v = {}
        for i, at in ipairs({ 0x10, 0x14, 0x18, 0x20, 0x24, 0x28, 0x2C }) do v[i] = string.format("%.3f", e:read_float(at)) end
        log.info(string.format("agarre %s: %s, lugar y giro %s", k, tostring(e:get_field("ParentJointName")), table.concat(v, " ")))
    end
end
local function straight()                       -- cuanto coincide el cano con la mirada: 1 es derecho
    local j, v = gun.arm:call("get_MuzzleJoint"), C.view2
    if not j or not v then return end
    local z = j:call("get_AxisZ")
    return z.x * v.fx + z.y * v.fy + z.z * v.fz
end
local LEFT = { "l_arm_wrist", "L_Wrist", "L_Hand", "l_hand" }
local function off_hand()                       -- distancia de la mano izquierda a la linea del cano, en metros
    local j = gun.arm:call("get_MuzzleJoint")
    if not C.left then
        for _, n in ipairs(LEFT) do C.left = C.left or C.tr2:call("getJointByName", n) end
        if not C.left then return end
        C.left:add_ref()
        log.info("mano izquierda: " .. tostring(C.left:call("get_Name")))
    end
    if not j then return end
    local a, z, h = j:call("get_Position"), j:call("get_AxisZ"), C.left:call("get_Position")
    local x, y, w = h.x - a.x, h.y - a.y, h.z - a.z
    local t = x * z.x + y * z.y + w * z.z
    return sqrt((x - z.x * t) ^ 2 + (y - z.y * t) ^ 2 + (w - z.z * t) ^ 2)
end
local function obj(v) return type(v) == "userdata" and v or nil end
local function gaze()                           -- la orden de mirar a un punto que usan la cabeza y los brazos
    local w = obj(C.p2:call("get_LookAt"))
    w = w and obj(w:get_field("WorkList"))
    return w and w:call("get_Count") > 0 and obj(w:call("get_Item", 0)) or nil
end
local function moves()                          -- las animaciones que manda cada capa del cuerpo
    local m, names = obj(C.p2:call("get_Motion")), {}
    for i = 0, m and min(7, m:call("getLayerCount") - 1) or -1 do
        local l = obj(m:call("getLayer", i))
        local n = l and obj(l:call("get_HighestWeightMotionNode"))
        if n then names[#names + 1] = i .. ":" .. tostring(n:call("get_MotionName")) end
    end
    return table.concat(names, " ")
end
-- El juego cambia de arma en tres pasos: anota la nueva, le da al personaje la orden de cambiarla, y en medio de esa animacion
-- la pone en la mano. Aca se hacen los mismos. Si la orden no mueve nada, se la pone en la mano sin animacion, como antes.
C.swaps, C.swap_logs = 0, 0
function C.swap(step)                           -- cada cuadro; devuelve la orden de cambiar, o nada
    local s = gun.swap
    if not s then return end
    local eq = obj(C.p2:call("get_Equipment"))
    local function told(t) if C.swap_logs < 30 then C.swap_logs = C.swap_logs + 1 log.info(string.format("cambio de arma %d por %d: %s", s.old, gun.ty, t)) end end
    local function finish(t) told(t) gun.swap, gun.t = nil, 0 step() end
    if not eq or C.down or C.p2:call("get_IsJack") == true then return finish("cortado") end
    if not s.set then
        local arm = eq:call("getWeapon(offline.EquipmentDefine.WeaponType)", gun.ty)
        local dm = comp(C.p2:call("get_GameObject"), N .. "survivor.SurvivorDynamicMotionController")
        if arm and dm and not s.asked then
            s.asked = true
            if dm:call("hasMotionResource", gun.ty) ~= true then dm:call("addMotionResource", gun.ty) end
        end
        if C.n - s.t > 60 then return finish("el arma o sus movimientos no llegaron") end
        if not arm or dm and dm:call("hasMotionResource", gun.ty) ~= true and C.n - s.t < 30 then return end
        s.before = moves()
        eq:call("set_MainType", gun.ty)
        eq:call("set_MainParts", 0)
        s.set, gun.stale = C.n, nil
    end
    local d = C.n - s.set
    if C.p2:call("get_EquipWeaponType") == gun.ty then
        C.swaps = C.swaps + (d > 0 and 1 or 0)
        return finish(string.format("a los %d cuadros, movimientos %s", d, moves()))
    end
    if (d == 6 or d == 16) and C.swap_logs < 20 then told(string.format("cuadro %d, movimientos %s", d, moves())) end
    if d >= 45 then
        s.fail = true
        C.failed = (C.failed or 0) + 1
        if C.failed >= 2 and C.swaps == 0 then C.plain = true end
        return finish("la orden no cambio el arma, va sin animacion; antes " .. s.before)
    end
    return d % 15 < 3 and 16 or 0               -- Precede.CHANGE_WEAPON, de a ratos: seguida reiniciaria la animacion
end
local function pose()                           -- para el informe: como sostiene el arma mientras apunta
    local bank = C.p2:call("get_TargetBankController")
    bank = obj(bank) and bank:call("get_CurrentTargetBankType") or bank
    local w = gaze()
    if w then log.info(string.format("mirada: activa %s, fuerza %s", tostring(w:call("get_IsActiveLookAt")), tostring(w:call("get_WorkBlendRate")))) end
    log.info(string.format("apuntando: agarre %s, cano %s, mano izquierda a %s, movimientos %s, grupo %s", GRIP[gun.arm:get_field("EnableUnique0Equiped") == true], tostring(straight()), tostring(off_hand()), moves(), tostring(bank)))
end
local function grip_step()
    if not gun.ok or not gun.arm then return end
    gun.h = C.hold and (gun.h or 0) + 1 or 0
    -- KFL y BH son los movimientos de cuchillo y manos vacias: con un arma de fuego hay que bajar los brazos y volver a apuntar
    if gun.h == 25 and gun.redo < 2 then
        local m = moves()
        if m:find("KFL_Hold") or m:find("_BH%d") then
            gun.redo, gun.calm = gun.redo + 1, C.n + 15
            if (C.nr or 0) < 12 then C.nr = (C.nr or 0) + 1 log.info("sostiene mal el arma " .. gun.ty .. ", vuelve a apuntar: " .. m) end
        end
    end
    local d = C.n - (gun.last or -999)
    if gun.cat ~= 2 and (d == 10 or d == 30 or d == 60) and (C.nk or 0) < 24 then
        C.nk = (C.nk or 0) + 1
        log.info(string.format("arma %d, %d cuadros despues del tiro: cano %s, movimientos %s", gun.ty, d, tostring(straight()), moves()))
    end
    if gun.h == 35 and (C.np or 0) < 8 then C.np = (C.np or 0) + 1 pose() end
end
---------------------------------------------------------------- retroceso
-- El tiro de escopeta de este personaje levanta el arma casi a la vertical. La mira del cuerpo, que mantiene el cano
-- sobre el punto, lo compensa doblandolo entero. Se le baja la fuerza a la capa que lleva ese movimiento, solo al apuntar.
local SHOT_LAYER, SHOTGUN = 4, 1
local KICK = { 0.6, 0.3, 0, 0 }                      -- fuerza en cada nivel; en el ultimo ademas se saltea el movimiento
local kick = { level = { [11] = 2, [31] = 2, [32] = 2 }, lost = 0, told = 0 }
-- La camara del que tira salta con cada tiro: sube y se corre al costado lo que marca una curva de cada arma, y al terminar queda
-- donde la curva la deja. El juego lo hace solo con el jugador 1. Aca se pide el mismo salto, con su parte al azar, y a la camara
-- del jugador 2 se le suma lo que cambia de un cuadro al otro. Los angulos vienen en radianes.
local JUMP = { [0] = 1.2, [1] = 4, [2] = 0.5, [3] = 5 }     -- grados, si el juego no lo da
local jump = { seen = {} }
local function few(t)                           -- para el informe: las primeras tres veces de cada arma
    local k = (t.seen[gun.ty or 0] or 0) + 1
    t.seen[gun.ty or 0] = k
    return k <= 3
end
function C.jump_start(r)                        -- r: el pedido del juego; sin el, se le pide al arma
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
        if down > top then top = down for i = 1, n do up[i] = -up[i] end end      -- un tiro siempre levanta
    end
    local own = top > 0.0005 and top < 0.6
    if not own then
        up, side, n, top = {}, {}, 24, (JUMP[gun.cat] or 1) * pi / 180
        for i = 1, n do up[i], side[i] = top * (i < 4 and i / 3 or 1 - 0.7 * (i - 3) / (n - 3)), 0 end
    end
    jump.up, jump.side, jump.i, jump.free = up, side, 0, (own and r:get_field("InputTime") or 0.1) * 60
    if few(jump) then
        log.info(string.format("salto de la camara, arma %s: %.2f grados, queda en %.2f y %.2f al costado, en %d cuadros, %s", tostring(gun.ty), top * 180 / pi, up[n] * 180 / pi, side[n] * 180 / pi, n, own and "el del juego" or "el nuestro"))
    end
end
function C.jump_step(moved)                     -- cada cuadro: cuanto se mueve la camara; mover la palanca corta lo que falta
    if not jump.up then return 0, 0 end
    local i = jump.i + 1
    local u, v = jump.up[i], jump.side[i]
    if not u or moved and i > jump.free then jump.up = nil return 0, 0 end
    jump.i = i
    return u - (jump.up[i - 1] or 0), v - (jump.side[i - 1] or 0)
end
-- Ademas tiembla: cada tantos cuadros elige al azar un corrimiento y un giro dentro de lo que dice el arma, y se va apagando.
local shake = { seen = {} }
function C.shake_start(p)                       -- p: el pedido del juego; sin el, se le pide al arma
    local real = p ~= nil                       -- los dos traen lo mismo, en otro orden
    if not p then
        local d = gun.arm and obj(gun.arm:call("get_DeviateParam"))
        p = d and obj(d:call("get_CameraShake"))
    end
    if not p then return end
    local at, timer = real and 0x18 or 0x1C, not real or p:get_type_definition():is_a(N .. "camera.CameraShakeTimer")
    local e = { t = 0, a = max(1, p:read_dword(0x10)), b = max(1, p:read_dword(0x14)), life = timer and p:read_float(real and 0x90 or 0x64) or 0.2, fade = true }
    for i = 0, 5 do
        local x, y = p:read_float(at + 8 * i), p:read_float(at + 8 * i + 4)
        local most = i < 3 and 0.08 or 0.05     -- metros y radianes: por las dudas
        e[i + 1] = { max(-most, min(most, x)), max(-most, min(most, y)) }
    end
    if not (e.life > 0.02 and e.life < 2) then e.life = 0.2 end
    if e.a > 60 or e.b > 60 then e.a, e.b = 2, 3 end
    shake.now = e
    if few(shake) then log.info(string.format("temblor de la camara, arma %s: %.2f s, cada %d a %d cuadros, giro %.4f a %.4f, corrimiento %.4f a %.4f", tostring(gun.ty), e.life, e.a, e.b, e[4][1], e[4][2], e[1][1], e[1][2])) end
end
function C.shake_step()                         -- cada cuadro: al costado, arriba y adelante, y los tres giros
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
local function kick_layers(m)                   -- para el informe: todo lo que mueve al cuerpo en ese cuadro
    local out = {}
    for i = 0, m:call("getLayerCount") - 1 do
        local l = obj(m:call("getLayer", i))
        local n = l and obj(l:call("get_HighestWeightMotionNode"))
        if n then
            out[#out + 1] = string.format("%d:%s modo %s fuerza %s cuadro %s/%s", i, tostring(n:call("get_MotionName")), tostring(l:call("get_BlendMode")),
                tostring(l:call("get_BlendRate")), tostring(l:call("get_Frame")), tostring(l:call("get_EndFrame")))
        end
    end
    return table.concat(out, " / ")
end
C.layers = kick_layers
local function kick_judge()                     -- despues de cada tiro: si el cano se fue lejos, la proxima vez se frena mas
    local low, ty, level = kick.low, kick.ty, kick.used
    kick.low = nil
    if not low or not ty then return end
    if kick.told < 24 then
        kick.told = kick.told + 1
        log.info(string.format("retroceso del arma %d: nivel %d, lo mas torcido %.2f, el juego repuso la fuerza %d veces", ty, level, low, kick.lost))
    end
    if low < 0.8 and level < #KICK and (kick.level[ty] or 0) <= level then
        kick.level[ty] = level + 1
        log.info(string.format("retroceso del arma %d: sigue torcida, paso al nivel %d", ty, level + 1))
    end
end
local function kick_step()
    local d = C.n - (gun.last or -999)
    if kick.shot and gun.shots > kick.shot then C.jump_start() try("temblor", C.shake_start) end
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
    if d == 3 and (kick.seen or 0) < 14 then kick.seen = (kick.seen or 0) + 1 log.info(string.format("capas del arma %d al tirar: %s", gun.ty, kick_layers(m))) end
    if d >= 4 and d <= 25 and (gun.h or 0) >= 25 then
        local s = straight()
        if s then kick.low, kick.ty, kick.used = min(kick.low or 1, s), gun.ty, level end
    end
end
---------------------------------------------------------------- el arma en la mano
local function look()                           -- para el informe: como quedo el arma en la mano
    local a = gun.arm
    local go = a:call("get_GameObject")
    local p, q = go:call("get_Transform"):call("get_Position"), C.tr2:call("get_Position")
    log.info(string.format("arma %d: estado %s, dibuja %s/%s, a %.2f m del personaje, lugar en la mano %s, unida %s", gun.ty, tostring(a:call("get_Status")), tostring(go:call("get_DrawSelf")),
        tostring(go:call("get_Draw")), sqrt((p.x - q.x) ^ 2 + (p.y - q.y - 1.1) ^ 2 + (p.z - q.z) ^ 2), tostring(a:call("get_OverwriteAttachSetting") ~= nil), tostring(a:get_field("<AttachJoint>k__BackingField") ~= nil)))
end
local function weapon_step()                    -- el arma tarda en cargarse: se le pone en la mano cuando ya existe
    if gun.swap and C.n - gun.swap.t > 150 then gun.swap = nil end     -- por si algo falla en el medio
    if not gun.ty or gun.swap then return end
    gun.t = gun.t + 1
    if gun.ok then
        if gun.told < 3 and gun.t % 8 == 0 then gun.told = gun.told + 1 look() end
        -- despues de un agarre o un golpe el personaje puede quedar con las manos vacias: se le devuelve el arma
        local gone = C.p2:call("get_IsJack") ~= true and C.p2:call("get_EquipWeaponType") ~= gun.ty
        gun.lost = gone and gun.lost + 1 or 0
        if gun.lost >= 3 then
            gun.ok, gun.t, gun.set, gun.lost = false, 0, 0, 0
            log.info("se quedo sin el arma " .. gun.ty .. " en la mano: se la devuelvo")
        end
        return
    end
    local eq = C.p2:call("get_Equipment")
    local arm = eq and eq:call("getWeapon(offline.EquipmentDefine.WeaponType)", gun.ty)
    if arm and gun.stale then gun.stale = nil C.p2:call("setEquip", gun.ty, 0) end
    if arm and C.p2:call("get_EquipWeaponType") == gun.ty and C.p2:call("get_IsEquipWeapon") == true then
        gun.ok, gun.t, gun.arm, gun.arm_addr, gun.calm, gun.redo = true, 0, arm:add_ref(), addr(arm), C.n + 20, 0
        gun.cat = WT:get_method("getCategory"):call(nil, gun.ty)
        try("movimientos", motions)
        try("agarres", places)
        if gun.two then try("agarre", set_grip, false) end
        log.info("El jugador 2 tiene un arma: " .. gun.ty)          -- sin aviso en pantalla: pasa en cada cambio
        return
    end
    if gun.t % 4 == 1 and arm then C.p2:call("setEquip", gun.ty, 0) gun.set = gun.set + 1 end
    if gun.t > 24 then
        log.info(string.format("el arma %d no quedo puesta: existe %s, veces %d, en la mano %s", gun.ty, tostring(arm ~= nil), gun.set, tostring(C.p2:call("get_EquipWeaponType"))))
        gun.ty, gun.fails = nil, (gun.fails or 0) + 1
        if gun.fails < #gun.list then weapon() end
    end
end
-- Hacia donde sale el tiro: el juego usa la camara del jugador 1. Mientras dispara el arma del jugador 2 se le pide que
-- tire desde el cano hacia el punto que mira su propia camara, y al terminar todo queda como estaba.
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
-- Hacia donde giran la cabeza y los brazos al apuntar: el juego tiene una orden para que un acompanante mire a un punto.
-- Se le da mientras el jugador 2 mantiene L2 y se retira al soltar.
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
    -- SettedPosition es un punto opcional: primero si hay valor y 16 bytes despues las tres coordenadas
    mark.spot:write_float(0x20, to.x) mark.spot:write_float(0x24, to.y) mark.spot:write_float(0x28, to.z)
    mark.spot:write_byte(0x10, 1)
    local cur = nm:call("getOrderParam(offline.survivor.npc.NpcOrderDefine.OrderGroup, System.Int32)", 6, 2)
    if not cur then
        mark.order:call("init(via.GameObject)", C.p2:call("get_GameObject"))
        nm:call("addOrderParam", mark.order)
        if not mark.told then
            mark.told = true
            log.info(string.format("orden de mirar: grupo %s, clase %s, sirve %s", tostring(mark.order:call("get_OrderGroup")), tostring(mark.order:call("get_CommandToInt")), tostring(mark.order:call("get_IsValid"))))
        end
    end
    mark.on = true
end
-- Para el informe: cuanto se aparta el cano del punto que mira la camara. Se probo corregirlo girando el cuerpo y empeora: el
-- juego ya alinea los brazos con ese punto, la correccion se acumula y el personaje queda torcido.
local function turn(a) return (a + pi) % (2 * pi) - pi end
local function measure()
    if not gun.ok or not C.hold or (gun.h ~= 30 and gun.h ~= 90 and gun.h ~= 240) or (C.nm or 0) >= 24 then return end
    local j = gun.arm:call("get_MuzzleJoint")
    local to, far = target()
    if not j or not to then return end
    C.nm = (C.nm or 0) + 1
    local z, p = j:call("get_AxisZ"), j:call("get_Position")
    local x, y, w = to.x - p.x, to.y - p.y, to.z - p.z
    log.info(string.format("punteria, cuadro %d: cano a %.1f grados al costado y %.1f en altura, punto a %.1f m", gun.h, turn(math.atan(x, w) - math.atan(z.x, z.z)) * 180 / pi,
        (math.atan(y, sqrt(x * x + w * w)) - math.asin(max(-1, min(1, z.y)))) * 180 / pi, far))
end
local heard = {}                                -- lo que suena con cada tiro (ver "ruido del disparo")
sdk.hook(sdk.find_type_definition(N .. "implement.Gun"):get_method("executeFire"), function(args)
    if heard.gun1 and sdk.to_int64(args[2]) == heard.gun1 then heard.fired = C.n end
    local st = thread.get_hook_storage()
    st.par = nil
    if not gun.arm or sdk.to_int64(args[2]) ~= gun.arm_addr then return end
    if C.real then gun.shots, gun.last, C.shot_at = gun.shots + 1, C.n, C.n return end      -- tira como el jugador 1: solo se cuenta
    if (gun.cat == 1 or gun.ty == 31 or gun.ty == 32) and gun.shots > 0 and C.n - gun.last < 20 then
        gun.extra = (gun.extra or 0) + 1
        if gun.extra <= 5 then log.info(string.format("arma %d: tiro repetido a los %d cuadros, lo salteo", gun.ty, C.n - gun.last)) end
        return sdk.PreHookResult.SKIP_ORIGINAL
    end
    if C.fire and not C.fire() then return sdk.PreHookResult.SKIP_ORIGINAL end
    gun.shots, gun.last, C.shot_at = gun.shots + 1, C.n, C.n
    try("punteria", function()
        local to, far = target()
        local par = gun.arm:call("get_FireBulletParam")
        local w = gaze()
        if gun.shots <= 6 then log.info(string.format("tiro %d: arma %d, tipo de tiro %s, punto a %s m, mira propia %s", gun.shots, gun.ty, tostring(par and par:get_field("_FireBulletType")), tostring(far), tostring(w and true))) end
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
-- El personaje dispara cuando su animacion lo pide. Si con la orden sola no sale ningun tiro, se lo pide al arma.
-- Los rifles siguen tirando mientras R2 esta apretado. Hay tres maneras y se usa la primera que funciona: que la animacion se
-- repita sola, pedirle cada tiro al arma, o soltar y volver a dar la orden de atacar.
local RIFLE = 2
local PACE = 5                                  -- cuadros entre tiros, como minimo
local WAYS = { "la animacion se repite", "pedido al arma", "orden repetida" }
local function burst()
    if C.n - (gun.last or 0) < PACE then C.act = 0 end
    local since = C.n - max(gun.last or 0, gun.turn or 0)
    gun.way = gun.way or 1
    if gun.shots > gun.count and gun.shots - gun.base >= 2 and not gun.works then
        gun.works = gun.way
        log.info("automatico: anda con " .. WAYS[gun.way])
    end
    if gun.shots > gun.count then gun.count = gun.shots end
    if not gun.works and since > (gun.way == 1 and 16 or 40) then
        if gun.way == 3 then return end
        gun.way, gun.turn = gun.way + 1, C.n
        log.info("automatico: pruebo con " .. WAYS[gun.way])
    end
    if gun.way == 2 and C.n - max(gun.last or 0, gun.asked or 0) >= 6 then
        gun.asked = C.n
        C.p2:call("get_Equipment"):call("requestFire")
    elseif gun.way == 3 and (C.n - gun.since) % 10 < 4 then
        C.act = 0
    end
end
-- La escopeta y los magnums salen de a un tiro. Mientras le llega la orden de atacar, el juego le reinicia el tiro de
-- escopeta a este personaje cada 3 cuadros: salian hasta 5 por apretada y la animacion nunca llegaba a verse.
local function one_shot() return gun.cat == 1 or gun.ty == 31 or gun.ty == 32 end
local GAP = { [1] = 62, [3] = 40 }              -- cuadros entre dos tiros: la escopeta tiene que terminar de bombear
local function trigger(b, down)
    C.auto = gun.ok and gun.cat == RIFLE and C.hold and b & B.R2 ~= 0
    if not gun.ok or not C.p2 then return end
    local on = b & B.L2 ~= 0 and b & B.R2 ~= 0
    if not on then
        if gun.since and gun.cat == RIFLE and (C.nb2 or 0) < 15 and gun.shots > gun.base then
            C.nb2 = (C.nb2 or 0) + 1
            log.info(string.format("rafaga: %d tiros en %d cuadros, el juego freno %d", gun.shots - gun.base, C.n - gun.since, (C.refused or 0) - (gun.ref or 0)))
        end
        gun.since = nil
        if (gun.tries or 0) < 5 then gun.mine = nil end     -- la proxima vez se le vuelve a dar lugar a su propia animacion
        return
    end
    if not gun.since then
        gun.since, gun.base, gun.count, gun.turn, gun.ref = C.n, gun.shots, gun.shots, C.n, C.refused or 0
        if not gun.works then gun.way = nil end
        if (C.nr or 0) < 10 then
            C.nr = (C.nr or 0) + 1
            local eq = C.p2:call("get_Equipment")
            log.info(string.format("dispara: arma %d, puede disparar %s, apunta %s, atrapado %s", gun.ty, tostring(eq:call("get_EnableFire")), tostring(C.p2:call("get_IsHold")), tostring(C.p2:call("get_IsJack"))))
        end
    end
    if C.p2:call("get_IsJack") == true then return end
    if one_shot() then
        if gun.shots == gun.base and gun.shots > 0 and C.n - gun.last < (GAP[gun.cat] or 40) then C.act, gun.since = 0, C.n return end     -- el pedido espera su turno
        if gun.shots > gun.base then C.act = 0 end
    end
    if C.n - gun.since == 5 and (C.nq or 0) < 6 then C.nq = (C.nq or 0) + 1 log.info("a los 5 cuadros de disparar, movimientos " .. moves()) end
    if gun.shots > gun.base and not gun.mine then
        if not gun.natural then gun.natural = true log.info("dispara con su propia animacion") end
        if gun.cat == RIFLE then burst() end
        return
    end
    if gun.natural then return end
    local wait = gun.mine and 0 or 20
    local gap = gun.cat == RIFLE and 7 or 18
    if C.n - gun.since >= wait and C.n - (gun.asked or 0) >= gap and (gun.cat == RIFLE or gun.since ~= gun.used) then
        if not gun.mine then
            gun.mine, gun.tries = true, (gun.tries or 0) + 1
            log.info("con la orden sola no dispara: se lo pido al arma")
        end
        gun.asked, gun.used = C.n, gun.since
        C.p2:call("get_Equipment"):call("requestFire")
    end
end
-- Para el informe: que le hace cada golpe a los enemigos, para comparar los tiros de los dos jugadores.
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
        log.info(string.format("golpe del jugador %d, cuadro %d: vida %d a %d, aguante %s, ultimo golpe %s, sacudida %s, zona %s", who, C.n, was, hp, tostring(w),
            tostring(d and d:call("get_Damage")), tostring(d and d:call("get_Wince")), tostring(d and d:call("get_PartsCategory"))))
    end)
end
local jack
local function grabbed()                        -- para el informe: cuando lo agarra un zombi y cuanto dura
    local j = C.p2:call("get_IsJack") == true
    if j ~= jack then
        jack = j
        C.nj = (C.nj or 0) + 1
        local hp = C.p2:call("get_HitPointController")
        if C.nj < 20 then log.info(string.format("jugador 2 %s, de un enemigo %s, vida %s", j and "atrapado" or "libre", tostring(C.p2:call("get_IsJackFromEnemy")), tostring(hp and hp:call("get_CurrentHitPoint")))) end
    end
end
local cam = {}
-- La palanca: la zona muerta es redonda, para que cerca de los ejes no salte la direccion, y si pasa por el medio al cambiar de
-- lado se mantiene lo ultimo por unos cuadros, en vez de frenar y arrancar de nuevo.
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
    function C.lags(v, dt)                          -- si en un segundo el cuerpo no se puso para donde camina, se lo ayuda
        if not v then late, help = 0, 0 return false end
        local z = C.tr2:call("get_AxisZ")
        local far = z.x * v.x + z.z * v.z < 0.5
        if help > 0 then help = far and help - dt or 0 return help > 0 end
        late = far and late + dt or 0
        if late < 1 then return false end
        late, help = 0, 1
        logs = logs + 1
        if logs <= 10 then log.info("el cuerpo del jugador 2 no gira solo: lo ayudo; movimientos " .. moves()) end
        return true
    end
    local t, n = 0, 0
    function C.held_moves(held)                     -- para el informe: como se mueve en un agarre, y como el jugador 1
        t = held and t + 1 or 0
        if n < 24 and (t == 8 or t == 60 or t == 150) and C.p2:call("get_IsJackFromEnemy") == true then n = n + 1 log.info(string.format("agarre del jugador 2, cuadro %d: %s", t, moves())) end
        local own = C.p1 and C.p1:call("get_IsJackFromEnemy") == true
        C.held1 = own and (C.held1 or 0) + 1 or 0
        if (C.held1 == 8 or C.held1 == 60) and (C.held_n or 0) < 8 then
            C.held_n = (C.held_n or 0) + 1
            local m = obj(C.p1:call("get_Motion"))
            if m then log.info(string.format("agarre del jugador 1, cuadro %d: %s", C.held1, C.layers(m))) end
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
        if C.down then b, lx, ly = 0, 0, 0 end         -- caido: solo puede mover la camara
    end
    local down = b & ~prev
    prev = b
    try("soltarse", C.struggle, down)
    b, down = try("inventario", C.bag_keys, b, down) or b, C.keys_down or down
    if b ~= 0 and b ~= C.b_seen then C.b_seen = b C.nb = (C.nb or 0) + 1 if C.nb < 40 then log.info("boton del jugador 2: " .. b) end end
    local dt = min(0.05, max(0.005, os.clock() - (C.t or os.clock())))
    C.t = os.clock()
    local held = C.p2:call("get_IsJack") == true        -- en un agarre o en una animacion del escenario manda el juego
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
    -- Mientras cambia de arma baja los brazos: si sigue apuntando se queda con los movimientos del arma anterior.
    C.tap = down                                    -- lo recien apretado, para los pasos con la X
    -- Esquivar, caminar de costado y la media vuelta los tiene solo un personaje de los que se manejan (jugador.lua).
    if down & B.R1 ~= 0 and not C.real and (C.dodges or 0) < 2 then
        C.dodges = (C.dodges or 0) + 1
        C.note = { s = C.T("ONLY THE PLAYABLE CHARACTER CAN DODGE (L3 + R3: OPTIONS)", "SOLO EL PERSONAJE JUGABLE ESQUIVA (L3 + R3: OPCIONES)"), t = C.n + 180 }
    end
    local hold = b & B.L2 ~= 0 and not (gun.ty and not gun.ok) and C.n >= (gun.calm or 0)
    C.hold = hold
    try("medida", measure)
    local fx, fz = sin(yaw), cos(yaw)
    if m > 0 then
        local dx, dz = fx * ly - fz * lx, fz * ly + fx * lx
        local l = sqrt(dx * dx + dz * dz)
        local v = Vector3f.new(dx / l, 0, dz / l)
        C.dir = v
        C.ctrl:call("setOverrideMoveDir", v)
        -- Al jugador 1 el cuerpo no se lo gira nadie: lo giran sus propios movimientos segun la diferencia con la palanca. Solo
        -- al apuntar se le dice hacia donde ponerse. Dandoselo siempre, el cuerpo y el movimiento se pisaban y daba tirones.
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
    if down & B.UP ~= 0 or (not C.armed and C.n % 15 == 0 and C.p2:call("get_isStarted") == true) then C.armed = true try("arma", weapon) end
    if C.n % 15 == 0 then try("poner arma", weapon_step) end
    try("agarre", grip_step)
    try("retroceso", kick_step)
    try("mirar", point_at)
    local load = try("recarga", C.reload, b, down)          -- mientras recarga o sin balas, el gatillo no llega
    try("disparo", trigger, load and b & ~B.R2 or b, load and down & ~B.R2 or down)
    if load then C.act = load end
    local swap = try("cambiar arma", C.swap, weapon_step)
    if swap then C.act = swap end
    try("objetos", C.items, down)
    try("golpes", wounds)
    if C.n % 10 == 0 then try("atrapado", grabbed) end
    try("movimientos del agarre", C.held_moves, held)
    local p = C.tr2:call("get_Position")
    try("caminar", C.walk, p, m > 0.5 and not hold and not jack and not C.down, dt)
    if C.n % 150 == 0 and (m > 0 or b ~= 0) and (C.nt or 0) < 80 then
        C.nt = (C.nt or 0) + 1
        try("estado", function()
            local q = C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position")
            log.info(string.format("J2 %.2f %.2f %.2f, orden %d/%d, camina %s, trota %s, apunta %s, hook %d de %d, antes %s/%s, activo %s; J1 %.2f %.2f %.2f; controles frenados %d", p.x, p.y, p.z, C.order, C.act,
                tostring(C.p2:call("get_IsWalk")), tostring(C.p2:call("get_IsJog")), tostring(C.p2:call("get_IsHold")), ran, C.any or 0, tostring(C.had), tostring(C.did), tostring(C.ord:call("get_Enabled")), q.x, q.y, q.z, blocked))
        end)
    end
end

---------------------------------------------------------------- segunda camara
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
local function settings(td)                     -- los ajustes de un tipo: get_X con set_X y getX con setX, buscados una sola vez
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
local function copy(from, to)                   -- pasa los ajustes comunes de un componente a otro del mismo tipo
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
local function follow(from, to)                 -- el juego cambia la exposicion segun el lugar: solo se pasa lo que cambio
    for _, a in ipairs(settings(from:get_type_definition())) do
        if a[3] then
            local v = a[1]:call(from)
            if v ~= nil and v ~= a[1]:call(to) then a[2]:call(to, v) end
        end
    end
end
-- El trazado de rayos no admite dos camaras: cada ExperimentalRayTrace actualiza en su propio hilo la piel de los mismos
-- personajes, sin turnos, y el juego se cae. Por eso solo se copia lo que esta en la lista de imagenes.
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
-- Probado en consola: estos efectos copiados de la camara principal se ven bien. Quedan afuera MotionBlur y DepthOfField, los
-- unicos que estaban cuando la mitad salia negra o blanca. Izquierda y derecha en la cruceta del jugador 2 cambian de imagen.
local MODES = {
    { "completa", { "SSAOControl", "SSSSSControl", "SubsurfaceSettings", "FXAA", "Fog", "SSRControl", "LightShaftFilterControl", "SoftBloom", "FFTBloom" } },
    { "simple", {} },
}
C.mode, C.modes = 1, #MODES
local function numbers(tag, c, ro)
    try("datos " .. tag, function()
        local t = c:call("get_GameObject"):call("get_Transform")
        local p, q, r = t:call("get_Position"), t:call("get_Rotation"), ro:call("get_Region")
        log.info(string.format("%s: lugar %.2f %.2f %.2f, giro %.3f %.3f %.3f %.3f, fov %s, cerca %s, lejos %s, aspecto %s, tipo %s/%s", tag, p.x, p.y, p.z, q.x, q.y, q.z, q.w, tostring(c:call("get_FOV")),
            tostring(c:call("get_NearClipPlane")), tostring(c:call("get_FarClipPlane")), tostring(c:call("get_AspectRatio")), tostring(c:call("get_CameraType")), tostring(c:call("get_ProjectionType"))))
        log.info(string.format("%s: salida %s, region %.2f %.2f %.2f %.2f, calidad %s, escala %s, clase %s, modo %s, entrelazado %s, propia %s, recorte %s, aspecto a mano %s, dlss %s, escena %s", tag, tostring(ro:call("get_RenderOutputID")),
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
    log.info(string.format("camara 2: ajustes %d, fallas %d", copy(mcam, c)))
    local ro = go:call("createComponent(System.Type)", sdk.typeof("via.render.RenderOutput"))
    cam.ro = ro:add_ref()
    ro:call("set_RenderOutputID", 2)            -- la 1 es la camara principal para el juego: tiene que seguir siendo la del jugador 1
    ro:call("set_Region", rect(0.5, 0, 1, 1))
    local all = mgo:call("get_Components")
    for _, x in ipairs(all and all:get_elements() or {}) do
        local n = x:get_type_definition():get_full_name()
        local s = n:match("^via%.render%.(%w+)$")
        if s and want[s] then
            try("camara " .. s, function()
                local y = go:call("createComponent(System.Type)", sdk.typeof(n))
                if y then log.info(string.format("camara 2: %s, ajustes %d, fallas %d", s, copy(x, y))) end
                if y and s == "ToneMapping" then cam.tone = { x:add_ref(), y:add_ref() } end
            end)
        end
    end
    local pv = native("get_MainView"):call("get_PrimaryCamera")
    log.info("camara principal despues de crear la 2: " .. tostring(pv and pv:call("get_GameObject"):call("get_Name")))
end
local rays = { t = 0, n = 0 }
local function rays_off()                       -- true cuando el trazado de rayos esta apagado y ya pasaron unos cuadros
    local m = sdk.get_managed_singleton("hikako.raytracing.RayTracingManager")
    local on = m ~= nil and m:call("get_IsRayTracingOn") == true
    if rays.on ~= on then rays.on = on log.info("trazado de rayos: " .. (on and "prendido" or "apagado")) end
    if on and C.n - rays.t > 60 then
        if rays.n < 3 then
            rays.t, rays.n = C.n, rays.n + 1
            log.info("apago el trazado de rayos")
            m:call("set_IsRayTracingOn", false)
        elseif not rays.told then
            rays.told = true
            log.info("@" .. C.T("Turn ray tracing off in Options, Graphics. The screen cannot be split with it on.", "Apagá el trazado de rayos en Opciones, Gráficos. Con eso prendido no se puede dividir la pantalla."))
        end
    end
    return not on and (rays.n == 0 or C.n - rays.t > 45)
end
function C.rays_back()                          -- sin jugador 2 y ya sin su camara: como lo tenia el juego
    if rays.n == 0 then return end
    local m = sdk.get_managed_singleton("hikako.raytracing.RayTracingManager")
    if m and m:call("get_IsRayTracingOn") ~= true then m:call("set_IsRayTracingOn", true) log.info("vuelvo a prender el trazado de rayos") end
    rays = { t = 0, n = 0 }
end
local function interfaces()                     -- el juego reparte su interfaz entre las salidas 1 y 2: con la pantalla dividida va toda al jugador 1
    local sc = native("get_CurrentScene")
    local all, k = sc and sc:call("findComponents(System.Type)", sdk.typeof("via.gui.GUI")), 0
    for _, g in ipairs(all and all:get_elements() or {}) do
        if g:call("get_RenderOutputID") == 2 then
            local go = g:call("get_GameObject")
            if go and not tostring(go:call("get_Name")):find("^re3coop") then g:call("set_RenderOutputID", 1) k = k + 1 end
        end
    end
    if k > 0 and (C.ni or 0) < 10 then C.ni = (C.ni or 0) + 1 log.info("interfaces pasadas a la mitad del jugador 1: " .. k) end
end
---------------------------------------------------------------- forma de la interfaz
-- El motor ajusta cada interfaz al tamano de toda la salida, no a la parte que se dibuja: en media pantalla todo sale a la
-- mitad de ancho. Cada via.gui.GUI guarda las escalas de cada forma de ajustar en dos tablas (las llena 0x2711d40) y aca se
-- corrigen. Los puntos de anclaje no se tocan: lo que cuelga de una esquina sigue en esa esquina.
local function shape_setup()     -- en una funcion aparte: Lua admite 200 locales por funcion
    local FITTED, FIT, SAFE, ANCHORS = 0x80, 0x90, 0x130, 0x1D0     -- via.gui.GUI: tamano de la salida, escalas, escalas del area segura, anclajes
    local NODE_ALL, NODE_DIRTY, CHILD, NEXT = 0x4C, 0x4E, 0x118, 0x38       -- via.gui.PlayObject
    local VIEW_TYPE, VIEW_SIZE = 0x1D8, 0x1E0       -- via.gui.View: 0 = pantalla, 1 = en el mundo; tamano para el que se diseno
    local BIG, SMALL = 0.72, 0.5                    -- alto que se conserva: comodo, y el que siempre entra
    local FULL = { "Filter", "Fade", "Pillar", "Eyelid", "Danger", "Blood", "Background", "Movie" }     -- cubren toda la pantalla: se dejan
    local hud = { list = {}, order = {}, at = 0, logged = 0, seen = {}, nodes = {} }
    local function node(o, at)
        local q = o:read_qword(at)
        return q ~= 0 and sdk.to_managed_object(sdk.to_ptr(q)) or nil
    end
    local function is(o, t) return o:get_type_definition():is_a(t) end
    local function dirty(o, left)                   -- el mismo recorrido que hace el motor despues de llenar las tablas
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
    local function factor(i, k)                     -- 0 a 2 estiran a proposito; 3 a 5 entran justo, 6 a 8 cubren, 9 mantiene los pixeles
        if i < 3 then return 1, 1 elseif i >= 6 and i < 9 then return 2, 1 end
        return 2 * k, k
    end
    local function measure(h, v)                    -- con el tamano comodo, algo se iria de la pantalla?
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
                        notes[#notes + 1] = string.format("%s:sin ajuste@%.0f,%.0f", tostring(c:call("get_Name")), p.x, p.y)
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
    local function sane(g, v)                       -- las tablas tienen que ser las esperadas; si no, no se escribe nada
        local w, t = v:read_float(VIEW_SIZE), v:read_float(VIEW_SIZE + 4)
        local ow, ot = g:read_float(FITTED), g:read_float(FITTED + 4)
        if not (ow >= 320 and ow <= 16384 and ot >= 200 and ot <= 16384 and w <= 16384 and t > 1 and t <= 16384) then return false end
        for _, m in ipairs({ { FIT + 144, w / ow }, { FIT + 148, t / ot }, { ANCHORS + 128, w }, { ANCHORS + 132, t }, { ANCHORS + 64, w / 2 } }) do
            if not (abs(g:read_float(m[1]) - m[2]) <= 0.01 * m[2]) then return false end
        end
        return true
    end
    local function shape(h, on)                     -- corrige las tablas de una interfaz, o le devuelve las que tenia
        if h.off then return end
        local g, touched = h.g, false
        local v
        if on then v = on_screen(g) elseif g:call("get_Valid") == true then v = g:call("get_View") end
        if not v then return end
        if on and g:read_float(FITTED) <= 0 then return end         -- el motor todavia no las lleno
        if on and h[3] and g:read_float(FIT + 48) == h[3][3] and g:read_float(FIT + 52) == h[3][4] then return end
        if on and not h.k then
            local name = name_of(g)
            if not sane(g, v) then
                h.off = true
                if not hud.seen[name] and hud.logged < 70 then
                    hud.seen[name], hud.logged = true, hud.logged + 1
                    log.info(string.format("interfaz %s: tablas distintas a las esperadas, no se toca; salida %.0f x %.0f, diseno %.0f x %.0f, escalas %.3f %.3f, esquina %.0f %.0f", name, g:read_float(FITTED), g:read_float(FITTED + 4),
                        v:read_float(VIEW_SIZE), v:read_float(VIEW_SIZE + 4), g:read_float(FIT + 144), g:read_float(FIT + 148), g:read_float(ANCHORS + 128), g:read_float(ANCHORS + 132)))
                end
                return
            end
            local notes = measure(h, v)
            h.quick = h.quick or name:find("Icon") ~= nil or name:find("ItemInfo") ~= nil or name:find("Resist") ~= nil
            for _, t in ipairs(FULL) do if name:find(t) then h.off = true end end
            if not hud.seen[name] and hud.logged < 70 then
                hud.seen[name], hud.logged = true, hud.logged + 1
                log.info(string.format("interfaz %s: %s, salida %.0f x %.0f, diseno %.0f, escalas %.2f %.2f, alto %.2f; %s", name, h.off and "pantalla entera, no se toca" or "corregida",
                    g:read_float(FITTED), g:read_float(FITTED + 4), v:read_float(VIEW_SIZE), g:read_float(FIT + 48), g:read_float(FIT + 52), h.k, table.concat(notes, " ")))
            end
            if h.off then return end
        end
        for t = 0, 1 do
            for i = 3, 9 do
                local at, n = (t == 0 and FIT or SAFE) + i * 16, t * 10 + i
                local x, y, m = g:read_float(at), g:read_float(at + 4), h[n]
                local same = m and x == m[3] and y == m[4]              -- todavia esta lo que se escribio aca
                if on and not same then                                 -- nunca escrita, o el motor la lleno de nuevo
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
    -- Lo que no usa las tablas (sin ResolutionAdjust), como los iconos puestos sobre las cosas del mundo: se escala su panel
    -- alrededor de su propia posicion. here: el panel puede estar en la esquina; entonces se escala lo que tiene adentro.
    local LOOSE = {
        { "offline.gui.EsResistActionBehavior", "PanelMain", here = true }, { "offline.gui.EsReticleBehavior", "<PanelMain>k__BackingField", here = true, centre = true },
        { "offline.gui.FloatIconBehavior", "PanelRoot" }, { "offline.gui.EsFloatIconItemInfoBehavior", "PanelMain" },
        { "offline.gui.ZombieFinishIconBehavior", "PanelRoot" }, { "offline.gui.CombatIconBehavior", "PanelMain" },
    }
    local function put(m, on)
        if m.o:call("get_Component") == nil then m.x = nil return end   -- ya no esta en ninguna interfaz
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
    local function adjusts(o, depth)                -- el o algo de lo que tiene adentro usa las tablas
        if o:call("get_ResolutionAdjust") == true then return true end
        local c = depth > 0 and is(o, "via.gui.Control") and node(o, CHILD)
        for _ = 1, 40 do
            if not c then break end
            if is(c, "via.gui.TransformObject") and adjusts(c, depth - 1) then return true end
            c = node(c, NEXT)
        end
        return false
    end
    -- La X del jugador 2 se dibuja del mismo alto y a la misma altura que la del 1. El juego la dibuja en y = 720 a pantalla
    -- completa; queda mas cerca del punto desde el que se la achico.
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
                    if t.centre then            -- lo que no esta en el centro se iria del centro
                        local w = c:call("get_GlobalPosition")
                        if abs(w.x - v:read_float(VIEW_SIZE) / 2) >= 40 or abs(w.y - v:read_float(VIEW_SIZE + 4) / 2) >= 40 then return end
                    end
                    hud.nodes[addr(c)] = was[addr(c)] or { o = c:add_ref() }
                    got = got + 1
                end
                if free then take(o, 2) end
                if not hud.seen[t[1]] then
                    hud.seen[t[1]] = true
                    log.info(string.format("%s (%s): panel %s en %.0f %.0f, %s, piezas corregidas %d", t[1]:match("[^.]+$"), name_of(g), tostring(o:call("get_Name")), p.x, p.y, free and "suelto" or "usa las tablas", got))
                end
                if t[1]:find("Resist") then icon(o, g, free and hud.nodes) end
            end
        end
    end
    local function find_loose(scene)
        local was = hud.nodes
        hud.nodes = {}
        for _, t in ipairs(LOOSE) do try("icono " .. t[1]:match("[^.]+$"), look, scene, t, was) end
        for a, m in pairs(was) do if not hud.nodes[a] then try("icono suelto", put, m, false) end end
    end
    -- Los iconos del mundo y su cartel son una interfaz nueva cada vez que aparecen: esperar a la vuelta de 60 cuadros los
    -- deja aplastados ese rato. Se los busca siempre, un tipo por cuadro, y al nuevo se lo corrige ahi mismo.
    local FRESH = { LOOSE[3], LOOSE[4], LOOSE[3], LOOSE[4], LOOSE[5], LOOSE[6] }
    local function fresh(scene)
        local t = FRESH[C.n % #FRESH + 1]
        local all, new = scene:call("findComponents(System.Type)", sdk.typeof(t[1])), false
        for _, b in ipairs(all and all:get_elements() or {}) do
            local o = b and b:get_field(t[2])
            local g = o and o:call("get_Component")
            local a = g and addr(g)
            if a and not hud.list[a] and on_screen(g) then
                local id = g:call("get_RenderOutputID")
                if id == 1 or id == 31 then
                    if id == 31 then g:call("set_RenderOutputID", 1) end
                    hud.list[a] = { g = g:add_ref() }
                    hud.order[#hud.order + 1] = hud.list[a]
                    new = true
                    if (hud.found or 0) < 12 then hud.found = (hud.found or 0) + 1 log.info(string.format("icono nuevo %s, corregido a los %d cuadros de la ultima busqueda", name_of(g), C.n - hud.at)) end
                end
            end
            local h = a and hud.list[a]
            if h then h.quick = true shape(h, true) end
        end
        if new then look(scene, t, hud.nodes) end
    end
    function C.shape()                              -- en cada cuadro con la pantalla dividida; de a pocas por vez
        if not hud.on then hud.since = C.n end
        if C.n - hud.at >= 60 or not hud.on then
            hud.at, hud.on = C.n, true
            local scene = native("get_CurrentScene")
            local all, list = scene and scene:call("findComponents(System.Type)", sdk.typeof("via.gui.GUI")), {}
            hud.order = {}
            for _, g in ipairs(all and all:get_elements() or {}) do
                local id = g:call("get_RenderOutputID")
                if (id == 1 or id == 31) and g:call("get_RenderTarget") == nil and not name_of(g):find("^re3coop") then
                    local a = addr(g)
                    list[a] = hud.list[a] or { g = g:add_ref() }
                    hud.order[#hud.order + 1] = list[a]
                end
            end
            hud.list, hud.i = list, 0
            if scene then try("iconos", find_loose, scene) end
        end
        -- Al dividir esta todo mal a la vez: lo ya conocido se corrige en los primeros cuadros y lo demas se mide de a poco.
        if C.n - hud.since < 30 then
            local new = 24
            for _, h in ipairs(hud.order) do
                if h.k then try("interfaz", shape, h, true)
                elseif new > 0 and C.n - hud.since >= 5 then new = new - 1 try("interfaz", shape, h, true) end
            end
        else
            for _, h in ipairs(hud.order) do if h.quick then try("interfaz", shape, h, true) end end
            for _ = 1, min(8, #hud.order) do
                hud.i = hud.i % #hud.order + 1
                try("interfaz", shape, hud.order[hud.i], true)
            end
        end
        local here = native("get_CurrentScene")
        if here then try("iconos nuevos", fresh, here) end
        try("iconos", loose, true)
    end
    function C.unshape()                            -- vuelve la pantalla completa: todo como lo dejo el juego
        if not hud.on then return end
        hud.on = false
        for _, h in ipairs(hud.order) do try("interfaz", shape, h, false) end
        try("iconos", loose, false)
    end
end
shape_setup()
local function whole(mro)                       -- la camara principal vuelve a ocupar toda la pantalla
    C.unshape()
    mro:call("set_Region", rect(0, 0, 1, 1))
    mro:call("set_RenderOutputID", C.id0 or 31)
end
-- La camara del jugador 1 se acerca cuando apunta. La del jugador 2 usa el mismo angulo, pero solo el de cuando no apunta.
local zoom = { n = 0 }
local function lens(fov, aims)
    zoom.n = not aims and zoom.last and abs(fov - zoom.last) < 0.01 and zoom.n + 1 or 0
    zoom.last = fov
    -- El angulo normal es el mas abierto. Uno mas cerrado puede ser de un agarre o de una escena: se toma solo si dura.
    if not zoom.base or fov > zoom.base or zoom.n >= (fov < zoom.base * 0.75 and 900 or 120) then zoom.base = fov end
    return zoom.base
end
local function split(on, menu)
    if on and menu and cam.go and cam.mode == C.mode then    -- con un menu abierto se ve solo el menu; la camara 2 espera
        if not cam.on then return end
        local _, _, mro = main_camera()
        if not mro or cam.go:call("get_Valid") ~= true then return end
        cam.on, C.view = false, nil
        whole(mro)
        cam.ro:call("set_Region", rect(0, 0, 0, 0))
        cam.go:call("set_DrawSelf", false)
        log.info("menu abierto: pantalla completa")
        return
    end
    if menu and not cam.go then return end
    if on and not (cam.go and cam.mode ~= C.mode) then
        local mgo, mcam, mro = main_camera()
        if not mro then return end
        if cam.go and cam.go:call("get_Valid") ~= true then cam, C.view = {}, nil log.info("la camara 2 se fue con la escena") end
        if cam.fail or not cam.go and (C.n < (C.wait or 0) or not rays_off()) then return end
        if not cam.go then
            cam.mode = C.mode
            local ok, e = pcall(build, mgo, mcam)
            if not ok then
                cam.fail = true
                log.info("ERROR camara 2: " .. tostring(e))
                log.info("@" .. C.T("The second camera could not be made. Please report it and attach the log.", "No se pudo armar la segunda cámara. Por favor, avisá y adjuntá el informe."))
                if cam.go then cam.go:call("set_DrawSelf", false) end
                return
            end
        end
        if not cam.mro then cam.mgo, cam.mcam, cam.mro = mgo:add_ref(), mcam:add_ref(), mro:add_ref() end
        local id = mro:call("get_RenderOutputID")
        if id ~= 1 then
            if not C.id0 then C.id0 = id log.info("salida original de la camara principal: " .. tostring(id)) end
            mro:call("set_RenderOutputID", 1)
        end
        if mro:call("get_Region"):get_field("r") > 0.6 then mro:call("set_Region", rect(0, 0, 0.5, 1)) end
        cam.c:call("set_NearClipPlane", mcam:call("get_NearClipPlane")) cam.c:call("set_FarClipPlane", mcam:call("get_FarClipPlane"))
        cam.fov = lens(mcam:call("get_FOV"), C.p1:call("get_IsHold") == true or C.p1:call("get_IsJack") == true)
        if not cam.on or C.n % 60 == 0 then try("interfaces", interfaces) end
        C.shape()
        if cam.tone and C.n % 10 == 0 then try("tonos", follow, cam.tone[1], cam.tone[2]) end
        if not cam.on then
            cam.on, C.view, cam.since = true, 0.5, C.n
            cam.ro:call("set_Region", rect(0.5, 0, 1, 1))
            cam.go:call("set_DrawSelf", true)
            log.info("pantalla dividida, imagen " .. C.mode .. ": " .. MODES[C.mode][1])
            cam.show = C.n + 40
        end
        if cam.show and C.n > cam.show then cam.show = nil numbers("camara 1", mcam, mro) numbers("camara 2", cam.c, cam.ro) end
    elseif cam.go then
        cam.on, C.view = false, nil
        local _, _, mro = main_camera()
        if mro then whole(mro) end
        if cam.go:call("get_Valid") == true then cam.ro:call("set_Region", rect(0, 0, 0, 0)) cam.go:call("set_DrawSelf", false) end
        log.info("pantalla completa")
        if cam.go:call("get_Valid") == true then sdk.find_type_definition("via.GameObject"):get_method("destroy"):call(nil, cam.go) end
        cam = {}
        C.wait = C.n + 30
    end
end
-- Si hay una pared entre el personaje y su camara, la camara se acerca. Usa el mismo rayo con el que el personaje mira las paredes.
local wall = { k = 1 }
local function free_part(x, y, z, dx, dy, dz)   -- que parte del brazo de la camara esta libre, de 0 a 1
    if wall.off then return 1 end
    local ok, e = pcall(function()
        if not wall.filter then
            local h = single("camera.CameraSystem"):get_field("AsyncCastHandleTerrain")    -- el filtro de escenario de la camara del jugador 1
            local f = h and h:get_field("_FilterInfo")
            wall.filter = f and f:add_ref()
            if f then log.info(string.format("filtro de paredes: capa %s, mascara %x", tostring(f:call("get_Layer")), f:call("get_MaskBits")))
            elseif C.n > (wall.told or 600) then wall.told = math.huge log.info("sin filtro de paredes") end
        end
        local w = wall.filter and C.p2 and C.p2:call("get_WallHitChecker")
        if not w then return 1 end
        local l = sqrt(dx * dx + dy * dy + dz * dz)
        local m = (l + 0.2) / l
        local h = w:call("castRay(via.vec3, via.vec3, via.physics.FilterInfo)", Vector3f.new(x, y, z), Vector3f.new(x + dx * m, y + dy * m, z + dz * m), wall.filter)
        if not h then return 1 end
        local q = h:get_field("Position")
        local d = sqrt((q.x - x) ^ 2 + (q.y - y) ^ 2 + (q.z - z) ^ 2)
        if (wall.n or 0) < 8 and C.n > (wall.t or 0) then wall.n, wall.t = (wall.n or 0) + 1, C.n + 120 log.info(string.format("pared a %.2f m de %.2f", d, l)) end
        return max(0.15, min(1, (d - 0.2) / l))
    end)
    if ok then return e end
    wall.off = true
    log.info("camara sin control de paredes: " .. tostring(e))
    return 1
end
local function aim_camera()
    if not cam.on or not C.tr2 then return end
    if not C.sign then                          -- hacia donde mira una camara: se compara con la del jugador 1
        local go = main_camera()
        if not go then return end
        local d, z = single("camera.CameraSystem"):call("get_CameraDirection"), go:call("get_Transform"):call("get_AxisZ")
        local k = d.x * z.x + d.y * z.y + d.z * z.z
        C.sign = k > 0 and 1 or -1
        log.info(string.format("la camara mira hacia %s Z (%.2f)", C.sign > 0 and "+" or "-", k))
    end
    if not C.yaw then
        local d = single("camera.CameraSystem"):call("get_CameraDirection")
        C.yaw, C.pitch = math.atan(d.x, d.z), -0.12
    end
    local p = C.tr2:call("get_Position")
    local want = C.hold and 1.05 or 2.1
    C.dist = (C.dist or want) + (want - (C.dist or want)) * 0.18
    local cp = cos(C.pitch)
    local fx, fy, fz = sin(C.yaw) * cp, sin(C.pitch), cos(C.yaw) * cp
    local rx, rz = -cos(C.yaw), sin(C.yaw)
    local side = 0.42
    local dx, dy, dz = rx * side - fx * C.dist, -fy * C.dist, rz * side - fz * C.dist
    local k = free_part(p.x, p.y + 1.5, p.z, dx, dy, dz)
    wall.k = k < wall.k and k or wall.k + (k - wall.k) * 0.12    -- se acerca de golpe y se aleja despacio
    C.view2 = { x = p.x + dx * wall.k, y = p.y + 1.5 + dy * wall.k, z = p.z + dz * wall.k, fx = fx, fy = fy, fz = fz }
    local v, e = C.view2, C.shake_step()
    if e then                                   -- el temblor del tiro mueve lo que se ve, no a donde apunta
        v = { x = v.x + rx * e[1] + fx * e[3], y = v.y + e[2] + fy * e[3], z = v.z + rz * e[1] + fz * e[3] }
        local yaw, pitch = C.yaw + e[5], C.pitch + e[4]
        fx, fy, fz = sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)
    end
    cam.tr:call("set_Position", Vector3f.new(v.x, v.y, v.z))
    local zx, zy, zz = fx * C.sign, fy * C.sign, fz * C.sign
    local a, b = math.atan(zx, zz) / 2, -math.asin(max(-1, min(1, zy))) / 2
    cam.tr:call("set_Rotation", Quaternion.new(cos(a) * cos(b), cos(a) * sin(b), sin(a) * cos(b), -sin(a) * sin(b)))
    C.fov2 = cam.fov
    if cam.fov then cam.c:call("set_FOV", cam.fov) end
end

---------------------------------------------------------------- pies
-- Los pies se apoyan con via.motion.IkLeg: tira rayos al suelo y los sube a lo que toca. El juego ajusta distinto a un
-- acompanante, que se ve de lejos, y al jugador. Se anotan las diferencias y al jugador 2 se le ponen los ajustes del 1.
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
local function other(from, to, tag)             -- anota en que se diferencian dos componentes iguales
    local d = {}
    for _, a in ipairs(settings(from:get_type_definition())) do
        local v, w = a[1]:call(from), a[1]:call(to)
        local n = a[1]:get_name():gsub("^get_?", "")
        if type(v) ~= "userdata" or n:find("Filter$") then
            if not near(v, w) then d[#d + 1] = n .. " " .. show(v) .. "/" .. show(w) end
        end
    end
    if #d == 0 then log.info(tag .. ": iguales en los dos jugadores") end
    for i = 1, #d, 8 do log.info(tag .. ", jugador 1/jugador 2: " .. table.concat(d, ", ", i, min(i + 7, #d))) end
end
local function feet()
    if not C.p2 or C.p2:call("get_isStarted") ~= true then return end
    local a, b = C.p1:call("get_GameObject"), C.p2:call("get_GameObject")
    step.k = step.k + 1
    if step.k == 1 then
        for _, t in ipairs({ N .. "IkController", N .. "PressController" }) do
            local x, y = comp(a, t), comp(b, t)
            if x and y then try("pies", other, x, y, t) end
        end
    end
    for _, t in ipairs(LEGS) do
        local x, y = comp(a, t), comp(b, t)
        if step.k == 1 then log.info(string.format("%s: jugador 1 %s, jugador 2 %s", t, tostring(x ~= nil), tostring(y ~= nil))) end
        if x and y then
            local first, k = not step[t], 0
            if first then step[t] = true other(x, y, t) end
            for _, s in ipairs(settings(x:get_type_definition())) do
                local n = s[1]:get_name():gsub("^get_?", "")
                if FEET[n] and (first or not n:find("Filter$")) then
                    local v = s[1]:call(x)
                    -- la distancia se mide desde la camara del jugador 1
                    if n == "RayCastSkipByDistance" then v = false end
                    if v ~= nil and not near(v, s[1]:call(y)) then s[2]:call(y, v) k = k + 1 end
                end
            end
            if k > 0 and (step.told or 0) < 6 then step.told = (step.told or 0) + 1 log.info("ajustes de los pies pasados al jugador 2: " .. k) end
        end
        if t == LEGS[1] then step.legs = { x and x:add_ref(), y and y:add_ref() } end
    end
end
-- Para el informe: cuanto suben los pies sobre el lugar donde esta parado y cual es el salto mas brusco de un cuadro a otro.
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
            log.info(string.format("pies en 15 s: jugador 1 altura %.2f m, salto %.3f, bruscos %d; jugador 2 altura %.2f m, salto %.3f, bruscos %d", a.high, a.jump, a.n, b.high, b.jump, b.n))
            for _, m in ipairs({ a, b }) do m.high, m.jump, m.n = 0, 0, 0 end
        end
    end
end

---------------------------------------------------------------- oido
-- El juego escucha desde un solo lugar, la camara del jugador 1: el arma del jugador 2 suena lejos, de un costado o tapada
-- por una pared. Con la pantalla dividida se escucha desde un punto entre las dos camaras, sin alejarse mucho de la 1.
local EAR = N .. "SoundListenerController"
local AWAY = 3                                  -- metros, como maximo
local ear = { list = {}, x = 0, y = 0, z = 0 }
local function find_ears()                      -- hay varios componentes de estos y no se sabe cual manda: se mueven todos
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
                log.info(string.format("oido %d: %s, tipo %s, escucha %s, lugar %.1f %.1f %.1f, activo %s", #ear.list, tostring(go:call("get_Name")), tostring(c:get_field("ListenerType")),
                    tostring(w and w:call("getListenerIndex") or nil), p.x, p.y, p.z, tostring(c:call("get_Enabled"))))
            end
        end
    end
    if #ear.list == 0 and not ear.told then ear.told = true log.info("oido: no encuentro un lugar de escucha propio, no lo muevo") end
end
local function shift(ax, ay, az, bx, by, bz)     -- desde a hacia b: la mitad del camino, con un tope
    local x, y, z = bx - ax, by - ay, bz - az
    local d = sqrt(x * x + y * y + z * z)
    local k = d > 0 and min(0.5, AWAY / d) or 0
    return x * k, y * k, z * k
end
local function hear(e, v)
    local p = e.tr:call("get_Position")
    local base, l = { x = p.x, y = p.y, z = p.z }, e.last
    -- si el juego no lo movio en este cuadro, lo que se lee es lo que se puso en el anterior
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
    if #ear.list > 0 and gun.shots ~= ear.shots and (ear.logs or 0) < 12 and C.n - (ear.at or -99) > 30 and gun.arm then
        ear.shots, ear.at, ear.logs = gun.shots, C.n, (ear.logs or 0) + 1
        local g = gun.arm:call("get_GameObject"):call("get_Transform"):call("get_Position")
        local d = {}
        for i, e in ipairs(ear.list) do d[i] = string.format("%.1f", sqrt((g.x - e.last.x) ^ 2 + (g.y - e.last.y) ^ 2 + (g.z - e.last.z) ^ 2)) end
        log.info("oido: el arma del jugador 2 suena a " .. table.concat(d, ", ") .. " m")
    end
end

---------------------------------------------------------------- sonido de las armas
-- Las animaciones traen los sonidos del arma y WwiseWeaponMotionSequence los hace sonar en el arma principal, pero siempre en la
-- del jugador 1: getMainWeaponForMotionSequence no mira de quien es la animacion. Mientras corre el paso del jugador 2 se le
-- contesta con el arma del jugador 2.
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
    if voice.asked <= 12 then log.info("sonido de la animacion del jugador 2, cuadro " .. C.n .. ", con su arma " .. tostring(a ~= nil)) end
    return sdk.to_ptr(a and addr(a:call("get_GameObject")) or 0)
end)
sdk.hook(sdk.find_type_definition(FSM):get_method("getWeaponWwiseContainer"), function(args)
    thread.get_hook_storage().fsm = voice.fsm and sdk.to_int64(args[2]) == voice.fsm
end, function(ret)
    if not thread.get_hook_storage().fsm then return ret end
    local a = mine()
    return sdk.to_ptr(a and addr(a:call("get_ContainerApp")) or 0)
end)
local function noises(go)                       -- para el informe: que componentes de sonido tiene un objeto
    local t, all = {}, go:call("get_Components")
    for _, c in ipairs(all and all:get_elements() or {}) do
        local n = c:get_type_definition():get_full_name()
        if n:find("Wwise") then t[#t + 1] = n:match("[^.]+$") end
    end
    return table.concat(t, " ")
end
local function voices()                         -- una vez por segundo: de quien es cada componente
    if not C.p2 or not C.p1 or C.p2:call("get_isStarted") ~= true then voice.seq, voice.fsm = nil, nil return end
    local go = C.p2:call("get_GameObject")
    local s, f = comp(go, SEQ), comp(go, FSM)
    if voice.id ~= addr(go) then
        voice.id = addr(go)
        local a = C.p1:call("get_GameObject")
        log.info("sonido, jugador 1: " .. noises(a))
        log.info("sonido, jugador 2: " .. noises(go))
        if not s and comp(a, SEQ) then
            s = go:call("createComponent(System.Type)", sdk.typeof(SEQ))
            log.info("el jugador 2 no tenia el sonido de las animaciones del arma: agregado " .. tostring(s ~= nil))
        end
    end
    voice.seq, voice.fsm = s and addr(s), f and addr(f)
    local w = mine()
    if w and voice.arm ~= addr(w) then
        voice.arm = addr(w)
        log.info("sonido, arma del jugador 2: " .. noises(w:call("get_GameObject")) .. ", caja de sonidos " .. tostring(w:call("get_ContainerApp") ~= nil))
    end
end

---------------------------------------------------------------- ruido del disparo
-- El juego hace sonar el tiro mandando una etiqueta (grupo y nombre) a un componente del cuerpo, WwiseTagWeaponTrigger_v2, que la
-- busca en su tabla y suena en el arma. Los personajes del juego no lo traen. Se le agrega al jugador 2 con la tabla del jugador 1.
-- Si aun asi no le llega nada, se repite en cada tiro lo que se vio en los tiros del jugador 1.
local HAND, TAG = N .. "WwiseTagWeaponTrigger_v2", N .. "WwiseTagTrigger_v2"
local SHOT = "setTag(System.String, System.String, System.UInt32, System.UInt32)"
heard.at, heard.log, heard.know, heard.total, heard.shots1, heard.logs, heard.names, heard.last, heard.ids = {}, {}, {}, {}, 0, 0, {}, 0, {}
local WAY = { "la etiqueta del jugador 1", "el sonido del jugador 1", "el nombre en la tabla" }
local function text(v)
    v = type(v) == "userdata" and v:call("ToString()") or v
    return type(v) == "string" and v or nil
end
local function note(who, where, key, e)
    local l = heard.log
    e.n, e.who, e.where, e.key = C.n, who, where, key
    l[#l + 1] = e
    if #l > 60 then table.remove(l, 1) end
    if who == 1 and where ~= "cuerpo" then heard.total[key] = (heard.total[key] or 0) + 1 end
end
local function on_tag(args)
    local a = heard.at[sdk.to_int64(args[2])]
    if not a or heard.own then return end
    try("etiqueta", function()
        local g, n = sdk.to_int64(args[5]) & 0xFFFFFFFF, sdk.to_int64(args[6]) & 0xFFFFFFFF
        for h, i in pairs({ [g] = 3, [n] = 4 }) do
            if not heard.names[h] then heard.names[h] = text(sdk.to_managed_object(args[i])) end
        end
        local from = a.who == 1 and a.o:call("getTagHash", g) or 0
        note(a.who, a.where, "etiqueta " .. a.where .. " " .. (heard.names[g] or g) .. "=" .. (heard.names[n] or n), { g = g, name = n, from = from })
    end)
end
for _, t in ipairs({ HAND, TAG }) do sdk.hook(sdk.find_type_definition(t):get_method(SHOT), on_tag) end
sdk.hook(sdk.find_type_definition(N .. "WwiseContainerApp"):get_method("onTriggered"), function(args)
    local a = heard.at[sdk.to_int64(args[2])]
    if not a then return end
    try("sonido hecho", function()
        local r = obj(sdk.to_managed_object(args[4]))
        local id = r and r:call("get_TriggerId") or sdk.to_int64(args[5]) & 0xFFFFFFFF
        note(a.who, a.where, "sonido " .. a.where .. " " .. id, { id = id })
    end)
end)
local function rows(o, f)                       -- recorre la tabla de un componente
    each(o and obj(o:get_field("TagGroupList")), function(g)
        each(obj(g:get_field("TagTriggerList")), function(t) f(text(g:call("get_TagGroup")), t) end)
    end)
end
local function size(o) local l = o and obj(o:get_field("TagGroupList")) return l and l:call("get_Count") or 0 end
local function looks_shot(s)
    s = (s or ""):lower()
    return (s:find("shot") or s:find("shoot") or s:find("fire")) and not (s:find("empty") or s:find("dry") or s:find("end") or s:find("stop") or s:find("shell")) and true or false
end
local function describe(name, o)                -- para el informe: las filas que parecen de disparo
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
            some[#some + 1] = string.format("%s: %s>%s suena %s (%s)", tostring(g), tostring(from), tostring(to), tostring(tr), table.concat(cond, ", "))
        end
    end)
    log.info(string.format("tabla de %s: %d filas, %d de disparo", name, all, #some))
    for i = 1, #some, 3 do log.info("  " .. table.concat(some, " | ", i, math.min(#some, i + 2))) end
end
local function conditions(o)                    -- quien es y que arma lleva, segun el componente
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
local function mirror(from, to, ty1, ty2)       -- le pone al componente del jugador 2 las condiciones que le faltan
    local a, b = conditions(from), conditions(to)
    local w1, w2 = weapon_name(ty1), weapon_name(ty2)
    for g, n in pairs(a) do
        if w1 and w2 and n:upper() == w1 then n = n == w1 and w2 or w2:lower() end
        if b[g] == nil or (w2 and n:upper() == w2 and b[g] ~= n) then to:call("setCondition", g, n) end
    end
end
local function ears_on()                        -- una vez por segundo: que componentes mirar
    if not C.p2 or not C.p1 or C.p2:call("get_isStarted") ~= true then heard.at, heard.gun1, heard.hand = {}, nil, nil return end
    local at, g1, g2 = {}, C.p1:call("get_GameObject"), C.p2:call("get_GameObject")
    local function add(o, who, where) if obj(o) and not at[addr(o)] then at[addr(o)] = { who = who, where = where, o = o:add_ref() } end return obj(o) end
    local e1 = obj(C.p1:call("get_Equipment"))
    local w1, w2 = e1 and obj(e1:call("get_EquipWeapon")), mine()
    local h1, h2 = add(comp(g1, HAND), 1, "mano"), comp(g2, HAND)
    if h1 and not h2 and heard.made ~= addr(g2) then
        heard.made = addr(g2)
        h2 = obj(g2:call("createComponent(System.Type)", sdk.typeof(HAND)))
        if h2 then h2:set_field("UserDataList", h1:get_field("UserDataList")) end
        log.info("le agrego al jugador 2 la pieza que hace sonar los tiros: " .. tostring(h2 ~= nil))
    elseif h1 and h2 and size(h2) == 0 and size(h1) > 0 and (heard.loads or 0) < 3 then
        heard.loads = (heard.loads or 0) + 1
        h2:call("loadFromUserData")
    end
    add(h2, 2, "mano")
    heard.hand = obj(h2)
    add(comp(g1, TAG), 1, "cuerpo") add(comp(g1, N .. "WwiseContainerApp"), 1, "cuerpo")
    add(comp(g2, TAG), 2, "cuerpo") add(comp(g2, N .. "WwiseContainerApp"), 2, "cuerpo")
    local t1, t2
    if w1 then
        local g = w1:call("get_GameObject")
        t1 = add(comp(g, TAG), 1, "arma") add(comp(g, N .. "WwiseContainerApp"), 1, "arma")
    end
    if w2 then
        local g = w2:call("get_GameObject")
        t2 = add(comp(g, TAG), 2, "arma") add(comp(g, N .. "WwiseContainerApp"), 2, "arma")
    end
    heard.at, heard.gun1, heard.tag2 = at, w1 and addr(w1), t2
    local ty1, ty2 = C.p1:call("get_EquipWeaponType"), gun.ty
    if h1 and h2 and size(h2) > 0 then mirror(h1, h2, ty1, ty2) end
    if t1 and t2 then mirror(t1, t2, ty1, ty2) end
    if w2 and h2 and size(h2) > 0 and heard.seen ~= addr(w2) then
        heard.seen, heard.way, heard.tries, heard.pick, heard.good, heard.bad, heard.mute = addr(w2), nil, 0, nil, 0, 0, nil
        if not heard.shown then
            heard.shown = true
            describe("disparo del jugador 1", h1)
            describe("arma del jugador 1", t1)
        end
        describe("arma del jugador 2", t2)
        local _, a = conditions(h1) local _, b = conditions(h2) local _, c = conditions(t1) local _, d = conditions(t2)
        log.info("condiciones, cuerpo: " .. a .. " // " .. b)
        log.info("condiciones, arma: " .. c .. " // " .. d)
        log.info(string.format("pieza del jugador 2: %d grupos (el jugador 1 tiene %d), lista %s", size(h2), size(h1), tostring(h2:get_field("IsReady"))))
    end
end
local function learn()                          -- 4 cuadros despues de un tiro del jugador 1: que sono y que etiquetas hubo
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
    if heard.way == 3 and not heard.again then heard.again, heard.way = true, nil end     -- ya hay de donde copiar
    if heard.shots1 <= 4 then log.info("tiro " .. heard.shots1 .. " del jugador 1: " .. (#d > 0 and table.concat(d, ", ") or "no se vio ningun sonido")) end
end
local function known(kind)                      -- lo que acompana a casi todos los tiros del jugador 1 y casi nunca aparece solo
    local t = {}
    for key, k in pairs(heard.know) do
        local extra = (heard.total[key] or 0) - k.seen + 1
        if k.e[kind] and k.e.where ~= "cuerpo" and k.hits >= heard.shots1 * 0.6 and k.hits >= extra * 0.5 then t[#t + 1] = k.e end
    end
    table.sort(t, function(a, b) return a.n < b.n or a.n == b.n and a.key < b.key end)
    return t
end
local function box2() local w = mine() return w and obj(w:call("get_ContainerApp")) end
local function picked()                         -- ultimo recurso: un sonido de disparo que exista en el arma
    if heard.pick == nil then
        heard.pick = false
        local b = box2()
        for _, o in ipairs({ heard.tag2 or false, heard.hand or false }) do
            rows(o or nil, function(_, t)
                local n = text(t:call("get_TriggerName"))
                if not heard.pick and b and looks_shot(n) and b:call("exists(System.String)", n) == true then heard.pick = n end
            end)
        end
        log.info("sonido elegido de la tabla: " .. tostring(heard.pick))
    end
    return heard.pick
end
local PLAY = {
    function()
        local done = {}
        for _, e in ipairs(known("g")) do
            local o = e.where == "mano" and heard.hand or e.where == "arma" and heard.tag2 or nil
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
            if b and e.where == "arma" and b:call("exists(System.UInt32)", e.id) == true then b:call("trigger(System.UInt32)", e.id) done[#done + 1] = e.key end
        end
        return done
    end,
    function()
        local n, b = picked(), box2()
        if n and b then b:call("trigger(System.String)", n) return { n } end
        return {}
    end,
}
local function since(n, where, kind)            -- cuanto hubo del jugador 2 desde ese cuadro
    local k, d = 0, {}
    for _, e in ipairs(heard.log) do
        if e.who == 2 and e.n >= n and e[kind] and (not where or e.where == where) then k = k + 1 d[#d + 1] = e.key end
    end
    return k, d
end
local function natural(n)                       -- si al tiro del jugador 2 le llego lo mismo que a los del jugador 1
    local want = known("g")
    if #want == 0 then return since(n, "arma", "id") > 0 end
    for _, w in ipairs(want) do
        local ok = false
        for _, e in ipairs(heard.log) do ok = ok or e.who == 2 and e.n >= n and e.key == w.key end
        if not ok then return false end
    end
    return since(n, "arma", "id") > 0 or not heard.works
end
local function play()
    local way = heard.way or 1
    while way <= #PLAY do
        heard.own = true
        local ok, d = pcall(PLAY[way])
        heard.own = nil
        if not ok then log.info("ERROR ruido: " .. tostring(d)) d = {} end
        if #d > 0 then
            heard.way, heard.asked = way, C.n
            if heard.said ~= way then heard.said = way log.info("ruido del tiro con " .. WAY[way] .. ": " .. table.concat(d, ", ")) end
            return
        end
        way = way + 1
    end
end
local function bang()                           -- cada cuadro
    if not C.p2 or not gun.ok then return end
    learn()
    if heard.shots1 > 0 and not heard.works and #known("id") > 0 then heard.works = true end      -- los avisos de sonido andan
    if heard.asked and C.n >= heard.asked + 3 then                     -- el pedido, sono?
        local _, d = since(heard.asked, "arma", "id")
        local new = false
        for _, k in ipairs(d) do new = new or not heard.ids[k] end
        heard.asked, heard.tries = nil, new and 0 or (heard.tries or 0) + 1
        if heard.logs < 8 then heard.logs = heard.logs + 1 log.info("ruido del tiro: despues de pedirlo sono " .. (#d > 0 and table.concat(d, ", ") or "nada")) end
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
            log.info(string.format("tiro del jugador 2, %s: %s", ok and "suena solo" or "falta el ruido", table.concat(a, ", ") .. " / " .. table.concat(b, ", ")))
        end
        if ok then heard.good, heard.bad = (heard.good or 0) + 1, 0
        else
            for _, k in ipairs(b) do heard.ids[k] = true end
            heard.bad = (heard.bad or 0) + 1
            if heard.shots1 > 0 or heard.bad >= 6 then heard.mute = heard.bad >= 2 play() end
        end
    end
end

---------------------------------------------------------------- a quien persiguen
-- Los enemigos solo miran al jugador 1: el sensor de vista del juego no revisa a los acompanantes, y en algunas partes se los
-- obliga a buscarlo. Aca cada uno persigue al jugador que tiene mas cerca. Los pedidos del juego de buscar al jugador 1 que le
-- llegan a un enemigo asignado al jugador 2 se cambian de destino.
local SIGHT, DAMAGE = 5, 2
local BAN, LET = "<PlayerRestrictArea>k__BackingField", "<PlayerLimitedArea>k__BackingField"
local hunt = { list = {}, k = 0, logs = 0 }
-- El juego solo deja atacar a los enemigos que estan en la misma zona del mapa que el jugador 1: en cada cuadro les pone o les
-- saca una marca (EnemyDefine.ConditionStateBitFlag.SAME_AREA). A los que persiguen al jugador 2 se les deja siempre puesta.
-- Tambien les prohibe moverse segun la zona del jugador 1 (EnemyAreaRestriction) y los hace pensar menos cuanto mas lejos lo
-- tienen (EnemyDefine.LOD). Para los que van por el jugador 2 esas dos cosas tampoco dependen de donde esta el 1.
-- Ademas la lejania decide cada cuantos cuadros se anima un enemigo: los que estan lejos del jugador 1 se ven a los saltos. A
-- los que tiene cerca el jugador 2 (hunt.lod) se los atiende siempre como si estuvieran al lado, persigan a quien persigan.
hunt.on2, hunt.zone, hunt.lod = {}, {}, {}
hunt.FLUID = 62                                 -- metros: un poco mas que lo que se puede alejar el jugador 2 (C.stay_setup)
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
local function told_hunt(s) if hunt.logs < 30 then hunt.logs = hunt.logs + 1 log.info(s) end end
sdk.hook(sdk.find_type_definition(N .. "EnemyHateController"):get_method("find"), function(args)
    local h = hunt.list[sdk.to_int64(args[2])]
    if not h or hunt.own or not hunt.g1 then return end
    local who, why = sdk.to_int64(args[3]), sdk.to_int64(args[4]) & 0xFF
    if why == DAMAGE then                       -- el que le pega se lleva la atencion por un rato
        local to = who == hunt.a1 and 1 or who == hunt.a2 and 2 or nil
        if to then h.want, h.lock = to, C.n + 240 end
    elseif h.who == 2 and who == hunt.a1 then
        hunt.turned = (hunt.turned or 0) + 1
        args[3] = sdk.to_ptr(hunt.a2)
    end
end)
local function choose(h, d1, d2, seen)          -- a cual de los dos: el mas cercano, sin cambiar a cada rato
    if C.down then return 1 end                 -- caido no lo persigue nadie
    if h.lock and C.n < h.lock then return h.want end
    if h.who == 2 then return (d2 > 26 or d1 < d2 * 0.7) and 1 or 2 end
    return d2 < 22 and d2 < d1 * 0.8 and seen() and 2 or 1
end
local function hunting()                        -- cada 10 cuadros, un tercio de los enemigos por vez
    if not C.p2 or not C.p1 or C.p2:call("get_isStarted") ~= true then hunt.g1, hunt.list, hunt.on2, hunt.zone, hunt.lod = nil, {}, {}, {}, {} return end
    local g1, g2 = C.p1:call("get_GameObject"), C.p2:call("get_GameObject")
    hunt.g1, hunt.g2, hunt.a1, hunt.a2 = g1:add_ref(), g2:add_ref(), addr(g1), addr(g2)
    local a, b = g1:call("get_Transform"):call("get_Position"), C.tr2:call("get_Position")
    local busy1, busy2 = C.p1:call("get_IsJack") == true, C.p2:call("get_IsJack") == true
    hunt.k = (hunt.k + 1) % 3
    local on2, all, fluid = 0, 0, 0
    local live = {}
    each(single("EnemyManager"):call("get_ActiveEnemyList"), function(e, i)
        local hc = obj(e:call("get_HateController"))
        if not hc or e:call("get_IsLive") ~= true then return end
        local id = addr(hc)
        local h = hunt.list[id]
        if not h then
            local t = obj(e:call("get_Think"))
            local kind = t and t:get_type_definition():get_full_name() or ""
            h = { who = 1, kind = kind:match("[^.]+$") or "?", boss = kind:find("Em[79]%d%d%d") ~= nil }     -- Nemesis y los jefes siguen con el jugador 1
            h.flags = obj(e:call("get_ConditionFlagsField")) h.flags = h.flags and h.flags:add_ref()
            h.e = addr(e)
            hunt.list[id] = h
            if not h.boss then
                hunt.on2[h.e] = h
                h.area = t and obj(t:call("get_AreaRestricter")) or nil
                if h.area then h.area = h.area:add_ref() h.z = addr(h.area) hunt.zone[h.z] = h end
            end
        end
        live[id], all = true, all + 1
        if h.who == 2 then on2 = on2 + 1 end
        local tr = e:call("get_GameObject"):call("get_Transform")
        local p = tr:call("get_Position")
        hunt.lod[h.e] = (p.x - b.x) ^ 2 + (p.y - b.y) ^ 2 + (p.z - b.z) ^ 2 < hunt.FLUID ^ 2 and h or nil
        if hunt.lod[h.e] then fluid = fluid + 1 end
        if h.boss or i % 3 ~= hunt.k then return end
        if abs(p.y - b.y) > 2.5 and h.who == 1 then return end
        local d1, d2 = sqrt((p.x - a.x) ^ 2 + (p.z - a.z) ^ 2), sqrt((p.x - b.x) ^ 2 + (p.z - b.z) ^ 2)
        if (busy1 and d1 < 2) or (busy2 and d2 < 2) then return end      -- en medio de un agarre no se toca nada
        local awake = hc:call("get_IsFindTarget") == true
        local why = "elige al 1"
        local want = choose(h, d1, d2, function()
            local z = tr:call("get_AxisZ")
            local front = ((b.x - p.x) * z.x + (b.z - p.z) * z.z) / max(0.1, d2)
            if not awake then                   -- lo nota si lo tiene al lado, si lo ve, o si lo oye: trotando o a los tiros
                local ear = C.n - (C.shot_at or -999) < 90 and 15 or C.order == 8 and 6 or 3
                if d2 > ear and (front < 0.2 or d2 > 15) then why = string.format("no lo nota, de frente %.1f", front) return false end
                if d2 <= 1.8 then return true end
            end
            local x, y, dz = b.x - p.x, b.y - p.y, b.z - p.z
            if free_part(p.x, p.y + 1.4, p.z, x, y, dz) >= 0.85 or free_part(p.x, p.y + 1.7, p.z, x, y, dz) >= 0.85 then return true end
            why = "hay algo en el medio"
            return false
        end)
        if d2 < 9 and C.n >= (h.told or 0) and (hunt.near or 0) < 60 then       -- para el informe: por que no reacciona el que esta cerca
            hunt.near, h.told = (hunt.near or 0) + 1, C.n + 600
            local r = h.area
            log.info(string.format("cerca del jugador 2: %s a %.1f m (al 1 %.1f), va por el %d%s, busca %s, marcas %x, lejania %s, en su lugar %s, zona %s/%s/%s/%s", h.kind, d2, d1, want, want == 1 and " porque " .. why or "",
                tostring(awake), h.flags and h.flags:read_dword(0x10) or 0, tostring(e:call("get_LOD")), tostring(e:call("get_IsInsideTerritory")), tostring(r and r:call("get_EnemyRestrictArea")), tostring(r and r:call("get_EnemyLimitedArea")),
                tostring(r and r:get_field(BAN)), tostring(r and r:get_field(LET))))
        end
        if want == h.who and (want == 1 or C.n < (h.again or 0)) then return end
        hunt.own = true
        local ok, err = pcall(function()
            hc:call("find", want == 2 and g2 or g1, SIGHT)
            if want ~= h.who then hc:call("lose", want == 2 and g1 or g2) end
        end)
        hunt.own = nil
        if not ok then error(err) end
        h.again = C.n + 60
        if want ~= h.who then
            told_hunt(string.format("%s persigue al jugador %d: a %.1f m del 1 y %.1f m del 2, ya buscaba %s", h.kind, want, d1, d2, tostring(awake)))
            h.who = want
        end
    end)
    for id, h in pairs(hunt.list) do if not live[id] then hunt.list[id] = nil if hunt.lod[h.e] == h then hunt.lod[h.e] = nil end if hunt.on2[h.e] == h then hunt.on2[h.e] = nil end if h.z and hunt.zone[h.z] == h then hunt.zone[h.z] = nil end end end
    if C.n % 600 < 10 and all > 0 and (hunt.sums or 0) < 60 then
        hunt.sums = (hunt.sums or 0) + 1
        log.info(string.format("enemigos: %d, detras del jugador 2 %d, pedidos desviados %d, marcas de zona puestas %d, zonas liberadas %d, fluidos %d", all, on2, hunt.turned or 0, hunt.marked or 0, hunt.freed or 0, fluid))
    end
end
local function free_grab()                      -- si un agarre al jugador 2 no termina solo, se lo suelta
    if not C.p2 or C.p2:call("get_IsJackFromEnemy") ~= true then hunt.held = nil return end
    hunt.held = hunt.held or C.n
    if C.n - hunt.held < (C.down and 30 or 360) then return end
    hunt.held = C.n
    local j = obj(C.p2:call("get_JackDominator"))
    told_hunt("el agarre del jugador 2 dura demasiado: lo suelto, " .. tostring(j ~= nil))
    if j then j:call("rejectSelf") end
end
-- Al que esta agarrado lo puede salvar el otro a los tiros: el juego no lo tiene porque juega uno solo, y el enemigo no suelta.
-- Con escopeta, magnum o lanzagranadas alcanza un tiro; con pistola van tres y con rifle cinco. A los jefes
-- la pistola no los mueve: hacen falta dos tiros de un arma fuerte, diez de rifle o una explosion.
do
    local HEAVY = { [1] = 2, [2] = 10, [3] = 2, [4] = 1, [5] = 2, [6] = 10, [7] = 1, [8] = 10, [10] = 1, [15] = 1 }    -- granadas (10) y barriles (15): uno
    local NEED = { [0] = 3, [2] = 5 }           -- por EquipmentDefine.WeaponCategory: pistola y automaticas; las demas, uno
    local held = {}
    function C.rescue()                         -- cada cuadro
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
                        -- la explosion de un barril o de una granada llega con otra arma en la mano: a un jefe se la reconoce por el dano
                        local need = NEED[cat] or 1
                        if s.boss then need = s.hp - now >= 400 and 1 or HEAVY[cat] or math.huge end
                        s.n, s.sum = s.n + 1, s.sum + 1 / need
                        if s.sum > 0.99 and not s.done then
                            s.done = true
                            told_hunt(string.format("al jugador %d lo salvan a los tiros: %d, vida del enemigo %s%s", i, s.n, tostring(now), s.boss and ", era un jefe" or ""))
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

---------------------------------------------------------------- punteria del jugador 1
-- El juego no deja apuntar cuando el jugador tiene delante a un companero: tira un rayo desde la camara y, si toca un
-- objeto con AimCandidate marcado "no apuntar", baja el arma. Al jugador 2 se le saca esa marca y a los demas no.
local let_aim
do
    local aim = { logs = 0 }
    local HOLD = 64                                 -- InputDefine.Kind.HOLD
    local IS_ON = sdk.find_type_definition(N .. "InputSystem"):get_method("isOn(" .. N .. "InputDefine.Kind)")
    local function told_aim(s) if aim.logs < 30 then aim.logs = aim.logs + 1 log.info(s) end end
    local function unmark(c, how)
        if not c or c:call("get_IsForbidAim") ~= true then return false end
        c:call("set_IsForbidAim", false)
        told_aim("el jugador 2 ya no le baja el arma al jugador 1: " .. how)
        return true
    end
    function let_aim()                        -- cada 5 cuadros
        local g1, g2 = C.p1:call("get_GameObject"), C.p2:call("get_GameObject")
        unmark(comp(g2, N .. "AimCandidate"), "marca propia")
        local f = obj(C.p1:call("get_ForbidAimController"))
        local no = f ~= nil and f:call("get_IsForbid") == true
        local a, b = g1:call("get_Transform"):call("get_Position"), C.tr2:call("get_Position")
        if no then
            local w = obj(f:get_field("ForbitCheckAim"))
            local t = w and obj(w:call("get_TargetGameObject"))
            local mine = false
            if t then
                local up = t:call("get_Transform")
                for _ = 1, 8 do                     -- la marca puede estar en una parte del cuerpo
                    if not up then break end
                    if addr(up:call("get_GameObject")) == addr(g2) then mine = true break end
                    up = obj(up:call("get_Parent"))
                end
            end
            if mine then unmark(obj(w:call("get_TargetAimCandidate")), "marca en una parte del cuerpo") end
            if not aim.no then told_aim(string.format("el juego no deja apuntar al jugador 1: delante tiene %s, es el jugador 2 %s, distancia %.1f m",
                t and tostring(t:call("get_Name")) or "?", tostring(mine), sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2))) end
        end
        aim.no = no
        -- si aprieta L2 y no apunta, se anota por que
        local press = IS_ON ~= nil and IS_ON:call(nil, HOLD) == true
        aim.wait = press and C.p1:call("get_IsHold") ~= true and (aim.wait or 0) + 1 or 0
        if aim.wait == 8 then
            local eq = obj(C.p1:call("get_Equipment"))
            told_aim(string.format("L2 del jugador 1 sin apuntar: arma %s, puede apuntar %s, prohibido %s, cambia de arma %s, atrapado %s, jugador 2 a %.1f m", tostring(C.p1:call("get_EquipWeaponType")),
                tostring(eq and eq:call("get_EnabledHoldMainWeapon")), tostring(no), tostring(C.p1:call("get_IsChangeWeapon")), tostring(C.p1:call("get_IsJack")), sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)))
        end
    end
end

---------------------------------------------------------------- vida del jugador 2
-- El juego nunca le baja la vida a un acompanante: los golpes solo le mueven el cuerpo. La vida se lleva aca, con el dano
-- que trae cada golpe, y la del juego queda siempre llena para que ningun ataque lo mate ni termine la partida.
local FALL_HP, RAISE, ALONE, SAFE = 100, 150, 2400, 120     -- vida del juego mientras esta caido; cuadros para levantarlo, para pararse solo y sin dano al pararse
local life = { hit = 0, logs = 0 }
C.life = life
local function told_life(s) if life.logs < 40 then life.logs = life.logs + 1 log.info(s) end end
local function same_side(info)                  -- los tiros del jugador 1 y los propios no le hacen nada
    local who = addr(obj(info:call("get_AttackOwnerObject")))
    return who ~= 0 and (who == addr(C.p1 and C.p1:call("get_GameObject")) or who == addr(C.p2:call("get_GameObject")))
end
function life.on_hit(args)
    if not life.me or not C.p2 or sdk.to_int64(args[2]) ~= life.me then return end
    return try("golpe al jugador 2", function()
        local info = obj(sdk.to_managed_object(args[3]))
        if not info then return end
        if C.down or C.n < (life.safe or 0) or same_side(info) then return sdk.PreHookResult.SKIP_ORIGINAL end
        local d = abs(info:call("get_Damage"))
        if d == 0 then d = abs(info:call("get_OriginalDamage")) end
        life.hit, life.last = life.hit + d, C.n
        told_life(string.format("golpe al jugador 2: %d, mortal %s, atrapado %s", d, tostring(info:call("get_IsKill")), tostring(C.p2:call("get_IsJack"))))
    end)
end
sdk.hook(sdk.find_type_definition(NPC):get_method("onHitDamage"), life.on_hit)
-- Un ataque que "mataria" cambia la escena del agarre por la de la muerte: para el jugador 2 nunca mata.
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
    h:call("set_Invincible", false)
    told_life(string.format("vida del jugador 2: %d", life.full))
end
local function life_step()                      -- cada cuadro
    if not C.p2 or C.menu or C.p2:call("get_isStarted") ~= true then return end
    local h = obj(C.p2:call("get_HitPointController"))
    if not h then return end
    if life.me ~= addr(C.p2) or life.hp_addr ~= addr(h) then return life_new(h) end
    -- lo que el juego si le baja (fuego, veneno) tambien cuenta, sin sumarlo dos veces
    local loss = max(life.hit, life.base - h:call("get_CurrentHitPoint"))
    life.hit = 0
    local easy = __session and __session.wound      -- cuanto le sacan los golpes, segun el menu
    local grab = C.p2:call("get_IsJackFromEnemy") == true
    if C.down then life.grab = nil          -- lo que pasa mientras esta caido no se le cobra al levantarse
    elseif grab then life.grab = life.grab or max(C.n, life.safe)
    elseif life.grab then
        if C.n - life.grab > 90 and (life.last or -1) < life.grab and loss <= 0 then loss = floor(life.full / 6) told_life("agarre sin aviso de dano: le saco " .. loss) end
        life.grab = nil
    end
    if easy then loss = easy(loss) end
    if loss > 0 and not C.down and C.n >= life.safe then
        life.now = max(0, life.now - loss)
        if life.now == 0 then
            C.down, life.raise = C.n, 0
            told_life("el jugador 2 cayo")
        end
    end
    local h1 = C.p1:call("get_CurrentHitPoint")
    if life.heal and h1 - life.heal > 40 and not C.down and life.now < life.full then      -- lo que cura al jugador 1 cura a los dos
        life.now = min(life.full, life.now + h1 - life.heal)
        told_life(string.format("se curan los dos: +%d", h1 - life.heal))
    end
    life.heal = h1
    if C.down then
        local a, b = C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position"), C.tr2:call("get_Position")
        life.away = sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
        life.close = h1 > 0 and abs(a.y - b.y) < 1.5 and life.away < 2.2
        -- si un zombi agarra al jugador 1 mientras lo levanta, el avance espera; solo se pierde, despacio, si se aleja
        local held = C.p1:call("get_IsJack") == true
        if life.close and not held then life.raise = life.raise + 1
        elseif not life.close then life.raise = max(0, life.raise - 0.5) end
        if life.held ~= held and life.close then told_life(string.format("levantando al jugador 2: %d de %d, jugador 1 atrapado %s", floor(life.raise), RAISE, tostring(held))) end
        life.held = held
        local alone = C.n - C.down > ALONE
        if life.raise >= RAISE or alone then
            life.now, life.safe, C.down = floor(life.full * (alone and 0.3 or 0.5)), C.n + SAFE, nil
            told_life("el jugador 2 se levanto, " .. (alone and "solo" or "con ayuda"))
        end
    end
    life.base = C.down and min(FALL_HP, life.full) or life.full
    if h:call("get_CurrentHitPoint") ~= life.base then h:call("set_CurrentHitPoint", life.base) end
end
---------------------------------------------------------------- soltarse
-- El juego no le da al acompanante forma de soltarse. Con X varias veces se pide el mismo rechazo que usa el jugador, que
-- empuja al enemigo. Despues, y mientras esta caido, nadie lo puede agarrar por un rato.
do
    local NEED, FIRST, FREE = 8, 30, 120        -- veces que hay que apretar, cuadros minimos de agarre y cuadros sin otro agarre
    local X = 32 | 131072                       -- via.hid.GamePadButton RDown y Decide
    local f = { quiet = 0, logs = 0 }
    function C.struggle(down)                   -- cada cuadro, con los botones recien apretados
        local j = obj(C.p2:call("get_JackDominator"))
        if not j then C.fight = nil return end
        local on = C.p2:call("get_IsJackFromEnemy") == true
        if on and not C.down then
            f.t, f.n = f.t or C.n, (f.n or 0) + (down & X ~= 0 and 1 or 0)
            C.fight = min(1, f.n / NEED)
            if f.n >= NEED and C.n - f.t >= FIRST and C.n >= (f.again or 0) then
                f.again, f.quiet, life.safe = C.n + 30, C.n + FREE, max(life.safe or 0, C.n + FREE)
                f.logs = f.logs + 1
                if f.logs <= 15 then log.info(string.format("el jugador 2 se suelta a los %d cuadros", C.n - f.t)) end
                j:call("rejectSelf")
            end
        else f.t, f.n, f.again, C.fight = nil, nil, nil, nil end
        local quiet = C.down ~= nil or C.n < max(f.quiet, life.safe or 0)
        if quiet and not on then j:call("set_ForbitJack", true) f.set = true
        elseif f.set and not quiet then j:call("set_ForbitJack", false) f.set = nil end
    end
end

-- Lo que se ve encima del juego: el golpe, la caida, soltarse y los avisos. La vida se ve en el inventario y en la luz del control.
local hud = {}
local function hud_setup()       -- en una funcion aparte: Lua admite 200 locales por funcion
    local b2 = { hurt = 0 }
    local WHITE, AMBER, RED = 0xE0E0E0, 0x3CB4E6, 0x3838D8     -- azul, verde, rojo
    local function tone(c, a) return floor(max(0, min(1, a)) * 255) << 24 | c end
    local function words(s, x, y, c, a, px, mid)    -- texto con sombra; mid: centrado en x, o "der" para que termine ahi
        imgui.push_font_size(px)
        if mid then x = x - imgui.calc_text_size(s).x / (mid == "der" and 1 or 2) end
        draw.text(s, x + 2, y + 2, tone(0, a * 0.8))
        draw.text(s, x, y, tone(c, a))
        imgui.pop_font_size()
    end
    local function gauge(x, y, w, h, k, c, a)
        draw.filled_rect(x - 2, y - 2, w + 4, h + 4, tone(0, a * 0.65))
        if k > 0 then draw.filled_rect(x, y, w * min(1, k), h, tone(c, a)) end
    end
    local function wound(k)                     -- cuanto se nota el golpe que acaba de recibir el jugador 2
        if b2.k and k < b2.k - 0.001 then b2.hurt = 1 else b2.hurt = max(0, b2.hurt - 0.05) end
        b2.k = k
        return b2.hurt
    end
    local function edge(c, a)                   -- borde de color en la mitad del jugador 2, que se pierde hacia adentro
        for i = 0, 7 do
            local d, t = i * 12, tone(c, a * (1 - i / 8) ^ 2)
            draw.filled_rect(960 + d, d, 960 - 2 * d, 12, t) draw.filled_rect(960 + d, 1068 - d, 960 - 2 * d, 12, t)
            draw.filled_rect(960 + d, d + 12, 12, 1056 - 2 * d, t) draw.filled_rect(1908 - d, d + 12, 12, 1056 - 2 * d, t)
        end
    end
    -- La X para soltarse, con las medidas y los tiempos de la que el juego le muestra al jugador 1 (tomados del video): aro
    -- fino, avance grueso desde arriba y boton que late cada 10 cuadros. C.icon y C.icon_y son la escala y la altura de esa.
    local function button(x, y, k, a, beat)
        local h, px = (27 + 7 * (beat or 0)) * k, (37 + 3 * (beat or 0)) * k
        draw.ellipse(x, y, h, h, tone(0x484848, a * 0.7))
        draw.ellipse(x, y, h, h, tone(0xD8D8DC, a * 0.95), 1 - 2 / h)
        imgui.push_font_size(px)
        draw.text("X", x - imgui.calc_text_size("X").x * 0.75, y - 0.555 * px, tone(0xD8D8DC, a), 1.5)
        imgui.pop_font_size()
    end
    local function ring(x, y, k, a)             -- el circulo, con el mismo boton
        local h = 27 * k
        draw.ellipse(x, y, h, h, tone(0x484848, a * 0.7))
        draw.ellipse(x, y, h, h, tone(0xD8D8DC, a * 0.95), 1 - 2 / h)
        draw.ellipse(x, y, h * 0.56, h * 0.56, tone(0xD8D8DC, a), 1 - 3.4 / h)
    end
    local function square(x, y, k, a)           -- y el cuadrado
        local h, q = 27 * k, 12 * k
        draw.ellipse(x, y, h, h, tone(0x484848, a * 0.7))
        draw.ellipse(x, y, h, h, tone(0xD8D8DC, a * 0.95), 1 - 2 / h)
        local c = tone(0xD8D8DC, a)
        draw.filled_rect(x - q, y - q, 2 * q, 1.8, c) draw.filled_rect(x - q, y + q - 1.8, 2 * q, 1.8, c)
        draw.filled_rect(x - q, y - q + 1.8, 1.8, 2 * q - 3.6, c) draw.filled_rect(x + q - 1.8, y - q + 1.8, 1.8, 2 * q - 3.6, c)
    end
    local function mark(s, x, y, c, px, kx)         -- letra sin sombra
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
        words((k > 0 and C.T("%s is helping you up", "%s te levanta") or C.T("%s has to come next to you", "%s tiene que venir a tu lado")):format(name1), 1440, 530, WHITE, 0.9, 26, true)
        gauge(1290, 578, 300, 6, k, WHITE, 1)
        -- en la mitad del jugador 1, que es quien lo puede levantar
        words(life.close and C.T("HELPING %s UP", "LEVANTANDO A %s"):format(name2) or C.T("%s IS DOWN  %d m", "%s FUERA DE COMBATE  %d m"):format(name2, floor((life.away or 0) + 0.5)), 480, 150, life.close and WHITE or RED, 1, 28, true)
        if k > 0 or life.close then gauge(330, 192, 300, 6, k, WHITE, 1) end
    end
    local function cross()                          -- mira del jugador 2, en el centro de su mitad
        for _, m in ipairs({ { 1, 0 }, { 0, 0xF0F0F0 } }) do
            local o, c = m[1], tone(m[2], m[1] == 1 and 0.6 or 0.9)
            draw.filled_rect(1424 - o, 539 - o, 10 + 2 * o, 2 + 2 * o, c) draw.filled_rect(1446 - o, 539 - o, 10 + 2 * o, 2 + 2 * o, c)
            draw.filled_rect(1439 - o, 524 - o, 2 + 2 * o, 10 + 2 * o, c) draw.filled_rect(1439 - o, 546 - o, 2 + 2 * o, 10 + 2 * o, c)
        end
    end
    hud.life, hud.cross, hud.words, hud.button, hud.AMBER, hud.WHITE, hud.RED, hud.ring, hud.wide, hud.tone, hud.mark, hud.square = life_draw, cross, words, button, AMBER, WHITE, RED, ring, wide, tone, mark, square
end
hud_setup()

---------------------------------------------------------------- puertas
-- El jugador 2 abre las puertas empujandolas. El juego tiene requestForceOpen, el pedido con el que las abre el jugador 1: la
-- puerta se abre del todo sola. Las trabadas quedan como estan. El otro pedido, requestOpenFromNPC, le pone al personaje una
-- animacion que dirige el comportamiento de los companeros, que aca esta apagado.
C.door_setup = function()
    local DOOR = "offline.escape.gimmick.action.EsGimmickDoorBase"
    local REST, DELAY, OPEN, CLOSE = 1, 2, 3, 4     -- EsGimmickDoorBase.PeekedRoutine
    local PACE, PUSH = 0.033, 4                     -- cuanto se abre por cuadro (medio segundo en total), y cuadros empujando para pedirla
    local REACH, FAR, NEAR = 1.7, 50, 2.2           -- metros: del jugador 2 a la puerta para abrirla, del jugador 2 al 1, y hasta donde la tiene abierta
    local w = { list = {}, at = -1000, push = 0, calm = 0, told = 0 }
    local function told(s) if w.told < 40 then w.told = w.told + 1 log.info(s) end end
    local function name(d) local go = d:call("get_GameObject") return go and tostring(go:call("get_Name")) or "?" end
    local function part(d) local a = d:get_field("_PeekedWork") a = a and a:get_elements() return a and a[1] end
    local function state(d)
        local q = part(d)
        return string.format("paso %s, abierta %.2f, velocidad %.2f", tostring(d:get_field("_PeekedRno")), q and q:get_field("Value") or -1, q and q:get_field("Speed") or -1)
    end
    local function find()
        local sc = native("get_CurrentScene")
        local all, list = sc and sc:call("findComponents(System.Type)", sdk.typeof(DOOR)), {}
        for _, d in ipairs(all and all:get_elements() or {}) do
            local q = d:call("get_Center")
            if q then list[#list + 1] = { d = d:add_ref(), x = q.x, y = q.y, z = q.z } end
        end
        if #list ~= #w.list then told("puertas en la escena: " .. #list) end
        w.list = list
    end
    local function note(s) C.note = { s = s, t = C.n + 90 } end
    local function open(e, p, r)
        local d = e.d
        if d:call("get_Valid") ~= true or d:call("get_IsOpened") == true then return end
        local one = C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position")
        local away = sqrt((one.x - p.x) ^ 2 + (one.z - p.z) ^ 2)
        local side = d:call("calcSide(via.vec3)", p)
        local busy, asleep, locked = d:call("get_IsOccupied") == true, d:call("isSleepTrigger") == true, d:call("get_IsLocked") == true
        local latch, own = d:call("isValidTriggerUnlock", side) == true, d:get_field("_bCustomJackPremise") == true
        w.calm = C.n + 60
        local did = "no"
        if locked or latch then note(C.T("LOCKED", "CERRADA"))
        elseif away > FAR then note(C.T("%s IS FAR AWAY", "%s ESTÁ LEJOS"):format(C.name1 or C.T("PLAYER 1", "EL JUGADOR 1")))
        elseif not busy and not asleep and not own then
            did = tostring(d:call("requestForceOpen", side))
            w.now = { e = e, t = C.n }
        end
        told(string.format("puerta %s: a %.2f m, lado %s, trabada %s, cerrojo %s, ocupada %s, apagada %s, propia %s, jugador 1 a %.1f m, la abre: %s; %s", name(d), r, tostring(side), tostring(locked), tostring(latch),
            tostring(busy), tostring(asleep), tostring(own), away, did, state(d)))
    end
    -- El juego abre la puerta al ritmo con que la empuja el jugador 1, y al jugador 2 no lo ve: espera medio segundo, la abre
    -- cada vez mas despacio y a los tres segundos la cierra. Mientras el jugador 2 esta al lado se termina esa espera, se le da el
    -- ritmo y se pone en cero la cuenta para cerrarla. requestDoorOpenKeep renueva el contacto. Despues la cierra el juego.
    local function let_go(why)
        told(string.format("puerta %s: %s a los %d cuadros, %s", name(w.now.e.d), why, C.n - w.now.t, state(w.now.e.d)))
        w.now, w.calm = nil, C.n
    end
    local function follow()
        local n, d = w.now, w.now.e.d
        local t = C.n - n.t
        if d:call("get_Valid") ~= true then w.now = nil return end
        if t == 5 or t == 30 or t == 90 or t == 240 then told(string.format("puerta %s, a los %d cuadros: %s", name(d), t, state(d))) end
        local q, p = part(d), C.tr2:call("get_Position")
        local v, at = q and q:get_field("Value") or 1, d:get_field("_PeekedRno")
        if not n.full and v >= 0.8 then n.full = C.n told(string.format("puerta %s: abierta del todo a los %d cuadros", name(d), t)) end
        local near = (n.e.x - p.x) ^ 2 + (n.e.z - p.z) ^ 2 < NEAR * NEAR
        if not near and (n.full and C.n - n.full > 60 or not n.full and t > 60) then return let_go("la suelta") end
        if at == REST and v < 0.05 and t > 20 then return let_go("quedo cerrada, se puede volver a empujar") end
        d:call("requestDoorOpenKeep")
        if near then d:set_field("_TimerForceClose", 0.0) end
        if at == CLOSE and (n.back or 0) < 5 then
            n.back = (n.back or 0) + 1
            d:set_field("_PeekedRno", OPEN)
            told("puerta " .. name(d) .. ": se estaba cerrando, la vuelve a abrir")
            at = OPEN
        end
        if at == DELAY then
            local wait = d:get_field("_PeekedTimer")
            if wait then wait:set_field("_TransitTime", 999.0) end
        elseif at == OPEN and v < 1 then
            if d:get_field("_RequestedForceOpen") ~= true then d:set_field("_RequestedForceOpen", true) end
            local all = d:get_field("_PeekedWork")
            for _, one in ipairs(all and all:get_elements() or {}) do
                if one:get_field("Speed") < PACE then one:set_field("Speed", PACE) end
            end
        end
    end
    function C.doors()
        if not C.p2 or not C.tr2 or not C.p1 then return end
        if C.n - w.at >= 60 then w.at = C.n find() end
        if w.now then follow() end
        local v = C.dir
        if not v or C.down or C.menu or C.n < w.calm or C.p2:call("get_IsJack") == true then w.push = 0 return end
        local p, best, far = C.tr2:call("get_Position"), nil, REACH
        for _, e in ipairs(w.list) do
            local dx, dz = e.x - p.x, e.z - p.z
            local r = sqrt(dx * dx + dz * dz)
            if r < far and abs(e.y - p.y) < 2.5 and (dx * v.x + dz * v.z) > 0.4 * r then best, far = e, r end
        end
        if best and w.now and w.now.e.x == best.x and w.now.e.z == best.z then best = nil end      -- ya la esta abriendo
        w.push = best and w.push + 1 or 0
        if w.push >= PUSH then w.push = 0 open(best, p, far) end
    end
end
C.door_setup()
---------------------------------------------------------------- jugador 2 que no camina
-- Despues de una escena o de un cambio de zona el personaje puede quedar con restricciones de la historia: apunta y dispara
-- pero no acepta la orden de caminar. Se le sacan y, si no alcanza, se lo mueve a mano hasta que vuelva a caminar solo.
C.walk_setup = function()
    local WAIT, SPEED = 0.6, 2.5                    -- segundos sin moverse, y metros por segundo a mano
    local LAYERS = { 3, 4, 5, 6, 7 }                -- SurvivorDefine.Restriction.Layer: agarres, escena, encargado, interaccion y mecanismos
    local s = { bad = 0, logs = 0 }
    local function told(t) if s.logs < 24 then s.logs = s.logs + 1 log.info(t) end end
    local function get(o, m) local ok, v = pcall(function() return o:call(m) end) if ok then return v end end
    function C.loose(say)                           -- le saca lo que lo frena; con say, deja escrito como estaba
        local c = C.p2
        local w, r, j = get(c, "get_WallHitChecker"), get(c, "get_RestrictionCollector"), obj(get(c, "get_JackDominator"))
        if say then
            told(string.format("no camina: evento %s, espera de escena %s, choca %s, paredes %s, trotar %s, caminar %s, piso %s, restricciones %s, agarrado %s/%s; movimientos %s", tostring(get(c, "get_IsEvent")),
                tostring(get(c, "get_EventIdleNo")), tostring(get(c, "get_CharacterControllerEnabled")), tostring(w and get(w, "get_IsContact")), tostring(w and get(w, "get_PermitJog")), tostring(w and get(w, "get_PermitWalk")),
                tostring(get(c, "get_GroundFixerEnabled")), tostring(r and get(r, "get_MergedTarget")), tostring(get(c, "get_IsJack")), tostring(j and get(j, "get_JackedOrJacking")), moves()))
        end
        if C.p1 and C.p1:call("get_IsEvent") == true then return end     -- en plena escena manda el juego
        if get(c, "get_IsEvent") == true then c:call("setEventMode", false) end
        if (get(c, "get_EventIdleNo") or 0) ~= 0 then c:call("set_EventIdleNo", 0) end
        if r then for _, l in ipairs(LAYERS) do r:call("unregister(" .. N .. "SurvivorDefine.Restriction.Layer)", l) end end
        if get(c, "get_CharacterControllerEnabled") == false then c:call("set_CharacterControllerEnabled", true) end
        if get(c, "get_GroundFixerEnabled") == false then c:call("set_GroundFixerEnabled", true) end
        if j and get(c, "get_IsJackFromEnemy") ~= true and get(j, "get_JackedOrJacking") == true then j:call("rejectSelf") end
        if w then w:call("resetCondition") end
        s.from, s.bad, s.hand = nil, 0, nil
    end
    function C.walk(p, on, dt)                      -- cada cuadro; on: la palanca pide caminar
        if not on then s.from, s.hand = nil, nil return end
        local goes = C.p2:call("get_IsWalk") == true or C.p2:call("get_IsJog") == true
        if s.hand then
            if goes then s.hand, s.bad = nil, 0 told("vuelve a caminar solo") return end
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
        if n == 1 then C.loose(true) else told("sigue sin caminar: lo muevo a mano") s.hand = true end
        s.bad = n
    end
end
C.walk_setup()
---------------------------------------------------------------- jugador 2 que queda lejos
-- El juego carga las zonas pensando en el jugador 1: cuando se aleja, saca de memoria donde esta el jugador 2, que queda en el
-- vacio. Cada personaje sabe en que mapa esta (StayAreaController) y el juego en que paso esta cada mapa: si el del jugador 2
-- deja de estar activo, o se queda sin piso, vuelve al lado del jugador 1.
C.stay_setup = function()
    local ACTIVE = 11                               -- EnvironmentStandbyController.Step
    local WAIT, CALM, MOST = 3, 180, 60             -- revisiones seguidas (una cada 5 cuadros), cuadros entre dos vueltas, y metros
    local s = { was = {}, bad = 0, calm = 0, logs = 0 }
    local function told(t) if s.logs < 60 then s.logs = s.logs + 1 log.info(t) end end
    local function map(c)                           -- el ultimo mapa valido y su paso; paso -1: el juego ya no lo tiene
        local a, m = c:call("get_StayArea"), single("EnvironmentStandbyManager")
        local id = a and a:call("get_LastAvailitySceneMapID") or 0
        if not m or id <= 0 then return 0 end
        local e = m:call("getStandbyController", id)
        return id, e and e:call("get_CurrentStep") or -1
    end
    local function floor_at(p) return free_part(p.x, p.y + 1, p.z, 0, -4, 0) < 0.98 end
    function C.bring()                              -- al lado del jugador 1, del lado que tenga lugar
        local t = C.p1:call("get_GameObject"):call("get_Transform")
        local p, x, z = t:call("get_Position"), t:call("get_AxisX"), t:call("get_AxisZ")
        local to
        for _, k in ipairs({ { x, 1 }, { x, -1 }, { z, -1 }, { z, 1 } }) do
            local dx, dz = k[1].x * k[2] * 0.9, k[1].z * k[2] * 0.9
            local q = Vector3f.new(p.x + dx, p.y, p.z + dz)
            to = to or q                            -- si no hay lugar en ninguno, a la derecha como siempre
            if free_part(p.x, p.y + 1, p.z, dx * 1.3, 0, dz * 1.3) >= 0.95 and floor_at(q) then to = q break end
        end
        if not C.real then C.loose() end
        C.p2:call("setPosition", to)
        s.bad, s.calm = 0, C.n + CALM
    end
    function C.stay()                               -- cada 5 cuadros
        if not C.p1 or not C.p2 or not C.tr2 then return end
        if C.menu or C.n < s.calm or C.p1:call("get_IsEvent") == true or C.p2:call("get_IsJack") == true then s.bad = 0 return end
        local one, p = C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position"), C.tr2:call("get_Position")
        local far = sqrt((one.x - p.x) ^ 2 + (one.y - p.y) ^ 2 + (one.z - p.z) ^ 2)
        local id1 = map(C.p1)
        local id, at = map(C.p2)
        if at == ACTIVE then s.was[id] = true end
        if id ~= s.id or at ~= s.at then
            s.id, s.at = id, at
            told(string.format("zona del jugador 2: mapa %d, paso %s; jugador 1 en el mapa %d, a %.1f m", id, tostring(at), id1, far))
        end
        local why
        if far > MOST then why = "demasiado lejos"
        elseif id ~= id1 and at ~= ACTIVE and s.was[id] then why = "su zona se descargo"
        elseif far > 4 and not floor_at(p) and floor_at(one) then why = "sin piso" end
        s.bad = why and s.bad + 1 or 0
        if s.bad < WAIT then return end
        told(string.format("vuelve con el jugador 1: %s, a %.1f m, mapa %d paso %s, jugador 1 en el mapa %d", why, far, id, tostring(at), id1))
        C.bring()
        C.note = { s = C.T("BACK WITH %s", "VUELVE CON %s"):format(C.name1 or C.T("PLAYER 1", "EL JUGADOR 1")), t = C.n + 120 }
    end
end
C.stay_setup()
---------------------------------------------------------------- paso del jugador 2
-- El jugador 2 camina con los movimientos de los que se manejan, pero gira y se apura con los ajustes de los acompanantes. Se le
-- pasan los amortiguadores de giro del jugador 1. Ademas se mide a cuanto va cada uno y, si el 2 va mas rapido, se le baja la
-- velocidad de los movimientos de caminar y trotar hasta igualarlo.
C.gait_setup = function()
    local FROM = { char = 0xC8, hold = 0xD0, move = 0xD8, jog = 0xE0 }      -- DampingParam de PlayerController: lo que queda y en cuanto tiempo
    local TO = 0x20                                 -- NpcRotationParamUserData.Speed
    local PAIRS = { { "CharacterRotationSpeed", "Jog", "char" }, { "CharacterRotationSpeed", "Default", "char" }, { "CharacterRotationSpeed", "Hold", "hold" },
        { "MoveRotationSpeed", "Jog", "jog" }, { "MoveRotationSpeed", "Move", "jog" }, { "MoveRotationSpeed", "Strafe", "move" } }
    local LEAST, SPAN = 0.6, 0.4                    -- lo mas lento que se lo pone, y segundos de cada medida
    local w = { { fast = {}, turn = {} }, { fast = {}, turn = {} }, base = 1, factor = 1, logs = 0, stuck = 0 }
    C.pace = w
    local function told(t) if w.logs < 40 then w.logs = w.logs + 1 log.info(t) end end
    local function turns()                          -- los ajustes de giro
        local from, to = comp(C.p1:call("get_GameObject"), N .. "survivor.player.PlayerController"), C.ctrl:call("get_Param")
        if not from or not to then return end
        local done = {}                             -- dos casos pueden compartir el mismo archivo: vale el primero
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
                    told(string.format("giro del jugador 2, %s %s: de %.3f en %.3f s a %.3f en %.3f s", q[1], q[2], a0, t0, a, t))
                end
            end
        end
    end
    local function kind(c)
        if c:call("get_IsHold") == true or c:call("get_IsJack") == true or c:call("get_IsEvent") == true then return end
        return c:call("get_IsJog") == true and "jog" or c:call("get_IsWalk") == true and "walk" or nil
    end
    local function hurt(k, v) return k and (v or 0) > 0 and k .. v or k end      -- herido va mas despacio: se mide aparte
    local function keep(l, v) l[#l + 1] = v if #l > 30 then table.remove(l, 1) end end
    local function high(l)                          -- de lo mas alto, sin el extremo: una medida suelta puede estar mal
        if not l or #l < 3 then return end
        local o = {}
        for i, v in ipairs(l) do o[i] = v end
        table.sort(o)
        return o[max(1, floor(#o * 0.8))]
    end
    local function meter(m, k, tr, dt, play)        -- mide de a tramos; el primero de cada corrida es el arranque y no cuenta
        local p, z = tr:call("get_Position"), tr:call("get_AxisZ")
        local yaw = math.atan(z.x, z.z)
        if k ~= m.k then m.k, m.t, m.d, m.a, m.first = k, 0, 0, 0, true
        elseif k then
            local d = sqrt((p.x - m.x) ^ 2 + (p.z - m.z) ^ 2)
            if d > 1 then m.k = nil return end      -- lo movieron de lugar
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
    function C.gait()                               -- cada cuadro, antes de que el juego mueva a los personajes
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
        -- el juego multiplica lo pedido por lo suyo (ordenes, cansancio, agua): se saca comparando lo pedido con lo que quedo
        if w.base == 1 or abs(play - 1) > 0.001 then w.factor = min(2, max(0.5, play / w.base)) end
        local a, b = high(w[1].fast[k]), high(w[2].fast[k])
        -- de a poco: un cambio de golpe se ve como un tiron
        local to = k and (a and b and max(LEAST, min(1, a / b)) or w.goal) or nil
        if to then w.goal, w.eased = to, (w.eased or 1) + max(-0.003, min(0.003, to - (w.eased or 1))) end
        local want = to and w.eased
        w.base = want and want / w.factor or 1
        if msc and want then msc:call("set_PlaySpeed", w.base) end
        -- si el juego no deja pasar lo pedido, se frena la capa del cuerpo
        w.stuck = want and want < 0.97 and abs(play - 1) < 0.001 and w.stuck + 1 or 0
        if w.stuck == 30 and not w.byhand then w.byhand = true told("la velocidad pedida no llega al personaje: se frena la capa del cuerpo") end
        local layer = w.byhand and want or nil
        if layer or w.layer then
            local l = mo and mo:call("getLayer", 0)
            if l then l:call("set_Speed", layer or 1) end
            w.layer = l and layer or nil
        end
        if C.n % 600 == 0 and (w[2].fast.jog or w[1].fast.jog) then
            local function s(v) return v and string.format("%.2f", v) or "?" end
            told(string.format("paso, en m/s: jugador 1 trota %s y camina %s, jugador 2 trota %s y camina %s; giro trotando, en grados/s: %s y %s; velocidad pedida %s, queda %.2f", s(high(w[1].fast.jog)), s(high(w[1].fast.walk)),
                s(high(w[2].fast.jog)), s(high(w[2].fast.walk)), s((high(w[1].turn) or 0) * 180 / pi), s((high(w[2].turn) or 0) * 180 / pi), s(want), play))
        end
    end
end
C.gait_setup()
---------------------------------------------------------------- pasos con animacion
-- Persianas a medio abrir y huecos angostos: el juego los pasa con una animacion propia que solo sabe pedir el jugador 1. Al
-- lado de uno aparece la X, y hasta que no se aprieta no pasa nada. Con ella se pide la misma animacion y, mientras el juego la
-- arma, se le cambia el personaje. Avanza sola hasta el otro lado, sin tocar la camara, la palanca, los botones ni las marcas de
-- la historia del jugador 1. Si el juego no la da, y en los demas (escaleras, saltos), va caminando hasta la otra punta.
C.pass_setup = function()
    local AT = N .. "escape.gimmick.action."
    local KINDS = { { AT .. "EsGimmickCreep", "startCreep", 900 }, { AT .. "EsGimmickWalkCramped", "startWalk", 900 },
        { AT .. "EsGimmickTerrainJump", nil, 420 } }            -- con que arranca, y los cuadros que puede durar; las persianas a medio abrir son de este ultimo
    local X = 32 | 131072
    local REACH, SIDE = 1.6, 1.25                               -- metros hasta la entrada, y de una persiana a cada una de sus entradas
    local w = { list = {}, used = {}, known = {}, trails = {}, no = {}, at = -1000, calm = 0, told = 0 }
    C.pass = w
    local function told(s) if w.told < 90 then w.told = w.told + 1 log.info(s) end end
    local function name(o) local go = o and o:call("get_GameObject") return go and tostring(go:call("get_Name")) or "?" end
    local function flat(a, b) return sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
    local function copy(p) return { x = p.x, y = p.y, z = p.z } end
    local function place(c) return copy(c:call("get_GameObject"):call("get_Transform"):call("get_Position")) end

    -- mientras el juego trabaja en el paso del jugador 2 (w.own), lo que le pide al jugador 1 no le llega
    local function class(n) return sdk.find_type_definition(n) end
    local function mute() if w.own or C.real and __ctx.inside() then return sdk.PreHookResult.SKIP_ORIGINAL end end
    sdk.hook(class(N .. "gimmick.action.PlayerJackBase"):get_method("execPlayerJack"), function(args)
        if w.own and C.p2 then args[4] = sdk.to_ptr(addr(C.p2:call("get_GameObject"))) end
    end, nil)
    -- en que parte del ancho se para: el juego lo saca de donde esta el jugador 1. El lugar viaja como "hay valor" y tres numeros
    sdk.hook(class(KINDS[3][1]):get_method("startJackSub"), function(args)
        if w.own and w.lane and not C.real then __ctx.set(sdk.to_int64(args[3]) + 0x10, "f", w.lane) end
    end, nil)
    for _, m in ipairs({ { "camera.CameraSystem", "setOverwriteGimmickParam" }, { "escape.player.EsChangeGimmickTwirlerCamera", "StartCamera" },
        { "escape.player.EsChangeGimmickTwirlerCamera", "EndCamera" }, { "escape.gimmick.action.EsGimmickTownBehviorBase", "setFlag" } }) do
        sdk.hook(class(N .. m[1]):get_method(m[2]), mute, nil)
    end
    for m, v in pairs({ isFront = 1, isBack = 0 }) do       -- la palanca: siempre para adelante
        sdk.hook(class(N .. "InputSystem"):get_method(m .. "(" .. N .. "InputDefine.Kind, System.Single, System.Boolean)"), nil, function(ret)
            if w.own then return sdk.to_ptr(v) end
            return ret
        end)
    end
    for _, k in ipairs(KINDS) do
        sdk.hook(class(k[1]):get_method("updateGimmick"), function(args)
            if w.now and w.now.id == sdk.to_int64(args[2]) then w.own = true end
        end, function(ret) w.own = nil return ret end)
    end

    -- Cada paso es una linea recta: e.p es donde esta el mecanismo, (ux, uz) hacia donde se cruza, y e[1] y e[2] sus entradas, la
    -- A y la B como las numera startJack.
    local function along(e, d, c) c = c or 0 return { x = e.p.x + e.ux * d + e.uz * c, y = e.p.y, z = e.p.z + e.uz * d - e.ux * c } end
    local function deep(e, p) return (p.x - e.p.x) * e.ux + (p.z - e.p.z) * e.uz end          -- cuanto se paso del mecanismo
    local function aside(e, p) return (p.x - e.p.x) * e.uz - (p.z - e.p.z) * e.ux end         -- y cuanto se corrio al costado
    local function ends(g, i, e)
        if i == 2 then
            local function child(n)
                local c = class(N .. "Util"):get_method("findChild(via.GameObject, System.String)"):call(nil, g:call("get_GameObject"), n)
                return c and copy(c:call("get_Transform"):call("get_Position"))
            end
            return child("StartOffset"), child("ReverseOffset")
        end
        local l, o = g:get_field("StartLength"), i == 3 and g:get_field("_DistMoveStartOffset") or 0
        e.n = string.format("largo %s y %s", tostring(l), tostring(o))
        if l then return along(e, -o), along(e, l + o) end
    end
    local function entry(g, i)
        local t = g:call("get_GameObject"):call("get_Transform")
        local z = t:call("get_AxisZ")
        if z.x * z.x + z.z * z.z < 0.25 then z = t:call("get_AxisX") end
        if z.x * z.x + z.z * z.z < 0.25 then error("no se sabe hacia donde se cruza " .. name(g)) end
        local d = max(0.01, sqrt(z.x * z.x + z.z * z.z))
        local e = { g = g:add_ref(), id = addr(g), kind = i, start = KINDS[i][2], p = copy(t:call("get_Position")), ux = z.x / d, uz = z.z / d }
        local k = w.known[e.id] or {}
        w.known[e.id] = k
        local ok, a, b = pcall(ends, g, i, e)
        local r = ok and a and b and flat(a, b) or -1
        local how = "segun el juego"
        if k.trail then how, a, b = "por donde paso el jugador 1", k.trail[1], k.trail[2]
        elseif not (r > 0.8 and r < 15) then        -- no se pudo leer, o no puede ser
            how = ok and "a ojo" or "a ojo, " .. tostring(a)
            a, b = along(e, -SIDE), along(e, SIDE)
        end
        e.trail, e[1], e[2] = k.trail ~= nil, a, b
        if k.how ~= how then
            k.how = how
            told(string.format("paso %s: en %.2f %.2f %.2f, se cruza hacia %.2f %.2f, %s, entradas %s: %.1f %.1f y %.1f %.1f, apagado %s, ocupado %s", name(g), e.p.x, e.p.y, e.p.z, e.ux, e.uz, e.n or "sin largo", how, a.x, a.z, b.x, b.z,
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
            elseif w.bad ~= e then w.bad = e told("un paso no se pudo leer: " .. tostring(e)) end
        end
        for i, k in ipairs(KINDS) do
            local all = sc and sc:call("findComponents(System.Type)", sdk.typeof(k[1]))
            local els = all and all:get_elements() or {}
            n[i] = #els
            for _, g in ipairs(els) do add(g, i) end
        end
        for id, u in pairs(w.used) do               -- los que uso el jugador 1 y la busqueda no trajo
            if u.g:call("get_Valid") ~= true then w.used[id] = nil elseif not had[id] then add(u.g, u.i) end
        end
        local s = table.concat(n, "/") .. ", sirven " .. #list
        if s ~= w.counts then w.counts = s told("pasos con animacion en la escena, agachado, de costado y persianas: " .. s) end
        w.list = list
    end

    local function slide(from, to, why)             -- caminando de una punta a la otra, sin que nada lo frene
        local d = max(0.1, flat(from, to))
        told(string.format("paso caminando, %s: %.1f m", why, d))
        w.move, w.now = { a = copy(from), b = to, t = 0, n = max(30, floor(d / 2.4 * 60)), v = d > 0.5 and Vector3f.new((to.x - from.x) / d, 0, (to.z - from.z) / d) or nil }, nil
    end
    local function carry(m)                         -- un cuadro de ese camino; arranca y frena suave
        m.t = m.t + 1
        local k = min(1, m.t / m.n)
        local s = 0.75 * k + 0.25 * k * k * (3 - 2 * k)
        C.p2:call("setPosition", Vector3f.new(m.a.x + (m.b.x - m.a.x) * s, m.a.y + (m.b.y - m.a.y) * s + 0.05, m.a.z + (m.b.z - m.a.z) * s))
        return k == 1
    end
    local function moving()
        local m = w.move
        if C.down or C.p2:call("get_IsJack") == true then w.move = nil return end
        if m.v and not C.real then                  -- y las piernas acompanan
            C.dir, C.power, C.jog, C.order = m.v, 1, true, JOG
            C.ctrl:call("setOverrideMoveDir", m.v)
            C.ctrl:call("setOverrideCharDir", m.v)
        end
        if carry(m) then w.move, w.calm = nil, C.n + 45 end
    end
    local function beyond(e, side, p)               -- a donde llega; una persiana es finita: siempre queda bien del otro lado
        local b = e[3 - side]
        if e.kind ~= 3 or e.trail then return b end
        local s = side == 1 and 1 or -1
        local to = along(e, s * max(SIDE, s * deep(e, b)), max(-0.5, min(0.5, aside(e, p))))
        to.y = p.y
        return to
    end
    local function lane(e, p)                       -- la misma cuenta que hace startJack con el lugar del jugador 1
        local a, r = e.g:get_field("_AreaLimit"), e.g:get_field("_colWidth")
        local l, m = a and a:get_field("leftLimit"), a and a:get_field("rightLimit")
        return l and m and r and max(0.5 - (r + m), min(r - l - 0.5, aside(e, p))) or nil
    end
    local function start(e, side, p)
        w.calm = C.n + 20
        if e.g:call("get_Valid") ~= true then w.at = -1000 return end
        if C.p1:call("get_IsJackFromGimmick") == true and flat(place(C.p1), p) < 4 then return told("esta pasando el jugador 1: hay que esperarlo") end
        local to = beyond(e, side, p)
        if (w.no[e.id] or 0) >= 2 then return slide(p, to, "el juego no da la animacion") end
        local j = C.p2:call("get_JackDominator")
        if j then j:call("set_ForbitJack", false) end
        local good, x = pcall(lane, e, p)
        w.lane = good and x or nil
        local function go()
            if e.g:call("startJack", side - 1) ~= true then return false end
            if e.start then e.g:call(e.start, side - 1)
            else e.g:set_field("_Type", side - 1) e.g:set_field("_Rno", 1) end      -- lo de startJump, sin lo que le toca al jugador 1
            return true
        end
        local ok, did
        w.own = true
        if C.real then                              -- mientras lo usa, el mecanismo corre como del jugador 2
            C.R.lend(e.g:call("get_GameObject"))
            ok, did = pcall(C.R.as, go)
        else ok, did = pcall(go) end
        w.own = nil
        told(string.format("paso %s, lado %d, a %.2f m del mecanismo y %s al costado: el juego lo acepta %s", name(e.g), side, deep(e, p), w.lane and string.format("%.2f", w.lane) or tostring(x), tostring(did)))
        if ok and did then w.now = { e = e, id = e.id, side = side, t = C.n, from = copy(p), to = to } return end
        if C.real then C.R.lend() end
        w.no[e.id] = (w.no[e.id] or 0) + 1
        slide(p, to, "el juego no la acepta")
    end
    local function follow(p)
        local n = w.now
        local e, t, held = n.e, C.n - n.t, C.p2:call("get_IsJack") == true
        local r = max(0.1, flat(n.from, n.to))
        local gone = ((p.x - n.from.x) * (n.to.x - n.from.x) + (p.z - n.from.z) * (n.to.z - n.from.z)) / (r * r)
        if held and not n.on then n.on = C.n end
        if t == 10 or t == 40 or t == 80 or t == 150 then
            told(string.format("paso a los %d cuadros: %s, etapa %s, recorrio %d%%, movimientos %s", t, held and "en la animacion" or "suelto", tostring(e.g:get_field("_Rno")), floor(gone * 100), moves()))
        end
        if e.kind == 3 and held then                -- la animacion corre y algo no lo deja avanzar: se lo lleva mientras tanto
            if gone > (n.best or -1) + 0.04 then n.best, n.best_t = gone, C.n end
            if not n.help and gone < 0.8 and C.n - n.best_t > 40 then
                n.help = { a = copy(p), b = n.to, t = 0, n = max(30, floor(flat(p, n.to) / 2.4 * 60)) }
                told(string.format("la animacion no lo mueve, recorrio %d%%: lo llevo mientras corre", floor(gone * 100)))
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
        -- el paso tiene que quedar libre para el jugador 1 aunque la animacion no haya terminado como el juego espera
        if late or not n.on then e.g:set_field("_Rno", 0) w.no[n.id] = (w.no[n.id] or 0) + 1 end
        if C.real then C.R.lend() end
        w.now, w.calm = nil, C.n + 45
        if not n.on then slide(p, n.to, "la animacion no empezo")
        elseif gone < 0.6 then slide(p, n.to, string.format("la animacion termino a los %d cuadros sin llegar", t))
        else told(string.format("paso terminado a los %d cuadros, recorrio %d%%", t, floor(gone * 100))) end
    end

    local function learn()                          -- por donde paso el jugador 1
        local c, r = C.p1, w.rec
        local on = c:call("get_IsJackFromGimmick") == true
        if on and not r then
            local j = c:call("get_JackDominator")
            local o = j and j:call("get_JackOwner")
            local g = o and o:call("get_GimmickBody")
            local kind = g and g:get_type_definition():get_full_name():match("[^.]+$") or "?"
            w.rec = { a = place(c), kind = kind, g = g and g:add_ref(), t = C.n, skip = g == nil or kind:find("Door") ~= nil }
            if g and not r and not w["seen_" .. kind] then      -- para el informe: con que lo hace el juego
                w["seen_" .. kind] = true
                w.look = C.n + 30
            end
        elseif on then
            if c:call("get_IsEvent") == true then r.skip = true end
            if w.look == C.n then
                local m = c:call("get_Motion")
                if m and C.layers then told(string.format("el jugador 1 en %s: %s", r.kind, C.layers(m))) end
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
            told(string.format("el jugador 1 paso por %s: de %.1f %.1f a %.1f %.1f, %.1f m, %.1f de alto, en %d cuadros", r.kind, r.a.x, r.a.z, b.x, b.z, d, b.y - r.a.y, C.n - r.t))
        end
    end
    local function near(e, p, v)                    -- de que lado esta, si esta en la entrada y mira hacia el otro
        local a, b = e[1], e[2]
        local dx, dz = b.x - a.x, b.z - a.z
        local r = sqrt(dx * dx + dz * dz)
        local far = r < 0.8 and abs(b.y - p.y) < abs(a.y - p.y) or r >= 0.8 and (p.x - a.x) * dx + (p.z - a.z) * dz > r * r / 2
        if far and e.once then return end
        local c, s = far and b or a, far and -1 or 1
        if flat(c, p) < REACH and abs(c.y - p.y) < (e.g and not e.trail and 2.5 or 1.3) and (r < 0.8 or (dx * v.x + dz * v.z) * s / r > 0.5) then return far and 2 or 1 end
    end
    local function looks()                          -- hacia donde quiere ir: la palanca, y si esta quieto, la camara o el cuerpo
        if C.dir then return { C.dir } end
        local z = C.tr2:call("get_AxisZ")
        return { C.yaw and { x = math.sin(C.yaw), z = math.cos(C.yaw) } or z, z }
    end
    local function around(p, v)                     -- para el informe: que mecanismos tiene cerca si empuja y no avanza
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
        told(string.format("empuja y no avanza en %.1f %.1f %.1f, X a la vista %s, cerca: %s", p.x, p.y, p.z, tostring(w.shown == C.n - 1), #out > 0 and table.concat(out, ", ") or "ningun mecanismo"))
    end
    function C.passes()                            -- cada cuadro
        if not C.p1 or not C.p2 or not C.tr2 or C.menu then return end
        local p, me = C.tr2:call("get_Position"), C.real == true
        if w.me ~= me then w.me, w.no, w.move, w.now = me, {}, nil, nil end
        learn()
        C.gate = nil
        if w.move then return moving() end
        if w.now then return follow(p) end
        if C.n - w.at >= 120 then w.at = C.n find() end
        if C.down or C.hold or C.n < w.calm or C.p2:call("get_IsJack") == true then return end
        try("alrededor", around, p, C.dir)
        local e, side, t, back
        for _, v in ipairs(looks()) do
            for _, o in ipairs(e and {} or w.list) do side = near(o, p, v) if side then e = o break end end
            for _, o in ipairs(t and {} or w.trails) do back = near(o, p, v) if back then t = o break end end
        end
        if e and not e.trail and e.kind ~= 2 and e.g:call("isSleepTrigger") == true then e = nil end        -- todavia cerrado, y el jugador 1 no paso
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
---------------------------------------------------------------- grupo de movimientos: la salud y la magnum
-- El juego elige los movimientos segun el arma y la salud (sano, golpeado o malherido), pero no en cada cuadro: solo cuando le
-- avisan que algo de eso cambio. Lo que se le presta al jugador 2 cambia en otros momentos, y ahi hay que pedirle que elija de nuevo.
C.vital_setup = function()
    local FULL = 1200
    local judge = sdk.find_type_definition(N .. "SurvivorManager"):get_method("getHitPointVital(System.Int32)")
    local at, seen = nil, {}
    local function vital()                          -- la vida que el juego le ve a un acompanante esta siempre llena: se le presta la verdadera
        if C.down or not life.now or not life.full then return 0 end
        local v = floor(life.now / life.full * FULL)
        if v ~= at then
            at, C.vital = v, judge:call(nil, v) or 0
            if C.vital ~= C.vital_told then C.vital_told = C.vital log.info(string.format("salud del jugador 2: %d de %d, estado %s", life.now, life.full, tostring(C.vital))) end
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
    -- Las magnum (31 y 32) no tienen entre los movimientos de Carlos una forma propia de llevarlas: sin apuntar la sube al lado de
    -- la cara, con la otra mano abierta y sin tocarla. Mientras no apunta, tira ni recarga se le prestan los de una pistola suya.
    local LEND, GUNS = { [31] = true, [32] = true }, { 7, 4, 3 }
    local lend = { at = -100, asks = 0, logs = 0, calm = -100, seen = {} }
    local function told(s) if lend.logs < 40 then lend.logs = lend.logs + 1 log.info("[postura] " .. s) end end
    local function pistol()                         -- la que el personaje ya tiene cargada; si no hay ninguna, se piden de a una
        local me = addr(C.p2)
        if lend.p ~= me then lend.p, lend.to, lend.asks, lend.at = me, nil, 0, -100 end
        if lend.to or C.n - lend.at < 20 then return lend.to end
        lend.at = C.n
        local dm = comp(C.p2:call("get_GameObject"), N .. "survivor.SurvivorDynamicMotionController")
        for _, g in ipairs(dm and GUNS or {}) do
            if dm:call("hasMotionResource", g) == true then
                lend.to = g
                told(string.format("tiene los movimientos de la pistola %d, pedidos %d", g, lend.asks))
                return g
            end
        end
        lend.asks = lend.asks + 1
        if dm and lend.asks <= 2 * #GUNS then dm:call("addMotionResource", GUNS[(lend.asks - 1) % #GUNS + 1])
        elseif lend.asks == 2 * #GUNS + 1 then told("no llegaron los movimientos de ninguna pistola") end
    end
    local function compare()                        -- para el informe: como lleva cada arma el jugador 1, sin apuntar
        local w = C.p1 and C.p1:call("get_EquipWeaponType") or 0
        if w ~= lend.w then lend.w, lend.w_t = w, C.n end
        if w == 0 or lend.seen[w] or (C.n - lend.w_t) % 90 ~= 89 or C.p1:call("get_IsHold") == true or C.p1:call("get_IsJack") == true then return end
        lend.seen[w] = true
        local m = obj(C.p1:call("get_Motion"))
        if m and C.layers then told(string.format("el jugador 1 con el arma %d: %s", w, C.layers(m))) end
    end
    function C.posture()                            -- cada cuadro, despues de leer el control
        if not C.p2 or not gun.ty then return end
        try("comparar", compare)
        local hand = C.p2:call("get_EquipWeaponType") or 0
        if C.hold or C.loading or C.n - (gun.last or -999) < 60 then lend.calm = C.n end
        local to = lend.on
        if C.down or C.p2:call("get_IsJack") == true then            -- en un agarre no se le cambia nada
        elseif not LEND[hand] and not LEND[gun.ty] then to = nil
        else to = pistol() if C.n - lend.calm < 8 then to = nil end end
        lend.on = to
        local key = string.format("%s %d %s %s", addr(C.p2), hand, tostring(to), tostring(vital()))
        if lend.check == C.n then told("a los 40 cuadros, movimientos " .. moves()) end
        if key == lend.key then return end
        lend.key = key
        local bank = obj(C.p2:call("get_TargetBankController"))
        if not bank or hand == 0 then return end
        local old = bank:call("get_CurrentTargetBankType") or 0
        bank:call("updateTargetBankType()")
        local new = bank:call("get_CurrentTargetBankType") or 0
        if new == old then return end
        told(string.format("arma %d: del grupo %X al %X%s", hand, old, new, to and ", prestado de la " .. to or ""))
        if (lend.checks or 0) < 6 then lend.checks, lend.check = (lend.checks or 0) + 1, C.n + 40 end
    end
    -- El grupo es un numero hecho de pedazos: los ultimos 8 bits son el arma, los 4 anteriores sus piezas, y mas arriba la salud y la ropa.
    sdk.hook(sdk.find_type_definition(N .. "survivor.motion.SurvivorTargetBankController.SurvivorMotionBankSetting"):get_method("getTargetBankType"), function(args)
        thread.get_hook_storage().mine = C.p2 ~= nil and sdk.to_int64(args[3]) == addr(C.p2)
    end, function(ret)
        if not lend.on or not thread.get_hook_storage().mine then return ret end
        local v = sdk.to_int64(ret)
        if not LEND[v & 0xFF] then return ret end
        return sdk.to_ptr(v - (v & 0xFFF) + lend.on)
    end)
end
C.vital_setup()
---------------------------------------------------------------- luces
-- El juego apaga las luces que la camara no ve, con una sola marca por luz y pensando en una sola camara. Con dos camaras se
-- pisan y, si los jugadores estan lejos, las luces de uno parpadean. Mientras la pantalla esta dividida se saca ese apagado.
C.light_setup = function()
    local TYPE = "via.render.VolumeOccludee"
    local w = { list = {}, n = 0, logs = 0 }
    local function told(s) if w.logs < 20 then w.logs = w.logs + 1 log.info(s) end end
    function C.lights(on)                           -- cada medio segundo: las zonas nuevas traen luces nuevas
        if not on then
            if w.n == 0 then return end
            for _, o in pairs(w.list) do pcall(function() if o:call("get_Valid") ~= false then o:call("set_Enabled", true) end end) end
            told("luces: vuelven a como las maneja el juego, " .. w.n)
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
        if new > 0 then told(string.format("luces: %d con el apagado por camara, %d nuevas", n, new)) end
    end
end
C.light_setup()
---------------------------------------------------------------- cada cuadro
---------------------------------------------------------------- luz, gatillos y vibracion del control del jugador 2
-- El juego se los da solo al control del jugador 1. La luz usa sus mismos colores para cada estado de la vida, y los gatillos
-- los datos que trae cada arma: uno para sostenerla (L2), otro para disparar y otro para la rafaga (R2).
C.feel_setup = function()
    local PAD5 = "setAdaptiveTriggerFeedback(via.hid.AdaptiveTriggerMotor, System.Single, System.Single, System.Single, System.Single)"
    local COLORS = { FINE = 0xFF00FF00, CAUTION = 0xFF0080FF, DANGER = 0xFF0000FF }      -- alfa, azul, verde, rojo
    local f = { logs = 0 }
    local function told(s) if f.logs < 30 then f.logs = f.logs + 1 log.info("[control 2] " .. s) end end
    local function setting(ty, m) local o = sdk.get_managed_singleton(ty) return o ~= nil and o:call(m) == true end
    local function colors()                         -- los del juego: InputSystem.LightBarColorParams, nombre y color
        if f.colors then return end
        f.colors = true
        local ok, e = pcall(function()
            each(single("InputSystem"):get_field("LightBarColorParams"), function(p)
                local k, c = tostring(p:get_field("Name")):upper(), p:read_dword(0x18)
                if COLORS[k] and c & 0xFFFFFF ~= 0 then COLORS[k] = c | 0xFF000000 end
                told(string.format("color de %s: %08X", k, c))
            end)
        end)
        if not ok then told("colores propios: " .. tostring(e)) end
    end
    local function light(kind)
        local c = kind and COLORS[kind] or 0xFF000000
        if not f.ps or c == f.c and C.n - f.ct < 60 then return end
        if c ~= f.c and kind and f.kind ~= kind then f.kind = kind told("luz: " .. kind) end
        f.c, f.ct = c, C.n
        f.val = f.val or ValueType.new(sdk.find_type_definition("via.Color"))
        f.val:write_dword(0, c)
        C.pad:call("set_LightBarColor", f.val)
    end
    local function trigger(i, d, what)              -- i: 0 = L2, 1 = R2; d: potencia, frecuencia, desde y hasta
        local s = d and string.format("%.2f %.2f %.2f %.2f", d[1], d[2], d[3], d[4]) or "suelto"
        if not f.dual or f[i] == s then return end
        f[i] = s
        C.pad:call(PAD5, i, d and d[1] or 0.0, d and d[2] or 0.0, d and d[3] or 0.0, d and d[4] or 0.0)
        if d then told(string.format("gatillo %s, arma %s, %s: %s", i == 0 and "L2" or "R2", tostring(gun.ty), what, s)) end
    end
    local function data(o) return o and { o:get_field("Power"), o:get_field("Frequency"), o:get_field("StartPos"), o:get_field("EndPos") } or nil end
    local function weapon()                         -- los datos del arma que tiene en la mano, leidos una vez por arma
        local a = mine()
        if not a then return nil end
        if f.arm ~= addr(a) then
            f.arm = addr(a)
            local parts = a:call("get_WeaponParts") or 0
            local function set(k) local u = obj(a:get_field(k)) return u and data(obj(u:call("GetProperData", parts))) end
            f.set = { hold = data(obj(a:get_field("HoldAdaptiveTriggerUserData"))), fire = set("FireAdaptiveTriggerUserData"), burst = set("ActiveAdaptiveTriggerUserData") }
            told(string.format("arma %s: sostener %s, disparar %s, rafaga %s", tostring(gun.ty), tostring(f.set.hold ~= nil), tostring(f.set.fire ~= nil), tostring(f.set.burst ~= nil)))
        end
        return f.set
    end
    local function shake(k, n) if not f.still and (not f.k or k >= f.k) then f.k, f.stop = k, C.n + n end end
    function C.feel()                               -- cada cuadro
        if not C.pad then f.pad = nil return end
        if f.pad ~= C.pad_addr then
            f.pad, f.c, f.ct, f[0], f[1], f.on = C.pad_addr, nil, 0, nil, nil, nil
            local t = C.pad:get_type_definition()
            f.ps, f.dual = t:is_a("via.hid.PSGamePadDevice"), t:is_a("via.hid.DualSenseDevice")
            told(t:get_full_name() .. ", luz " .. tostring(f.ps) .. ", gatillos " .. tostring(f.dual))
        end
        if C.n % 60 == 0 or f.free == nil then
            f.free, f.still = setting("hikako.AdaptiveTriggerManager", "get_isOptionSettingAdaptiveTriggerOff"), setting("offline.VibrationManager", "get_isOptionSettingVibrationOff")
            local o = C.set                         -- y lo que se eligio en el menu para este control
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
        trigger(0, s and s.hold, "sostener")
        local burst = s and C.hold and s.burst and gun.since and f.shot and C.n - f.shot < 12
        trigger(1, s and C.hold and (burst and s.burst or s.fire) or nil, burst and "rafaga" or "disparar")
        if f.k and (C.n >= f.stop or not play) then f.k = nil end
        if f.k ~= f.on then f.on = f.k C.pad:call("setMotorPower", 0, f.k or 0.0) C.pad:call("setMotorPower", 1, f.k or 0.0) end
    end
end
C.feel_setup()
local ready = 0
local function busy()                           -- escenas y momentos en que la pantalla tiene que ser una sola
    return C.p1:call("get_IsEvent") == true
end
local function menu_open()                      -- inventario, mapa o pausa del jugador 1
    local g = single("gui.GUIMaster")
    return g ~= nil and (g:call("get_IsOpenInventory") == true or g:call("get_IsOpenPause") == true or g:call("get_IsOpenMap") == true)
end
---------------------------------------------------------------- municion y objetos del jugador 2
-- El acompanante no tiene inventario: el juego le da balas sin fin. Aca se le lleva la cuenta: cargador, reserva por tipo de
-- bala y curas. Cuadrado recarga, X levanta lo que tiene al lado, flecha izquierda usa una cura y Triangulo abre el inventario.
-- Si se queda sin una sola bala en ninguna arma recibe un cargador de pistola, para que nunca quede desarmado.
C.bag_setup = function()
    local MAGS, USUAL = 2, { [0] = 15, [1] = 4, [2] = 30, [3] = 6 }     -- cargadores de reserva al empezar, y lo que carga cada clase si el juego no lo dice
    local X, REACH, SEE = 32 | 131072, 1.5, 4                           -- boton, y metros a los que levanta y a los que marca
    local bag = { mag = {}, left = {}, size = {}, kinds = {}, first = {}, heal = {}, pads = {}, told = 0 }
    local w = { list = {}, at = -1000, calm = 0 }
    local rel
    C.bag = bag
    local function told(s) if bag.told < 60 then bag.told = bag.told + 1 log.info(s) end end
    local function note(s) C.note = { s = s, t = C.n + 90 } end
    ------------------------------------------------ balas
    local function kinds(ty)                        -- que objetos sirven de balas para un arma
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
    local function meet(ty)                         -- la primera vez que tiene un arma
        if bag.size[ty] then return end
        local n
        pcall(function()
            local d = single("EquipmentManager"):call("get_WeaponBulletData")
            n = d:call("getInfinity", ty, 0) ~= true and d:call("getNumber", ty, 0) or nil
        end)
        bag.size[ty] = n and n > 0 and n < 1000 and n or USUAL[class(ty)] or 10
        bag.mag[ty] = bag.size[ty]
        local id = kinds(ty)[1]
        if id and not bag.first[id] then bag.first[id] = true bag.left[id] = (bag.left[id] or 0) + MAGS * bag.size[ty] end
        told(string.format("arma %d: cargador de %s, balas %s, reserva %s", ty, tostring(n), table.concat(kinds(ty), " "), tostring(spare(ty))))
    end
    local function fill(ty, most)                   -- pasa balas de la reserva al cargador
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
    local function rescue()                         -- sin una bala en ninguna arma: un cargador de pistola
        local hand
        for _, a in ipairs(gun.list or {}) do
            meet(a.w)
            if bag.mag[a.w] + spare(a.w) > 0 then return end
            if not hand and class(a.w) == 0 and kinds(a.w)[1] then hand = a.w end
        end
        if not hand then return end
        local id = kinds(hand)[1]
        bag.left[id] = (bag.left[id] or 0) + bag.size[hand]
        note(C.T("NO AMMUNITION: ONE HANDGUN MAGAZINE", "SIN BALAS: UN CARGADOR DE PISTOLA"))
        told("sin balas en ninguna arma: recibe " .. bag.size[hand] .. " de pistola")
        return true
    end
    bag.meet, bag.kinds_of = meet, kinds            -- para el personaje jugable, que tiene su propio inventario
    -- Balas infinitas, del menu: las de verdad se recuerdan aparte (bag.saved), son las que se guardan y vuelven al apagarlo.
    local PLENTY = 990
    function C.plenty(how)                          -- cada segundo; 0: no, 1: el jugador 2, 2: los dos
        if how == 0 then
            if bag.saved then for id, n in pairs(bag.saved) do bag.left[id] = n end bag.saved = nil end
            return
        end
        if not bag.saved then bag.saved = {} end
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
        local id, spares = main:call("get_BulletID"), false
        for i = 0, (inv:call("get_CurrentSlotSize") or 0) - 1 do
            local o = inv:call("getSlot(System.Int32)", i)
            if o and o:call("get_IsItem") == true and o:call("get_ItemID") == id then spares = true o:call("fill") end
        end
        if not spares and main:call("get_Number") <= 0 then main:call("fill") end      -- sin reserva: el cargador vuelve lleno
    end
    function C.fire()                               -- cada tiro: falso si no hay balas
        local ty = gun.ty
        if not ty or not bag.size[ty] then return true end
        if bag.mag[ty] <= 0 then return false end
        bag.mag[ty] = bag.mag[ty] - 1
        return true
    end
    ------------------------------------------------ recarga
    -- La orden de recargar es la misma que la del jugador 1. Cuando la animacion llega al punto justo, el arma llama a
    -- executeReload: ahi entran las balas (de a una en la escopeta). Si no llama, entran igual despues de un rato.
    -- Recien disparado, la animacion del tiro no deja empezar otra: la orden se mantiene hasta que se ve la de recargar.
    local ASK = 90                                  -- cuadros que se insiste antes de pedirselo al arma
    local function wants() return rel ~= nil and bag.mag[rel.ty] < bag.size[rel.ty] and spare(rel.ty) > 0 end
    sdk.hook(sdk.find_type_definition(N .. "implement.Gun"):get_method("executeReload"), function(args)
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
        told(string.format("recarga del arma %d: %s a los %d cuadros, avisos del arma %d, cargador %d, reserva %s", rel.ty, why, C.n - rel.t, rel.own or 0, bag.mag[rel.ty], tostring(spare(rel.ty))))
        rel, C.loading = nil, nil
    end
    function C.reload(b, down)                      -- cada cuadro; devuelve la orden que va en lugar de la de disparar, o nada
        if not gun.ok or not gun.ty then if rel then finish("cortada") end return end
        local ty = gun.ty
        meet(ty)
        if rel and (rel.ty ~= ty or C.down or C.p2:call("get_IsJack") == true) then finish("cortada") end
        if rel then
            local t, one = C.n - rel.t, gun.cat == 1
            if not rel.seen then
                local m = moves()
                if m:find("Reload", 1, true) then
                    rel.seen = C.n
                    told(string.format("recargando a los %d cuadros, movimientos %s", t, m))
                elseif t == ASK then
                    told("la orden de recargar no movio nada: se lo pido al arma; movimientos " .. m)
                    C.p2:call("get_Equipment"):call("requestReload")
                end
            end
            -- sin aviso del arma las balas entran igual: pronto si nunca hubo animacion, y bien despues si la hubo
            local late = rel.seen and rel.seen - rel.t + 130 or ASK + 30
            if not rel.own and t >= late and (not one or (t - late) % 40 == 0) then fill(ty, one and 1 or nil) if not one then rel.done = true end end
            if rel.own and not wants() and C.n - rel.last >= 25 then finish("lista")
            elseif rel.own and wants() and C.n - rel.last >= 90 then finish("a medias")
            elseif not rel.own and (rel.done or not wants()) then finish("lista sin animacion")
            elseif t > 600 then finish("vencida") end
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
    ------------------------------------------------ objetos
    local function name(id)
        local s = single("gamemastering.ItemManager"):call("getItemName", id)
        s = s and tostring(s) or ""
        return #s > 0 and #s < 60 and s or "objeto " .. id
    end
    local function ammo_for(id)
        for _, a in ipairs(gun.list or {}) do
            for _, k in ipairs(kinds(a.w)) do if k == id then return a.w end end
        end
    end
    local function value(id)                        -- puntos de vida que devuelve, o nada si no es una cura
        local im = single("gamemastering.ItemManager")
        local v = im:call("getItemType", id) == 1 and im:call("getItemEffectiveValue", id) or 0
        return v > 0 and v or nil
    end
    local function gain(id, n)                      -- le entra algo al inventario
        local v = value(id)
        if v then for _ = 1, min(n, 9) do bag.heal[#bag.heal + 1] = { v = v, id = id } end
        else
            bag.left[id] = (bag.left[id] or 0) + n
            if bag.saved and bag.saved[id] then bag.saved[id] = bag.saved[id] + n end
        end
    end
    -- Que sale de mezclar dos cosas lo dice la lista del juego: plantas entre si y polvoras entre si.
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
    local KEY, LAST = 3, 320                        -- gamemastering.item.Type.Key, y el ultimo numero de objeto
    local function raw(id)                          -- no cura ni es bala, pero sirve para mezclar: polvora, planta roja o azul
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
    local function find()
        local sc = native("get_CurrentScene")
        local all, list = sc and sc:call("findComponents(System.Type)", sdk.typeof(N .. "gimmick.action.SetItem")), {}
        for _, o in ipairs(all and all:get_elements() or {}) do
            local q = o:call("get_Valid") == true and o:call("get_Position")
            if q then
                local id, n = o:get_field("Type"), o:get_field("Count")
                local pos = o:call("get_ItemPositionsBehavior")
                -- lo que abre puertas, las armas y lo que mueve la historia queda para el jugador 1: solo el tiene donde guardarlo
                local plain = id > 0 and n > 0 and o:get_field("AdditionalItemId") == 0 and pos ~= nil and pos:call("get_AccessItemCallback") == nil
                local ammo, heal = plain and ammo_for(id), plain and value(id)
                local stuff = plain and not ammo and not heal and raw(id)
                list[#list + 1] = { o = o:add_ref(), id = id, n = n, x = q.x, y = q.y, z = q.z, pos = pos and pos:add_ref(), ammo = ammo, heal = heal, ok = (ammo or heal or stuff) and true or false }
            end
        end
        if #list ~= #w.list then told("objetos en la escena: " .. #list) end
        w.list = list
    end
    local function there(e)                         -- sigue ahi y se puede levantar
        local o = e.o
        if o:call("get_Valid") ~= true or o:call("get_ColliderSleep") == true then return false end
        local go = o:call("get_GameObject")
        return go ~= nil and go:call("get_Draw") == true and (not e.pos or e.pos:call("checkEnableItemPick") == true)
    end
    local function clear(e, p)                      -- nada de por medio, medido desde el pecho
        local dx, dy, dz = e.x - p.x, e.y + 0.1 - p.y - 1.3, e.z - p.z
        local l = sqrt(dx * dx + dy * dy + dz * dz)
        return l < 0.5 or free_part(p.x, p.y + 1.3, p.z, dx, dy, dz) * l > l - 0.45
    end
    local function take(e)
        -- Primero se saca del mundo con el mismo camino que usa el juego, que ademas lo anota en la partida y en el mapa.
        -- Recien entonces se le da al jugador 2: si algo falla, no queda repetido.
        e.o:call("unregisterSetItem")
        e.pos:call("vanishItemAndSave")
        e.pos:call("setCleared")
        w.calm, w.at = C.n + 20, C.n - 40
        for i, o in ipairs(w.list) do if o == e then table.remove(w.list, i) break end end
        gain(e.id, e.n)
        local s = name(e.id)
        bag.got = { e = e, s = s, t = C.n }
        told(string.format("levanta %s (%d) x%d, %s", s, e.id, e.n, e.ammo and "balas del arma " .. e.ammo or e.heal and "cura de " .. e.heal or "para mezclar"))
        w.check = { t = C.n, e = e }
    end
    local function drink(id)                        -- id: esa cura; sin id, la que mejor viene
        if #bag.heal == 0 then note(C.T("NOTHING TO HEAL WITH", "SIN CURAS")) return end
        if life.now >= life.full then note(C.T("FULL HEALTH", "VIDA COMPLETA")) return end
        table.sort(bag.heal, function(x, y) return x.v < y.v end)
        local need, k = life.full - life.now, nil           -- la mas chica que alcance; si ninguna alcanza, la mas grande
        for i, h in ipairs(bag.heal) do if id == nil and h.v >= need or h.id == id then k = i break end end
        local v = table.remove(bag.heal, k or #bag.heal).v
        life.now = floor(min(life.full, life.now + v))
        told(string.format("el jugador 2 se cura %d, le quedan %d", v, #bag.heal))
        note(C.T("HEALED", "CURADO"))
    end
    -- Al jugador 1, si esta al lado: del otro lado, lo que lo cura a el tambien cura a los dos; esto no, por eso se corrige life.heal.
    local function give(id)
        if #bag.heal == 0 or not C.p1 then return end
        local h = C.p1:call("get_HitPointController")
        local now, full = h:call("get_CurrentHitPoint"), h:call("get_DefaultHitPoint")
        local a, b = C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position"), C.tr2:call("get_Position")
        local who = C.name1 or C.T("PLAYER 1", "EL JUGADOR 1")
        if (a.x - b.x) ^ 2 + (a.z - b.z) ^ 2 > 9 or abs(a.y - b.y) > 2 then note(C.T("%s IS FAR AWAY", "%s ESTÁ LEJOS"):format(who)) return end
        if now <= 0 or now >= full then note(C.T("%s DOES NOT NEED IT", "%s NO LO NECESITA"):format(who)) return end
        for i, q in ipairs(bag.heal) do
            if q.id == id then
                table.remove(bag.heal, i)
                local to = floor(min(full, now + q.v))
                h:call("set_CurrentHitPoint", to)
                life.heal = to
                note(C.T("YOU HEALED %s", "CURASTE A %s"):format(who))
                told(string.format("el jugador 2 cura al 1: de %d a %d, le quedan %d", now, to, #bag.heal))
                return
            end
        end
    end
    ------------------------------------------------ lo que tiene se conserva
    -- Lo que levanta desaparece del mundo y eso queda en la partida, asi que sus cosas tienen que durar tambien. Se escriben
    -- cuando cambian; el archivo lo guarda el programa de afuera, sin frenar el juego.
    local FILE = "player2.json"
    local function pack()
        local o = { version = 1, left = {}, mag = {}, first = {}, heal = {} }
        for id, n in pairs(bag.left) do
            n = bag.saved and bag.saved[id] or n        -- con balas infinitas, las que tenia de verdad
            if n > 0 then o.left[#o.left + 1] = { id, floor(n) } end
        end
        for ty, n in pairs(bag.mag) do o.mag[#o.mag + 1] = { ty, floor(n), floor(bag.size[ty] or 0) } end
        for id in pairs(bag.first) do o.first[#o.first + 1] = id end
        for _, l in ipairs({ o.left, o.mag }) do table.sort(l, function(x, y) return x[1] < y[1] end) end
        table.sort(o.first)
        for _, h in ipairs(bag.heal) do o.heal[#o.heal + 1] = { h.id, floor(h.v) } end
        o.pads = {}
        for i = 1, 4 do if bag.pads[i] then o.pads[#o.pads + 1] = { i, bag.pads[i] } end end
        o.where, o.paired = {}, bag.paired == true
        for k, i in pairs(bag.where or {}) do o.where[#o.where + 1] = { k, floor(i) } end
        table.sort(o.where, function(x, y) return x[1] < y[1] end)
        return o
    end
    local function unpack_file()
        local o = json.load_file(FILE)
        if type(o) ~= "table" or o.version ~= 1 then return end
        for _, v in ipairs(o.left) do bag.left[v[1]] = v[2] end
        for _, v in ipairs(o.mag) do if v[3] > 0 then bag.mag[v[1]], bag.size[v[1]] = min(v[2], v[3]), v[3] end end
        for _, id in ipairs(o.first) do bag.first[id] = true end
        for _, v in ipairs(o.heal) do bag.heal[#bag.heal + 1] = { id = v[1], v = v[2] } end
        for _, v in ipairs(o.pads or {}) do bag.pads[v[1]], bag.paired = v[2], true end
        bag.paired, bag.where = bag.paired or o.paired == true or nil, {}
        for _, v in ipairs(o.where or {}) do bag.where[v[1]] = floor(v[2]) end
        bag.kept = json.dump_string(pack())
        told(string.format("cosas del jugador 2 guardadas de antes: %d armas, %d tipos de bala, %d curas", #o.mag, #o.left, #o.heal))
    end
    local ok, why = pcall(unpack_file)
    if not ok then
        bag.left, bag.mag, bag.size, bag.first, bag.heal, bag.pads = {}, {}, {}, {}, {}, {}
        told("no pude leer " .. FILE .. ": " .. tostring(why))
    end
    function C.keep()                               -- cada 5 segundos
        local o = pack()
        local s = json.dump_string(o)
        if s ~= bag.kept and json.dump_file(FILE, o) ~= false then bag.kept = s end
    end
    ------------------------------------------------ inventario
    -- Funciona como el del juego: casilleros, un menu por cosa, mezclar eligiendo la otra, y los cuatro accesos rapidos de la
    -- cruceta. El juego sigue andando mientras esta abierto: se puede caminar, y apuntar lo cierra.
    local L1, CIRCLE, L3 = 256, 128, 4096
    local PADS = B.UP | B.DOWN | B.LEFT | B.RIGHT
    local KEYS = B.TRIANGLE | B.SQUARE | PADS | X | L3
    local DIR = { B.UP, B.RIGHT, B.DOWN, B.LEFT }
    local COLS, SEEN, LEAST = 4, 5, 8              -- casilleros por fila, filas a la vista, y casilleros que se ven siempre
    local FULL_TIME = 90
    local CROSS_TIME, CROSS_BYE = 60, 14            -- la cruceta del juego: 60 cuadros desde que se aprieta, y lo que tarda en irse
    local function pieces() return __piezas end     -- las del juego, si se pudieron armar
    local function arm_name(ty)
        local ok, s = pcall(function() return single("gamemastering.ItemManager"):call("getWeaponName", ty, 0) end)
        s = ok and s and tostring(s) or ""
        return #s > 0 and #s < 60 and s or C.T("weapon ", "arma ") .. ty
    end
    local function plain(s)                         -- textos del juego: sin marcas ni saltos de linea
        return (s:gsub("<[^>]*>", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
    end
    -- Textos del menu, del juego y en el idioma de la consola: los identificadores que el juego guarda en via.gui.MsgID.
    local MSG = {
        title = "42efbf9d7e873049965f3fc04b9e349a", ok = "5ea264ffc88c414ca33f8c1753df21f7", back = "4924a468d5789a4f9eb7ec58431b147f", close = "af70ae88b1074f4ea2b845e4de90d23f",
        use = "16b1b40b5bff8b4f971fe2d9fd6e4a37", equip = "f3096a14d5225f4e9feb40ed5e1b152f", mix = "28c4cdcc7448ce4d881efba6a106ca1e", pad = "bb0e231e44cc5f42ab84587374faae48",
        use_help = "3f8cb9bd9a78dd46889fa8578cad5116", equip_help = "c344dd847fcd2b43a09c457314668d1e", mix_help = "f85c1324ec949648804023e1c7b709b6", pad_help = "76430b361f94184c8bdbd030ea526c53",
        mixing = "f95231aaa53fe04c86d397886f9f180b", padding = "99d8f518d3171b439f793fc55ff3fe98",
        move = "6b5f4bcfa921b4438411c4f0d06725a1", moving = "caa5b4b502e7fd48b144d97bd0349d6e",
        pad_new = "373eaa4d0dc36d4698660e361901e2ad", pad_swap = "52067166c62f414f8a0aa49c98840722", pad_move = "4c09e0647328684294e61981ed6ea2c0", pad_erase = "74cc595fff502a468ed0ee214c43bf7c",
    }
    local function say(k, own)                      -- own: lo que se pone si el juego no lo tiene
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
            told(string.format("texto %s: %s", k, raw ~= "" and raw or ok and "vacio" or "no se pudo pedir"))
        end
        return e.game or own
    end
    local function buttons(...)                     -- los textos de botones tal cual, que traen su dibujo; nada si a alguno le falta
        local o = {}
        for _, k in ipairs({ ... }) do
            say(k)
            local s = bag.say[k].raw
            if not s:find("<", 1, true) then return end
            o[#o + 1] = s
        end
        return table.concat(o, "    ")
    end
    local function about(q)                         -- la descripcion que trae el juego, y tal cual para la pieza original
        bag.about = bag.about or {}
        if not bag.about[q.key] then
            local ok, s = pcall(function() return single("gamemastering.ItemManager"):call(q.arm and "getWeaponDetail" or "getItemDetail", q.id, 0) end)
            s = ok and s and tostring(s) or ""
            bag.about[q.key] = { plain(s), s }
            if not ok then told("sin descripcion de " .. q.key) end
        end
        return bag.about[q.key][1], bag.about[q.key][2]
    end
    local function big(key, arm, id)                -- lo que en el inventario del juego ocupa dos casilleros
        bag.big = bag.big or {}
        if bag.big[key] == nil then
            local ok, v = pcall(function()
                local t = sdk.find_type_definition(N .. "gamemastering.InventoryManager")
                if arm then return t:get_method("isFatWeapon"):call(nil, id, 0) end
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
    local function weapon_row(i)
        local a = gun.list[i]
        local ty = a.w
        meet(ty)
        bag.names = bag.names or {}
        bag.names["a" .. ty] = bag.names["a" .. ty] or arm_name(ty)
        local n = floor(bag.mag[ty])
        return { arm = i, ty = ty, id = ty, key = "a" .. ty, s = bag.names["a" .. ty], n = n, full = n >= bag.size[ty], wide = big("a" .. ty, true, ty) }
    end
    local function pair_up()                        -- la primera vez, las primeras armas quedan puestas en la cruceta
        if bag.paired then return end
        bag.paired = true
        for i = 1, min(4, #gun.list) do bag.pads[i] = "a" .. gun.list[i].w end
    end
    local function rows()                           -- armas, balas por tipo, y cada cura y cada cosa para mezclar en su casillero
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
    -- Cada cosa se queda en su casillero, como en el del juego: lo nuevo va al primer lugar libre, y lo grande ocupa dos de la
    -- misma fila. bag.where guarda el lugar por nombre y numero de orden ("o2#1", "o2#2": dos iguales).
    local function layout()
        local g, last, list, n, live = {}, 0, rows(), {}, {}
        bag.where = bag.where or {}
        local where = bag.where
        local function free(i, wide) return not g[i] and (not wide or i % COLS < COLS - 1 and not g[i + 1]) end
        local function put(q, i)
            g[i], where[q.uid] = q, i
            if q.wide then g[i + 1] = "tapado" end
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
        if g[bag.cur] == "tapado" then bag.cur = bag.cur - 1 end
    end
    local function vacate(q)                        -- se gasto esa: las iguales que siguen no cambian de lugar
        local key, i = q.uid:match("^(.*)#(%d+)$")
        i = floor(tonumber(i))
        while bag.where[key .. "#" .. i + 1] do bag.where[key .. "#" .. i] = bag.where[key .. "#" .. i + 1] i = i + 1 end
        bag.where[key .. "#" .. i] = nil
    end
    local function relocate(from, to)               -- mover: lo que habia ahi pasa al lugar que queda libre
        local g, a = bag.grid, bag.grid[from]
        if type(a) ~= "table" then return false end
        if from == to then return true end
        if a.wide and to % COLS == COLS - 1 then to = to - 1 end
        if g[to] == "tapado" and to - 1 ~= from then to = to - 1 end
        local used, out = {}, {}
        for i = 0, bag.total - 1 do used[i] = g[i] ~= nil end
        used[from] = false
        if a.wide then used[from + 1] = false end
        for i = to, to + (a.wide and 1 or 0) do
            local b = g[i] == "tapado" and g[i - 1] or g[i]
            if b and b ~= a and not (out[1] and out[1][1] == b) then
                local at = g[i] == "tapado" and i - 1 or i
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
            if not o[2] then return false end       -- no entra: no se mueve nada
        end
        for _, o in ipairs(out) do bag.where[o[1].uid] = o[2] end
        bag.where[a.uid], bag.cur = to, to
        layout()
        return true
    end
    local function on() local q = bag.grid[bag.cur] return type(q) == "table" and q or nil end
    local function seek(key) for i = 0, bag.total - 1 do if type(bag.grid[i]) == "table" and bag.grid[i].key == key then return i end end end
    local function move(down)                       -- cruceta por la grilla, dando la vuelta en los bordes
        local i, n = bag.cur, bag.total
        local step = down & B.LEFT ~= 0 and -1 or down & B.RIGHT ~= 0 and 1 or down & B.UP ~= 0 and -COLS or COLS
        i = (i + step) % n
        if bag.grid[i] == "tapado" then i = (step == 1 and i + 1 or i - 1) % n end
        bag.cur = floor(i)
    end
    local function match(a, b)                      -- que pasa al combinar dos casilleros: "carga", lo que sale, o nada
        if not a or not b or a == b or type(a) ~= "table" or type(b) ~= "table" then return end
        if b.arm then a, b = b, a end
        if a.arm then
            if not b.ammo or bag.mag[a.ty] >= bag.size[a.ty] then return end
            for _, id in ipairs(kinds(a.ty)) do if id == b.id then return "carga", a, b end end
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
        if r == "carga" then
            local n = fill(arm.ty)
            told(string.format("combina balas %d con el arma %d: entran %d", ammo.id, arm.ty, n))
            key = arm.key
        else
            local place = bag.where[b.uid]
            spend(a) spend(b)
            local n = r.n + (r.more > 0 and math.random(0, r.more) or 0)
            gain(r.id, n)
            told(string.format("combina %d con %d: sale %d x%d", a.id, b.id, r.id, n))
            key = "o" .. r.id
            local had = 1
            while bag.where[key .. "#" .. had] do had = had + 1 end
            if place then bag.where[key .. "#" .. had] = place end      -- queda donde estaba la otra
        end
        layout()
        bag.cur = seek(key) or bag.cur
        bag.flash, bag.flash_t = bag.cur, C.n
        return true
    end
    local function wearable(key)                    -- lo que hay en un acceso rapido, para mostrarlo y usarlo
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
        local function put(s, what, help, pic) o[#o + 1] = { s, what, help, pic = pic } end     -- pic: el dibujo de esa orden en el juego
        if q.arm and q.ty ~= gun.ty then put(say("equip", C.T("Equip", "Equipar")), "equipar", say("equip_help", C.T("Take it in hand.", "La toma en la mano.")), 3) end
        if q.heal then
            local use, one = say("use", C.T("Use", "Usar")), C.name1 or C.T("PLAYER 1", "JUGADOR 1")
            put(use, "usar", say("use_help", C.T("Restores health.", "Recupera salud.")), 2)
            put(use .. ": " .. one, "dar", q.s .. ": " .. one, 2)
        end
        put(say("mix", C.T("Combine", "Combinar")), "mezclar", say("mix_help", C.T("With its ammunition, its weapon or another herb.", "Con sus balas, su arma u otra planta.")), 6)
        if q.arm or q.heal then put(say("pad", C.T("Shortcut", "Acceso rápido")), "cruceta", say("pad_help", C.T("Goes on one arrow of the D-pad.", "Queda en una flecha de la cruceta.")), 5) end
        return o
    end
    local function press(down)                      -- X y Circulo segun en que se esta
        local yes, no, q = down & X ~= 0, down & CIRCLE ~= 0, on()
        if bag.mode == "menu" then
            local m = bag.menu
            if down & B.UP ~= 0 then m.at = (m.at - 2) % #m.list + 1 elseif down & B.DOWN ~= 0 then m.at = m.at % #m.list + 1 end
            if no or not q then bag.mode = nil return end
            if not yes then return end
            local what = m.list[m.at][2]
            bag.mode = nil
            if what == "equipar" then if not C.loading then C.pick(q.arm) end
            elseif what == "usar" or what == "dar" then
                local n = #bag.heal
                if what == "usar" then drink(q.heal) else give(q.heal) end
                if #bag.heal < n then vacate(q) end
            elseif what == "mezclar" then bag.mode, bag.from = "mezclar", bag.cur
            elseif what == "cruceta" then bag.mode, bag.to = "cruceta", q.pad or 1 end
        elseif bag.mode == "mezclar" then
            if no then bag.mode, bag.cur = nil, bag.from
            elseif yes then
                if bag.cur == bag.from then bag.mode = nil
                elseif combine(bag.grid[bag.from], q) then bag.mode = nil
                else note(C.T("THEY CANNOT BE COMBINED", "NO SE PUEDEN COMBINAR")) end
            elseif down & PADS ~= 0 then move(down) end
        elseif bag.mode == "cruceta" then           -- la flecha elige el lugar; X lo asigna, y lo que habia pasa al lugar viejo
            for i = 1, 4 do if down & DIR[i] ~= 0 then bag.to = i end end
            if no or not q then bag.mode = nil
            elseif yes then
                local old
                for i = 1, 4 do if bag.pads[i] == q.key then old = i end end
                if old == bag.to then bag.pads[old] = nil                   -- elegir la que ya tiene la borra
                else
                    if old then bag.pads[old] = bag.pads[bag.to] end
                    bag.pads[bag.to] = q.key
                end
                bag.mode, bag.done, bag.done_t = nil, bag.to, C.n
                told(string.format("acceso rapido %d: %s", bag.to, bag.pads[bag.to] or "borrado"))
            end
        elseif bag.mode == "mover" then
            if no then bag.mode, bag.cur = nil, bag.from
            elseif yes or down & B.SQUARE ~= 0 then if relocate(bag.from, bag.cur) then bag.mode = nil end
            elseif down & PADS ~= 0 then move(down) end
        elseif down & PADS ~= 0 then move(down)
        elseif yes and q then bag.mode, bag.menu = "menu", { list = commands(q), at = 1 }
        elseif no or down & B.TRIANGLE ~= 0 then bag.open = nil
        elseif down & B.SQUARE ~= 0 and q then bag.mode, bag.from = "mover", bag.cur end
    end
    local function quick(down)                      -- fuera del inventario, la cruceta saca lo asignado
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
    function C.bag_keys(b, down)                    -- cada cuadro; lo que se usa aca no le llega al resto
        C.keys_down = nil
        local jack = C.p2:call("get_IsJack") == true
        if bag.open and (C.menu or C.down or b & B.L2 ~= 0 or jack) then bag.open = nil end
        if not bag.open then
            if down & B.TRIANGLE ~= 0 and b & B.L2 == 0 and not C.menu and not C.down and gun.list and not jack then
                bag.open, bag.fade, bag.mode, bag.flash = true, 0, nil, nil
                layout()
                bag.cur = gun.ty and seek("a" .. gun.ty) or bag.cur
            elseif b & L1 == 0 and down & PADS ~= 0 and not C.menu and not C.down and gun.list and not jack then quick(down) end
            local mask = ~(B.TRIANGLE | (b & L1 == 0 and PADS or 0))    -- con L1 apretado la cruceta hace lo de antes
            C.keys_down = down & mask
            return b & mask
        end
        layout()
        press(down)
        C.keys_down = down & ~KEYS
        return b & ~KEYS
    end
    ------------------------------------------------ como se ve
    -- Primero se pide cada parte a las piezas del juego; la que falte se dibuja con el mismo aspecto y en el mismo lugar.
    local S, X0, Y0, STEP = 86, 1030, 153, 96.3
    local GRAY = 0xB4B8B4
    local function wrap(s, px, most)                -- renglones que entran en ese ancho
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
    local function rule(x, y, w, a)                 -- linea fina que se pierde en las puntas
        for i = 0, 7 do
            local e = w / 24
            draw.filled_rect(x + i * e, y, e, 1.5, hud.tone(GRAY, a * (i + 1) / 9))
            draw.filled_rect(x + w - (i + 1) * e, y, e, 1.5, hud.tone(GRAY, a * (i + 1) / 9))
        end
        draw.filled_rect(x + w / 3, y, w / 3, 1.5, hud.tone(GRAY, a))
    end
    local function box(x, y, w, h, c, line)         -- con las cuatro esquinas cortadas
        local k = 6
        draw.filled_rect(x + 3, y, w - 6, h, c) draw.filled_rect(x, y + k, 3, h - 2 * k, c) draw.filled_rect(x + w - 3, y + k, 3, h - 2 * k, c)
        draw.filled_rect(x + k, y, w - 2 * k, 1.5, line) draw.filled_rect(x + k, y + h - 1.5, w - 2 * k, 1.5, line)
        draw.filled_rect(x, y + k, 1.5, h - 2 * k, line) draw.filled_rect(x + w - 1.5, y + k, 1.5, h - 2 * k, line)
        for _, q in ipairs({ { x + 2, y + 2 }, { x + w - 4, y + 2 }, { x + 2, y + h - 4 }, { x + w - 4, y + h - 4 } }) do draw.filled_rect(q[1], q[2], 2, 2, line) end
    end
    local function pad_icon(x, y, k, lit, a)        -- la cruceta, con la flecha asignada encendida
        for i, d in ipairs({ { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }) do
            draw.filled_rect(x + d[1] * 8 * k - 3 * k, y + d[2] * 8 * k - 3 * k, 6 * k, 6 * k, hud.tone(i == lit and 0xFFFFFF or 0x787878, a * (i == lit and 1 or 0.8)))
        end
    end
    local function number(q, x, y, a)               -- x, y: la esquina de abajo a la derecha
        local s = tostring(q.n)
        draw.filled_rect(x - max(30, hud.wide(s, 22) + 12), y - 27, max(30, hud.wide(s, 22) + 12), 26, hud.tone(0, a * 0.5))
        hud.words(s, x - 7, y - 26, q.n <= 0 and 0x4848E0 or q.full and 0x8CE68C or 0xE8E8E8, a, 22, "der")
    end
    local function cell(x, y, q, here, a, dim)
        local w = q and q.wide and S + STEP or S
        box(x, y, w, S, hud.tone(q and 0x1E1E1E or 0x141414, a * 0.8), hud.tone(here and 0xF4F4F4 or GRAY, a * (here and 1 or q and 0.65 or 0.4)))
        if here then for i = 0, 5 do draw.filled_rect(x + 2, y + 6 + i * (S - 12) / 6, w - 4, (S - 12) / 6, hud.tone(0xD4DCDC, a * (0.62 - i * 0.07))) end end
        if not q then hud.mark("X", x + 15, y + 6, hud.tone(0x9CA89C, a * 0.45), 62, 1.42) return end
        if __dibujo and __dibujo.icons == false then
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
    local function wave(t)                          -- un latido, de 0 a 1
        local function bump(c, w, h) local d = (t - c) / w return h * math.exp(-d * d) end
        return bump(0.2, 0.05, 0.12) + bump(0.36, 0.014, -0.12) + bump(0.4, 0.016, 1) + bump(0.445, 0.018, -0.3) + bump(0.64, 0.07, 0.2)
    end
    local function pulse(a)                         -- el estado: franja del color de la vida con renglones finos y el trazo que corre
        local k = life.now / life.full
        local s = k > 0.6 and "FINE" or k > 0.3 and "CAUTION" or "DANGER"
        if pieces() and pieces().vital(s) then return end
        local c, speed = 0x4CB45A, 5
        if s == "DANGER" then c, speed = 0x2828D0, 9 elseif s == "CAUTION" then c, speed = 0x1E96E6, 7 end
        local x, y, w, h = 960, 760, 480, 144
        for i = 0, 11 do                            -- se pierde hacia la derecha
            draw.filled_rect(x + i * w / 12, y, w / 12, h, hud.tone(c, a * 0.2 * (1 - i / 12)))
        end
        for r = 1, 17 do for i = 0, 3 do draw.filled_rect(x + i * w / 4, y + r * 8, w / 4, 1, hud.tone(c, a * 0.24 * (1 - i / 4))) end end
        bag.beat = ((bag.beat or 0) + speed) % (w + 150)
        local base, tall, dx, last = y + 98, 76, 4, nil
        for px = 60, w - 40, dx do
            local v = base - wave(px / 150 % 1) * tall
            local gone = bag.beat - px              -- cuanto hace que paso la punta
            if gone < 0 then gone = gone + w + 150 end
            local b = max(0.12, 1 - gone / 260) * min(1, (w - 40 - px) / 90)
            if last then draw.filled_rect(x + px, min(v, last) - 1, dx, max(2, abs(v - last) + 2), hud.tone(c, a * b)) end
            last = v
        end
        hud.words(s, x + 64, y + h - 42, c, a, 26)
    end
    local function cross(list, here, set, a, x, y)  -- los cuatro accesos
        for i, d in ipairs({ { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }) do
            local q = list[i]
            if q then q = setmetatable({ pad = false, wide = false, ty = false }, { __index = q }) end
            cell(x + d[1] * 93 - S / 2, y + d[2] * 93 - S / 2, q, here == i, a)
        end
        pad_icon(x, y, 2, set and here, a)
    end
    local function menu(a)                          -- lo que se puede hacer con lo elegido
        local x, y, w = 1500, 506, 360
        for i, m in ipairs(bag.menu.list) do
            local here = i == bag.menu.at
            for k = 0, 5 do draw.filled_rect(x + k * w / 6, y + (i - 1) * 46, w / 6, 42, hud.tone(here and 0xC8D0D0 or 0x181818, a * (here and 0.7 or 0.8) * (1 - k / 7))) end
            if here then draw.filled_rect(x, y + (i - 1) * 46, 3, 42, hud.tone(0xFFFFFF, a)) end
            hud.words(m[1], x + 24, y + 5 + (i - 1) * 46, hud.WHITE, a, 26)
        end
    end
    local function panel()
        bag.fade = min(1, (bag.fade or 1) + 0.125)
        local a, p = bag.fade, pieces()
        local total = bag.total // COLS
        local row = bag.cur // COLS
        bag.top = max(0, min(bag.top or 0, total - SEEN))
        if row < bag.top then bag.top = row elseif row >= bag.top + SEEN then bag.top = row - SEEN + 1 end
        local from, n = bag.top * COLS, min(total, SEEN) * COLS
        local mixing, fits = bag.mode == "mezclar", {}
        if mixing then for i = 0, n - 1 do fits[i] = i + from ~= bag.from and match(bag.grid[bag.from], bag.grid[i + from]) ~= nil end end
        local flash = bag.flash and C.n - bag.flash_t < 40 and bag.flash - from or nil
        draw.filled_rect(960, 0, 960, 1080, hud.tone(0x080808, a * 0.62))
        hud.words(say("title", C.T("INVENTORY", "INVENTARIO")), X0 + 187, 84, hud.WHITE, a, 32, true)
        rule(X0 - 12, 134, 400, a * 0.7)
        local moving = bag.mode == "mover"
        local view = {}
        for i = 0, n - 1 do view[i] = bag.grid[i + from] end
        if not (p and p.slots({ list = view, total = n, cursor = bag.cur - from, gun = gun.ty, mix = mixing and bag.from - from or nil, fits = fits, carry = moving and bag.from - from or nil, carried = moving and bag.grid[bag.from] or nil, menu = bag.mode == "menu" and bag.menu or nil, flash = flash, flash_new = flash ~= nil and C.n - bag.flash_t <= 1 })) then
            for pass = 1, 2 do                      -- el elegido al final, para que su borde quede arriba
                for i = 0, n - 1 do
                    local q, here = view[i], i == bag.cur - from
                    if q ~= "tapado" and here == (pass == 2) then
                        cell(X0 + i % COLS * STEP, Y0 + i // COLS * STEP, q, here or (mixing or moving) and i == bag.from - from or i == flash, a, mixing and q and not fits[i] and i ~= bag.from - from)
                    end
                end
            end
        end
        if total > SEEN then                        -- hay mas filas de las que entran
            local h = SEEN * STEP - STEP + S
            draw.filled_rect(X0 + 385, Y0, 3, h, hud.tone(GRAY, a * 0.25))
            draw.filled_rect(X0 + 385, Y0 + h * bag.top / total, 3, h * SEEN / total, hud.tone(0xE0E0E0, a * 0.8))
        end
        local list, set = pads(), bag.mode == "cruceta"
        local label
        if set and on() then                        -- que va a pasar con esa flecha, con las palabras del juego
            local key, other = on().key, false
            for i = 1, 4 do other = other or bag.pads[i] == key end
            if bag.pads[bag.to] == key then label = say("pad_erase", C.T("Remove", "Borrar")) elseif other then label = say("pad_move", C.T("Change", "Cambiar"))
            elseif list[bag.to] then label = say("pad_swap", C.T("Replace", "Reemplazar")) else label = say("pad_new", C.T("Assign", "Asignar")) end
        end
        local done = not set and bag.done and C.n - bag.done_t < 20 and bag.done or nil
        if not (p and p.quick({ list = list, here = set and bag.to or nil, set = set, done = done, label = label })) then cross(list, set and bag.to, set, a, 1700, 330) end
        if bag.mode == "menu" and not (p and p.commands()) then menu(a) end
        pulse(a)
        local q = on()
        local short, long = "", ""
        if q then short, long = about(q) end
        if not (p and p.caption(q and q.s or "", long)) and q then
            hud.words(q.s, 1460, 760, hud.WHITE, a, 28)
            rule(1448, 800, 440, a * 0.7)
            for i, s in ipairs(wrap(short, 21, 420)) do if i <= 5 then hud.words(s, 1460, 784 + i * 27, 0xD0D0D0, a, 21) end end
        end
        local help = C.note and C.note.s or bag.mode == "menu" and bag.menu.list[bag.menu.at][3] or mixing and say("mixing", C.T("Choose what to combine it with.", "Elegí con qué combinarlo."))
            or moving and say("moving", C.T("Choose where to move it.", "Elegí a dónde moverlo.")) or set and say("padding", C.T("Choose an arrow and confirm.", "Elegí una flecha y confirmá.")) or nil
        local keys
        if bag.mode then keys = buttons("ok", "back") elseif q then keys = buttons("move", "ok", "close") else keys = buttons("close") end
        if keys and p and p.guide(help, keys) then return end
        if help then hud.words(help, 1440, 944, 0xD8D8D8, a, 23, true) end
        local x = 1880                              -- los botones, de derecha a izquierda
        local function key(s, f) x = x - hud.wide(s, 24) hud.words(s, x, 1000, hud.WHITE, a, 24) x = x - 26 f(x, 1016, 0.62, a) x = x - 40 end
        key(bag.mode and say("back", C.T("Cancel", "Cancelar")) or say("close", C.T("Close", "Cerrar")), hud.ring)
        if q or bag.mode then key(say("ok", C.T("Confirm", "Confirmar")), hud.button) end
        if q and not bag.mode then key(say("move", C.T("Move", "Mover")), hud.square) end
    end
    function C.items(down)                          -- cada cuadro
        C.near, C.seen = nil, nil
        if not C.p2 or not C.tr2 or not gun.list then return end
        if C.n - w.at >= 60 then w.at = C.n find() end
        if w.check and C.n - w.check.t == 30 then
            local e = w.check.e
            told("a los 30 cuadros el objeto " .. (e.o:call("get_Valid") == true and "sigue en la escena" or "ya no esta") .. ", lugar ocupado " .. tostring(e.pos:call("isItemSet")))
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
        C.near, C.seen = best and best.ok and best or nil, seen
        if best and down & X ~= 0 and C.n >= w.calm and not C.hold then
            if best.ok then take(best)
            else
                w.calm = C.n + 60
                note(C.T("%s HAS TO TAKE IT", "LO TIENE QUE LEVANTAR %s"):format(C.name1 or C.T("PLAYER 1", "EL JUGADOR 1")))
                told(string.format("no lo levanta: objeto %d x%d, arma %s, otro adentro %s, con lugar %s, avisa al juego %s", best.id, best.n, tostring(best.o:get_field("WeaponType")),
                    tostring(best.o:get_field("AdditionalItemId")), tostring(best.pos ~= nil), tostring(best.pos ~= nil and best.pos:call("get_AccessItemCallback") ~= nil)))
            end
        elseif not best and down & X ~= 0 and not C.hold then       -- para el informe: por que no ofrece lo que tiene cerca
            for _, e in ipairs(w.list) do
                local r = sqrt((e.x - p.x) ^ 2 + (e.z - p.z) ^ 2)
                if r < 1.8 and abs(e.y - p.y) < 2.5 and (w.why or 0) < 12 then
                    w.why = (w.why or 0) + 1
                    told(string.format("X al lado del objeto %d: a %.2f m, altura %.2f, se puede levantar %s, a la vista %s", e.id, r, e.y - p.y, tostring(there(e)), tostring(e.free)))
                end
            end
        end
    end
    ------------------------------------------------ en pantalla
    local function spot(e)                          -- donde se ve un punto del mundo en la mitad derecha
        local v, c = C.view2, cam.c
        if not v or not c then return end
        local x, y, z = e.x - v.x, e.y + 0.08 - v.y, e.z - v.z
        local h = sqrt(v.fx * v.fx + v.fz * v.fz)
        local d = x * v.fx + y * v.fy + z * v.fz
        if d < 0.3 or h < 0.1 then return end
        local rx, rz = -v.fz / h, v.fx / h          -- la derecha de la camara
        local ux, uy, uz = -v.fx * v.fy / h, h, -v.fz * v.fy / h
        if bag.tall == nil then bag.tall = c:call("get_VerticalEnable") ~= false end
        local k = (bag.tall and 540 or 480) / math.tan((c:call("get_FOV") or 70) * pi / 360) / d
        local sx, sy = 1440 + (x * rx + z * rz) * k, 540 - (x * ux + y * uy + z * uz) * k
        if sx > 1000 and sx < 1880 and sy > 60 and sy < 960 then return sx, sy end
    end
    local function counter()                        -- las balas: al apuntar, tirar o recargar, y un rato mas, como las del jugador 1
        local ty = gun.ty
        if not gun.ok or not ty or not bag.size[ty] then return end
        if C.hold or C.loading or bag.last ~= bag.mag[ty] or bag.last_ty ~= ty then
            if bag.last_ty then bag.aim_t = C.n end
            bag.last, bag.last_ty = bag.mag[ty], ty
        end
        local t = C.n - (bag.aim_t or -999)
        if t > FULL_TIME then return end
        local mag, rest, full = floor(bag.mag[ty]), floor(spare(ty)), bag.mag[ty] >= bag.size[ty]
        if pieces() and pieces().ammo(mag, rest, full, t > FULL_TIME - 25) then return end
        local a, x, y = min(1, (FULL_TIME - t) / 20), 1650, 948
        for i = 0, 9 do draw.filled_rect(x - 110 + i * 24, y - 6, 24, 58, hud.tone(0, a * 0.5 * (1 - abs(i - 4.5) / 5))) end
        hud.words(tostring(mag), x, y - 4, mag <= 0 and 0x4848E0 or full and 0x8CE68C or hud.WHITE, a, 42, "der")
        draw.filled_rect(x + 11, y + 2, 1.5, 40, hud.tone(0xD8D8D8, a * 0.8))
        hud.words(tostring(rest), x + 24, y, hud.WHITE, a, 26)
    end
    local function chevron(x, y, a)                 -- la punta para abajo
        for i = 0, 5 do
            for _, s in ipairs({ -1, 1 }) do draw.filled_rect(x + s * (6 - i) - 1.2, y + i, 2.4, 2, hud.tone(0xE0E0E0, a)) end
        end
    end
    local function label(e, x, y, got, bye)         -- el cartel del objeto, al lado de la X
        local v = { key = e, kind = 1, id = e.id, name = named(e.id), n = e.n, wide = big("o" .. e.id, false, e.id), got = got ~= nil, bye = bye }
        if pieces() and pieces().card(v, x - 960, y) then return end
        local a = got and bye and max(0, 1 - (got - 30) / 20) or 1
        local up = got and bye and (got - 30) * 0.8 or 0
        local cx, cy = min(x + 34, 1640), y - 74 - up
        for i = 0, 7 do draw.filled_rect(cx + 62 + i * 26, cy + 4, 26, 34, hud.tone(0, a * 0.55 * (1 - i / 8))) end
        box(cx, cy, 60, 60, hud.tone(0x1E1E1E, a * 0.8), hud.tone(0xF0F0F0, a * (got and got < 14 and 1 or 0.6)))
        if got and got < 14 then draw.filled_rect(cx + 2, cy + 2, 56, 56, hud.tone(0xFFFFFF, a * 0.5 * (1 - got / 14))) end
        draw.icon(1, e.id, cx + 3, cy + 3, 54, 54, hud.tone(0xFFFFFF, a))
        hud.words(v.name, cx + 72, cy + 7, hud.WHITE, a, 22)
        if e.n > 1 then hud.words(tostring(e.n), cx + 56, cy + 34, hud.WHITE, a, 20, "der") end
    end
    function C.bag_draw()
        if not C.p2 or C.menu or C.down then return end
        if bag.open and bag.grid and gun.list then panel() return end
        counter()
        local pt = C.n - (bag.pad_t or -999)
        if pt < CROSS_TIME + CROSS_BYE then                      -- la cruceta, un momento despues de usarla
            local v = { list = pads(), here = bag.pad_i, hud = true, hit = pt <= 1 and bag.pad_hit ~= bag.pad_t, bye = pt >= CROSS_TIME }
            bag.pad_hit = bag.pad_t
            if not (pieces() and pieces().quick(v)) then cross(v.list, v.here, false, min(1, (CROSS_TIME + CROSS_BYE - pt) / CROSS_BYE), 1716, 540) end
        end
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
        if C.gate then                              -- un paso que se cruza con la X
            local x, y = spot(C.gate)
            if x then hud.button(x, y, 0.6, 1) chevron(x, y + 24, 0.9) end
        end
        for _, e in ipairs(C.seen or {}) do
            local x, y = spot(e)
            if x and e == C.near then
                hud.button(x, y, 0.6, 1)
                chevron(x, y + 24, 0.9)
                if not bag.got then label(e, x, y) end
            elseif x then draw.ellipse(x, y, 7, 7, 0x60000000) draw.ellipse(x, y, 4.5, 4.5, 0xE0E0E0E4) chevron(x, y + 11, 0.6) end
        end
    end
end
C.bag_setup()
function C.forget()                             -- el personaje del jugador 2 ya no esta, o lo reemplaza otro
    C.p2, C.ctrl, C.ord, C.tr2, C.ord_addr = nil, nil, nil, nil, nil
    voice.seq, voice.fsm = nil, nil
    heard.at, heard.gun1, heard.hand, heard.tag2, heard.seen, heard.made, heard.wait, heard.asked, heard.mute, heard.last = {}, nil, nil, nil, nil, nil, nil, nil, nil, 0
    hunt.g1, hunt.list, hunt.on2, hunt.zone, hunt.lod, hunt.held = nil, {}, {}, {}, {}, nil
    life.me, life.hp_addr, life.now, C.down = nil, nil, nil, nil
    C.story = nil
    C.fight, C.hold, C.loading, C.dir, C.jog, C.act, C.order = nil, false, nil, nil, false, 0, IDLE
    spawn = { stage = "elegir", t = 0 }
    C.warned, C.armed, C.left, C.auto_set = nil, nil, nil, nil
    gun = { t = 0, k = 0, shots = 0 }
    kick.full, kick.set, kick.low, kick.shot = nil, nil, nil, nil
    step = { t = 0, k = 0 }
end
local function let_go(c)                       -- nadie sigue mirando ni persiguiendo a ese personaje
    C.hold = false
    point_at()
    local g, em = c and c:call("get_GameObject"), single("EnemyManager")
    hunt.own = true
    try("soltar", each, g and em and em:call("get_ActiveEnemyList"), function(e) local h = obj(e:call("get_HateController")) if h then h:call("lose", g) end end)
    hunt.own = nil
end
-- La sesion (session.lua): entrar y salir, las opciones y su menu.
if __session then
    try("sesion", __session.start, C, { try = try, alive = alive, single = single, each = each, addr = addr, obj = obj, let_go = let_go,
        busy = function() return C.p1 ~= nil and busy() end, coming = function() return spawn.stage == "esperar" end })
end
-- El personaje jugable (jugador.lua): lo que necesita de aca.
if __jugador then
    try("jugable", __jugador, C, { try = try, comp = comp, addr = addr, single = single, each = each, alive = alive, obj = obj, B = B, WT = WT, codes = PLAYER, names = NAMES, arsenal = arsenal, moves = moves,
        free_part = free_part, wounds = wounds, grabbed = grabbed, hit = life.on_hit, busy = busy, side = side_of_p1, gun = function() return gun end,
        settle = function() spawn.stage, C.armed = "listo", true end, let_go = let_go })
end
re.on_pre_application_entry("UpdateBehavior", function()
    C.n = C.n + 1
    local R = C.R
    if C.n % 15 == 0 then
        local c = try("jugador 1", player1)
        ready = c and ready + 1 or 0
        C.p1 = c and c:add_ref() or nil
        if C.p2 and not alive(C.p2) then
            log.info("el jugador 2 ya no esta")
            if R then R.lost() end
            C.forget()
        end
        if ready == 12 then __partida() __dibujo.play = true end
    end
    if C.n % 30 == 0 and ready > 0 then try("controles", find_pad) end
    try("sesion", __session.step, ready >= 16 and C.p1 ~= nil)
    if ready >= 16 and C.p1 then
        if C.joined and not C.sweeping and (C.n % 15 == 0 or spawn.stage == "esperar") and not (R and R.stage == "irse") and not try("escena", busy) then try("personaje", spawn_step) end
        if C.p2 and C.n % 240 == 0 and (C.nh or 0) < 6 then C.nh = (C.nh or 0) + 1 try("salud", health) end
        try("vida", life_step)
        try("control", C.real and R.control or control)
        try("puertas", C.doors)
        try("pasos", C.passes)
        try("luz y gatillos", C.feel)
        try("postura", C.posture)
        try("paso", C.gait)
        if C.n % 5 == 1 then try("zona", C.stay) end
        if C.p2 and gun.list and C.n % 60 == 3 then try("balas de sobra", C.plenty, C.set.endless) end
        if C.n % 300 == 7 and C.p2 and gun.list then try("guardar", C.keep) end
        try("pensar", think)
        if R then try("jugable", R.step) end
    end
    if R and R.stage then try("contexto", R.frame) end
end)
re.on_application_entry("UpdateBehavior", function() try("orden", insist) try("altura", lean) end)
re.on_application_entry("LateUpdateBehavior", function()
    if C.n % 5 == 0 then
        C.menu = ready > 0 and try("menu", menu_open) or false
        try("pantalla", split, ready >= 16 and C.p1 ~= nil and C.tr2 ~= nil and not try("escena", busy), C.menu)
    end
    if C.n % 30 == 10 and not C.menu then try("luces", C.lights, cam.on == true) end
    try("camara 2", aim_camera)
    if C.real then try("camara del 2", C.R.after) end
    try("oido", listen)
    if C.p2 and C.p1 and ready >= 16 then
        if C.n % 60 == 30 then try("sonido", voices) end
        if not C.real then                          -- los pies y el ruido de los tiros de un acompanante
            if C.n % 60 == 0 then try("pies", feet) end
            if C.n % 60 == 30 then try("ruido", ears_on) end
            try("ruido del tiro", bang)
        end
        try("salvar", C.rescue)
        if C.n % 10 == 5 then try("persecucion", hunting) try("agarre largo", free_grab) end
        if C.n % 5 == 2 then try("apuntar del 1", let_aim) end
        if not C.real then try("medir pies", measure_feet) end
    end
end)
re.on_frame(function()
    if C.n == 1 then log.info("@" .. C.T("Mod ready. Load your save.", "Mod listo. Cargá tu partida.")) end
    if C.n % 1800 == 0 and C.n > 0 then
        local h, m, k, a, x = __estado()
        local now = os.clock()
        local fps = C.beat and 1800 / max(0.001, now - C.beat) or 0
        C.beat = now
        log.info(string.format("pulso: cuadro %d, %.0f por segundo, coop %.2f ms (max %.1f), hooks %d, esperas %d, memoria %d KB", C.n, fps, a, x, h, m, k))
    end
    if __piezas then try("piezas", __piezas.step, cam.on == true and C.p2 ~= nil and not C.menu) end
    if C.board then try("menu coop", C.board.draw) end
    if not cam.on then return end
    if not cam.since or C.n - cam.since < 12 then return end   -- al dividir, el dibujo tarda unos cuadros en acomodarse a las mitades
    try("interfaz", function()
        local ty = C.p1 and C.p1:call("get_SurvivorType")
        C.name1, C.name2 = (NAMES[ty] or C.T("Player 1", "Jugador 1")):upper(), (NAMES[C.type2] or C.T("Player 2", "Jugador 2")):upper()
        if not C.menu and menu_open() then C.menu = true end    -- al abrir la pausa, lo dibujado se va en ese mismo cuadro
        hud.life(C.name1, C.name2)
        C.bag_draw()
        if C.hold and not C.menu then hud.cross() end
    end)
end)
