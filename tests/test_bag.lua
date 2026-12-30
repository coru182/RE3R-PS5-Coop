-- El inventario del jugador 2: que cada cosa se quede en su casillero, mover, combinar, y asignar o borrar accesos. El codigo sale
-- de coop3.lua tal cual; lo de alrededor es de mentira.
local src=io.open("ingame/coop3.lua"):read("a"):gsub("C%.T%(","__T(")
function __T(en,es) return es or en end
local function cut(a,b) local i=src:find(a,1,true) local j=src:find(b,i,true) return src:sub(i,j-1) end
draw,imgui={},{} Vector2f={new=function(x,y) return {x=x,y=y} end}
log={info=function() end} local fr re={on_frame=function(f) fr=f end} sdk={}
dofile("ingame/dibujo.lua") __dibujo.off=true
floor,max,min,abs,sqrt,sin,cos,pi=math.floor,math.max,math.min,math.abs,math.sqrt,math.sin,math.cos,math.pi
C={n=0,name1="JILL",name2="CARLOS",yaw=0} RAISE=100 life={now=1200,full=1200} C.note=nil obj=function() end
assert(load(cut("local hud = {}","---------------------------------------------------------------- pasos con animacion"):gsub("^local ","")))()
N="offline." B={UP=1,DOWN=2,LEFT=4,RIGHT=8,TRIANGLE=16,SQUARE=64,L2=512,R2=2048} RELOAD=8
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
local function check(v, s) all = all + 1 if not v then ok = false end print((v and "OK  " or "MAL ") .. s) end
local UP, DOWN, LEFT, RIGHT, SQUARE, CROSS, CIRCLE = 1, 2, 4, 8, 64, 32, 128
local function tap(...) for _, k in ipairs({ ... }) do C.n = C.n + 1 C.bag_keys(0, 0) C.bag_keys(k, k) end end
local function at(i) local q = b.grid[i] return type(q) == "table" and q.uid or q end
local function go(i) for _ = 1, 40 do if b.cur == i then return end tap(b.cur // 4 ~= i // 4 and DOWN or RIGHT) end error("no llego a " .. i) end
local function sane()                               -- nada perdido ni repetido, y lo grande sin cortarse
    local n = 0
    for i = 0, b.total - 1 do local q = b.grid[i]
        if type(q) == "table" then n = n + 1 if b.where[q.uid] ~= i or q.wide and (i % 4 == 3 or b.grid[i + 1] ~= "tapado") then return end end end
    return n
end
tap(16)
local n = sane()
check(n and n >= 11 and b.total % 4 == 0, "todo entra en la grilla")
local first = b.where["a3#1"]
go(first) tap(SQUARE) check(b.mode == "mover" and b.from == first, "Cuadrado agarra lo elegido")
local herb = b.where["o2#1"] go(herb) tap(CIRCLE) check(b.mode == nil and at(first) == "a3#1" and b.cur == first, "Circulo lo deja donde estaba")
tap(SQUARE) go(herb) tap(CROSS) check(b.mode == nil and at(herb) == "a3#1" and at(first) == "o2#1" and sane() == n, "X lo cambia con lo que habia ahi")
tap(16) tap(16) check(at(herb) == "a3#1" and at(first) == "o2#1", "y al volver a abrir sigue ahi")
local big, small = b.where["a1#1"], b.where["a4#1"]
go(big) tap(SQUARE) go(small) tap(CROSS) check(sane() == n, "uno grande sobre uno chico: no se pierde ni se corta nada")
if b.mode then tap(CIRCLE) end
math.randomseed(7)
local good = true
for _ = 1, 3000 do
    local i, j = math.random(0, b.total - 1), math.random(0, b.total - 1)
    if type(b.grid[i]) == "table" and b.grid[j] ~= "tapado" then go(i) tap(SQUARE) go(j) tap(CROSS) if b.mode then tap(CIRCLE) end good = good and sane() == n end
end
check(good, "tres mil movidas al azar, sin perder ni repetir nada")
local two = b.where["o2#2"] life.now = 600 go(b.where["o2#1"]) tap(CROSS)
check(b.mode == "menu", "X abre el menu") tap(CROSS, 0)
check(life.now > 600 and b.where["o2#2"] == nil and at(two) == "o2#1", "al usar una hierba, la otra no cambia de lugar")
go(b.where["a4#1"]) tap(CROSS) for i, m in ipairs(b.menu.list) do if m[2] == "cruceta" then b.menu.at = i end end tap(CROSS)
check(b.mode == "cruceta" and b.pads[4] == "a4" and b.to == 4, "asignar empieza en la flecha que ya tiene")
tap(CROSS) check(b.pads[4] == nil and b.mode == nil, "elegir la misma la borra")
tap(CROSS) for i, m in ipairs(b.menu.list) do if m[2] == "cruceta" then b.menu.at = i end end tap(CROSS, UP, CROSS)
check(b.pads[1] == "a4" and b.done == 1, "y en otra queda asignada")
print(all .. " comprobaciones") os.exit(ok and 0 or 1)
