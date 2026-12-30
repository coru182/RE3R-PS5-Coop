-- Piezas originales del juego para la mitad del jugador 2: casilleros, pulso, descripcion, cruceta de accesos rapidos, contador
-- de balas y cartel de objeto. De cada una se arma otra interfaz igual (mismo recurso) en la salida 2 y se la maneja por los
-- nombres de sus partes y de sus estados, como hace el juego con la del jugador 1. Si alguna no esta, dibuja coop3.lua.
local P = { on = true, bad = {}, h = {}, n = 0, told = 0 }
__piezas = P
local GUI, N = "via.gui.GUI", "offline.gui."
local SRC = {
    slots = { ty = "EsInventorySlotBehavior", need = "main/c_position_move/mode/c_list/c_slot_item00/c_item/icon_item" },
    vital = { ty = "EsInventoryVitalBehavior", need = "main/c_gauge/gauge" },
    caption = { ty = "EsInventoryCaptionBehavior", need = "main/m_caption" },
    quick = { ty = "EsShortcutBehavior", need = "c_shortcut/c_slot_top/icon_item" },
    ammo = { ty = "EsRemainingBulletBehavior", need = "main/c_type/c_type0/m_num0" },
    card = { ty = "EsGetItemInfoBehavior", need = "main/c_item_icon/c_item_icon_comp/icon_item" },
    guide = { ty = "GeneralGuideBehavior", from = "TextButton" },        -- la ayuda y los botones: su lugar sale del propio juego
}
local ORDER = { "ammo", "card", "quick", "slots", "vital", "caption", "guide" }
P.ORDER = ORDER
local FITTED, FIT, SAFE, ANCHORS = 0x80, 0x90, 0x130, 0x1D0             -- via.gui.GUI, igual que en coop3.lua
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
------------------------------------------------ partes y estados
local function find(o, path)                        -- por nombre, bajando de a uno
    for part in path:gmatch("[^/]+") do
        local c, k = node(o, CHILD), 0
        while c and k < 80 and tostring(c:call("get_Name")) ~= part do c, k = node(c, NEXT), k + 1 end
        if not c or k >= 80 then return nil end
        o = c
    end
    return o
end
local at
function at(h, path)                          -- la parte de una pieza, buscada una sola vez, desde la que la contiene
    local e = h.parts[path]
    if e == nil then
        local up, last = path:match("^(.*)/([^/]+)$")
        local from = up and at(h, up)
        local o = (not up or from) and find(from and from.o or h.view, last or path)
        e = o and { o = o:add_ref() } or false
        h.parts[path] = e
        if not e then say(h.k .. ": missing " .. path) end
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
local function state(h, path, ...)                  -- el primero de esos estados que la parte tenga; no lo repite si ya esta puesto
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
local function again(h, path, ...)                  -- igual, pero lo vuelve a empezar
    local e = at(h, path)
    if e then e.s = nil end
    return state(h, path, ...)
end
local function show(h, path, on)                    -- por la marca que las animaciones no tocan
    local e = at(h, path)
    if e and e.on ~= on then e.on = on e.o:call("set_ForceInvisible", not on) end
end
local function write(h, path, s)
    local e = at(h, path)
    if e and e.text ~= s then e.text = s e.o:call("set_Message", s) end
end
local function icon(h, path, kind, id)
    local e = at(h, path)
    if not e or e.id == id and e.kind == kind then return end
    local g = sdk.get_managed_singleton("offline.gui.GUIMaster")
    if not g then return end
    if kind == 1 then g:call("setItemIconTexture", e.o, id) else g:call("setWeaponIconTexture", e.o, id, 0) end
    e.id, e.kind = id, kind
end
local function move(h, path, x, y)
    local e = at(h, path)
    if e and (e.x ~= x or e.y ~= y) then e.x, e.y = x, y e.o:call("set_Position", Vector3f.new(x, y, 0)) end
end
------------------------------------------------ armado
local function notes(h)                             -- al informe, una vez: partes, lugar y estados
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
local function blur(o, left)                        -- lo que desenfoca el fondo toma la imagen de la otra camara
    local c = node(o, CHILD)
    while c and left > 0 do
        left = left - 1
        if is(c, "via.gui.BlurFilter") then c:call("set_ForceInvisible", true) P.blurs = (P.blurs or 0) + 1
        elseif is(c, "via.gui.Control") then left = blur(c, left) end
        c = node(c, NEXT)
    end
    return left
