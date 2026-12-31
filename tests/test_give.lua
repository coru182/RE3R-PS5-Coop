-- Handing things over (ingame/give.lua): both inventories, the menu of player 1's and what is kept in the file. Player 2's
-- inventory is taken from coop.lua as it is; the game's is a pretend one with the same rules.
local src = io.open("ingame/coop.lua"):read("a")
local function cut(a, b) local i = src:find(a, 1, true) local j = src:find(b, i, true) return src:sub(i, j - 1) end
local good, bad = 0, 0
local function check(s, ok) if ok then good = good + 1 print("OK  " .. s) else bad = bad + 1 print("FAIL " .. s) end end
local addresses, last = {}, 4096
local function thing(t)                                 -- an object of the game: its fields in f and its functions in m
    last = last + 256
    t.at, t.f, t.m = last, t.f or {}, t.m or {}
    addresses[last] = t
    function t:get_address() return self.at end
    function t:add_ref() return self end
    function t:get_field(k) return self.f[k] end
    function t:set_field(k, v) self.f[k] = v end
    function t:call(k, ...) local f = self.m[k] or self.m[k:match("^[^(]+")] if not f then error("the test does not know " .. k) end return f(...) end
    return t
end

------------------------------------------------ the pretend game
local ITEMS = { [31] = "Assault Rifle Ammo", [32] = "Handgun Ammo", [33] = "Shotgun Shells", [2] = "Green Herb", [3] = "First Aid Spray", [50] = "Gunpowder", [90] = "Lab Key" }
local ARMS = { [21] = "CQBR Assault Rifle", [3] = "G18 Handgun", [11] = "M3 Shotgun", [1] = "G19 Handgun", [46] = "Combat Knife", [47] = "Survival Knife", [48] = "Hot Dogger", [65] = "Hand Grenade", [66] = "Flash Grenade" }
local CLASS = { [1] = 0, [2] = 0, [3] = 0, [11] = 1, [21] = 2, [42] = 4, [46] = 9, [47] = 9, [48] = 9, [65] = 10, [66] = 11 }
local HOLD = { [65] = 3, [66] = 3, [46] = 1, [47] = 1, [48] = 1 }      -- how many fit in one place
local ROUNDS, KIND, MOST, WIDE = { [21] = { 31 }, [3] = { 32 }, [1] = { 32 }, [11] = { 33 } }, { [2] = 1, [3] = 1, [31] = 2, [32] = 2, [33] = 2, [50] = 2, [90] = 3 }, 60, { [21] = true, [11] = true }
local function make_inventory(size)
    local inv, slots = thing({}), {}
    for i = 0, size - 1 do
        local s = thing({ kind = 0, id = 0, n = 0, ty = -1, parts = 0 })
        s.m = { get_Type = function() return s.kind end, get_ItemID = function() return s.id end, get_Number = function() return s.n end, get_WeaponType = function() return s.ty end, get_WeaponParts = function() return s.parts end,
            get_IsItem = function() return s.kind == 1 end, get_IsWeapon = function() return s.kind == 2 end }
        s.m.add = function(n) s.n = math.min(HOLD[s.ty] or 15, s.n + n) return n end
        slots[i] = s
    end
    inv.slots = slots
    inv.m = { getSlot = function(i) return slots[i] end, get_CurrentSlotSize = function() return size end,
        isBlankAsBase = function(i) return i % 4 ~= 3 and i + 1 < size and slots[i].kind == 0 and slots[i + 1].kind == 0 end }
    function inv.clear(i) local s = slots[i] if s.kind == 2 and WIDE[s.ty] then slots[i + 1].kind = 0 end s.kind, s.id, s.n, s.ty, s.parts = 0, 0, 0, -1, 0 end
    function inv.item(i, id, n) local s = slots[i] s.kind, s.id, s.n = 1, id, n end
    function inv.arm(i, ty, n, parts) local s = slots[i] s.kind, s.ty, s.n, s.parts = 2, ty, n, parts or 0 if WIDE[ty] then slots[i + 1].kind = 3 end end
    return inv
