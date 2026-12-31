-- The session of player 2 (ingame/session.lua) against a pretend game: coming in, going out, whose the companion is, the options
-- and their file, the messages in both languages and the buttons that must not reach the game. Run it from the repository.
local bad, good = 0, 0
local function check(what, ok, more)
    if ok then good = good + 1 print("OK   " .. what) else bad = bad + 1 print("FAIL " .. what .. (more and "  -> " .. tostring(more) or "")) end
end

---------------------------------------------------------------- the pretend game
local now, lines, missing, files, language = 0, {}, {}, {}, 1
os.clock = function() return now end
log = { info = function(s) lines[#lines + 1] = s end }
local function said(s) for _, l in ipairs(lines) do if l:find(s, 1, true) then return true end end return false end
json = {
    load_file = function(n) return files[n] end,
    dump_file = function(n, o) local c = {} for k, v in pairs(o) do c[k] = v end files[n] = c files.writes = (files.writes or 0) + 1 return true end,
    dump_string = function(o) local k = {} for n, v in pairs(o) do k[#k + 1] = n .. "=" .. tostring(v) end table.sort(k) return table.concat(k, ",") end,
}
local screen = {}                                       -- what was drawn in this frame
imgui = { push_font_size = function() end, pop_font_size = function() end, calc_text_size = function(s) return { x = #s * 10, y = 20 } end }
draw = setmetatable({ text = function(s, x) screen[#screen + 1] = { s = s, x = x } end }, { __index = function() return function() end end })
local function shows(s) for _, l in ipairs(screen) do if l.s:find(s, 1, true) then return l.x end end return nil end

local last = 0x1000
local ARE = { ["via.hid.DualSenseDevice"] = { ["via.hid.PSGamePadDevice"] = true } }
local function make(ty, m, f)                           -- a managed object
    last = last + 0x100
    local o = { m = m or {}, f = f or {}, a = last, alive = true }
    function o:call(n, ...)
        local k = self.m[n:match("^[%w_]+")]
        if k == nil then missing[#missing + 1] = ty .. ":" .. n return nil end
        if type(k) == "function" then return k(self, ...) end
        return k
    end
    function o:get_field(n) return self.f[n] end
    function o:set_field(n, v) self.f[n] = v end
    function o:get_address() return self.a end
    function o:add_ref() return self end
    function o:get_type_definition() return { is_a = function(_, n) return ty == n or (ARE[ty] or {})[n] == true end, get_full_name = function() return ty end } end
    return o
end
local singles, killed = {}, {}
local C, H, S, W
local names = {}                                        -- of the sounds of the game, by their number
local hooks = {}                                        -- what the mod does after a function of the game, by its name
sdk = {
    hook = function(m, before, after) assert(before == nil) hooks[m.name] = after end, to_float = function(x) return x.float end, float_to_ptr = function(x) return { float = x } end,
    find_type_definition = function(n) return { get_method = function(_, k) return { name = k, call = function(_, _, g) killed[#killed + 1] = g g.alive = false if g.owner then g.owner.alive = false end end } end, name = n,
        get_field = function(_, k) if W and W.mute then error("no such thing") end return not k:find("ROTATE") and { get_data = function() local id = #names + 1 names[id] = n .. "." .. k return id end } or nil end } end,
    call_native_func = function() return language end,
    get_managed_singleton = function(n) return singles[(n:gsub("^offline%.", ""))] end,
}

---------------------------------------------------------------- one world for each group of tests
local function person(ty, in_world)                     -- a character with its companion things
    local go = make("via.GameObject", { get_Valid = function(o) return o.alive end, get_Name = "go" })
    local arm = make("Arm", { get_GameObject = make("via.GameObject", { get_Valid = function(o) return o.alive end, get_Name = "wp0000" }) })
    local tree, ctrl = make("Tree", { set_Enabled = function(o, v) o.on = v end }), make("NpcController", {})
    ctrl.m.set_IsOverrideMoveDir = function(o, v) o.move = v end
    ctrl.m.set_IsOverrideCharDir = function(o, v) o.char = v end
    local hp = make("HitPoint", { get_DefaultHitPoint = 1200, set_CurrentHitPoint = function(o, v) o.now = v end, set_Invincible = function(o, v) o.immune = v end })
    local jack = make("Jack", { set_ForbitJack = function(o, v) o.no = v end })
    local c = make("offline.survivor.npc.NpcCondition", { get_SurvivorType = ty, get_GameObject = go, get_IsJack = false, get_NpcController = ctrl, get_HitPointController = hp, get_JackDominator = jack,
        get_Think = make("Think", { get_BehaviorTree = tree }), get_Equipment = make("Equipment", { get_Arms = { arm } }) })
    c.go, c.arm, c.tree, c.ctrl, c.hp, c.jack = go, arm, tree, ctrl, hp, jack
    c.m.get_Motion = W.motion
    go.owner = c
    if in_world then W.npc = c end
    return c
end
local function pad(ty)
    local p = make(ty or "via.hid.DualSenseDevice", { get_Button = function(o) return o.b or 0 end, get_AxisL = function(o) return { x = o.x or 0, y = o.y or 0 } end })
    p.motor, p.reset, p.light = {}, 0, 0
    p.m.setMotorPower = function(o, i, v) o.motor[i] = v end
    p.m.resetAdaptiveTriggerFeedback = function(o) o.reset = o.reset + 1 end
    p.m.resetLightBarColor = function(o) o.light = o.light + 1 end
    return p
end
local function world(o)                                 -- o: file (options), items (player2.json), past (last_run.json), npc, jill, tongue, pad
    o = o or {}
    lines, missing, files, killed, screen, language = {}, {}, { ["coop_settings.json"] = o.file, ["player2.json"] = o.items, ["last_run.json"] = o.past }, {}, {}, o.tongue or 1
    W = { at = { x = 0, y = 0, z = 0 }, busy = false, coming = false, prefabs = {}, outs = {}, removed = {}, let = {}, asks = {}, kept = 0, rays = 0, brought = 0, forgot = 0, chosen = 0 }
    local layer = make("via.motion.TreeLayer", { get_Frame = function() if not W.paused then W.beat = (W.beat or 0) + 1 end return W.beat or 0 end })
    W.motion = make("via.motion.Motion", { getLayer = function(_, i) return i == 0 and layer or nil end })
    W.tr2 = make("via.Transform", { get_Position = function() return W.at end })
    dofile("ingame/menu.lua") dofile("ingame/session.lua")
    __draw = {}
    S = __session
    singles["SurvivorManager"] = make("SurvivorManager", {
        get_Npc = function() return W.npc end, get_PrefabInfoList = function() return W.prefabs end,
        destroyPrefab = function(_, i) W.through = i i.go.alive = false i.npc.alive = false W.npc = nil end,
        onRemoveNpc = function(_, ty) W.removed[#W.removed + 1] = ty W.npc = nil end })
    singles["gamemastering.NpcManager"] = make("NpcManager", { get_ActivePartnerCondition = function() return W.npc end, set_IsRequestSaveIgnoreNpc = function(_, v) W.ignore = v end })
    singles["SurvivorAssignManager"] = make("SurvivorAssignManager", { sceneOut = function(_, ty, why, mode) W.outs[#W.outs + 1] = { ty, why, mode } W.out_at = C.n end })
    W.mask = make("ButtonMaskBit", {}, { Bits = 0 })
    W.force = make("ButtonMaskBit", {}, { Bits = 0 })
    singles["InputSystem"] = make("InputSystem", {}, { Inhibit = W.mask, Force = W.force })
    W.rung, W.about = {}, {}                            -- the sounds of the game's menus that were asked for, and about what
    local about = make("EsWwisePropertyIngameBehavior")
    for _, k in ipairs({ "ItemId", "CombinedItemId", "WeaponId", "NewDecideType" }) do about.m["set_" .. k] = function(_, v) W.about[k] = v end end
    singles["gui.GUIMaster"] = make("GUIMaster", { getWwisePropertyIngameBehavior = about, get_IsOpenPause = function() return W.halted == true end,
        get_WwiseTargetOperationTrigger = {}, wwiseTriggerTarget = function(_, id) W.rung[#W.rung + 1] = names[id]:gsub("^offline%.gui%.[%w_]+%.GUI_", "") end })
    C = { n = 1000, p1 = nil, pad = o.pad ~= false and pad(o.pad) or nil, pad1 = pad() }
    C.keep = function() W.kept = W.kept + 1 end
    C.start_over = function() W.over = (W.over or 0) + 1 return true end
    C.report = { n = 0, mark = function(who, why) C.report.n, W.marked, W.why = C.report.n + 1, who, why end }
    C.rays_back = function() W.rays = W.rays + 1 end
    C.bring = function() W.brought = W.brought + 1 end
    C.forget = function() W.forgot = W.forgot + 1 C.p2, C.tr2, C.view, C.story = nil, nil, nil, nil end
    H = { try = function(what, f, ...) local ok, e = pcall(f, ...) if not ok then log.info("ERROR " .. what .. ": " .. tostring(e)) end return ok and e ~= false end,
        alive = function(x) return x ~= nil and x.alive == true end, single = function(n) return singles[n] end,
        each = function(l, f) for _, x in ipairs(l or {}) do if f(x) then return end end end, addr = function(x) return x and x:get_address() or 0 end, obj = function(x) return x end,
        let_go = function(c) W.let[#W.let + 1] = c end, busy = function() return W.busy end, coming = function() return W.coming end }
    if o.npc then person(o.npc, true) end
    S.start(C, H)
    W.p1 = make("PlayerCondition", { get_SurvivorType = o.jill == false and 0 or 2, get_Motion = W.motion })
end
local function frames(n, playing)                       -- n frames; the game makes the character some frames after player 2 joins
    for _ = 1, n or 1 do
        C.n, now = C.n + 1, now + 1 / 60
        C.p1 = playing ~= false and W.p1 or nil
        if W.out_at and W.npc and C.n - W.out_at > (W.slow or 3) then W.npc.alive = false W.npc = nil W.out_at = nil end
        S.step(playing ~= false)
        if W.force.f.Bits ~= 0 then W.asks[#W.asks + 1] = { at = C.n, bits = W.force.f.Bits } end
        if playing ~= false and C.joined and not C.leaving and not C.sweeping and not C.p2 and not W.empty then
            if W.npc then C.claim(W.npc, false) C.p2, C.tr2, C.view = W.npc, W.tr2, true
            else
                W.coming = true
                W.wait = (W.wait or 0) + 1
                if W.wait > 20 then
                    W.wait, W.coming = nil, false
                    local c = person(0, true)
                    local i = make("PrefabInfo", { get_RoleType = 2, get_GameObject = c.go }) i.go, i.npc = c.go, c
                    W.prefabs = { make("PrefabInfo", { get_RoleType = 1, get_GameObject = c.go }), i }
                    C.claim(c, true) C.p2, C.tr2, C.view = c, W.tr2, true
                end
            end
        end
        screen = {}
        C.board.draw()
    end
end
local TOUCH, OPTIONS, L3R3, CROSS, CIRCLE, UP, DOWN, LEFT, RIGHT, L1, R1 = 0x10000, 0x8000, 4096 | 8192, 32, 128, 1, 2, 4, 8, 256, 1024
local function press(p, b, n) p.b = b frames(n or 3) p.b = 0 frames(3) end
local function tap() C.pad.b = TOUCH frames(5) C.pad.b = TOUCH | OPTIONS frames(5) C.pad.b = 0 frames(1) end
local function both() while C.n < (C.session.calm or 0) do frames(1) end tap() end      -- once the last time is over
local function rang(...) local want, got = table.concat({ ... }, " "), table.concat(W.rung, " ") W.rung = {} return want == got, got end
local function clean(what) for _, l in ipairs(lines) do if l:find("ERROR", 1, true) then return check(what .. ": no errors", false, l) end end check(what .. ": no errors", #missing == 0, table.concat(missing, " ")) end

---------------------------------------------------------------- nothing happens until player 2 asks
world()
frames(30, false)
check("in the main menu nothing is asked", not C.joined and W.npc == nil and #lines <= 1, table.concat(lines, " / "))
frames(200)
check("a loaded game goes on alone", not C.joined and not C.p2 and C.session.stage == "out")
check("it says how to join, once", said("@Save loaded. Player 2: hold the touchpad and press Options."))
check("nothing on the screen", #screen == 0)
check("the request about the saved games is not touched", W.ignore == nil)
frames(150)
C.pad.b = OPTIONS frames(5) C.pad.b = 0 frames(5)
check("Options alone does not join", not C.joined)
check("whoever touches the second controller reads how to join", shows("hold the touchpad and press Options to join") ~= nil)
C.pad.b = TOUCH frames(5) C.pad.b = 0 frames(5)
check("the touchpad alone does not join", not C.joined)
C.pad1.b = TOUCH | OPTIONS frames(5) C.pad1.b = 0 frames(5)
check("player 1 does not make player 2 join by accident", not C.joined)

---------------------------------------------------------------- in
both()
check("touchpad and Options: player 2 joins", C.joined == true and C.session.stage == "in")
local seen = {} for _, l in ipairs(lines) do local k = l:match("second controller: button (%x+)") if k then seen[#seen + 1] = k end end
check("the log says once which buttons the second controller gives", table.concat(seen, " ") == "8000 10000", table.concat(seen, " "))
check("it says so while it loads", shows("Player 2 is joining...") ~= nil)
frames(60)
check("the character is of the mod", C.p2 ~= nil and C.made == C.p2 and C.story == nil and said("made for player 2"))
check("the message goes away", shows("joining") == nil)
check("and the options are explained, on the half of player 2", (shows("L3 + R3 for one second: options") or 0) > 960)
check("the saved game will not have it", W.ignore == true)
W.ignore = false                                        -- the game clears it when it saves
frames(4)
check("also the next one", W.ignore == true)

---------------------------------------------------------------- out
frames(120)
C.pad.b = TOUCH | OPTIONS frames(3)
local gone = C.p2 or W.npc
check("the same buttons: out", C.leaving == true or C.session.stage ~= "in")
frames(60) C.pad.b = 0 frames(30)
check("held for a while it is still only one press", C.joined == false and C.session.stage == "out", C.session.stage)
check("the items are saved first", W.kept == 1)
check("the enemies let go", #W.let == 1)
check("removed through its prefab, as the game does", W.through ~= nil and W.through.m.get_RoleType == 2 and W.removed[1] == 0)
check("a weapon left on the floor is removed", #killed == 1 and killed[1].m.get_Name == "wp0000")
check("the second controller is as it was", C.pad.motor[0] == 0 and C.pad.motor[1] == 0 and C.pad.reset == 1 and C.pad.light == 1)
check("nobody is left", C.p2 == nil and C.made == nil and C.leaving == nil and W.npc == nil)
check("it says that player 2 left", said("player 2 leaves") and shows("Player 2 left") ~= nil)
check("the saved games are the ones of the game again", W.ignore == false)
frames(130)
check("ray tracing comes back once the screen is whole", W.rays == 1)
frames(300)
check("it does not come back by itself", not C.joined and W.rays == 1)
both() frames(60)
check("in again", C.p2 ~= nil and C.joined)
both() frames(60)
check("and out again", C.p2 == nil and not C.joined and C.session.stage == "out")
both() frames(60)
check("the third time it no longer explains the options", C.p2 ~= nil and shows("L3 + R3") == nil)
clean("in and out")

---------------------------------------------------------------- going out waits for the right moment
world() frames(100) both() frames(60)
C.p2.m.get_IsJack = true
both() frames(120)
check("not in the middle of a grab", C.leaving == true and C.p2 ~= nil and C.p2.alive)
C.p2.m.get_IsJack = false
frames(20)
check("right after it", C.p2 == nil and not C.joined)
world() frames(100) both() frames(60)
C.menu = true
C.toggle(true) frames(2000)
check("nor behind the inventory of player 1, however long", C.p2 ~= nil)
C.menu = nil
frames(20)
check("when it closes, yes", C.p2 == nil and not C.joined)
world() frames(100) both() frames(60)
C.p2.m.get_IsJack = true
both() frames(1200)
check("a grab that never ends does not keep it for ever", C.p2 == nil and not C.joined)
world() frames(100) both() frames(5)
check("(it is still being created)", W.coming == true and C.p2 == nil)
frames(45) world() frames(100) W.empty = true both() W.coming = true frames(200)
both() frames(60)
check("while the character is being created pressing again does nothing", C.leaving == nil and C.joined)
frames(700) both() frames(60)
check("unless it takes far too long; and then it waits for it", C.leaving == true)
W.coming, W.empty = false, nil
person(0, true) C.made = W.npc
frames(30)
check("and takes away the one that had just arrived", W.npc == nil and not C.joined and C.session.stage == "out", C.session.stage)
clean("the right moment")

---------------------------------------------------------------- the companion of the story
world({ npc = 0, jill = true })
frames(700)
local story = W.npc
check("without old saves, nobody touches the companion of the story", W.npc == story and story.alive and #W.outs == 0 and W.ignore == nil)
both() frames(60)
check("player 2 plays with it", C.p2 == story and C.story == true and C.made == nil and said("the one of the story"))
check("and it stays in the saved game", W.ignore == nil)
story.hp.immune, C.immune = false, true                 -- (what coop.lua does so that it can be hurt)
both() frames(60)
check("on leaving it is given back, not removed", C.p2 == nil and not C.joined and story.alive and W.npc == story and W.through == nil and #killed == 0 and #W.outs == 0)
check("with its own head, health and grabs", story.tree.on == true and story.ctrl.move == false and story.ctrl.char == false and story.hp.now == 1200 and story.jack.no == false)
check("and it cannot die again", story.hp.immune == true)
clean("the companion of the story")

---------------------------------------------------------------- the one that earlier versions left in the saved games
world({ npc = 0, items = { version = 1 } })
check("the first time it notes that there were test versions here", files["coop_settings.json"].old_saves == true)
local stray = W.npc
frames(20)
check("the character left in the saved game is taken out", W.npc == nil and not stray.alive and #W.outs == 1 and W.outs[1][1] == 0 and W.outs[1][2] == 4 and W.outs[1][3] == 0)
frames(10)
check("and then player 2 may join", C.sweeping == nil)
both() frames(60)
check("with a new one", C.p2 ~= nil and C.made == C.p2)
clean("left in the saved game")
world({ npc = 0, file = { old_saves = true } }) W.slow = 1e9
frames(10)
check("while it goes, nobody is adopted", C.sweeping == true)
frames(130)
check("if the game does not take it out, it is removed", W.npc == nil and W.removed[1] == 0 and said("did not take it out"))
frames(10)
check("and that ends", C.sweeping == nil)
clean("left in the saved game, by hand")
world({ npc = 0, jill = false, file = { old_saves = true } })
frames(100)
check("playing as Carlos it is not touched", W.npc ~= nil and #W.outs == 0)
world({ file = { old_saves = true } })
frames(700) person(0, true) frames(100)
check("a Carlos that arrives with the story is not touched", W.npc ~= nil and #W.outs == 0)
world({ npc = 7, file = { old_saves = true } })
frames(100)
check("nor another character", W.npc ~= nil and #W.outs == 0)

---------------------------------------------------------------- which character it is
world() frames(100)
C.R = { asked = 0, anew = function() C.R.asked = C.R.asked + 1 end }
both() frames(60)
check("player 2 is the playable character", C.who == "playable" and C.R.asked == 1)
C.who = "companion"                                     -- (playable.lua, when it fails twice)
both() frames(150)
both() frames(60)
check("one that failed is tried again the next time", C.joined and C.who == "playable" and C.R.asked == 2)
world({ file = { companion = true } }) frames(100)
C.R = { anew = function() end }
both() frames(60)
check("with the word in the file, a companion", C.who == "companion")
S.set.endless = 1 S.save()
check("and the word stays in the file", files["coop_settings.json"].companion == true)
clean("which character")

---------------------------------------------------------------- pressing without waiting
world() frames(100)
local ins, outs = 0, 0
local function count() ins, outs = 0, 0 for _, l in ipairs(lines) do if l:find("player 2 joins", 1, true) then ins = ins + 1 elseif l:find("player 2 leaves", 1, true) then outs = outs + 1 end end return ins * 10 + outs end
for _ = 1, 10 do tap() end                              -- ten times in two seconds
check("many presses in a row while it loads are only one", count() == 10 and C.p2 ~= nil and C.joined, count())
frames(200) tap() tap() tap() tap()
check("the same when leaving", count() == 11 and C.joined == false and C.session.stage == "out", count())
for _ = 1, 60 do tap() end frames(200)
check("and pressing for ever never breaks it", (C.session.stage == "in") == (C.p2 ~= nil) and C.leaving == nil and count() // 10 - count() % 10 == (C.joined and 1 or 0), count())
clean("pressing without waiting")

---------------------------------------------------------------- nobody to play with
world() frames(100) W.empty = true both() frames(5)
C.nobody() C.nobody() frames(2)
check("no character here: it says so", shows("There is no character for player 2 in this part") ~= nil)
frames(60)
both() frames(30)
check("and it can leave", not C.joined and C.session.stage == "out", C.session.stage)
clean("nobody to play with")

---------------------------------------------------------------- controllers
world({ pad = false })
frames(20)
check("without the second controller it asks for it", said("@Save loaded. Second controller missing"))
C.toggle() frames(3)
check("and does not join", not C.joined and shows("The second controller is missing") ~= nil)
C.pad = pad() frames(3)
check("when it appears, it says how", said("@Second controller ready"))
frames(60)
both() frames(60)
local was = C.pad
C.pad = nil frames(3)
check("if it turns off while playing, player 2 is told", (shows("The second controller is missing") or 0) > 960)
C.pad = was frames(3)
check("and when it comes back the message goes", shows("missing") == nil)
clean("controllers")
world({ pad = "via.hid.GamePadDevice" }) frames(100) both() frames(60) both() frames(60)
check("a plain controller has no triggers and no light to give back", C.pad.reset == 0 and C.pad.light == 0 and C.pad.motor[0] == 0)
clean("a plain controller")

---------------------------------------------------------------- the menu and the options
world() frames(100) both() frames(400)
C.pad.b = L3R3 frames(30) C.pad.b = 0 frames(3)
check("a short L3 + R3 brings player 2, without the menu", W.brought == 1 and not C.board.open)
C.pad.b = L3R3 frames(70)
check("one second: the menu", C.board.open == 2 and C.off2 == true)
C.pad.b = 0 frames(5)
check("on the half of player 2, over everything", (shows("RESIDENT EVIL 3") or 0) > 960 and __draw.high == 2)
check("with its version, and which build is running", shows(S.VERSION .. ", build " .. S.BUILD) ~= nil)
check("player 1 keeps playing", W.mask.f.Bits == 0)
check("on Play", shows("Player 2 leaves") ~= nil and shows("Resume") ~= nil)
press(C.pad, R1)
check("L1 and R1 change the page", shows("Infinite ammo") ~= nil)
press(C.pad, RIGHT)
check("an option changes", S.set.endless == 1)
check("and is saved", files["coop_settings.json"].endless == 1)
local w = files.writes
frames(300)
check("only when something changes", files.writes == w)
check("there is only one kind of character: nothing to choose", shows("Character") == nil and shows("Companion") == nil)
press(C.pad, R1) press(C.pad, RIGHT, 40)
check("held, a number keeps going", S.set.camera > 110, S.set.camera)
press(C.pad, UP)
check("up from the first goes round to the last", shows("its original value") ~= nil)
press(C.pad, CROSS)
check("back to the usual", S.set.camera == 100 and S.set.endless == 0 and files["coop_settings.json"].camera == 100)
C.pad.b = CIRCLE frames(3)
check("Circle closes it, and the game does not get that Circle", not C.board.open and C.off2 == true)
C.pad.b = 0 frames(2)
check("afterwards it does", C.off2 == false and __draw.high == nil)
C.pad.b = L3R3 frames(70) C.pad.b = 0 frames(5) press(C.pad, DOWN) press(C.pad, CROSS) frames(60)
check("player 2 leaves from the menu", not C.joined and not C.board.open)
C.pad.b = L3R3 frames(70) C.pad.b = 0 frames(5)
check("without player 2 the menu takes the middle of the screen", C.board.open == 2 and (shows("RESIDENT EVIL 3") or 0) < 960 and __draw.high == 1)
press(C.pad, DOWN)
check("and offers to join", shows("Player 2 joins") ~= nil)
press(C.pad, DOWN)
check("what cannot be done says why", shows("Player 2 is not playing.") ~= nil)
press(C.pad, UP) press(C.pad, CROSS) frames(60)
check("player 2 joins from the menu", C.joined and C.p2 ~= nil)
clean("the menu")

---------------------------------------------------------------- the pages to read and to report
world() frames(100) both() frames(400)
local function menu(i) local p = i == 1 and C.pad1 or C.pad p.b = L3R3 frames(70) p.b = 0 frames(5) return p end
local function pages(p, n) for _ = 1, n do press(p, R1) end end
pages(menu(2), 3)
check("the fourth page says which buttons player 2 has", shows("PLAYER 2'S BUTTONS") ~= nil and shows("Touchpad + Options") ~= nil and shows("L1 + D-pad left") ~= nil and shows("Stand next to them") ~= nil)
local was = S.told()
for _ = 1, 9 do press(C.pad, RIGHT) press(C.pad, CROSS) press(C.pad, DOWN) end
check("they are only to be read", S.told() == was and C.board.open == 2 and C.joined)
pages(C.pad, 1)
check("the fifth: the report, where it is and where to send it", shows("Mark this moment") ~= nil and shows("/data/re3core/re3coop.txt") ~= nil and shows("github.com/coru182/RE3R-PS5-Coop") ~= nil)
check("and which version it is", shows("Version") ~= nil and shows(S.VERSION .. ", build " .. S.BUILD) ~= nil)
check("the run before this one, if nothing was left of it", shows("Ended well") ~= nil)
press(C.pad, CROSS)
check("a moment is marked, and it says who asked", W.marked == 2 and not C.board.open and shows("Moment 1 marked in the report") ~= nil)
pages(menu(1), 4) press(C.pad1, CROSS)
check("the same from the first controller", W.marked == 1 and shows("Moment 2 marked in the report") ~= nil)
C.report.mark = function() C.report.n = C.report.n + 1 error("something") end
pages(menu(2), 4) press(C.pad, CROSS)
check("if a part of it fails, it is marked all the same", shows("Moment 3 marked in the report") ~= nil and said("ERROR mark"))
lines = {}
C.report = nil
pages(menu(2), 4) press(C.pad, CROSS)
check("without that part of the mod it cannot be asked for", C.board.open == 2 and #lines == 1, table.concat(lines, " / "))
press(C.pad, CIRCLE)
check("the report says which options there are when it starts and when they change", (function()
    world({ file = { camera = 120 } })
    local first = said("[session] build " .. S.BUILD .. ", options: aim 100, alone 30, assist -1, auto false, camera 120, damage 2, endless 0, enemies 100, invert false, messages true, start 0, triggers true, vibration true")
    frames(100) both() frames(400) lines = {}
    pages(menu(2), 1) press(C.pad, CIRCLE)
    local quiet = not said("options:")
    pages(menu(2), 1) press(C.pad, RIGHT) press(C.pad, CIRCLE)
    return first and quiet and said("[session] options: aim 100, alone 30, assist -1, auto false, camera 120, damage 2, endless 1")
end)())
clean("the pages to read and to report")

---------------------------------------------------------------- the messages
world() frames(100) both() frames(400)
pages(menu(2), 4) press(C.pad, DOWN)
check("below the option to mark a moment there is one for the messages", shows("Debug messages") ~= nil and shows("notices of the mod") ~= nil)
check("they are on unless someone turns them off", S.set.messages == true)
press(C.pad, RIGHT)
check("and they are turned off there", S.set.messages == false and files["coop_settings.json"].messages == false)
press(C.pad, CROSS)
check("the same button turns them on again", S.set.messages == true and files["coop_settings.json"].messages == true)
press(C.pad, CIRCLE) clean("the option of the messages")
world({ file = { messages = false } }) frames(200)
check("off: nothing about the saved game at the top of the screen, only in the report", not said("@") and said("not shown: Save loaded. Player 2: hold the touchpad and press Options."))
frames(150) C.pad.b = OPTIONS frames(5) C.pad.b = 0 frames(5)
check("nor how to join", shows("hold the touchpad and press Options to join") == nil and said("not shown: Player 2: hold the touchpad"))
both()
check("nor that player 2 is on the way", C.joined and shows("Player 2 is joining...") == nil and said("not shown: Player 2 is joining..."))
frames(60)
check("nor how to open the menu", C.p2 ~= nil and shows("L3 + R3 for one second") == nil and said("not shown: L3 + R3"))
frames(200) pages(menu(2), 4) press(C.pad, CROSS)
check("what someone asked for is always answered", shows("Moment 1 marked in the report") ~= nil)
frames(300)
local was = C.pad
C.pad = nil frames(3)
check("and a problem is always told", (shows("The second controller is missing") or 0) > 960)
C.pad = was frames(3)
check("until it is over", shows("missing") == nil)
both() frames(60)
check("nor that player 2 left", not C.joined and shows("Player 2 left") == nil and said("not shown: Player 2 left"))
clean("without messages")
world({ file = { messages = false }, pad = false }) frames(20)
check("a missing controller is a problem", said("@Save loaded. Second controller missing"))
C.pad = pad() frames(3)
check("and that it appeared is not", not said("@Second controller ready") and said("not shown: Second controller ready"))
clean("without messages, controllers")
world({ file = { messages = false }, tongue = 5 }) frames(200)
check("in Spanish too", not said("@") and said("not shown: Partida cargada."))

---------------------------------------------------------------- which weapons, and starting over
world() frames(100) both() frames(60)
check("player 2 joins with all the weapons", C.bare == false)
pages(menu(2), 1) press(C.pad, DOWN) press(C.pad, DOWN)
check("the option for it is there", shows("Weapons on joining") ~= nil and shows("All") ~= nil)
press(C.pad, RIGHT)
check("only their own", S.set.start == 1 and shows("Only their own") ~= nil and files["coop_settings.json"].start == 1)
check("it does not change for the one who is playing", C.bare == false)
press(C.pad, DOWN) press(C.pad, DOWN) press(C.pad, CROSS)
check("starting over has to wait until player 2 is out", W.over == nil and shows("Player 2 has to leave first.") ~= nil)
press(C.pad, CIRCLE) both() frames(60)
check("(out)", C.session.stage == "out")
pages(menu(2), 1) press(C.pad, CROSS)                   -- (it is still on that one)
check("it asks once more", W.over == nil and shows("Press again") ~= nil and C.board.open == 2)
press(C.pad, UP) press(C.pad, DOWN)
check("and forgets it if they go on to something else", shows("Press again") == nil)
press(C.pad, CROSS) press(C.pad, CROSS)
check("asked twice, their things start over", W.over == 1 and shows("Player 2 will start over") ~= nil)
C.start_over = nil press(C.pad, CROSS) press(C.pad, CROSS)
check("without the inventory there is nothing to start over", W.over == 1)
press(C.pad, CIRCLE) frames(130) both() frames(60)
check("the next time, only their own", C.bare == true)
clean("which weapons, and starting over")

---------------------------------------------------------------- tougher enemies, getting up alone and the help for aiming
world() frames(100)
local function takes(x) return hooks.getRankEnemyDamageRate({ float = x }).float end
S.set.enemies = 200
check("alone, a hit takes from an enemy what the game says", takes(0.8) == 0.8)
both() frames(400)
check("with two players and twice as tough, half", takes(0.8) == 0.4 and said("enemies take 200 %: what a hit takes goes from 0.80 to 0.40"))
S.set.enemies = 150
check("tougher, two thirds", math.abs(takes(1.2) - 0.8) < 1e-9)
S.set.enemies = 100
check("normal, what the game says", takes(1.2) == 1.2)
menu(2) for _ = 1, 3 do press(C.pad, DOWN) end
check("it is chosen in the first page", shows("Enemies with two players") ~= nil and shows("Getting up alone") ~= nil and shows("Normal") ~= nil and shows("30 s") ~= nil)
press(C.pad, RIGHT)
check("with its name", S.set.enemies == 150 and shows("Tougher") ~= nil and files["coop_settings.json"].enemies == 150)
press(C.pad, RIGHT)
check("and up to twice", S.set.enemies == 200 and shows("Twice as tough") ~= nil)
press(C.pad, DOWN) press(C.pad, RIGHT)
check("how long they wait to get up", S.set.alone == 60 and shows("60 s") ~= nil)
press(C.pad, RIGHT)
check("or never", S.set.alone == 0 and shows("Never") ~= nil and files["coop_settings.json"].alone == 0)
pages(C.pad, 2) press(C.pad, DOWN) press(C.pad, DOWN)
check("the help for aiming, as player 1 has it", shows("Aim assist") ~= nil and shows("Like player 1") ~= nil and S.set.assist == -1)
press(C.pad, RIGHT)
check("or their own", S.set.assist == 0 and files["coop_settings.json"].assist == 0)
press(C.pad, RIGHT) press(C.pad, RIGHT)
check("up to the most", S.set.assist == 100 and shows("Full") ~= nil)
press(C.pad, UP) press(C.pad, UP) press(C.pad, UP) press(C.pad, CROSS)
check("all of them go back to the usual", S.set.assist == -1 and S.set.enemies == 100 and S.set.alone == 30)
press(C.pad, CIRCLE)
clean("tougher enemies")
world({ file = { enemies = 5, alone = 9999, assist = -40 } })
check("nothing makes them weaker, and the rest keeps within its limits", S.set.enemies == 100 and S.set.alone == 600 and S.set.assist == -1)

---------------------------------------------------------------- either controller stops the game
world() frames(100)
local PAUSE = 1 << 20
C.pad.b = OPTIONS frames(20) C.pad.b = 0 frames(5)
check("before joining, the second controller does not stop the game", #W.asks == 0)
both() frames(400)
check("nor does joining", #W.asks == 0)
C.pad.b = OPTIONS frames(3) C.pad.b = 0 frames(1)
check("a tap of Options stops it", #W.asks == 1 and W.asks[1].bits == PAUSE)
frames(10)
check("for the game it is pressed for only one frame", #W.asks == 1 and W.force.f.Bits == 0 and said("player 2 presses the pause, to stop the game"))
W.halted, C.menu = true, true frames(30)
check("(stopped)", #W.asks == 1)
C.pad.b = OPTIONS frames(3) C.pad.b = 0 frames(10)
check("and another one goes on", #W.asks == 2 and said("player 2 presses the pause, to go on"))
W.halted, C.menu = false, false frames(30)
C.pad.b = OPTIONS frames(5)
check("held, it waits for a moment", #W.asks == 2)
frames(200)
check("and it counts once, however long it is held", #W.asks == 3)
C.pad.b = 0 frames(10)
check("letting go does nothing else", #W.asks == 3)
C.menu = true C.pad.b = OPTIONS frames(20) C.pad.b = 0 frames(5) C.menu = false
check("not from the inventory or the map of player 1", #W.asks == 3)
W.busy = true C.pad.b = OPTIONS frames(20) C.pad.b = 0 frames(5) W.busy = false
check("nor in a scene", #W.asks == 3)
C.pad.b = CROSS frames(5) C.pad.b = CROSS | OPTIONS frames(20) C.pad.b = OPTIONS frames(20) C.pad.b = 0 frames(5)
check("nor with another button", #W.asks == 3)
menu(2) C.pad.b = OPTIONS frames(20) C.pad.b = 0 frames(5)
check("nor in the menu of the mod", #W.asks == 3 and C.board.open == 2)
press(C.pad, CIRCLE)
W.force.f.Bits = 0x200                                  -- the story is pressing something by itself
C.pad.b = OPTIONS frames(3) C.pad.b = 0 frames(1)
check("what the story presses by itself stays", W.force.f.Bits == PAUSE | 0x200)
frames(5)
check("also afterwards", W.force.f.Bits == 0x200)
W.force.f.Bits, W.asks = 0, {}
C.pad.b = OPTIONS frames(3) C.pad.b = TOUCH | OPTIONS frames(10) C.pad.b = OPTIONS frames(20) C.pad.b = 0 frames(200)
check("Options and right after the touchpad is leaving, without stopping the game", #W.asks == 0 and C.session.stage == "out", C.session.stage)
both() frames(400)
C.pad.b = TOUCH frames(30) C.pad.b = TOUCH | OPTIONS frames(10) C.pad.b = OPTIONS frames(20) C.pad.b = 0 frames(200)
check("and so is the touchpad first", #W.asks == 0 and C.session.stage == "out", C.session.stage)
both() frames(400)
C.pad.b = OPTIONS frames(3) C.pad.b = 0 frames(1) frames(1, false)
check("going to the title in that very frame does not leave it pressed", #W.asks == 1 and W.force.f.Bits == 0)
frames(100)
W.force = nil singles["InputSystem"].f.Force = nil W.force = make("ButtonMaskBit", {}, { Bits = 0 })
C.pad.b = OPTIONS frames(3) C.pad.b = 0 frames(5)
check("without the game's list nothing happens", #W.asks == 1)
clean("either controller stops the game")

---------------------------------------------------------------- the menu sounds like the options of the game
world() frames(100) both() frames(400)
check("without the menu there is no sound", rang())
C.pad.b = L3R3 frames(70) C.pad.b = 0 frames(5)
check("it opens like the options of the game", rang("OPTION_MAIN_OPEN"))
press(C.pad, R1) press(C.pad, DOWN) press(C.pad, RIGHT)
check("changing page, moving and changing a value", rang("OPTION_SUB_PAGE", "OPTION_SUB_CURSOR_UD", "OPTION_SUB_CURSOR_LR"))
press(C.pad, CIRCLE)
check("and it closes like them", rang("OPTION_MAIN_CLOSE"))
C.pad.b = L3R3 frames(70) C.pad.b = 0 frames(5) W.rung = {}
press(C.pad, CROSS)
check("choosing something that closes it: both sounds", rang("OPTION_SUB_DECIDE", "OPTION_MAIN_CLOSE"))
C.pad.b = L3R3 frames(70) C.pad.b = 0 frames(5) W.rung = {}
W.busy = true frames(3) W.busy = false
check("also when a scene closes it", not C.board.open and rang("OPTION_MAIN_CLOSE"))
both() frames(200)
C.pad.b = L3R3 frames(70) C.pad.b = 0 frames(5) press(C.pad, DOWN) press(C.pad, DOWN) W.rung = {} press(C.pad, CROSS)
check("what cannot be done now has the sound of an error", rang("OPTION_SUB_ERROR"))
press(C.pad, CIRCLE) W.rung = {}
S.chime("INVENTORY_ITEMGRID", "DECIDE")
check("a sound of the inventory, about nothing", W.about.ItemId == nil and rang("INVENTORY_ITEMGRID_DECIDE"))
S.chime("INVENTORY_ITEMGRID", "DECIDE", 0, { id = 2 })
check("about an item", W.about.ItemId == 2 and W.about.CombinedItemId == 0 and W.about.WeaponId == -1 and W.about.NewDecideType == 0)
S.chime("INVENTORY_ITEMGRID", "DECIDE", 8, { id = 11, ty = 11, arm = 1 }, { id = 32 })
check("about a weapon with its ammunition", W.about.ItemId == 0 and W.about.CombinedItemId == 32 and W.about.WeaponId == 11 and W.about.NewDecideType == 8)
S.chime("INVENTORY_ITEMGRID", "DECIDE", 8, { id = 32 }, { id = 11, ty = 11, arm = 1 })
check("and the other way round", W.about.ItemId == 32 and W.about.CombinedItemId == 0 and W.about.WeaponId == -1)
W.rung = {}
S.chime("INVENTORY_ITEMGRID", "ROTATE") S.chime("INVENTORY_ITEMGRID", "ROTATE")
local count = 0 for _, l in ipairs(lines) do if l:find("does not have the sound", 1, true) then count = count + 1 end end
check("one the game does not have: silence, and it is noted once", rang() and count == 1)
clean("sounds")
singles["gui.GUIMaster"] = nil S.chime("OPTION_SUB", "DECIDE")
check("without the game's menus, nothing", rang())
clean("without the game's menus")
W.mute = true for i = 1, 10 do S.chime("PAUSE", "OPEN" .. i) end
count = 0 for _, l in ipairs(lines) do if l:find("ERROR sound", 1, true) then count = count + 1 end end
check("if it fails three times it is left alone", count == 3)
W.mute = nil lines = {}
clean("the menu")

---------------------------------------------------------------- the menu of player 1: the game must not get the buttons
world() frames(100)
W.mask.f.Bits = 0x30                                    -- the story is blocking two of them
C.pad1.b = L3R3 frames(70)
check("player 1 opens it too", C.board.open == 1 and shows("CO-OP OPTIONS") ~= nil)
check("and the game gets no buttons", W.mask.f.Bits == -1)
check("player 2 is not affected", C.mask == 0x30 and C.off2 == false)
C.pad1.b = 0 frames(5)
W.mask.f.Bits = 0x70                                    -- the story blocks another one meanwhile
frames(2)
check("still none", W.mask.f.Bits == -1 and C.mask == 0x70)
press(C.pad1, CIRCLE)
check("afterwards, the ones the story had blocked are still blocked", W.mask.f.Bits == 0x70 and C.board.open == nil)
C.pad1.b = L3R3 frames(70) C.pad1.b = 0 frames(5)
W.busy = true frames(3)
check("a scene closes it", C.board.open == nil and W.mask.f.Bits == 0x70)
C.pad1.b = L3R3 frames(70) C.pad1.b = 0 frames(5)
check("and it does not open during one", C.board.open == nil)
W.busy = false
C.pad1.b = L3R3 frames(70) C.pad1.b = 0 frames(5)
check("(open)", C.board.open == 1)
frames(5, false)
check("going to the title closes it and gives the buttons back", C.board.open == nil and W.mask.f.Bits == 0x70)
clean("the menu of player 1")

---------------------------------------------------------------- the file
world({ file = { version = 1, camera = 9000, aim = 10, invert = true, vibration = false, triggers = "yes", endless = 7, damage = 1, auto = false, another = 3 } })
check("numbers out of range are brought back into it", S.set.camera == 250 and S.set.aim == 40 and S.set.endless == 2)
check("values of another kind are ignored", S.set.triggers == true)
check("the others are read", S.set.invert == true and S.set.vibration == false and S.set.damage == 1)
check("turning and tilting follow them", S.turn(2, false) == 5 and S.turn(2, true) == 0.8 and S.tilt(0.5) == -0.5)
check("half the damage, rounded up", S.wound(7) == 4 and S.wound(0) == 0 and S.wound(-5) == -5)
S.set.damage = 0
check("none", S.wound(500) == 0)
S.set.damage = 2
check("all of it", S.wound(500) == 500)
check("a new installation has no old saves to clean", (function() world() return files["coop_settings.json"].old_saves == nil and files["coop_settings.json"].camera == 100 end)())
world({ file = { auto = true } })
frames(40)
check("joining by itself waits a moment", not C.joined)
frames(100)
check("and then joins", C.joined and C.p2 ~= nil)
both() frames(400)
check("if player 2 leaves it does not come back by itself", not C.joined)
frames(10, false) frames(200)
check("until another game is loaded", C.joined)
clean("the file")
world({ file = { auto = true }, past = { ended = "crash", soon = true } })
frames(200)
check("if the game went down as player 2 joined, it does not join by itself", not C.joined and C.session.stage == "out" and shows("this time it waits") ~= nil and said("ended right after player 2 joined"))
both() frames(60)
check("with the buttons it does", C.joined and C.p2 ~= nil)
both() frames(400) frames(10, false) frames(200)
check("and it was only that time", C.joined)
pages(menu(2), 4)
check("the page of the report says how it ended", shows("The game crashed") ~= nil and shows("Ended well") == nil)
for _ = 1, 4 do press(C.pad, DOWN) end
check("and where that report is", shows("re3coop_crash.txt") ~= nil)
clean("after a bad end")
world({ file = { auto = true }, past = { ended = "cut", soon = false } })
frames(200)
check("if it was later on, it joins as always", C.joined and C.p2 ~= nil)
pages(menu(2), 4)
check("one that was cut short", shows("Was cut short") ~= nil)
world({ file = { auto = true }, past = "?" })
frames(200)
check("a file that is not what it should be does not matter", C.joined and S.past == nil)
clean("after another one")

---------------------------------------------------------------- player 2 cannot move
local STUCK = "Stuck? Hold the touchpad and press Options"
local function push(x, y, n, walks) C.pad.x, C.pad.y = x, y for _ = 1, n do if walks then W.at = { x = W.at.x + x * walks, y = 0, z = W.at.z + y * walks } end frames(1) end C.pad.x, C.pad.y = 0, 0 end
local function joined(o) world(o) frames(100) both() frames(60) end
joined()
push(0, 1, 400, 0.03)
check("walking is not being stuck", C.report.n == 0 and shows(STUCK) == nil)
push(0, 1, 700)
check("nor is pushing against a wall", C.report.n == 0 and shows(STUCK) == nil)
push(1, 0, 3)
check("one way and another for five seconds, and nothing: it is", C.report.n == 1 and W.marked == 2 and W.why == "player 2 cannot move" and said("player 2 pushes the stick and does not move"))
check("player 2 reads how to get out of it, on their half", (shows(STUCK) or 0) > 960)
frames(600) push(0, 1, 200) push(-1, 0, 200)
check("again: the report has it, and the message waits", C.report.n == 2 and shows(STUCK) == nil)
frames(3000) push(0, 1, 200) push(-1, 0, 200)
check("later on it is said again", C.report.n == 3 and shows(STUCK) ~= nil)
for _ = 1, 4 do push(0, 1, 200) push(-1, 0, 200) end
check("and five times in the report are enough", C.report.n == 5 and C.session.stuck >= 7)
joined()
for _ = 1, 8 do push(0, 1, 60) push(1, 0, 60, 0.03) end
check("who gets away is not stuck", C.report.n == 0)
joined()
push(0.2, 0.3, 400) push(-0.3, 0.1, 400)
check("a stick that is barely pushed does not count", C.report.n == 0)
push(0, 1, 200) frames(400) push(1, 0, 200)
check("nor what was pushed long before", C.report.n == 0)
joined()
W.paused = true push(0, 1, 400) push(1, 0, 400)
check("a game stopped by something to read is not being stuck", C.report.n == 0)
W.paused = false push(0, 1, 200) push(1, 0, 200)
check("when it goes on, it counts", C.report.n == 1)
for _, k in ipairs({ { "player 1's inventory", function(v) C.menu = v or nil end }, { "a scene", function(v) W.busy = v end }, { "being down", function(v) C.down = v or nil end },
    { "their inventory", function(v) C.bag = { open = v } end }, { "what the game itself does not let them do", function(v) W.mask.f.Bits = v and 1 or 0 end } }) do
    joined()
    k[2](true) push(0, 1, 200) push(1, 0, 200)
    check("not with " .. k[1], C.report.n == 0)
    k[2](false) push(0, 1, 200) push(1, 0, 200)
    check("but after it", C.report.n == 1)
end
joined()
C.p2.m.get_IsJack = true
push(0, 1, 400) push(1, 0, 400)
check("a grab may take longer", C.report.n == 0)
push(0, 1, 400)
check("but not that long", C.report.n == 1)
joined({ tongue = 5 })
push(0, 1, 200) push(1, 0, 200)
check("in Spanish too", shows("¿No se mueve? Mantené el panel táctil") ~= nil)
C.report = nil push(0, 1, 200) push(1, 0, 200)
check("and without the report nothing breaks", C.session.stuck == 2)
clean("being stuck")

---------------------------------------------------------------- Spanish
world({ tongue = 5 })
frames(100)
check("the game in Spanish: the messages too", said("@Partida cargada. Jugador 2: mantené el panel táctil y apretá Options."))
both() frames(2)
check("also on the screen", shows("Entrando el jugador 2") ~= nil)
world({ tongue = 32 })
check("and in the Spanish of Latin America", S.lang() == "es")
world({ tongue = 2 })
check("any other language gets English", S.lang() == "en")

local f = assert(io.open("payload/loader.c"))              -- the payload writes the first line of the log with its own numbers
local c = f:read("a")
f:close()
check("the payload and the scripts say the same version", c:match('VERSION "([^"]+)"'):gsub("-", " ") == S.VERSION and tonumber(c:match('BUILD%s+"(%d+)"')) == S.BUILD)

print(string.format("%d good, %d bad", good, bad))
os.exit(bad == 0)