end
local function route(o)                             -- los nombres desde la vista hasta esa parte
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
local function fit(h)                               -- lugar y tamano: x en la mitad = p.x + p.k * x del diseno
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
-- La cruceta, en el diseno: centro en 1520 y 272 para cada lado cuando hay un arma de dos casilleros. Entra entera entre la
-- grilla (que termina en 446) y el borde.
-- Los lugares: donde queda cada pieza en la mitad derecha (960 x 1080). HUD: donde la tiene el jugador 1.
local PLACE = {
    slots = { k = 0.86, x = -568, y = 0 }, quick = { k = 0.84, x = -574, y = -123.6 }, hud = { k = 0.72, x = -422.4, y = 151.2 },
    vital = { k = 0.8, x = 0, y = 172 }, caption = { k = 0.86, x = -145, y = 119 }, ammo = { k = 0.72, x = -422.4, y = 302.4 }, card = { k = 0.72, x = 0, y = 0 },
    guide = { k = 0.8, x = -288, y = 192 },
}
P.PLACE = PLACE
local function prepare(h)                           -- escondida hasta tener su forma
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
local function get(k)                               -- la pieza lista para usar, o nada
    local h = P.h[k]
    return P.on and not P.bad[k] and h and h.ready and h or nil
end
P.get = get
function P.use(k, place)                            -- en este cuadro se ve
    local h = get(k)
    if not h then return nil end
    h.p, h.used = place or PLACE[k], P.n
    fit(h)
    if not h.shown then h.shown = true h.go:call("set_DrawSelf", true) h.fresh = true else h.fresh = false end
    return h
end
function P.step(on)                                 -- en cada cuadro; on: la pantalla esta dividida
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
local function safe(k, f, ...)                      -- un error en una pieza la deja afuera y no frena el resto
    if P.bad[k] then return end
    local ok, e = pcall(f, ...)
    if not ok then bad(k, e) return end
    return e
