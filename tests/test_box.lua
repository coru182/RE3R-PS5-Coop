-- The item box (ingame/box.lua): what comes out of it and what goes in, that nothing is lost or made up, the cursor between the slots and the list,
-- and when it opens and closes. The pretend game is that of test_give.lua: its beginning, before its first section, with its locals made global.
do
    local s = io.open("tests/test_give.lua"):read("a")
    s = "\n" .. s:sub(1, s:find("------------------------------------------------ from player 2 to player 1", 1, true) - 1)
    assert(load((s:gsub("\nlocal ([%w_, ]+)\n", "\n%1 = nil\n"):gsub("\nlocal ", "\n"))))()
end
local first_start = start
local function item(o)                                  -- one place of the box, as gamemastering.InventoryManager.ItemData
    local d = thing({ f = {} })
    local t = thing({ f = { DefaultItem = d } })
    local function blank() d.f = { ItemId = 0, WeaponId = -1, WeaponParts = 0, BulletId = 0, Count = 1 } end
    blank()
    t.m = { setBlank = blank, set_Count = function(n) d.f.Count = n end,
        setItem = function(id, n) blank() d.f.ItemId, d.f.Count = id, n end,
        setWeapon = function(ty, parts, n, bullet) blank() d.f.WeaponId, d.f.WeaponParts, d.f.Count, d.f.BulletId = ty, parts, n, bullet end,
        setData = function(o) blank() for k, v in pairs(o.f.DefaultItem.f) do d.f[k] = v end end }
    if o and o.ty then t.m.setWeapon(o.ty, o.parts or 0, o.n, 0) elseif o then t.m.setItem(o.id, o.n) end
    return t
