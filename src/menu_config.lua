--- Single Source of Truth (SSOT) configuration bounds and JSON persistence
--- for AVCModMenu view/UI settings. Pure Lua (no UE dependencies).

local i18n = require("i18n")
local keybind_manager = require("keybind_manager")

local M = {}

M.MOD_NAME = "AVC Mod Menu"
M.MOD_VERSION = "0.5.0"
M.MOD_AUTHOR = "Winud"

M.VALID_LANGUAGES = i18n.VALID_LANGUAGES

M.VALID_THEMES = {
    night_blue = true,
    emerald = true,
    purple = true,
    crimson = true,
    gold = true
}

M.LIMITS = {
    font_size = { min = 16, max = 28, step = 2 },
    pos_x = { min = 0, max = 1600, step = 20 },
    pos_y = { min = 0, max = 900, step = 20 },
    opacity = { min = 0.3, max = 1.0, step = 0.1 }
}

local KEY_ORDER = {
    "language",
    "font_size",
    "pos_x",
    "pos_y",
    "opacity",
    "mouse_enabled",
    "close_on_outside_click",
    "theme_id",
    "toggle_key",
    "glasses_key"
}

--- Clamp and round a floating-point value to eliminate IEEE-754 drift.
---@param val any
---@param min_v number
---@param max_v number
---@param fallback number
---@return number
local function clamp_float(val, min_v, max_v, fallback)
    local n = tonumber(val)
    if not n or n ~= n then
        n = fallback
    end
    if n < min_v then
        n = min_v
    elseif n > max_v then
        n = max_v
    end
    return math.floor(n * 10000 + 0.5) / 10000
end

--- Clamp an integer value to [min_v, max_v].
---@param val any
---@param min_v number
---@param max_v number
---@param fallback number
---@return number
local function clamp_int(val, min_v, max_v, fallback)
    local n = tonumber(val)
    if not n or n ~= n then
        n = fallback
    end
    n = math.floor(n + 0.5)
    if n < min_v then
        n = min_v
    elseif n > max_v then
        n = max_v
    end
    return n
end

--- Sanitize a UE4SS Key identifier for shortcut configuration.
---@param val any
---@param allow_empty boolean
---@param fallback string
---@return string
local function sanitize_key_id(val, allow_empty, fallback)
    if type(val) ~= "string" then
        return fallback
    end
    local cleaned = string.upper((string.gsub(val, "%s+", "")))
    if cleaned == "" then
        return allow_empty and "" or fallback
    end
    if keybind_manager.is_bindable(cleaned) then
        return cleaned
    end
    return fallback
end

--- Create a fresh default menu configuration table.
---@return table
function M.defaults()
    return {
        language = i18n.DEFAULT_LANGUAGE,
        font_size = 20,
        pos_x = 40.0,
        pos_y = 40.0,
        opacity = 0.94,
        mouse_enabled = true,
        close_on_outside_click = true,
        theme_id = "night_blue",
        toggle_key = "F8",
        glasses_key = ""
    }
end

--- Clone and sanitize an arbitrary menu configuration table.
---@param raw table|nil
---@return table
function M.sanitize(raw)
    local def = M.defaults()
    if type(raw) ~= "table" then
        return def
    end
    local lang_val = def.language
    if i18n.is_valid(raw.language) then
        lang_val = string.lower(raw.language)
    end
    local mouse_val = def.mouse_enabled
    if raw.mouse_enabled ~= nil then
        mouse_val = (raw.mouse_enabled == true)
    end
    local outside_val = def.close_on_outside_click
    if raw.close_on_outside_click ~= nil then
        outside_val = (raw.close_on_outside_click == true)
    end
    local theme_val = def.theme_id
    if type(raw.theme_id) == "string" and M.VALID_THEMES[raw.theme_id] then
        theme_val = raw.theme_id
    end
    local toggle_val = sanitize_key_id(raw.toggle_key, false, def.toggle_key)
    local glasses_val = sanitize_key_id(raw.glasses_key, true, def.glasses_key)
    if glasses_val == toggle_val then
        glasses_val = ""
    end
    return {
        language = lang_val,
        font_size = clamp_int(raw.font_size, M.LIMITS.font_size.min, M.LIMITS.font_size.max, def.font_size),
        pos_x = clamp_float(raw.pos_x, M.LIMITS.pos_x.min, M.LIMITS.pos_x.max, def.pos_x),
        pos_y = clamp_float(raw.pos_y, M.LIMITS.pos_y.min, M.LIMITS.pos_y.max, def.pos_y),
        opacity = clamp_float(raw.opacity, M.LIMITS.opacity.min, M.LIMITS.opacity.max, def.opacity),
        mouse_enabled = mouse_val,
        close_on_outside_click = outside_val,
        theme_id = theme_val,
        toggle_key = toggle_val,
        glasses_key = glasses_val
    }