end
------------------------------------------------ casilleros
local LIST = "main/c_position_move/mode/c_list/"
local PAD = { "TOP", "RIGHT", "BOTTOM", "LEFT" }
local function count(h, path, q)                    -- el numero: verde lleno, rojo en cero
    if not q or q.hide then state(h, path, "DISABLE", "DEFAULT") show(h, path, false) return end
    local s = tostring(q.n)
    show(h, path, true)
    state(h, path, "DIGIT_" .. math.min(#s, 4), "DEFAULT")
    state(h, path .. "/c_num_cr", q.n <= 0 and "EMPTY" or q.full and "FULL" or "DEFAULT", "DEFAULT")
    write(h, path .. "/c_num_cr/m_num", s)
end
-- El menu de lo elegido: list = { texto, pic = numero del dibujo }, at = el marcado. x, y: el casillero elegido, en el diseno.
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
            local now, here = tostring(e.o:call("get_PlayState")), i + 1 == menu.at      -- la lista tambien los cambia sola
            if here and now ~= "FOCUS" and now ~= "SELECT" then e.o:call("set_PlayState", "FOCUS")
            elseif not here and now ~= "DEFAULT" and now ~= "UNFOCUS" then e.o:call("set_PlayState", "UNFOCUS") end
            write(h, p .. "/m_command", m[1])
            show(h, p .. "/c_selector", false)  -- el "< 10 >" es para elegir cantidades, aca no se usa
            local pic = at(h, p .. "/icon_command")
            if pic and m.pic and pic.uv ~= m.pic then pic.uv = m.pic pic.o:call("set_UVPatternNo", m.pic) end
        end
    end
    move(h, list, x, y)                             -- va por fuera de la lista de casilleros
    state(h, list .. "/c_command_bg", "size_" .. #menu.list)
    show(h, COMMAND, true)
    if h.menu ~= menu then h.menu = menu again(h, COMMAND, "FADE_IN", "DEFAULT") end
    return true
end
local function pos(e) local q = e.o:call("get_Position") return q.x, q.y end
local DUP = LIST .. "c_dup_slot_move"
local function carried(h, q, x, y)                  -- moviendo: la copia de lo agarrado va con el elegido
    show(h, DUP, q ~= nil)
    if not q then h.dup = nil return end
    local e, w, p = at(h, DUP), q.wide and "_W" or "", DUP .. "/c_dup_slot"
    if not e then return end
    if not e.px then e.px, e.py = pos(e) end
    move(h, DUP, e.px + x, e.py + y)
    if h.dup ~= q.key then h.dup = q.key again(h, p, "FADE_IN" .. w, "DEFAULT" .. w, "DEFAULT") end
    state(h, p .. "/c_slot", "DEFAULT" .. w, "DEFAULT")
    state(h, p .. "/c_item", q.wide and "ITEM_W" or "DEFAULT", "DEFAULT")
    icon(h, p .. "/c_item/icon_item", q.arm and 2 or 1, q.id)
    count(h, p .. "/c_item/c_num", q)
    state(h, p .. "/c_item/c_equip", "DEFAULT")
    show(h, p .. "/c_shortcut", false)
end
-- v: list = casilleros (nada = vacio, "tapado" = lo ocupa el de al lado), total, cursor, gun = arma en la mano, mix = de donde se mezcla, carry = de donde se mueve
local function slots(v)
    local h = P.h.slots
    h = P.use("slots", h and h.place)
    if not h then return end
    local lines = v.total > 8 and "LINE" .. (v.total + 3) // 4 or "DEFAULT"     -- el juego muestra dos filas, y las otras con su estado
    local whole = at(h, LIST:sub(1, -2))
    if not whole.px then whole.px, whole.py = pos(whole) end
    for _, p in ipairs({ "main/c_position_move/mode", LIST:sub(1, -2) }) do
        local e = at(h, p)
        if next(names(e)) then state(h, p, lines, "DEFAULT") end
    end
    local lx, ly = pos(whole)                       -- con mas filas el juego puede correr la lista: aca queda donde estaba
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
            if v.mix == i or v.carry == i then state(h, p .. "/c_slot", (here and "DECIDE_FOCUS" or "DECIDE_UNFOCUS") .. w, base)      -- lo que se agarro
            else state(h, p .. "/c_slot", base, "DEFAULT") end
            if at(h, p .. "/c_cursor") then
                local c = at(h, p .. "/c_cursor")
                local f = (here and "FOCUS" or "UNFOCUS") .. w
                if names(c)[f] and (here or c.s) then state(h, p .. "/c_cursor", f) elseif next(names(c)) and not names(c).UNFOCUS then state(h, p .. "/c_cursor", a, "DEFAULT") end
            end
            show(h, p .. "/c_item", q ~= nil)
            if q then icon(h, p .. "/c_item/icon_item", q.arm and 2 or 1, q.id) end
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
    local a, b = at(h, LIST .. "c_slot_item00"), at(h, LIST .. string.format("c_slot_item%02d", v.cursor))
    local p = "main/c_position_move/mode/c_pointer_move"
    if a and b then
        a.px, a.py = pos(a)
        b.px, b.py = pos(b)
        move(h, p, b.px - a.px, b.py - a.py)
        state(h, p, "FADE_IN", "DEFAULT")
    end
    local q = v.list[v.cursor]
    carried(h, v.carry and v.carried or nil, b and b.px - a.px or 0, b and b.py - a.py or 0)
    P.menu = false
    if v.menu and b then
        local x, y = lx + b.px + 82 + (q and q.wide and 112 or 0), ly + b.py + 22
        local sx, sy = h.p.x + h.p.k * x, h.p.y + h.p.k * y
        if sx > 20 and sx < 760 and sy > 0 and sy < 900 then P.menu = commands(h, v.menu, x, y)
        elseif not h.out then h.out = true say(string.format("slots: the menu would be outside the half, at %.0f,%.0f; drawn apart", sx, sy)) end
    end
    if not P.menu then h.menu = nil show(h, COMMAND, false) end
    return true
end
------------------------------------------------ el resto
local function vital(kind)                          -- FINE, CAUTION o DANGER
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
-- Como la del jugador 1: aparece de a poco, la flecha apretada se enciende sin tapar el dibujo, la que deja de estarlo se apaga,
-- y se va de a poco. El relleno de color es solo para cuando se asigna algo desde el inventario.
-- v: list[1..4] = lo asignado, here = la elegida, hit = recien apretada, set = asignando, done = recien asignada, label = cartel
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
        if q then icon(h, p .. "/icon_item", q.arm and 2 or 1, q.id) end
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
local function guide(help, keys)                    -- la ayuda en el medio y los botones a la derecha, con sus dibujos
    local h = P.use("guide")
    if not h then return end
    local base, btn = h.need:match("^(.*)/([^/]+)$")
    if not base then error("the help has nowhere to go: " .. h.need) end
    if h.fresh then
        again(h, base, "FADE_IN", "DEFAULT")
        local c, n = h.view, 0                      -- del mismo recurso, el resto no va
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
        while k and n < 200 do                      -- la franja de atras tampoco: en el inventario el juego no la muestra
            n = n + 1
            if not is(k, "via.gui.Text") then k:call("set_ForceInvisible", true) end
            k = node(k, NEXT)
        end
    end
    local e = at(h, h.need)
    if not e.px then e.px, e.py = pos(e) end
    move(h, h.need, e.px - 319, e.py)               -- de la derecha de la pantalla entera a la de su mitad
    write(h, h.need, keys)
    write(h, base .. "/m_guide", help or "")
    return true
end
local function ammo(mag, rest, full, bye)
    local h = P.use("ammo")
    if not h then return end
    if bye then state(h, "main", "FADE_OUT") else state(h, "main", "FADE_IN", "DEFAULT") end
    state(h, "main/c_type", "TYPE0")
    state(h, "main/c_type/c_type0", mag <= 0 and "EMPTY" or full and "FULL" or "DEFAULT", "DEFAULT")
    write(h, "main/c_type/c_type0/m_num0", tostring(mag))
    write(h, "main/c_type/c_type0/m_num1", tostring(rest))
    return true
end
local COMP = "main/c_item_icon/c_item_icon_comp"
local function card(v, x, y)                        -- x, y en la mitad; got: recien levantado, bye: se va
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
function P.commands() return P.menu == true and get("slots") ~= nil end      -- si el menu ya lo mostraron los casilleros
function P.vital(k) return safe("vital", vital, k) end
function P.caption(n, t) return safe("caption", caption, n, t) end
function P.quick(v) return safe("quick", quick, v) end
function P.guide(...) return safe("guide", guide, ...) end
function P.ammo(...) return safe("ammo", ammo, ...) end
function P.card(...) return safe("card", card, ...) end
