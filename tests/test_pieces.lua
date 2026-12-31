-- The game's pieces for player 2's half, with a pretend tree: set-up, place on the half, states and numbers.
local ok, all = true, 0
local function check(v, s) all = all + 1 if not v then ok = false end print((v and "OK  " or "FAIL ") .. s) end
local by, last = {}, 0x1000
local function mem() last = last + 0x1000 return last end
local grow                                              -- what the engine's list does when it is told how many rows there are
local BASE = { ["via.gui.ScrollList"] = "via.gui.Control", ["via.gui.SelectItem"] = "via.gui.Control", ["via.gui.HitArea"] = "via.gui.TransformObject", ["via.gui.Scale9Grid"] = "via.gui.TransformObject", ["via.gui.Panel"] = "via.gui.Control", ["via.gui.View"] = "via.gui.Control", ["via.gui.Control"] = "via.gui.TransformObject" }
local function thing(ty, name)
    local o = { ty = ty, name = name, at = mem(), m = {}, p = { x = 0, y = 0, z = 0 }, kids = {}, sets = {} }
    by[o.at] = o
    function o:get_type_definition() return { is_a = function(_, t) local k = ty while k do if k == t then return true end k = BASE[k] end return false end, get_name = function() return ty:match("[^.]+$") end } end
    function o:add_ref() return o end
    function o:get_address() return o.at end
    function o:read_qword(a) return o.m[a] or 0 end
    function o:read_byte(a) return o.m[a] or 0 end
    function o:write_byte(a, v) o.m[a] = v end
    function o:read_float(a) return o.m[a] or 0 end
    function o:write_float(a, v) o.m[a] = v end
    function o:call(f, a, b)
        if f == "get_Name" then return o.name elseif f == "get_Parent" then return o.up elseif f == "get_Position" then return o.p elseif f == "set_Position" then o.p = a
        elseif f == "getPlayStateNamesCount" then return #(o.states or {}) elseif f == "getPlayStateNames(System.UInt64)" then return o.states[a + 1]
        elseif f == "get_PlayState" then return o.now elseif f == "set_PlayState" then o.now, o.count = a, (o.count or 0) + 1
        elseif f == "set_Play" then o.play = a elseif f == "set_PlayFrame" then o.frame, o.frames = a, (o.frames or 0) + 1 elseif f == "set_Visible" then o.visible = a
        elseif f == "set_UVPatternNo" then o.uv = a elseif f == "set_ForceInvisible" then o.gone = a elseif f == "set_Message" then o.text = a
        elseif f == "get_Size" or f == "get_FontSize" then return { get_field = function(_, k) return o.size and o.size[k] or 10 end } elseif f == "get_ControlPoint" then return o.corner or 0
        elseif f == "set_StatePattern" then o.pattern = a elseif f == "set_InputType" or f == "set_MouseSelectType" then o.sets[f] = a elseif f:find("^init%(System.UInt32, System.UInt32, System.Int32, System.Int32%)") then grow(o, a, b) elseif f == "get_FontSlot" then return 0
        else error("unexpected method " .. f) end
    end
    return o
end
local function add(o, spec)                         -- { name, type, states, children }
    local before
    for _, s in ipairs(spec) do
        local c = thing("via.gui." .. s[2], s[1])
        c.states = s[3] c.m[0x4C] = 8
        if before then before.m[0x38] = c.at else o.m[0x118] = c.at end
        before, c.up = c, o
        o.kids[s[1]] = c
        add(c, s[4] or {})
    end
end
local NUM = { "c_num", "Panel", { "DISABLE", "DIGIT_1", "DIGIT_2" }, { { "c_num_cr", "Panel", { "DEFAULT", "EMPTY", "FULL" }, { { "m_num", "Text" } } } } }
local function slot(name)
    return { name, "Panel", { "BLANK", "BLANK_SELECT", "DEFAULT", "DEFAULT_W", "SELECT", "SELECT_W" }, {
        { "c_item", "Panel", nil, { { "icon_item", "Texture" }, NUM, { "c_equip", "Panel", { "DEFAULT", "EQUIPE" } }, { "c_info", "Panel", { "DEFAULT" } } } },
        { "c_shortcut", "Panel", { "DEFAULT", "TOP", "LEFT", "RIGHT", "BOTTOM" } }, { "c_cover_compoe", "Panel", { "DEFAULT", "COMPOSABLE" } }, { "c_combine_flash", "Panel", { "COMBINE" } },
        { "c_slot", "Panel", nil, { { "blur", "BlurFilter" } } } } }