end

--- Reset an existing config table in-place to defaults.
---@param cfg table|nil
---@return table
function M.reset(cfg)
    local def = M.defaults()
    if type(cfg) ~= "table" then
        return def
    end
    for _, key in ipairs(KEY_ORDER) do
        cfg[key] = def[key]
    end
    return cfg
end

--- Serialize a menu config table to a flat pretty-printed JSON string.
---@param cfg table|nil
---@return string
function M.serialize(cfg)
    local clean = M.sanitize(cfg)
    local lines = { "{" }
    for i, key in ipairs(KEY_ORDER) do
        local val = clean[key]
        local rendered
        if type(val) == "boolean" then
            rendered = val and "true" or "false"
        elseif type(val) == "string" then
            local escaped = string.gsub(val, '[\\"]', "")
            rendered = '"' .. escaped .. '"'
        elseif key == "font_size" then
            rendered = string.format("%d", val)
        else
            rendered = string.format("%.4f", val):gsub("(%..-)0+$", "%1"):gsub("%.$", ".0")
            if not string.find(rendered, ".", 1, true) then
                rendered = rendered .. ".0"
            end
        end
        local comma = (i < #KEY_ORDER) and "," or ""
        table.insert(lines, string.format('  "%s": %s%s', key, rendered, comma))
    end
    table.insert(lines, "}")
    return table.concat(lines, "\n") .. "\n"
end

--- Parse flat JSON text into a sanitized menu configuration table.
---@param text string|nil
---@return table, boolean True when at least one valid field was parsed
function M.deserialize(text)
    if type(text) ~= "string" or text == "" then
        return M.defaults(), false
    end
    local parsed = {}
    local found_any = false
    for key, str_val in string.gmatch(text, '"([A-Za-z0-9_]+)"%s*:%s*"([^"]*)"') do
        parsed[key] = str_val
        found_any = true
    end
    for key, val_str in string.gmatch(text, '"([A-Za-z0-9_]+)"%s*:%s*([%w%.%-]+)') do
        if val_str == "true" then
            parsed[key] = true
            found_any = true
        elseif val_str == "false" then
            parsed[key] = false
            found_any = true
        else
            local num = tonumber(val_str)
            if num ~= nil then
                parsed[key] = num
                found_any = true
            end
        end
    end
    if not found_any then
        return M.defaults(), false
    end
    return M.sanitize(parsed), true
end

--- Load configuration from disk; falls back to defaults if file is missing or invalid.
---@param file_path string|nil
---@param open_fn function|nil Optional custom open(path, mode) for testing
---@return table, boolean True when loaded from file
function M.load(file_path, open_fn)
    local opener = open_fn or (io and io.open)
    if type(file_path) ~= "string" or file_path == "" or type(opener) ~= "function" then
        return M.defaults(), false
    end
    local fh = opener(file_path, "r")
    if not fh then
        return M.defaults(), false
    end
    local ok_read, content = pcall(function() return fh:read("*a") end)
    pcall(function() fh:close() end)
    if not ok_read or type(content) ~= "string" then
        return M.defaults(), false
    end
    local cfg, parsed_ok = M.deserialize(content)
    return cfg, parsed_ok
end

--- Save configuration to disk as formatted JSON.
---@param file_path string|nil
---@param cfg table
---@param open_fn function|nil Optional custom open(path, mode) for testing
---@return boolean, string|nil
function M.save(file_path, cfg, open_fn)
    local opener = open_fn or (io and io.open)
    if type(file_path) ~= "string" or file_path == "" or type(opener) ~= "function" then
        return false, "io_unavailable"
    end
    local payload = M.serialize(cfg)
    local fh, err = opener(file_path, "w")
    if not fh then
        return false, tostring(err)
    end
    local ok_w, err_w = pcall(function()
        fh:write(payload)
        if fh.flush then
            fh:flush()
        end
    end)
    pcall(function() fh:close() end)
    if not ok_w then
        return false, tostring(err_w)
    end
    return true, nil
end

return M
