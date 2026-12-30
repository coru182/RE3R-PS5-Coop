-- Parts of ingame/playable.lua against pretend objects: which character player 2 gets, and the weapons and ammunition in its own
-- inventory, which follow what player 2 has. How it comes and goes is checked in the simulated game (tests/sim_playable.lua).
local src = io.open("ingame/playable.lua"):read("a")
local function cut(from, to) local a = assert(src:find(from, 1, true), from) return src:sub(a, assert(src:find(to, a, true), to) - 1) end
local good, bad = 0, 0
local function check(s, ok) if ok then good = good + 1 print("OK  " .. s) else bad = bad + 1 print("FAIL " .. s) end end

------------------------------------------------ which character
local FROM = "local C, H, R, told, single, each, obj = ...\n" .. cut("local function candidates()", "local function show(c, on)") .. "\nreturn candidates"
local function pick(mine, list)
    local prefabs, lines = {}, 0
    for i, e in ipairs(list) do prefabs[i] = { add_ref = function(o) return o end, call = function(_, k) return k == "get_RoleType" and e[2] or k == "get_SurvivorType" and e[1] or k == "get_Status" and 3 or { call = function() return e[3] end } end } end
    local R = {}
    local f = assert(load(FROM))({ p1 = { call = function() return mine end } }, { codes = { [0] = 0, [2] = 2000, [6] = 4000 } }, R, function() lines = lines + 1 end, function() return { call = function() return prefabs end } end,
        function(l, g) for _, v in ipairs(l) do g(v) end end, function(o) return o end)
    local out = f()
    local text = {}
    for i, e in ipairs(out) do text[i] = e.ty .. " " .. e.path end
    return table.concat(text, ", "), f, function() return lines end
end
local ALL = { { 0, 1, "pl0000" }, { 2, 1, "pl2000" }, { 6, 1, "pl4000" }, { 0, 2, "npc0000" }, { 2, 2, "npc2000" } }
check("with Jill, Carlos goes first and Jill never", pick(2, ALL) == "0 pl0000, 6 pl4000")
check("with Carlos, Jill goes first and Carlos never", pick(0, ALL) == "2 pl2000, 6 pl4000")
check("if the game does not list him, his file", pick(2, { { 2, 1, "chara/pl2000" } }) == "0 chara/pl0000")
check("companions are not playable", pick(2, { { 0, 2, "npc0000" } }) == "")
local _, again, lines = pick(2, ALL)
local before = lines() again() check("the whole list goes to the log only once", before == 5 and lines() == 8)

