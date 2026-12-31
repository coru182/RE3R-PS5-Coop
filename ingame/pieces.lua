-- The game's original pieces for player 2's half: slots, pulse, description, shortcut D-pad, ammo
-- counter, item label, reticle and the list of the item box. For each one, another interface like it (same resource) is made on output 2 and driven by the
-- names of its parts and states, as the game does with player 1's. If one is missing, coop.lua draws it.
local P = { on = true, bad = {}, h = {}, n = 0, told = 0 }
__pieces = P
local GUI, N = "via.gui.GUI", "offline.gui."
local SRC = {
    slots = { ty = "EsInventorySlotBehavior", need = "main/c_position_move/mode/c_list/c_slot_item00/c_item/icon_item" },
    vital = { ty = "EsInventoryVitalBehavior", need = "main/c_gauge/gauge" },
    caption = { ty = "EsInventoryCaptionBehavior", need = "main/m_caption" },
    quick = { ty = "EsShortcutBehavior", need = "c_shortcut/c_slot_top/icon_item" },
    ammo = { ty = "EsRemainingBulletBehavior", need = "main/c_type/c_type0/m_num0" },
    card = { ty = "EsGetItemInfoBehavior", need = "main/c_item_icon/c_item_icon_comp/icon_item" },
    reticle = { ty = "EsReticleBehavior", need = "main/c_color/c_reticle_type/c_type0" },
    guide = { ty = "GeneralGuideBehavior", from = "TextButton" },        -- the help and the buttons: their place comes from the game itself
    box = { ty = "EsItemBoxBehavior", need = "main/sl_itembox/si_itembox" },
}
local ORDER = { "ammo", "reticle", "card", "quick", "slots", "vital", "caption", "guide", "box" }
P.ORDER = ORDER
local FITTED, FIT, SAFE, ANCHORS = 0x80, 0x90, 0x130, 0x1D0             -- via.gui.GUI, same as in coop.lua
local NODE_ALL, NODE_DIRTY, CHILD, NEXT = 0x4C, 0x4E, 0x118, 0x38
local function say(s) if P.told < 700 then P.told = P.told + 1 log.info("[pieces] " .. s) end end
local function comp(go, t) return go and go:call("getComponent(System.Type)", sdk.typeof(t)) end
local function scene() return sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene") end
local function is(o, t) return o:get_type_definition():is_a(t) end
local function node(o, at)
    local q = o:read_qword(at)
    return q ~= 0 and sdk.to_managed_object(sdk.to_ptr(q)) or nil
end
local function dirty(o, left)
    o:write_byte(NODE_DIRTY, o:read_byte(NODE_DIRTY) | 1)
    local c = is(o, "via.gui.Control") and node(o, CHILD)
    while c and left > 0 do
        left = left - 1
        if c:read_byte(NODE_ALL) & 8 ~= 0 then left = dirty(c, left) end
        c = node(c, NEXT)
    end
    return left
end
local function bad(k, why)
    P.bad[k] = true
    say(k .. ": not used, drawn apart; " .. tostring(why))
    local h = P.h[k]
    if h then pcall(function() h.go:call("set_DrawSelf", false) end) h.shown = false end
end
------------------------------------------------ parts and states
local function find(o, path)                        -- by name, one level at a time
    for part in path:gmatch("[^/]+") do
        local c, k = node(o, CHILD), 0
        while c and k < 80 and tostring(c:call("get_Name")) ~= part do c, k = node(c, NEXT), k + 1 end
        if not c or k >= 80 then return nil end
        o = c
    end
    return o
end
P.find = find
local at
function at(h, path, spare)                   -- a part of a piece, looked up only once, from the one that contains it. spare: it may well not be there
    local e = h.parts[path]
    if e == nil then
        local up, last = path:match("^(.*)/([^/]+)$")
        local from = up and at(h, up)
        local o = (not up or from) and find(from and from.o or h.view, last or path)
        e = o and { o = o:add_ref() } or false
        h.parts[path] = e
        if not e and not spare then say(h.k .. ": missing " .. path) end
    end
    return e or nil
