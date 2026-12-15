--- Single Source of Truth (SSOT) configuration presets, bounds, and JSON persistence
--- for female character procedural 3D glasses. Pure Lua (no UE dependencies).

local i18n = require("i18n")

local M = {}

M.STYLES = {
    { id = "classic", label = "Klasik Kare" },
    { id = "round", label = "Yuvarlak" },
    { id = "halfrim", label = "Yarim Cerceve" },
    { id = "sunglasses", label = "Gunes Gozlugu" }
}

M.COLORS = {
    { id = "black", label = "Siyah", rgba = { R = 0.04, G = 0.04, B = 0.05, A = 1.0 } },
    { id = "red", label = "Kirmizi", rgba = { R = 0.68, G = 0.07, B = 0.10, A = 1.0 } },
    { id = "gold", label = "Altin", rgba = { R = 0.80, G = 0.62, B = 0.22, A = 1.0 } },
    { id = "silver", label = "Gumus", rgba = { R = 0.72, G = 0.75, B = 0.78, A = 1.0 } },
    { id = "brown", label = "Kahverengi", rgba = { R = 0.32, G = 0.17, B = 0.09, A = 1.0 } },
    { id = "white", label = "Beyaz", rgba = { R = 0.90, G = 0.90, B = 0.92, A = 1.0 } }
}

M.LENS_MODES = {
    { id = "clear", label = "Seffaf", rgba = { R = 0.78, G = 0.88, B = 0.96, A = 0.18 }, opacity = 0.18 },
    { id = "tinted", label = "Hafif Renkli", rgba = { R = 0.22, G = 0.30, B = 0.44, A = 0.42 }, opacity = 0.42 },
    { id = "dark", label = "Koyu", rgba = { R = 0.04, G = 0.05, B = 0.07, A = 0.82 }, opacity = 0.82 },
    { id = "none", label = "Camsiz", rgba = nil, opacity = 0.0 }
}

M.LIMITS = {
    offset_forward = { min = -4.0, max = 4.0, step = 0.2 },
    offset_up = { min = -4.0, max = 4.0, step = 0.2 },
    offset_right = { min = -3.0, max = 3.0, step = 0.2 },
    rot_pitch = { min = -30.0, max = 30.0, step = 2.0 },
    scale = { min = 0.60, max = 2.00, step = 0.05 }
}

local KEY_ORDER = {
    "enabled",
    "style_index",
    "color_index",
    "lens_index",
    "offset_forward",
    "offset_up",
    "offset_right",
    "rot_pitch",
    "scale"
}

--- Clamp and round a numeric value to remove floating point drift.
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

--- Clamp an integer index to [1, max_idx].
---@param val any
---@param max_idx number
---@param fallback number
---@return number
local function clamp_index(val, max_idx, fallback)
    local n = tonumber(val)
    if not n or n ~= n then
        n = fallback
    end
    n = math.floor(n + 0.5)
    if n < 1 then
        n = 1
    elseif n > max_idx then
        n = max_idx
    end
    return n
end

--- Create a fresh default configuration table.
---@return table
function M.defaults()
    return {
        enabled = false,
        style_index = 1,
        color_index = 1,
        lens_index = 1,
        offset_forward = 0.0,
        offset_up = 0.0,
        offset_right = 0.0,
        rot_pitch = 0.0,
        scale = 1.0
    }
end

--- Clone and sanitize an arbitrary configuration table.
---@param raw table|nil
---@return table
function M.sanitize(raw)
    local def = M.defaults()
    if type(raw) ~= "table" then
        return def
    end
    return {
        enabled = (raw.enabled == true),
        style_index = clamp_index(raw.style_index, #M.STYLES, def.style_index),
        color_index = clamp_index(raw.color_index, #M.COLORS, def.color_index),
        lens_index = clamp_index(raw.lens_index, #M.LENS_MODES, def.lens_index),
        offset_forward = clamp_float(raw.offset_forward, M.LIMITS.offset_forward.min, M.LIMITS.offset_forward.max, def.offset_forward),
        offset_up = clamp_float(raw.offset_up, M.LIMITS.offset_up.min, M.LIMITS.offset_up.max, def.offset_up),
        offset_right = clamp_float(raw.offset_right, M.LIMITS.offset_right.min, M.LIMITS.offset_right.max, def.offset_right),
        rot_pitch = clamp_float(raw.rot_pitch, M.LIMITS.rot_pitch.min, M.LIMITS.rot_pitch.max, def.rot_pitch),
        scale = clamp_float(raw.scale, M.LIMITS.scale.min, M.LIMITS.scale.max, def.scale)
    }
end

--- Reset only fit/position/rotation/scale fields while keeping enabled and look presets.
---@param cfg table
---@return table
function M.reset_fit(cfg)
    local def = M.defaults()
    if type(cfg) ~= "table" then
        return def
    end
    cfg.offset_forward = def.offset_forward
    cfg.offset_up = def.offset_up
    cfg.offset_right = def.offset_right
    cfg.rot_pitch = def.rot_pitch
    cfg.scale = def.scale
    return cfg
end

--- Return active style preset table.
---@param cfg table|nil
---@return table
function M.get_style(cfg)
    local idx = cfg and clamp_index(cfg.style_index, #M.STYLES, 1) or 1
    return M.STYLES[idx]
end

--- Return active frame color preset table.
---@param cfg table|nil
---@return table
function M.get_color(cfg)
    local idx = cfg and clamp_index(cfg.color_index, #M.COLORS, 1) or 1
    return M.COLORS[idx]
end

--- Return active lens mode preset table.
---@param cfg table|nil
---@return table
function M.get_lens(cfg)
    local idx = cfg and clamp_index(cfg.lens_index, #M.LENS_MODES, 1) or 1
    return M.LENS_MODES[idx]
end

--- Return localized style label from a style table or 1-based index.
---@param style_or_idx table|number|nil
---@return string
function M.get_style_label(style_or_idx)
    local entry = (type(style_or_idx) == "table") and style_or_idx
        or M.STYLES[clamp_index(style_or_idx, #M.STYLES, 1)]
    return entry and i18n.t("glasses.style." .. entry.id) or ""
end

--- Return localized frame color label from a color table or 1-based index.
---@param color_or_idx table|number|nil
---@return string
function M.get_color_label(color_or_idx)
    local entry = (type(color_or_idx) == "table") and color_or_idx
        or M.COLORS[clamp_index(color_or_idx, #M.COLORS, 1)]
    return entry and i18n.t("glasses.color." .. entry.id) or ""
end

--- Return localized lens mode label from a lens table or 1-based index.
---@param lens_or_idx table|number|nil
---@return string
function M.get_lens_label(lens_or_idx)
    local entry = (type(lens_or_idx) == "table") and lens_or_idx
        or M.LENS_MODES[clamp_index(lens_or_idx, #M.LENS_MODES, 1)]
    return entry and i18n.t("glasses.lens." .. entry.id) or ""
end

--- Serialize a glasses config table to a flat pretty-printed JSON string.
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
        elseif key == "style_index" or key == "color_index" or key == "lens_index" then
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

--- Parse flat JSON text into a sanitized glasses configuration table.
---@param text string|nil
---@return table, boolean True when at least one valid field was parsed
function M.deserialize(text)
    if type(text) ~= "string" or text == "" then
        return M.defaults(), false
    end
    local parsed = {}
    local found_any = false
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
