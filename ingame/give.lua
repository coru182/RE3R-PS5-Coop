-- Handing things over: "Give to Carlos" in player 1's inventory and "Give to Jill" in player 2's. Ammunition, healing items,
-- what can be mixed, weapons and grenades; never what the story needs. It does not matter how far apart they are.
-- In player 1's it is one more order in the game's own menu: the one that puts things in the item box, which the game itself
-- draws with its picture and the "< 30 >" to choose how many, here with other words and another destination.
function __give(C, H)
    local N, floor, max, min = "offline.", math.floor, math.max, math.min
    local try, single, addr, obj = H.try, H.single, H.addr, H.obj
    local bag, G, logs = C.bag, {}, 0
    C.share = G
    local ORDER, CROSS, PUT, GET = "INVENTORY_ITEMCOMMAND", "SHORTCUT", 15, 10      -- where the sounds are, and gui.EsInventorySlotBehavior.DecideType
    local SLOT, BLANK, HALF = "getSlot(System.Int32)", 0, 3                         -- inventory.SlotType: free, and the second half of something big
    local STOCK = N .. "gamemastering.InventoryManager.StockItem"
    local function told(s) if logs < 80 then logs = logs + 1 log.info("[give] " .. s) end end
    local function name(ty, other) return H.names[ty] or other end
    local function one() return name(C.p1 and C.p1:call("get_SurvivorType"), C.T("player 1", "el jugador 1")) end
    local function two() return name(C.type2, C.T("player 2", "el jugador 2")) end
    local function manager() return single("gamemastering.InventoryManager") end
    local function here() return C.p1 ~= nil and C.p2 ~= nil and C.tr2 ~= nil and C.joined == true and not C.leaving end
    local function fits(who, ty)                    -- that character has where to hold that weapon, and motions for it
        for _, a in ipairs(H.arsenal(who)) do if a.w == ty then return a.r < 10 end end
        return false
    end
    local function has(ty, test)                    -- with a test: any that passes it
        for _, a in ipairs(H.gun().list or {}) do if a.w == ty or test and test(a.w) then return true end end
        return false
    end

    ------------------------------------------------ what player 2 has: also for the item box (box.lua)
    function G.gets(ty, rounds, parts)              -- a weapon is theirs from now on
        bag.gone[ty], bag.parts[ty], bag.gifts[ty] = nil, parts ~= 0 and parts or nil, true
        bag.size[ty], bag.mag[ty] = nil, nil
        bag.meet(ty)
        bag.mag[ty] = max(0, min(bag.size[ty], rounds))
        bag.rearm()
    end
    function G.loses(ty, who)                       -- and no longer; what was player 1's to begin with is simply back. who: where it is, if not with player 1
        bag.gifts[ty] = nil
        if who or not C.must(ty) then bag.gone[ty] = who or C.p1:call("get_SurvivorType") end
        bag.parts[ty], bag.mag[ty], bag.size[ty] = nil, nil, nil
        bag.rearm()
    end
    function G.last(ty)                             -- what they cannot part with: the only weapon left, without counting what runs out when it is thrown
        for _, a in ipairs(H.gun().list or {}) do if a.w ~= ty and not C.thrown[a.w] then return false end end
        return true
    end
    function G.spends(q, n)                         -- n of something that is not a weapon
        if q.heal then for i, h in ipairs(bag.heal) do if h.id == q.id then table.remove(bag.heal, i) break end end
        else
            bag.left[q.id] = max(0, (bag.left[q.id] or 0) - n)
            if bag.saved and bag.saved[q.id] then bag.saved[q.id] = max(0, bag.saved[q.id] - n) end
        end
        if q.heal or q.stuff then bag.vacate(q) end
    end
    function G.free(q, n, go)                       -- go(q, n), once that weapon is not in their hands; false if it cannot be
        local gun = H.gun()
        if G.wait or C.loading then return false end
        if gun.ty ~= q.ty or C.thrown[q.ty] and n < (bag.mag[q.ty] or 0) then return go(q, n) end
        for i, a in ipairs(gun.list) do             -- they take another one first
            if a.w ~= q.ty then
                G.wait = { q = q, t = C.n, n = n, go = go }
                C.pick(i)
                return true
            end
        end
        return false
    end

    ------------------------------------------------ to player 2
    -- What is given with player 1's inventory open shows on the screen of player 2 once it is closed.
    local seen = {}
    function G.notice()                             -- the next one to show, over player 2
        local e = here() and table.remove(seen, 1)
        if not e then return end
        local p = C.tr2:call("get_Position")
        e.x, e.y, e.z = p.x, p.y + 1.2, p.z
        C.chime(CROSS, "DECIDE", GET, e)
        return { e = e, t = C.n }
    end
    local function show(q, n) if #seen < 6 then seen[#seen + 1] = { arm = q.arm, ty = q.ty, id = q.id, n = n } end end
    local function why_not(q)                       -- why player 2 cannot get it; nothing if they can
        if not q.arm then return end
        local usable = fits(C.type2, q.ty)
        if not usable and bag.blade(q.ty) and has(nil, bag.blade) then return C.T("%s already has a knife.", "%s ya tiene un cuchillo.") end      -- each has their own
        if not usable then return C.T("%s cannot use this weapon.", "%s no puede usar esta arma.") end
        if has(q.ty) and not C.thrown[q.ty] then return C.T("%s already has one.", "%s ya tiene una.") end
    end
    local function take(q, i, n)                    -- out of slot i of player 1's inventory; true if it went
        local im, inv = manager(), C.p1:call("get_Inventory")
        local slot = inv and inv:call(SLOT, i)
        if slot and slot:call("get_Type") == HALF then i = i - 1 slot = inv:call(SLOT, i) end
        if not slot or addr(im:call("get_CurrentInventory")) ~= addr(inv) then return false end
        if q.arm then
            if slot:call("get_WeaponType") ~= q.ty then return false end
            local rounds, parts, bomb = slot:call("get_Number"), slot:call("get_WeaponParts"), C.thrown[q.ty]
            q.some = bomb and n < rounds            -- some of the grenades: the rest stay in their place, and in the hand if they were there
            if q.some then im:call("reduceStock", i, n)
            else
                im:call("putShortcutWeapon", i)
                im:call("unequipWeapon", i)
                im:call("removeStock", i)
                if slot:call("get_WeaponType") == q.ty then return false end
            end
            if bomb then
                n = rounds - (q.some and slot:call("get_Number") or 0)
                if n <= 0 then return false end
                bag.stack(q.ty, n)
                show(q, n)
                told(string.format("player 1 gives %d of %d of weapon %d, player 2 has %d now", n, rounds, q.ty, bag.mag[q.ty]))
                return true
            end
            G.gets(q.ty, rounds, parts)
            show(q, 1)
            told(string.format("player 1 gives weapon %d with %d rounds, parts %d", q.ty, rounds, parts))
            return true
        end
        if slot:call("get_ItemID") ~= q.id then return false end
        local had = slot:call("get_Number")
        if n >= had then im:call("removeStock", i) else im:call("reduceStock", i, n) end
        local left = slot:call("get_ItemID") == q.id and slot:call("get_Number") or 0
        n = had - left
        if n <= 0 then return false end
        bag.gain(q.id, n)
        show(q, n)
        told(string.format("player 1 gives item %d x%d of %d", q.id, n, had))
        return true
    end

    ------------------------------------------------ to player 1
    local function no(s, who)
        C.note = { s = s:format((who or one()):upper()), t = C.n + 90 }
        C.chime(ORDER, "ERROR")
        return false
    end
    local function chest() local p = C.p1:call("get_GameObject"):call("get_Transform"):call("get_Position") return Vector3f.new(p.x, p.y + 1.2, p.z) end
    local function place(ty, parts)                 -- where a weapon fits in their inventory
        local inv = C.p1:call("get_Inventory")
        local wide = sdk.find_type_definition(N .. "gamemastering.InventoryManager"):get_method("isFatWeapon"):call(nil, ty, parts) == true
        for i = 0, (inv:call("get_CurrentSlotSize") or 0) - 1 do
            if wide then if inv:call("isBlankAsBase", i) == true then return i end
            elseif inv:call(SLOT, i):call("get_Type") == BLANK then return i end
        end
    end
    local function refused(q)                       -- a weapon player 1 cannot get
        if not fits(C.p1:call("get_SurvivorType"), q.ty) then
            if bag.blade(q.ty) then return no(C.T("%s HAS A KNIFE OF THEIR OWN", "%s YA TIENE SU CUCHILLO")) end
            return no(C.T("%s CANNOT USE THAT WEAPON", "%s NO PUEDE USAR ESA ARMA"))
        end
        if C.thrown[q.ty] then return true end      -- they can always have more of these
        if manager():call("hasWeapon", q.ty) == true then return no(C.T("%s ALREADY HAS ONE", "%s YA TIENE UNA")) end
        if G.last(q.ty) then return no(C.T("%s NEEDS AT LEAST ONE WEAPON", "%s SE TIENE QUE QUEDAR CON UN ARMA"), two()) end
        if not place(q.ty, bag.parts[q.ty] or 0) then return no(C.T("%s HAS NO ROOM", "%s NO TIENE LUGAR")) end
        return true
    end
    local function put(i, ty, parts, rounds, id)    -- a weapon in that place of their inventory; true if the game took it
        local more = sdk.create_instance(N .. "gamemastering.InventoryManager.ItemExData"):add_ref()
        more:call(".ctor()")
        local st = sdk.create_instance(STOCK):add_ref()
        st:call(".ctor(offline.EquipmentDefine.WeaponType, offline.EquipmentDefine.WeaponParts, System.Int32, offline.gamemastering.Item.ID, offline.gamemastering.InventoryManager.ItemExData)", ty, parts, rounds, id, more)
        manager():call("setStock", i, st)
        if C.p1:call("get_Inventory"):call(SLOT, i):call("get_WeaponType") == ty then return true end
        told("the game did not take weapon " .. ty)
        return false
    end
    local function given(q, n, parts)               -- it went: how it sounds and what each of them sees
        C.chime(ORDER, "DECIDE", PUT, q)
        C.note = { s = C.T("GIVEN TO %s", "SE LO DISTE A %s"):format(one():upper()), t = C.n + 90 }
        try("notice for player 1", function() single("gui.GUIMaster"):call("drawGetItemInfo(offline.EquipmentDefine.WeaponType, System.Int32, via.vec3, offline.EquipmentDefine.WeaponParts)", q.ty, n, chest(), parts) end)
        return true
    end
    local function toss(q, n)                       -- grenades: first to the places where they have some, and then to free ones
        local inv, ty, left = C.p1:call("get_Inventory"), q.ty, n
        local top = bag.size[ty]
        for i = 0, (inv:call("get_CurrentSlotSize") or 0) - 1 do
            local o = inv:call(SLOT, i)
            if left > 0 and o:call("get_WeaponType") == ty then
                local was = o:call("get_Number")
                if was < top then o:call("add", min(left, top - was)) left = left - max(0, o:call("get_Number") - was) end
            end
        end
        while left > 0 do
            local i, k = place(ty, 0), min(left, top)
            if not i or not put(i, ty, 0, k, 0) then break end
            left = left - k
        end
        n = n - left
        if n <= 0 then return no(C.T("%s HAS NO ROOM", "%s NO TIENE LUGAR")) end
        bag.stack(ty, -n)
        told(string.format("player 2 gives %d of weapon %d, %d left", n, ty, bag.mag[ty]))
        return given(q, n, 0)
    end
    local function hand(q, n)                       -- a weapon, which is no longer in player 2's hands; n: how many, if they are grenades
        local ty = q.ty
        if refused(q) ~= true then return false end
        if C.thrown[ty] then return toss(q, n) end
        local parts, rounds, id = bag.parts[ty] or 0, floor(bag.mag[ty] or 0), bag.kinds_of(ty)[1] or 0
        local i = place(ty, parts)
        if not put(i, ty, parts, rounds, id) then return no(C.T("%s CANNOT TAKE IT NOW", "%s NO LO PUEDE AGARRAR AHORA")) end
        G.loses(ty)
        told(string.format("player 2 gives weapon %d with %d rounds, slot %d", ty, rounds, i))
        return given(q, 1, parts)
    end
    local function pour(id, n)                      -- into player 1's inventory: the slots that have some and then free ones; how many went in
        local im, left = manager(), n
        for _ = 1, 40 do
            local was = im:call("getItemCount", id)
            im:call("addItemCount", id, left)
            local got = im:call("getItemCount", id) - was
            left = left - max(0, got)
            if got <= 0 or left <= 0 then break end
        end
        return n - max(0, left)
    end
    function G.row(q)                               -- the order for the menu of player 2: text, what it does, help, picture, and how many at most
        if not here() then return end
        local bomb = q.arm and C.thrown[q.ty]
        local who, most = one(), (q.ammo or bomb) and q.n > 1 and q.n or nil
        return { C.T("Give to %s", "Dar a %s"):format(who), "share", C.T("Hand it over to %s.", "Pasárselo a %s."):format(who), pic = 9, most = most,
            num = most and min(most, bomb and bag.size[q.ty] or C.R and C.R.most(q.id) or 60) or nil }
    end
    function G.over(q, n)                           -- player 2 gives; true if it went
        if not here() then return end
        if addr(manager():call("get_CurrentInventory")) ~= addr(C.p1:call("get_Inventory")) then return no(C.T("%s CANNOT TAKE IT NOW", "%s NO LO PUEDE AGARRAR AHORA")) end
        if q.arm then
            if G.wait or C.loading then C.chime(ORDER, "ERROR") return false end
            if refused(q) ~= true then return false end
            return G.free(q, n, hand)
        end
        n = pour(q.id, n)
        if n <= 0 then return no(C.T("%s HAS NO ROOM", "%s NO TIENE LUGAR")) end
        G.spends(q, n)
        C.chime(ORDER, "DECIDE", PUT, q)
        C.note = { s = C.T("GIVEN TO %s", "SE LO DISTE A %s"):format(one():upper()), t = C.n + 90 }
        try("notice for player 1", function() single("gui.GUIMaster"):call("drawGetItemInfo(offline.gamemastering.Item.ID, System.Int32, via.vec3)", q.id, n, chest()) end)
        told(string.format("player 2 gives item %d x%d", q.id, n))
        return true
    end

    ------------------------------------------------ nothing gets lost
    -- A weapon player 1 no longer has, neither on them nor in the item box, goes back to player 2 the next time they arrive: it
    -- was thrown away, or a saved game from before was loaded.
    local function boxed(ty)
        local d = single("gamemastering.ItemLockerManager")
        d = d and obj(d:get_field("gameSaveData"))
        d = d and obj(d:get_field("SaveData"))
        local yes = false
        for _, k in ipairs(d and { "get_Items", "get_Items_2nd" } or {}) do
            local l = obj(d:call(k))
            for i = 0, (l and l:call("get_Count") or 0) - 1 do
                local e = obj(l:call("get_Item", i))
                e = e and obj(e:get_field("DefaultItem"))
                yes = yes or e ~= nil and e:get_field("WeaponId") == ty
            end
        end
        return yes
    end
    local function recall()
        local who, back, stay = C.p1:call("get_SurvivorType"), {}, {}
        for ty, had in pairs(bag.gone) do
            local on = had == who and manager():call("hasWeapon", ty) == true
            if G.shelved and had == G.SHELF then    -- on their side of the item box (box.lua)
                if G.shelved(ty) then stay[#stay + 1] = ty .. " (their side of the item box)" else back[#back + 1] = ty end
            elseif had ~= who then stay[#stay + 1] = ty .. " (the other character)" elseif on or boxed(ty) then stay[#stay + 1] = ty .. (on and " (on them)" or " (item box)") else back[#back + 1] = ty end
        end
        table.sort(stay)
        if #stay > 0 then told("weapons of player 2 that player 1 has: " .. table.concat(stay, ", ")) end
        for _, ty in ipairs(back) do bag.gone[ty] = nil end
        if #back > 0 then bag.rearm() told("player 1 no longer has them, they go back to player 2: " .. table.concat(back, " ")) end
    end
    function G.step()                               -- every frame
        if not here() then G.wait, G.me = nil, nil return end
        local gun, w = H.gun(), G.wait
        if gun.list and G.me ~= addr(C.p2) then G.me = addr(C.p2) recall() end
        if not w then return end
        if C.menu then w.t = w.t + 1 return end
        if C.down or C.n - w.t > 300 then G.wait = nil told("weapon " .. w.q.ty .. " stays: it did not leave the hand") return end
        if gun.ty == w.q.ty or not gun.ok or gun.swap or C.loading then w.calm = 0 return end
        w.calm = (w.calm or 0) + 1                  -- the change has an animation, and it needs both weapons
        if w.calm < 20 then return end
        G.wait = nil
        w.go(w.q, w.n)
    end
    G.one, G.two, G.fits, G.why_not = one, two, fits, why_not

    ------------------------------------------------ player 1's inventory
    local T = sdk.find_type_definition(N .. "gui.EsInventorySlotBehavior")
    local BOX, KEY = 11, 3                          -- CommandType.ItemBoxIn, and gamemastering.item.Type.Key: what the story needs
    local FIRST, LAST = 23, 25                      -- GuideType of that order: without an amount, and with it
    local LOOK, MANY = 9, 21                        -- GeneralGuideBehavior.ButtonType: confirm and cancel, and those with left and right
    local menu                                      -- the order in the menu that is open now
    local function plain(b) return b:call("get_SelectMode") == 0 and b:call("get_OpenMode") == 0 end
    local function read(st)                         -- what is in that slot, if it can be given
        local d = st and obj(st:get_field("DefaultItem"))
        if not d then return end
        local ty, id, n = d:get_field("WeaponId") or -1, d:get_field("ItemId") or 0, d:get_field("Count") or 0
        if ty > 0 then return { arm = true, ty = ty, id = ty, n = n } end
        if id > 0 and single("gamemastering.ItemManager"):call("getItemType", id) ~= KEY then return { id = id, n = max(1, n) } end
    end
    local function offer(b, st)                     -- the game is writing the list, just before Discard
        if not here() or not plain(b) then return end
        local q = read(st)
        if not q then return end
        q.why = why_not(q)
        q.ok = q.why == nil
        obj(b:get_field("DispCommand")):call("addData", BOX, q.ok)
        q.b, q.me = b:add_ref(), addr(b)
        menu = q
    end
    local function dress(q)                         -- the menu is ready: our words, and how many can be given
        local b, P = q.b, __pieces
        local types, list = obj(obj(b:get_field("DispCommand")):call("get_Type")), obj(b:get_field("CommandList"))
        for i = 0, types:call("get_Count") - 1 do if types:call("get_Item", i) == BOX then q.at = i end end
        local row = q.at and list and P.find(list, string.format("si_command%02d", q.at))
        if not row then menu = nil return told("the menu of player 1 does not have the row") end
        q.list = list:add_ref()
        local s, box = P.find(row, "m_command"), P.find(row, "c_selector")
        if s then s:call("set_Message", C.T("Give to %s", "Dar a %s"):format(two())) end
        local many = (not q.arm or C.thrown[q.ty]) and q.n > 1
        local m, l, r = box and P.find(box, "m_num"), box and P.find(box, "arrow_l"), box and P.find(box, "arrow_r")
        q.many = many and m ~= nil
        if box then box:call("set_Visible", q.many) end
        b:set_field("NumSelectMax", q.many and q.n or 0)
        b:set_field("NumSelect", q.many and q.n or 0)
        b:set_field("NumSelectText", q.many and m or nil)
        if not q.many then return end
        m:call("set_Message", tostring(q.n))
        if l then l:call("set_Visible", true) b:set_field("NumSelectLPanel", l) end
        if r then r:call("set_Visible", false) b:set_field("NumSelectRPanel", r) end
    end
    local function close(q)                         -- the same steps as the game after using something
        local b = q.b
        local i = b:get_field("SelectSlotNo")
        b:call("setSlotItem", false)
        C.chime(ORDER, "DECIDE", PUT, q)
        b:call("setDecideItemCursor", i, false)
        if q.arm and not q.some then b:call("setSelectItemCursor", i, -1, true) end
        b:call("setItemCaption", b:call("getStock", i, false))
        b:call("set_IsUpdateGuide", true)
        b:call("wipeCommand")
        local up = obj(b:call("get_InventoryParent"))
        if up then up:call("set_IsInvalidCancelTrigger", false) end
    end
    local function this(args) return obj(sdk.to_managed_object(args[2])) end
    sdk.hook(T:get_method("displayCommand"), function() menu = nil end, function(ret)
        if menu then try("give, the order", dress, menu) end
        return ret
    end)
    sdk.hook(T:get_method("displayCommandRemoveCheck"), function(args) try("give, the list", offer, this(args), obj(sdk.to_managed_object(args[3]))) end, nil)
    sdk.hook(T:get_method("DispGuide"), function(args)
        local q, kind = menu, sdk.to_int64(args[3]) & 0xFFFFFFFF
        if not q or not q.at or kind < FIRST or kind > LAST or kind == 24 or sdk.to_int64(args[2]) ~= q.me then return end
        local s = (q.why or C.T("Hand it over to %s.", "Pasárselo a %s.")):format(two())
        if try("give, the help", function() single("gui.GUIMaster"):call("openGeneralGuide(System.String, offline.gui.GeneralGuideBehavior.ButtonType, System.Int32)", s, q.many and MANY or LOOK, 0) return true end) then return sdk.PreHookResult.SKIP_ORIGINAL end
    end, nil)
    sdk.hook(T:get_method("executeCommand"), function(args)
        local q = menu
        if not q or not q.at or sdk.to_int64(args[2]) ~= q.me or not plain(q.b) then return end
        if q.list:call("get_SelectedIndex") ~= q.at or not q.ok then return end      -- another order; and a grey one is the game's business
        local gone = try("give", take, q, q.b:get_field("SelectSlotNo"), q.many and max(1, q.b:get_field("NumSelect")) or q.n)
        if gone then menu = nil try("give, closing", close, q) else C.chime(ORDER, "ERROR") end
        return sdk.PreHookResult.SKIP_ORIGINAL
    end, nil)
end