end
local SLOT = { "DEFAULT", "BLANK", "DECIDE_FOCUS", "DECIDE_UNFOCUS", "DEFAULT_W", "DECIDE_FOCUS_W", "DECIDE_UNFOCUS_W" }
local CROSS = { "DEFAULT", "FOCUS_BLANK", "DEFAULT_BLANK", "UNFOCUS_BLANK", "FOCUS", "UNFOCUS", "DECIDE", "DEFAULT_W", "FOCUS_W", "UNFOCUS_W", "DECIDE_W" }
local function arrow(name) return { name, "Panel", CROSS, { { "c_slot", "Panel", { "DEFAULT", "BLANK", "DECIDE", "DEFAULT_W", "DECIDE_W" } }, { "icon_item", "Texture" }, NUM, { "c_shortcut", "Panel", { "DEFAULT" } } } } end
local function item(name) return { name, "Panel", { "DEFAULT", "FOCUS", "SELECT", "UNFOCUS" }, { { "icon_command", "Texture" }, { "m_command", "Text" }, { "c_selector", "Panel", nil, { { "m_num", "Text" }, { "arrow_l", "Texture" }, { "arrow_r", "Texture" } } } } } end
local grid = {} for i = 0, 19 do grid[i + 1] = slot(string.format("c_slot_item%02d", i)) grid[i + 1][4][5][3] = SLOT end
grid[21] = { "c_dup_slot_move", "Panel", { "DEFAULT" }, { slot("c_dup_slot") } } grid[21][4][1][3] = { "DEFAULT", "FADE_IN", "DEFAULT_W", "FADE_IN_W" }
local TINTS, KINDS = { "DEFAULT", "RED", "BLUE", "GREEN" }, { "TYPE0", "TYPE1", "TYPE2", "TYPE3", "TYPE4", "TYPE5", "TYPE6", "TYPE7", "TYPE8", "TYPE9", "TYPE0_S", "TYPE2_S" }
local function kinds() local t = {} for i, k in ipairs(KINDS) do t[i] = { "c_" .. k:lower(), "Panel", { "DEFAULT", "TO_CONCENTRATE" } } end return t end
local ROW = { "DEFAULT", "FOCUS", "UNFOCUS", "SELECT", "DISABLE", "DISABLE_FOCUS", "DISABLE_SELECT" }
local function row(name) return { name, "SelectItem", ROW, { { "HitArea", "HitArea" }, { "itembox_bg_line1", "Scale9Grid" }, { "c_cursor", "Panel", { "DEFAULT", "LOCK" }, { { "wide", "Scale9Grid" } } }, { "c_slot", "Panel", { "DEFAULT", "ITEM_W" } },
    { "c_item", "Panel", { "DEFAULT", "ITEM_W" }, { { "icon_item", "Texture" }, { "c_info", "Panel", { "DEFAULT" } } } }, { "c_num", "Panel", { "SELECT", "DEFAULT", "FULL", "FULL_DEFAULT", "EMPTY", "EMPTY_DEFAULT" }, { { "m_num", "Text" }, { "m_num01", "Text" } } },
    { "m_name", "Text" }, { "c_gauge", "Panel", nil, { { "bar", "Scale9Grid" } } } } } end
