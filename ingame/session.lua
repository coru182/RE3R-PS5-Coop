-- The session of player 2: how it comes in and goes out, what stays in the saved games, the options and their menu.
-- coop.lua hands over what this needs in __session.start(C, H). Before that, only the texts and the options are used.
local S = { VERSION = "0.1.0 alpha", BUILD = 48, PLACE = "github.com/coru182/RE3R-PS5-Coop", REPORT = "/data/re3core/re3coop.txt" }
__session = S
local N = "offline."
local floor, max, min = math.floor, math.max, math.min

---------------------------------------------------------------- texts
-- Everything the players read is written in both languages, next to each other. The game says which one it is using.
local GUI, SPANISH = sdk.find_type_definition("via.gui.GUISystem"), { [5] = true, [32] = true }       -- via.Language
local tongue = { t = -10 }
function S.lang()
    local now = os.clock()
    if now - tongue.t > 2 then
        local ok, v = pcall(sdk.call_native_func, nil, GUI, "get_MessageLanguage")
        v = ok and v or nil
        if not tongue.v or tongue.id ~= v then log.info("[session] language of the game: " .. tostring(v)) end
        tongue.id, tongue.v, tongue.t = v, SPANISH[v or -1] and "es" or "en", now
    end
    return tongue.v
end
function S.text(en, es) return es and S.lang() == "es" and es or en end

---------------------------------------------------------------- options
local FILE = "coop_settings.json"
-- assist: how much the stick slows down over an enemy, as the option of the game, and -1 as player 1 has it; enemies: how much they take to
-- fall with two players, in %; alone: seconds until player 2 gets up without help, and 0 is never; messages: the notices that only tell how
-- things are going, and the program outside the game looks at it too.
local USUAL = { camera = 100, aim = 100, assist = -1, invert = false, vibration = true, triggers = true, endless = 0, damage = 2, start = 0, auto = false, enemies = 100, alone = 30, messages = true }
local LIMITS = { camera = { 40, 250 }, aim = { 40, 250 }, assist = { -1, 100 }, endless = { 0, 2 }, damage = { 0, 2 }, start = { 0, 1 }, enemies = { 100, 300 }, alone = { 0, 600 } }
local set, kept = {}, nil
S.set, S.USUAL = set, USUAL
function S.save()                               -- the program outside the game writes the file, without stopping it
    local o = { version = 1 }
    for k in pairs(USUAL) do o[k] = set[k] end
    if set.old_saves then o.old_saves = true end
    if set.companion then o.companion = true end
    local s = json.dump_string(o)
    if s ~= kept and json.dump_file(FILE, o) ~= false then kept = s end
end
local function load_set()
    for k, v in pairs(USUAL) do set[k] = v end
    local o = json.load_file(FILE)
    if type(o) ~= "table" then
        -- The test versions before this one left the character of player 2 inside the saved games.
        set.old_saves = type(json.load_file("player2.json")) == "table" or nil
        return S.save()
    end
    for k, v in pairs(USUAL) do
        local x, l = o[k], LIMITS[k]
        if type(x) == type(v) then set[k] = l and floor(max(l[1], min(l[2], x))) or x end
    end
    set.old_saves = o.old_saves == true or nil
    set.companion = o.companion == true or nil      -- not in the menu: player 2 as a companion, if the playable character gives trouble
end
do
    local ok, e = pcall(load_set)
    if not ok then log.info("ERROR options: " .. tostring(e)) end
