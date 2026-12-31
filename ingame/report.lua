-- What goes into the report (re3coop.txt) besides what each part writes as it works: in which part of the game they are, every time it
-- changes, and a picture of everything that is going on when a player marks a moment in the menu (session.lua).
-- coop.lua hands over what this needs in __report(C, H).
function __report(C, H)
    local N, floor, sqrt, min = "offline.", math.floor, math.sqrt, math.min
    local single, obj, each, addr, alive = H.single, H.obj, H.each, H.addr, H.alive
    local R = { n = 0, places = 0 }
    C.report = R
    local WIDE = 440                                -- the program outside cuts what is longer than 600 characters
    local AFTER, EVERY = 5, 60                      -- how many more looks after a mark, and frames between them
    local NEAR, MOST = 40, 12                       -- metres and how many enemies

    ------------------------------------------------ words
    local function line(what, s)                    -- a long one goes in several, cut between two words
        local tag = string.format("[mark %d] %s", R.n, what)
        while #s > WIDE do
            local k = WIDE
            while k > 1 and s:sub(k, k) ~= " " do k = k - 1 end
            if k == 1 then k = WIDE end
            log.info(tag .. s:sub(1, k))
            s, tag = s:sub(k + 1), string.format("[mark %d]   ... ", R.n)
        end
        log.info(tag .. s)
    end
    local function part(what, f, ...)               -- if one fails, the others are written all the same
        local ok, s = pcall(f, ...)
        if not ok then s = "could not be read: " .. tostring(s) end
        if s then line(what .. ": ", s) end
    end
    local known = {}
    local function name(enum, v)                    -- the game's own name for one of its numbers
        if type(v) ~= "number" then return "?" end
        if not known[enum] then
            local all = {}
            pcall(function()
                for _, f in ipairs(sdk.find_type_definition(N .. enum):get_fields()) do
                    local k = f:is_static() and f:get_data(nil)
                    if type(k) == "number" and not all[k] then all[k] = f:get_name() end
                end
            end)
            known[enum] = all
        end
        return known[enum][v] or tostring(v)
    end
    local function yes(v) return v == true and "yes" or "no" end
    local function list(t) return #t > 0 and table.concat(t, "; ") or "none" end

    ------------------------------------------------ in which part of the game
    local function story()
        local s, f = single("gamemastering.ScenarioSequenceManager"), single("gamemastering.MainFlowManager")
        return name("ScenarioDefine.ScenarioNo", s and s:call("get_CurrentScenarioNo")), name("gamemastering.MainFlowManager.Difficulty", f and f:call("get_CurrentDifficulty"))
    end
    local function place(p)
        local a = p and obj(p:call("get_StayArea"))
        if not a then return "?" end
        return name("gamemastering.Location.ID", a:call("get_StayLocationID")) .. "/" .. name("gamemastering.Map.ID", a:call("get_StaySceneMapID"))
    end
    local function where()
        local s, d = story()
        local at = place(C.p1)
        local now = s .. " " .. d .. " " .. at
        if now == R.now or R.places >= 300 then return end
        R.now, R.places = now, R.places + 1
        log.info(string.format("[place] part %s of the story, difficulty %s, player 1 in %s, frame %d", s, d, at, C.n))
    end

    ------------------------------------------------ a moment
    local function person(i)
        local p = C["p" .. i]
        if not p or not alive(p) then return "not in the game" end
        local tr = p:call("get_GameObject"):call("get_Transform")
        local at, q, h = tr:call("get_Position"), tr:call("get_Rotation"), obj(p:call("get_HitPointController"))
        local turn = math.atan(2 * (q.w * q.y + q.x * q.z), 1 - 2 * (q.x * q.x + q.y * q.y)) * 180 / math.pi
        local life = i == 2 and C.life or nil
        return string.format("%s at %.2f %.2f %.2f turned %.0f, in %s, health %s of %s%s, weapon %s, aims %s, grabbed %s, in a scene %s, started %s", H.names[p:call("get_SurvivorType")] or "character " .. tostring(p:call("get_SurvivorType")),
            at.x, at.y, at.z, turn, place(p), tostring(h and h:call("get_CurrentHitPoint")), tostring(h and h:call("get_DefaultHitPoint")), life and life.now and string.format(" (theirs %s of %s)", tostring(life.now), tostring(life.full)) or "",
            tostring(p:call("get_EquipWeaponType")), yes(p:call("get_IsHold")), yes(p:call("get_IsJack")), yes(p:call("get_IsEvent")), yes(p:call("get_isStarted")))
    end
    local function motion(i)
        local p = C["p" .. i]
        local m = p and alive(p) and obj(p:call("get_Motion"))
        return m and C.layers and C.layers(m) or nil
    end
    local function screen()
        local s, out = C.session or {}, {}
        local c1, c2 = H.cameras()
        for i, c in ipairs({ c1 or false, c2 or false }) do
            local ok, t = pcall(function()
                local at = c:call("get_GameObject"):call("get_Transform"):call("get_Position")
                return string.format("camera %d at %.2f %.2f %.2f zoom %.1f", i, at.x, at.y, at.z, c:call("get_FOV"))
            end)
            out[i] = ok and t or "camera " .. i .. " missing"
        end
        return string.format("split %s, player 2 %s as %s%s, a menu of the game %s, their inventory %s, down %s; %s, %s, setting %s", yes(C.view ~= nil), tostring(s.stage), tostring(C.who), C.real and " (the playable one)" or "",
            yes(C.menu), yes(C.bag and C.bag.open), yes(C.down), out[1], out[2], tostring(C.eye and C.eye.kind))
    end
    local function arms()                           -- player 2's weapons with what is in each one, and what they carry
        local bag, gun, out = C.bag or {}, H.gun() or {}, {}
        for _, a in ipairs(gun.list or {}) do out[#out + 1] = string.format("%s%d with %s of %s", a.w == gun.ty and "in hand " or "", a.w, tostring(bag.mag and bag.mag[a.w]), tostring(bag.size and bag.size[a.w])) end
        local left = {}
        for id, n in pairs(bag.left or {}) do if n > 0 then left[#left + 1] = string.format("%d x%d", id, floor(n)) end end
        table.sort(left)
        return string.format("%s; carries %s; healing items %d; reloading %s", list(out), #left > 0 and table.concat(left, ", ") or "nothing", #(bag.heal or {}), yes(C.loading))
    end
    local function enemies()
        local spots, all, out = {}, 0, {}
        for i = 1, 2 do
            local p = C["p" .. i]
            spots[i] = p and alive(p) and p:call("get_GameObject"):call("get_Transform"):call("get_Position") or false
        end
        local m = single("EnemyManager")
        each(m and m:call("get_ActiveEnemyList"), function(e)
            all = all + 1
            local at, d, far = e:call("get_GameObject"):call("get_Transform"):call("get_Position"), {}, math.huge
            for i = 1, 2 do
                local p = spots[i]
                local k = p and sqrt((at.x - p.x) ^ 2 + (at.y - p.y) ^ 2 + (at.z - p.z) ^ 2)
                d[i], far = k and string.format("%.1f", k) or "-", min(far, k or far)
            end
            if far > NEAR then return end
            local th, h = obj(e:call("get_Think")), obj(e:call("get_HitPoint"))
            out[#out + 1] = { far, string.format("%s %s/%s m, health %s, after %s, live %s", th and th:get_type_definition():get_full_name():match("[^.]+$") or "?", d[1], d[2], tostring(h and h:call("get_CurrentHitPoint")),
                tostring(H.after and H.after(e) or "?"), yes(e:call("get_IsLive"))) }
        end)
        table.sort(out, function(a, b) return a[1] < b[1] end)
        for i = 1, #out do out[i] = i <= MOST and out[i][2] or nil end
        return string.format("%d in all; %s", all, list(out))
    end
    local function going()
        local h, m, k, a, x = __stats()
        local n, last = 0, nil
        for e, t in pairs(H.errors or {}) do n, last = n + t, e end
        return string.format("co-op %.2f ms (max %.1f), hooks %s, waits %s, memory %s KB, errors so far %d%s", a or 0, x or 0, tostring(h), tostring(m), tostring(k), n, last and ", one of them " .. last or "")
    end
    function R.mark(who, why)                       -- who: the player that asked for it; why: when nobody did. Gives its number
        R.n = R.n + 1
        local s, d = story()
        line("", string.format("================ %s, frame %d, part %s of the story, difficulty %s", why or "marked by player " .. tostring(who or "?"), C.n, s, d))
        for i = 1, 2 do
            part("player " .. i, person, i)
            part("player " .. i .. " moves", motion, i)
        end
        part("player 2's weapons", arms)
        part("screen", screen)
        part("enemies", enemies)
        part("controllers", function() return tostring(C.pads_s) .. ", player 2's " .. tostring(C.pad_id) end)
        part("options", __session and __session.told or function() return nil end)
        part("the mod", going)
        R.left, R.at = AFTER, C.n + EVERY
        return R.n
    end
    function R.step()                               -- every frame
        if R.left and C.n >= R.at then              -- what is wrong usually goes on for a while: a few more looks
            for i = 1, 2 do
                part("later, player " .. i, person, i)
                part("later, player " .. i .. " moves", motion, i)
            end
            R.left, R.at = R.left - 1, C.n + EVERY
            if R.left <= 0 then R.left = nil line("", "================ end") end
        end
        if C.n % 120 == 77 and C.p1 then where() end
    end
    return R
end
