-- The item box, for player 2. It is the same one for both: what is found inside, and what is put in, is the very list the game shows to player 1
-- and keeps in the save. It does not stop the game, and nothing is copied: every order changes that list at once.
-- Here is which box is close, what there is in it and what can come out or go in: ammunition, healing items, what can be mixed, grenades and the
-- weapons both can use. What the story needs stays for player 1. How it looks is in coop.lua (chest) and pieces.lua.
function __box(C, H)
    local N, floor, max, min, abs, sqrt, sin, cos = "offline.", math.floor, math.max, math.min, math.abs, math.sqrt, math.sin, math.cos
    local try, single, obj, addr = H.try, H.single, H.obj, H.addr
    local bag, G, K, logs = C.bag, C.share, {}, 0
    C.box = K
    -- The game has two kinds of box. Both have this control, which keeps the list. A state machine opens most of them for player 1
    -- (fsmv2.SwitchItemToInventory); the others have a body that does it by itself.
    local STORE, ITSELF = N .. "gimmick.action.GimmickItemLockerControl", N .. "escape.gimmick.action.EsGimmickItemLocker"
    local COPY = "setData(offline.gamemastering.InventoryManager.ItemData)"
    local WEAPON = "setWeapon(offline.EquipmentDefine.WeaponType, offline.EquipmentDefine.WeaponParts, System.Int32, offline.gamemastering.Item.ID, offline.gamemastering.InventoryManager.ItemExData)"
    local REACH, SEE, AWAY, LID, SOON = 1.7, 4, 2.6, 0.85, 12       -- metres: to open it, to mark it, to leave it by walking away, up to its lid, and to get its list ready
    local X, UP, DOWN, LEFT, RIGHT, COLS = 32 | 131072, 1, 2, 4, 8, 4
    local GRID, ORDER, PUT, GET = "INVENTORY_ITEMGRID", "INVENTORY_ITEMCOMMAND", 15, 16       -- where the sounds are, and gui.EsInventorySlotBehavior.DecideType
    local STORY, SHOWN = 3, 2                       -- gamemastering.item.Type.Key, and what getItemDisposable says of what the game counts
    local list, at, calm = {}, -1000, 0             -- the boxes of the scene
    local function told(s) if logs < 120 then logs = logs + 1 log.info("[box] " .. s) end end
    local function items() return single("gamemastering.ItemManager") end

    ------------------------------------------------ what is inside
    local tops, rounds, counts = {}, {}, {}
    local function holds(ty, parts)                 -- how many rounds fit in a weapon, or grenades in one place; nothing if it never runs out
        local k = ty .. "+" .. parts
        if rounds[k] == nil then
            rounds[k] = false
            try("rounds of a weapon", function()
                local d = single("EquipmentManager"):call("get_WeaponBulletData")
                if d:call("getInfinity", ty, 0) ~= true then rounds[k] = d:call("getNumber", ty, parts) or 0 end
            end)
        end
        return rounds[k] or nil
    end
    local function top(q)                           -- how many go in one place
        if q.arm then return C.thrown[q.ty] and max(1, holds(q.ty, 0) or 1) or 1 end
        if not tops[q.id] then
            local n = items():call("getItemMultipleUseMax", q.id)
            tops[q.id] = type(n) == "number" and n > 0 and n or 1
        end
        return tops[q.id]
    end
    local function counted(id)                      -- the game shows no number on what there is only one of
        if counts[id] == nil then counts[id] = items():call("getItemDisposable", id) == SHOWN end
        return counts[id]
    end
    local function wide(q)
        local t = sdk.find_type_definition(N .. "gamemastering.InventoryManager")
        if q.arm then return t:get_method("isFatWeapon"):call(nil, q.ty, q.parts) == true end
        return t:get_method("isFatItem"):call(nil, q.id) == true
    end
    local function stock(e)                         -- the list itself: Carlos has another one in his part of the game
        return obj(e.c:get_field(e.c:call("Is2ndBox") == true and "StorageItems2nd" or "StorageItems"))
    end
    local function busy(e)                          -- player 1 is using it: the game works on a copy, which it puts back at the end
        if e.g then return e.g:call("get_Rno") ~= 0 end
        local m = single("gamemastering.GimmickEventManager")
        local f = m and obj(m:get_field("_BitCantCallInventory"))
        return f ~= nil and (f:get_field("Flag") or 0) & 1 ~= 0     -- CantCallInventory.FSM_ADDITEM, from beginning to end
    end
    local function here(e) return e.c:call("get_Valid") == true and e.go:call("get_Valid") == true end
    local function first(l, i)                      -- what there is in that place: weapon, item, how many
        local o = obj(l:call("get_Item", i))
        local d = o and obj(o:get_field("DefaultItem"))
        if not d then return o, -1, 0, 0 end
        return o, d:get_field("WeaponId") or -1, d:get_field("ItemId") or 0, d:get_field("Count") or 0, d
    end
    local function look(l, i)                       -- the same, ready to show; nothing if it is empty
        local o, ty, id, n, d = first(l, i)
        if not o or ty <= 0 and id <= 0 then return end
        local q
        if ty > 0 then
            q = { arm = true, ty = ty, id = ty, parts = d:get_field("WeaponParts") or 0, key = "a" .. ty, s = bag.arm_name(ty), hide = bag.blade(ty) or nil }
            local most = holds(ty, q.parts)
            q.n, q.full = most and n or bag.endless_sign(), most ~= nil and n >= most
        else
            q = { id = id, key = "o" .. id, s = bag.named(id), n = n, hide = not counted(id) or nil }
            q.full = n >= top(q)
        end
        q.i, q.real, q.wide = i, n, wide(q)
        q.story = ty <= 0 and items():call("getItemType", id) == STORY
        local s = q.story and C.T("%s has to take it out.", "Lo tiene que sacar %s."):format(G.one()) or G.why_not(q)
        q.why = s and s:format(G.two())
        return q
    end
    function K.read()                               -- on opening it, after each change and every half a second
        local b = bag.box
        if not b then return end
        local l, out = stock(b.e), {}
        for i = 0, (l and l:call("get_Count") or 0) - 1 do out[#out + 1] = look(l, i) end
        b.list, b.t = out, C.n
        if b.at then b.at = #out > 0 and min(b.at, #out) or nil end
    end
    local function amount(l, q)                     -- how many of that there are, in the whole box
        local s = 0
        for i = 0, l:call("get_Count") - 1 do
            local _, ty, id, n = first(l, i)
            if q.arm and ty == q.ty then s = s + (C.thrown[ty] and n or 1) elseif not q.arm and ty <= 0 and id == q.id then s = s + n end
        end
        return s
    end

    ------------------------------------------------ out and in
    local function no() C.chime(ORDER, "ERROR") K.read() return false end
    local function erase(l, i)                      -- what comes after moves up, as the game leaves it
        local a = obj(l:call("get_Item", i))
        for k = i + 1, l:call("get_Count") - 1 do
            local b, ty, id = first(l, k)
            if not b or ty <= 0 and id <= 0 then break end
            a:call(COPY, b)
            a = b
        end
        a:call("setBlank")
    end
    local function take(e, q, n)                    -- to player 2, once it is no longer in the box
        local l = stock(e)
        local o, ty, id, had = first(l, q.i)
        if busy(e) or had ~= q.real or (q.arm and ty or id) ~= q.id then return no() end
        local was, some = amount(l, q), not q.arm or C.thrown[q.ty]
        n = some and max(1, min(n, had)) or 1
        if some and n < had then o:call("set_Count", had - n) else erase(l, q.i) end
        if amount(l, q) ~= was - n then told(string.format("%s does not leave the box: there were %d, there are %d", q.key, was, amount(l, q))) return no() end
        if not q.arm then bag.gain(q.id, n) elseif some then bag.stack(q.ty, n) else G.gets(q.ty, had, q.parts) end
        C.chime(ORDER, "DECIDE", GET, q)
        told(string.format("player 2 takes out %s x%d of %d, %s", q.s, n, had, q.key))
        K.read()
        return true
    end
    local function stow(l, q, n)                    -- first where there is some of the same, and then in free places; how many went in
        local left, most, parts = n, top(q), q.arm and bag.parts[q.ty] or 0
        local count = l:call("get_Count")
        if not q.arm or C.thrown[q.ty] then
            for i = 0, count - 1 do
                if left <= 0 then break end
                local o, ty, id, had = first(l, i)
                if (q.arm and ty == q.ty or not q.arm and ty <= 0 and id == q.id) and had < most then
                    local k = min(left, most - had)
                    o:call("set_Count", had + k)
                    left = left - k
                end
            end
        end
        for i = 0, count - 1 do
            if left <= 0 then break end
            local o, ty, id = first(l, i)
            if o and ty <= 0 and id <= 0 then
                local k = min(left, most)
                if not q.arm then o:call("setItem(offline.gamemastering.Item.ID, System.Int32)", q.id, k)
                elseif C.thrown[q.ty] then o:call(WEAPON, q.ty, 0, k, 0, nil)
                else o:call(WEAPON, q.ty, parts, floor(bag.mag[q.ty] or 0), bag.kinds_of(q.ty)[1] or 0, nil) end
                left = left - k
            end
        end
        return n - left
    end
    local function put(e, q, n)                     -- from player 2, once it is in the box
        local l = stock(e)
        if not l or busy(e) then return no() end
        local was = amount(l, q)
        n = stow(l, q, n)
        if n <= 0 then
            C.note = { s = C.T("THE ITEM BOX IS FULL", "EL BAÚL ESTÁ LLENO"), t = C.n + 90 }
            return no()
        end
        if amount(l, q) ~= was + n then told(string.format("%s does not go in: there were %d, there are %d", q.key, was, amount(l, q))) return no() end
        if not q.arm then G.spends(q, n) elseif C.thrown[q.ty] then bag.stack(q.ty, -n) else G.loses(q.ty) end
        C.chime(ORDER, "DECIDE", PUT, q)
        told(string.format("player 2 puts in %s x%d, %s", q.s, n, q.key))
        K.read()
        return true
    end
    function K.why(q)                               -- why that stays where it is; nothing if it can go
        local b = bag.box
        if b.at then return q.why end
        if not q.arm then return end
        local one = G.one()
        if not G.fits(C.p1:call("get_SurvivorType"), q.ty) then
            if bag.blade(q.ty) then return C.T("%s already has a knife.", "%s ya tiene un cuchillo."):format(one) end
            return C.T("%s cannot use this weapon.", "%s no puede usar esta arma."):format(one)
        end
        if C.thrown[q.ty] then return end           -- there can always be more of these
        if single("gamemastering.InventoryManager"):call("hasWeapon", q.ty) == true then return C.T("%s already has one.", "%s ya tiene una."):format(one) end
        for _, k in ipairs(b.list) do if k.arm and k.ty == q.ty then return C.T("There is one in the item box already.", "Ya hay una en el baúl.") end end
        if #H.gun().list < 2 then return C.T("%s needs at least one weapon.", "%s se tiene que quedar con un arma."):format(G.two()) end
    end
    function K.many(q)                              -- how many at most, and how many to begin with; nothing if it is a single thing
        local out = bag.box.at ~= nil
        local n = out and q.real or q.n
        if q.arm and not C.thrown[q.ty] or type(n) ~= "number" or n < 2 then return end
        return n, out and n or min(n, top(q))
    end
    function K.over(q, n)                           -- the order of the menu; true if it is done or on its way
        local b = bag.box
        if not b or K.why(q) then return no() end
        if b.at then return take(b.e, q, n) elseif not q.arm then return put(b.e, q, n) end
        if G.wait or C.loading then return no() end
        return G.free(q, n, function(q, n) return put(b.e, q, n) end)
    end

    ------------------------------------------------ the cursor
    function K.move(down, grid)                     -- the D-pad: along the list, and past the edge of the slots to it and back. grid: what moves around the slots
        local b, n = bag.box, #bag.box.list
        if b.at then
            if down & (UP | DOWN) ~= 0 then
                local to = b.at + (down & UP ~= 0 and -1 or 1)
                if to < 1 or to > n then
                    if (bag.held or 0) > 0 then return end      -- at the ends it goes round only with a new press
                    to = to < 1 and n or 1
                end
                if to ~= b.at then b.at = to C.chime(GRID, "CURSOR_UD") end
            else
                b.was, b.at = b.at, nil
                bag.cur = bag.cur // COLS * COLS + (down & LEFT ~= 0 and COLS - 1 or 0)
                if bag.grid[bag.cur] == "covered" then bag.cur = bag.cur - 1 end
                C.chime(GRID, "CURSOR_LR")
            end
            return
        end
        local q, c = bag.grid[bag.cur], bag.cur % COLS
        local edge = c + (type(q) == "table" and q.wide and 1 or 0)
        if n > 0 and (down & RIGHT ~= 0 and edge == COLS - 1 or down & LEFT ~= 0 and c == 0) then
            b.at = max(1, min(b.was or 1, n))
            C.chime(GRID, "CURSOR_LR")
        else grid(down) end
    end

    ------------------------------------------------ which one, opening it and closing it
    local met, lone, info = {}, {}, nil             -- the ones already seen, by their control; those without a body, and for how many searches
    local function lids(e)                          -- how its lid moves: a state of its body or a motion, by their names; and all of that for the log
        local fsm, m, names = H.comp(e.go, "via.motion.MotionFsm2"), H.comp(e.go, "via.motion.Motion"), {}
        for _, w in ipairs({ "Open", "Close" }) do
            for _, k in ipairs({ w, w:upper(), w:lower() }) do
                if fsm and not e[w] and fsm:call("hasNode(System.String)", k) == true then e[w] = { state = k } names[#names + 1] = "state " .. k end
            end
        end
        for i = 0, min(4, m and m:call("getActiveMotionBankCount") or 0) - 1 do
            local bank = obj(m:call("getActiveMotionBank", i))
            local id = bank and bank:call("get_BankID")
            for j = 0, id and min(12, m:call("getMotionCount(System.UInt32)", id) or 0) - 1 or -1 do
                info = info or sdk.create_instance("via.motion.MotionInfo"):add_ref()
                if m:call("getMotionInfoByIndex(System.UInt32, System.UInt32, via.motion.MotionInfo)", id, j, info) == true then
                    local s = tostring(info:call("get_MotionName"))
                    names[#names + 1] = s
                    for _, w in ipairs({ "Open", "Close" }) do
                        if not e[w] and s:lower():find(w:lower(), 1, true) then e[w] = { m = m:add_ref(), bank = id, id = info:call("get_MotionID") } end
                    end
                end
            end
        end
        return names
    end
    local function meet(e, go)                      -- a box, or one whose body has just arrived: where it is and what it is like
        e.go, e.at, e.Open, e.Close = go:add_ref(), addr(go), nil, nil
        local body, own = e.c:call("get_MyGimmickBody"), e.c:call("get_GameObject")
        e.g = H.comp(go, ITSELF) or H.comp(own, ITSELF)
        e.g = e.g and e.g:add_ref()
        local p, q = go:call("get_Transform"):call("get_Position"), body and body:call("getCommonCenterPos")
        e.x, e.y, e.z = p.x, p.y, p.z
        if q and (q.x - p.x) ^ 2 + (q.z - p.z) ^ 2 < 4 then     -- the middle of what is seen of it
            e.x, e.z = q.x, q.z
            if q.y - p.y < 0.15 then e.y = q.y - 0.45 end       -- its place is not on the floor
        else q = nil end
        local names, list = body and try("the lid of the item box", lids, e) or {}, stock(e)
        told(string.format("a box: %s, body %s, %s, at %.2f %.2f %.2f, seen at %s, %s things%s, lid: %s", tostring(own:call("get_Name")), tostring(go:call("get_Name")),
            e.g and "opens by itself" or "opened by a state machine", p.x, p.y, p.z, q and string.format("%.2f %.2f %.2f", q.x, q.y, q.z) or "the same place", list and list:call("get_Count") or "no",
            e.c:call("Is2ndBox") == true and " in the second list" or "", #names > 0 and table.concat(names, " ", 1, min(#names, 16)) or "does not move"))
    end
    local function find()
        local sc = H.native("get_CurrentScene")
        local all, out, now, bare = sc and sc:call("findComponents(System.Type)", sdk.typeof(STORE)), {}, {}, {}
        for _, c in ipairs(all and all:get_elements() or {}) do
            local own = c:call("get_Valid") == true and c:call("get_GameObject")
            local go = own and c:call("get_MyGimmickBodyObject")
            if go and go:call("get_Valid") ~= true then go = nil end
            if own and not go and H.comp(own, "via.render.Mesh") then go = own end
            local id = addr(c)
            if own and not go then                  -- without a body there is nothing to open yet; if it never comes, where the control is
                bare[id] = (lone[id] or 0) + 1
                if bare[id] == 1 then told("a box without a body for now: " .. tostring(own:call("get_Name"))) end
                if bare[id] > 3 then go = own end
            end
            if go then
                local e = met[id] or { c = c:add_ref(), id = id }
                if e.at ~= addr(go) then try("the item box", meet, e, go) end
                now[id] = e
                if e.x then out[#out + 1] = e end
            end
        end
        if #out ~= #list then told("item boxes in the scene: " .. #out) end
        list, met, lone = out, now, bare
    end
    local function lid(e, open)                     -- it moves and sounds as when player 1 uses it
        local w = open and "Open" or "Close"
        try("the lid of the item box", function()
            if e.g then
                e.g:call("playMotion(System.String)", w)
                e.g:call("callSe(via.GameObject, System.String, System.String, System.Boolean)", e.go, "SE_Trigger", w:upper(), false)
            elseif e.Open and e.Close then          -- one that could not be closed again stays as it is
                local k = e[w]
                if k.state then e.c:call("get_MyGimmickBody"):call("playMotion(System.String)", k.state)
                else obj(k.m:call("getLayer", 0)):call("changeMotion(System.UInt32, System.UInt32, System.Single)", k.bank, k.id, 0.0) end
            end
        end)
    end
    local function saved()                          -- the list the game keeps in the save
        local d = single("gamemastering.ItemLockerManager")
        d = d and obj(d:get_field("gameSaveData"))
        d = d and obj(d:get_field("SaveData"))
        return d and obj(d:call("get_Items"))
    end
    local function open(e, r)
        local l = stock(e)
        if not l then calm = C.n + 60 return told("the item box has no list yet") end
        calm = C.n + 30
        bag.box = { e = e, list = {}, top = 0, t = C.n }
        K.read()
        local b = bag.box
        b.at = #b.list > 0 and 1 or nil
        lid(e, true)
        C.bag_open()
        told(string.format("player 2 opens it at %.2f m: %d things, room for %d, %s", r, #b.list, l:call("get_Count"), addr(saved()) == addr(l) and "the list of the save" or "a list of its own"))
    end
    function K.shut()                               -- the inventory has just been closed (coop.lua)
        local b = bag.box
        bag.box, calm = nil, C.n + 20
        if b and here(b.e) and not busy(b.e) then lid(b.e, false) end
    end
    local seen, why = {}, 0
    local function watch(e)                         -- for the log: from where player 1 opens it
        local on = busy(e)
        local p = on and not seen[e.id] and logs < 100 and C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position")
        if p and (p.x - e.x) ^ 2 + (p.z - e.z) ^ 2 < 9 then     -- a state machine marks all of them at once
            local z = e.go:call("get_Transform"):call("get_AxisZ")
            local dx, dz = p.x - e.x, p.z - e.z
            told(string.format("player 1 opens it from %.2f in front, %.2f to its side and %.2f up", dx * z.x + dz * z.z, dx * z.z - dz * z.x, p.y - e.y))
        end
        seen[e.id] = on or nil
    end
    function K.step()                               -- every frame
        local b = bag.box
        C.chest = nil
        if not C.p1 or not C.p2 or not C.tr2 or C.menu then if b then C.bag_close() end return end
        if C.n - at >= 60 then at = C.n find() end
        if C.n % 5 == 0 then for _, e in ipairs(list) do if here(e) then watch(e) end end end
        local p = C.tr2:call("get_Position")
        if __pieces and __pieces.box_make then
            for _, e in ipairs(list) do if (e.x - p.x) ^ 2 + (e.z - p.z) ^ 2 < SOON * SOON then __pieces.box_make() break end end
        end
        if b then
            local e = b.e
            if not here(e) or busy(e) or (e.x - p.x) ^ 2 + (e.z - p.z) ^ 2 > AWAY * AWAY then return C.bag_close() end
            if C.n - b.t >= 30 then K.read() end
            return
        end
        if bag.open or C.down or C.hold or C.gate or not H.gun().list or C.p2:call("get_IsJack") == true then return end
        local yaw = C.yaw or 0
        local fx, fz, best, far = sin(yaw), cos(yaw), nil, SEE
        for _, e in ipairs(list) do
            local dx, dy, dz = e.x - p.x, e.y - p.y, e.z - p.z
            local r = sqrt(dx * dx + dz * dz)
            if r < far and abs(dy) < 1.2 and here(e) and e.go:call("get_Draw") == true and not busy(e) then
                if C.n - (e.t or -99) >= 10 then    -- nothing in between, from the chest to its lid; the box itself may get in the way at the end
                    local h = dy + LID - 1.3
                    local l = sqrt(r * r + h * h)
                    e.t, e.free = C.n, l < 0.8 or H.free(p.x, p.y + 1.3, p.z, dx, h, dz) * l > l - 0.8
                end
                if e.free then best, far = e, r end
            end
        end
        local x = (C.tap or 0) & X ~= 0
        if best then
            local front = far < 0.01 and 1 or ((best.x - p.x) * fx + (best.z - p.z) * fz) / far      -- 1 if they face it
            local close = far < REACH and (far < 0.6 or front > 0.2)
            -- C.near is an item that goes first: C.items has compared it with where the box was on the frame before.
            C.chest = { x = best.x, y = best.y + LID, z = best.z, close = close, front = front, near = close and not C.near }
            if x and C.chest.near and C.n >= calm then C.chest = nil return open(best, far) end
        end
        for _, e in ipairs(x and why < 12 and C.n >= calm and list or {}) do        -- for the log: why it does not open
            local r = sqrt((e.x - p.x) ^ 2 + (e.z - p.z) ^ 2)
            if r < 2.5 and here(e) then
                why = why + 1
                told(string.format("X at %.2f m from the box, %.2f above it: in sight %s, in use %s, drawn %s, an item first %s", r, p.y - e.y, tostring(e.free), tostring(busy(e)), tostring(e.go:call("get_Draw")), tostring(C.near ~= nil)))
            end
        end
    end
end
