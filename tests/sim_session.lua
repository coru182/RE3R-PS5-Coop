-- For the simulator (tests/test_coop.py): player 2 comes in with the buttons, uses the menu and goes out, with the functions of the
-- game behind it. tests/test_session.lua checks what is decided; this one, that every name exists and nothing breaks on the way.
local C, H, good, bad = nil, nil, 0, 0
local function say(x) log.info("[sim] " .. x) end
local function check(what, ok) if ok then good = good + 1 else bad = bad + 1 say("FAIL " .. what) end end
local hold = { 0, 0 }
local function wrap(p, i)                               -- the same controller, pressing what this test wants
    if not p or type(p) == "table" then return p end
    return { get_address = function() return p:get_address() end, add_ref = function(o) return o end, get_type_definition = function() return p:get_type_definition() end,
        call = function(_, k, ...) if k == "get_Button" then return hold[i] elseif k == "get_AxisL" or k == "get_AxisR" then return { x = 0, y = 0 } end return p:call(k, ...) end }
end
local function wait(n) for _ = 1, n do coroutine.yield() end end
local function till(what, f, most)
    for _ = 1, most or 900 do if f() then return check(what, true) end coroutine.yield() end
    check(what, false)
end
local function press(i, b, n) hold[i] = b wait(n or 4) hold[i] = 0 wait(4) end
local TOUCH, OPTIONS, STICKS, CROSS, CIRCLE, UP, DOWN, RIGHT, R1, TRIANGLE = 0x4000, 0x8000, 4096 | 8192, 32, 128, 1, 2, 8, 1024, 16
-- The sounds of the menus: the numbers the game has for them, read from its type database and handed to its own player.
local rung, single, gui = {}, sdk.get_managed_singleton, nil
local force, asked = nil, 0                             -- the game's list of buttons that count as pressed
function sdk.get_managed_singleton(n)
    if n ~= "offline.gui.GUIMaster" then return single(n) end
    gui = gui or single(n) or sdk.create_instance(n):add_ref()
    return { get_field = function(_, k) return gui:get_field(k) end,
        call = function(_, k, ...) if k == "wwiseTriggerTarget" then rung[#rung + 1] = string.format("%08x", (...)) end return gui:call(k, ...) end }
end
local function rang(what, want)
    local got = table.concat(rung, " ")
    rung = {}
    if got ~= want then say("sounds: " .. got) end
    check("sounds: " .. what, got == want)
end
local plan = coroutine.wrap(function()
    local S, s = __session, C.session
    local mask = sdk.create_instance("offline.InputSystem.ButtonMaskBit"):add_ref()
    sdk.get_managed_singleton("offline.InputSystem"):set_field("Inhibit", mask)
    force = sdk.create_instance("offline.InputSystem.ButtonMaskBit"):add_ref()
    sdk.get_managed_singleton("offline.InputSystem"):set_field("Force", force)
    local rank = sdk.find_type_definition("offline.GameRankSystem")
    local system, damage = sdk.create_instance("offline.GameRankSystem"):add_ref(), rank:get_method("getRankEnemyDamageRate")
    local function takes(x) local v = damage:call(system) if math.abs(v - x) > 0.001 then say("a hit takes " .. tostring(v)) end return math.abs(v - x) <= 0.001 end
    wait(120)
    check("alone until asked", s.stage == "out" and not C.joined and not C.p2 and not C.view)
    press(2, TOUCH | OPTIONS)
    till("comes in", function() return C.p2 ~= nil and C.view end)
    check("made by the mod", C.made ~= nil and not C.story)
    wait(200)
    check("what a hit takes from an enemy", takes(0.8))
    S.set.enemies = 200
    check("half with two players, when it is asked for", takes(0.4))
    wait(5)
    S.set.enemies = 100
    check("and as always", takes(0.8))
    asked = 0
    press(2, OPTIONS)
    check("the second controller asks for the pause, for one frame", asked == 1 and force:get_field("Bits") == 0)
    hold[2] = STICKS
    till("its menu opens", function() return C.board.open == 2 end)
    hold[2] = 0 wait(30)
    check("over the interface of the game", __draw.high == 2 and C.off2 == true)
    rang("open", "4744df7c")
    press(2, R1) press(2, DOWN) press(2, RIGHT) wait(150)
    rang("page, move, change", "114f1e51 727a8b37 baf3f5bd")
    check("damage", S.set.damage == 1)
    press(2, UP) press(2, RIGHT)
    check("endless ammunition for player 2", S.set.endless == 1)
    press(2, R1) press(2, R1) press(2, R1) press(2, CROSS)
    check("a moment is marked in the report", C.report ~= nil and C.report.n == 1 and not C.board.open)
    wait(70)
    check("and it goes on looking", C.report.left == 4)
    hold[2] = STICKS
    till("the menu again", function() return C.board.open == 2 end)
    hold[2] = 0 wait(30)
    rung = {}
    press(2, CIRCLE)
    till("it closes", function() return not C.board.open and C.off2 == false end, 60)
    rang("close", "3f45c885")
    hold[1] = STICKS
    till("the menu of player 1", function() return C.board.open == 1 end)
    hold[1] = 0 wait(4)
    check("the game gets no buttons", mask:get_field("Bits") == -1)
    press(1, CIRCLE)
    check("and gets them back", mask:get_field("Bits") == 0)
    press(2, TOUCH | OPTIONS)
    till("goes out", function() return s.stage == "out" end)
    check("without leaving anything", not C.p2 and not C.joined and not C.view and not C.made and not C.leaving)
    wait(200)
    check("and stays out", not C.p2 and not C.view)
    press(2, TOUCH | OPTIONS)
    till("comes in again", function() return C.p2 ~= nil and C.view end)
    S.set.damage = 0                                    -- the health of the simulator falls by itself
    wait(130)
    rung = {}
    press(2, TRIANGLE) press(2, RIGHT) press(2, DOWN)
    rang("the inventory of player 2", "e369e5b4 b7623a11 8fe2435a")
    check("it is open", C.bag.open == true)
    press(2, TOUCH | OPTIONS)
    till("goes out with it open", function() return s.stage == "out" end)
    rang("it closes", "b987e57c")
    check("and does not stay open", not C.bag.open)
    say(string.format("session: %d good, %d bad", good, bad))
    while true do wait(1) end
end)
local start = __session.start
function __session.start(c, h)
    C, H = c, h
    local r = start(c, h)
    local step = __session.step
    function __session.step(ready)
        if ready then
            C.pad1 = wrap(C.pad1 or C.pad, 1) C.pad = wrap(C.pad, 2)
            local ok, e = pcall(plan)
            if not ok then say("FAIL " .. tostring(e)) end
        end
        local ret = step(ready)
        if force and force:get_field("Bits") == 1 << 20 then asked = asked + 1 end
        return ret
    end
    return r
end
