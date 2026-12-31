-- Player 2 as one of the game's playable characters instead of a companion: the Carlos of his own part of the story, with
-- all his motions. He dodges, strafes, aims, reloads and feels his recoil. The game assumes there is only one: whatever
-- runs for player 2 sees their own controller, camera and belongings (see ctx.c), and what it would ask of player 1's
-- camera, screen or controller goes to player 2's or does not get through.
function __playable(C, H)
    local X, N = __ctx, "offline."
    local floor, max, min, abs, sin, cos, sqrt, pi = math.floor, math.max, math.min, math.abs, math.sin, math.cos, math.sqrt, math.pi
    local try, comp, addr, single, each, obj, WT = H.try, H.comp, H.addr, H.single, H.each, H.obj, H.WT
    local PLAYER = N .. "survivor.player.PlayerCondition"
    local MOST = 2                                  -- failures in a row before a companion takes their place
    local R = { logs = 0, fails = 0, keep = {} }
    C.R = R
    local function told(s) if R.logs < 300 then R.logs = R.logs + 1 log.info("[playable] " .. s) end end
    local function note(s, n) C.note = { s = s, t = C.n + (n or 150) } end
    local function q(a) return a ~= 0 and X.get(a, "q") or 0 end
    local function s(n) return addr(sdk.get_managed_singleton(n)) end
    local function def(n) return sdk.find_type_definition(N .. n) end

    ------------------------------------------------ what is swapped while player 2 runs
    -- Each range is a piece of the game's memory with a copy for player 2. The addresses are the ones of this build.
    local Z = {}
    local function roots()
        local r = { is = s(N .. "InputSystem"), sm = s(N .. "SurvivorManager"), pm = s(N .. "PlayerManager"), cs = s(N .. "camera.CameraSystem"),
            im = s(N .. "gamemastering.InventoryManager"), em = s(N .. "EquipmentManager"), at = s("hikako.AdaptiveTriggerManager") }
        for _, k in ipairs({ "is", "sm", "pm", "cs", "im", "em" }) do if r[k] == 0 then return nil, "missing " .. k end end
        r.units, r.mcc = q(q(r.is + 0xB0) + 0x10), q(r.cs + 0xF0)
        if r.units == 0 or r.mcc == 0 then return nil, "the camera or the controller is missing" end
        r.key = table.concat({ r.is, r.sm, r.pm, r.cs, r.im, r.em, r.at, r.units, r.mcc }, " ")
        return r
    end
    local function give(at, o)                      -- stores an object the way the game would, which releases one when it is overwritten
        local a = o and addr(o) or 0
        if q(at) == a then return end
        if o then o:add_ref() end
        X.set(at, "q", a)
    end
    local function like(o)                          -- a list of our own, empty, of the same type as the game's
        if not obj(o) then return end
        local n = sdk.create_instance(o:get_type_definition():get_full_name())
        if not n then return end
        n = n:add_ref()
        n:call(".ctor()")
        return n
    end
    local function make(n)                          -- a part of our own, of the type the game uses
        local o = sdk.create_instance(N .. n)
        if not o then return end
        o = o:add_ref()
        o:call(".ctor()")
        return o
    end
    local function lend(at, o)                      -- player 2 sees their part; if there is none, the game's, with one more reference
        if o then return give(at, o) end
        local a = q(at)
        if a ~= 0 then sdk.to_managed_object(a):add_ref() end
    end
    -- The game makes the camera record (CameraStatus) again on every frame and frees the previous one. That is why what is inside
    -- one of those is never changed here: what changes is which one is pointed at, and player 2's is their own and never goes away.
    local function build(r)                         -- sets up the ranges; if the game moves something, they are set up again
        X.clear(false)
        Z = { r = r }
        Z.kind, Z.unit, Z.player, Z.pm = X.range(r.is + 0xD0, 8), X.range(r.units + 0x28, 8), X.range(r.sm + 0x50, 8), X.range(r.pm + 0x50, 0x30)
        Z.head, Z.mcc, Z.st, Z.far = X.range(r.cs + 0xE8, 8), X.range(r.mcc + 0x60, 0x58), X.range(r.mcc + 0x58, 8), X.range(r.cs + 0xB8, 8)
        Z.im, Z.em = X.range(r.im + 0x50, 0x10), X.range(r.em + 0x60, 8)
        Z.at = r.at ~= 0 and X.range(r.at + 0x50, 8) or nil
        if not R.mine then
            local pm = single("PlayerManager")
            R.mine = { players = like(pm:get_field("PlayerList")), used = like(pm:call("get_UseWeapons")), bags = like(single("gamemastering.InventoryManager"):call("get_Inventories")),
                arms = like(single("EquipmentManager"):call("get_Equipments")), status = make("camera.CameraStatus"), far = make("DampingFloat") }
            told(string.format("own lists: players %s, used %s, inventories %s, equipment %s; own camera %s, own distance %s", tostring(R.mine.players ~= nil), tostring(R.mine.used ~= nil), tostring(R.mine.bags ~= nil), tostring(R.mine.arms ~= nil),
                tostring(R.mine.status ~= nil), tostring(R.mine.far ~= nil)))
        end
        local m = R.mine
        lend(Z.pm, m.players)
        X.set(Z.pm + 0x8, "q", 0, 0, 0)             -- the centre of their body, and the counts of the game
        lend(Z.pm + 0x20, m.used)
        X.set(Z.pm + 0x28, "q", 0)                  -- nothing of theirs goes to player 1's saved game
        X.set(Z.im, "q", 0)
        lend(Z.im + 0x8, m.bags)
        lend(Z.em, m.arms)
        X.set(Z.player, "q", 0)
        lend(Z.head)
        lend(Z.st, m.status)
        lend(Z.far, m.far)
        if Z.at then lend(Z.at) end
        told("areas ready: " .. tostring(select(4, X.stats())))
    end
    local function unit(k) return single("InputSystem"):call("getInputUnit", k) end
    local function plug()                           -- controller 2 is plugged into the game's second place
        local u = unit(2)
        if not u then return end
        R.unit = addr(u)
        -- Both places look at the same list of forbidden buttons. With the menu open, player 1 has them all forbidden: player
        -- 2 looks at a list of their own, with what the game forbids.
        try("forbidden buttons", function()
            local p = obj(u:call("get_Param"))
            if not p then return end
            R.mask = R.mask or make("InputSystem.ButtonMaskBit")
            if not R.mask then return end
            R.mask:set_field("Bits", C.mask or 0)
            if addr(obj(p:call("get_Inhibit"))) ~= addr(R.mask) then p:call("set_Inhibit", R.mask) R.param = p:add_ref() end
        end)
        if not C.pad or addr(obj(u:call("get_Device"))) == C.pad_addr then return end
        C.pass_pad = true
        local ok, e = pcall(u.call, u, "changeDevice", C.pad)
        C.pass_pad = nil
        R.plugs = (R.plugs or 0) + 1
        if R.plugs > 6 then return end
        local keys = obj(u:call("get_KeyAssignDictionary"))
        told(string.format("controller 2 in the second place: %s, buttons assigned %s", ok and tostring(addr(obj(u:call("get_Device"))) == C.pad_addr) or tostring(e), tostring(keys and keys:call("get_Count"))))
    end
    -- How far what the reticle marks is: the character lines the weapon up with that point, and the shots go to it. The game sends three rays
    -- from the character, against the scenery, the bodies of the enemies and the other things that can be aimed at, and moves towards the
    -- nearest little by little (CameraSystem.updateViewShieldLengthCore). It only does so for player 1: this is the same for player 2, with
    -- the game's own filters and pace.
    local RAYS, FAR = { "AsyncCastHandleTerrain", "AsyncCastHandleCharacter", "AsyncCastHandleAim" }, { "the scenery", "an enemy", "something else" }
    local is_on
    local function sight()                          -- as player 2: where their rays start, and whether they are walking or turning
        is_on = is_on or def("InputSystem"):get_method("isOn(offline.InputDefine.Kind)")
        local p = single("camera.CameraSystem"):call("get_RayStartPosition")
        return p.x, p.y, p.z, is_on:call(nil, 1) == true or is_on:call(nil, 2) == true
    end
    local function reach(v)
        local cs, w = single("camera.CameraSystem"), R.cond and obj(R.cond:call("get_WallHitChecker"))
        local far = cs:get_field("MaxViewShieldLength")
        local want, what = far and far > 1 and far or 25, 0
        if not w then return want, what end
        local x, y, z, busy = X.run(sight)
        local from, to = Vector3f.new(x, y, z), Vector3f.new(x + v.fx * want, y + v.fy * want, z + v.fz * want)
        local wall, aim = math.huge, false          -- aim: there is something to aim at under the reticle, and nothing of the scenery before it
        R.rays = R.rays or {}
        for i, n in ipairs(RAYS) do
            local f = R.rays[i]
            if not f then
                local h = obj(cs:get_field(n))
                f = h and obj(h:get_field("_FilterInfo"))
                R.rays[i] = f and f:add_ref()
            end
            local h = f and w:call("castRay(via.vec3, via.vec3, via.physics.FilterInfo)", from, to, f)
            local p = h and h:get_field("Position")
            local d = p and sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2)
            if d and d > 0.01 then
                if i == 1 then wall = d elseif i == 3 then aim = d <= wall end
                if d < want then want, what = d, i end
            end
        end
        return want, what, busy, aim
    end
    local function distance(v)
        local at = addr(R.mine.far)
        local want, what, busy, aim = reach(v)
        local now = R.far and X.get(at + 0x10, "f") or want
        now = want + (now - want) * (busy and 0.2 ^ (1 / 12) or 0.5 ^ (1 / 30))      -- 80 % in 0.2 s while they turn or walk, half in 0.5 s if not
        X.set(at + 0x10, "f", now, now) X.set(at + 0x34, "f", want)
        if C.hold and what ~= (R.far or {}).what and (R.fars or 0) < 12 then
            R.fars = (R.fars or 0) + 1
            told(string.format("the reticle marks %s, at %.1f m", FAR[what] or "nothing", want))
        end
        R.far = { what = C.hold and what or nil, want = want, now = now, aim = aim }
    end
    local function view()                           -- player 2's camera, written like the game's
        local v, r, f = C.view2 or R.first, Z.r, X.set                              -- until the screen splits, one behind them
        local mine, real = R.mine and R.mine.status, r and q(r.mcc + 0x58) or 0     -- the game's always changes: it is looked up each time
        if not v or not mine or real == 0 then return end
        local st = addr(mine) + 0x10
        X.fresh(Z.mcc)
        local k = C.sign or -1
        local a, b = math.atan(v.fx * k, v.fz * k), -math.asin(max(-1, min(1, v.fy * k)))
        local ca, sa, cb, sb = cos(a), sin(a), cos(b), sin(b)
        local ha, hb = a / 2, b / 2
        local qx, qy, qz, qw = cos(ha) * sin(hb), sin(ha) * cos(hb), -sin(ha) * sin(hb), cos(ha) * cos(hb)
        local x1, x2, x3, y1, y2, y3, z1, z2, z3 = ca, 0.0, -sa, sa * sb, cb, ca * sb, sa * cb, -sb, ca * cb
        local fov1 = X.get(real + 0x60, "f")
        local fov = C.fov2 or fov1
        f(Z.mcc, "f", v.x, v.y, v.z) f(Z.mcc + 0x10, "f", qx, qy, qz, qw)
        f(Z.mcc + 0x20, "f", v.x, v.y, v.z) f(Z.mcc + 0x30, "f", v.x, v.y, v.z)
        f(Z.mcc + 0x40, "f", qx, qy, qz, qw) f(Z.mcc + 0x54, "f", fov)
        f(st, "f", v.x, v.y, v.z) f(st + 0x10, "f", qx, qy, qz, qw)
        f(st + 0x20, "f", 0, 0, 0) f(st + 0x30, "f", 0, 0, 0, 1)
        f(st + 0x40, "f", b, a, 0) f(st + 0x50, "f", fov, fov, X.get(real + 0x68, "f"), X.get(real + 0x6C, "f"))
        f(st + 0x190, "f", X.get(real + 0x1A0, "f"))
        f(st + 0x60, "f", x1, x2, x3) f(st + 0x70, "f", y1, y2, y3) f(st + 0x80, "f", z1, z2, z3)
        f(st + 0x90, "f", x1, x2, x3, 0, y1, y2, y3, 0, z1, z2, z3, 0, v.x, v.y, v.z, 1)
        local V = { x1, y1, z1, 0, x2, y2, z2, 0, x3, y3, z3, 0, -(v.x * x1 + v.y * x2 + v.z * x3), -(v.x * y1 + v.y * y2 + v.z * y3), -(v.x * z1 + v.y * z2 + v.z * z3), 1 }
        f(st + 0xD0, "f", table.unpack(V))
        local P, W = {}, {}
        for i = 0, 15 do P[i + 1] = X.get(real + 0x120 + 4 * i, "f") end
        local z = math.tan(fov1 * pi / 360) / math.tan(fov * pi / 360)
        P[1], P[6] = P[1] * z, P[6] * z
        f(st + 0x110, "f", table.unpack(P))
        for i = 0, 3 do for j = 0, 3 do
            local w = 0
            for n = 0, 3 do w = w + V[i * 4 + n + 1] * P[n * 4 + j + 1] end
            W[i * 4 + j + 1] = w
        end end
        f(st + 0x150, "f", table.unpack(W))
        if R.mine.far then try("distance of the reticle", distance, v) end
    end
    local function same_view()                      -- for the log: the same sums, done for player 1's camera
        local st = q(Z.r.mcc + 0x58)
        if st == 0 then return end
        local function g(at, n) local o = {} for i = 1, n do o[i] = X.get(st + at + 4 * (i - 1), "f") end return o end
        local e, z, w, rot, pos = g(0x50, 3), g(0x90, 3), g(0xA0, 16), g(0x20, 4), g(0x10, 3)
        local a, b = math.atan(z[1], z[3]), -math.asin(max(-1, min(1, z[2])))
        local V, P, W, worst = g(0xE0, 16), g(0x120, 16), g(0x160, 16), 0
        for i = 0, 3 do for j = 0, 3 do
            local v = 0
            for n = 0, 3 do v = v + V[i * 4 + n + 1] * P[n * 4 + j + 1] end
            worst = max(worst, abs(v - W[i * 4 + j + 1]) / (1 + abs(v)))
        end end
        told(string.format("camera 1: yaw %.3f and computed %.3f, height %.3f and computed %.3f, row Z %.2f/%.2f, position %.2f/%.2f, quaternion %.3f/%.3f, view by projection differs %.4f, fov %.1f and base %.1f", e[2], a, e[1], b, w[9], z[1], w[13], pos[1],
            rot[2], sin(a / 2) * cos(b / 2), worst, X.get(st + 0x60, "f"), X.get(st + 0x64, "f")))
    end
    local function own()                            -- every frame: who each thing belongs to
        local r = Z.r
        local kind = (C.menu or C.off2 or C.down or R.busy or not C.p1 or not C.pad) and 4 or 2      -- the fourth place has no controller
        X.set(Z.kind, "i", kind)
        X.set(Z.unit, "q", q(r.units + 0x20 + 8 * kind))
        give(Z.player, R.cond)
        if R.bag then give(Z.im, R.bag) end
        if R.head then give(Z.head, R.head) end
        if R.centre then give(Z.pm + 0x8, R.centre) end
        if Z.at and C.pad then give(Z.at, C.pad) end
        local m = R.mine                            -- if something of theirs made another camera record, back to their own
        if m.status and q(Z.st) ~= addr(m.status) then
            give(Z.st, m.status)
            R.taken = (R.taken or 0) + 1
            if R.taken <= 3 then told("the game changed player 2's camera record: back to its own") end
        end
        if m.far then give(Z.far, m.far) end
        view()
    end

    ------------------------------------------------ what player 2 asks of the rest of the game
    -- Where the context comes in, and which argument is the object: 0 and 1, functions of the engine; 2, methods of the game; 3, methods of the
    -- game that the animation calls, which may be running for both players at once.
    local POINTS = { { 0x22CF520, 0 }, { 0x24FEB80, 1 }, { 0x24FEB00, 1 }, { 0x24FEC50, 1 }, { 0x24FE920, 1 } }
    local ITS = { { "survivor.player.PlayerCondition", "onHitDamage onHitEmergencyDodge", 2 }, { "survivor.Equipment", "onHitMeleeAttack", 2 },
        { "survivor.player.PlayerLookAt", "onMainUpdateLookAtPosition onSubUpdateLookAtPosition", 3 } }      -- what the weapon and the head point at: it was player 1's reticle
    -- What moves player 1's camera, screen or controller does not get through when player 2 asks for it.
    local QUIET = {
        { "camera.CameraSystem", "switchPlayerCamera switchPlayerSightCamera syncPlayerAngle setOverwriteParam clearOverwriteParam clearOverwriteGimmickParam switchGimmickTwirlerCamera endGimmickTwirlerCamera"
            .. " requestStopGimmickCamera requestStopGimmickSyncPlayerCamera setGimmickTwirlerLimmit exitAllCameraShake applyCameraShakeOffset applyLooseShakeParam playActionCamera stopActionCamera" },
        { "camera.PlayerCameraController", "syncPlayerAngle changeOverwriteParam" },
        { "camera.MainCameraController", "exitCameraShake" },
        { "camera.TwirlerCameraControllerRoot", "setPitch setYaw setPitchRange setYawRange resetPitchRange resetYawRange" },
        { "VibrationManager", "requestAdd requestUpdate requestStop requestTriggerHDVibration" },
        { "gui.GUIMaster", "drawUseItemInfo openTutorial" },
        { "gamemastering.MainFlowManager", "goGameOver goGameOverSimple goGameOverWhite" },
        { "EnemyManager", "areachangePlayer movePlayerSafeRoom" },
        { "escape.EsPlayerMoveSystem", "UpdateChangeFPSMode" },
    }
    local SKIP = sdk.PreHookResult.SKIP_ORIGINAL
    local function mute() if X.inside() then R.muted = (R.muted or 0) + 1 return SKIP end end
    local function methods(class, names, f)         -- every version of those methods
        local want, td = {}, def(class)
        for n in names:gmatch("%S+") do want[n] = true end
        for _, m in ipairs(td and td:get_methods() or {}) do
            local n = m:get_name()
            if want[n] ~= nil then want[n] = false f(m) end
        end
        for n, left in pairs(want) do if left then told("does not exist " .. class .. "." .. n) end end
    end
    local function unit_mine(args) return R.unit ~= nil and sdk.to_int64(args[2]) == R.unit end

    ------------------------------------------------ where the game makes them look
    -- After a perfect dodge or a counter, whoever goes on aiming is turned to that enemy: the camera goes there by itself, and does not listen to
    -- the stick until it is over (EsPlayerMoveSystem.UpdateCameraTwirler). The game asks player 1's camera for it, and turns the body to where
    -- that one looks. For player 2 it is their own camera that goes, with the same sums, and their body follows it.
    local BODY, MOST_LOCKED = 0x164, 4              -- EsPlayerMoveSystem: whether the body turns too; and the seconds after which the stick is given back anyway
    local function turn(d) return (d + pi) % (2 * pi) - pi end
    local function face(o, n, up)                   -- the game asks for it: the point of the enemy, in how many seconds, and whether it also looks up and down. True if it was player 2's
        local mine = X.inside()
        R.faces = (R.faces or 0) + 1
        if R.faces <= 12 then told(string.format("player %d: after a perfect dodge the camera goes to that enemy in %.2f s%s", mine and 2 or 1, n, up and "" or ", only sideways")) end
        if not mine then return false end
        local move = R.cond and comp(R.cond:call("get_GameObject"), N .. "escape.EsPlayerMoveSystem")
        if not o or not move then return true end
        R.lock = { o = o:add_ref(), t = 0, n = max(0.05, min(3, n)), up = up, body = move:read_byte(BODY) ~= 0 }
        move:write_byte(BODY, 0)                    -- it would turn them to where player 1 looks
        return true
    end
    local function look(dt)                         -- while it lasts: how much the camera turns in this frame, to the left and up
        local l = R.lock
        if not l then return end
        l.t = l.t + dt
        if C.down or l.t > l.n + MOST_LOCKED then R.lock = nil return end
        if l.o and l.o:call("isEnableKeep") == true then
            local yaw, pitch = C.eye.towards(l.o:call("getPosition"))
            if yaw then
                if not l.yaw and (R.faces or 0) <= 12 then told(string.format("it is %.0f degrees to the side and %.0f up from where they were looking", turn(yaw - C.yaw) * 180 / pi, (pitch - C.pitch) * 180 / pi)) end
                l.yaw, l.pitch = yaw, pitch
            end
        else l.o = nil end                          -- that enemy no longer counts: it stays where it was going
        if not l.yaw then return end
        local k = min(1, l.t / l.n)
        local side = turn(l.yaw - C.yaw) * k
        if l.body and l.t <= l.n / 0.8 then         -- the body, a fifth of the way on every frame of the game
            local now = C.tr2:call("get_AxisZ")
            local a = math.atan(now.x, now.z)
            a = (a + turn(C.yaw + side - a) * (1 - 0.8 ^ (dt * 60))) / 2
            C.tr2:call("set_Rotation", Quaternion.new(cos(a), 0, sin(a), 0))
        end
        return side, l.up and (l.pitch - C.pitch) * k or 0
    end
    -- Turns that the camera makes by itself (camera.ForceTwirlerParam): the quick turn, the button that puts it behind them, and the ones their
    -- character has written for when something grabs them and the like (camera.lua). With the sums of TwirlerCameraControllerRoot.update: on
    -- every frame it goes, of what is left, as much as the time gone by is of the whole; and with a curve, what the curve says from the start.
    local WATCH, RESET = 2, 1024                    -- InputDefine.Kind
    local presses = {}
    local function pressed(name, kind)              -- as player 2
        presses[name] = presses[name] or def("InputSystem"):get_method(name .. "(offline.InputDefine.Kind)")
        return presses[name]:call(nil, kind) == true
    end
    function R.swing(w)                             -- n seconds, to that yaw and pitch (without one it stays as it is); free: the stick stops it; over: another may take its place
        if R.twirl and not R.twirl.over then return false end
        w.t, w.yaw0, w.pitch0 = 0, C.yaw or 0, C.pitch or 0
        w.yaw, w.pitch = w.yaw or w.yaw0, w.pitch or w.pitch0
        R.twirl = w
        return true
    end
    local function asked(cam, p)                    -- one of their moves wants one, such as the quick turn. What must stay as it is comes with what player 1's camera has
        if p == 0 then return end
        local yaw, pitch, curve = X.get(p + 0x14, "f"), X.get(p + 0x18, "f"), q(p + 0x28)
        if abs(turn(yaw - X.get(cam + 0x11C, "f"))) < 0.001 then yaw = nil else yaw = yaw + ((C.sign or -1) < 0 and pi or 0) end
        if abs(pitch - X.get(cam + 0x118, "f")) < 0.001 then pitch = nil end
        local w = { n = max(0, min(3, X.get(p + 0x10, "f"))), yaw = yaw, pitch = pitch, curve = curve ~= 0 and obj(sdk.to_managed_object(curve)) or nil,
            rate = X.get(p + 0x30, "b") ~= 0 and X.get(p + 0x34, "f") or nil, free = X.get(p + 0x24, "b") ~= 0, over = X.get(p + 0x25, "b") ~= 0 }
        if w.curve then w.curve:add_ref() end
        local ok = R.swing(w)
        R.twirls = (R.twirls or 0) + 1
        if R.twirls <= 6 then told(string.format("quick turn: %.0f degrees to the side and %.0f up in %.2f s%s", turn(w.yaw - (C.yaw or 0)) * 180 / pi, (w.pitch - (C.pitch or 0)) * 180 / pi, w.n, ok and "" or ", but there was another one")) end
    end
    local function behind()                         -- the button for it: PlayerCameraController.onCameraUpdate
        if R.lock or R.twirl and not R.twirl.free or not X.run(pressed, "isDown", RESET) then return end
        local z = C.tr2:call("get_AxisZ")
        local w = { n = 0.5, yaw = math.atan(z.x, z.z), pitch = C.eye and C.eye.level() or -pi / 18, free = true, over = true }
        R.swing(w)
        R.resets = (R.resets or 0) + 1
        if R.resets <= 6 then told(string.format("the camera goes behind player 2: %.0f degrees to the side and %.0f up", turn(w.yaw - C.yaw) * 180 / pi, (w.pitch - C.pitch) * 180 / pi)) end
    end
    local function spin(dt)                         -- how much the one in course turns it on this frame, to the left and up
        local w = R.twirl
        if not w then return end
        w.t = min(w.n, w.t + dt)
        local p = w.n > 0 and w.t / w.n or 1
        local k = w.curve and w.curve:call("evaluate(System.Single)", p) or w.rate or p
        local side, rise = turn(w.yaw - C.yaw) * k, (w.pitch - C.pitch) * k
        if w.curve then side, rise = turn(w.yaw0 + turn(w.yaw - w.yaw0) * k - C.yaw), w.pitch0 + (w.pitch - w.pitch0) * k - C.pitch end
        if p >= 1 or w.free and X.run(pressed, "isOn", WATCH) then R.twirl = nil end
        return side, rise
    end
    -- Some of their moves put the camera in a setting of their choosing (EsPlayerAction_ForceCamKind), and write it straight into player 1's.
    -- While one of player 2's does it, that camera has what player 2's was told before, and afterwards it gets its own back.
    local KIND, NONE = 0x1F4, 13                    -- PlayerCameraController: the setting, which of its kinds, and whether the kind counts
    local function lend_camera()                    -- before; gives what has to be put back
        if not X.inside() then return end
        local c = obj(single("camera.CameraSystem"):call("getCameraController(offline.camera.CameraControlType)", 0))
        if not c or not c:get_type_definition():is_a(N .. "camera.PlayerCameraController") then return end
        local at, f = addr(c) + KIND, R.force or {}
        local was = { at = at, kind = X.get(at, "i"), type = X.get(at + 4, "i"), on = X.get(at + 8, "b") }
        X.set(at, "i", f.kind or NONE, f.type or 0)
        X.set(at + 8, "b", f.type and 1 or 0)
        return was
    end
    local function return_camera(was)               -- after
        local kind, type, on = X.get(was.at, "i"), X.get(was.at + 4, "i"), X.get(was.at + 8, "b") ~= 0
        X.set(was.at, "i", was.kind, was.type)
        X.set(was.at + 8, "b", was.on)
        R.force = (kind ~= NONE or on) and { kind = kind ~= NONE and kind or nil, type = on and type or nil } or nil
        R.forces = (R.forces or 0) + 1
        if R.forces <= 16 then told(string.format("one of their moves sets their camera: %s, %s; player 1's stays in %d", R.force and tostring(R.force.kind) or "as usual", R.force and tostring(R.force.type) or "as usual", was.kind)) end
    end

    -- On controller 2, whatever opens the inventory, the pause menu or the map, and the shortcuts, belongs to the mod's inventory.
    local BITS, WALK = ~(1 << 17 | 1 << 18 | 1 << 19 | 1 << 20 | 0xF << 34), 0x1F      -- WALK: the sticks, walking and jogging
    local function install()
        if R.points then return end
        R.points = {}
        -- the usual ones first and then the context: if they share a function, the same entry does both things
        for _, g in ipairs(QUIET) do methods(g[1], g[2], function(m) sdk.hook(m, mute, nil) end) end
        methods("survivor.player.PlayerCondition", "onHitDamage", function(m) sdk.hook(m, H.hit, nil) end)
        -- The reticle of player 2 is not for player 1's screen: when the game asks for it is written down, and it shows on their half (camera.lua).
        methods("gui.GUIMaster", "drawReticle", function(m) sdk.hook(m, function() if X.inside() then R.mark = C.n return SKIP end end, nil) end)
        methods("camera.CameraSystem", "entryCameraRecoil", function(m)
            sdk.hook(m, function(args)
                if not X.inside() then return end
                try("recoil", C.jump_start, obj(sdk.to_managed_object(args[3])))
                return SKIP
            end, nil)
        end)
        methods("camera.CameraSystem", "entryCameraShake", function(m)
            sdk.hook(m, function(args)
                if not X.inside() then return end
                try("shake", C.shake_start, obj(sdk.to_managed_object(args[3])))
                return SKIP
            end, nil)
        end)
        for _, class in ipairs({ "camera.CameraSystem", "camera.PlayerCameraController" }) do
            methods(class, "StartDodgeForceTwirler", function(m)
                sdk.hook(m, function(args) if try("perfect dodge", face, obj(sdk.to_managed_object(args[3])), sdk.to_float(args[4]), sdk.to_int64(args[5]) & 0xFF ~= 0) or X.inside() then return SKIP end end, nil)
            end)
            methods(class, "EndDodgeForceTwirler", function(m) sdk.hook(m, function() if X.inside() then R.lock = nil return SKIP end end, nil) end)
        end
        methods("escape.player.action.EsPlayerAction_ForceCamKind", "start end", function(m)
            sdk.hook(m, function() thread.get_hook_storage().camera = try("setting of the camera", lend_camera) end, function(ret)
                local was = thread.get_hook_storage().camera
                if was then try("setting of the camera", return_camera, was) end
                return ret
            end)
        end)
        methods("camera.TwirlerCameraControllerRoot", "setForceTwirler", function(m)
            sdk.hook(m, function(args)              -- it is their camera that turns, and not player 1's
                if not X.inside() then return end
                try("turn", asked, sdk.to_int64(args[2]), sdk.to_int64(args[3]))
                return SKIP
            end, nil)
        end)
        for _, m in ipairs(sdk.find_type_definition("hikako.AdaptiveTriggerManager"):get_methods()) do      -- the triggers, if the menu leaves them on
            if m:get_name():find("^setAdaptiveTrigger") then sdk.hook(m, function() if X.inside() and C.set and C.set.triggers == false then return SKIP end end, nil) end
        end
        methods("InputUnit", "updateLightBarColor", function(m) sdk.hook(m, function(args) if unit_mine(args) then return SKIP end end, nil) end)
        methods("InputUnit", "update", function(m)
            sdk.hook(m, function(args) thread.get_hook_storage().mine = unit_mine(args) end, function(ret)
                if not thread.get_hook_storage().mine then return ret end
                local bag = C.bag or {}
                local k, keep = q(R.unit + 0x70), bag.box and 0 or bag.open and WALK or BITS      -- with the inventory open they can only walk, and with the item box not even that
                if bag.box then
                    for at = 0x60, 0x68, 8 do                                                    -- InputUnit: the left stick and the right one, at rest
                        local stick = obj(sdk.to_managed_object(q(R.unit + at)))
                        if stick then stick:call("reset") end
                    end
                end
                if C.waits and C.waits() then keep = keep & ~256 end                         -- between two shells R2 counts for nothing
                if k ~= 0 then for i = 0x10, 0x20, 8 do X.set(k + i, "q", q(k + i) & keep) end end
                R.read = (R.read or 0) + 1
                return ret
            end)
        end)
        -- When an enemy grabs a playable character the game puts its button on the screen both share, and counts controller 1's presses.
        -- Player 2 has their own button and count (C.struggle): without this, player 1 saw it from anywhere and could free them.
        methods("EnemyManager", "StartDrawUIResistActionIcon", function(m)
            sdk.hook(m, function(args)
                local e = R.go and obj(sdk.to_managed_object(args[3]))
                local j = e and obj(e:call("get_JackDominator"))
                local who = j and obj(j:call("get_JackTarget"))
                if not who or addr(who) ~= addr(R.go) then return end
                R.holds = (R.holds or 0) + 1
                if R.holds <= 10 then told("grabbed: the button is only on player 2's side") end
                return SKIP
            end, nil)
        end)
        methods("escape.enemy.common.fsmv2.action.EsEnemyMFsmAction_GrappleBranchBase", "UpdateGacha", function(m)
            sdk.hook(m, function(args) if R.cond and q(sdk.to_int64(args[2]) + 0xB8) == addr(R.cond) then return SKIP end end, nil)      -- _TargetSurvivor
        end)
        for _, p in ipairs(POINTS) do R.points[#R.points + 1] = X.hook(p[1], p[2]) or -1 end
        for _, g in ipairs(ITS) do methods(g[1], g[2], function(m) R.points[#R.points + 1] = X.hook(m:get_function(), g[3]) or -1 end) end
        told("hooks asked for: " .. #R.points)
    end
    local function installed()
        local ok, bad = true, 0
        for i, k in ipairs(R.points) do
            if k < 0 or X.state(k) ~= 2 then bad = bad + 1 if i <= #POINTS then ok = false end end
        end
        return ok, bad
    end
    -- With several threads, something of player 1's could run while player 2's belongings are in place: as long as this character exists, one at a time.
    local THREADS = { { "via.BehaviorManager", "ParallelExecute" }, { "via.behaviortree.BehaviorTreeManager", "MultiThreadUpdate" }, { "via.behaviortree.BehaviorTreeManager", "MultiThreadAppendedUpdate" } }
    local function single_file(on)
        R.was = R.was or {}
        if on and R.motions == nil then
            R.motions = sdk.find_type_definition("via.motion.MotionManager"):get_method("get_MultiThread"):call(nil) == true
            told("motions in several threads: " .. tostring(R.motions))       -- left as it is: what those threads ask takes turns (ITS)
        end
        for i, t in ipairs(THREADS) do
            local td = sdk.find_type_definition(t[1])
            if on then
                local now = td:get_method("get_" .. t[2]):call(nil) == true
                if R.was[i] == nil then R.was[i] = now told(t[2] .. ": " .. tostring(now)) end
                if now then td:get_method("set_" .. t[2]):call(nil, false) end
            elseif R.was[i] ~= nil then
                td:get_method("set_" .. t[2]):call(nil, R.was[i])
                R.was[i] = nil
            end
        end
    end

    ------------------------------------------------ who each object belongs to
    local function family(tr, set, n)               -- an object and everything that hangs from it
        if not tr or n[1] > 300 then return end
        n[1] = n[1] + 1
        local go = tr:call("get_GameObject")
        if go then set[addr(go)] = true end
        local c = obj(tr:call("get_Child"))
        while c do family(c, set, n) c = obj(c:call("get_Next")) end
    end
    local function owners()                         -- the character, what it wears and its weapons, which arrive later
        if not R.go then return end
        local set, n = {}, { 0 }
        family(R.go:call("get_Transform"), set, n)
        local eq = R.cond and obj(R.cond:call("get_Equipment"))
        each(eq and obj(eq:call("get_Arms")), function(a)
            local go = a:call("get_GameObject")
            if go then family(go:call("get_Transform"), set, n) end
        end)
        if R.lent then set[R.lent] = true end
        local had, count, new = R.set or {}, 0, 0
        for a in pairs(set) do count = count + 1 if not had[a] then new = new + 1 X.owner(a, true) end end
        for a in pairs(had) do if not set[a] then X.owner(a, false) end end
        R.set = set
        if new > 0 then told(string.format("objects of player 2: %d, %d new", count, new)) end
    end
    function R.lend(go)                             -- while they use it the mechanism is theirs too; without one, it no longer is
        if R.lent then X.owner(R.lent, false) if R.set then R.set[R.lent] = nil end end
        R.lent = go and addr(go) or nil
        if R.lent then X.owner(R.lent, true) if R.set then R.set[R.lent] = true end end
    end
    function R.as(f, ...) return X.run(f, ...) end  -- do something as if player 2 asked for it

    ------------------------------------------------ weapons and ammo
    -- The mod's inventory is still the one on screen. Weapons and ammo are passed on to the character's own, which is the one the
    -- game looks at to aim, fire and reload, and what is spent in one is written down in the other.
    local GUN = "setSlot(System.Int32, offline.EquipmentDefine.WeaponType, offline.EquipmentDefine.WeaponParts, offline.gamemastering.Item.ID, System.Int32, offline.gamemastering.InventoryManager.ItemExData)"
    local ITEM = "setSlot(System.Int32, offline.gamemastering.Item.ID, System.Int32, offline.gamemastering.InventoryManager.PrimitiveItem, offline.gamemastering.InventoryManager.ItemExData)"
    local SIZE, SLOT = 20, "getSlot(System.Int32)"
    local arms = { guns = {}, ammo = {} }
    local function extra() local o = sdk.create_instance(N .. "gamemastering.InventoryManager.ItemExData"):add_ref() o:call(".ctor()") return o end
    local function slot(i) local o = R.bag:call(SLOT, i) return o and o:call("get_IsBlank") ~= true and o or nil end
    local ROOM = SIZE - 4                           -- the last four places are for ammunition
    -- Like the game's inventory: some weapons take two places side by side, and some only with one of their parts on.
    local function wide(ty)
        arms.wide = arms.wide or {}
        local k = ty .. ":" .. (C.bag.parts[ty] or 0)
        if arms.wide[k] == nil then arms.wide[k] = def("gamemastering.InventoryManager"):get_method("isFatWeapon"):call(nil, ty, C.bag.parts[ty] or 0) == true end
        return arms.wide[k]
    end
    local function room(big)                        -- the first place where it fits; small ones first go next to another small one
        local used, at = {}, nil
        for _, g in ipairs(arms.guns) do used[g.at], used[g.at + (g.big and 1 or 0)] = true, true end
        for i = 0, ROOM - 2, 2 do
            local a, b = used[i], used[i + 1]
            if not a and not b then at = at or i elseif not big and not (a and b) then return a and i + 1 or i end
        end
        return at
    end
    local function seat(ty)                         -- puts that weapon in its inventory, if it fits; tells how it went
        local bag, big = C.bag, wide(ty)
        local at = room(big)
        if not at then return end
        bag.meet(ty)
        local ks = bag.kinds_of(ty)
        local ok = R.bag:call(GUN, at, ty, bag.parts[ty] or 0, ks[1] or 0, floor(C.thrown[ty] and min(bag.mag[ty], bag.size[ty]) or bag.mag[ty]), extra())
        local g = { at = at, ty = ty, big = big }
        arms.guns[#arms.guns + 1] = g
        for _, k in ipairs(ks) do
            local known = k <= 0 or #arms.ammo >= SIZE - ROOM
            for _, o in ipairs(arms.ammo) do known = known or o.id == k end
            if not known then arms.ammo[#arms.ammo + 1] = { id = k, at = ROOM + #arms.ammo } end
        end
        return g, tostring(ok)
    end
    local function clear(i)                         -- takes out the weapon number i of the ones it has
        local g = table.remove(arms.guns, i)
        return slot(g.at) and tostring(R.bag:call("removeSlot(System.Int32)", g.at)) or "on its own"       -- the game already did it with the last grenade
    end
    local function sort_out()                       -- its inventory follows the list of weapons: what was given away goes out, what was received comes in
        local list, said, want, have = H.gun().list, {}, {}, {}
        arms.list = list
        for _, a in ipairs(list) do want[a.w] = true end
        for i = #arms.guns, 1, -1 do
            local ty = arms.guns[i].ty
            if want[ty] then have[ty] = true else said[#said + 1] = ty .. " out " .. clear(i) end
        end
        for _, a in ipairs(list) do
            if not have[a.w] then
                local g, ok = seat(a.w)
                said[#said + 1] = a.w .. " " .. (g and ok .. (g.big and " wide" or "") or "waits for room")
            end
        end
        told("weapons in its inventory: " .. table.concat(said, ", "))
    end
    local function stock()                          -- once per character
        local gun = H.gun()
        arms = { guns = {}, ammo = {} }
        gun.list = gun.list or H.arsenal()
        if #gun.list == 0 then gun.list = { { w = 21 }, { w = 4 } } end
        R.bag:call("set_CurrentSlotSize", SIZE)
        for i = 0, SIZE - 1 do if slot(i) then R.bag:call("removeSlot(System.Int32)", i) end end
        sort_out()
    end
    -- Grenades are weapons that run out. The game takes one off the place they are in, and when it was the last one of that place
    -- it empties the place and the hand; how many there are in all is in the mod's inventory, which fills the place again.
    local function toss(g)
        local bag, ty, o = C.bag, g.ty, slot(g.at)
        local now = o and o:call("get_Number") or 0
        if g.n and now < g.n and not bag.real then bag.stack(ty, now - g.n) end      -- bag.real: with endless ammunition they are not counted
        local want = floor(min(bag.mag[ty] or 0, bag.size[ty]))
        if o and want > now then o:call("add", want - now) elseif o and want > 0 and want < now then o:call("reduce", now - want)
        elseif not o and want > 0 then
            R.bag:call(GUN, g.at, ty, bag.parts[ty] or 0, 0, want, extra())
            if R.asked == ty then R.again_ty = ty end
        end
        if want <= 0 and R.asked == ty then R.asked = nil end       -- none left: the hand stays empty, as with player 1, until they choose another weapon
        o = slot(g.at)
        g.n = o and want > 0 and o:call("get_Number") or 0
        if g.n > 0 and not g.told then g.told = true told(string.format("weapon %d is thrown: %d of %d, up to %s in one place", ty, g.n, floor(bag.mag[ty]), tostring(o:call("get_MaxNumber")))) end
    end
    function R.most(id)                             -- how many of that ammunition go in one place
        for _, a in ipairs(arms.ammo) do if a.id == id and a.most then return a.most end end
        return 60
    end
    local function balance()                        -- both inventories end up the same; runs as player 2
        local bag = C.bag
        if arms.list ~= H.gun().list then sort_out() end
        for _, g in ipairs(arms.guns) do
            local o = not C.thrown[g.ty] and slot(g.at)
            if C.thrown[g.ty] then toss(g) elseif o then
                local now = o:call("get_Number")
                if g.n and bag.mag[g.ty] ~= g.n then                -- the mod's inventory changed it
                    local d = floor(bag.mag[g.ty]) - now
                    if d > 0 then o:call("add", d) elseif d < 0 then o:call("reduce", -d) end
                    now = o:call("get_Number")
                end
                g.n = max(0, now)
                bag.mag[g.ty] = g.n
            end
        end
        for _, a in ipairs(arms.ammo) do
            local o = slot(a.at)
            local now = o and o:call("get_ItemID") == a.id and o:call("get_Number") or 0
            if a.n and now < a.n then bag.left[a.id] = max(0, floor(bag.left[a.id] or 0) - (a.n - now)) end
            local want = floor(min(bag.left[a.id] or 0, a.most or 20))
            if want ~= now then
                if o and want > now then o:call("add", want - now) elseif o and want > 0 then o:call("reduce", now - want)
                elseif o then R.bag:call("removeSlot(System.Int32)", a.at)      -- the last ones were given away, or endless ammunition was turned off
                else R.bag:call(ITEM, a.at, a.id, want, nil, extra()) end
                o = slot(a.at)
                now = o and o:call("get_Number") or 0
            end
            if o and not a.most then a.most = max(1, o:call("get_MaxNumber") or 20) told(string.format("ammunition %d: up to %s per slot, %s left", a.id, tostring(a.most), tostring(bag.left[a.id]))) end
            a.n = now
        end
    end
    local function ask(ty)
        local g
        for _, o in ipairs(arms.guns) do if o.ty == ty then g = o end end
        if not g then                               -- it was waiting for room: one that is not in the hand makes way for it, and waits in its place
            for i = #arms.guns, 1, -1 do
                if not g and arms.guns[i].ty ~= H.gun().ty then
                    local out = arms.guns[i].ty
                    X.run(clear, i)
                    g = X.run(seat, ty)
                    told(string.format("weapon %d makes room for %d: %s", out, ty, tostring(g ~= nil)))
                end
            end
        end
        if not g then return note(C.T("CANNOT CARRY THAT ONE", "ESA NO LA PUEDE LLEVAR"), 90) end
        local ok = X.run(function() return R.bag:call("equipSlot(System.Int32)", g.at) end)
        R.asked, R.picks = ty, (R.picks or 0) + 1
        if R.picks <= 20 then told(string.format("asks for weapon %d: %s", ty, tostring(ok))) end
    end
    function R.pick(i)                              -- from the inventory or the D-pad
        local a = H.gun().list[i]
        if a then ask(a.w) end
    end
    -- Whether the weapon in the hand can be reloaded is a mark in the inventory, and the game only works it out for player 1's
    -- (InventoryManager.update). Without it player 2's Square and the reload of an empty magazine do nothing.
    local function mark()                           -- runs as player 2
        if not R.bag:call("get_MainSlot") then return false end                 -- with empty hands the game's function fails
        R.bag:call("UpdateenableReloadMainSlot")
        return R.bag:call("enableReloadMainSlot") == true
    end
    local function reloading(down)                  -- every frame
        local can, bag, ty, on = X.run(mark), C.bag, H.gun().ty, C.loading == true
        if not ty or not bag.mag[ty] or (H.gun().cat or 0) >= C.knife then return end       -- there is nothing to reload in a knife or a grenade
        if down & (H.B.SQUARE | H.B.R2) ~= 0 and not can and bag.mag[ty] <= 0 then bag.rescue() end
        if down & H.B.SQUARE ~= 0 and not on then arms.wish = C.n + 30 end
        local late = arms.wish == C.n and not on
        if on == (arms.on == true) and not late then return end
        arms.on, arms.wish, R.loads = on, nil, (R.loads or 0) + 1
        if R.loads > 40 then return end
        local left = 0
        for _, k in ipairs(bag.kinds_of(ty)) do left = left + (bag.left[k] or 0) end
        told(string.format("%s weapon %d: %s of %s in the magazine, %d left, can reload %s", late and "did not reload" or on and "reloading" or "end of the reload of", ty, tostring(bag.mag[ty]), tostring(bag.size[ty]), left, tostring(can)))
    end
    local function hands()                          -- what is in the hand, for the rest of the mod
        local gun, eq = H.gun(), obj(R.cond:call("get_Equipment"))
        local ty = R.cond:call("get_EquipWeaponType") or 0
        local a = eq and ty > 0 and obj(eq:call("get_EquipWeapon")) or nil
        if not a then
            gun.ok = false
            R.empty = (R.empty or 0) + 1            -- weapons take a while to arrive: ask for it again
            if R.again_ty and R.again_ty == R.asked and R.empty > 5 then R.again_ty = nil ask(R.asked)      -- grenades from another place
            elseif R.empty % 60 == 0 and R.empty <= 600 and R.asked then ask(R.asked) end
            if not R.asked and R.empty == 30 then gun.ty, gun.cat = nil, nil told("the hands are empty") end     -- the last grenade was thrown
            return
        end
        R.empty, R.again_ty = 0, nil
        if gun.ty == ty and gun.arm_addr == addr(a) then gun.ok = true return end
        gun.ty, gun.arm, gun.arm_addr, gun.ok = ty, a:add_ref(), addr(a), true
        gun.cat = WT:get_method("getCategory"):call(nil, ty)
        for i, w in ipairs(gun.list or {}) do if w.w == ty then gun.k = i end end
        R.guns = (R.guns or 0) + 1
        if R.guns <= 20 then told(string.format("has weapon %d in the hand, motions %s", ty, H.moves())) end
    end

    ------------------------------------------------ bringing it in
    local function candidates()                     -- where it can come from, best first
        local mine, list, file = C.p1:call("get_SurvivorType"), {}, nil
        local want = mine == 0 and 2 or 0           -- never the character player 1 is using
        each(single("SurvivorManager"):call("get_PrefabInfoList"), function(i)
            local role, ty, pf = i:call("get_RoleType"), i:call("get_SurvivorType"), obj(i:call("get_Prefab"))
            local path = pf and tostring(pf:call("get_Path")) or ""
            if role == 1 or not R.listed then told(string.format("prefab: role %s, character %s, status %s, %s", tostring(role), tostring(ty), tostring(i:call("get_Status")), path)) end
            if role ~= 1 or not pf then return end
            if ty == mine then file = file or path else list[#list + 1] = { info = i:add_ref(), ty = ty, path = path, how = "from the game's list" } end
        end)
        R.listed = true
        table.sort(list, function(a, b) return (a.ty == want and -1 or a.ty) < (b.ty == want and -1 or b.ty) end)
        if file and not (list[1] and list[1].ty == want) then
            local p = file:gsub(string.format("%04d", H.codes[mine] or 0), string.format("%04d", H.codes[want] or 0))
            if p ~= file then table.insert(list, 1, { ty = want, path = p, how = "from its file" }) end
        end
        return list
    end
    local function show(c, on)
        if not c then return end
        local eq = obj(c:call("get_Equipment"))
        local a = eq and obj(eq:call("get_EquipWeapon"))
        c:call("get_GameObject"):call("set_DrawSelf", on)
        local g = a and a:call("get_GameObject")
        if g then g:call("set_DrawSelf", on) end
    end
    local function stop()                           -- nothing is left changed
        X.on(false)
        try("areas", X.clear, true)
        try("threads", single_file, false)
        try("forbidden buttons", function()
            local was = R.param and obj(single("InputSystem"):get_field("Inhibit"))
            if was then R.param:call("set_Inhibit", was) end
            R.param = nil
        end)
        for _, k in ipairs({ "stage", "cond", "go", "bag", "head", "centre", "set", "lent", "unit", "twirl", "lock", "force", "asked", "empty", "hidden", "deaf", "by_hand", "first", "twin", "far" }) do R[k] = nil end
        Z, C.real = {}, nil
    end
    local function leave(why, failed)
        told("leaves: " .. why)
        if not failed then R.list = nil end         -- the next time it looks for it again: what is left of this list are second choices
        if C.real then try("enemies", H.let_go, R.cond) end
        if R.go and R.go:call("get_Valid") == true then
            local dead, eq = {}, R.cond and obj(R.cond:call("get_Equipment"))
            try("weapons", each, eq and obj(eq:call("get_Arms")), function(a) local g = a:call("get_GameObject") if g then dead[#dead + 1] = g:add_ref() end end)
            dead[#dead + 1] = R.go
            local kill = sdk.find_type_definition("via.GameObject"):get_method("destroy")
            for _, g in ipairs(dead) do try("remove", function() if g:call("get_Valid") == true then kill:call(nil, g) end end) end
        end
        if C.real then
            C.forget()
            if not C.leaving then C.tr2 = C.p1 and C.p1:call("get_GameObject"):call("get_Transform"):add_ref() or nil end      -- the screen stays split
        end
        R.stage, R.t = "leave", C.n
    end
    local function fail(why)
        R.fails = R.fails + 1
        log.info("the playable character could not be used: " .. why)
        if R.list and #R.list == 0 then R.list = nil end
        if R.fails >= MOST then C.who = "companion" told("a companion takes its place") end
        leave(why, true)
    end
    function R.lost()                               -- gone with the scene
        if not R.stage then return end
        told("it went away with the scene, it was in " .. R.stage)
        stop()
        R.list, R.again = nil, C.n + 60
    end
    local function guard()                          -- the game's main character has to stay player 1
        if not Z.r or not C.p1 or not R.cond or q(Z.r.sm + 0x50) ~= addr(R.cond) then return end
        C.p1:add_ref()
        X.set(Z.r.sm + 0x50, "q", addr(C.p1))
        told("the game took player 2 as the main one: giving it back")
    end
    local function create(e)
        local sm, tag = single("SurvivorManager"), "NPC"        -- as a player, the game would write it down as player 1's and fire their cameras and areas
        local p, rot, z = H.side()
        R.first = { x = p.x - z.x * 1.8, y = p.y + 1.6, z = p.z - z.z * 1.8, fx = z.x, fy = 0, fz = z.z }
        own()
        local folder, pf = sm:call("getInstantiateFolder", 1), e.info and e.info:call("get_Prefab") or e.pf
        told(string.format("asking for character %d, folder %s, tag %s", e.ty, tostring(folder and folder:call("get_Path")), tag))
        X.run(function()
            local go = obj(pf:call("instantiate(via.vec3, via.Quaternion, via.Folder)", Vector3f.new(p.x, p.y, p.z), rot, folder))
            if not go then return end
            R.go = go:add_ref()
            owners()
            go:call("set_Tag", tag)
            local c = obj(comp(go, PLAYER))
            if not c then return end
            R.cond = c:add_ref()
            c:call("set_SurvivorType", e.ty)
        end)
        if not R.go then return "the game did not create it" end
        if not R.cond then return "it is not a playable character" end
        own()
        told(string.format("created: %s, already started %s, tag %s, the main one is still 1: %s", tostring(R.go:call("get_Name")), tostring(R.cond:call("get_isStarted")), tostring(R.go:call("get_Tag")), tostring(q(Z.r.sm + 0x50) == addr(C.p1))))
    end
    local function ready()                          -- becomes player 2
        local c = R.cond
        C.forget()
        C.real, C.p2, C.type2, C.tr2 = true, c, c:call("get_SurvivorType"), R.go:call("get_Transform"):add_ref()
        C.yaw = nil                                 -- they start looking where player 1 looks
        H.settle()
        c:call("setPosition", (H.side()))
        R.head, R.bag = obj(c:call("get_HeadJoint")), obj(c:call("get_Inventory")):add_ref()
        if R.head then R.head:add_ref() end
        try("center", function()
            local j = obj(single("PlayerManager"):call("get_CurrentPlayerCOG"))
            j = j and obj(C.tr2:call("getJointByName", j:call("get_Name")))
            R.centre = j and j:add_ref() or nil
        end)
        own()
        try("weapons of the playable", function() X.run(stock) X.run(balance) end)
        if arms.guns[1] then ask(arms.guns[1].ty) end
        local h, name = c:call("get_HitPointController"), H.names[C.type2] or "Character"
        told(string.format("is player 2: controller %s, health %s of %s, camera %s, motions %s", tostring(obj(c:call("get_Controller")) ~= nil), tostring(h and h:call("get_CurrentHitPoint")), tostring(h and h:call("get_DefaultHitPoint")), tostring(C.view2 ~= nil), H.moves()))
        log.info(name .. " (playable) is player 2.")
        R.stage, R.t, R.fails, R.list = "ready", C.n, 0, nil
    end
    function R.step()                               -- every frame, with player 1 in the game
        if C.menu then R.t = R.t and R.t + 1 return end
        R.busy = H.busy()
        R.want = C.joined and not C.leaving and C.who == "playable" or nil
        local st, t = R.stage, C.n - (R.t or 0)
        if not st then
            if not R.want or C.p2 or C.sweeping or R.busy or C.n < (R.again or 0) then return end
            R.stage, R.t = "hooks", C.n
            told("starts")
            install()
        elseif st == "leave" then                    -- what breaks from the character still runs as player 2
            if t < 12 then return end
            stop()
            R.again = C.n + 30
        elseif st == "ready" then
            if not R.want then return leave("on request") end
            guard()
            if R.busy ~= (R.hidden == true) then R.hidden = R.busy show(R.cond, not R.busy) end      -- there are no two Carlos in a scene
            if C.n % 30 == 0 then                   -- the story went on with the character player 2 has: they take the other one
                R.twin = not R.busy and C.p1:call("get_SurvivorType") == C.type2 and (R.twin or 0) + 1 or nil
                if R.twin == 4 then return leave("player 1 has that character now") end
            end
        elseif R.busy then return leave("a scene started")
        elseif not R.want then return leave("on request")
        elseif st == "hooks" then
            local ok, bad = installed()
            if ok and (t >= 30 or R.hooked) then    -- the first time, a moment for the game to go through them
                if not R.hooked then R.hooked = true told(string.format("hooks in place after %d frames, %d missing", t, bad)) end
                R.list = R.list or candidates()
                R.stage, R.t = "choose", C.n
            elseif t > 900 then fail("the hooks could not be placed") end
        elseif st == "choose" then
            local e = table.remove(R.list, 1)
            if not e then return fail("the game has no character for this") end
            R.one = e
            told(string.format("trying character %d, %s: %s", e.ty, e.how, e.path))
            if e.info then e.info:call("load()")
            else
                e.pf = sdk.create_instance("via.Prefab"):add_ref()
                e.pf:call(".ctor()")
                e.pf:call("set_Path", e.path)
                if e.pf:call("get_Exist") ~= true then return told("that file does not exist") end
                e.pf:call("set_Standby", true)
            end
            R.stage, R.t = "load", C.n
        elseif st == "load" then
            local e = R.one
            local now = e.info and e.info:call("get_Status") or not e.info and e.pf:call("get_Ready")
            if now ~= e.s then e.s = now told("loading: " .. tostring(now) .. " after " .. t .. " frames") end
            if now == 3 or now == true then
                local r, why = roots()
                if not r then return fail(why) end
                single_file(true)
                build(r)
                plug()
                X.on(true)
                own()
                same_view()
                why = create(e)
                if why then return fail(why) end
                R.stage, R.t = "start", C.n
            elseif t > 1500 then told("it did not finish loading") R.stage = "choose" end
        elseif st == "start" then
            guard()
            local c = R.cond
            local ch = obj(c:call("get_CostumeChanger"))
            local on, dressed = c:call("get_isStarted") == true, ch == nil or obj(ch:call("get_Body")) ~= nil and ch:call("get_NowChanging") ~= true
            if t % 60 == 0 then told(string.format("after %d frames: started %s, with a body %s", t, tostring(on), tostring(dressed))) end
            if on and (dressed and t > 20 or t > 420) then
                if not obj(c:call("get_Inventory")) or not obj(c:call("get_Equipment")) then return fail("its inventory or equipment is missing") end
                ready()
            elseif t > 900 then fail("it did not start") end
        end
    end
    function R.frame()                              -- every frame, before the game moves the characters
        if R.stage ~= "start" and R.stage ~= "ready" then return end
        if R.go:call("get_Valid") ~= true then
            local was = C.real
            R.lost()
            if was then C.forget() end
            return
        end
        local r, why = roots()
        if not r then return leave(why) end
        if r.key ~= Z.r.key then told("the game moved its data: preparing the areas again") build(r) end
        plug()
        if C.n % 30 == 0 or C.n - R.t < 30 then owners() end
        if C.n % 60 == 0 then single_file(true) end
        own()
        if R.by_hand then local u = unit(2) if u then u:call("update") end end
    end
    function R.after() if C.real and Z.r then view() end end     -- camera 2 has already moved
    function R.anew()                               -- player 2 joins: what failed before counts no more
        R.list, R.fails = nil, 0
    end

    ------------------------------------------------ driving it
    local prev = 0
    function R.control()                            -- every frame
        local c = C.p2
        if not c then return end                    -- it is leaving
        local b, lx, ly, rx, ry, tx, ty = 0, 0, 0, 0, 0, 0, 0
        if C.pad and not C.menu and not C.off2 then
            b = C.pad:call("get_Button") or 0
            local l, r = C.pad:call("get_AxisL"), C.pad:call("get_AxisR")
            lx, ly, rx, ry = l.x, l.y, r.x, __session.tilt(r.y)
            if C.eye and C.eye.ready() then r = C.pad:call("get_RawAxisR") tx, ty = r.x, __session.tilt(r.y) end      -- what the game's own camera reads
            if C.down then b, lx, ly = 0, 0, 0 end
        end
        local down = b & ~prev
        prev = b
        try("break_free", C.struggle, down)
        b, down = try("inventory", C.bag_keys, b, down) or b, C.keys_down or down
        if C.bag.box then b, down, lx, ly, rx, ry, tx, ty = 0, 0, 0, 0, 0, 0, 0, 0 end      -- at the item box they stay still and look at it, as player 1 does
        local now = os.clock()
        local dt = min(0.05, max(0.005, now - (C.t or now)))
        C.t = now
        local held = c:call("get_IsJack") == true
        C.hold, C.loading, C.jog = c:call("get_IsHold") == true, c:call("get_IsReload") == true or nil, c:call("get_IsJog") == true
        C.order = C.jog and 8 or 1
        rx, ry = abs(rx) < 0.18 and 0 or rx, abs(ry) < 0.18 and 0 or ry
        if C.yaw then
            -- As fast as the same stick turns player 1's (camera.lua); without the game's numbers, at a speed of the mod's own.
            local left, rise, moved
            if C.eye then left, rise, moved = C.eye.turn(tx, ty, C.hold, dt) end
            local k = __session.turn(left and 1 or C.hold and 1.3 or 2.6, C.hold)
            if left then left, rise = left * k, rise * k else left, rise, moved = -rx * k * dt, ry * k * 0.7 * dt, rx ~= 0 or ry ~= 0 end
            try("camera behind", behind)
            local a, b = try("perfect dodge", look, dt)      -- the game has them looking at an enemy
            if a then R.twirl = nil else a, b = try("turn", spin, dt) end
            if a then left, rise, moved = a, b, false end
            local up, side = C.jump_step(moved)
            C.yaw = (C.yaw + left + side) % (2 * pi)
            C.pitch = C.eye and C.eye.pitch(C.pitch, rise + up, dt) or max(-1.0, min(0.9, C.pitch + rise + up))
        end
        lx, ly = C.stick(lx, ly)
        local m, yaw = min(1, sqrt(lx * lx + ly * ly)), C.yaw or 0
        local fx, fz = sin(yaw), cos(yaw)
        C.power, C.dir, C.tap = m, nil, down
        if m > 0 and not held then
            local dx, dz = fx * ly - fz * lx, fz * ly + fx * lx
            local l = sqrt(dx * dx + dz * dz)
            C.dir = Vector3f.new(dx / l, 0, dz / l)
        end
        try("hands", hands)
        if C.n % 3 == 0 then try("ammunition of the playable", X.run, balance) end
        try("reloading", reloading, down)
        try("items", C.items, down)
        try("hits", H.wounds)
        if C.n % 10 == 0 then try("grabbed", H.grabbed) end
        try("grab motions", C.held_moves, held)
        -- for the log: that the controller gets there, and how it moves
        if m > 0.6 and not held and R.unit and not C.menu then
            local st = q(R.unit + 0x60)
            local got = st ~= 0 and X.get(st + 0x5C, "f") or 0
            R.deaf = got < 0.1 and (R.deaf or 0) + 1 or 0
            if R.deaf == 40 and not R.by_hand then R.by_hand = true told("the game does not read controller 2 by itself, reads " .. tostring(R.read or 0) .. ": it is read from here") end
        end
        local mv = C.n % 6 == 0 and H.moves() or nil
        if mv and mv ~= R.mv and (R.mvs or 0) < 120 then R.mv, R.mvs = mv, (R.mvs or 0) + 1 told("motions: " .. mv) end
        if C.n % 600 == 0 then
            local e, mixed, n, zones, inside, turns, waits, late = X.stats()
            local p = C.tr2:call("get_Position")
            told(string.format("summary: enters %s, mixes %s, turns %s (%s waited, %s given up), objects %s, areas %s, inside %s, requests held back %s, reads of the controller %s, at %.1f %.1f %.1f, aims %s, jogs %s, event %s", tostring(e), tostring(mixed), tostring(turns), tostring(waits), tostring(late), tostring(n), tostring(zones), tostring(inside),
                tostring(R.muted or 0), tostring(R.read or 0), p.x, p.y, p.z, tostring(C.hold), tostring(C.jog), tostring(c:call("get_IsEvent"))))
        end
    end
    return R
end
