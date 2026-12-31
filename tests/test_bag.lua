-- Player 2's inventory: that each thing stays in its slot, moving, combining, and assigning or clearing shortcuts. The code
-- is taken from coop.lua as it is; what is around it is pretend.
local src=io.open("ingame/coop.lua"):read("a"):gsub("C%.T%(","__T(")
function __T(en,es) return es or en end
local function cut(a,b) local i=src:find(a,1,true) local j=src:find(b,i,true) return src:sub(i,j-1) end
draw,imgui={},{} Vector2f={new=function(x,y) return {x=x,y=y} end}
N="offline." log={info=function() end} local fr re={on_frame=function(f) fr=f end} sdk={hook=function() end,find_type_definition=function() return {get_method=function() end} end}
dofile("ingame/draw.lua") __draw.off=true
floor,max,min,abs,sqrt,sin,cos,pi=math.floor,math.max,math.min,math.abs,math.sqrt,math.sin,math.cos,math.pi
local rung={} C={n=0,thrown={[65]=true,[66]=true},gifts={[48]=true},knife=9,name1="JILL",name2="CARLOS",yaw=0,chime=function(m,what,kind,a,b) rung[#rung+1]=m:gsub("INVENTORY_","").." "..what..(kind and " "..kind or "")..(a and " "..a.id or "")..(b and "+"..b.id or "") end} RAISE=100 life={now=1200,full=1200} C.note=nil obj=function() end
assert(load(cut("local hud = {}","---------------------------------------------------------------- passages with an animation"):gsub("^local ","")))()
B={UP=1,DOWN=2,LEFT=4,RIGHT=8,TRIANGLE=16,SQUARE=64,L2=512,R2=2048} RELOAD=8
local nm={[1]="CQBR Assault Rifle",[2]="Infinite CQBR",[3]="G18 Handgun",[4]="Samurai Edge",[5]="Infinite MUP",[6]="M3 Shotgun",[7]=".44 AE Lightning Hawk",[8]="RAI-DEN"}
local it={[31]="Assault Rifle Ammo",[32]="Handgun Ammo",[33]="Shotgun Shells",[34]="MAG Ammo",[2]="Green Herb",[3]="First Aid Spray"}
local K={{31},{31},{32},{32},{32},{33},{34},{}}
gun={ok=true,ty=6,cat=1,list={}} for i=1,8 do gun.list[i]={w=i} end
C.p2={call=function(_,m) return false end} C.tr2={call=function() return {x=0,y=0,z=0} end}
local im={call=function(_,m,a) return m=="getMainWeaponBulletIDList" and K[a] or m=="getItemName" and it[a] or m=="getWeaponName" and nm[a] or m:find("Detail") and "A semi-automatic shotgun that packs a serious punch at close range.\r\nCan be loaded with up to <b>4</b> shells, and has seen use by law enforcement all over the world." or nil end}
sdk={hook=function() end,typeof=function() end,to_int64=function(v) return v end,find_type_definition=function() return {get_method=function(_,m) return m=="isFatWeapon" and {call=function(_,_,i) return i<3 or i==6 or i==8 end} or {call=function() return false end} end} end}
single=function(n) return n=="EquipmentManager" and {call=function() return {call=function(_,m) return m~="getInfinity" and 15 end} end} or im end
each=function(l,f) for _,v in ipairs(l) do f(v) end end thread={} native=function() end addr=function() end moves=function() return "" end free_part=function() return 1 end WT={get_method=function() return {call=function() return 0 end} end} cam={}
assert(load(cut("C.bag_setup = function()",'re.on_pre_application_entry("UpdateBehavior"')))()
local b=C.bag b.mag[7]=0
b.heal = { { v = 1, id = 2 }, { v = 1, id = 2 }, { v = 2, id = 3 } }
local ok, all = true, 0
local function check(v, s) all = all + 1 if not v then ok = false end print((v and "OK  " or "FAIL ") .. s) end
local UP, DOWN, LEFT, RIGHT, SQUARE, CROSS, CIRCLE = 1, 2, 4, 8, 64, 32, 128
local function tap(...) for _, k in ipairs({ ... }) do C.n = C.n + 1 C.bag_keys(0, 0) C.bag_keys(k, k) end end
local function at(i) local q = b.grid[i] return type(q) == "table" and q.uid or q end
local function go(i) for _ = 1, 40 do if b.cur == i then return end tap(b.cur // 4 ~= i // 4 and DOWN or RIGHT) end error("could not reach " .. i) end
local function sane()                               -- nothing lost or repeated, and nothing big cut in two
    local n = 0
    for i = 0, b.total - 1 do local q = b.grid[i]
        if type(q) == "table" then n = n + 1 if b.where[q.uid] ~= i or q.wide and (i % 4 == 3 or b.grid[i + 1] ~= "covered") then return end end end
    return n
end
local function rang(...) local want, got = table.concat({ ... }, ", "), table.concat(rung, ", ") rung = {} if want ~= got then print("     sounds: " .. got) end return want == got end
tap(16) check(rang("COMMON OPEN"), "it opens with the sound of player 1's")
local n = sane()
check(n and n >= 11 and b.total % 4 == 0, "everything fits in the grid")
local first = b.where["a3#1"]
go(first) tap(SQUARE) check(b.mode == "move" and b.from == first, "Square grabs the selected one")
local herb = b.where["o2#1"] go(herb) tap(CIRCLE) check(b.mode == nil and at(first) == "a3#1" and b.cur == first, "Circle leaves it where it was")
tap(SQUARE) go(herb) tap(CROSS) check(b.mode == nil and at(herb) == "a3#1" and at(first) == "o2#1" and sane() == n, "X swaps it with what was there")
tap(16) tap(16) check(at(herb) == "a3#1" and at(first) == "o2#1", "and it is still there when opened again")
local big, small = b.where["a1#1"], b.where["a4#1"]
go(big) tap(SQUARE) go(small) tap(CROSS) check(sane() == n, "a big one over a small one: nothing is lost or cut")
if b.mode then tap(CIRCLE) end
math.randomseed(7)
local good = true
for _ = 1, 3000 do
    local i, j = math.random(0, b.total - 1), math.random(0, b.total - 1)
    if type(b.grid[i]) == "table" and b.grid[j] ~= "covered" then go(i) tap(SQUARE) go(j) tap(CROSS) if b.mode then tap(CIRCLE) end good = good and sane() == n end
end
check(good, "three thousand random moves, without losing or repeating anything")
local two = b.where["o2#2"] life.now = 600 go(b.where["o2#1"]) tap(CROSS)
check(b.mode == "menu", "X opens the menu") tap(CROSS, 0)
check(life.now > 600 and b.where["o2#2"] == nil and at(two) == "o2#1", "using a plant, the other one keeps its place")
go(b.where["a4#1"]) tap(CROSS) for i, m in ipairs(b.menu.list) do if m[2] == "pad" then b.menu.at = i end end tap(CROSS)
check(b.mode == "pad" and b.pads[4] == "a4" and b.to == 4, "assigning starts at the arrow it already has")
tap(CROSS) check(b.pads[4] == nil and b.mode == nil, "choosing the same one clears it")
tap(CROSS) for i, m in ipairs(b.menu.list) do if m[2] == "pad" then b.menu.at = i end end tap(CROSS, UP, CROSS)
check(b.pads[1] == "a4" and b.done == 1, "and on another one it is assigned")
-- each thing sounds like in player 1's inventory
local function pick(what) for i, m in ipairs(b.menu.list) do if m[2] == what then b.menu.at = i end end end
local pistol, ammo, rifle = b.where["a4#1"], b.where["o32#1"] or b.where["o31#1"], b.where["a7#1"]
go(pistol) rung = {}
tap(RIGHT, LEFT, DOWN, UP) check(rang("ITEMGRID CURSOR_LR", "ITEMGRID CURSOR_LR", "ITEMGRID CURSOR_UD", "ITEMGRID CURSOR_UD"), "sound: moving around")
tap(CROSS, DOWN, CIRCLE) check(rang("ITEMGRID DECIDE 0 4", "ITEMCOMMAND CURSOR_UD", "ITEMCOMMAND CANCEL"), "sound: the menu of a thing")
tap(CROSS) pick("pad") tap(CROSS, LEFT, DOWN, CIRCLE) check(rang("ITEMGRID DECIDE 0 4", "ITEMCOMMAND DECIDE 6 4", "SHORTCUT CURSOR_LR", "SHORTCUT CURSOR_UD", "SHORTCUT CANCEL"), "sound: a shortcut, and leaving it")
tap(CROSS) pick("pad") tap(CROSS, UP) rung = {} tap(CROSS) check(rang("SHORTCUT DECIDE"), "sound: a shortcut assigned")
tap(CROSS) pick("mix") rung = {} tap(CROSS, CROSS) check(rang("ITEMCOMMAND DECIDE 7 4", "ITEMGRID CANCEL") and b.mode == nil, "sound: combining a thing with itself leaves it")
tap(CROSS) pick("mix") tap(CROSS) go(rifle) rung = {} tap(CROSS) check(rang("ITEMGRID ERROR") and b.mode == "mix", "sound: what cannot be combined") tap(CIRCLE) check(rang("ITEMGRID CANCEL"), "sound: and leaving")
b.mag[7] = 0 go(rifle) tap(CROSS) pick("mix") tap(CROSS) go(b.where["o34#1"]) rung = {} tap(CROSS) check(rang("ITEMGRID DECIDE 8 7+34") and b.mag[7] > 0, "sound: a weapon with its ammunition")
go(rifle) rung = {} tap(SQUARE, SQUARE) check(rang("ITEMGRID DECIDE 7 7", "ITEMGRID DECIDE 0 7+7"), "sound: grabbing and leaving a thing") tap(SQUARE, CIRCLE) check(rang("ITEMGRID DECIDE 7 7", "ITEMGRID CANCEL"), "sound: not moving it")
C.pick = function(i) gun.ty = i end tap(CROSS) pick("equip") rung = {} tap(CROSS) check(rang("ITEMCOMMAND DECIDE 2 7") and gun.ty == 7, "sound: equipping")
C.loading = true go(pistol) tap(CROSS) pick("equip") rung = {} tap(CROSS) check(rang("ITEMCOMMAND ERROR") and gun.ty == 7, "sound: not while reloading") C.loading = nil
b.heal = { { v = 1, id = 2 } } life.now = 600 tap(0) go(b.where["o2#1"]) tap(CROSS) pick("use") rung = {} tap(CROSS) check(rang("ITEMCOMMAND DECIDE 1 2"), "sound: healing")
b.heal = { { v = 1, id = 2 } } life.now = life.full tap(0) go(b.where["o2#1"]) tap(CROSS) pick("use") rung = {} tap(CROSS) check(rang("ITEMCOMMAND ERROR") and #b.heal == 1, "sound: healing with full health")
tap(16) check(rang("COMMON CLOSE") and not b.open, "sound: closing it")
tap(16) rung = {} C.n = C.n + 1 C.bag_keys(512, 512) C.bag_keys(512, 0) check(rang("COMMON CLOSE") and not b.open, "sound: aiming closes it, once")
tap(16) rung = {} C.bag_close() C.bag_close() check(rang("COMMON CLOSE") and not b.open, "and so does player 2 leaving")
print(all .. " checks") os.exit(ok and 0 or 1)
