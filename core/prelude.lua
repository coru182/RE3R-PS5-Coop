-- Parte del nucleo escrita en Lua: eventos, json, archivos y una interfaz de relleno.
local core = ...
local pcall, type, tostring, pairs, ipairs = pcall, type, tostring, pairs, ipairs
local trace = debug.traceback

-- Todo lo que el mod pida y no exista queda anotado en el informe.
local function strict(name, t)
    _G[name] = setmetatable(t, { __index = function(_, k)
        core.count("API sin implementar", name .. "." .. tostring(k))
    end })
    return t
end

------------------------------------------------------------------- eventos
local events, shown = {}, {}
local function add(ev, fn)
    assert(type(fn) == "function", "se esperaba una funcion")
    local l = events[ev]
    if not l then l = {} events[ev] = l end
    l[#l + 1] = fn
end
strict("re", {
    on_frame = function(f) add("frame", f) end,
    on_draw_ui = function(f) add("draw_ui", f) end,
    on_script_reset = function(f) add("reset", f) end,
    on_config_save = function(f) add("config_save", f) end,
    on_pre_application_entry = function(n, f) add("pre:" .. n, f) end,
    on_application_entry = function(n, f) add("post:" .. n, f) end,
    -- Elementos de la interfaz del juego: se disparan solo dentro de la consola.
    on_pre_gui_draw_element = function(f) add("pre_gui_element", f) end,
    on_gui_draw_element = function(f) add("gui_element", f) end,
    msg = function(m) core.log("info", m) end,
})
local function fire(ev)
    local bad = 0
    for _, fn in ipairs(events[ev] or {}) do
        local ok, err = xpcall(fn, trace)
        if not ok then
            bad = bad + 1
            local key = tostring(err):match("^[^\n]*")
            core.count("errores en eventos", key)
            if not shown[key] then shown[key] = true core.log("error", "[" .. ev .. "] " .. tostring(err)) end
        end
    end
    return bad
end

function sdk.get_primary_camera()
    local view = sdk.call_native_func(nil, sdk.find_type_definition("via.SceneManager"), "get_MainView")
    return view and view:call("get_PrimaryCamera")
end
setmetatable(sdk, { __index = function(_, k) core.count("API sin implementar", "sdk." .. tostring(k)) end })
strict("log", {
    info = function(m) core.log("info", m) end, warn = function(m) core.log("warn", m) end,
    error = function(m) core.log("error", m) end, debug = function(m) core.log("debug", m) end,
})
local storage = {}
strict("thread", {
    get_id = core.thread, get_hash = core.thread,
    get_hook_storage = function() return core.storage() or storage end,
})
-- Si no hay disco (adentro del juego), los archivos viven en memoria hasta cerrar.
local files, dirty = {}, {}
function __guardado(p, d) files[p] = d end          -- lo que habia guardado de otra sesion
function __pendiente()                               -- el proximo archivo que hay que guardar
    local p = next(dirty)
    if p then dirty[p] = nil return p, files[p] end
end
local function read(p) return files[p] or core.read(p) end
local function write(p, d)
    if not core.write(p, d) then
        -- solo las opciones y el inventario (.json) valen la pena; los .txt son registros del mod
        if files[p] ~= d and p:match("^[%w_. -]+%.json$") then dirty[p] = true end
        files[p] = d
        core.count("archivos en memoria", p)
    end
    return true
end
strict("fs", {
    read = function(p) return read(p) end,
    write = function(p, d) return write(p, d) end,
    glob = function() return {} end,
})
local rf = { __index = function(_, k) core.count("API sin implementar", "reframework:" .. tostring(k)) end }
reframework = setmetatable({
    is_drawing_ui = function() return true end, is_key_down = function() return false end,
    get_game_name = function() return "re3" end, get_tag = function() return "re3core" end,
    get_commit_hash = function() return "re3core" end, get_commit_count = function() return 0 end,
    is_openvr_loaded = function() return false end, is_openxr_loaded = function() return false end,
}, rf)

---------------------------------------------------------------------- json
local esc = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t", ["\b"] = "\\b", ["\f"] = "\\f" }
local function quote(s)
    return '"' .. s:gsub('[%c"\\]', function(c) return esc[c] or string.format("\\u%04x", c:byte()) end) .. '"'
end
local function dump(v, ind, lvl, seen)
    local t = type(v)
    if t == "nil" then return "null" elseif t == "boolean" then return tostring(v)
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "null" end
        if math.type(v) == "integer" then return tostring(v) end
        local s = string.format("%.17g", v)
        return s:find("[.eE]") and s or s .. ".0"      -- que al leerlo siga siendo decimal
    elseif t == "string" then return quote(v)
    elseif t ~= "table" then error("json: no se puede guardar un " .. t) end
    assert(not seen[v], "json: tabla circular")
    seen[v] = true
    local out, n = {}, #v
    local nl = ind and "\n" .. string.rep(" ", ind * (lvl + 1)) or ""
    local isarr = n > 0
    for k in pairs(v) do if math.type(k) ~= "integer" or k < 1 or k > n then isarr = false break end end
    if isarr then
        for i = 1, n do out[i] = nl .. dump(v[i], ind, lvl + 1, seen) end
    else
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for i, k in ipairs(keys) do out[i] = nl .. quote(tostring(k)) .. (ind and ": " or ":") .. dump(v[k], ind, lvl + 1, seen) end
    end
    seen[v] = nil
    if #out == 0 then return isarr and "[]" or "{}" end
    local tail = ind and "\n" .. string.rep(" ", ind * lvl) or ""
    return (isarr and "[" or "{") .. table.concat(out, ",") .. tail .. (isarr and "]" or "}")
end
local unesc = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
local function parse(s)
    local value
    local function ws(i) return s:find("[^ \t\r\n]", i) or #s + 1 end
    local function str(i)
        local out = {}
        i = i + 1
        while true do
            local j = s:find('["\\]', i)
            if not j then error("json: texto sin cerrar") end
            out[#out + 1] = s:sub(i, j - 1)
            if s:sub(j, j) == '"' then return table.concat(out), j + 1 end
            local c = s:sub(j + 1, j + 1)
            if c == "u" then
                local cp = tonumber(s:sub(j + 2, j + 5), 16) or error("json: \\u invalido")
                i = j + 6
                if cp >= 0xD800 and cp < 0xDC00 and s:sub(i, i + 1) == "\\u" then
                    local lo = tonumber(s:sub(i + 2, i + 5), 16) or error("json: \\u invalido")
                    cp = 0x10000 + (cp - 0xD800) * 0x400 + (lo - 0xDC00)
                    i = i + 6
                end
                out[#out + 1] = utf8.char(cp)
            else
                out[#out + 1] = unesc[c] or error("json: escape invalido")
                i = j + 2
            end
        end
    end
    local lit = { ["true"] = true, ["false"] = false }
    function value(i)
        i = ws(i)
        local c = s:sub(i, i)
        if c == '"' then return str(i) end
        if c == "{" or c == "[" then
            local t, close, n = {}, c == "{" and "}" or "]", 0
            i = ws(i + 1)
            if s:sub(i, i) == close then return t, i + 1 end
            while true do
                local k, v
                if c == "{" then
                    if s:sub(i, i) ~= '"' then error("json: se esperaba una clave") end
                    k, i = str(i)
                    i = ws(i)
                    if s:sub(i, i) ~= ":" then error("json: falta ':'") end
                    v, i = value(i + 1)
                else
                    n = n + 1
                    k = n
                    v, i = value(i)
                end
                t[k] = v
                i = ws(i)
                local d = s:sub(i, i)
                if d == close then return t, i + 1 elseif d ~= "," then error("json: falta ',' o '" .. close .. "'") end
                i = ws(i + 1)
            end
        end
        local w = s:match("^%a+", i)
        if w == "null" then return nil, i + 4 elseif w and lit[w] ~= nil then return lit[w], i + #w end
        local num = s:match("^-?%d[%d.eE+-]*", i)
        local v = num and tonumber(num) or error("json: valor invalido en " .. i)
        return v, i + #num
    end
    local v, i = value(1)
    if ws(i) <= #s then error("json: sobra texto al final") end
    return v
end
local function safe_parse(s)
    if type(s) ~= "string" then return nil end
    local ok, v = pcall(parse, s)
    return ok and v or nil
end
strict("json", {
    load_string = safe_parse,
    dump_string = function(v, ind) return dump(v, ind and ind > 0 and ind or nil, 0, {}) end,
    load_file = function(p) return safe_parse(read(p)) end,
    dump_file = function(p, v, ind) return write(p, dump(v, ind == -1 and nil or ind or 4, 0, {})) end,
})

--------------------------------------- interfaz de relleno (sin pantalla aun)
local function none(name) return function() core.count("dibujo", name) end end
local function group(name, list, extra)
    local t = extra or {}
    for k in list:gmatch("%S+") do t[k] = none(name .. "." .. k) end
    return strict(name, t)
end
local function same(name) return function(_, v) core.count("dibujo", name) return false, v end end
group("draw", "text filled_rect outline_rect line filled_circle outline_circle filled_quad outline_quad world_to_screen")
group("imgui", [[text text_colored same_line set_next_window_pos set_next_window_size end_window tree_pop spacing
    separator new_line set_next_item_width set_cursor_screen_pos push_font pop_font push_font_size pop_font_size
    begin_disabled end_disabled push_id pop_id begin_group end_group indent unindent set_tooltip]], {
    begin_window = function() core.count("dibujo", "imgui.begin_window") return true end,
    tree_node = function() core.count("dibujo", "imgui.tree_node") return true end,
    button = function() return false end, small_button = function() return false end,
    is_item_hovered = function() return false end,
    checkbox = same("imgui.checkbox"), slider_float = same("imgui.slider_float"), slider_int = same("imgui.slider_int"),
    drag_float = same("imgui.drag_float"), drag_int = same("imgui.drag_int"), combo = same("imgui.combo"),
    get_display_size = function() return Vector2f.new(1920, 1080) end,
    get_mouse = function() return Vector2f.new(0, 0) end,
    calc_text_size = function(s) return Vector2f.new(#tostring(s) * 8, 16) end,
    load_font = function() return 1 end,
})
return fire
