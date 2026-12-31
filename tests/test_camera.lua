-- Player 2's camera with the numbers of a pretend game: where it goes, how it gets there, how fast the stick turns it, and which reticle shows.
local ok, all = true, 0
local function check(v, s) all = all + 1 if not v then ok = false end print((v and "OK  " or "FAIL ") .. s) end
local pi, sin, cos, sqrt, abs, exp, ln = math.pi, math.sin, math.cos, math.sqrt, math.abs, math.exp, math.log
local clock = 0
os.clock = function() return clock end              -- the time of the test, not the one of this machine
local lines = {}
log = { info = function(s) lines[#lines + 1] = s end }
local function said(s) for _, l in ipairs(lines) do if l:find(s, 1, true) then return l end end end
local last = 0x1000
local function thing(ty, calls, fields, mem)
    last = last + 0x1000
    local o, at = { ty = ty, mem = mem or {}, fields = fields or {} }, last
    function o:get_address() return at end
    function o:add_ref() return o end
    function o:get_type_definition() return { is_a = function(_, t) return t == ty end } end
    function o:get_field(n) return o.fields[n] end
    function o:read_float(a) return assert(o.mem[a], ty .. " has nothing at " .. string.format("%x", a)) end
    o.read_byte, o.read_dword = o.read_float, o.read_float
    function o:call(m, ...) local f = calls[m] if f == nil then error("unexpected method " .. m .. " of " .. ty) end if type(f) == "function" then return f(o, ...) end return f end
    return o
end
local function addr(o) return o and o:get_address() or 0 end
local function obj(o) return type(o) == "table" and o.get_address and o or nil end
-- quaternions: the axes of a camera that looks towards minus its Z
local function facing(yaw, pitch)
    local fx, fy, fz = sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)
    local a, b = math.atan(-fx, -fz) / 2, -math.asin(-fy) / 2
    return { w = cos(a) * cos(b), x = cos(a) * sin(b), y = sin(a) * cos(b), z = -sin(a) * sin(b) }, fx, fy, fz
end
local function axisX(q) return 1 - 2 * (q.y * q.y + q.z * q.z), 2 * (q.x * q.y + q.w * q.z), 2 * (q.x * q.z - q.w * q.y) end
local function axisZ(q) return 2 * (q.x * q.z + q.w * q.y), 2 * (q.y * q.z - q.w * q.x), 1 - 2 * (q.x * q.x + q.y * q.y) end

------------------------------------------------ the pretend game
local function line(from, to) return thing("via.AnimationCurve", { ["evaluate(System.Single)"] = function(_, x) return from + (to - from) * x end }) end
-- one setting: side and height of the point it looks from, distance and in a fight, zoom, how it follows, how it comes in
local function setting(v)
    local tight = v.tight and thing("via.AnimationCurve", { ["evaluate(System.Single)"] = function(_, a) return v.curve(a) end }) or nil
    local p = thing("PlayerCameraParam", {}, { TightRate = tight, _JointName = v.joint or "" }, { [0x20] = v.lo or 0, [0x24] = v.span or 0, [0x40] = 0, [0x50] = v.side, [0x54] = v.high, [0x58] = 0,
        [0x70] = 0, [0x74] = v.high, [0x78] = 0, [0x88] = v.fov, [0x8C] = v.follow[1], [0x90] = v.follow[2], [0x94] = tight and 1 or 0, [0x98] = v.tight and v.tight[1] or 0, [0x9C] = v.tight and v.tight[2] or 0,
        [0xA0] = v.far, [0xA4] = v.fight or v.far, [0xA8] = 0.9, [0xAC] = 0.2, [0xB0] = v.lo and 1 or 0 })
    p.v = v
    return thing("PlayerCameraTransitionParam", { get_Param = p }, {}, { [0x18] = v.into[1], [0x1C] = v.into[2], [0x20] = v.out and v.out[1] or 0, [0x24] = v.out and v.out[2] or 0, [0x28] = v.out and 1 or 0 })
end
local function character(kinds)                     -- a character with the settings of their camera
    local c = { x = 0, y = 0, z = 0, kind = 0, type = 0, fight = false }
    c.set = thing("offline.camera.PlayerCameraPositionSetting", { getKind = function() return c.kind end, ["getKindType(offline.camera.Kind)"] = function() c.asked = MINE return c.type end,
        ["getParam(offline.camera.Kind, System.UInt32)"] = function(_, k, t) return kinds[k] and (kinds[k][t] or kinds[k][0]) end, IsBattleMode = function() return c.fight end, getDefultPitch = -0.12,
        ["getForceTwirlerParam(offline.camera.Kind, System.UInt32, offline.camera.userdata.PlyaerCameraForceTwirlerUserData.TriggerType)"] = function(_, k, t, w)
            for _, o in ipairs(c.turns or {}) do local a = o.fields.Trigger if a.mem[0x10] == k and a.mem[0x20] == w and tonumber(a.fields.KindDetailType) == t then return o end end
        end }, { UserData = thing("PlayerCameraSettingUserData", {}) })
    c.go = thing("via.GameObject", {}) c.go.who = c
    c.cond = thing("PlayerCondition", { get_GameObject = c.go, get_JackDominator = function() return thing("JackDominator", { get_JackOwner = c.grabbed and thing("JackOwnerInformation", { get_Object = c.grabbed }) or false }) end, get_Equipment = thing("Equipment", { get_IsReticleFit = function() return c.fit == true end, get_ReticleFitPoint = function() return c.point or 0 end }) })
    return c
end
local broken = false                                -- the game gives a distance that is not a number
local function placed()                             -- camera.CameraPositionParam: the game's sums
    local o
    o = thing("CameraPositionParam", {
        [".ctor(via.GameObject, offline.camera.PlayerCameraTransitionParam)"] = function(_, go, tp) o.who, o.v = go.who, tp:call("get_Param").v end,
        ["getTargetPosition(via.Quaternion)"] = function(_, q) local x, y, z = axisX(q) return { x = o.who.x + x * o.v.side, y = o.who.y + o.v.high + y * o.v.side, z = o.who.z + z * o.v.side } end,
        ["getAvoidPosition(via.Quaternion)"] = function() return { x = o.who.x, y = o.who.y + o.v.high, z = o.who.z } end,
        ["getGazeDistance(via.Quaternion)"] = function() return broken and 0 / 0 or o.v.far end, ["getBattleGazeDistance(via.Quaternion)"] = function() return o.v.fight or o.v.far end })
    return o
end
local options = { [8] = 60, [9] = 60, [35] = 50, [47] = 5, [42] = 3, [15] = 0, [43] = 0 }
local assist = { rate = 0.6, data = thing("AimAssistOptionUserData", {}, { DampingRateCurve = line(0.4, 0.41), DampingTimeCurve = line(0.1, 0.102), RateCurve = line(1, 0.992) }) }      -- at level 50, 0.9 in 0.2 s, and 0.6
local TURN = { InputCurve = thing("via.AnimationCurve", { ["evaluate(System.Single)"] = function(_, x) return x < 0.2 and 0 or (x - 0.2) / 0.8 end }), InputPitchLimitCurve = line(0, 1), NormalSpeedCurve = line(1, 1), HoldSpeedCurve = line(0.5, 0.5), TwirlSpeed = 150 }
local twirl = thing("TwirlerCameraSettings", {}, TURN, { [0x38] = -50, [0x3C] = 100, [0x40] = 0.9, [0x44] = 0.1 })
local first = thing("offline.camera.PlayerCameraController", {}, { TwirlerCameraSettings = twirl, _AvoidRate = thing("DampingFloat", {}, {}, { [0x18] = 0.5, [0x1C] = 0.9 }) })
local busy, eyes = first, { q = facing(0, 0), p = { x = 0, y = 0, z = 0 } }
local system = thing("CameraSystem", { get_BusyCameraController = function() return busy end, get_CameraRotation = function() return eyes.q end, get_CameraPosition = function() return eyes.p end, get_IsAimAssist = false })
local manager = thing("OptionManager", { ["getOptionData(offline.OptionManager.ID)"] = function(_, id) return options[id] end, get_CameraAimAssistRate = function() return assist.rate end, get_AimAssist = function() return assist.data end })
sdk = { create_instance = function(n) assert(n == "offline.camera.CameraPositionParam", n) return placed() end }
local sets = {}
local function comp(go, n) assert(n == "offline.camera.PlayerCameraPositionSetting") return not sets.none and go.who.set or nil end
local function single(n) return n == "OptionManager" and manager or n == "camera.CameraSystem" and system end
local _, e = pcall(dofile, "ingame/camera.lua") if e then print(e) end
MINE = false
local NORMAL = { side = 0.35, high = 1.5, far = 2.0, fight = 2.4, fov = 72, follow = { 0.9, 0.2 }, into = { 0.9, 0.3 } }
local AIM = { side = 0.45, high = 1.45, far = 0.8, fov = 50, follow = { 0.95, 0.1 }, into = { 0.9, 0.25 }, out = { 0.9, 0.1 }, lo = -40, span = 70 }
local RUN = { side = 0.35, high = 1.5, far = 2.2, fov = 74, follow = { 0.5, 0.5 }, tight = { 0.999, 0.05 }, curve = function(a) return (a < 45 or a > 315) and 1 or 0 end, into = { 0.9, 0.4 } }
local carlos = character({ [0] = { [0] = setting(NORMAL) }, [1] = { [0] = setting(RUN) }, [3] = { [0] = setting(AIM), [7] = setting({ side = 0.5, high = 1.4, far = 0.6, fov = 40, follow = { 0.9, 0.1 }, into = { 0.9, 0.2 } }) } })
local jill = character({ [0] = { [0] = setting({ side = 0.3, high = 1.4, far = 1.8, fov = 72, follow = { 0.9, 0.2 }, into = { 0.9, 0.3 } }) } })
local C = { n = 0, real = true, name1 = "JILL", name2 = "CARLOS", p1 = jill.cond, p2 = carlos.cond, bag = { parts = {} }, yaw = 0, pitch = 0 }
C.R = { as = function(f, ...) MINE = true local a, b, c = f(...) MINE = false return a, b, c end }
local M = __camera(C, { try = function(_, f, ...) return f(...) end, comp = comp, addr = addr, single = single, obj = obj, main = function() return nil, { call = function() return 79.2 end } end, each = function(l, f) for _, v in ipairs(l or {}) do f(v) end end })
local function step(yaw, pitch, dt)                 -- one frame
    C.n, clock = C.n + 1, clock + (dt or 1 / 60)
    local q, fx, fy, fz = facing(yaw or 0, pitch or 0)
    return M.step(q, yaw or 0, fx, fy, fz, { x = carlos.x, y = carlos.y, z = carlos.z })
end
local function near(a, b, by) return abs(a - b) <= (by or 0.005) end
local function where(o, x, y, z, by) return o and near(o.x, x, by) and near(o.y, y, by) and near(o.z, z, by) end

------------------------------------------------ where it is
sets.none = true
for _ = 1, 700 do step() end
check(step() == nil and said("does not bring the settings"), "without the settings of the character, the mod's own camera stays")
sets.none = nil M.reset()
local o = step()
-- looking along +Z the camera is behind, at -Z, and its right is -X
check(where(o, -0.35, 1.5, -2.0), "standing: at their distance, over the shoulder, from the first frame")
check(near(o.ax, 0) and near(o.ay, 1.5) and near(o.az, 0), "and what is free is looked for from the character")
check(near(o.fov, 72 * 1.1, 0.01), "with the zoom of that setting and the width chosen in the game")
check(carlos.asked == true, "which setting it is, is asked as player 2")
for _ = 1, 120 do o = step(pi / 2) end check(where(o, -2.0, 1.5, 0.35, 0.02), "turning, it goes around them")
for _ = 1, 120 do o = step(0, 0.5) end check(where(o, -0.35, 1.5 - 2 * sin(0.5), -2 * cos(0.5), 0.02), "looking up, it goes down")
carlos.fight = true for _ = 1, 240 do o = step() end check(where(o, -0.35, 1.5, -2.4, 0.02), "with enemies near, the distance of a fight") carlos.fight = false for _ = 1, 240 do o = step() end

------------------------------------------------ how it gets there
local function left(rate, time, t) return exp(ln(1 - rate) * t / time) end
carlos.x = 1 o = step() check(near(o.x, -0.35 + 1 - left(0.9, 0.2, 1 / 60), 0.002), "it follows as softly as the setting says") for _ = 1, 120 do o = step() end check(where(o, 0.65, 1.5, -2.0, 0.01), "until it arrives")
carlos.x = 20 o = step() check(where(o, 19.65, 1.5, -2.0), "brought back from afar, it does not cross the map") carlos.x = 0 for _ = 1, 5 do o = step() end
carlos.kind = 3
local jump, was, slow = 0, o.z, nil
for i = 1, 90 do o = step() jump, was = math.max(jump, abs(o.z - was)), o.z if i == 3 then slow = o end if i == 3 then check(o.z < -1.0 and o.fov > 60, "aiming, it comes closer little by little") end end
check(where(o, -0.45, 1.45, -0.8, 0.02) and near(o.fov, 55, 0.2), "up to the distance and the zoom of aiming") check(jump < 0.35, string.format("without a jump (the biggest step, %.2f m)", jump))
carlos.type = 7 for _ = 1, 120 do o = step() end check(where(o, -0.5, 1.4, -0.6, 0.02) and near(o.fov, 44, 0.2), "each weapon has its own")
carlos.type, carlos.kind = 0, 3 for _ = 1, 120 do o = step() end
carlos.kind = 0 for _ = 1, 4 do o = step() end local z, f = o.z, o.fov carlos.kind = 3 o = step()
check(near(o.z, z, 0.2) and near(o.fov, f, 4), "changing its mind halfway, it goes on from where it was") for _ = 1, 120 do o = step() end check(where(o, -0.45, 1.45, -0.8, 0.02), "and arrives as well")
carlos.kind = 13 o = step() check(where(o, -0.45, 1.45, -0.8, 0.02), "with nothing to say, the setting stays") carlos.kind = 9 o = step() check(o ~= nil, "and so with one that they do not have") carlos.kind = 0
for _ = 1, 200 do o = step() end
-- jogging away it holds on tight, towards the camera it does not
carlos.kind = 1 for _ = 1, 200 do o = step() end
local function run(dir) local lag for _ = 1, 60 do carlos.z = carlos.z + dir * 4 / 60 o = step() end lag = abs(carlos.z - (o.z + 2.2)) for _ = 1, 200 do o = step() end return lag end
local away, back = run(1), run(-1)
check(away < 0.05 and back > 0.5, string.format("jogging away it stays %.2f m behind, and towards the camera %.2f", away, back))
carlos.kind = 0 for _ = 1, 200 do o = step() end
check(near(M.away(), 1 - left(0.9, 0.5, 1 / 60), 0.002) or M.back == nil, "it goes back from a wall at the pace of player 1's")

------------------------------------------------ the stick
C.yaw, C.pitch = 0, 0
local function hold(x, y, aims, n) local a, b, c, moved = 0, 0 for _ = 1, n or 60 do C.n = C.n + 1 c, d, moved = M.turn(x, y, aims, 1 / 60) a, b = a + c, b + d end return c * 60 * 180 / pi, d * 60 * 180 / pi, moved end
C.n = C.n + 100
local a, b, moved = hold(1, 0)
check(near(a, -150, 0.5) and near(b, 0) and moved == true, "with the stick all the way to the right, the speed of the game")
a, b, moved = hold(0.15, 0.1) check(near(a, 0) and near(b, 0) and moved == false, "a small movement of the stick does not count") a = hold(-0.6, 0) check(near(a, 150 * 0.5 * 0.6, 0.5), "half way, what the game's curve says")
a, b = hold(0, 1) check(near(b, 150, 0.5) and near(a, 0), "up") a, b = hold(0, -1) check(near(b, -150, 0.5), "and down")
local function be(kind) carlos.kind = kind for _ = 1, 3 do step() end end
be(3) a = hold(1, 0, true) check(near(a, -75, 0.5), "aiming, with the curve of aiming") options[9], options[8] = 135, 15 C.n = C.n + 60
a = hold(1, 0, true) check(near(a, -150, 0.5), "and with the speed for aiming chosen in the game") be(0) a = hold(1, 0) check(near(a, -60, 0.5), "which is not the one for walking") options[8], options[9] = 60, 60 C.n = C.n + 60
be(6) a = hold(1, 0, true) check(near(a, -150, 0.5), "with the button but jogging, the game does not count it as aiming") be(0)
-- over something to aim at the stick slows down
C.R.far = { aim = true } a = hold(1, 0) check(near(a, -150, 0.5), "without aiming, an enemy under the reticle does not slow it down") be(3) C.R.far.aim = false a = hold(1, 0) check(near(a, -75, 0.5), "nor does aiming at nothing")
C.R.far.aim = true a = hold(1, 0, true, 1) local ease = left(0.9, 0.2, 1 / 60) check(near(a, -75 * (0.6 - 0.4 * ease), 0.5), "when it gets to an enemy, it slows down all at once") a, b = hold(0.6, 0.8)
check(near(a, -75 * 0.6 * 0.6, 0.5) and near(b, 150 * 0.6 * 0.8, 0.5), "and stays as slow as the level chosen in the game says, both ways") C.R.far.aim = false a = hold(1, 0, true, 1) check(near(a, -75 * (1 - 0.4 * ease), 0.5), "when it leaves it picks up speed little by little")
a = hold(1, 0) check(near(a, -75, 0.5), "up to the usual") assist.rate = 1 C.n, C.R.far.aim = C.n + 60, true a = hold(1, 0, true, 1) check(near(a, -75, 0.5), "with the help turned off in the game there is none") assist.rate = 0.6 C.n = C.n + 60
C.R.far.aim = false hold(1, 0) C.R.far.aim = true hold(1, 0, true, 1) be(0) a = hold(1, 0, false, 1) check(near(a, -150, 0.5), "and when they stop aiming, the usual at once") C.R.far = nil
check(said("aiming at something slows the stick down to 0.60 (level 50), 0.90 in 0.20 s") ~= nil, "how much it is is written in the log")
do      -- player 2 with a level of their own, from the menu of the mod
    local function own(v) __session = { set = { assist = v } } C.n = C.n + 60 C.R.far.aim = false hold(1, 0) C.R.far.aim = true return (hold(1, 0)) end
    C.R.far = { aim = false } be(3) options[35], assist.rate = 0, 1
    check(near(own(-1), -75, 0.5), "with player 1's help turned off, none for player 2 either")
    check(near(own(50), -75 * 0.6, 0.5), "with their own half way, it slows down all the same") check(near(own(100), -75 * 0.2, 0.5), "and all of it, more")
    options[35], assist.rate = 50, 0.6
    check(near(own(0), -75, 0.5), "turned off for them, it does not slow down though player 1 has it") check(near(own(-1), -75 * 0.6, 0.5), "and as player 1 has it, the same as theirs")
    check(said("aiming at something slows the stick down to 0.20 (level 100)") ~= nil, "the log says which level it is")
    local data = assist.data assist.data = nil check(near(own(100), -75, 0.5), "without the game's numbers there is no help") assist.data = data
    __session = nil C.n = C.n + 60 C.R.far.aim = false hold(1, 0) be(0) C.R.far = nil
end
hold(0, 0) a = hold(1, 0, false, 1) check(a > -150 * (1 - left(0.9, 0.1, 1 / 60)) - 1 and a < -40, "it does not start all at once")
check(near(M.pitch(0, 0.1, 1 / 60), 0.1) and near(M.pitch(0.85, 0.1, 1 / 60), 50 * pi / 180) and near(M.pitch(-0.85, -0.1, 1 / 60), -50 * pi / 180), "up and down, as far as the game lets")
carlos.kind = 3 for _ = 1, 3 do step() end
check(near(M.pitch(0.4, 0.5, 1 / 60), 30 * pi / 180) and near(M.pitch(-0.6, -0.5, 1 / 60), -40 * pi / 180), "aiming, what that setting says") local p = 0.85 p = M.pitch(p, 0, 1 / 60) check(p < 0.85 and p > 0.8, "and if it was further it goes back little by little")
for _ = 1, 60 do p = M.pitch(p, 0, 1 / 60) end check(near(p, 30 * pi / 180), "until it fits") carlos.kind = 0 for _ = 1, 100 do step() end
check(said("turning: 150 degrees per second") ~= nil, "what the game has is written in the log")

------------------------------------------------ what the game decides
carlos.kind = 0 for _ = 1, 200 do o = step() end C.R.force = { kind = 3, type = 7 } for _ = 1, 120 do o = step() end
check(where(o, -0.5, 1.4, -0.6, 0.02) and M.kind == 3, "one of their moves can choose the setting") C.R.force = { kind = 3 } for _ = 1, 120 do o = step() end check(where(o, -0.45, 1.45, -0.8, 0.02), "and leave which one of them to the game")
C.R.force = nil for _ = 1, 200 do o = step() end check(where(o, -0.35, 1.5, -2.0, 0.02), "and then it is as usual")
do  -- how far a point is from the middle of the screen, looking where it says
    local function miss(t)
        local yaw, pitch = M.towards(t)
        local o for _ = 1, 200 do o = step(yaw, pitch) yaw, pitch = M.towards(t) end
        local _, fx, fy, fz = facing(yaw, pitch)
        local x, y, z = t.x - o.x, t.y - o.y, t.z - o.z
        local k = x * fx + y * fy + z * fz
        return sqrt((x - k * fx) ^ 2 + (y - k * fy) ^ 2 + (z - k * fz) ^ 2), k
    end
    local worst = 0
    for _, t in ipairs({ { x = 3, y = 1.6, z = 4 }, { x = -5, y = 0.4, z = 1 }, { x = 0.5, y = 2.5, z = -6 }, { x = -1, y = 1.2, z = -1 } }) do local d, k = miss(t) worst = math.max(worst, d) if k < 0 then worst = 99 end end
    check(worst < 0.01, string.format("looking at an enemy leaves it under the reticle, at most %.4f m away", worst))
    check(M.towards({ x = o.x, y = 1, z = o.z }) ~= nil and M.towards({ x = 0, y = 0, z = 0 }) == nil and M.towards(nil) == nil, "and with no place there is nowhere to look")
    for _ = 1, 200 do o = step() end
end

------------------------------------------------ the turns it makes by itself
do
    local function on(flags, c) return flags:find(c, 1, true) and 1 or 0 end
    -- when: 0 begins, 1 ends, 2 has lasted; from: 0 whoever grabs them, 1 their body; up and to the side in degrees; s and u, to the side and up; f, the stick stops it; o, another may come in; c, with the game's curve
    local function written(kind, type, when, late, from, up, side, time, flags)
        return thing("ParamSetting", {}, { Trigger = thing("TriggerSetting", {}, { KindDetailType = tostring(type) }, { [0x10] = kind, [0x20] = when, [0x24] = late }),
            Twirler = thing("TwirlerSetting", { get_Angle = { x = up * pi / 180, y = side * pi / 180 } }, {}, { [0x10] = from, [0x20] = up, [0x24] = side, [0x30] = time, [0x34] = on(flags, "s"), [0x35] = on(flags, "u"), [0x36] = on(flags, "f"), [0x37] = on(flags, "o"), [0x38] = on(flags, "c") }) })
    end
    local function body(yaw, pitch) return thing("via.Transform", { get_EulerAngle = function() return { x = pitch or 0, y = yaw } end }) end
    local asked, curves = nil, 0
    carlos.turns = { written(3, 7, 0, 0, 0, -10, 20, 0.3, "suo"), written(3, 7, 1, 0, 1, -5, 0, 0.5, "sufc"), written(1, 0, 2, 0.5, 1, 0, 90, 0.4, "so"), written(3, 0, 0, 0, 0, 0, 0, 0.2, "s") }
    carlos.set.fields.ForceTwirlerUserData = thing("PlyaerCameraForceTwirlerUserData", {}, { SettingList = thing("List", {}) })
    for i, o in ipairs(carlos.turns) do carlos.set.fields.ForceTwirlerUserData.fields.SettingList[i] = o end
    system.call = (function(call) return function(o, m, k) if m == "getRegulerCurve(offline.camera.CameraInterpolateCurve)" then curves = curves + 1 return line(0, 1) end return call(o, m, k) end end)(system.call)
    C.R.swing = function(w) asked = w return true end
    C.tr2, carlos.grabbed = body(0.3), thing("via.GameObject", { get_Transform = body(1, 0.1) })
    local function as(kind, type, n) asked = nil carlos.kind, carlos.type = kind, type for _ = 1, n or 1 do step() end return asked end
    M.reset() check(as(3, 7) == nil and said("turns that their camera makes by itself, 4: aiming 7 begins: from who grabs -10 20 in 0.30 s suo;") ~= nil, "the situation they come in with turns nothing, and what is written goes to the log") as(0, 0, 2)
    local w = as(3, 7) check(w and near(w.yaw, 1 + 20 * pi / 180 + pi) and near(w.pitch, 0.1 - 10 * pi / 180) and w.n == 0.3 and not w.free and w.over and not w.curve, "when one begins, towards whoever has them, as much as it says") check(as(3, 7, 5) == nil, "only once")
    w = as(0, 0) check(w and near(w.yaw, 0.3) and near(w.pitch, -5 * pi / 180) and w.free and not w.over and w.curve and curves > 0, "when it ends, behind their body, with the game's curve")
    check(as(1, 0, 29) == nil, "one that has to last turns nothing yet") w = as(1, 0, 4) check(w and near(w.yaw, 0.3 + pi / 2) and w.pitch == nil, "after that long it does; and only to the side, if nothing else is written") check(as(1, 0, 60) == nil, "and not again")
    as(0, 0, 10) as(1, 0, 10) as(0, 0, 60) check(asked == nil, "one that did not last turns nothing") carlos.grabbed = nil check(as(3, 7) == nil and as(0, 0) ~= nil, "if nobody has them any more it does not turn")
    check(said("aiming (3, 7) begins: their camera turns") ~= nil and said("aiming (3, 7) ends: their camera turns") ~= nil and said("jogging (1, 0) lasts: their camera turns") ~= nil, "the log says which")
    check(near(M.level(), -0.12), "how high it looks from behind them is their own") carlos.turns[1].fields.Twirler.mem[0x30] = 0 / 0 carlos.grabbed = thing("via.GameObject", { get_Transform = body(1) })
    check(as(3, 7) == nil and step() ~= nil and said("which is left out") ~= nil and as(0, 0) ~= nil, "one whose numbers make no sense is left out, and the next one counts")
    carlos.turns[2].fields.Twirler = thing("TwirlerSetting", {}) as(3, 7) check(as(0, 0) == nil and step() ~= nil and said("ERROR the turns it makes by itself") ~= nil and M.alone == true, "if something is missing it stops turning by itself, and the camera goes on") M.alone, carlos.turns, C.R.swing = nil, nil, nil
    M.reset() for _ = 1, 100 do o = step() end
end

------------------------------------------------ player 1's, to compare
local q, fx, fy, fz = facing(0.7, -0.2) local ax, ay, az = axisX(q) local bx, by, bz = axisZ(q)
eyes.q, eyes.p = q, { x = ax * 0.3 + bx * 1.8, y = 1.4 + ay * 0.3 + by * 1.8, z = az * 0.3 + bz * 1.8 }
for _ = 1, 200 do C.n = C.n + 1 M.watch() end
local l = said("JILL standing for a while")
check(l and l:find("at 1.80 and here it would be at 1.80, 0.00 m apart; zoom 79.2, and here 79.2", 1, true), "standing still, player 1's is where the same sums say")
check(said("JILL standing (0, 0)") and said("CARLOS aiming (3, 7)") and said("up and down from -40 to 30"), "and the settings of both are written once")
local n = #lines for _ = 1, 100 do C.n = C.n + 1 M.watch() step() end check(#lines == n, "and not again") C.p1 = nil M.watch() check(M.first == nil, "without player 1 there is nothing to compare") C.p1 = jill.cond

------------------------------------------------ the reticle
local shown, there = nil, true
__pieces = { n = 1, h = {}, get = function(k) return k == "reticle" and there or nil end, reticle = function(v) shown = v return true end }
local gun = { ty = 3, cat = 0 }
check(M.reticle(gun) == false and not shown, "if the game never asked for a reticle, the cross drawn by the mod is used")
C.R.mark, carlos.point = C.n, 37 check(M.reticle(gun) == true and shown.ty == 3 and shown.cat == 0 and shown.rate == 37 and not shown.sight and not shown.bye and shown.tint == 3, "when it asks, theirs, with how settled the aim is")
carlos.fit = true M.reticle(gun) check(shown.rate == 100, "settled") carlos.fit = false
gun.ty, gun.cat, C.bag.parts[21] = 21, 2, 2 M.reticle(gun) check(shown.sight == true, "a rifle with its laser") C.bag.parts[21] = 4 M.reticle(gun) check(not shown.sight, "another part is not a laser")
C.n = C.n + 5 M.reticle(gun) check(shown.bye == true, "when it stops asking, it goes away") C.n, shown = C.n + 40, nil check(M.reticle(gun) == true and not shown, "and then there is nothing to draw")
C.R.mark = C.n __pieces.h.quick = { used = 1 } check(M.reticle(gun) == true and not shown, "with the D-pad on screen it hides, like player 1's") __pieces.h.quick = nil
options[43] = 1 C.n = C.n + 60 C.R.mark = C.n check(M.reticle(gun) == true and not shown, "and with the reticle turned off in the game's options there is none") options[43] = 0
there = false check(M.reticle(gun) == false, "without the piece, the mod's own") there = true C.real = false check(M.reticle(gun) == false, "and a companion keeps the mod's own") C.real = true

------------------------------------------------ when something is wrong
broken = true for _ = 1, 3 do o = step() end check(o == nil and M.off == true and said("ERROR") ~= nil and said("is the mod's own"), "if the numbers make no sense, the mod's own camera takes over") broken = false check(step() == nil, "and stays")
print(all .. " checks") os.exit(ok and 0 or 1)