local TREE = {
    EsItemBoxBehavior = { { "main", "Panel", { "FADE_IN", "FADE_OUT" }, { { "itembox_bg", "Texture" }, { "itembox_bg_line2", "Texture" }, { "sl_itembox", "ScrollList", nil, { row("si_itembox"), { "sb_itembox", "Panel" }, { "c_cover_compoe", "Panel" } } } } } },
    EsInventorySlotBehavior = { { "main", "Panel", { "FADE_IN", "FADE_OUT" }, { { "c_position_move", "Panel", nil, { { "mode", "Panel", { "DEFAULT", "LINE3" }, { { "c_pointer_move", "Panel", { "FADE_IN" } }, { "c_command", "Panel", { "DEFAULT", "FADE_IN" }, { { "list_command", "Panel", nil, { { "c_command_bg", "Panel", { "size_1", "size_2", "size_3" } }, item("si_command00"), item("si_command01"), item("si_command02") } } } }, { "c_list", "Panel", { "DEFAULT", "LINE3" }, grid } } } } } } } },
    EsRemainingBulletBehavior = { { "main", "Panel", { "FADE_IN", "FADE_OUT" }, { { "c_type", "Panel", { "TYPE0", "TYPE1", "TYPE2", "TYPE4" }, { { "c_type0", "Panel", { "DEFAULT", "FULL", "EMPTY" }, { { "m_num0", "Text" }, { "m_num1", "Text" } } },
        { "c_type2", "Panel", { "DEFAULT", "FULL", "EMPTY" }, { { "m_num0", "Text" } } }, { "c_type4", "Panel", { "DEFAULT", "FULL", "EMPTY" }, { { "m_num0", "Text" }, { "c_grenade", "Panel", { "DEFAULT", "TYPE0", "TYPE1" } } } } } } } } },
    EsShortcutBehavior = { { "c_shortcut", "Panel", { "DEFAULT", "FADE_IN", "FADE_OUT" }, { arrow("c_slot_top"), arrow("c_slot_right"), arrow("c_slot_bottom"), arrow("c_slot_left"), { "c_key", "Panel", { "DEFAULT", "REGISTER" } },
        { "c_assist_move", "Panel", nil, { { "c_assist_position", "Panel", { "TOP", "TOP_W", "LEFT", "LEFT_W" }, { { "c_assist_comp", "Panel", nil, { { "m_text", "Text" } } } } } } } } } },
    GeneralGuideBehavior = { { "main", "Panel", nil, { { "c_header", "Panel" }, { "c_guide", "Panel", { "DEFAULT", "FADE_IN", "FADE_OUT" }, { { "m_guide", "Text" }, { "m_btn", "Text" }, { "sheet1", "Panel" } } }, { "c_blur", "Panel" } } } },
    EsReticleBehavior = { { "main", "Panel", { "FADE_IN", "FADE_OUT" }, { { "c_color", "Panel", TINTS, { { "c_reticle_type", "Panel", KINDS, kinds() } } },
        { "c_color_sight", "Panel", TINTS, { { "c_sight_type", "Panel", { "TYPE0_S", "TYPE2_S" } } } } } } },
    EsInventoryVitalBehavior = { { "main", "Panel", { "FADE_IN" }, { { "otra", "Panel" } } } },
}
local lines, made, live = {}, {}, true
local GO = {}
local function gui(ty)
    local g = thing("via.gui.GUI", ty)
    local base = g.call
    function g:call(f, a) if f == "get_Ready" then return true elseif f == "get_Asset" then return ty elseif f == "get_Segment" then return 6 elseif f == "get_View" then return g.view
        elseif f == "set_Asset" then g.view = thing("via.gui.View", "v") add(g.view, TREE[a]) g.m[0x80] = 3840
            for i = 0, 9 do g.m[0x90 + i * 16], g.m[0x94 + i * 16] = 1, 1 end for i = 0, 8 do g.m[0x1D0 + i * 16], g.m[0x1D4 + i * 16] = i // 3 * 960, i % 3 * 540 end
        elseif f:find("^set_") then g.sets[f] = a else return base(g, f, a) end end
    return g
end
local function object(name, g) local o = { name = name } function o:add_ref() return o end
    function o:call(f, a) if f == "get_Name" then return name elseif f == "getComponent(System.Type)" then return g elseif f == "createComponent(System.Type)" then g = gui("mia") o.g = g return g elseif f == "set_DrawSelf" then o.drawn = a elseif f == "get_Valid" then return live end end
    return o end
local sources = {} for ty in pairs(TREE) do local go = object("Gui" .. ty, gui(ty)) 
    local g = go.call(go, "getComponent(System.Type)") g:call("set_Asset", ty)
    sources["offline.gui." .. ty] = { call = function() return go end, get_field = function(_, n) assert(n == "TextButton") return g.view.kids.main.kids.c_guide.kids.m_btn end } end