end
local places, store = {}, nil                           -- the list itself
local function inside(size, ...) places = {} for i = 1, size do places[i] = item((select(i, ...))) end
    store = thing({}) store.m = { get_Count = function() return #places end, get_Item = function(i) return places[i + 1] end } end
local function text()                                   -- what is in it, in order
    local t = {}
    for i, o in ipairs(places) do local d = o.f.DefaultItem.f if d.WeaponId > 0 then t[#t + 1] = "w" .. d.WeaponId .. "x" .. d.Count .. (d.WeaponParts > 0 and "+" .. d.WeaponParts or "") elseif d.ItemId > 0 then t[#t + 1] = d.ItemId .. "x" .. d.Count elseif i < #places then t[#t + 1] = "-" end end
    return (table.concat(t, " "):gsub("[ %-]*$", ""))
end
items.m.getItemMultipleUseMax = function(id) return KIND[id] == 2 and id ~= 50 and 60 or 1 end
items.m.getItemDisposable = function(id) return KIND[id] == 2 and id ~= 50 and 2 or 1 end
local lids, state, away = {}, 0, { x = 0, y = 0, z = 1 }
-- A box of the game: its control, which has the list, on an object of its own, and the body that is seen. There are two kinds: a state machine opens
-- one (machine), which marks every box at once while player 1 uses any of them; the other has a component that opens it by itself.
local machine, gone, bodiless, second, states, motions = false, false, false, false, {}, {}
local itself = nil                                      -- a kind that is its own body, by the component that says so
local where = { call = function(_, k) return k == "get_AxisZ" and { x = 0, y = 0, z = -1 } or away end }
local body = thing({ m = { get_Valid = function() return not gone end, get_Transform = function() return where end, get_Draw = function() return true end, get_Name = function() return "body" end } })
local frame_of = thing({ m = { get_Valid = function() return not gone end, get_Name = function() return "control" end, get_Transform = function() return where end, get_Draw = function() return true end } })
local gimmick = thing({ m = { get_Rno = function() return state end, playMotion = function(s) lids[#lids + 1] = s end, callSe = function(o, tag, s) assert((o == body or itself and o == frame_of) and tag == "SE_Trigger") lids[#lids + 1] = s end } })
local shell = thing({ m = { getCommonCenterPos = function() return { x = away.x, y = away.y + 0.45, z = away.z } end, playMotion = function(s) lids[#lids + 1] = "state " .. s end } })
local control = thing({ m = { get_Valid = function() return not gone end, get_GameObject = function() return frame_of end, get_MyGimmickBodyObject = function() return not bodiless and body or nil end,
    get_MyGimmickBody = function() return not bodiless and shell or nil end, Is2ndBox = function() return second end } })
ALL["gamemastering.GimmickEventManager"] = thing({ f = { _BitCantCallInventory = thing({ f = setmetatable({}, { __index = function(_, k) return k == "Flag" and (machine and state or 0) or nil end }) }) } })
local layer = thing({ m = { changeMotion = function(bank, id, from) assert(bank == 7 and from == 0.0) lids[#lids + 1] = motions[id] end } })
local mover = thing({ m = { getActiveMotionBankCount = function() return 1 end, getActiveMotionBank = function() return thing({ m = { get_BankID = function() return 7 end } }) end, getMotionCount = function() return #motions end,
    getMotionInfoByIndex = function(_, i, o) o.i = i + 1 return motions[i + 1] ~= nil end, getLayer = function() return layer end } })
local parts_of = { [N .. "escape.gimmick.action.EsGimmickItemLocker"] = function() return not machine and gimmick or nil end, ["via.motion.Motion"] = function() return #motions > 0 and mover or nil end,
    ["via.motion.MotionFsm2"] = function() return next(states) and thing({ m = { hasNode = function(s) return states[s] == true end } }) or nil end }
local others = sdk.create_instance
sdk.create_instance = function(n) if n ~= "via.motion.MotionInfo" then return others(n) end local o o = thing({ m = { get_MotionName = function() return motions[o.i] end, get_MotionID = function() return o.i end } }) o.add_ref = function() return o end return o end
local function component(o, t) if o == body and parts_of[t] then return parts_of[t]() end return o == frame_of and itself == t and gimmick or nil end
local function native() return { call = function(_, _, t) return { get_elements = function() return { control } end } end } end
local clear = 1
assert(loadfile("ingame/box.lua"))()
local function begin(size, ...)                         -- a new player 2 next to a box with that inside
    inside(size, ...)
    control.f.StorageItems, control.f.StorageItems2nd, second = store, nil, false
    locker.f.gameSaveData.f.SaveData.m.get_Items = function() return store end
    kept, away, state, gone, clear, lids = nil, { x = 0, y = 0, z = 1 }, 0, false, 1, {}
    spot.x, spot.y, spot.z = 0, 0, 0
    fill()
    b = first_start()
    b.real, b.saved = nil, nil
    __box(C, { try = try, native = native, comp = component, addr = addr, single = single, obj = obj, free = function() return clear end, gun = function() return gun end })
    C.yaw, C.tap = 0, 0
    tap(TRIANGLE, CIRCLE)                              -- each weapon has had its first rounds
    C.n, rung = C.n + 60, {}
    return b
end
local function frame(k) C.n = C.n + 1 C.tap = k or 0 C.box.step() C.tap = 0 end
local function enter() C.n = C.n + 60 frame() frame(CROSS) end      -- X next to it
local function row() return b.box.at and b.box.list[b.box.at].key or nil end
local function to(key)                                  -- to that row of the list, or to that slot
    if b.mode then tap(CIRCLE) end
    for i, q in ipairs(b.box.list) do if q.key == key then b.box.at = i return q end end
    b.box.at = nil
    C.bag_keys(0, 0)
    for i = 0, b.total - 1 do if type(b.grid[i]) == "table" and b.grid[i].key == key then b.cur = i return b.grid[i] end end
end
local function mine(key) b.box.at = nil for i = 0, b.total - 1 do if type(b.grid[i]) == "table" and b.grid[i].key == key then b.cur = i return b.grid[i] end end end      -- the same, only among the slots
local function carried() local t = {} for id, n in pairs(b.left) do if n > 0 then t[#t + 1] = id .. "x" .. n end end table.sort(t) return table.concat(t, " ") end
local function cures() local t = {} for _, h in ipairs(b.heal) do t[#t + 1] = h.id end return table.concat(t, " ") end
local function weapons() local t = {} for _, a in ipairs(gun.list) do t[#t + 1] = a.w end return table.concat(t, " ") end
local function aside() local t = {} for i, v in ipairs(b.shelf) do t[i] = "w" .. v[1] .. "x" .. v[2] .. (v[3] > 0 and "+" .. v[3] or "") end return table.concat(t, " ") end      -- what is on player 2's side
local function settle(n) for _ = 1, n or 22 do gun.ty = gun.next or gun.ty for i, a in ipairs(gun.list) do if a.w == gun.ty then gun.k = i end end C.n = C.n + 1 C.share.step() end end    -- the change of weapon they were asked for

------------------------------------------------ which one, and when
begin(6, { id = 32, n = 40 })
local function from(d) spot.z = away.z - d end           -- how far in front of them it is
frame() check("in front of it, the X on its lid", C.chest and C.chest.near and C.chest.z == 1 and C.chest.y == 0.85)
from(3) frame() check("from a few steps away, only a mark", C.chest and not C.chest.near)
from(5) frame() check("and further away nothing", C.chest == nil)
from(-1) frame() check("with their back to it, only the mark", C.chest and not C.chest.near)
from(1) clear = 0.1 C.n = C.n + 10 frame() check("nor through a wall", C.chest == nil) clear = 1 C.n = C.n + 10
state = 1 frame() check("nor while player 1 is using it", C.chest == nil) state = 0
do local n = 0 __pieces = { box_make = function() n = n + 1 end } from(13) frame() local far = n from(11) frame() check("its list is made ready only when there is one close", far == 0 and n == 1) __pieces = nil from(1) end
C.near = {} frame(CROSS) check("what is on the floor, if they face it more, goes first", C.chest and not C.chest.near and C.chest.close and C.chest.front == 1 and not b.box) C.near = nil
frame(CROSS) check("X opens it, with its lid and its sound", b.box and b.open and table.concat(lids, " ") == "Open OPEN" and rang("COMMON OPEN"))
check("and it starts at what is inside", row() == "o32" and b.box.list[1].s == "Handgun Ammo" and b.box.list[1].n == 40 and not b.box.list[1].full)
lids = {} from(2) frame() check("a step away it stays", b.box ~= nil) from(2.7) frame() check("walking away closes it", not b.box and not b.open and table.concat(lids, " ") == "Close CLOSE" and rang("COMMON CLOSE"))
from(1) enter() rung, lids = {}, {} tap(CIRCLE) check("Circle closes it", not b.box and not b.open and lids[1] == "Close" and rang("COMMON CLOSE"))
frame(CROSS) check("not again at once", not b.box) C.n = C.n + 30 frame(CROSS) check("but a moment later", b.box ~= nil)
lids = {} state = 1 frame() check("if player 1 uses it, theirs closes and the lid is left to them", not b.box and not b.open and #lids == 0) state = 0
enter() C.menu = true frame() check("also when the game stops", not b.box and not b.open) C.menu = nil
enter() gone = true lids = {} frame() check("or when that place is no longer there", not b.box and #lids == 0) gone = false
enter() C.bag_keys(512, 512) check("or to aim", not b.box and not b.open)
enter() lids = {} C.bag_close() C.bag_close() check("and its lid moves once", not b.box and #lids == 2)
C.n = C.n + 60 tap(TRIANGLE) check("Triangle opens only their things", b.open and not b.box) tap(CIRCLE)

------------------------------------------------ the kind a state machine opens
machine = true
begin(6, { id = 32, n = 40 }) frame() check("the other kind of box is found too, with the X on its lid", C.chest and C.chest.near and C.chest.y == 0.85)
frame(CROSS) check("and opens, without moving a lid it does not know how to move", b.box and b.open and #lids == 0 and row() == "o32" and rang("COMMON OPEN"))
to("o32") tap(CROSS, CROSS) check("what comes out is what the game keeps", text() == "" and b.left[32] ~= nil)
tap(CIRCLE) check("and closes", not b.box and #lids == 0) C.n = C.n + 60
state = 1 frame() check("nor with this one while player 1 has a box open, or picks something up", C.chest == nil) state = 0
enter() check("later it does", b.box ~= nil) state = 1 frame() check("and it closes if player 1 opens one", not b.box) state = 0
motions = { "sm49_200_idle", "sm49_200_Box_Open", "sm49_200_Box_Close" } begin(6) enter() check("its lid opens with its own motion", b.box and lids[1] == "sm49_200_Box_Open" and #lids == 1) tap(CIRCLE) check("and closes", lids[2] == "sm49_200_Box_Close")
motions = { "sm49_200_Box_Open" } begin(6) enter() tap(CIRCLE) check("one that could not be closed again stays still", #lids == 0) motions = {}
states = { OPEN = true, CLOSE = true } begin(6) enter() tap(CIRCLE) check("or with the states of its body", table.concat(lids, " ") == "state OPEN state CLOSE") states = {}
bodiless = true begin(6) frame() check("without a body there is nothing to open", C.chest == nil) bodiless = false C.n = C.n + 60 frame() check("until it arrives", C.chest and C.chest.near)
bodiless = true begin(6) for _ = 1, 8 do C.n = C.n + 60 frame() end check("one of a place that is not loaded has a control, but there is nothing where it is", C.chest == nil)
for _, k in ipairs({ "via.render.Mesh", N .. "escape.gimmick.action.EsGimmickItemLocker" }) do itself = k begin(6) enter() check("unless it is its own body (" .. k:match("%w+$") .. ")", b.box ~= nil) tap(CIRCLE) end
bodiless, itself = false, nil C.n = C.n + 60 frame()
begin(3, { id = 31, n = 9 }) control.f.StorageItems, control.f.StorageItems2nd, second = nil, store, true enter() check("Carlos has a list of his own in his part of the game", row() == "o31") tap(CIRCLE)
begin(6) shell.m.getCommonCenterPos = function() return { x = 0.3, y = 0, z = 1.1 } end C.n = C.n + 60 begin(6) frame() check("the X goes over what is seen of it", C.chest.x == 0.3 and C.chest.z == 1.1 and math.abs(C.chest.y - 0.4) < 1e-9)
shell.m.getCommonCenterPos = function() return { x = away.x, y = away.y + 0.45, z = away.z } end

------------------------------------------------ with something on the floor next to it
do
    local taken, on = nil, {}
    local function lies(id, x, z)                       -- an item of the scene
        local behind = thing({ m = { get_AccessItemCallback = function() return nil end, checkEnableItemPick = function() return true end, vanishItemAndSave = function() taken = id end, setCleared = function() end, isItemSet = function() return false end } })
        local o = thing({ f = { Type = id, Count = 5, WeaponType = 0, AdditionalItemId = 0 } })
        o.m = { get_Valid = function() return taken ~= id end, get_Position = function() return { x = x, y = 0, z = z } end, get_ItemPositionsBehavior = function() return behind end, get_ColliderSleep = function() return false end,
            get_GameObject = function() return body end, unregisterSetItem = function() end }
        return o
    end
    local was = _G.native                               -- the one coop.lua looks for items with
    _G.native = function() return { call = function() return { get_elements = function() return on end } end } end
    local function press(...)                           -- some frames as the game runs them: first the items and then the box; X on the last one
        on, taken, C.note, C.chest = { ... }, nil, nil, nil
        C.n = C.n + 60
        for i = 1, 4 do local k = i == 4 and CROSS or 0 C.n = C.n + 1 C.tap = k C.items(k) C.box.step() C.tap = 0 end
    end
    begin(6, { id = 32, n = 40 })
    press(lies(90, 0.2, 0.7)) check("next to the box, what is for player 1 does not get in the way", b.box ~= nil and not C.note and not taken) tap(CIRCLE)
    from(5) press(lies(90, 0.2, -3.4)) check("away from it, it says who has to take it", not b.box and C.note and C.note.s == "JILL HAS TO TAKE IT") from(1)
    press(lies(32, 0.9, 0.9)) check("something of theirs to one side: the box they face goes first", b.box ~= nil and not taken) tap(CIRCLE)
    spot.x, spot.z = 0.5, 0.2 press(lies(32, 0.5, 1)) check("if they face it more than the box, the item", not b.box and taken == 32)
    check("and the box shows only a mark meanwhile", C.chest == nil or not C.chest.near)
    spot.x, spot.z = 0, 0 _G.native = was
end
machine = false

------------------------------------------------ taking out
begin(6, { id = 32, n = 40 }, { id = 90, n = 1 }, { id = 2, n = 1 }, { ty = 11, n = 3, parts = 256 }, { id = 50, n = 1 })
b.left = { [31] = 60 } b.gone[11] = 2 b.rearm() enter()
local q = to("o32") tap(CROSS) local m = b.menu.list
check("a single order, with how many", #m == 1 and m[1][1] == "Take out" and m[1][2] == "box" and m[1].pic == 9 and m[1].most == 40 and m[1].num == 40)
tap(LEFT, LEFT, LEFT) rung = {} tap(CROSS) check("37 of the 40", text() == "32x3 90x1 2x1 w11x3+256 50x1" and carried() == "31x60 32x37" and rang("ITEMCOMMAND DECIDE 16 32") and not b.mode)
check("and the list shows what is left", b.box.list[1].n == 3 and row() == "o32")
tap(CROSS, CROSS) check("all of it: what comes after moves up", text() == "90x1 2x1 w11x3+256 50x1" and carried() == "31x60 32x40")
check("the cursor stays where it was", b.box.at == 1 and row() == "o90")
check("what the story needs is for player 1", C.box.why(b.box.list[1]) == "Jill has to take it out.") rung = {} tap(CROSS) check("and has no menu", not b.mode and rang("ITEMGRID ERROR") and text():sub(1, 4) == "90x1")
to("o2") tap(CROSS) check("one thing: no amount", not b.menu.list[1].most) tap(CROSS) check("a herb", text() == "90x1 w11x3+256 50x1" and cures() == "2")
to("a11") check("a weapon, with the size and the rounds it has", b.box.list[2].wide and b.box.list[2].n == 3 and not b.box.list[2].hide) tap(CROSS) check("no amount either", not b.menu.list[1].most) tap(CROSS)
check("with its rounds and its parts", text() == "90x1 50x1" and weapons() == "21 3 11" and b.mag[11] == 3 and b.parts[11] == 256 and b.gifts[11] and not b.gone[11])
to("o50") tap(CROSS, CROSS) check("and what can be mixed", text() == "90x1" and b.left[50] == 1)
begin(6, { ty = 21, n = 30 }, { ty = 1, n = 12 }, { ty = 47, n = 1 }) enter()
check("one they already have and one they cannot use stay", C.box.why(b.box.list[1]) == "Carlos already has one." and C.box.why(b.box.list[2]) == "Carlos cannot use this weapon." and C.box.why(b.box.list[3]) == "Carlos cannot use this weapon.")
check("a knife has no number", b.box.list[3].hide and not b.box.list[2].hide)
begin(4, { id = 32, n = 40 }, { id = 31, n = 9 }) enter() to("o31") tap(CROSS) places[2].m.setBlank() rung = {} tap(CROSS)
check("if it is no longer there, nothing is made up", b.left[31] == 30 and text() == "32x40" and rang("ITEMCOMMAND ERROR") and #b.box.list == 1 and row() == "o32")
tap(CROSS) for _, o in ipairs(places) do o.m.setBlank = function() end end rung = {} tap(CROSS) check("nor if the box does not let go of it", b.left[32] == 30 and rang("ITEMCOMMAND ERROR"))
begin(4, { id = 32, n = 40 }) enter() tap(CROSS) state = 1 rung = {} tap(CROSS) check("nor while player 1 uses it", text() == "32x40" and rang("ITEMCOMMAND ERROR")) state = 0

------------------------------------------------ putting in
begin(5, { id = 32, n = 40 }, { ty = 21, n = 30 }) b.left = { [32] = 100 } b.heal = { { id = 2, v = 400 }, { id = 2, v = 400 } } b.left[50] = 2 enter()
mine("o32")
tap(CROSS) m = b.menu.list check("the order is to store, and starts with what goes in one place", #m == 1 and m[1][1] == "Store" and m[1].most == 100 and m[1].num == 60)
m[1].num = 100 rung = {} tap(CROSS) check("first where there is some, and then in free places", text() == "32x60 w21x30 32x60 32x20" and (b.left[32] or 0) == 0 and rang("ITEMCOMMAND DECIDE 15 32"))
to("o2") tap(CROSS) check("a herb: one", not b.menu.list[1].most) tap(CROSS) check("goes in, and the other stays", text() == "32x60 w21x30 32x60 32x20 2x1" and cures() == "2")
mine("o50")
tap(CROSS) rung = {} tap(CROSS) check("with no room, it says so and nothing is lost", b.left[50] == 2 and C.note.s == "THE ITEM BOX IS FULL" and rang("ITEMCOMMAND ERROR") and not b.mode)
begin(3, { id = 32, n = 50 }, { id = 2, n = 1 }, { id = 3, n = 1 }) b.left = { [32] = 100 } enter() mine("o32")
tap(CROSS, CROSS) check("only what fits goes in", text() == "32x60 2x1 3x1" and b.left[32] == 90)
begin(4) b.left = { [32] = 990 } b.saved = { [32] = 10 } enter() check("empty: it starts at their things", b.box and not b.box.at and #b.box.list == 0)
to("o32") tap(CROSS) check("with infinite ammo, a normal amount", b.menu.list[1].num == 60) tap(CROSS) check("the real count goes down, never below zero", b.saved[32] == 0 and b.left[32] == 930 and text() == "32x60") b.saved = nil

------------------------------------------------ weapons and grenades, putting them in
begin(5) b.mag[11], b.parts[11] = 4, 256 enter()
q = to("a11") tap(CROSS, CROSS) check("a weapon goes in with its rounds and its parts", text() == "w11x4+256" and weapons() == "21 3" and b.gone[11] == 2 and rang("COMMON OPEN", "ITEMGRID DECIDE 0 11", "ITEMCOMMAND DECIDE 15 11"))
box = { 11 } C.p2 = player(0) C.share.step() check("and stays in it the next time they arrive", b.gone[11] == 2)
TABLE[2][4] = { w = 3, r = 4 } q = to("a3") check("nothing to say of one that player 1 can use", not C.box.why(q) and not C.box.where(q)) tap(CROSS) rung = {} tap(CROSS)
check("one that is not in their hands goes at once", text() == "w11x4+256 w3x15" and weapons() == "21" and #b.shelf == 0 and rang("ITEMCOMMAND DECIDE 15 3"))
q = to("a21") check("the last one stays with them", C.box.why(q) == "Carlos needs at least one weapon.") rung = {} tap(CROSS) check("and has no menu", not b.mode and rang("ITEMGRID ERROR") and weapons() == "21") TABLE[2][4] = nil
begin(5) enter() q = to("a21") C.picked = nil tap(CROSS) rung = {} tap(CROSS)
check("the one in their hands: they take another one first", C.picked == 3 and text() == "" and C.share.wait ~= nil and rang()) tap(CROSS, CROSS) check("and meanwhile it is not asked for twice", text() == "" and rang("ITEMGRID DECIDE 0 21", "ITEMCOMMAND ERROR"))
C.bag_close() gun.ty, gun.k = 3, 2 for _ = 1, 25 do C.n = C.n + 1 C.share.step() end check("then it goes in, even with the list closed by then", text() == "w21x15" and weapons() == "3 11" and not C.share.wait and not b.box)
begin(5) C.loading = true enter() to("a11") rung = {} tap(CROSS, CROSS) check("not while reloading", text() == "" and rang("ITEMGRID DECIDE 0 11", "ITEMCOMMAND ERROR")) C.loading = nil
local plain = { TABLE[0], TABLE[2] }
TABLE[0], TABLE[2] = { { w = 21, r = 1 }, { w = 3, r = 2 }, { w = 46, r = 5 }, { w = 65, r = 6 } }, { { w = 21, r = 1 }, { w = 1, r = 2 }, { w = 47, r = 5 }, { w = 65, r = 6 } }
begin(3, { ty = 65, n = 2 }) b.stack(65, 5) enter()
b.box.at = nil check("grenades can always go, and player 1 sees them", C.box.why({ arm = true, ty = 65 }) == nil and C.box.where({ arm = true, ty = 65 }) == nil)
mine("a65")
tap(CROSS) check("grenades: how many", b.menu.list[1].most == 7 and b.menu.list[1].num == 3) b.menu.list[1].num = 5 tap(CROSS) check("they join the ones there, up to what fits in a place", text() == "w65x3 w65x3 w65x1" and b.mag[65] == 2)
b.box.at = 1 tap(CROSS) check("and out again", b.menu.list[1][1] == "Take out" and b.menu.list[1].most == 3) tap(LEFT, CROSS) check("two of the three", text() == "w65x1 w65x3 w65x1" and b.mag[65] == 4)
tap(CROSS) check("the last of a place, without an amount", not b.menu.list[1].most) tap(CROSS) check("its place is free", text() == "w65x3 w65x1" and b.mag[65] == 5)
begin(3) b.stack(65, 2) enter() mine("a46") tap(CROSS, CROSS) check("the knife too: it waits for them", aside() == "w46x1" and weapons() == "21 3 65") check("without a number, and without taking a place", row() == nil and b.box.list[1].hide and text() == "")
mine("a3") tap(CROSS, CROSS) q = mine("a21") check("with grenades alone they would be left with nothing", weapons() == "21 65" and C.box.why(q) == "Carlos needs at least one weapon.")
TABLE[0], TABLE[2] = plain[1], plain[2]

------------------------------------------------ player 2's side of it: weapons player 1 has no use for, or has already
begin(2, { id = 32, n = 60 }, { id = 2, n = 1 }) b.mag[3] = 6 enter()
q = to("a3") check("one player 1 cannot use goes in, and it says who will find it", not C.box.why(q) and C.box.where(q) == "Only Carlos will find it here.")
rung = {} tap(CROSS, CROSS) check("even with the box full: it is not in the list of the game", aside() == "w3x6" and text() == "32x60 2x1" and weapons() == "21 11" and b.gone[3] == -1 and not C.note and rang("ITEMGRID DECIDE 0 3", "ITEMCOMMAND DECIDE 15 3"))
check("and they see it after everything else", #b.box.list == 3 and b.box.list[3].key == "a3" and b.box.list[3].n == 6 and not b.box.list[3].why)
bag1.arm(0, 11, 5) b.parts[11], b.mag[11] = 256, 2 q = to("a11") check("also one player 1 has already", not C.box.why(q) and C.box.where(q) == "Only Carlos will find it here.") tap(CROSS, CROSS) check("with its rounds and its parts", aside() == "w3x6 w11x2+256" and weapons() == "21")
bag1.clear(0) bag1.slots[1].kind = 0
do
    C.keep() check("it is kept with their things", kept and #kept.shelf == 2 and table.concat(kept.shelf[2], " ") == "11 2 256")
    C.p2 = player(0) C.share.step() check("and there the next time they arrive", weapons() == "21" and b.gone[3] == -1 and b.gone[11] == -1)
    b = first_start() b.real = nil __box(C, { try = try, native = native, comp = component, addr = addr, single = single, obj = obj, free = function() return clear end, gun = function() return gun end })
    C.yaw, C.tap = 0, 0 check("also after closing the game", aside() == "w3x6 w11x2+256" and b.gone[3] == -1 and weapons() == "21")
    C.p2 = player(0) C.share.step() enter()
end
q = to("a3") tap(CROSS) check("out again, with the usual order", b.menu.list[1][1] == "Take out" and not b.menu.list[1].most) rung = {} tap(CROSS)
check("with what it had", aside() == "w11x2+256" and weapons() == "21 3" and b.mag[3] == 6 and not b.gone[3] and text() == "32x60 2x1" and rang("ITEMCOMMAND DECIDE 16 3"))
to("a11") tap(CROSS, CROSS) check("and the other one", aside() == "" and weapons() == "21 3 11" and b.mag[11] == 2 and b.parts[11] == 256 and #b.box.list == 2)
begin(4, { ty = 11, n = 7 }) enter() b.gone[11] = nil b.rearm() q = mine("a11") check("one like another that is inside: there cannot be two in the list", C.box.where(q) == "Only Carlos will find it here.") tap(CROSS, CROSS)
check("each one is where it was left", text() == "w11x7" and #b.shelf == 1 and b.box.list[1].key == "a11" and b.box.list[2].key == "a11") b.box.at = 1 tap(CROSS, CROSS)
check("one is taken, and the other says that they have it", text() == "" and #b.shelf == 1 and b.mag[11] == 7 and #b.box.list == 1 and b.box.at == 1 and C.box.why(b.box.list[1]) == "Carlos already has one.")
rung = {} tap(CROSS) check("so it stays", not b.mode and #b.shelf == 1 and rang("ITEMGRID ERROR"))
begin(5) enter() gun.ty, gun.k = 3, 2 q = to("a3") C.picked = nil tap(CROSS, CROSS) check("one in their hands: they take another one first here too", C.picked == 21 and #b.shelf == 0 and C.share.wait ~= nil)
gun.ty, gun.k = 21, 1 for _ = 1, 25 do C.n = C.n + 1 C.share.step() end check("and then it goes", aside() == "w3x15" and text() == "" and weapons() == "21 11")
begin(5) enter() to("a3") tap(CROSS, CROSS) local lost = table.remove(b.shelf) C.p2 = player(0) C.share.step() check("if it were not there any more, they have it back", lost[1] == 3 and weapons() == "21 3 11" and not b.gone[3])
begin(5) enter() to("a3") tap(CROSS, CROSS) C.type2 = 2 C.p2 = player(2) C.share.step() C.box.read() b.box.at = 1 check("another character sees it and cannot use it", C.box.why(b.box.list[1]) == "Jill cannot use this weapon." and b.gone[3] == -1) C.type2 = 0

------------------------------------------------ the left stick, with the box open
begin(20, { id = 31, n = 1 }, { id = 31, n = 2 }, { id = 31, n = 3 }, { id = 31, n = 4 })
local stick = { x = 0, y = 0 } C.pad = { call = function(_, k) assert(k == "get_AxisL") return stick end }
local function push(x, y, n) stick = { x = x, y = y } for _ = 1, n or 1 do C.n = C.n + 1 C.bag_keys(0, 0) end end
push(0, 1) enter() push(0, 1, 60) check("they arrive walking: the cursor waits until they let go", b.box.at == 1) push(0, 0) push(0, -1, 10) check("one push, one step", b.box.at == 2)
push(0, 0) push(0, 1, 10) check("and back", b.box.at == 1) push(0, 0) push(0, -0.5, 10) check("a brush is not a push", b.box.at == 1)
push(0, -0.9) push(0.7, -0.7, 5) check("a push that goes a bit to one side is still the same", b.box.at == 2) push(0, -0.45, 5) push(0, -0.9, 5) check("nor is it a new one if it loosens a little", b.box.at == 2)
push(0, -1, 200) check("held it goes on by itself, and stops at the end", b.box.at == 4) push(0, 0) push(0, -1) check("a new push goes round", b.box.at == 1) push(0, 0)
b.cur = 0 push(1, 0, 3) check("to the right, the slots", not b.box.at and b.cur == 0) push(1, 0, 200) check("held it goes along the row and stops at its edge", not b.box.at and (b.cur == 3 or b.grid[3] == "covered" and b.cur == 2)) push(0, 0) push(1, 0) check("with a new push, the list again", b.box.at == 1) push(0, 0)
b.box.at = nil b.cur = 0 push(0, -1, 200) check("down, to the last row", not b.box.at and b.cur >= b.total - 4) push(0, 1, 200) check("and up, to the first", b.cur < 4) push(0, 0)
b.cur = 0 push(1, 0) push(0.2, -0.9) check("changing direction is a new push", b.cur > 4 and b.cur < 8) push(0, 0)
b.box.at = 4 tap(CROSS) push(-1, 0, 5) push(0, 0) check("in the menu it changes how many", b.mode == "menu" and b.menu.list[1].num == 3) tap(CIRCLE)
b.box.at = 1 C.bag_keys(0, 0) stick = { x = 0, y = -1 } C.n = C.n + 1 C.bag_keys(UP, UP) check("with the D-pad pressed, the D-pad", b.box.at == 4) push(0, 0) tap(CIRCLE)
C.n = C.n + 60 tap(TRIANGLE) local was = b.cur push(0, 0) push(1, 0, 60) check("without the box it is for walking", b.open and not b.box and b.cur == was) push(0, 0) tap(CIRCLE) C.pad = nil

------------------------------------------------ the cursor
begin(20, { id = 31, n = 1 }, { id = 31, n = 2 }, { id = 31, n = 3 }, { id = 31, n = 4 }) enter()
tap(DOWN) check("down the list", b.box.at == 2 and rang("COMMON OPEN", "ITEMGRID CURSOR_UD")) tap(UP, UP) check("past the end it goes round", b.box.at == 4)
hold(UP, 200) check("held it goes on by itself, and stops at the end", b.box.at == 1) hold(DOWN, 200) check("also the other way", b.box.at == 4)
b.cur = 1 tap(LEFT) check("to the left, the slots: the last of the same row", not b.box.at and b.cur == 3 or b.grid[3] == "covered" and b.cur == 2) tap(RIGHT) check("and back to where it was in the list", b.box.at == 4)
tap(RIGHT) check("to the right, the first of the row", not b.box.at and b.cur == 0) tap(LEFT) check("and back", b.box.at == 4) tap(RIGHT, RIGHT) check("inside the slots it moves as usual", not b.box.at and b.cur > 0 and b.cur < 4)
tap(16) check("Triangle closes it", not b.box and not b.open)
begin(5) enter() b.cur = 3 if b.grid[3] == "covered" then b.cur = 2 end tap(RIGHT) check("with nothing inside, only the slots", not b.box.at and b.cur % 4 == 0)
tap(64) check("nothing is moved around while it is open", b.mode == nil)

------------------------------------------------ nothing is lost or made up
math.randomseed(11)
begin(9, { id = 32, n = 40 }, { id = 31, n = 60 }, { id = 2, n = 1 }, { id = 3, n = 1 }, { id = 33, n = 12 }) enter()
local function total(id)
    local n = b.left[id] or 0
    for _, h in ipairs(b.heal) do if h.id == id then n = n + 1 end end
    for _, o in ipairs(places) do local d = o.f.DefaultItem.f if d.ItemId == id then n = n + d.Count end end
    return n
end
local function guns() local n = #gun.list + #b.shelf for _, o in ipairs(places) do if o.f.DefaultItem.f.WeaponId > 0 then n = n + 1 end end return n end
local want, fine, moves_done, sides = {}, true, 0, 0 for _, id in ipairs({ 31, 32, 33, 2, 3 }) do want[id] = total(id) end local armed = guns()
for _ = 1, 4000 do
    if not b.box then b.open = nil enter() end
    tap(({ UP, DOWN, LEFT, RIGHT })[math.random(4)])
    local before = text() .. aside()
    if math.random(3) == 1 then tap(CROSS) if b.mode then if b.menu.list[1].most then b.menu.list[1].num = math.random(b.menu.list[1].most) end tap(CROSS) end end
    settle()
    if text() .. aside() ~= before then moves_done = moves_done + 1 end
    sides = max(sides, #b.shelf)
    for id, n in pairs(want) do fine = fine and total(id) == n end
    fine = fine and guns() == armed and #gun.list > 0 and not text():find("%-")
end
check("four thousand steps with things going in and out: all of it is still somewhere, once (" .. moves_done .. " moves, up to " .. sides .. " on their side)", fine and moves_done > 400 and sides >= 1)

------------------------------------------------ how it looks
begin(30, { id = 32, n = 60 }, { id = 90, n = 1 }, { ty = 11, n = 3 }, { ty = 47, n = 1 }) for i = 5, 14 do places[i] = item({ id = 31, n = i }) end enter()
local words, view, slots_v = {}, nil, nil
hud = { WHITE = 0xFFFFFF, tone = function() return 0 end, words = function(s) words[s] = true end, wide = function(s) return #s * 10 end, mark = function() end, button = function() words["(X)"] = true end, ring = function() end, square = function() words["(square)"] = true end }
draw = { filled_rect = function() end, icon = function(k, id) words["icon " .. id] = true end, ellipse = function() words.dot = true end }
__draw = { off = true, icons = true }
C.menu, C.down = nil, nil
C.bag_draw() check("drawn here: the title, the things and the help", words["ITEM BOX"] and words["INVENTORY"] and words["Handgun Ammo"] and words["M3 Shotgun"] and words["icon 11"] and words["Choose what to take out."] and words["Confirm"] and words["Close"] and not words["(square)"])
check("with nine rows in sight", b.box.shape.n == 9 and b.box.top == 0) tap(UP) C.bag_draw() check("the list follows the cursor", b.box.at == 14 and b.box.top == 5) tap(DOWN) C.bag_draw() check("both ways", b.box.at == 1 and b.box.top == 0)
to("o90") words = {} C.bag_draw() check("what stays says why", words["Jill has to take it out."])
to("a3") words = {} C.bag_draw() check("also among their things", words["Only Carlos will find it here."]) to("a11") b.box.at = nil b.left[33] = 8 tap(0) mine("o33") words = {} C.bag_draw() check("and what can go, how", words["Choose what to store."])
__pieces = { vital = function() return true end, caption = function() return true end, guide = function() return true end, quick = function() error("the D-pad does not go with the list") end, slots = function(v) slots_v = v return true end, commands = function() return true end,
    box_rows = function() return { n = 7, x = 486, y = 153, w = 440, h = 80 } end, box = function(v) view = v return true end }
b.box.at = 9 C.bag_draw() check("with the game's own list: as many rows as fit in it", #view.list == 7 and view.at == 7 and b.box.top == 2 and not view.lock and slots_v.cursor == nil)
tap(CROSS) C.bag_draw() check("its menu goes over the slots, next to the row", view.lock and slots_v.menu and slots_v.spot[1] == 282 and slots_v.spot[2] == 153 + 6.5 * 80) tap(CIRCLE)
local spots = {}
for c = 0, 3 do b.box.at = nil b.cur = c b.mode, b.menu = "menu", { list = { { "Store", "box" } }, at = 1 } C.bag_draw() spots[c] = slots_v.spot end b.mode = nil
local inside_ok = true for c, s in pairs(spots) do inside_ok = inside_ok and s[1] - 24 > 0 and s[1] + 196 < 486 end check("and that of a slot fits before the list", inside_ok)
b.cur = 0 C.bag_draw() check("with the cursor among the slots", slots_v.cursor == 0 and view.at == nil)
tap(CIRCLE) __pieces = nil
cam = { c = { call = function(_, k) return k == "get_FOV" and 60 or true end } } C.view2 = { x = 0, y = 1.6, z = -2, fx = 0, fy = 0, fz = 1 } b.got = nil C.share.notice = function() end
C.n = C.n + 60 frame() words = {} C.bag_draw() check("next to it, the X", words["(X)"]) from(3) frame() words = {} C.bag_draw() check("and from a few steps away, the mark", words.dot and not words["(X)"])
print(string.format("%d good, %d bad", good, bad)) os.exit(bad == 0 and 0 or 1)