end
function S.told()                               -- the options in use, for the report
    local out = {}
    for k in pairs(USUAL) do out[#out + 1] = k .. " " .. tostring(set[k]) end
    table.sort(out)
    return table.concat(out, ", ")
end
log.info("[session] build " .. S.BUILD .. ", options: " .. S.told())
-- A notice at the top of the screen that only tells how things are going: the report always has it, and the screen if they want them.
function S.news(en, es) log.info((set.messages and "@" or "not shown: ") .. S.text(en, es)) end
-- How the run before this one ended, if it was not well: the program outside reads it in its report. ended: "crash" or "cut"; soon: right
-- after player 2 joined.
do
    local ok, o = pcall(json.load_file, "last_run.json")
    S.past = ok and type(o) == "table" and o or nil
end
function S.turn(speed, aiming) return speed * (aiming and set.aim or set.camera) / 100 end      -- how fast camera 2 turns
function S.tilt(y) return set.invert and -y or y end
function S.wound(loss) return loss <= 0 and loss or set.damage == 0 and 0 or set.damage == 1 and math.ceil(loss / 2) or loss end

---------------------------------------------------------------- sounds
-- The menus of the mod sound like the game's own. Each menu of the game has a class with the numbers of its sounds, such as
-- gui.OPTION_SUB.GUI_OPTION_SUB_DECIDE, and GUIMaster plays them; a number it does not know plays nothing.
-- Some change with the item and with what is done with it: kind is a gui.EsInventorySlotBehavior.DecideType, and a and b are
-- things of player 2's inventory. The game writes those four values every time before playing them, so they are not restored.
local chimes, broken, heard = {}, 0, false
function S.chime(menu, what, kind, a, b)
    if broken > 2 then return end
    local ok, e = pcall(function()
        local name = "GUI_" .. menu .. "_" .. what
        if chimes[name] == nil then
            local ty = sdk.find_type_definition(N .. "gui." .. menu)
            local field = ty and ty:get_field(name)
            chimes[name] = field and field:get_data(nil) or false
            if not chimes[name] then log.info("[session] the game does not have the sound " .. name) end
        end
        local gui = chimes[name] and sdk.get_managed_singleton(N .. "gui.GUIMaster")
        if not gui then return end
        if not heard then
            heard = true
            log.info(string.format("[session] first sound: %s, %08x, the game has where to play it: %s", name, chimes[name], tostring(gui:call("get_WwiseTargetOperationTrigger") ~= nil)))
        end
        local about = kind and gui:call("getWwisePropertyIngameBehavior")
        if about then
            about:call("set_ItemId", a and not a.arm and a.id or 0)
            about:call("set_CombinedItemId", b and not b.arm and b.id or 0)
            about:call("set_WeaponId", a and a.arm and a.ty or -1)
            about:call("set_NewDecideType", kind)
        end
        gui:call("wwiseTriggerTarget", chimes[name])
    end)
    if not ok then broken = broken + 1 log.info("ERROR sound: " .. tostring(e)) end
end

---------------------------------------------------------------- the session
function S.start(C, H)
    local try, alive, single, each, addr, obj = H.try, H.alive, H.single, H.each, H.addr, H.obj
    local TOUCH, OPTIONS = 0x10000 | 0x4000, 0x8000 -- the touchpad arrives as the middle button and as the one on the left
    local JILL, CARLOS = 2, 0                       -- SurvivorDefine.SurvivorType
    local LEVEL = 4                                 -- SurvivorAssignManager.CastingReason: what a saved game asks for
    local PLAIN, CALM = 900, 120                    -- frames: how long a step may take before going on without it, and between two presses that count
    local s = { stage = "out", t = 0, logs = 0, arms = {} }
    C.session, C.set, C.who = s, set, set.companion and "companion" or "playable"
    local board                                     -- the menu
    local function told(x) if s.logs < 200 then s.logs = s.logs + 1 log.info("[session] " .. x) end end
    local function go_to(stage) s.stage, s.t = stage, C.n end
    local function say(en, es, seconds, p) board.say({ en = en, es = es }, seconds, p) end
    -- The same inside the game: what only tells how things are going. What answers something they asked for, or says that it cannot be done, is
    -- always written.
    local function news(en, es, seconds, p) if set.messages then say(en, es, seconds, p) else told("not shown: " .. en) end end
    local function here() return s.stage == "in" and C.p2 ~= nil and C.tr2 ~= nil end

    ------------------------------------------------ whose companion it is
    -- The game keeps its companion in the saved game. One made by the mod must not stay there: without the mod it would be a
    -- stranger that follows player 1. The game has a request to leave it out, and it is asked again after every save.
    local function ours(npc) return npc ~= nil and C.made ~= nil and addr(npc) == addr(C.made) end
    local function current() local m = single("SurvivorManager") local npc = m and obj(m:call("get_Npc")) return alive(npc) and npc or nil end
    local function clean_saves()
        local m = single("gamemastering.NpcManager")
        if not m then return end
        if C.made and not alive(C.made) then C.made = nil end
        if ours(obj(m:call("get_ActivePartnerCondition"))) then
            if not s.clean then told("the saved games will not have the character of player 2") end
            m:call("set_IsRequestSaveIgnoreNpc", true)
            s.clean = true
        elseif s.clean then
            m:call("set_IsRequestSaveIgnoreNpc", false)
            s.clean = nil
        end
    end
    local function leftover(npc)                    -- one that an earlier version of the mod left in a saved game
        return set.old_saves == true and not ours(npc) and C.p1 ~= nil and C.p1:call("get_SurvivorType") == JILL and npc:call("get_SurvivorType") == CARLOS
    end
    function C.claim(npc, made)                     -- it becomes player 2: made by the mod, left by it, or lent by the story
        if made or not ours(npc) then s.saved = not made and leftover(npc) or nil end
        if made or s.saved then C.made = npc:add_ref() end
        C.story = not ours(npc) or nil
        told(string.format("character %s: %s", tostring(npc:call("get_SurvivorType")), C.story and "the one of the story" or s.saved and "left in the saved game by an earlier version" or "made for player 2"))
    end

    ------------------------------------------------ taking it away
    local kill = sdk.find_type_definition("via.GameObject"):get_method("destroy")
    local SCENE_OUT = "sceneOut(offline.NpcDefine.NPCType, offline.SurvivorAssignManager.CastingReason, offline.SurvivorAssignManager.OfferMode)"
    local function weapons(npc)                     -- they should go with it; if one is left, it is removed afterwards
        s.arms = {}
        local eq = obj(npc:call("get_Equipment"))
        each(eq and obj(eq:call("get_Arms")), function(a) local g = obj(a:call("get_GameObject")) if g then s.arms[#s.arms + 1] = g:add_ref() end end)
    end
    local function erase(npc)                       -- the same two steps as the game
        local m, go, ty = single("SurvivorManager"), npc:call("get_GameObject"), npc:call("get_SurvivorType")
        local mine, info = addr(obj(m:call("get_Npc"))) == addr(npc), nil
        each(m:call("get_PrefabInfoList"), function(i)
            local g = i:call("get_RoleType") == 2 and obj(i:call("get_GameObject"))
            if g and addr(g) == addr(go) then info = i return true end
        end)
        if info then m:call("destroyPrefab", info) else kill:call(nil, go) end
        if mine then m:call("onRemoveNpc", ty) end
        told(string.format("character %s removed, %s", tostring(ty), info and "through its prefab" or "directly"))
    end
    local function scene_out(npc)                   -- the game removes it by itself, some frames later
        local m = single("SurvivorAssignManager")
        if not m then return false end
        m:call(SCENE_OUT, npc:call("get_SurvivorType"), LEVEL, 0)
        told("asked the game to take out the character of the saved game")
        return true
    end
    local function give_back(npc)                   -- the companion of the story goes on by itself
        try("behavior", function()
            local th = obj(npc:call("get_Think"))
            local bt = th and obj(th:call("get_BehaviorTree"))
            if bt then bt:call("set_Enabled", true) end
        end)
        try("directions", function()
            local c = obj(npc:call("get_NpcController"))
            if c then c:call("set_IsOverrideMoveDir", false) c:call("set_IsOverrideCharDir", false) end
        end)
        try("health", function()
            local h, j = obj(npc:call("get_HitPointController")), obj(npc:call("get_JackDominator"))
            if h then
                h:call("set_CurrentHitPoint", h:call("get_DefaultHitPoint"))
                if C.immune ~= nil then h:call("set_Invincible", C.immune) end
            end
            if j then j:call("set_ForbitJack", false) end
        end)
        told("the companion of the story is on its own again")
    end
    local function loosen()                         -- the second controller, as it was
        local p = C.pad
        if not p then return end
        try("motors", function() p:call("setMotorPower", 0, 0.0) p:call("setMotorPower", 1, 0.0) end)
        local t = p:get_type_definition()
        if t:is_a("via.hid.DualSenseDevice") then try("triggers", function() p:call("resetAdaptiveTriggerFeedback") end) end
        if t:is_a("via.hid.PSGamePadDevice") then try("light", function() p:call("resetLightBarColor") end) end
    end

    ------------------------------------------------ coming in and going out
    local function join()
        if not C.pad then return say("The second controller is missing. Turn it on and sign in with another user.", "Falta el segundo control. Prendelo e iniciá sesión con otro usuario.", 6) end
        C.who = (set.companion or not C.R) and "companion" or "playable"
        if C.R then C.R.anew() end
        C.joined, s.none, s.greeted, s.dark, C.bare = true, nil, nil, true, set.start == 1
        go_to("in")
        told("player 2 joins")
        news("Player 2 is joining...", "Entrando el jugador 2...", 30)
    end
    local function leave()
        told("player 2 leaves")
        C.leaving = true
        board.say(nil) board.say(nil, nil, 2)
        go_to("free")
    end
    -- Pressed again and again by someone who sees nothing happen yet, it is still one time: the character finishes arriving, and
    -- stays for a moment. The menu does not wait for that moment.
    function C.toggle(sure)
        if not C.p1 or C.n < (s.calm or 0) and not sure then return end
        if s.stage == "in" and not s.greeted and not s.none and C.n - s.t < PLAIN then return end
        s.calm = C.n + CALM
        if s.stage == "out" then join() elseif s.stage == "in" then leave() end
    end
    function C.nobody()                             -- this part of the game has no character for player 2
        if s.none then return end
        s.none = true
        told("there is no character for player 2 here")
        say("There is no character for player 2 in this part of the game. It will join as soon as there is one.",
            "En esta parte del juego no hay un personaje para el jugador 2. Entra apenas haya uno.", 7)
    end
    local STEPS = {
        ["in"] = function(t)
            if not here() or s.greeted then return end
            s.greeted, s.hello, s.calm = true, (s.hello or 0) + 1, C.n + CALM
            board.say(nil)
            if s.hello <= 2 then news("L3 + R3 for one second: options", "L3 + R3 un segundo: opciones", 6, 2) end
        end,
        free = function(t)                          -- not in the middle of a grab, a door or a change of character
            if C.menu then s.t = s.t + 1 return end
            local R = C.R
            if R and R.stage and t < PLAIN then return end
            if H.coming() and t < PLAIN then return end                    -- it is being created right now
            if C.p2 and alive(C.p2) and C.p2:call("get_IsJack") == true and t < PLAIN then return end
            try("items", C.keep)
            local npc = C.p2 and not C.real and alive(C.p2) and C.p2 or current()
            local lent = C.story
            if npc and (ours(npc) or lent) then
                try("enemies", H.let_go, npc)
                if lent then try("give back", give_back, npc)
                else
                    try("weapons", weapons, npc)
                    s.npc = npc:add_ref()
                    if s.saved then if not try("scene out", scene_out, npc) then s.saved = nil end end
                    if not s.saved then try("remove", erase, npc) end
                end
            end
            C.forget()
            C.joined, C.story = false, nil
            go_to("gone")
        end,
        gone = function(t)                          -- until the game has really taken it away
            local npc = s.npc
            if npc and alive(npc) then
                if s.saved and t > 120 then s.saved = nil told("the game did not take it out") try("remove", erase, npc) end
                if t < 300 then return end
                told("the character is still there")
            end
            if t < 10 then return end
            for _, g in ipairs(s.arms) do try("weapon left", function() if g:call("get_Valid") == true then told("a weapon was left: " .. tostring(g:call("get_Name"))) kill:call(nil, g) end end) end
            s.arms, s.npc, s.saved, C.made, C.leaving = {}, nil, nil, nil, nil
            try("controller", loosen)
            go_to("out")
            news("Player 2 left", "Salió el jugador 2", 4)
        end,
        out = function(t)
            if t >= 120 and s.dark then s.dark = nil try("ray tracing", C.rays_back) end
        end,
    }
    local function sweep()                          -- the one of an old saved game, right after loading it: it would walk around alone
        if s.old then
            local t = C.n - s.old_t
            if alive(s.old) and t < 120 then return end
            if alive(s.old) and t < 300 then
                if not s.forced then s.forced = true told("the game did not take it out") try("remove", erase, s.old) end
                return
            end
            s.old, s.forced, C.sweeping = nil, nil, nil
        elseif set.old_saves and not C.p2 and not H.coming() and C.n - s.seen < 600 and C.n % 5 == 0 then
            local npc = current()
            if not npc or not leftover(npc) then return end
            s.old, s.old_t, C.sweeping = npc:add_ref(), C.n, true
            if not try("scene out", scene_out, npc) then s.old_t = C.n - 120 end
        end
    end

    ------------------------------------------------ the buttons do not reach the game while a menu is open
    -- The game has a mask of blocked buttons, and it uses it too: what it had is given back.
    local block = {}
    local function hold_back(on)
        local is = single("InputSystem")
        local mask = is and obj(is:get_field("Inhibit"))
        if not mask then return end
        local now = mask:get_field("Bits") or 0
        if on then
            if not block.on or now ~= -1 then block.was = now end
            block.on = true
            if now ~= -1 then mask:set_field("Bits", -1) end
        elseif block.on then
            if now == -1 then mask:set_field("Bits", block.was or 0) end
            block.on, block.was = nil, nil
        end
        C.mask = block.on and block.was or now      -- what the game itself blocks: the same for the character of player 2
    end

    ------------------------------------------------ the menu
    local ALONE = { en = "Player 2 is not playing.", es = "El jugador 2 no está jugando." }
    local function option(name, label, help, more)  -- one that is only a value of the file
        local x = { label = label, help = help, get = function() return set[name] end, set = function(v) set[name] = v end }
        for k, v in pairs(more) do x[k] = v end
        return x
    end
    local function info(label, value, help) return { label = label, value = value, help = help } end      -- one that is only read
    local function fetch()                          -- player 2 next to player 1
        if not here() or C.menu or C.down or H.busy() or C.p2:call("get_IsJack") == true then return end
        try("bring", C.bring)
        told("player 2 brought back")
    end
    local PERCENT = { min = 40, max = 250, step = 10, unit = " %" }
    local CHIME = { page = "PAGE", move = "CURSOR_UD", change = "CURSOR_LR", ok = "DECIDE", no = "ERROR" }      -- like the game's options
    board = coop_menu({
        game = "RESIDENT EVIL 3", version = S.VERSION .. ", build " .. S.BUILD, lang = S.lang,
        area = function(p)
            if not C.view or p == 0 then return 0, 0, 1920, 1080 end
            return (p - 1) * 960, 0, 960, 1080
        end,
        ready = function(p) return C.p1 ~= nil and s.ready == true and not C.menu and H.busy() ~= true and not (p == 2 and C.bag and C.bag.open) end,
        opened = function(p) s.by, s.were = p, S.told() told("menu opened by player " .. p) S.chime("OPTION_MAIN", "OPEN") end,
        closed = function()
            S.chime("OPTION_MAIN", "CLOSE")
            if s.were ~= S.told() then told("options: " .. S.told()) end
        end,
        sound = function(what) if CHIME[what] then S.chime("OPTION_SUB", CHIME[what]) end end,
        tap = function(p) if p == 2 then fetch() end end,
        changed = S.save,
        pages = {
            { title = { en = "PLAY", es = "JUGAR" },
                { label = { en = "Resume", es = "Continuar" }, help = { en = "Close this menu and keep playing.", es = "Cierra este menú y sigue la partida." }, action = function() end, close = true },
                { label = function() return C.joined and { en = "Player 2 leaves", es = "Sale el jugador 2" } or { en = "Player 2 joins", es = "Entra el jugador 2" } end,
                    help = { en = "The same as holding the touchpad and pressing Options on the second controller.", es = "Lo mismo que mantener el panel táctil y apretar Options en el segundo control." },
                    enabled = function() return C.joined or C.pad ~= nil, { en = "There is no second controller.", es = "No hay un segundo control." } end, action = function() C.toggle(true) end, close = true },
                { label = { en = "Bring player 2 to player 1", es = "Traer al jugador 2 con el 1" },
                    help = { en = "The same as pressing L3 and R3 for a moment on the second controller.", es = "Lo mismo que apretar L3 y R3 un momento en el segundo control." },
                    enabled = function() return here(), ALONE end, action = fetch, close = true },
                option("enemies", { en = "Enemies with two players", es = "Enemigos con dos jugadores" }, { en = "How much it takes to bring them down while player 2 is playing.", es = "Cuánto aguantan mientras juega el jugador 2." },
                    { values = { { 100, { en = "Normal", es = "Normales" } }, { 150, { en = "Tougher", es = "Más resistentes" } }, { 200, { en = "Twice as tough", es = "El doble de resistentes" } } } }),
                option("alone", { en = "Getting up alone", es = "Levantarse solo" }, { en = "How long player 2 waits to get up, with little health, if player 1 does not come.", es = "Cuánto espera el jugador 2 para levantarse, con poca vida, si el jugador 1 no viene." },
                    { values = { { 30, "30 s" }, { 60, "60 s" }, { 0, { en = "Never", es = "Nunca" } } } }) },
            { title = { en = "PLAYER 2", es = "JUGADOR 2" },
                option("endless", { en = "Infinite ammo", es = "Balas infinitas" },
                    { en = "The reserve never runs out. With Both, the ammo player 1 carries is refilled too, and that stays in the saved game.",
                        es = "La reserva no se acaba. Con Los dos, también se llenan las balas que lleva el jugador 1, y así quedan en la partida." },
                    { values = { { 0, { en = "Off", es = "No" } }, { 1, { en = "Player 2", es = "Jugador 2" } }, { 2, { en = "Both", es = "Los dos" } } } }),
                option("damage", { en = "Damage taken", es = "Daño que recibe" }, { en = "How much health player 2 loses with each hit.", es = "Cuánta vida le saca cada golpe al jugador 2." },
                    { values = { { 2, { en = "Normal", es = "Normal" } }, { 1, { en = "Half", es = "La mitad" } }, { 0, { en = "None", es = "Nada" } } } }),
                option("start", { en = "Weapons on joining", es = "Armas al entrar" },
                    { en = "With Only their own, player 1 has to give them the rest. It changes the next time player 2 joins.",
                        es = "Con Solo las suyas, el resto se lo tiene que dar el jugador 1. Cambia la próxima vez que entra el jugador 2." },
                    { values = { { 0, { en = "All", es = "Todas" } }, { 1, { en = "Only their own", es = "Solo las suyas" } } } }),
                option("auto", { en = "Join automatically", es = "Entrar automáticamente" }, { en = "Player 2 joins as soon as a save is loaded, without pressing anything.", es = "El jugador 2 entra apenas carga la partida, sin apretar nada." }, { values = "switch" }),
                { label = { en = "Start over with their things", es = "Empezar de cero sus cosas" }, sure = { en = "Press again", es = "Apretá otra vez" },
                    help = { en = "Ammo, healing items, shortcuts and weapons, as they were the first time. What player 1 gave them is lost.",
                        es = "Balas, curas, atajos y armas, como la primera vez. Lo que le dio el jugador 1 se pierde." },
                    enabled = function() return not C.joined and s.stage == "out" and C.start_over ~= nil, { en = "Player 2 has to leave first.", es = "Primero tiene que salir el jugador 2." } end,
                    action = function()
                        if try("start over", C.start_over) then say("Player 2 will start over", "El jugador 2 va a empezar de cero", 4) end
                    end } },
            { title = { en = "CONTROLS", es = "CONTROLES" },
                { head = { en = "PLAYER 2'S CAMERA", es = "CÁMARA DEL JUGADOR 2" } },
                option("camera", { en = "Camera speed", es = "Velocidad de cámara" }, { en = "How fast player 2's camera turns.", es = "Qué tan rápido gira la cámara del jugador 2." }, PERCENT),
                option("aim", { en = "Aiming speed", es = "Velocidad al apuntar" }, { en = "How fast it turns while player 2 aims.", es = "Qué tan rápido gira mientras el jugador 2 apunta." }, PERCENT),
                option("assist", { en = "Aim assist", es = "Ayuda para apuntar" }, { en = "The right stick slows down while an enemy is under player 2's reticle.", es = "El stick derecho se frena mientras hay un enemigo bajo la mira del jugador 2." },
                    { values = { { -1, { en = "Like player 1", es = "Igual al jugador 1" } }, { 0, { en = "Off", es = "No" } }, { 50, { en = "Half", es = "A medias" } }, { 100, { en = "Full", es = "Completa" } } } }),
                option("invert", { en = "Invert vertical axis", es = "Invertir eje vertical" }, { en = "Pushing the right stick up looks down.", es = "Con el stick derecho hacia arriba, la cámara mira hacia abajo." }, { values = "switch" }),
                { head = { en = "SECOND CONTROLLER", es = "SEGUNDO CONTROL" } },
                option("vibration", { en = "Vibration", es = "Vibración" }, { en = "When player 2 shoots or gets hurt.", es = "Cuando el jugador 2 dispara o lo lastiman." }, { values = "switch" }),
                option("triggers", { en = "Trigger effect", es = "Efecto de los gatillos" }, { en = "L2 and R2 push back according to player 2's weapon.", es = "L2 y R2 se endurecen según el arma del jugador 2." },
                    { values = "switch", set = function(v)
                        set.triggers = v
                        if not v and C.pad and C.pad:get_type_definition():is_a("via.hid.DualSenseDevice") then C.pad:call("resetAdaptiveTriggerFeedback") end
                    end }),
                { label = { en = "Restore defaults", es = "Valores de fábrica" }, help = { en = "Puts every option in this menu back to its original value.", es = "Vuelve todas las opciones de este menú a su valor original." },
                    action = function()
                        for k, v in pairs(USUAL) do set[k] = v end
                        S.save()
                    end } },
            { title = { en = "HELP", es = "AYUDA" },
                { head = { en = "PLAYER 2'S BUTTONS", es = "BOTONES DEL JUGADOR 2" } },
                info({ en = "Join or leave", es = "Entrar o salir" }, { en = "Touchpad + Options", es = "Panel táctil + Options" },
                    { en = "Hold the touchpad and press Options, on the second controller.", es = "Mantené el panel táctil y apretá Options, en el segundo control." }),
                info({ en = "Come back to player 1", es = "Volver con el jugador 1" }, "L3 + R3",
                    { en = "A tap of both sticks. Holding them for one second opens this menu.", es = "Un toque de los dos sticks. Manteniéndolos un segundo se abre este menú." }),
                info({ en = "Inventory", es = "Inventario" }, { en = "Triangle", es = "Triángulo" },
                    { en = "Cross opens what can be done with an item and Square moves it. The game does not pause.", es = "Cruz abre lo que se puede hacer con un objeto y Cuadrado lo mueve. El juego no se detiene." }),
                info({ en = "Shortcuts", es = "Atajos" }, { en = "D-pad", es = "Cruceta" },
                    { en = "Weapons and items. They are assigned in the inventory.", es = "Armas y objetos. Se asignan desde el inventario." }),
                info({ en = "Next weapon", es = "Arma siguiente" }, { en = "L1 + D-pad up", es = "L1 + cruceta arriba" }, { en = "Goes through all of player 2's weapons.", es = "Recorre todas las armas del jugador 2." }),
                info({ en = "Use a healing item", es = "Usar una cura" }, { en = "L1 + D-pad left", es = "L1 + cruceta izquierda" }, { en = "The smallest one that is enough.", es = "La más chica que alcance." }),
                info({ en = "Dodge", es = "Esquivar" }, "R1",
                    { en = "The same as player 1. Jill steps aside; Carlos charges and, timed right, punches.", es = "Igual que el jugador 1. Jill se corre; Carlos embiste y, a tiempo, pega un puñetazo." }),
                info({ en = "Break free", es = "Soltarse" }, { en = "Tap Cross", es = "Cruz varias veces" }, { en = "When an enemy grabs player 2.", es = "Cuando un enemigo agarra al jugador 2." }),
                info({ en = "Help player 2 up", es = "Levantar al jugador 2" }, { en = "Stand next to them", es = "Quedarse al lado" },
                    { en = "When player 2 runs out of health, player 1 stays close to them for a few seconds.", es = "Cuando el jugador 2 se queda sin vida, el jugador 1 se queda cerca unos segundos." }),
                info({ en = "Pause", es = "Pausa" }, "Options", { en = "Either controller stops the game, and the same button goes on with it.", es = "Cualquiera de los dos controles frena el juego, y con el mismo botón sigue." }) },
            { title = { en = "REPORT", es = "INFORME" },
                { label = { en = "Mark this moment", es = "Marcar este momento" }, close = true,
                    help = { en = "Something looks wrong? The report will say what was going on right now.", es = "¿Viste algo mal? El informe va a decir qué estaba pasando justo ahora." },
                    enabled = function() return C.report ~= nil and C.p1 ~= nil end,
                    action = function()
                        try("mark", C.report.mark, s.by)
                        local n = C.report.n
                        say("Moment " .. n .. " marked in the report", "Momento " .. n .. " marcado en el informe", 4)
                    end },
                option("messages", { en = "Debug messages", es = "Mensajes de debug" }, { en = "The notices of the mod at the top of the screen. Problems are always shown.", es = "Los avisos del mod arriba de la pantalla. Los problemas se muestran siempre." }, { values = "switch" }),
                info({ en = "Report file", es = "Archivo del informe" }, S.REPORT, { en = "Close the game first, then copy it by FTP. It has no personal data.", es = "Primero cerrá el juego y después copialo por FTP. No tiene datos personales." }),
                info({ en = "Where to send it", es = "Dónde mandarlo" }, S.PLACE, { en = "In Issues, New issue. Say what you were doing and attach the report.", es = "En Issues, New issue. Contá qué estabas haciendo y adjuntá el informe." }),
                info({ en = "Last run", es = "Sesión anterior" }, function()
                        if not S.past then return { en = "Ended well", es = "Terminó bien" } end
                        return S.past.ended == "crash" and { en = "The game crashed", es = "Se cerró el juego" } or { en = "Was cut short", es = "Quedó cortada" }
                    end, function()
                        if not S.past then return { en = "Nothing to send about it.", es = "No hay nada para mandar de esa." } end
                        return { en = "Its report was kept apart: re3coop_crash.txt, in the same folder.", es = "Su informe quedó aparte: re3coop_crash.txt, en la misma carpeta." }
                    end),
                info({ en = "Version", es = "Versión" }, S.VERSION .. ", build " .. S.BUILD, { en = "The report says it too, in its first line.", es = "El informe también la dice, en su primera línea." }) },
        },
    })
    C.board = board

    ------------------------------------------------ how much enemies take
    -- The game multiplies what each hit takes from an enemy by a number that depends on the difficulty. With two players it can be smaller: they
    -- stagger and lose their head as always, but it takes more to bring them down.
    try("enemies", function()
        sdk.hook(sdk.find_type_definition(N .. "GameRankSystem"):get_method("getRankEnemyDamageRate"), nil, function(ret)
            if set.enemies <= 100 or not C.p2 then return ret end
            local was = sdk.to_float(ret)
            local rate = was * 100 / set.enemies
            if not s.tough then s.tough = true told(string.format("enemies take %d %%: what a hit takes goes from %.2f to %.2f", set.enemies, was, rate)) end
            return sdk.float_to_ptr(rate)
        end)
    end)

    ------------------------------------------------ either controller stops the game
    -- Options alone on the second controller. With the touchpad it means leaving, so it waits for a moment without anything else, or for it to
    -- be let go. The game has a list of buttons that count as pressed, next to the one of the blocked ones: the one of the pause goes there for
    -- one frame, and the game does the rest, as when player 1 presses it.
    local PAUSE, WAITS = 1 << 20, 6                 -- InputDefine.Kind, and frames
    local function force(on)
        local is = single("InputSystem")
        local list = is and obj(is:get_field("Force"))
        if not list then return false end
        local now = list:get_field("Bits") or 0
        list:set_field("Bits", on and now | PAUSE or now & ~PAUSE)
        return true
    end
    local function stop_game(b)                     -- b: the buttons of the second controller
        local go = false
        if b & OPTIONS == 0 then go = (s.alone or 0) > 0 s.alone = 0
        elseif b ~= OPTIONS or s.alone == nil then s.alone = -1
        elseif s.alone >= 0 then
            s.alone = s.alone + 1
            if s.alone >= WAITS then go, s.alone = true, -1 end
        end
        if not go or not here() or C.leaving or board.open or H.busy() then return end      -- in a scene it would ask whether to skip it
        local gui = single("gui.GUIMaster")
        local paused = gui and gui:call("get_IsOpenPause") == true
        if C.menu and not paused then return end        -- the inventory and the map are player 1's
        s.forced = force(true)
        told(not s.forced and "the pause cannot be asked for" or "player 2 presses the pause, " .. (paused and "to go on" or "to stop the game"))
    end

    ------------------------------------------------ player 2 cannot move
    -- After some scenes their character stays where it is, whatever is pressed. When someone pushes the stick one way and another for five
    -- seconds and nothing happens, the report keeps what the character was doing, and player 2 reads how to get out of it.
    local HINT = 2700                               -- frames between two hints
    local PUSHED, STAYS, MARKS = 300, 0.15, 5       -- frames pushing, metres, and how many times it goes into the report
    local function beat(c)                          -- how far their motion is: nobody's goes on while the game is stopped by something to read
        local m = obj(c:call("get_Motion"))
        local l = m and obj(m:call("getLayer", 0))
        return l and l:call("get_Frame") or 0
    end
    local function stuck(l)                         -- l: their stick
        local k = s.push
        if not l or not here() or not s.greeted or C.menu or C.down or board.open or H.busy() or C.bag and C.bag.open or (C.mask or 0) & 1 ~= 0 then s.push = nil return end
        if l.x * l.x + l.y * l.y < 0.4 then
            if k and C.n - k.last > PUSHED then s.push = nil end
            return
        end
        local p = C.tr2:call("get_Position")
        if not k or (p.x - k.x) ^ 2 + (p.y - k.y) ^ 2 + (p.z - k.z) ^ 2 > STAYS * STAYS then k = { x = p.x, y = p.y, z = p.z, n = 0, ways = 0 } s.push = k end
        local now = beat(C.p1) + beat(C.p2)
        k.last, k.beat, now = C.n, now, now ~= k.beat
        if not now then return end
        k.n = k.n + (C.p2:call("get_IsJack") == true and 0.3 or 1)          -- a grab holds them for a while
        k.ways = k.ways | 1 << floor(math.atan(l.y, l.x) / (math.pi / 2) + 0.5) % 4      -- right, up, left, down
        if k.n < PUSHED or k.ways & (k.ways - 1) == 0 then return end
        s.push, s.stuck = nil, (s.stuck or 0) + 1
        told("player 2 pushes the stick and does not move")
        if s.stuck <= MARKS and C.report then C.report.mark(2, "player 2 cannot move") end
        if C.n - (s.freed or -99999) > HINT then
            s.freed = C.n
            say("Stuck? Hold the touchpad and press Options to leave, and again to come back", "¿No se mueve? Mantené el panel táctil y apretá Options para salir, y otra vez para volver a entrar", 8, 2)
        end
    end

    ------------------------------------------------ every frame
    local function pressed(p)
        local l = p:call("get_AxisL")
        return { buttons = p:call("get_Button") or 0, x = l.x, y = l.y }
    end
    function S.step(ready)                          -- before the buttons do anything else; ready: player 1 is in the game
        s.ready = ready
        if s.forced then s.forced = nil try("pause", force, false) end      -- first of all, whatever happens next: it is only for one frame
        local pads = { ready and C.pad1 and pressed(C.pad1) or false, ready and C.pad and pressed(C.pad) or false }
        if board.open and (not ready or C.menu or H.busy()) then board.shut() end
        board.step(pads)
        C.off2 = board.holds(2)                     -- what player 2 presses is for the menu; for player 1, the game has to be told
        try("block", hold_back, board.holds(1))
        if __draw then __draw.high = board.open and (C.view and board.open or 1) or nil end      -- that half goes over the interface of the game
        if not ready then s.seen = nil return end
        if not s.seen then                          -- a saved game has just loaded
            s.seen, s.tried = C.n, nil
            if s.stage == "out" and C.n - (s.hinted or -99999) > HINT * 4 then
                s.hinted, s.hint = C.n, C.n - HINT + 300     -- on the screen, not at the same time as this one
                if C.pad then S.news("Save loaded. Player 2: hold the touchpad and press Options.", "Partida cargada. Jugador 2: mantené el panel táctil y apretá Options.")
                else
                    s.missing = true
                    log.info("@" .. S.text("Save loaded. Second controller missing: turn it on and sign in with another user.", "Partida cargada. Falta el segundo control: prendelo e iniciá sesión con otro usuario."))
                end
            end
        end
        if s.missing and C.pad then
            s.missing = nil
            if s.stage == "out" then S.news("Second controller ready. Hold the touchpad and press Options.", "Segundo control listo. Mantené el panel táctil y apretá Options.") end
        end
        local b = pads[2] and pads[2].buttons or 0
        if b & ~(s.bits or 0) ~= 0 then                 -- for the log: which buttons this controller gives, each one once
            told(string.format("second controller: button %x", b & ~(s.bits or 0)))
            s.bits = (s.bits or 0) | b
        end
        local both = b & TOUCH ~= 0 and b & OPTIONS ~= 0
        if both and not s.both and not C.menu and not board.open then C.toggle() end
        if s.stage == "out" and b ~= 0 and not both and not s.both and not C.menu and not board.open and C.n - (s.hint or -99999) > HINT then
            s.hint = C.n
            news("Player 2: hold the touchpad and press Options to join", "Jugador 2: mantené el panel táctil y apretá Options para entrar", 6)
        end
        s.both = both
        try("pause", stop_game, b)
        if set.auto and s.stage == "out" and not s.tried and C.pad and C.n - s.seen > 60 and not H.busy() then
            s.tried = true
            if S.past and S.past.soon == true and not s.waited then     -- so that nobody is left with a game that goes down every time it loads
                s.waited = true
                told("the run before this one ended right after player 2 joined: this time it waits for the buttons")
                say("Last time the game went down as player 2 joined, so this time it waits: hold the touchpad and press Options",
                    "La última vez el juego se cerró cuando entraba el jugador 2, así que esta vez espera: mantené el panel táctil y apretá Options", 12)
            else join() end
        end
        try("sweep", sweep)
        try("stuck", stuck, pads[2])
        if C.n % 4 == 0 then try("saves", clean_saves) end
        local gone = C.p2 ~= nil and not C.pad      -- without its controller player 2 stands still: better to say why
        if gone ~= (s.gone == true) then
            s.gone = gone
            if gone then say("The second controller is missing", "Falta el segundo control", 1e6, 2) else board.say(nil, nil, 2) end
        end
        try("session " .. s.stage, STEPS[s.stage], C.n - s.t)
    end
    return S
end
