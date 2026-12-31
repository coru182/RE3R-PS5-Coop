-- Player 2's camera and reticle, with the game's own numbers. Every character brings the settings of their camera
-- (camera.PlayerCameraPositionSetting): from how far, how high and with how much zoom they are seen standing, jogging, hurt or
-- aiming each kind of weapon, and how quickly it goes from one to the other. The game only uses player 1's. Here player 2 gets
-- the ones of their own character, with the steps of camera.PlayerCameraController.updateCameraPosition, and the right stick
-- turns the camera like camera.TwirlerCameraControllerRoot. If something is missing or makes no sense, coop.lua uses its own.
function __camera(C, H)
    local N = "offline."
    local floor, max, min, abs, sin, cos, sqrt, pi = math.floor, math.max, math.min, math.abs, math.sin, math.cos, math.sqrt, math.pi
    local exp, ln, atan = math.exp, math.log, math.atan
    local try, comp, addr, single, obj = H.try, H.comp, H.addr, H.single, H.obj
    local M = { logs = 0, fails = 0, seen = {}, tries = 0 }
    C.eye = M
    local function told(s) if M.logs < 160 then M.logs = M.logs + 1 log.info("[camera] " .. s) end end
    local function mix(a, b, k) return a + (b - a) * k end
    local function wrap(a) return (a + pi) % (2 * pi) - pi end
    -- Everything the game softens is written as "this part of the way in this time" (DampingParam). How much of it fits in this frame:
    local function pace(rate, time, dt) return (time <= 0 or rate >= 1) and 1 or 1 - exp(ln(1 - max(0, rate)) * dt / time) end
    local function sane(x, from, to) return type(x) == "number" and x >= from and x <= to end      -- not a number is never between two
    local function option(id, usual)                -- what is chosen in the game's own options
        local o = single("OptionManager")
        local v = o and o:call("getOptionData(offline.OptionManager.ID)", id)
        if type(v) ~= "number" then return usual end
        return v >= 0x80000000 and v - 0x100000000 or v
    end

    ------------------------------------------------ the settings
    local KIND = { [0] = "standing", "jogging", "hurt", "aiming", "grabbed", "in a mechanism", "jogging and aiming", "dodging", "down", "getting up",
        "punching", "in a perfect dodge", "dodging with the knife" }
    local NOTHING = 13                              -- camera.Kind
    local known = {}
    local function pair(o, at) return { o:read_float(at), o:read_float(at + 4) } end
    local function read(go, tp)                     -- one camera.PlayerCameraTransitionParam, read once
        local a = addr(tp)
        if known[a] and known[a].who == addr(go) then return known[a] end
        local p = obj(tp:call("get_Param"))
        local o = p and sdk.create_instance(N .. "camera.CameraPositionParam")       -- the game's own class puts it in the world
        if not o then return nil end
        o = o:add_ref()
        o:call(".ctor(via.GameObject, offline.camera.PlayerCameraTransitionParam)", go, tp)
        local e = { who = addr(go), o = o, p = p:add_ref(), tp = tp:add_ref(), into = pair(tp, 0x18), out = tp:read_byte(0x28) ~= 0 and pair(tp, 0x20) or nil,
            fov = p:read_float(0x88), follow = pair(p, 0x8C), tight = p:read_byte(0x94) ~= 0 and pair(p, 0x98) or nil, near = pair(p, 0xA8),
            limits = p:read_byte(0xB0) ~= 0 and pair(p, 0x20) or nil }
        e.curve = e.tight and obj(p:get_field("TightRate")) or nil
        if e.curve then e.curve = e.curve:add_ref() end
        if not sane(e.fov, 15, 120) then error("a zoom of " .. tostring(e.fov)) end
        known[a] = e
        return e
    end
    local function now_at(set, forced)              -- what that character is doing, for the camera; for player 2, as player 2. One of their moves may have chosen it
        local k = forced and forced.kind or set:call("getKind")
        if k == nil or k == NOTHING then return nil end
        local t = forced and forced.type or set:call("getKindType(offline.camera.Kind)", k)
        return k, t, obj(set:call("getParam(offline.camera.Kind, System.UInt32)", k, t))
    end
    local function fighting(set) return set:call("IsBattleMode") == true end
    local function describe(name, k, t, e)          -- for the log: once for each character and situation
        local key = name .. k .. " " .. tostring(t)
        if M.seen[key] then return end
        M.seen[key] = true
        local p = e.p
        told(string.format("%s %s (%d, %s): from %s %s, side %.2f, height %.2f, back %.2f; distance %.2f, %.2f in a fight; zoom %.1f; follows %.2f in %.2f s%s; comes in %.2f in %.2f s%s; what is free starts at %.2f %.2f %.2f",
            name, KIND[k] or "?", k, tostring(t), tostring(p:get_field("_JointName")), tostring(p:read_dword(0x40)), p:read_float(0x50), p:read_float(0x54), p:read_float(0x58), p:read_float(0xA0), p:read_float(0xA4),
            e.fov, e.follow[1], e.follow[2], e.tight and string.format(" or %.2f in %.2f", e.tight[1], e.tight[2]) or "", e.into[1], e.into[2],
            e.out and string.format(", and leaves %.2f in %.2f", e.out[1], e.out[2]) or "", p:read_float(0x70), p:read_float(0x74), p:read_float(0x78))
            .. (e.limits and string.format("; up and down from %.0f to %.0f", e.limits[1], e.limits[1] + e.limits[2]) or ""))
    end
    local function place(e, q, fight)               -- where that setting puts it: the point it looks from, where what is free starts, and how far
        local t, a = e.o:call("getTargetPosition(via.Quaternion)", q), e.o:call("getAvoidPosition(via.Quaternion)", q)
        return { t.x, t.y, t.z, a.x, a.y, a.z, e.o:call(fight and "getBattleGazeDistance(via.Quaternion)" or "getGazeDistance(via.Quaternion)", q), e.fov }
    end

    ------------------------------------------------ where it goes
    local S                                         -- where it is, on its way from one situation to the next
    local function written(v, at)                   -- those places as the character has them: ahead, up and to the side
        local c, s = cos(at.yaw), sin(at.yaw)
        local function to(i) local x, z = v[i] - at[1], v[i + 2] - at[3] return x * c - z * s, v[i + 1] - at[2], x * s + z * c end
        local x, y, z = to(1)
        local ax, ay, az = to(4)
        return { x, y, z, ax, ay, az, v[7], v[8] }
    end
    local function turned(v, at)                    -- the opposite: where they are now
        local c, s = cos(at.yaw), sin(at.yaw)
        local function to(i) return at[1] + v[i] * c + v[i + 2] * s, at[2] + v[i + 1], at[3] - v[i] * s + v[i + 2] * c end
        local x, y, z = to(1)
        local ax, ay, az = to(4)
        return { x, y, z, ax, ay, az, v[7], v[8] }
    end
    local function follow(e, angle)                 -- how closely it goes after them; some settings hold on tighter depending on which way they move
        if not e.curve then return e.follow[1], e.follow[2] end
        local k = max(0, min(1, e.curve:call("evaluate(System.Single)", angle)))
        return mix(e.follow[1], e.tight[1], k), mix(e.follow[2], e.tight[2], k)
    end
    local function settings(go)                     -- the character's own component
        if M.who == addr(go) and M.set then return M.set end
        if M.who ~= addr(go) then M.who, M.set, M.tries, M.was, S = addr(go), nil, 0, nil, nil end
        if M.tries > 40 or C.n < (M.wait or 0) then return nil end
        M.wait, M.tries = C.n + 15, M.tries + 1
        local c = comp(go, N .. "camera.PlayerCameraPositionSetting")
        if c and obj(c:get_field("UserData")) then M.set = c:add_ref()
        elseif M.tries == 41 then told("player 2 does not bring the settings of their camera") end
        return M.set
    end
    -- The camera also turns by itself when one of those situations begins, ends or has lasted for a while, as it is written for that character
    -- (userdata.PlyaerCameraForceTwirlerUserData): when something grabs them, for example. PlayerCameraController.updateForceTwirlerTrigger.
    local WHEN, TURNS = { [0] = "begins", "ends", "lasts" }, "getForceTwirlerParam(offline.camera.Kind, System.UInt32, offline.camera.userdata.PlyaerCameraForceTwirlerUserData.TriggerType)"
    local function all_turns(set)                   -- for the log: what there is
        local u, s = obj(set:get_field("ForceTwirlerUserData")), {}
        H.each(u and obj(u:get_field("SettingList")), function(o)
            local a, w = obj(o:get_field("Trigger")), obj(o:get_field("Twirler"))
            if #s > 40 or not a or not w then return end
            s[#s + 1] = string.format("%s %s %s%s: %s %.0f %.0f in %.2f s %s%s%s%s%s", KIND[a:read_dword(0x10)] or "?", tostring(a:get_field("KindDetailType")), WHEN[a:read_dword(0x20)] or "?", a:read_dword(0x20) == 2 and string.format(" %.2f s", a:read_float(0x24)) or "",
                w:read_dword(0x10) == 0 and "from who grabs" or "from the body", w:read_float(0x20), w:read_float(0x24), w:read_float(0x30), w:read_byte(0x34) ~= 0 and "s" or "", w:read_byte(0x35) ~= 0 and "u" or "", w:read_byte(0x36) ~= 0 and "f" or "", w:read_byte(0x37) ~= 0 and "o" or "", w:read_byte(0x38) ~= 0 and "c" or "")
        end)
        told(string.format("turns that their camera makes by itself, %d: %s", #s, table.concat(s, "; ")))
    end
    local function by_itself(set, k, t, dt)
        local was, o, when, it, its = M.was, nil, 2, k, t
        if not was then M.was = { k = k, t = t, left = 0 } all_turns(set) return end
        local function ask(k, t, when) return obj(set:call(TURNS, k, t, when)) end
        if was.k == k and was.t == t then
            if was.left <= 0 then return end
            was.left = was.left - dt
            if was.left > 0 then return end
            was.left, o = 0, ask(k, t, 2)
        else
            when, o = 0, ask(k, t, 0)
            if not o then when, o, it, its = 1, ask(was.k, was.t, 1), was.k, was.t end
            local late = ask(k, t, 2)
            late = late and obj(late:get_field("Trigger"))
            if late then was.left = late:read_float(0x24) end
            was.k, was.t = k, t
        end
        local w = o and obj(o:get_field("Twirler"))
        if not w then return end
        local from, tr = w:read_dword(0x10), nil
        if from == 1 then tr = C.tr2
        elseif from == 0 then
            local d = obj(C.p2:call("get_JackDominator"))
            local who = d and obj(d:call("get_JackOwner"))
            local g = who and obj(who:call("get_Object"))
            tr = g and g:call("get_Transform")
            if not tr then return end               -- nobody has them any more
        end
        local a, e = w:call("get_Angle"), tr and tr:call("get_EulerAngle") or { x = 0, y = 0 }
        -- the game writes where its camera's Z points, which is the other way from where it looks; the body's already comes turned around
        local yaw, pitch, n = a.y + e.y + (from == 1 and 0 or pi), a.x + e.x, w:read_float(0x30)
        if not (sane(yaw, -20, 20) and sane(pitch, -2, 2) and sane(n, 0, 10)) then
            if not M.odd then M.odd = true told(string.format("%s (%d, %s) %s: a turn to %s %s in %s s, which is left out", KIND[it] or "?", it, tostring(its), WHEN[when], tostring(yaw), tostring(pitch), tostring(n))) end
            return
        end
        local curve = w:read_byte(0x38) ~= 0 and obj(single("camera.CameraSystem"):call("getRegulerCurve(offline.camera.CameraInterpolateCurve)", 0)) or nil
        local ok = C.R.swing({ n = n, yaw = w:read_byte(0x34) ~= 0 and yaw or nil, pitch = w:read_byte(0x35) ~= 0 and pitch or nil, curve = curve and curve:add_ref(),
            free = w:read_byte(0x36) ~= 0, over = w:read_byte(0x37) ~= 0 })
        M.turns = (M.turns or 0) + 1
        if M.turns <= 12 then told(string.format("%s (%d, %s) %s: their camera turns %.0f degrees to the side and %.0f up in %.2f s%s", KIND[it] or "?", it, tostring(its), WHEN[when],
            w:read_byte(0x34) ~= 0 and wrap(yaw - (C.yaw or 0)) * 180 / pi or 0, w:read_byte(0x35) ~= 0 and (pitch - (C.pitch or 0)) * 180 / pi or 0, n, ok and "" or ", but there was another turn")) end
    end
    function M.level()                              -- how high it looks when a button puts it behind them, as their character has it written; without it, what the game uses
        local a = M.set and M.set:call("getDefultPitch")
        return sane(a, -1.2, 1.2) and a or -pi / 18
    end
    local function step(q, yaw, fx, fy, fz, p)
        local go = C.p2:call("get_GameObject")
        local set = settings(go)
        if not set then return nil end
        local now, at = os.clock(), { p.x, p.y, p.z, yaw = yaw }
        local dt = min(0.05, max(0.005, now - (M.t or now)))
        M.t, M.dt = now, dt
        local k, t, tp = C.R.as(now_at, set, C.R.force)
        local e = tp and read(go, tp) or S and S.e  -- with nothing of its own, the game stays in the one before
        if not e then return nil end
        if k then M.kind = k if C.R.swing and not M.alone then
            local fine, why = pcall(by_itself, set, k, t, dt)
            if not fine then M.alone = true told("ERROR the turns it makes by itself: " .. tostring(why)) end
        end end
        if tp then describe(C.name2 or "player 2", k, t, e) end
        if C.n >= (M.look or 0) then M.look, M.fight = C.n + 15, C.R.as(fighting, set) end
        if not S then S = { e = e, k = 1, angle = 0 }
        elseif S.e ~= e then                        -- another one comes in; if the last was still on its way, it leaves from where it got to
            local was = S.e
            S.from = S.k >= 0.95 and was or written(S.v, S.at)
            S.e, S.k, S.way = e, 0, was.out or e.into
        end
        if S.k < 1 then S.k = S.k + (1 - S.k) * pace(S.way[1], S.way[2], dt) if S.k > 0.999 then S.k, S.from = 1, nil end end
        local v, rate, time = place(e, q, M.fight), follow(e, S.angle)
        if S.from then
            local u = S.from.o and place(S.from, q, M.fight) or turned(S.from, at)
            for i = 1, 8 do v[i] = mix(u[i], v[i], S.k) end
            if S.from.o then
                local r, s = follow(S.from, S.angle)
                rate, time = mix(r, rate, S.k), mix(s, time, S.k)
            end
        end
        S.v, S.at = v, at
        for i = 1, 6 do
            if not sane(v[i] - at[(i - 1) % 3 + 1], -4, 4) then error(string.format("%s puts it %.1f %.1f %.1f away from them", KIND[k or 0] or "?", v[1] - at[1], v[2] - at[2], v[3] - at[3])) end
        end
        if not (sane(v[7], 0.05, 8) and sane(v[8], 15, 120)) then error(string.format("a distance of %s and a zoom of %s", tostring(v[7]), tostring(v[8]))) end
        local dx, dy, dz = v[1] - (S.x or v[1]), v[2] - (S.y or v[2]), v[3] - (S.z or v[3])
        if not S.x or dx * dx + dy * dy + dz * dz > 9 then S.x, S.y, S.z, S.far, dx, dy, dz = v[1], v[2], v[3], v[7], 0, 0, 0 end      -- brought back by the mod, or the first time
        local w = pace(rate, time, dt)
        S.x, S.y, S.z = S.x + dx * w, S.y + dy * w, S.z + dz * w
        if dx * dx + dz * dz > 1e-8 then S.angle = (wrap(atan(dx, dz) - yaw - pi) + pi) * 180 / pi end      -- 0 and 360 away from the camera, 180 towards it
        local near = S.from and S.from.o and { mix(S.from.near[1], e.near[1], S.k), mix(S.from.near[2], e.near[2], S.k) } or e.near
        S.far = S.far + (v[7] - S.far) * pace(near[1], near[2], dt)
        local o = M.out or {}
        M.out = o
        o.ax, o.ay, o.az = v[4], v[5], v[6]
        o.x, o.y, o.z = S.x - fx * S.far, S.y - fy * S.far, S.z - fz * S.far
        o.fov = max(15, min(120, v[8] * (1 + 0.02 * M.wide())))
        return o
    end
    function M.wide()                               -- the width chosen in the game's options, which the game adds to every zoom
        if C.n >= (M.asked or 0) then M.asked, M.width = C.n + 60, max(-20, min(20, option(47, 0))) end
        return M.width
    end
    -- On every frame, with the camera already turned: q is its turn, yaw and f where it looks and p where the character stands. Gives where it
    -- would be if nothing were in the way (x y z), from where that has to be looked at (ax ay az) and the zoom; or nothing.
    function M.step(q, yaw, fx, fy, fz, p)
        if M.off then return nil end
        local ok, e = pcall(step, q, yaw, fx, fy, fz, p)
        if ok then M.fails = 0 return e end
        M.fails, S = M.fails + 1, nil
        if M.fails <= 3 then told("ERROR " .. tostring(e)) end
        if M.fails >= 3 then M.off, M.kind = true, nil told("the camera of player 2 is the mod's own") end
        return nil
    end
    function M.reset() S, known, M.who, M.set, M.kind, M.first, M.was = nil, {}, nil, nil, nil, nil, nil end      -- player 2 left, or is another one
    -- When what was in the way is gone, how much of what is missing it goes back in this frame: like player 1's.
    function M.away() return M.back and pace(M.back[1], M.back[2], M.dt or 1 / 60) or 0.12 end

    ------------------------------------------------ how fast the stick turns it
    -- What is written for player 1's camera (userdata.TwirlerCameraSettings), which is the same for everyone. The curves are read once.
    local function curve(o, name)
        local c, v = obj(o:get_field(name)), {}
        if not c then error("without " .. name) end
        for i = 0, 64 do
            v[i] = c:call("evaluate(System.Single)", i / 64)
            if not sane(v[i], -10, 1000) then error(name .. " gives " .. tostring(v[i])) end
        end
        return function(x)
            x = max(0, min(1, x)) * 64
            local i = min(63, floor(x))
            return mix(v[i], v[i + 1], x - i)
        end
    end
    local function wheel()
        if M.wheel or M.stuck then return M.wheel end
        if C.n < (M.again or 0) then return nil end
        M.again = C.n + 30
        local s = single("camera.CameraSystem")
        local c = s and obj(s:call("get_BusyCameraController"))
        if not c or not c:get_type_definition():is_a(N .. "camera.PlayerCameraController") then return nil end      -- during a scene there is another one
        local ok, e = pcall(function()
            local o = obj(c:get_field("TwirlerCameraSettings"))
            if not o then error("the camera of player 1 has no settings") end
            local a = obj(c:get_field("_AvoidRate"))        -- a DampingFloat
            if a then M.back = { a:read_float(0x1C), a:read_float(0x18) } end
            local w = { input = curve(o, "InputCurve"), up = curve(o, "InputPitchLimitCurve"), normal = curve(o, "NormalSpeedCurve"), aiming = curve(o, "HoldSpeedCurve"),
                speed = o:get_field("TwirlSpeed"), limits = pair(o, 0x38), soft = pair(o, 0x40), v = 0, held = 1, to = 1 }
            if not sane(w.speed, 10, 2000) or w.input(1) <= 0 then error("a speed of " .. tostring(w.speed)) end
            if not sane(w.limits[1], -90, 0) or not sane(w.limits[1] + w.limits[2], 0, 90) then error(string.format("limits of %.0f and %.0f", w.limits[1], w.limits[2])) end
            return w
        end)
        if not ok then M.stuck = true told("the stick turns the camera at the mod's own speed: " .. tostring(e)) return nil end
        M.wheel = e
        local function some(f, n) local s = {} for i = 0, n do s[#s + 1] = string.format("%.2f", f(i / n)) end return table.concat(s, " ") end
        told(string.format("turning: %.0f degrees per second, options %s and %s; softened %.2f in %.2f s; from %.0f to %.0f up and down; away from a wall, %s; the game aims by itself: %s", e.speed, tostring(option(8, 60)), tostring(option(9, 60)), e.soft[1], e.soft[2], e.limits[1], e.limits[1] + e.limits[2],
            M.back and string.format("%.2f in %.2f s", M.back[1], M.back[2]) or "as it was", s:call("get_IsAimAssist") == true and "yes" or "no"))
        told("turning: by how far the stick is, " .. some(e.input, 10) .. "; up and down, " .. some(e.up, 5) .. "; by where it looks, " .. some(e.normal, 6) .. ", and aiming, " .. some(e.aiming, 6))
        return e
    end
    function M.ready() return wheel() ~= nil end
    -- While aiming, the game slows the stick down when something to aim at is under the reticle, as much as the level chosen in its options
    -- (PlayerCameraController.updateAimAssistRate): twice as much for a moment when it gets there, and little by little to what it says.
    -- Player 2 can have a level of their own, from the menu of the mod.
    local function brake(w, dt)
        if C.n >= (w.level_at or 0) then
            w.level_at = C.n + 60
            local o, own = single("OptionManager"), __session and __session.set and __session.set.assist or -1
            local a, level = o and obj(o:call("get_AimAssist")), own >= 0 and own or min(100, option(35, 0))
            local function at(name, usual) local c = a and obj(a:get_field(name)) local v = c and c:call("evaluate(System.Single)", level) return sane(v, 0, 5) and v or usual end
            local rate = own == 0 and 1 or own > 0 and at("RateCurve", 1) or own < 0 and o and o:call("get_CameraAimAssistRate")
            w.slow = sane(rate, 0, 1) and rate or 1
            w.ease = { at("DampingRateCurve", 0.8), at("DampingTimeCurve", 0.2) }
            local s = string.format("aiming at something slows the stick down to %.2f (level %s), %.2f in %.2f s", w.slow, tostring(level), w.ease[1], w.ease[2])
            if s ~= w.level_s then w.level_s = s told(s) end
        end
        local far = C.R and C.R.far
        local to = M.kind == 3 and far and far.aim and w.slow or 1
        if to < 1 and w.to >= 1 then w.held = max(0, 2 * to - 1) end
        w.to = to
        w.held = w.on == M.kind and w.held + (to - w.held) * pace(w.ease[1], w.ease[2], dt) or to
        w.on = M.kind
        return w.held
    end
    -- x and y: the stick as it comes, because the game's curve already leaves out its small movements. How much it turns in this frame, to the
    -- left and up, before what is chosen in the mod's options; and whether it moved. Nothing if the game's numbers are not there.
    function M.turn(x, y, aims, dt)
        local w = wheel()
        if not w then return nil end
        if C.n >= (w.asked or 0) then w.asked, w.o8, w.o9 = C.n + 60, option(8, 60), option(9, 60) end
        if M.kind then aims = M.kind == 3 end       -- the game goes by the setting its camera is in, not by the button
        local m = w.input(min(1, sqrt(x * x + y * y)))
        local want = m * w.speed * (15 + max(0, min(300, aims and w.o9 or w.o8))) / 75
        w.v = w.v + (want - w.v) * pace(w.soft[1], w.soft[2], dt)
        local k = w.v * pi / 180 * dt * brake(w, dt)
        local side = (aims and w.aiming or w.normal)((C.pitch or 0) / pi + 0.5)
        local up = (M.kind or 0) < 2 and not aims and w.up(abs(y)) or 1      -- standing and jogging, a stick that is barely up or down counts for less
        return -x * k * side, y * k * up, m > 0.02
    end
    function M.pitch(now, up, dt)                   -- as far up and down as the game lets player 1's look; if it narrows, it goes back little by little
        local l = S and S.e.limits or M.wheel and M.wheel.limits
        local lo, hi = -1.0, 0.9
        if l then lo, hi = l[1] * pi / 180, (l[1] + l[2]) * pi / 180 end
        local to = now + up
        if to > hi then return max(hi, min(to, now - 2.5 * dt)) end
        if to < lo then return min(lo, max(to, now + 2.5 * dt)) end
        return to
    end
    function M.towards(t)                           -- where it has to look, sideways and up, to leave that point under the reticle: it turns around the point it follows
        if not S or not S.x or not t then return nil end
        local x, y, z = t.x - S.x, t.y - S.y, t.z - S.z
        local d = sqrt(x * x + z * z)
        if not sane(d, 0.2, 200) or t.x == 0 and t.y == 0 and t.z == 0 then return nil end      -- right on top of it there is nowhere to look; the game does the same
        return atan(x, z), atan(y, d)
    end

    ------------------------------------------------ the reticle
    -- The game asks for it on every frame in which the weapon is up (GUIMaster.drawReticle). For player 2 playable.lua holds that order
    -- back and writes down when it was; here the same piece shows on their half, with their weapon and how settled their aim is.
    local OUT = 20                                  -- frames it takes to go
    function M.reticle(gun)                         -- true when there is nothing else to draw
        local R, P = C.R, __pieces
        if not C.real or not R or not R.mark or not P or not P.get("reticle") then return false end
        local late = C.n - R.mark
        local quick = P.h.quick                     -- with the D-pad on screen the game hides it
        if late > OUT or quick and quick.used == P.n then return true end
        if C.n >= (M.colours or 0) then M.colours, M.tint, M.laser, M.none = C.n + 60, option(42, 3), option(15, 0), option(43, 0) ~= 0 end
        if M.none then return true end              -- without a reticle, as chosen in the game's options
        local v = M.v or {}
        M.v = v
        v.bye = late > 2
        if not v.bye then
            local eq = C.p2:call("get_Equipment")
            local rate = eq:call("get_IsReticleFit") == true and 100 or eq:call("get_ReticleFitPoint")
            v.rate = type(rate) == "number" and max(0, min(100, rate)) or 0
            v.ty, v.cat = gun.ty, gun.cat
            v.sight = (gun.ty == 1 or gun.ty == 21) and (C.bag and C.bag.parts[gun.ty] or 0) & 2 ~= 0      -- with this part they have a laser
            v.tint, v.laser = M.tint, M.laser
        end
        return P.reticle(v) == true
    end

    ------------------------------------------------ for the log
    -- What the game does with player 1's camera, to compare: which setting it has, and how far the one worked out here falls from the real one.
    function M.watch()
        if not C.p1 then M.first = nil return end
        if C.n % 10 ~= 0 or M.off then return end
        local go = C.p1:call("get_GameObject")
        local W = M.first
        if not W or W.who ~= addr(go) then
            local c = comp(go, N .. "camera.PlayerCameraPositionSetting")
            W = { who = addr(go), set = c and c:add_ref(), n = 0, same = 0 }
            M.first = W
        end
        if not W.set or W.broken then return end
        local ok, e = pcall(function()
            local k, t, tp = now_at(W.set)
            if not tp then return end
            local e = read(go, tp)
            if not e then return end
            describe(C.name1 or "player 1", k, t, e)
            W.same = W.e == e and W.same + 1 or 0
            W.e = e
            if W.same < 12 or W.n >= 16 or W.last == e then return end
            local s = single("camera.CameraSystem")
            local busy = s and obj(s:call("get_BusyCameraController"))
            if not busy or not busy:get_type_definition():is_a(N .. "camera.PlayerCameraController") then return end
            local q, c = s:call("get_CameraRotation"), s:call("get_CameraPosition")
            local fight = fighting(W.set)
            local v = place(e, q, fight)
            local bx, by, bz = 2 * (q.x * q.z + q.w * q.y), 2 * (q.y * q.z - q.w * q.x), 1 - 2 * (q.x * q.x + q.y * q.y)     -- its Z, which looks back
            local far = sqrt((c.x - v[1]) ^ 2 + (c.y - v[2]) ^ 2 + (c.z - v[3]) ^ 2)
            local off = sqrt((c.x - v[1] - bx * v[7]) ^ 2 + (c.y - v[2] - by * v[7]) ^ 2 + (c.z - v[3] - bz * v[7]) ^ 2)
            local _, cam = H.main()
            local fov = cam and cam:call("get_FOV") or 0
            W.last, W.n = e, W.n + 1
            told(string.format("%s %s for a while: the real camera is at %.2f and here it would be at %.2f, %.2f m apart; zoom %.1f, and here %.1f", C.name1 or "player 1", KIND[k] or "?", far, v[7], off, fov, v[8] * (1 + 0.02 * M.wide())))
        end)
        if not ok then W.broken = true told("player 1's cannot be compared: " .. tostring(e)) end
    end
    return M
end