end
local bag1 = make_inventory(8)
local steps, box = {}, {}                               -- what is asked of the game, and the item box
local manager = thing({ m = {
    get_CurrentInventory = function() return bag1 end,
    getItemCount = function(id) local n = 0 for i = 0, 7 do local s = bag1.slots[i] if s.kind == 1 and s.id == id then n = n + s.n end end return n end,
    addItemCount = function(id, n)
        for i = 0, 7 do local s = bag1.slots[i] if s.kind == 1 and s.id == id then local k = math.min(n, MOST - s.n) s.n, n = s.n + k, n - k end end
        if n > 0 then for i = 0, 7 do if bag1.slots[i].kind == 0 then bag1.item(i, id, math.min(n, MOST)) break end end end
        return 7                                        -- what it returns is not to be trusted
    end,
    hasWeapon = function(ty) for i = 0, 7 do if bag1.slots[i].ty == ty then return true end end return false end,
    putShortcutWeapon = function(i) steps[#steps + 1] = "shortcut " .. i end, unequipWeapon = function(i) steps[#steps + 1] = "hand " .. i return true end,
    removeStock = function(i) steps[#steps + 1] = "out " .. i bag1.clear(i) end, reduceStock = function(i, n) bag1.slots[i].n = bag1.slots[i].n - n return 0 end,
    setStock = function(i, st) if not manager_deaf then bag1.arm(i, st.w[1], st.w[3], st.w[2]) end end } })
local items = thing({ m = { getItemType = function(id) return KIND[id] end, getMainWeaponBulletIDList = function(ty) return ROUNDS[ty] or {} end, getItemName = function(id) return ITEMS[id] end,
    getWeaponName = function(ty) return ARMS[ty] end, getItemEffectiveValue = function() return 400 end, enableCombineListedItem = function(a, b) return a == 50 and b == 50 or a == 2 and b == 2 end,
    getItemDetail = function() return "" end, getWeaponDetail = function() return "" end } })
local help, shown1 = nil, nil
local master = thing({ m = { openGeneralGuide = function(s, k, z) help = { s, k, z } end, drawGetItemInfo = function(id, n) shown1 = { id, n } end } })
local bullets = { call = function(_, k, ty) return k ~= "getInfinity" and (HOLD[ty] or 15) end }
local function a_list(t) return { call = function(_, k, i) if k == "get_Count" then return #t end return t[i + 1] end, get_type_definition = function() return {} end } end
local function boxes() local t = {} for _, ty in ipairs(box) do t[#t + 1] = thing({ f = { DefaultItem = thing({ f = { WeaponId = ty } }) } }) end return a_list(t) end
local locker = thing({ f = { gameSaveData = thing({ f = { SaveData = thing({ m = { get_Items = function() return boxes() end, get_Items_2nd = function() return a_list({}) end } }) } }) } })
local ALL = { ["gamemastering.InventoryManager"] = manager, ["gamemastering.ItemManager"] = items, ["gui.GUIMaster"] = master, ["gamemastering.ItemLockerManager"] = locker,
    EquipmentManager = { call = function() return bullets end } }
local hooks = {}
sdk = { to_managed_object = function(a) return addresses[a] end, to_int64 = function(a) return a end, typeof = function() end, PreHookResult = { SKIP_ORIGINAL = 1 },
    hook = function(m, a, b) hooks[m.name or "?"] = { a, b } end,
    find_type_definition = function() return { get_method = function(_, k) return { name = k, call = function(_, _, ty) return k == "isFatWeapon" and WIDE[ty] == true or k == "getCategory" and CLASS[ty] or false end } end } end,
    create_instance = function(n) local o = thing({}) o.m[".ctor"] = function(...) o.w = { ... } end return o end }
thread = { get_hook_storage = function() return {} end }
Vector3f = { new = function(x, y, z) return { x = x, y = y, z = z } end }

------------------------------------------------ the mod
local kept
json = { load_file = function() return kept end, dump_file = function(_, o) kept = o return true end, dump_string = function(o) local s = {} local function w(v) if type(v) == "table" then for k, e in pairs(v) do s[#s + 1] = tostring(k) w(e) end else s[#s + 1] = tostring(v) end end w(o) table.sort(s) return table.concat(s, " ") end }
local said = nil
log = { info = function(s) said = s if s:find("ERROR") then print(s) bad = bad + 1 end end }
floor, max, min, abs, sqrt, sin, cos, pi = math.floor, math.max, math.min, math.abs, math.sqrt, math.sin, math.cos, math.pi
draw, imgui, __draw, native, free_part, cam = {}, {}, { off = true }, function() end, function() return 1 end, {}
N, B, RELOAD = "offline.", { UP = 1, DOWN = 2, LEFT = 4, RIGHT = 8, TRIANGLE = 16, SQUARE = 64, L2 = 512, R2 = 2048 }, 8
function single(n) return ALL[n] end
function each(l, f) for _, v in ipairs(l or {}) do f(v) end end
function addr(o) return o and o:get_address() or 0 end
function obj(o) return type(o) == "table" and o or nil end
function moves() return "" end
function try(what, f, ...) local r = table.pack(pcall(f, ...)) if not r[1] then print("ERROR " .. what .. ": " .. tostring(r[2])) bad = bad + 1 return nil end return table.unpack(r, 2, r.n) end
WT = { get_method = function() return { call = function(_, _, ty) return CLASS[ty] end } end }
hud, life = {}, { now = 1200, full = 1200 }
local rung = {}
local NAMES, spot = { [0] = "Carlos", [2] = "Jill" }, { x = 0, y = 0, z = 0 }
local place = { call = function(_, k) return k == "get_Transform" and { call = function() return spot end } or spot end }
local function player(ty) return thing({ m = { get_SurvivorType = function() return ty end, get_Inventory = function() return bag1 end, get_GameObject = function() return place end, get_IsJack = function() return false end } }) end
local TABLE = { [0] = { { w = 21, r = 1 }, { w = 3, r = 2 }, { w = 11, r = 3 }, { w = 2, r = 12 } }, [2] = { { w = 21, r = 1 }, { w = 1, r = 2 }, { w = 11, r = 3 } } }
local function start()
    rung, steps, box = {}, {}, {}
    C = { n = 100, thrown = { [65] = true, [66] = true }, gifts = { [48] = true }, must = function(ty) return ty == 48 or nil end, knife = 9, real = true, T = function(en) return en end, name1 = "JILL", chime = function(m, what, kind, a) rung[#rung + 1] = m:gsub("INVENTORY_", "") .. " " .. what .. (kind and " " .. kind or "") .. (a and " " .. a.id or "") end,
        p1 = player(2), p2 = player(0), type2 = 0, tr2 = { call = function() return spot end }, joined = true }
    gun = { ok = true, ty = 21, cat = 2, k = 1 }
    assert(load(cut("C.bag_setup = function()", "function C.forget()")))()
    function arsenal(who)
        local out, bag = {}, C.bag
        for _, a in ipairs(TABLE[who or C.type2]) do
            if who or a.r < 10 and not bag.gone[a.w] and (not C.gifts[a.w] or bag.gifts[a.w]) and not (C.thrown[a.w] and (bag.mag[a.w] or 1) <= 0) then out[#out + 1] = a end
        end
        return out
    end
    gun.list = arsenal()
    function C.pick(i) C.picked, gun.next = gun.list[i].w, gun.list[i].w end
    __give(C, { try = try, single = single, addr = addr, obj = obj, names = NAMES, arsenal = arsenal, gun = function() return gun end })
    C.share.step()
    return C.bag
end
dofile("ingame/give.lua")
local function rang(...) local want, got = table.concat({ ... }, ", "), table.concat(rung, ", ") rung = {} if want ~= got then print("     sounds: " .. got) end return want == got end
local b = start()
local UP, DOWN, LEFT, RIGHT, CROSS, CIRCLE, TRIANGLE = 1, 2, 4, 8, 32, 128, 16
local function tap(...) for _, k in ipairs({ ... }) do C.n = C.n + 1 C.bag_keys(0, 0) C.bag_keys(k, k) end end
local function hold(k, n) C.n = C.n + 1 C.bag_keys(0, 0) for i = 1, n do C.n = C.n + 1 C.bag_keys(k, i == 1 and k or 0) end C.bag_keys(0, 0) end
local function order(key)                               -- opens the menu of that thing and goes to the order to give it
    if not b.open then tap(TRIANGLE) end
    if b.mode then tap(CIRCLE) end
    C.bag_keys(0, 0)
    for i = 0, b.total - 1 do if type(b.grid[i]) == "table" and b.grid[i].key == key then b.cur = i end end
    if b.grid[b.cur].key ~= key then return end
    tap(CROSS)
    for i, m in ipairs(b.menu.list) do if m[2] == "share" then b.menu.at = i rung = {} return m end end
end
local function fill(...) for i = 0, 7 do bag1.clear(i) bag1.slots[i].kind = 0 end for _, e in ipairs({ ... }) do if e.ty then bag1.arm(e[1], e.ty, e.n, e.parts) else bag1.item(e[1], e.id, e.n) end end end

------------------------------------------------ from player 2 to player 1
fill()
tap(TRIANGLE) b.left[32], b.left[31] = 45, 200          -- once each weapon has had its first rounds
local m = order("o32")
check("player 2: the order says to whom", m and m[1] == "Give to Jill" and m.pic == 9 and m[3] == "Hand it over to Jill.")
check("and starts with all there is", m.most == 45 and m.num == 45)
tap(LEFT, LEFT) check("left: fewer", m.num == 43)
tap(RIGHT, RIGHT) check("right: more", m.num == 45)
tap(RIGHT) check("past the end it goes round", m.num == 1)
tap(LEFT) check("and back", m.num == 45)
hold(LEFT, 60) check("held it goes on by itself", m.num < 35 and m.num > 25)
hold(LEFT, 400) check("and stops at one, without going round", m.num == 1)
hold(RIGHT, 400) check("or at all of it", m.num == 45 and rang())
b.menu.at = 1 tap(LEFT) check("another order has no amount", m.num == 45) b.menu.at = #b.menu.list rung = {}
hold(LEFT, 62) local n = m.num
shown1 = nil tap(CROSS)
check("the ammunition goes to player 1", b.left[32] == 45 - n and manager:call("getItemCount", 32) == n and not b.mode)
check("with the sound of putting it away, and the game shows it to player 1", rang("ITEMCOMMAND DECIDE 15 32") and shown1[1] == 32 and shown1[2] == n and C.note.s == "GIVEN TO JILL")
m = order("o31") check("a lot of it: starts with what goes in one place", m.most == 200 and m.num == 60)
m.num = 200 tap(CROSS) check("more than one place", manager:call("getItemCount", 31) == 200 and b.left[31] == 0 or false)
b.left[33] = 500 m = order("o33") m.num = 500 tap(CROSS)
check("only what fits goes, the rest stays", manager:call("getItemCount", 33) == 180 and b.left[33] == 320)
m = order("o33") tap(CROSS) check("no room: it says so and nothing is lost", b.left[33] == 320 and C.note.s == "JILL HAS NO ROOM" and rang("ITEMCOMMAND ERROR"))
fill() b.heal = { { id = 2, v = 400 }, { id = 3, v = 1200 }, { id = 2, v = 400 } }
m = order("o2") check("a herb: one at a time", m and not m.most) tap(CROSS)
check("the herb goes, the others stay", #b.heal == 2 and manager:call("getItemCount", 2) == 1 and b.heal[1].id == 3 and rang("ITEMCOMMAND DECIDE 15 2"))
b.left[50] = 2 m = order("o50") check("gunpowder too", m and not m.most) tap(CROSS) check("one of the two", b.left[50] == 1 and manager:call("getItemCount", 50) == 1)
b.saved = { [32] = 10 } b.left[32] = 990 m = order("o32") check("with infinite ammo, a normal amount to start", m.num == 60) tap(CROSS)
check("and the real count goes down, never below zero", b.saved[32] == 0 and b.left[32] == 930) b.saved = nil
C.p2 = nil check("alone there is nobody to give to", C.share.row({ ammo = 32, id = 32, n = 5 }) == nil) C.p2 = player(0) C.share.step()

------------------------------------------------ weapons, from player 2 to player 1
fill() b.mag[11] = 3 m = order("a11") check("a weapon", m and m[1] == "Give to Jill" and not m.most)
b.parts[11] = 256 tap(CROSS)
check("it goes with its rounds and parts", bag1.slots[0].ty == 11 and bag1.slots[0].n == 3 and bag1.slots[0].parts == 256 and bag1.slots[1].kind == 3 and rang("ITEMCOMMAND DECIDE 15 11"))
check("and player 2 no longer has it", #gun.list == 2 and b.gone[11] == 2 and b.mag[11] == nil and shown1[1] == 11)
C.keep() check("which is kept", kept.gone[1][1] == 11 and kept.gone[1][2] == 2 and #kept.parts == 0)
m = order("a3") tap(CROSS) check("one player 1 cannot use stays", #gun.list == 2 and C.note.s == "JILL CANNOT USE THAT WEAPON" and rang("ITEMCOMMAND ERROR"))
bag1.arm(4, 21, 30) m = order("a21") tap(CROSS) check("one they already have, too", #gun.list == 2 and C.note.s == "JILL ALREADY HAS ONE") bag1.clear(4)
fill({ 0, id = 2, n = 1 }, { 1, id = 2, n = 1 }, { 3, id = 2, n = 1 }, { 5, id = 2, n = 1 }, { 7, id = 2, n = 1 })
m = order("a21") tap(CROSS) check("a big one needs two places side by side", #gun.list == 2 and C.note.s == "JILL HAS NO ROOM")
fill() rung = {} m = order("a21") tap(CROSS)
check("the one in hand: takes another one first", C.picked == 3 and #gun.list == 2 and C.share.wait ~= nil and rang())
for _ = 1, 10 do C.n = C.n + 1 C.share.step() end check("and waits for the change", bag1.slots[0].kind == 0)
gun.ty, gun.k = 3, 2 for _ = 1, 25 do C.n = C.n + 1 C.share.step() end
check("then it goes", bag1.slots[0].ty == 21 and #gun.list == 1 and gun.list[1].w == 3 and gun.k == 1 and not C.share.wait)
TABLE[2][4] = { w = 3, r = 4 } m = order("a3") tap(CROSS) check("the last one stays", #gun.list == 1 and C.note.s == "CARLOS NEEDS AT LEAST ONE WEAPON") TABLE[2][4] = nil

------------------------------------------------ the knife and the grenades
local PLAIN = { TABLE[0], TABLE[2] }
TABLE[0] = { { w = 21, r = 1 }, { w = 3, r = 2 }, { w = 11, r = 3 }, { w = 46, r = 5 }, { w = 48, r = 5.1 }, { w = 65, r = 6 }, { w = 66, r = 7 } }
TABLE[2] = { { w = 21, r = 1 }, { w = 1, r = 2 }, { w = 11, r = 3 }, { w = 47, r = 5 }, { w = 48, r = 5.1 }, { w = 65, r = 6 }, { w = 66, r = 7 } }
b = start() fill() tap(TRIANGLE)
local function held() local t = {} for _, a in ipairs(gun.list) do t[#t + 1] = a.w end return table.concat(t, " ") end
local function here() local t = {} for i = 0, 7 do local q = bag1.slots[i] if q.kind == 2 then t[#t + 1] = i .. ":" .. q.ty .. "x" .. q.n elseif q.kind == 1 then t[#t + 1] = i .. ":" .. q.id .. "x" .. q.n end end return table.concat(t, " ") end
check("player 2 starts with the knife and two grenades of each kind; what is from the shop, only if it is given", held() == "21 3 11 46 65 66" and b.mag[65] == 2 and b.mag[66] == 2)
m = order("a46") tap(CROSS) check("each has a knife of their own", held() == "21 3 11 46 65 66" and C.note.s == "JILL HAS A KNIFE OF THEIR OWN" and rang("ITEMCOMMAND ERROR"))
m = order("a65") check("grenades: how many", m and m.most == 2 and m.num == 2) tap(LEFT, CROSS)
check("one of the two goes, and the other stays", here() == "0:65x1" and b.mag[65] == 1 and held() == "21 3 11 46 65 66" and shown1[1] == 65 and shown1[2] == 1 and rang("ITEMCOMMAND DECIDE 15 65") and C.note.s == "GIVEN TO JILL")
b.stack(65, 6) m = order("a65") check("seven: starts with what goes in one place", m.most == 7 and m.num == 3) m.num = 7 tap(CROSS)
check("first where they have some, and then in free places", here() == "0:65x3 1:65x3 2:65x2" and b.mag[65] == 0 and held() == "21 3 11 46 66")
b.stack(65, 5) check("picking up more, it is back in the list", b.mag[65] == 5 and held() == "21 3 11 46 65 66")
fill({ 0, ty = 65, n = 2 }, { 1, id = 2, n = 1 }, { 2, id = 2, n = 1 }, { 3, id = 2, n = 1 }, { 4, id = 2, n = 1 }, { 5, id = 2, n = 1 }, { 6, id = 2, n = 1 }, { 7, id = 2, n = 1 })
m = order("a65") m.num = 5 tap(CROSS) check("only what fits goes", bag1.slots[0].n == 3 and b.mag[65] == 4)
m = order("a65") tap(CROSS) check("and with no room, none", b.mag[65] == 4 and C.note.s == "JILL HAS NO ROOM" and rang("ITEMCOMMAND ERROR"))
fill() gun.ty, C.picked, C.share.wait = 65, nil, nil m = order("a65") m.num = 3 tap(CROSS) check("with one in the hand, the others can go", here() == "0:65x3" and b.mag[65] == 1 and not C.picked and not C.share.wait)
b.stack(65, 1) m = order("a65") tap(CROSS) check("all of them: another weapon first", C.picked == 21 and C.share.wait ~= nil and b.mag[65] == 2)
gun.ty, gun.k = 21, 1 for _ = 1, 25 do C.n = C.n + 1 C.share.step() end check("and then they go", here() == "0:65x3 1:65x2" and b.mag[65] == 0 and not C.share.wait and held() == "21 3 11 46 66")
b.real = { [66] = 1 } b.mag[66] = 3 m = order("a66") tap(CROSS) check("with endless ammunition the real count goes down, never below zero", b.real[66] == 0 and here() == "0:65x3 1:65x2 2:66x3") b.real = nil
b.mag[66] = 0 b.rearm() b.stack(66, 2)
b.gifts[48] = true b.rearm() fill() m = order("a48") tap(CROSS) check("what player 1 had given goes back, and is theirs", here() == "0:48x1" and not b.gifts[48] and b.gone[48] == nil and held() == "21 3 11 46 66")
C.keep() check("what is kept", #kept.gifts == 0 and #kept.gone == 0)
b.stack(65, 9) b.gifts[48] = true b.rearm() C.keep() b = start()
check("the file brings it all back, also more than fit in one place", b.mag[65] == 9 and b.size[65] == 3 and b.gifts[48] == true and held() == "21 3 11 46 48 65 66") C.keep() check("without a change it is the same", kept.gifts[1] == 48)
do                                                      -- with the option for only their own weapons, one that is not theirs goes and comes back as one from the shop
    local old = C.must C.must = function(ty) return ty == 48 or ty == 11 or nil end b.gifts[11] = true b.rearm() fill() local m = order("a11") tap(CROSS)
    check("given back: it is player 1's again, not lent", here() == "0:11x" .. (bag1.slots[0].n or 0) and b.gifts[11] == nil and b.gone[11] == nil) C.must = old b.gone[11] = nil b.rearm()
end
b.real, b.mag[65] = { [65] = 1 }, 3 C.keep() local real for _, v in ipairs(kept.mag) do if v[1] == 65 then real = v[2] end end check("with endless ammunition, the real count is kept", real == 1) b.real = nil
b.mag[65] = 0 b.rearm() C.keep() b = start() check("and none is none", b.mag[65] == 0 and held() == "21 3 11 46 48 66")
b.gone[11], b.parts[21], b.left[32], b.pads[1], b.heal[1] = 2, 256, 77, "a21", { id = 1, v = 100 } b.rearm() C.keep() b.saved, b.real = { [32] = 5 }, { [65] = 1 }
check("starting over: their things as the first time", C.start_over() == true and #kept.gone + #kept.gifts + #kept.parts + #kept.left + #kept.mag + #kept.heal + #kept.pads + #kept.where + #kept.first + #kept.shelf == 0 and kept.paired == false and b.saved == nil and b.real == nil)
b = start() check("also after closing the game", b.gone[11] == nil and b.left[32] == nil and #b.heal == 0 and b.pads[1] == nil and not b.paired and held() == "21 3 11 46 65 66")
kept = nil TABLE[0], TABLE[2] = PLAIN[1], PLAIN[2] b = start() b.gone[11], b.gone[21] = 2, 2 gun.list = arsenal() fill({ 0, ty = 21, n = 30 })

------------------------------------------------ nothing gets lost
box = { 11 } C.p2 = player(0) C.share.step() check("weapons that player 1 still has, or keeps in the item box, stay given", b.gone[11] == 2 and b.gone[21] == 2)
check("and the log says where each one is", said:find("weapons of player 2 that player 1 has: 11 (item box), 21 (on them)", 1, true) ~= nil)
box = {} C.p2 = player(0) C.share.step() check("one that is nowhere goes back to player 2", b.gone[11] == nil and b.gone[21] == 2 and #gun.list == 2)
bag1.clear(0) C.p1 = player(0) C.p2 = player(2) C.share.step() check("in the part of the other character nothing moves", b.gone[21] == 2)
C.p1, C.p2 = player(2), player(0) C.share.step() check("and later it does", b.gone[21] == nil and #gun.list == 3)
bag1.arm(4, 11, 5) b.gone[11], b.parts[3] = 2, 512 C.keep() b = start() check("the file brings it all back", b.gone[11] == 2 and b.parts[3] == 512 and #gun.list == 2)

------------------------------------------------ the menu of player 1, as the game does it
local NAMES_OF = { [2] = "Shortcut", [3] = "Equip", [0] = "Use", [9] = "Combine", [10] = "Discard", [11] = "Store" }
local function control(name) local t t = thing({ name = name, kids = {}, m = { set_Message = function(s) t.text = s end, set_Visible = function(v) t.on = v end } }) return t end
local function tree() local r = control("row") r.kids.m_command, r.kids.c_selector = control("m_command"), control("c_selector") local s = r.kids.c_selector.kids s.m_num, s.arrow_l, s.arrow_r = control("m_num"), control("arrow_l"), control("arrow_r") return r end
__pieces = { find = function(o, k) return o.kids[k] end }
local ui, trace, mode = nil, {}, 0
local function a_menu(slot, orders)                     -- what displayCommand does
    trace, help = {}, nil
    local types, on, rows = {}, {}, control("list")
    local data = thing({ m = { addData = function(k, e) types[#types + 1], on[#on + 1] = k, e end, get_Type = function() return a_list(types) end } })
    rows.m.get_SelectedIndex = function() return rows.at_row end
    local s = bag1.slots[slot]
    local st = thing({ f = { DefaultItem = thing({ f = { ItemId = s.kind == 1 and s.id or 0, WeaponId = s.kind == 2 and s.ty or -1, Count = s.n } }) } })
    ui = ui or thing({})
    ui.f = { SelectSlotNo = slot, DispCommand = data, CommandList = rows, NumSelect = 0, NumSelectMax = 0 }
    local function mark(k) ui.m[k] = function(...) local a = { ... } for i, v in ipairs(a) do a[i] = tostring(v) end trace[#trace + 1] = k .. "(" .. table.concat(a, ",") .. ")" end end
    for _, k in ipairs({ "setSlotItem", "setDecideItemCursor", "setSelectItemCursor", "setItemCaption", "set_IsUpdateGuide", "wipeCommand" }) do mark(k) end
    ui.m.get_SelectMode, ui.m.get_OpenMode = function() return mode end, function() return mode end
    ui.m.getStock = function(i) return "stock " .. i end
    ui.m.get_InventoryParent = function() return thing({ m = { set_IsInvalidCancelTrigger = function(v) trace[#trace + 1] = "cancel " .. tostring(v) end } }) end
    hooks.displayCommand[1]({ [2] = ui.at })
    for _, k in ipairs(orders) do data.m.addData(k, true) end
    hooks.displayCommandRemoveCheck[1]({ [2] = ui.at, [3] = st.at })
    data.m.addData(10, true)
    for i, k in ipairs(types) do local r = tree() r.kids.m_command.text = NAMES_OF[k] rows.kids[string.format("si_command%02d", i - 1)] = r end
    assert(hooks.displayCommand[2](true) == true)
    ui.rows, ui.types, ui.on = rows, types, on
    return types, rows
end
local function row(i) return ui.rows.kids[string.format("si_command%02d", i)] end
local function choose(i) ui.rows.at_row = i return hooks.executeCommand[1]({ [2] = ui.at }) end
local function guide(k) return hooks.DispGuide[1]({ [2] = ui.at, [3] = k }) end
fill({ 0, id = 32, n = 30 }, { 1, id = 2, n = 1 }, { 2, id = 90, n = 1 }, { 4, ty = 11, n = 5, parts = 256 }, { 6, ty = 1, n = 12 }, { 7, ty = 65, n = 2 })
local types = a_menu(0, { 9 })
check("player 1: one more order, before Discard", #types == 3 and types[2] == 11 and types[3] == 10 and ui.on[2] == true)
check("with its words, and the others as they were", row(1).kids.m_command.text == "Give to Carlos" and row(0).kids.m_command.text == "Combine" and row(2).kids.m_command.text == "Discard")
local sel = row(1).kids.c_selector
check("how many: starts with all", ui.f.NumSelect == 30 and ui.f.NumSelectMax == 30 and sel.on == true and sel.kids.m_num.text == "30" and sel.kids.arrow_l.on == true and sel.kids.arrow_r.on == false)
check("and the game knows what to change", ui.f.NumSelectText == sel.kids.m_num and ui.f.NumSelectLPanel == sel.kids.arrow_l and ui.f.NumSelectRPanel == sel.kids.arrow_r)
check("the help of the others is the game's", guide(12) == nil and help == nil)
check("ours is ours", guide(25) == 1 and help[1] == "Hand it over to Carlos." and help[2] == 21 and help[3] == 0)
check("another order: the game does it", choose(0) == nil and choose(2) == nil and #trace == 0)
b.left[32], ui.f.NumSelect, rung = 5, 12, {}
check("giving 12 of 30", choose(1) == 1 and bag1.slots[0].n == 18 and b.left[32] == 17)
check("the menu closes the way it does after using something", table.concat(trace, " ") == "setSlotItem(false) setDecideItemCursor(0,false) setItemCaption(stock 0) set_IsUpdateGuide(true) wipeCommand() cancel false" and rang("ITEMCOMMAND DECIDE 15 32"))
check("once closed, nothing is left behind", choose(1) == nil and guide(25) == nil)
local g = C.share.notice() check("player 2 sees it on their half", g and g.e.id == 32 and g.e.n == 12 and rang("SHORTCUT DECIDE 10 32") and C.share.notice() == nil)
a_menu(0, { 9 }) choose(1) check("all of it: the place is free", bag1.slots[0].kind == 0 and b.left[32] == 35)
types = a_menu(1, { 0, 9 }) check("a herb: no amount", types[3] == 11 and row(2).kids.c_selector.on == false and ui.f.NumSelectMax == 0 and ui.f.NumSelectText == nil)
guide(23) check("the plain help", help[2] == 9) local had = #b.heal choose(2) check("the herb goes to player 2", #b.heal == had + 1 and bag1.slots[1].kind == 0)
types = a_menu(2, { 9 }) check("what the story needs is not offered", #types == 2 and choose(1) == nil and guide(23) == nil)
types = a_menu(6, { 3, 2, 9 }) check("a weapon player 2 cannot use: grey, and it says why", types[4] == 11 and ui.on[4] == false and guide(23) == 1 and help[1] == "Carlos cannot use this weapon." and choose(3) == nil and bag1.slots[6].ty == 1)
types = a_menu(7, { 3, 2 }) check("nor grenades, if their character has none", ui.on[3] == false)
do                                                      -- grenades and knives
    local was = TABLE[0]
    while C.share.notice() do end
    TABLE[0] = { { w = 21, r = 1 }, { w = 3, r = 2 }, { w = 46, r = 5 }, { w = 48, r = 5.1 }, { w = 65, r = 6 } }
    b.mag[65], b.size[65] = 2, 3 b.rearm()
    fill({ 0, ty = 65, n = 3 }, { 1, ty = 47, n = 1 }, { 2, ty = 48, n = 1 })
    a_menu(0, { 3, 2 }) sel = row(2).kids.c_selector
    check("grenades: how many, although they have some", ui.on[3] == true and sel.on == true and ui.f.NumSelect == 3 and ui.f.NumSelectMax == 3 and guide(25) == 1 and help[2] == 21)
    steps, ui.f.NumSelect = {}, 2 check("two of the three", choose(2) == 1 and here() == "0:65x1 1:47x1 2:48x1" and b.mag[65] == 4 and #steps == 0)
    check("the menu closes as with ammunition", not table.concat(trace, " "):find("setSelectItemCursor", 1, true)) local g = C.share.notice() check("and player 2 sees how many", g and g.e.arm and g.e.id == 65 and g.e.n == 2)
    a_menu(0, { 3, 2 }) check("one: no amount", row(2).kids.c_selector.on == false and choose(2) == 1 and here() == "1:47x1 2:48x1" and b.mag[65] == 5 and table.concat(steps, ", ") == "shortcut 0, hand 0, out 0")
    b.mag[65] = 0 b.rearm() check("they had run out", held() == "21 3 46") fill({ 0, ty = 65, n = 2 }, { 1, ty = 47, n = 1 }, { 2, ty = 48, n = 1 })
    a_menu(0, { 3, 2 }) choose(2) check("and they have them again", b.mag[65] == 2 and held() == "21 3 46 65")
    a_menu(1, { 3, 2 }) check("the knife: each has their own", ui.on[3] == false and guide(23) == 1 and help[1] == "Carlos already has a knife.")
    a_menu(2, { 3, 2 }) check("one from the shop is another matter", ui.on[3] == true and choose(2) == 1 and b.gifts[48] == true and held() == "21 3 46 48 65" and here() == "1:47x1")
    fill({ 2, ty = 48, n = 1 }) a_menu(2, { 3, 2 }) check("but only one", ui.on[3] == false and guide(23) == 1 and help[1] == "Carlos already has one.")
    TABLE[0], b.gifts, b.mag[65], b.size[65] = was, {}, nil, nil b.rearm() while C.share.notice() do end
    fill({ 0, id = 32, n = 18 }, { 4, ty = 11, n = 5, parts = 256 }, { 6, ty = 1, n = 12 })
end
steps, rung = {}, {} types = a_menu(4, { 4, 2, 9 }) check("a weapon player 2 gave away: they can have it back", ui.on[4] == true and choose(3) == 1)
check("out of the shortcut and the hand first", table.concat(steps, ", ") == "shortcut 4, hand 4, out 4" and bag1.slots[4].kind == 0 and bag1.slots[5].kind == 0)
check("with its rounds and parts", b.gone[11] == nil and b.parts[11] == 256 and b.mag[11] == 5 and #gun.list == 3 and table.concat(trace, " "):find("setSelectItemCursor(4,-1,true)", 1, true) ~= nil)
fill({ 4, ty = 11, n = 5 }) a_menu(4, { 4, 2, 9 }) check("one they already have: grey", ui.on[4] == false and guide(23) == 1 and help[1] == "Carlos already has one.")
b.gone[11] = 2 gun.list = { { w = 21 }, { w = 3 } }
fill({ 0, ty = 11, n = 5 }) a_menu(0, { 4 }) ui.f.SelectSlotNo = 1 check("with the cursor on its second half", choose(1) == 1 and bag1.slots[0].kind == 0 and #gun.list == 3)
mode = 5 fill({ 0, id = 32, n = 30 }) types = a_menu(0, { 11 }) check("in the item box the game's own order is left alone", #types == 2 and row(0).kids.m_command.text == "Store" and choose(0) == nil and guide(25) == nil) mode = 0
C.leaving = true types = a_menu(0, { 9 }) check("alone, the menu is the game's", #types == 2 and choose(1) == nil) C.leaving = nil
a_menu(0, { 9 }) manager.m.removeStock, manager.m.reduceStock = function() end, function() end rung = {}
check("if the game does not let go of it, nothing is made up", choose(1) == 1 and #trace == 0 and rang("ITEMCOMMAND ERROR") and bag1.slots[0].n == 30)

------------------------------------------------ the list of weapons
local asked = 0
local function field(t) return { get_field = function(_, k) return t[k] end } end
local HOLDS, MOVES = { [0] = { 2, 3, 11, 21, 46, 48, 65, 66 }, [2000] = { 1, 11, 21, 42, 47, 65 } }, { [1] = { [3] = true, [11] = true, [21] = true, [46] = true, [48] = true, [65] = true, [66] = true }, [4] = { [1] = true, [11] = true, [21] = true, [42] = true, [47] = true, [65] = true } }
local equipment = { call = function(_, k, a, b)
    if k == "get_PrefabInfoList" then local t = {} for w in pairs(CLASS) do t[#t + 1] = field({ ["<Type>k__BackingField"] = w }) end return t
    elseif k == "getCharacterMotionPrefabInfo" then return MOVES[b][a] and {} or nil end
    return { call = function(_, _, code)
        asked = asked + 1
        if not HOLDS[code] then return end
        local t = {} for i, w in ipairs(HOLDS[code]) do t[i] = field({ WeaponType = w }) end
        return field({ Param = { field({ Param = t }) } })
    end }
end }
local c = { type2 = 0, bag = { gone = {}, gifts = {}, mag = {} } }
local arsenal = assert(load("local C, single, each, WT, log, N = ...\n" .. cut("local PLAYER = {", "local function weapon()") .. "\nreturn arsenal"))(c, function() return equipment end, each,
    { get_method = function() return { call = function(_, _, w) return CLASS[w] end } end }, { info = function() end }, "offline.")
local function list(who) local t = {} for i, a in ipairs(arsenal(who)) do t[i] = a.w end return table.concat(t, " ") end
check("weapons with motions for Carlos, and what is from the shop only if it was given", list() == "21 3 11 46 65 66")
check("and for Jill, all that she can use, without changing player 2's", list(2) == "21 1 11 47 65" and list() == "21 3 11 46 65 66" and list(0) == "21 3 11 46 48 65 66")
check("each table is read once", asked == 2)
c.bag.gifts[48] = true check("given", list() == "21 3 11 46 48 65 66") c.bag.gifts[48] = nil
c.bag.mag[65], c.bag.mag[66] = 0, 1 check("without grenades it leaves the list", list() == "21 3 11 46 66" and list(0) == "21 3 11 46 48 65 66") c.bag.mag = {}
c.who = "companion" check("the companion only has guns", list() == "21 3 11") c.who = nil
c.bag.gone[3] = 2 check("without the ones given away", list() == "21 11 46 65 66" and list(0) == "21 3 11 46 48 65 66")
c.who, c.bag.gone[21], c.bag.gone[11] = "companion", 2, 2 check("never empty-handed", list() == "21 3 11 46 48 65 66") c.who = nil
c.type2 = 7 check("a character without a table", list() == "" and list() == "" and asked == 4)
c.type2, c.bare, c.bag = 0, true, { gone = {}, gifts = {}, mag = {} } check("only their own: Carlos", list() == "21 3 46 65 66" and list(0) == "21 3 11 46 48 65 66" and list(2) == "21 1 11 47 65")
c.bag.gifts[11] = true check("and what player 1 gives", list() == "21 3 11 46 65 66")
c.type2, c.bag.gifts = 2, {} check("only their own: Jill", list() == "1 47 65")
c.type2 = 7 check("another character has no list of its own", c.must(11) == nil and c.must(48) == true)
c.type2, c.bare = 0, false check("without the option, all", list() == "21 3 11 46 65 66" and c.must(11) == nil and c.must(48) == true)
print(string.format("%d good, %d bad", good, bad)) os.exit(bad == 0 and 0 or 1)