------------------------------------------------ their weapons
local GUNS = "local C, H, R, X, N, sdk, told, note, floor, max, min = ...\n" .. cut("local GUN = ", "local function hands()"):gsub("local function balance%(%)", "function R.balance()") .. "\nreturn stock"
local slots, asked, said = {}, {}, nil
local function blank(i) return slots[i] == nil end
local inv = { call = function(_, k, ...)
    local a, weapon = { ... }, k:find("WeaponType", 1, true) ~= nil
    k = k:match("^[^(]+")
    if k == "getSlot" then
        local s = slots[a[1]]
        return s and { call = function(_, f, n)
            if f == "get_IsBlank" then return false elseif f == "get_Number" then return s.n elseif f == "get_ItemID" then return s.id or 0 elseif f == "get_MaxNumber" then return 60
            elseif f == "add" then s.n = math.min(60, s.n + n) elseif f == "reduce" then s.n = s.n - n if s.id and s.n <= 0 then slots[a[1]] = nil end end
        end } or { call = function() return true end }
    elseif k == "removeSlot" then local had = not blank(a[1]) slots[a[1]] = nil return had
    elseif k == "setSlot" then
        if weapon then assert(blank(a[1]), "the place was taken") slots[a[1]] = { ty = a[2], parts = a[3], bullet = a[4], n = a[5] } return true end
        slots[a[1]] = { id = a[2], n = a[3] } return true
    elseif k == "equipSlot" then asked[#asked + 1] = slots[a[1]].ty return true end
end }
local sdk = { create_instance = function() local o = {} o.add_ref = function() return o end o.call = function() end return o end }
local KINDS = { [21] = { 32 }, [22] = { 32 }, [3] = { 31 }, [4] = { 31 }, [7] = { 31 }, [11] = { 33 }, [31] = { 34 }, [32] = { 34 } }
local gun = {}
local bag = { mag = {}, size = {}, left = { [31] = 200, [32] = 15 }, parts = {}, kinds_of = function(ty) return KINDS[ty] end }
function bag.meet(ty) if not bag.size[ty] then bag.size[ty], bag.mag[ty] = 15, 15 end end
local C, R = { bag = bag, T = function(en) return en end }, { bag = inv }
local stock = assert(load(GUNS))(C, { gun = function() return gun end }, R, { run = function(f) return f() end }, "offline.", sdk, function(s) said = s end, function(s) C.note = s end, math.floor, math.max, math.min)
local function armed() local t = {} for i = 0, 19 do if slots[i] and slots[i].ty then t[#t + 1] = i .. ":" .. slots[i].ty end end return table.concat(t, " ") end
local function shells() local t = {} for i = 0, 19 do if slots[i] and slots[i].id then t[#t + 1] = i .. ":" .. slots[i].id .. "x" .. slots[i].n end end return table.concat(t, " ") end
slots[0], slots[5] = { ty = 1, n = 3 }, { id = 9, n = 2 }      -- what the character brings from the story
gun.list = { { w = 21 }, { w = 22 }, { w = 3 }, { w = 4 }, { w = 7 }, { w = 11 }, { w = 31 }, { w = 32 } }
stock() R.balance()
check("what it brings goes away, and their weapons come in", armed() == "0:21 2:22 4:3 6:4 8:7 10:11 12:31 14:32")
check("with the ammunition they have, one kind in each place", shells() == "16:32x15 17:31x20")
R.balance() R.balance() check("up to what fits in one place", slots[17].n == 60 and R.most(31) == 60 and R.most(99) == 60)
slots[4].n = 9 slots[17].n = 54 R.balance() check("firing and reloading reach player 2's inventory", bag.mag[3] == 9 and bag.left[31] == 194)
R.pick(3) check("asking for one by its place in the list", asked[#asked] == 3)
-- one goes to player 1
gun.list = { { w = 21 }, { w = 22 }, { w = 3 }, { w = 4 }, { w = 7 }, { w = 31 }, { w = 32 } } bag.mag[11], bag.size[11] = nil, nil
R.balance() check("one that is given away leaves", armed() == "0:21 2:22 4:3 6:4 8:7 12:31 14:32" and said:find("11 out true", 1, true) ~= nil)
R.pick(6) check("the list moved, and it still asks for the right one", asked[#asked] == 31)
local n = #asked R.pick(9) check("one that is not in the list is not asked for", #asked == n)
R.balance() check("without change, nothing is touched", armed() == "0:21 2:22 4:3 6:4 8:7 12:31 14:32")
-- and comes back
bag.parts[11] = 256 bag.meet(11) bag.mag[11] = 4 gun.list = { { w = 21 }, { w = 22 }, { w = 3 }, { w = 4 }, { w = 7 }, { w = 11 }, { w = 31 }, { w = 32 } }
R.balance() check("one that is received comes in where there is room, with its rounds and parts", armed() == "0:21 2:22 4:3 6:4 8:7 10:11 12:31 14:32" and slots[10].n == 4 and slots[10].parts == 256 and bag.mag[11] == 4)
bag.left[33] = 7 R.balance() check("its ammunition has its place", shells():find("18:33x7", 1, true) ~= nil)
bag.left[33] = 2 R.balance() check("ammunition given to player 1 leaves too", slots[18].n == 2 and bag.left[33] == 2)
gun.list = { { w = 3 } } R.balance() check("down to one", armed() == "4:3" and bag.mag[3] == 9)
R.pick(1) check("and that one can be asked for", asked[#asked] == 3)
print(string.format("%d good, %d bad", good, bad)) os.exit(bad == 0 and 0 or 1)