local scene = { call = function(_, f, t) return { get_elements = function() return { sources[t] } end } end }
local pics = {}
sdk = { typeof = function(t) return t end, get_native_singleton = function() return 1 end, call_native_func = function() return scene end, to_ptr = function(v) return v end, to_managed_object = function(v) return by[v] end,
    find_type_definition = function() return { get_method = function() return { call = function(_, _, name) local o = object(name) made[name] = o return o end } end } end,
    get_managed_singleton = function() return { call = function(_, f, o, id, parts) o.pic, o.parts = f .. id, parts pics[#pics + 1] = id end } end }
log = { info = function(s) lines[#lines + 1] = s end } Vector3f = { new = function(x, y, z) return { x = x, y = y, z = z } end }
local _, e = pcall(dofile, "ingame/pieces.lua") if e then print(e) end
local P = __pieces
for _ = 1, 70 do P.step(true) end
local A = made.re3coop_ps5_ammo
check(A and A.g.sets.set_RenderOutputID == 2 and A.g.sets.set_Segment == 6 and A.drawn == false, "the copy goes to player 2's output, on the same layer, and waits hidden")
check(P.bad.vital and not P.get("vital") and P.vital("FINE") == nil, "one without the expected parts is not used")
check(P.ammo(15, 30, true) == true and A.drawn == true, "the counter shows when it is asked for")
local top = A.g.view.kids.main local t0 = top.kids.c_type.kids.c_type0
check(top.now == "FADE_IN" and t0.now == "FULL" and t0.kids.m_num0.text == "15" and t0.kids.m_num1.text == "30", "with its numbers and the colour for full")
local n = t0.count P.step(true) P.ammo(15, 30, true) check(t0.count == n, "without repeating what is already set")
P.step(true) P.ammo(0, 30, false, true) check(t0.now == "EMPTY" and top.now == "FADE_OUT", "empty and on its way out")
local ct, t4 = top.kids.c_type, top.kids.c_type.kids.c_type4
P.step(true) P.ammo(3, 0, true, false, 10) check(ct.now == "TYPE4" and t4.now == "DEFAULT" and t4.kids.m_num0.text == "3" and t4.kids.c_grenade.now == "TYPE0" and top.now == "FADE_IN", "a hand grenade: its picture and one number")
P.step(true) P.ammo(1, 0, false, false, 11) check(t4.kids.c_grenade.now == "TYPE1" and t4.kids.m_num0.text == "1", "a flash grenade has another")
P.step(true) P.ammo(1, 0, true, false, 7) check(ct.now == "TYPE2" and ct.kids.c_type2.now == "FULL" and ct.kids.c_type2.kids.m_num0.text == "1", "a rocket launcher: one number")
P.step(true) P.ammo(15, 30, true, false, 0) check(ct.now == "TYPE0" and t0.now == "FULL", "and back to a gun")
local function where(g, x, y, k)                    -- the engine's sum: anchor + scale x (point - anchor)
    local r = 0x90 + 4 * 16 local ax, ay = g.m[0x1D0 + k * 16], g.m[0x1D4 + k * 16]
    return (ax + g.m[r] * (x - ax)) / 2, ay + g.m[r + 4] * (y - ay)
end
local x, y = where(A.g, 1920, 1080, 8) check(math.abs(x - 960) < 0.1 and math.abs(y - 1080) < 0.1, "the bottom right corner ends up in that of their half")
P.step(true) P.step(true) check(A.drawn == false, "if nobody asks for it, it hides")
local gun, herb = { arm = 1, ty = 21, id = 21, key = "a21", n = 30, full = true, wide = true, pad = 4 }, { heal = 2, id = 2, n = 1, hide = true }
for i = 0, 19 do local s = made.re3coop_ps5_slots.g.view.kids.main.kids.c_position_move.kids.mode.kids.c_list s.p = { x = 732, y = 168 } s = s.kids[string.format("c_slot_item%02d", i)] s.p = { x = 60 + i % 4 * 112, y = 60 + i // 4 * 112 } end   -- as in the game: counted from the list
local view = { list = { [0] = gun, [1] = "covered", [2] = herb }, total = 12, cursor = 2, gun = 21, fits = {} }
P.step(true) check(P.slots(view) == true, "the slots are set up")
local G = made.re3coop_ps5_slots.g local mode = G.view.kids.main.kids.c_position_move.kids.mode local L = mode.kids.c_list.kids
local a, b, c, d = L.c_slot_item00, L.c_slot_item01, L.c_slot_item02, L.c_slot_item03
check(a.now == "DEFAULT_W" and a.kids.c_item.kids.c_equip.now == "EQUIPE" and a.kids.c_shortcut.now == "LEFT" and a.kids.c_item.kids.icon_item.pic == "setWeaponIconTexture21", "the weapon in hand: double, with the E, its arrow and its picture")
check(a.kids.c_item.kids.c_num.now == "DIGIT_2" and a.kids.c_item.kids.c_num.kids.c_num_cr.now == "FULL" and a.kids.c_item.kids.c_num.kids.c_num_cr.kids.m_num.text == "30", "and its ammo in green")
check(b.gone == true and c.now == "SELECT" and c.kids.c_item.kids.c_num.gone == true and d.now == "BLANK" and d.kids.c_item.gone == true and L.c_slot_item12.gone == true, "covered, selected, empty and left over")
check(mode.kids.c_pointer_move.p.x == 224 and mode.kids.c_pointer_move.p.y == 0, "the arrow goes to the selected one") check(c.kids.c_slot.kids.blur.gone == true, "without the blur, which belongs to the other camera")
x, y = where(G, 742, 178, 4) local x2 = where(G, 1178, 178, 4) check(math.abs(x - 70.1) < 0.2 and math.abs(y - 153.1) < 0.2 and x2 < 446, "the grid fits on the left of their half")
local K = mode.kids.c_command local W = K.kids.list_command
check(K.gone == true and not P.commands(), "without a menu, the game's is hidden")
view.menu = { list = { { "Use", pic = 2 }, { "Combine", pic = 6 } }, at = 2 } P.step(true) P.slots(view)
local i0, i1 = W.kids.si_command00, W.kids.si_command01
check(P.commands() and K.gone == false and K.now == "FADE_IN" and W.kids.c_command_bg.now == "size_2" and W.kids.si_command02.gone == true, "the game's menu, with its background for two orders")
check(i0.kids.c_selector.gone == true and i1.kids.c_selector.gone == true, "without the amount selector next to the orders")
check(i0.kids.m_command.text == "Use" and i0.kids.icon_command.uv == 2 and i1.kids.icon_command.uv == 6 and i1.now == "FOCUS" and i0.now ~= "FOCUS" and i1.p.y == 49, "each order with its text, its picture and the selected one marked")
check(W.p.x == 732 + 60 + 224 + 82 and W.p.y == 250, "next to the selected slot")
x, y = where(G, W.p.x - 28, W.p.y, 4) x2 = where(G, W.p.x + 228, W.p.y, 4) check(x > 0 and x2 < 960 and y > 0, "and whole inside player 2's half")
check(mode.now == "LINE3" and mode.kids.c_list.now == "LINE3", "with three rows, the state for three rows")
i0.now = "FOCUS" P.step(true) P.slots(view) check(i0.now == "UNFOCUS", "if the list marks another one by itself, it is corrected")
local many = { "Give", pic = 9, most = 45, num = 45 } view.menu = { list = { { "Use", pic = 2 }, many }, at = 2 } P.step(true) P.slots(view)
local sel = i1.kids.c_selector
check(sel.gone == false and sel.kids.m_num.text == "45" and sel.kids.arrow_l.gone == false and sel.kids.arrow_r.gone == true and i0.kids.c_selector.gone == true, "how many: the number, and only the arrow that can still move it")
many.num = 1 P.step(true) P.slots(view) check(sel.kids.m_num.text == "1" and sel.kids.arrow_l.gone == true and sel.kids.arrow_r.gone == false, "at one, only the other arrow")
view.menu = { list = { { "Use", pic = 2 }, { "Combine", pic = 6 } }, at = 1 } P.step(true) P.slots(view) check(sel.gone == true, "and the next menu starts without it")
view.menu = { list = { { "a" }, { "b" }, { "c" }, { "d" } }, at = 1 } P.step(true) P.slots(view) check(not P.commands() and K.gone == true, "if they do not all fit, the other file draws it")
view.menu = nil
view.mix, view.cursor, view.fits = 2, 0, { [0] = false } P.step(true) P.slots(view) check(a.kids.c_cover_compoe.gone == false and a.now == "SELECT_W" and c.kids.c_cover_compoe.gone == true, "combining, what does not go is covered")
view.mix, view.cursor, view.carry, view.carried = nil, 3, 0, gun P.step(true) P.slots(view)
local D = L.c_dup_slot_move check(D.gone == false and D.p.x == 336 and D.kids.c_dup_slot.now == "FADE_IN_W" and D.kids.c_dup_slot.kids.c_item.kids.icon_item.pic == "setWeaponIconTexture21" and a.kids.c_slot.now == "DECIDE_UNFOCUS_W", "moving: the copy goes with the selected one and the origin stays marked")
view.carry, view.carried = nil, nil P.step(true) P.slots(view) check(D.gone == true and a.kids.c_slot.now == "DEFAULT_W", "and once let go nothing is left")
local v = { list = { gun, nil, herb }, here = 1, hit = true, hud = true } P.step(true) check(P.quick(v) == true, "the D-pad is set up")
local Q = made.re3coop_ps5_quick.g.view.kids.c_shortcut local T, R = Q.kids.c_slot_top, Q.kids.c_slot_right
check(Q.now == "FADE_IN" and T.now == "FOCUS_W" and T.kids.c_slot.now == "DEFAULT_W" and T.kids.icon_item.gone == false and R.now == "DEFAULT_BLANK", "fades in, with the pressed one lit and its picture in sight")
v.here = 2 P.step(true) P.quick(v) check(T.now == "UNFOCUS_W" and R.now == "FOCUS_BLANK" and R.kids.c_slot.now == "BLANK", "pressing another one the previous goes dark; an empty one lights up too")
n = R.count v.hit = false P.step(true) P.quick(v) check(R.count == n, "without starting over on every frame") v.hit = true P.step(true) P.quick(v) check(R.count == n + 1, "but it does if it is pressed again")
v.bye = true P.step(true) P.quick(v) check(Q.now == "FADE_OUT", "and fades out") check(Q.kids.c_assist_move.gone == true, "no label outside the inventory")
v = { list = { gun, nil, herb }, here = 1, set = true, label = "Erase" } P.step(true) P.quick(v)
local As = Q.kids.c_assist_move check(Q.kids.c_key.now == "REGISTER" and As.gone == false and As.kids.c_assist_position.now == "TOP_W" and As.kids.c_assist_position.kids.c_assist_comp.kids.m_text.text == "Erase", "assigning, the game's label next to the chosen one")
P.step(true) P.quick({ list = { gun, nil, herb }, done = 1 }) check(T.now == "DECIDE_W" and As.gone == true, "and the coloured fill only when confirming")
local U = made.re3coop_ps5_guide.g.view.kids.main U.kids.c_guide.kids.m_btn.p = { x = 1820, y = 1005 } P.step(true) check(P.guide("Move it.", "<A> Ok") == true, "the help and the buttons, where the game says")
local bt = U.kids.c_guide.kids.m_btn x, y = where(made.re3coop_ps5_guide.g, bt.p.x, bt.p.y, 4)
check(bt.text == "<A> Ok" and U.kids.c_guide.kids.m_guide.text == "Move it." and x > 900 and x < 940 and math.abs(y - 996) < 1, "with their texts, on the right of their half")
check(U.kids.c_header.gone == true and U.kids.c_blur.gone == true and U.kids.c_guide.gone ~= true and U.kids.c_guide.kids.sheet1.gone == true and bt.gone ~= true, "and without the rest of that resource")
do                                                      -- what never runs out, and a weapon with parts on
    local one = view.list[0]
    local num, icon = a.kids.c_item.kids.c_num, a.kids.c_item.kids.icon_item
    check(icon.parts == 0, "the picture of a weapon as it comes")
    view.list[0] = { arm = 1, ty = 11, id = 11, key = "a11", n = "∞", full = false, wide = true, parts = 257 } P.step(true) P.slots(view)
    check(num.now == "DIGIT_2" and num.kids.c_num_cr.now == "DEFAULT" and num.kids.c_num_cr.kids.m_num.text == "∞", "the sign of infinity, in white")
    check(icon.pic == "setWeaponIconTexture11" and icon.parts == 257, "with its parts, the picture that shows them")
    local n = #pics P.step(true) P.slots(view) check(#pics == n, "asked for only once") view.list[0].parts = 256 P.step(true) P.slots(view) check(icon.parts == 256, "and again if they change")
    view.list[0] = one P.step(true) P.slots(view) check(num.kids.c_num_cr.kids.m_num.text == "30" and icon.parts == 0, "and back")
end
do                                                      -- the reticle
    local g = made.re3coop_ps5_reticle.g
    local M = g.view.kids.main local Cc, dot = M.kids.c_color, M.kids.c_color_sight
    local Ty = Cc.kids.c_reticle_type local pistol, sub, shot = Ty.kids.c_type0, Ty.kids.c_type2, Ty.kids.c_type1
    check(made.re3coop_ps5_reticle.drawn == false, "the reticle waits hidden")
    P.step(true) check(P.reticle({ cat = 0, ty = 3, bye = true }) == true and made.re3coop_ps5_reticle.drawn == false, "nothing goes away if there was nothing")
    P.step(true) check(P.reticle({ cat = 9, ty = 46, rate = 0 }) == true and made.re3coop_ps5_reticle.drawn == false, "a knife has none")
    P.step(true) check(P.reticle({ cat = 0, ty = 3, rate = 0, tint = 3, laser = 0 }) == true and made.re3coop_ps5_reticle.drawn == true and M.now == "FADE_IN" and Ty.now == "TYPE0" and pistol.now == "DEFAULT" and pistol.play == false and pistol.frame == 0 and Cc.now == "DEFAULT", "a pistol: its own, open")
    x, y = where(g, 960, 540, 4) check(math.abs(x - 480) < 0.1 and math.abs(y - 540) < 0.1, "in the middle of their half")
    check(dot.gone == true, "without a laser")
    P.step(true) P.reticle({ cat = 0, ty = 3, rate = 42.5, tint = 3 }) check(pistol.frame == 42.5 and pistol.play == false, "it closes as the aim settles") local n = pistol.frames
    P.step(true) P.reticle({ cat = 0, ty = 3, rate = 42.5, tint = 3 }) check(pistol.frames == n, "without repeating it")
    P.step(true) P.reticle({ cat = 0, ty = 3, rate = 100, tint = 3 }) check(pistol.now == "TO_CONCENTRATE" and pistol.play == true and pistol.frame == 42.5, "settled: it lights up, and that animation does play")
    P.step(true) P.reticle({ cat = 0, ty = 3, rate = 20, tint = 1 }) check(pistol.now == "DEFAULT" and pistol.play == false and pistol.frame == 20 and Cc.now == "BLUE", "moving opens it again, in the colour chosen")
    P.step(true) P.reticle({ cat = 2, ty = 21, rate = 20, tint = 3, sight = true, laser = 2 })
    check(Ty.now == "TYPE2_S" and Ty.kids.c_type2_s.frame == 20 and dot.gone == false and dot.visible == true and dot.now == "GREEN" and dot.kids.c_sight_type.now == "TYPE2_S", "a rifle with its laser")
    P.step(true) P.reticle({ cat = 2, ty = 21, rate = 20, tint = 3 }) check(Ty.now == "TYPE2" and sub.frame == 20 and sub.now == "DEFAULT" and dot.gone == true, "and without it")
    P.step(true) P.reticle({ cat = 1, ty = 11, rate = 5, tint = 3 }) check(Ty.now == "TYPE1" and shot.frame == 5, "the shotgun has its own")
    P.step(true) P.reticle({ cat = 7, ty = 49, rate = 5, tint = 3 }) check(Ty.now == "TYPE8", "and the rocket launcher that never runs out")
    P.step(true) P.reticle({ cat = 18, ty = 50, rate = 5, tint = 3 }) check(Ty.now == "TYPE9", "and the biggest one")
    P.step(true) P.reticle({ bye = true }) check(M.now == "FADE_OUT", "lowering the weapon it fades out") P.step(true) P.step(true) check(made.re3coop_ps5_reticle.drawn == false, "and hides")
    P.step(true) P.reticle({ cat = 0, ty = 3, rate = 0, tint = 3 }) check(M.now == "FADE_IN" and pistol.now == "DEFAULT" and pistol.frame == 0, "and starts over the next time")
end
do                                                      -- with the item box open: the cursor may be in its list, and the menu goes where it is told
    P.step(true) P.slots({ list = view.list, total = 12, cursor = nil, gun = 21, fits = {}, menu = { list = { { "Take out", pic = 9, most = 40, num = 40 } }, at = 1 }, spot = { 282, 400 } })
    check(mode.kids.c_pointer_move.gone == true and a.now == "DEFAULT_W" and c.now == "DEFAULT", "with the cursor in the list, no slot is marked")
    x, y = where(G, W.p.x, W.p.y, 4) check(P.commands() and math.abs(x - 282) < 0.1 and math.abs(y - 400) < 0.1, "and the menu goes where it is told")
    P.step(true) P.slots(view) check(mode.kids.c_pointer_move.gone == false and not P.commands(), "and back as usual")
end
do                                                      -- the list of the item box
    local g = made.re3coop_ps5_box.g
    local M = g.view.kids.main local S = M.kids.sl_itembox local first = S.kids.si_itembox
    M.p, S.p, first.p = { x = 10, y = 20 }, { x = 320, y = 184 }, { x = 0, y = 40 }
    first.kids.HitArea.size, first.kids.HitArea.corner, first.kids.HitArea.p = { w = 640, h = 78 }, 4, { x = -20, y = 0 }     -- from its left, half way up
    first.kids.c_cursor.kids.wide.size = { w = 3000, h = 300 } first.kids.c_gauge.kids.bar.size = { w = 3000, h = 300 }
    local rows, asked = { first }, nil
    function grow(o, n, k)
        asked = { n, k }
        for i = 1, n do add(o, { row("si_itembox" .. i) }) end      -- the last one is a spare
        local before = S.kids.c_cover_compoe
        for i = 1, n do local r = o.kids["si_itembox" .. i] r.p = { x = 0, y = 40 + 80 * i } before.m[0x38], before = r.at, r rows[i + 1] = r end
        o.m[0x118] = first.at
    end
    local file, wrote, mark = { out = 45 }, 0, nil
    json = { load_file = function() return file end, dump_file = function(_, o) file, wrote = o, wrote + 1 return true end }
    __session = { BUILD = 46 }
    check(P.box_rows() == nil and P.box({ list = {} }) == nil and made.re3coop_ps5_box.drawn == false, "the list of the item box: until it has its rows the other file draws it")
    P.step(true) P.box_make() check(file.trying == true and not asked, "it is written down before the list makes them")
    for _ = 1, 89 do P.step(true) P.box_make() end check(not asked and wrote == 1, "and time is left for that to reach the disk")
    P.step(true) P.box_make() check(asked and asked[1] == 9 and asked[2] == 9 and S.sets.set_InputType == 0 and P.box_rows() == nil, "then the engine makes the nine the game shows, and nobody moves it from outside")
    for _ = 1, 3 do P.step(true) P.box_make() end
    local z = P.box_rows() check(z and file.trying == false and wrote == 2, "and two frames later they can be used")
    P.step(true) local q1, q2, q3, q4 = { arm = true, ty = 21, id = 21, n = "∞", s = "Assault Rifle", wide = true, parts = 1 }, { id = 90, n = 1, s = "Bolt Cutters", hide = true, why = "no" }, { id = 32, n = 60, full = true, s = "Handgun Ammo" }, { id = 31, n = 0, s = "Shells" }
    check(P.box({ list = { q1, q2, q3, q4 }, at = 1 }) == true and made.re3coop_ps5_box.drawn == true and M.now == "FADE_IN" and M.kids.itembox_bg.gone == true and S.kids.sb_itembox.gone == true, "the list shows, without its background nor its bar")
    x, y = where(g, 10 + 320 - 20, 20 + 184 + 40 - 40, 4) check(math.abs(x - z.x) < 0.1 and math.abs(y - z.y) < 0.1, "its first row starts where it is said")
    x2 = where(g, 10 + 320 + 620, 0, 4) local _, y2 = where(g, 0, 20 + 184 + 40 - 40 + 80 * z.n, 4) check(math.abs(x2 - z.x - z.w) < 0.1 and math.abs(y2 - z.y - z.n * z.h) < 0.1, "and the last one ends where it is said")
    check(z.x > 446 and x2 < 945 and y2 < 760 and z.n >= 7, "it fits between the slots and the edge, and above the description: " .. z.n .. " rows of " .. math.floor(z.h))
    check(rows[z.n + 1].gone == true and rows[10].gone == true and rows[5].gone == true and rows[4].gone ~= true, "the ones that do not fit and the ones left over are hidden")
    local r1, r2, r3, r4 = rows[1].kids, rows[2].kids, rows[3].kids, rows[4].kids
    check(rows[1].now == "FOCUS" and r1.c_cursor.gone == false and r1.c_cursor.now == "DEFAULT" and r1.c_slot.now == "ITEM_W" and r1.c_item.now == "ITEM_W" and r1.c_item.kids.icon_item.pic == "setWeaponIconTexture21" and r1.m_name.text == "Assault Rifle", "the marked one, a weapon of two slots")
    check(r1.c_num.pattern == 1 and r1.c_num.now == "SELECT" and r1.c_num.kids.m_num01.text == "∞", "that never runs out")
    check(rows[2].now == "DISABLE" and r2.c_num.gone == true and r2.c_cursor.gone == true and r2.c_item.kids.icon_item.pic == "setItemIconTexture90", "one that stays: greyed out, and there is only one")
    check(rows[3].now == "DEFAULT" and r3.c_num.pattern == 0 and r3.c_num.now == "FULL_DEFAULT" and r3.c_num.kids.m_num.text == "60" and r4.c_num.now == "EMPTY_DEFAULT" and r3.c_slot.now == "DEFAULT", "a full one and an empty one")
    P.step(true) P.box({ list = { q1, q2, q3, q4 }, at = 2 }) check(rows[1].now == "UNFOCUS" and r1.c_cursor.gone == true and rows[2].now == "DISABLE_FOCUS" and r2.c_cursor.gone == false, "going down, the mark moves")
    P.step(true) P.box({ list = { q1, q2, q3, q4 }, at = 3, lock = true }) check(rows[3].now == "SELECT" and r3.c_cursor.now == "LOCK" and r3.c_num.now == "FULL" and rows[2].now == "DISABLE", "with its menu open it stays lit")
    rows[3].now = "DEFAULT" P.step(true) P.box({ list = { q1, q2, q3, q4 }, at = 3 }) check(rows[3].now == "FOCUS", "if the list changes it by itself, it is corrected") local n = rows[3].count P.step(true) P.box({ list = { q1, q2, q3, q4 }, at = 3 }) check(rows[3].count == n, "and otherwise nothing is repeated")
    P.step(true) P.box({ list = { q3 } }) check(rows[1].now ~= "FOCUS" and r1.c_num.pattern == 0 and r1.c_num.kids.m_num.text == "60" and rows[2].gone == true, "what is left goes up, and the rest hide")
    P.step(true) P.step(true) check(made.re3coop_ps5_box.drawn == false, "closed, it hides")
    -- the game went down while the rows were being made
    local function again(o, past) file, P.box_ok, P.bad.box, P.h.box.rows, P.h.box.asked, P.h.box.made, asked = o, nil, nil, nil, nil, nil, nil __session.past = past for _ = 1, 100 do P.step(true) P.box_make() end end
    grow = function(_, n, k) asked = { n, k } end
    again({ trying = true }, nil) check(asked, "if it was being made and the game was closed as usual, it is made again")
    again({ trying = true }, "it went down") check(not asked and P.bad.box and file.out == 46 and P.box_rows() == nil and P.box({ list = {} }) == nil, "if the game went down with it, this version does not try again")
    again({ out = 46 }, nil) check(not asked and P.bad.box, "not the next times either") again({ out = 45 }, nil) check(asked and not P.bad.box, "a newer one does")
    json, __session = nil, nil
end
P.on = false P.step(true) check(P.slots(view) == nil and P.ammo(1, 1) == nil, "turned off, the other file draws") P.on = true
P.step(false) P.step(false) check(made.re3coop_ps5_slots.drawn == false, "they hide during the pause")
local q = c.kids.c_item c.kids.c_item.call = nil view.list[2] = nil P.step(true) check(P.slots(view) == nil and P.bad.slots, "an error leaves out that piece and nothing else") P.step(true) check(P.ammo(1, 1) == true, "the others go on")
live = false P.step(true) check(P.h.ammo == nil, "if they go away with the scene, they are set up again")
local L1, R1 = P.PLACE.quick, P.PLACE.hud for n, p in pairs({ quick = L1, hud = R1 }) do local mid, w = p.x + p.k * 1520, 272 * p.k check(mid + w < 945 and mid - w > (n == "quick" and 455 or 0), "the D-pad fits whole with long weapons on both sides: " .. n) end
print(all .. " checks") os.exit(ok and 0 or 1)