end
local function names(e)
    if not e.names then
        e.names, e.list = {}, {}
        if is(e.o, "via.gui.Control") then
            for i = 0, math.min(e.o:call("getPlayStateNamesCount") or 0, 60) - 1 do
                local s = tostring(e.o:call("getPlayStateNames(System.UInt64)", i))
                e.names[s], e.list[#e.list + 1] = true, s
            end
        end
    end
    return e.names
end
local function state(h, path, ...)                  -- the first of those states the part has; not repeated if it is already set
    local e = at(h, path)
    if not e then return end
    local has = names(e)
    for _, s in ipairs({ ... }) do
        if has[s] then
            if e.s ~= s then e.s = s e.o:call("set_PlayState", s) end
            return s
        end
    end
    local k = path:gsub("%d", "") .. (...)
    if not P[k] then P[k] = true say(h.k .. ": " .. path .. " does not have the state " .. table.concat({ ... }, "/") .. "; it has " .. table.concat(e.list, " ")) end
end
local function again(h, path, ...)                  -- the same, but starts it again
    local e = at(h, path)
    if e then e.s = nil end
    return state(h, path, ...)
end
local function show(h, path, on)                    -- by the mark that animations do not touch
    local e = at(h, path, not on)
    if e and e.on ~= on then e.on = on e.o:call("set_ForceInvisible", not on) end
end
local function write(h, path, s)
    local e = at(h, path)
    if e and e.text ~= s then e.text = s e.o:call("set_Message", s) end
end
local function icon(h, path, kind, id, parts)       -- parts: the ones a weapon has on, which show in its picture
    local e = at(h, path)
    parts = parts or 0
    if not e or e.id == id and e.kind == kind and e.parts == parts then return end
    local g = sdk.get_managed_singleton("offline.gui.GUIMaster")
    if not g then return end
    if kind == 1 then g:call("setItemIconTexture", e.o, id) else g:call("setWeaponIconTexture", e.o, id, parts) end
    e.id, e.kind, e.parts = id, kind, parts
end
local function move(h, path, x, y)
    local e = at(h, path)
    if e and (e.x ~= x or e.y ~= y) then e.x, e.y = x, y e.o:call("set_Position", Vector3f.new(x, y, 0)) end
end
------------------------------------------------ setting up
local function notes(h)                             -- to the log, once: parts, place and states
    local left = 90
    local function walk(o, depth)
        local c = node(o, CHILD)
        while c and left > 0 do
            local name = tostring(c:call("get_Name"))
            if not name:find("^c_slot_item[0-9]*[1-9]$") and not name:find("^c_slot_item1") and not name:find("^si_command0[1-9]") and not name:find("^c_slot_[blr]") then
                left = left - 1
                local s = string.rep(" ", depth) .. name .. ":" .. c:get_type_definition():get_name()
                if is(c, "via.gui.TransformObject") or is(c, "via.gui.Rect") or is(c, "via.gui.Text") then
                    local p = c:call("get_Position")
                    s = s .. string.format(" @%.0f,%.0f", p.x, p.y)
                end
                if is(c, "via.gui.Rect") then local z = c:call("get_Size") s = s .. string.format(" %.0fx%.0f", z:get_field("w"), z:get_field("h")) end
                if is(c, "via.gui.Text") then local z = c:call("get_FontSize") s = s .. string.format(" letter %s %.0fx%.0f", tostring(c:call("get_FontSlot")), z:get_field("w"), z:get_field("h")) end
                if is(c, "via.gui.Control") then
                    local e = { o = c }
                    names(e)
                    if #e.list > 0 then s = s .. " [" .. table.concat(e.list, " ") .. "] at " .. tostring(c:call("get_PlayState")) end
                end
                say(h.k .. " " .. s)
                if depth < 7 and is(c, "via.gui.Control") then walk(c, depth + 1) end
            end
            c = node(c, NEXT)
        end
    end
    walk(h.view, 0)
end
local function blur(o, left)                        -- what blurs the background takes the image of the other camera
    local c = node(o, CHILD)
    while c and left > 0 do
        left = left - 1
        if is(c, "via.gui.BlurFilter") then c:call("set_ForceInvisible", true) P.blurs = (P.blurs or 0) + 1
        elseif is(c, "via.gui.Control") then left = blur(c, left) end
        c = node(c, NEXT)
    end
    return left
end
local function route(o)                             -- the names from the view down to that part
    local s
    for _ = 1, 12 do
        if not o or is(o, "via.gui.View") then return s end
        local name = tostring(o:call("get_Name"))
        s = s and name .. "/" .. s or name
        o = o:call("get_Parent")
    end
end
local function build(k)
    local sc = scene()
    local all = sc and sc:call("findComponents(System.Type)", sdk.typeof(N .. SRC[k].ty))
    local need = SRC[k].need
    for _, b in ipairs(all and all:get_elements() or {}) do
        local go = b:call("get_GameObject")
        local g = comp(go, GUI)
        local asset = g and g:call("get_Ready") == true and g:call("get_Asset")
        if asset and SRC[k].from then need = route(b:get_field(SRC[k].from)) asset = need and asset end
        if asset then
            local mine = sdk.find_type_definition("via.GameObject"):get_method("create(System.String, via.Folder)"):call(nil, "re3coop_ps5_" .. k, go:call("get_Folder"))
            if not mine then return nil end
            mine = mine:add_ref()
            local gui = mine:call("createComponent(System.Type)", sdk.typeof(GUI))
            if not gui then return nil end
            gui = gui:add_ref()
            local seg = g:call("get_Segment") or 0
            gui:call("set_Segment", seg)
            gui:call("set_RenderOutputID", 2)
            gui:call("set_Asset", asset)
            say(string.format("%s: copy of %s, segment %s", k, tostring(go:call("get_Name")), tostring(seg)))
            return { k = k, go = mine, g = gui, need = need, parts = {}, t = P.n, shown = true }
        end
    end
end
local function fit(h)                               -- place and size: x on the half = p.x + p.k * x of the design
    local g, p = h.g, h.p
    local ow = g:read_float(FITTED)
    if ow <= 0 then return false end
    local want = 2 * p.k
    if h.done == p and math.abs(g:read_float(FIT + 48) - want) < 0.0001 and math.abs(g:read_float(ANCHORS) - h.ax) < 0.01 then return true end
    if not h.sane then
        local w = g:read_float(ANCHORS + 128)
        if ow < 320 or ow > 16384 or math.abs(w - 1920) > 20 or math.abs(g:read_float(FIT + 48) - 1) > 0.7 then
            bad(h.k, string.format("tables differ: output %.0f, corner %.0f, scale %.3f", ow, w, g:read_float(FIT + 48)))
            return false
        end
        h.sane = true
    end
    local ax, ay = 2 * p.x / (1 - want), p.y / (1 - p.k)
    for _, t in ipairs({ FIT, SAFE }) do
        for i = 3, 9 do g:write_float(t + i * 16, want) g:write_float(t + i * 16 + 4, p.k) end
    end
    for i = 0, 8 do g:write_float(ANCHORS + i * 16, ax) g:write_float(ANCHORS + i * 16 + 4, ay) end
    h.ax, h.done = g:read_float(ANCHORS), p
    dirty(h.view, 3000)
    return true
end
-- The D-pad, in the design: centre at 1520, and 272 to each side when there is a weapon of two slots. It fits whole between the
-- grid (which ends at 446) and the edge.
-- The places: where each piece goes on the right half (960 x 1080). HUD: where player 1 has it.
local PLACE = {
    slots = { k = 0.86, x = -568, y = 0 }, quick = { k = 0.84, x = -574, y = -123.6 }, hud = { k = 0.72, x = -422.4, y = 151.2 },
    vital = { k = 0.8, x = 0, y = 172 }, caption = { k = 0.86, x = -145, y = 119 }, ammo = { k = 0.72, x = -422.4, y = 302.4 }, card = { k = 0.72, x = 0, y = 0 },
    guide = { k = 0.8, x = -288, y = 192 }, reticle = { k = 0.72, x = -211.2, y = 151.2 },        -- in the middle of the half
    box = { k = 0.7, x = 262, y = 24 },             -- until its rows are measured
}
P.PLACE = PLACE
local function prepare(h)                           -- hidden until it has its shape
    if h.ready then return true end
    if h.g:call("get_Ready") ~= true then
        if P.n - h.t > 600 then bad(h.k, "it did not finish loading") end
        return false
    end
    if not h.view then
        local v = h.g:call("get_View")
        if not v then return false end
        h.view = v:add_ref()
        h.top = node(h.view, CHILD)
        if not h.top or not find(h.view, h.need) then bad(h.k, "it does not have the expected parts") pcall(notes, h) return false end
        h.top:add_ref()
        h.top:call("set_ForceInvisible", true)
        h.go:call("set_DrawSelf", true)
        blur(h.view, 3000)
        h.p = PLACE[h.k]
        local ok, e = pcall(notes, h)
        if not ok then say(h.k .. ": no detail, " .. tostring(e)) end
    end
    if not fit(h) then
        if P.n - h.t > 900 and not P.bad[h.k] then bad(h.k, "the engine did not fill its tables") end
        return false
    end
    h.go:call("set_DrawSelf", false)
    h.top:call("set_ForceInvisible", false)
    h.ready, h.shown = true, false
    say(h.k .. ": ready after " .. P.n - h.t .. " frames")
    return true
end
local function get(k)                               -- the piece ready to use, or nothing
    local h = P.h[k]
    return P.on and not P.bad[k] and h and h.ready and h or nil
end
P.get = get
function P.use(k, place)                            -- it shows in this frame
    local h = get(k)
    if not h then return nil end
    h.p, h.used = place or PLACE[k], P.n
    fit(h)
    if not h.shown then h.shown = true h.go:call("set_DrawSelf", true) h.fresh = true else h.fresh = false end
    return h
end
function P.step(on)                                 -- on every frame; on: the screen is split
    P.n = P.n + 1
    for i, k in ipairs(ORDER) do
        local h = P.h[k]
        if h and h.go:call("get_Valid") ~= true then P.h[k], h = nil, nil end
        if h and h.shown and h.ready and (not on or h.used ~= P.n - 1) then h.shown = false h.go:call("set_DrawSelf", false) end
        if on and not P.bad[k] then
            if not h then
                if (P.n + i * 9) % 60 == 0 then
                    local ok, e = pcall(build, k)
                    if ok then P.h[k] = e else bad(k, e) end
                end
            elseif not h.ready then
                local ok, e = pcall(prepare, h)
                if not ok then bad(k, e) end
            end
        end
    end
end
local function safe(k, f, ...)                      -- an error in a piece leaves it out and does not stop the rest
    if P.bad[k] then return end
    local ok, e = pcall(f, ...)
    if not ok then bad(k, e) return end
    return e
end
------------------------------------------------ slots
local LIST = "main/c_position_move/mode/c_list/"
local PAD = { "TOP", "RIGHT", "BOTTOM", "LEFT" }
local function count(h, path, q)                    -- the number: green when full, red at zero
    if not q or q.hide then state(h, path, "DISABLE", "DEFAULT") show(h, path, false) return end
    local s = tostring(q.n)
    show(h, path, true)
    state(h, path, "DIGIT_" .. (tonumber(s) and math.min(#s, 4) or 2), "DEFAULT")          -- the sign of infinity takes two
    state(h, path .. "/c_num_cr", q.n == 0 and "EMPTY" or q.full and "FULL" or "DEFAULT", "DEFAULT")
    write(h, path .. "/c_num_cr/m_num", s)
end
-- The menu of the selected item: list = { text, pic = number of the picture }, at = the marked one. x, y: the selected slot, in the design.
local COMMAND, ROW = "main/c_position_move/mode/c_command", 49
local function commands(h, menu, x, y)
    local list = COMMAND .. "/list_command"
    local first = at(h, list .. "/si_command00")
    if not first or not at(h, list .. "/si_command00/m_command") then return false end
    if not first.px then local q = first.o:call("get_Position") first.px, first.py = q.x, q.y end
    for i = 0, 5 do
        local p, m = list .. string.format("/si_command%02d", i), menu.list[i + 1]
        local e = at(h, p)
        if not e then
            if m then return false end
            break
        end
        show(h, p, m ~= nil)
        if m then
            move(h, p, first.px, first.py + i * ROW)
            local now, here = tostring(e.o:call("get_PlayState")), i + 1 == menu.at      -- the list also changes them by itself
            if here and now ~= "FOCUS" and now ~= "SELECT" then e.o:call("set_PlayState", "FOCUS")
            elseif not here and now ~= "DEFAULT" and now ~= "UNFOCUS" then e.o:call("set_PlayState", "UNFOCUS") end
            write(h, p .. "/m_command", m[1])
            local sel = p .. "/c_selector"      -- the "< 10 >", for choosing how many
            show(h, sel, m.most ~= nil)
            if m.most then
                write(h, sel .. "/m_num", tostring(m.num))
                show(h, sel .. "/arrow_l", m.num > 1)
                show(h, sel .. "/arrow_r", m.num < m.most)
            end
            local pic = at(h, p .. "/icon_command")
            if pic and m.pic and pic.uv ~= m.pic then pic.uv = m.pic pic.o:call("set_UVPatternNo", m.pic) end
        end
    end
    move(h, list, x, y)                             -- it is outside the list of slots
    state(h, list .. "/c_command_bg", "size_" .. #menu.list)
    show(h, COMMAND, true)
    if h.menu ~= menu then h.menu = menu again(h, COMMAND, "FADE_IN", "DEFAULT") end
    return true
end
local function pos(e) local q = e.o:call("get_Position") return q.x, q.y end
local DUP = LIST .. "c_dup_slot_move"
local function carried(h, q, x, y)                  -- moving: the copy of what was grabbed goes with the selected one
    show(h, DUP, q ~= nil)
    if not q then h.dup = nil return end
    local e, w, p = at(h, DUP), q.wide and "_W" or "", DUP .. "/c_dup_slot"
    if not e then return end
    if not e.px then e.px, e.py = pos(e) end
    move(h, DUP, e.px + x, e.py + y)
    if h.dup ~= q.key then h.dup = q.key again(h, p, "FADE_IN" .. w, "DEFAULT" .. w, "DEFAULT") end
    state(h, p .. "/c_slot", "DEFAULT" .. w, "DEFAULT")
    state(h, p .. "/c_item", q.wide and "ITEM_W" or "DEFAULT", "DEFAULT")
    icon(h, p .. "/c_item/icon_item", q.arm and 2 or 1, q.id, q.parts)
    count(h, p .. "/c_item/c_num", q)
    state(h, p .. "/c_item/c_equip", "DEFAULT")
    show(h, p .. "/c_shortcut", false)
end
-- v: list = slots (nothing = empty, "covered" = taken by the one next to it), total, cursor (nothing = none of them), gun = weapon in hand, mix = what is being combined,
-- carry = where it is moved from, spot = where the menu goes on the half, if not next to the selected one
local function slots(v)
    local h = P.h.slots
    h = P.use("slots", h and h.place)
    if not h then return end
    local lines = v.total > 8 and "LINE" .. (v.total + 3) // 4 or "DEFAULT"     -- the game shows two rows, and the others with their own state
    local whole = at(h, LIST:sub(1, -2))
    if not whole.px then whole.px, whole.py = pos(whole) end
    for _, p in ipairs({ "main/c_position_move/mode", LIST:sub(1, -2) }) do
        local e = at(h, p)
        if next(names(e)) then state(h, p, lines, "DEFAULT") end
    end
    local lx, ly = pos(whole)                       -- with more rows the game may scroll the list: here it stays where it was
    if math.abs(lx - whole.px - (h.lx or 0)) + math.abs(ly - whole.py - (h.ly or 0)) > 0.5 then
        h.lx, h.ly = lx - whole.px, ly - whole.py
        local o = PLACE.slots
        h.place = { k = o.k, x = o.x - h.lx * o.k, y = o.y - h.ly * o.k }
        say(string.format("slots: with %s the list goes to %.0f,%.0f", lines, lx, ly))
    end
    if h.fresh then
        for _, p in ipairs({ "main", "main/c_position_move", "main/c_position_move/mode" }) do
            if names(at(h, p) or { names = {} }).FADE_IN then again(h, p, "FADE_IN") end
        end
        for _, p in ipairs({ "c_notice", "c_hitarea", "empty_board" }) do show(h, "main/c_position_move/mode/" .. p, false) end
    end
    for i = 0, 19 do
        local p = LIST .. string.format("c_slot_item%02d", i)
        local q, here = v.list[i], v.cursor == i
        show(h, p, i < v.total and q ~= "covered")
        if i < v.total and q ~= "covered" then
            local w = q and q.wide and "_W" or ""
            local a = not q and (here and "BLANK_SELECT" or "BLANK") or (here and "SELECT" or "DEFAULT") .. w
            state(h, p, a, "DEFAULT")
            local base = (q and "DEFAULT" or "BLANK") .. (q and w or "")
            if v.mix == i or v.carry == i then state(h, p .. "/c_slot", (here and "DECIDE_FOCUS" or "DECIDE_UNFOCUS") .. w, base)      -- what was grabbed
            else state(h, p .. "/c_slot", base, "DEFAULT") end
            if at(h, p .. "/c_cursor") then
                local c = at(h, p .. "/c_cursor")
                local f = (here and "FOCUS" or "UNFOCUS") .. w
                if names(c)[f] and (here or c.s) then state(h, p .. "/c_cursor", f) elseif next(names(c)) and not names(c).UNFOCUS then state(h, p .. "/c_cursor", a, "DEFAULT") end
            end
            show(h, p .. "/c_item", q ~= nil)
            if q then icon(h, p .. "/c_item/icon_item", q.arm and 2 or 1, q.id, q.parts) end
            count(h, p .. "/c_item/c_num", q)
            state(h, p .. "/c_item/c_equip", q and q.ty and q.ty == v.gun and "EQUIPE" or "DEFAULT")
            state(h, p .. "/c_item/c_info", "DEFAULT")
            state(h, p .. "/c_shortcut", q and q.pad and PAD[q.pad] or "DEFAULT")
            show(h, p .. "/c_shortcut", q ~= nil and q.pad ~= nil)
            show(h, p .. "/c_cover_compoe", v.mix ~= nil and v.mix ~= i and q ~= nil)
            if v.mix and q then state(h, p .. "/c_cover_compoe", v.fits[i] and "COMPOSABLE" or "DEFAULT" .. w, "DEFAULT") end
            local flash = v.flash == i
            show(h, p .. "/c_combine_flash", flash)
            if flash and v.flash_new then again(h, p .. "/c_combine_flash", "COMBINE" .. w, "COMBINE") end
        end
    end
    local a, b = at(h, LIST .. "c_slot_item00"), v.cursor and at(h, LIST .. string.format("c_slot_item%02d", v.cursor)) or nil
    local p = "main/c_position_move/mode/c_pointer_move"
    show(h, p, b ~= nil)
    if a and b then
        a.px, a.py = pos(a)
        b.px, b.py = pos(b)
        move(h, p, b.px - a.px, b.py - a.py)
        state(h, p, "FADE_IN", "DEFAULT")
    end
    local q = v.cursor and v.list[v.cursor]
    carried(h, v.carry and v.carried or nil, b and b.px - a.px or 0, b and b.py - a.py or 0)
    P.menu = false
    if v.menu and (b or v.spot) then
        local x, y
        if v.spot then x, y = (v.spot[1] - h.p.x) / h.p.k, (v.spot[2] - h.p.y) / h.p.k
        else x, y = lx + b.px + 82 + (q and q.wide and 112 or 0), ly + b.py + 22 end
        local sx, sy = h.p.x + h.p.k * x, h.p.y + h.p.k * y
        if sx > 20 and sx < 760 and sy > 0 and sy < 900 then P.menu = commands(h, v.menu, x, y)
        elseif not h.out then h.out = true say(string.format("slots: the menu would be outside the half, at %.0f,%.0f; drawn apart", sx, sy)) end
    end
    if not P.menu then h.menu = nil show(h, COMMAND, false) end
    return true
end
------------------------------------------------ the item box
-- Its list is one of the engine's, which makes its rows out of the first one when it is told how many there are. Here there are always as many as
-- the game has in sight, and what goes in each one is decided outside (coop.lua).
local BOX, SHOWN, MADE = "main/sl_itembox", 9, "box_list.json"
local LEFT, TOP, WIDE, TALL = 486, 153, 446, 572     -- the room there is for it on the half: to the right of the slots, and above the description
local function reach(o, x, y, b, first)             -- how far the shapes of a row go: left, top, right and bottom, seen from the list
    local c, n = node(o, CHILD), 0
    while c and n < 60 do
        n = n + 1
        local name = tostring(c:call("get_Name"))
        local shape = is(c, "via.gui.HitArea") or is(c, "via.gui.Scale9Grid") or is(c, "via.gui.Rect")
        if (shape or is(c, "via.gui.Control")) and not (first and (name == "c_cursor" or name == "c_gauge")) then
            local p = c:call("get_Position")
            if shape then
                local z, v = c:call("get_Size"), c:call("get_ControlPoint")
                local w, t = z:get_field("w"), z:get_field("h")
                local l, u = x + p.x - w * (v & 3) / 2, y + p.y - t * (v >> 2) / 2
                b[1], b[2], b[3], b[4] = math.min(b[1], l), math.min(b[2], u), math.max(b[3], l + w), math.max(b[4], u + t)
            else reach(c, x + p.x, y + p.y, b) end
        end
        c = node(c, NEXT)
    end
    return b
end
local function build_no() return __session and __session.BUILD or 0 end
local function flag(o) if json then pcall(json.dump_file, MADE, o) end end
-- Makes the rows, and finds out where they go. It is called every frame from where the game does this (UpdateBehavior). It is written down before
-- the list makes them: if the game goes down with it, the next time the list is the one drawn in coop.lua.
local function make()
    local h = get("box")
    if not h or h.rows then return end
    local l = at(h, BOX)
    if not h.asked then
        if not P.box_ok and json then
            local ok, o = pcall(json.load_file, MADE)
            o = ok and type(o) == "table" and o or {}
            if o.trying == true and __session and __session.past then o = { out = build_no() } flag(o) end
            if o.out == build_no() then return bad("box", "the last time, the game went down while its list was being made") end
            flag({ trying = true })
        end
        h.asked = P.n + (P.box_ok and 0 or 90)      -- the program outside writes the file a moment later
    end
    if P.n < h.asked then return end
    if not h.made then
        h.made = P.n
        l.o:call("set_InputType", 0)                -- nobody moves it but this
        l.o:call("set_MouseSelectType", 0)
        l.o:call("init(System.UInt32, System.UInt32, System.Int32, System.Int32)", SHOWN, SHOWN, 0, 0)
        return
    end
    if P.n - h.made < 2 then return end
    local all, c, n = {}, node(l.o, CHILD), 0
    while c and n < 60 do
        n = n + 1
        if is(c, "via.gui.SelectItem") then local p = c:call("get_Position") all[#all + 1] = { o = c:add_ref(), x = p.x, y = p.y } end
        c = node(c, NEXT)
    end
    table.sort(all, function(a, b) return a.y < b.y end)
    if #all < SHOWN then error("the list made " .. #all .. " rows") end
    local lx, ly = pos(l)
    local mx, my = pos(at(h, "main"))
    local b = reach(all[1].o, all[1].x, all[1].y, { 1e9, 1e9, -1e9, -1e9 }, true)
    local wide, step = b[3] - b[1], all[2].y - all[1].y
    local s = string.format("%d rows, the first one from %.0f,%.0f to %.0f,%.0f, the next one %.0f below, the list at %.0f,%.0f", #all, b[1], b[2], b[3], b[4], step, mx + lx, my + ly)
    if wide < 200 or wide > 1300 or step < 30 or step > 160 then error(s) end
    local k = math.min(0.86, WIDE / wide)
    local fits = math.max(5, math.min(SHOWN, math.floor(TALL / (k * step) + 0.01)))
    h.place = { k = k, x = LEFT - k * (mx + lx + b[1]), y = TOP - k * (my + ly + (b[2] + b[4] - step) / 2) }
    h.shape = { n = fits, x = LEFT, y = TOP, w = k * wide, h = k * step }
    h.rows = {}
    for i, e in ipairs(all) do
        if i <= fits then h.rows[i] = { k = "box", view = l.o, parts = { row = { o = e.o } } } else e.o:call("set_ForceInvisible", true) end
    end
    say(string.format("box: %s; on the half %d of them, at %.2f", s, fits, k))
    if not P.box_ok then P.box_ok = true flag({ trying = false }) end
end
-- v: list[1..] = what is in sight, at = the marked one, lock = with its menu open
local function box(v)
    local h = get("box")
    if not h or not h.rows then return end
    P.use("box", h.place)
    if h.fresh then
        again(h, "main", "FADE_IN", "DEFAULT")
        for _, p in ipairs({ "main/itembox_bg", "main/itembox_bg_line2", BOX .. "/sb_itembox", BOX .. "/c_cover_compoe" }) do show(h, p, false) end
    end
    for i, r in ipairs(h.rows) do
        local q, here = v.list[i], v.at == i
        show(r, "row", q ~= nil)
        if q then
            local e, off = r.parts.row, q.why and "DISABLE" or nil
            if e.s and tostring(e.o:call("get_PlayState")) ~= e.s then e.s = nil end        -- the list also changes them by itself
            if here then state(r, "row", off and (v.lock and "DISABLE_SELECT" or "DISABLE_FOCUS") or v.lock and "SELECT" or "FOCUS", "FOCUS", "DEFAULT")
            else state(r, "row", off or r.lit and "UNFOCUS" or "DEFAULT", "DEFAULT") end
            r.lit = here or r.lit
            local w = q.wide and "ITEM_W" or "DEFAULT"
            show(r, "row/c_cursor", here)
            if here then state(r, "row/c_cursor", v.lock and "LOCK" or "DEFAULT", "DEFAULT") end
            state(r, "row/c_slot", w, "DEFAULT")
            state(r, "row/c_item", w, "DEFAULT")
            state(r, "row/c_item/c_info", "DEFAULT")
            show(r, "row/c_gauge", false)
            icon(r, "row/c_item/icon_item", q.arm and 2 or 1, q.id, q.parts)
            write(r, "row/m_name", q.s)
            local num = at(r, "row/c_num")
            show(r, "row/c_num", not q.hide)
            if num and not q.hide then
                local free = type(q.n) ~= "number"  -- it never runs out: the sign of infinity is another set of states
                if num.free ~= free then num.free, num.s = free, nil num.o:call("set_StatePattern", free and 1 or 0) end
                if q.n == 0 then state(r, "row/c_num", here and "EMPTY" or "EMPTY_DEFAULT", "DEFAULT")
                elseif q.full then state(r, "row/c_num", here and "FULL" or "FULL_DEFAULT", "DEFAULT")
                else state(r, "row/c_num", here and "SELECT" or "DEFAULT", "DEFAULT") end
                write(r, "row/c_num/" .. (free and "m_num01" or "m_num"), tostring(q.n))
            end
        end
    end
    return true
end
------------------------------------------------ the rest
local function vital(kind)                          -- FINE, CAUTION or DANGER
    local h = P.use("vital")
    if not h then return end
    if h.fresh then
        again(h, "main", "FADE_IN", "DEFAULT")
        show(h, "main/c_gauge/c_parasite_icon", false)
        local e = at(h, "main/c_gauge/gauge") if e then e.s = nil end
        e = at(h, "main/c_gauge") if e then e.s = nil end
    end
    for _, p in ipairs({ "main/c_gauge", "main/c_gauge/gauge" }) do
        local e = at(h, p)
        if e and names(e)[kind] then state(h, p, kind) end
    end
    return true
end
local function caption(name, text)
    local h = P.use("caption")
    if not h then return end
    if h.fresh then again(h, "main", "DEFAULT_IN", "DEFAULT") show(h, "main/c_search_bg", true) show(h, "main/c_discover_bg", false) show(h, "main/mask", false) end
    write(h, "main/m_item", name)
    write(h, "main/m_caption", text)
    return true
end
local SIDE = { "c_slot_top", "c_slot_right", "c_slot_bottom", "c_slot_left" }
-- Like player 1's: it fades in, the arrow pressed lights up without covering the picture, the one released goes dark,
-- and it fades out. The coloured fill is only for when something is assigned from the inventory.
-- v: list[1..4] = what is assigned, here = the chosen one, hit = just pressed, set = assigning, done = just assigned, label = its label
local function quick(v)
    local h = P.use("quick", v.hud and PLACE.hud or PLACE.quick)
    if not h then return end
    if h.fresh then again(h, "c_shortcut", "FADE_IN", "DEFAULT") h.lit = nil end
    if v.bye then state(h, "c_shortcut", "FADE_OUT") else state(h, "c_shortcut", "FADE_IN", "DEFAULT") end
    state(h, "c_shortcut/c_key", v.set and "REGISTER" or "DEFAULT", "DEFAULT")
    h.lit = h.lit or {}
    for i = 1, 4 do
        local p, q = "c_shortcut/" .. SIDE[i], v.list[i]
        local w = not q and "_BLANK" or q.wide and "_W" or ""
        local a = "DEFAULT"
        if v.done == i and q then a = "DECIDE" h.lit[i] = true
        elseif v.here == i then a = "FOCUS" h.lit[i] = true
        elseif h.lit[i] then a = "UNFOCUS" end
        if h.fresh or v.hit and v.here == i then again(h, p, a .. w, a, "DEFAULT") else state(h, p, a .. w, a, "DEFAULT") end
        state(h, p .. "/c_slot", not q and "BLANK" or (a == "DECIDE" and "DECIDE" or "DEFAULT") .. w, "DEFAULT")
        show(h, p .. "/icon_item", q ~= nil)
        if q then icon(h, p .. "/icon_item", q.arm and 2 or 1, q.id, q.parts) end
        count(h, p .. "/c_num", q)
        show(h, p .. "/c_shortcut", false)
    end
    local tip = "c_shortcut/c_assist_move"
    local on = v.label ~= nil and v.label ~= "" and v.here ~= nil
    show(h, tip, on)
    if on then
        local q = v.list[v.here]
        state(h, tip .. "/c_assist_position", PAD[v.here] .. (q and q.wide and "_W" or ""), PAD[v.here])
        write(h, tip .. "/c_assist_position/c_assist_comp/m_text", v.label)
    end
    return true
end
local function guide(help, keys)                    -- the help in the middle and the buttons to the right, with their pictures
    local h = P.use("guide")
    if not h then return end
    local base, btn = h.need:match("^(.*)/([^/]+)$")
    if not base then error("the help has nowhere to go: " .. h.need) end
    if h.fresh then
        again(h, base, "FADE_IN", "DEFAULT")
        local c, n = h.view, 0                      -- of the same resource, the rest is not used
        for part in base:gmatch("[^/]+") do
            local k = node(c, CHILD)
            c = nil
            while k and n < 200 do
                n = n + 1
                if tostring(k:call("get_Name")) == part then c = k else k:call("set_ForceInvisible", true) end
                k = node(k, NEXT)
            end
            if not c then break end
        end
        local k = c and node(c, CHILD)
        while k and n < 200 do                      -- neither is the band behind: the game does not show it in the inventory
            n = n + 1
            if not is(k, "via.gui.Text") then k:call("set_ForceInvisible", true) end
            k = node(k, NEXT)
        end
    end
    local e = at(h, h.need)
    if not e.px then e.px, e.py = pos(e) end
    move(h, h.need, e.px - 319, e.py)               -- from the right of the whole screen to the right of their half
    write(h, h.need, keys)
    write(h, base .. "/m_guide", help or "")
    return true
end
local function ammo(mag, rest, full, bye, kind)     -- kind: that of the weapon. The game chooses with it how to count (EsRemainingBulletBehavior.updateParam)
    local h = P.use("ammo")
    if not h then return end
    if bye then state(h, "main", "FADE_OUT") else state(h, "main", "FADE_IN", "DEFAULT") end
    if kind == 10 or kind == 11 then                -- a hand grenade or a flash grenade: its picture and how many are left
        state(h, "main/c_type", "TYPE4")
        state(h, "main/c_type/c_type4", "DEFAULT")
        state(h, "main/c_type/c_type4/c_grenade", kind == 11 and "TYPE1" or "TYPE0")
        write(h, "main/c_type/c_type4/m_num0", tostring(mag))
        return true
    elseif kind == 7 or kind == 8 then              -- a rocket launcher: one number
        state(h, "main/c_type", "TYPE2")
        state(h, "main/c_type/c_type2", mag <= 0 and "EMPTY" or full and "FULL" or "DEFAULT", "DEFAULT")
        write(h, "main/c_type/c_type2/m_num0", tostring(mag))
        return true
    end
    state(h, "main/c_type", "TYPE0")
    state(h, "main/c_type/c_type0", mag <= 0 and "EMPTY" or full and "FULL" or "DEFAULT", "DEFAULT")
    write(h, "main/c_type/c_type0/m_num0", tostring(mag))
    write(h, "main/c_type/c_type0/m_num1", tostring(rest))
    return true
end
-- The reticle (EsReticleBehavior.draw). Each kind of weapon has its own, and its animation is not played: the game puts it at the frame of how
-- settled the aim is, from 0 to 100, and when it gets there it lights up. Some weapons have a laser with one of their parts, which adds its point.
-- v: cat and ty = the kind of weapon and which one, sight = with its laser, rate = how settled, tint and laser = the colours chosen, bye = on its way out
local MARK, TINT = { [0] = 0, 1, 2, 3, 4, 5, 6, 7, 9, [18] = 9 }, { [0] = "RED", "BLUE", "GREEN", "DEFAULT" }
local DOT = "main/c_color_sight"
local function reticle(v)
    local n, was = v.ty == 49 and 8 or MARK[v.cat], get("reticle")       -- the rocket launcher that never runs out has another one
    if was and (v.bye and not was.shown or not v.bye and not n) then return true end      -- knives and grenades have none
    local h = P.use("reticle")
    if not h then return end
    if v.bye then state(h, "main", "FADE_OUT") return true end
    if h.fresh then again(h, "main", "FADE_IN", "DEFAULT") h.mark = nil else state(h, "main", "FADE_IN", "DEFAULT") end
    local s = v.sight and "_S" or ""
    local p = "main/c_color/c_reticle_type/c_type" .. n .. s:lower()
    local e = at(h, p)
    if not e then error("it has no " .. p) end
    state(h, "main/c_color/c_reticle_type", "TYPE" .. n .. s)
    if h.mark ~= p then h.mark, e.s, e.play, e.frame = p, nil, nil, nil end
    local full = v.rate >= 100
    if e.play ~= full then e.play, e.frame = full, nil e.o:call("set_Play", full) end
    state(h, p, full and "TO_CONCENTRATE" or "DEFAULT", "DEFAULT")
    if not full and e.frame ~= v.rate then e.frame = v.rate e.o:call("set_PlayFrame", v.rate) end
    state(h, "main/c_color", TINT[v.tint] or "DEFAULT", "DEFAULT")
    show(h, DOT, v.sight == true)
    if v.sight then
        local d = at(h, DOT)
        if d and d.seen ~= true then d.seen = true d.o:call("set_Visible", true) end
        state(h, DOT, TINT[v.laser] or "DEFAULT", "DEFAULT")
        state(h, DOT .. "/c_sight_type", "TYPE" .. n .. s)
    end
    return true
end
local COMP = "main/c_item_icon/c_item_icon_comp"
local function card(v, x, y)                        -- x, y on the half; got: just picked up, bye: on its way out
    local h = P.use("card")
    if not h then return end
    local w = v.wide and "_W" or ""
    if h.fresh or h.id ~= v.key then
        h.id, h.got = v.key, false
        again(h, "main/c_item_icon", "FADE_IN" .. w, "FADE_IN", "DEFAULT")
    end
    move(h, "main", x / PLACE.card.k, y / PLACE.card.k)
    icon(h, COMP .. "/icon_item", v.kind, v.id)
    write(h, COMP .. "/m_item", v.name)
    write(h, COMP .. "/m_num", v.n > 1 and tostring(v.n) or "")
    state(h, COMP, "DEFAULT" .. w, "DEFAULT")
    show(h, COMP .. "/c_slot/bg_ef", v.got == true)
    show(h, COMP .. "/c_slot/bg_w_ef", v.got == true)
    if v.got and not h.got then h.got = true again(h, COMP .. "/c_slot", "DEFAULT" .. w, "DEFAULT")
    elseif not v.got then state(h, COMP .. "/c_slot", "DEFAULT" .. w, "DEFAULT") end
    if v.bye then state(h, "main/c_item_icon", "FADE_OUT" .. w, "FADE_OUT") end
    return true
end
function P.slots(v) return safe("slots", slots, v) end
function P.commands() return P.menu == true and get("slots") ~= nil end      -- if the slots already showed the menu
function P.vital(k) return safe("vital", vital, k) end
function P.caption(n, t) return safe("caption", caption, n, t) end
function P.quick(v) return safe("quick", quick, v) end
function P.guide(...) return safe("guide", guide, ...) end
function P.ammo(...) return safe("ammo", ammo, ...) end
function P.reticle(v) return safe("reticle", reticle, v) end
function P.card(...) return safe("card", card, ...) end
function P.box_make() safe("box", make) end
function P.box_rows() local h = get("box") return h and h.rows and h.shape or nil end      -- { n = how many are in sight, x, y, w, h = where the first one is on the half }
function P.box(v) return safe("box", box, v) end
