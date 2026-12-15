--- Visual theme tokens, 5 selectable palettes, fixed layout metrics, and typography helpers.
--- Pure Lua module (no Unreal Engine dependencies) serving as Single Source of Truth.

local i18n = require("i18n")

local M = {}

M.MAX_VISIBLE_ROWS = 10

M.METRICS = {
    btn_close_w     = 36,
    btn_close_h     = 30,
    tab_h           = 36,
    tab_underline_h = 3,
    subtab_h        = 30,
    quick_btn_h     = 30,
    scroll_btn_w    = 92,
    scroll_btn_h    = 28,
    range_btn_w     = 38,
    range_btn_h     = 34,
    range_val_w     = 136,
    range_val_h     = 34,
    range_bar_w     = 120,
    range_bar_h     = 4,
    toggle_pill_w   = 78,
    toggle_pill_h   = 26,
    row_min_h       = 38
}

--- Build a complete 57-token palette from a compact theme accent/surface definition.
---@param p table Theme seed definition
---@return table Complete RGBA color map
local function build_palette(p)
    local b = p.base
    local a = p.accent
    local h = p.highlight
    return {
        outer_frame            = { R = a.R * 0.78, G = a.G * 0.85, B = a.B * 0.98, A = 0.90 },
        header_bg              = { R = b.R * 1.30, G = b.G * 1.45, B = b.B * 1.60, A = 0.99 },
        header_drag_hover      = { R = b.R * 1.85, G = b.G * 2.10, B = b.B * 2.30, A = 0.99 },
        accent_line            = { R = a.R, G = a.G, B = a.B, A = 0.95 },
        subtle_divider         = { R = b.R * 2.80, G = b.G * 3.10, B = b.B * 3.10, A = 0.80 },
        footer_bg              = { R = b.R * 0.70, G = b.G * 0.78, B = b.B * 0.82, A = 0.98 },

        tab_bar_bg             = { R = b.R * 1.10, G = b.G * 1.25, B = b.B * 1.35, A = 0.98 },
        tab_idle               = { R = b.R * 1.45, G = b.G * 1.60, B = b.B * 1.70, A = 0.92 },
        tab_hover              = { R = b.R * 2.40, G = b.G * 2.80, B = b.B * 3.00, A = 0.98 },
        tab_active             = { R = b.R * 2.25, G = b.G * 2.65, B = b.B * 2.85, A = 1.00 },
        tab_underline_active   = { R = h.R, G = h.G, B = h.B, A = 1.00 },
        tab_underline_idle     = { R = 0.00, G = 0.00, B = 0.00, A = 0.00 },

        subtab_bar_bg          = { R = b.R * 1.08, G = b.G * 1.22, B = b.B * 1.30, A = 0.95 },
        subtab_idle            = { R = b.R * 1.75, G = b.G * 1.95, B = b.B * 2.05, A = 0.90 },
        subtab_hover           = { R = a.R * 0.50, G = a.G * 0.42, B = a.B * 0.48, A = 0.98 },
        subtab_active          = { R = a.R * 0.60, G = a.G * 0.54, B = a.B * 0.68, A = 1.00 },

        quick_bar_bg           = { R = b.R * 0.92, G = b.G * 1.05, B = b.B * 1.10, A = 0.95 },
        quick_btn_idle         = { R = b.R * 1.95, G = b.G * 2.20, B = b.B * 2.30, A = 0.95 },
        quick_btn_hover        = { R = a.R * 0.62, G = a.G * 0.50, B = a.B * 0.60, A = 1.00 },
        quick_btn_active       = { R = 0.10, G = 0.42, B = 0.28, A = 0.96 },
        quick_btn_active_hover = { R = 0.15, G = 0.56, B = 0.38, A = 1.00 },

        status_bar_bg          = { R = b.R * 1.15, G = b.G * 1.30, B = b.B * 1.40, A = 0.92 },
        scroll_bar_bg          = { R = b.R * 1.10, G = b.G * 1.25, B = b.B * 1.35, A = 0.94 },

        row_even               = { R = b.R * 1.45, G = b.G * 1.55, B = b.B * 1.60, A = 0.72 },
        row_odd                = { R = b.R * 1.15, G = b.G * 1.25, B = b.B * 1.30, A = 0.56 },
        row_hover              = { R = b.R * 2.40, G = b.G * 2.85, B = b.B * 3.10, A = 0.94 },
        row_selected           = { R = a.R * 0.46, G = a.G * 0.42, B = a.B * 0.52, A = 0.97 },
        row_info               = { R = b.R * 1.25, G = b.G * 1.40, B = b.B * 1.45, A = 0.80 },
        row_header             = { R = b.R * 1.70, G = b.G * 2.15, B = b.B * 2.40, A = 0.94 },

        bar_selected           = { R = h.R, G = h.G, B = h.B, A = 1.00 },
        bar_hover              = { R = 0.98, G = 0.82, B = 0.28, A = 0.98 },
        bar_idle               = { R = 0.00, G = 0.00, B = 0.00, A = 0.00 },
        bar_info               = { R = h.R * 0.72, G = h.G * 0.72, B = h.B * 0.72, A = 0.75 },
        bar_header             = { R = h.R, G = h.G, B = h.B, A = 0.95 },

        btn_normal             = { R = b.R * 2.25, G = b.G * 2.55, B = b.B * 2.75, A = 0.96 },
        btn_hover              = { R = a.R * 0.75, G = a.G * 0.68, B = a.B * 0.80, A = 1.00 },
        btn_close_normal       = { R = 0.36, G = 0.13, B = 0.17, A = 0.96 },
        btn_close_hover        = { R = 0.82, G = 0.20, B = 0.25, A = 1.00 },
        btn_disabled           = { R = 0.07, G = 0.10, B = 0.15, A = 0.50 },

        pill_active            = { R = 0.10, G = 0.45, B = 0.30, A = 0.96 },
        pill_inactive          = { R = 0.26, G = 0.14, B = 0.18, A = 0.92 },
        pill_value             = { R = b.R * 1.80, G = b.G * 2.00, B = b.B * 2.10, A = 0.95 },

        progress_track         = { R = b.R * 0.90, G = b.G * 1.05, B = b.B * 1.10, A = 0.96 },
        progress_fill          = { R = h.R, G = h.G, B = h.B, A = 1.00 },

        text_title             = { R = 0.96, G = 0.98, B = 1.00, A = 1.00 },
        text_subtitle          = { R = h.R * 0.95, G = h.G * 0.95, B = h.B * 0.95, A = 1.00 },
        text_tab_active        = { R = 0.97, G = 0.99, B = 1.00, A = 1.00 },
        text_tab_idle          = { R = 0.72, G = 0.78, B = 0.85, A = 1.00 },
        text_selected          = { R = 1.00, G = 0.95, B = 0.68, A = 1.00 },
        text_normal            = { R = 0.93, G = 0.95, B = 0.99, A = 1.00 },
        text_disabled          = { R = 0.66, G = 0.73, B = 0.82, A = 1.00 },
        text_header            = { R = math.min(1.0, h.R * 1.05), G = math.min(1.0, h.G * 1.05), B = math.min(1.0, h.B * 1.05), A = 1.00 },
        text_pill_on           = { R = 0.70, G = 1.00, B = 0.82, A = 1.00 },
        text_pill_off          = { R = 0.98, G = 0.70, B = 0.74, A = 1.00 },
        text_value             = { R = math.min(1.0, h.R * 1.08), G = math.min(1.0, h.G * 1.08), B = math.min(1.0, h.B * 1.08), A = 1.00 },
        text_footer            = { R = 0.68, G = 0.76, B = 0.85, A = 1.00 },

        transparent            = { R = 0.00, G = 0.00, B = 0.00, A = 0.00 }
    }
end

local NIGHT_BLUE_COLORS = {
    outer_frame            = { R = 0.24, G = 0.68, B = 0.98, A = 0.90 },
    header_bg              = { R = 0.06, G = 0.11, B = 0.20, A = 0.99 },
    header_drag_hover      = { R = 0.09, G = 0.16, B = 0.28, A = 0.99 },
    accent_line            = { R = 0.28, G = 0.76, B = 1.00, A = 0.95 },
    subtle_divider         = { R = 0.15, G = 0.23, B = 0.35, A = 0.80 },
    footer_bg              = { R = 0.03, G = 0.05, B = 0.09, A = 0.98 },

    tab_bar_bg             = { R = 0.05, G = 0.08, B = 0.15, A = 0.98 },
    tab_idle               = { R = 0.07, G = 0.11, B = 0.19, A = 0.92 },
    tab_hover              = { R = 0.12, G = 0.21, B = 0.36, A = 0.98 },
    tab_active             = { R = 0.11, G = 0.20, B = 0.34, A = 1.00 },
    tab_underline_active   = { R = 0.32, G = 0.84, B = 1.00, A = 1.00 },
    tab_underline_idle     = { R = 0.00, G = 0.00, B = 0.00, A = 0.00 },

    subtab_bar_bg          = { R = 0.05, G = 0.08, B = 0.14, A = 0.95 },
    subtab_idle            = { R = 0.09, G = 0.14, B = 0.23, A = 0.90 },
    subtab_hover           = { R = 0.16, G = 0.29, B = 0.48, A = 0.98 },
    subtab_active          = { R = 0.18, G = 0.40, B = 0.68, A = 1.00 },

    quick_bar_bg           = { R = 0.04, G = 0.07, B = 0.12, A = 0.95 },
    quick_btn_idle         = { R = 0.10, G = 0.16, B = 0.26, A = 0.95 },
    quick_btn_hover        = { R = 0.19, G = 0.36, B = 0.60, A = 1.00 },
    quick_btn_active       = { R = 0.10, G = 0.42, B = 0.28, A = 0.96 },
    quick_btn_active_hover = { R = 0.15, G = 0.56, B = 0.38, A = 1.00 },

    status_bar_bg          = { R = 0.05, G = 0.09, B = 0.16, A = 0.92 },
    scroll_bar_bg          = { R = 0.05, G = 0.08, B = 0.15, A = 0.94 },

    row_even               = { R = 0.07, G = 0.10, B = 0.17, A = 0.72 },
    row_odd                = { R = 0.05, G = 0.08, B = 0.14, A = 0.56 },
    row_hover              = { R = 0.12, G = 0.22, B = 0.38, A = 0.94 },
    row_selected           = { R = 0.15, G = 0.31, B = 0.52, A = 0.97 },
    row_info               = { R = 0.06, G = 0.09, B = 0.15, A = 0.80 },
    row_header             = { R = 0.08, G = 0.16, B = 0.28, A = 0.94 },

    bar_selected           = { R = 0.32, G = 0.84, B = 1.00, A = 1.00 },
    bar_hover              = { R = 0.98, G = 0.82, B = 0.28, A = 0.98 },
    bar_idle               = { R = 0.00, G = 0.00, B = 0.00, A = 0.00 },
    bar_info               = { R = 0.34, G = 0.48, B = 0.64, A = 0.75 },
    bar_header             = { R = 0.32, G = 0.84, B = 1.00, A = 0.95 },

    btn_normal             = { R = 0.12, G = 0.19, B = 0.31, A = 0.96 },
    btn_hover              = { R = 0.24, G = 0.50, B = 0.80, A = 1.00 },
    btn_close_normal       = { R = 0.36, G = 0.13, B = 0.17, A = 0.96 },
    btn_close_hover        = { R = 0.82, G = 0.20, B = 0.25, A = 1.00 },
    btn_disabled           = { R = 0.07, G = 0.10, B = 0.15, A = 0.50 },

    pill_active            = { R = 0.10, G = 0.45, B = 0.30, A = 0.96 },
    pill_inactive          = { R = 0.26, G = 0.14, B = 0.18, A = 0.92 },
    pill_value             = { R = 0.09, G = 0.14, B = 0.23, A = 0.95 },

    progress_track         = { R = 0.04, G = 0.07, B = 0.12, A = 0.96 },
    progress_fill          = { R = 0.30, G = 0.80, B = 1.00, A = 1.00 },

    text_title             = { R = 0.95, G = 0.98, B = 1.00, A = 1.00 },
    text_subtitle          = { R = 0.56, G = 0.80, B = 0.98, A = 1.00 },
    text_tab_active        = { R = 0.96, G = 0.99, B = 1.00, A = 1.00 },
    text_tab_idle          = { R = 0.66, G = 0.75, B = 0.86, A = 1.00 },
    text_selected          = { R = 1.00, G = 0.95, B = 0.68, A = 1.00 },
    text_normal            = { R = 0.93, G = 0.95, B = 0.99, A = 1.00 },
    text_disabled          = { R = 0.62, G = 0.70, B = 0.80, A = 1.00 },
    text_header            = { R = 0.62, G = 0.88, B = 1.00, A = 1.00 },
    text_pill_on           = { R = 0.70, G = 1.00, B = 0.82, A = 1.00 },
    text_pill_off          = { R = 0.98, G = 0.70, B = 0.74, A = 1.00 },
    text_value             = { R = 0.76, G = 0.92, B = 1.00, A = 1.00 },
    text_footer            = { R = 0.66, G = 0.74, B = 0.84, A = 1.00 },

    transparent            = { R = 0.00, G = 0.00, B = 0.00, A = 0.00 }
}

M.THEMES = {
    {
        id = "night_blue",
        label = "Gece Mavi",
        panel_rgb = { R = 0.04, G = 0.06, B = 0.11 },
        colors = NIGHT_BLUE_COLORS
    },
    {
        id = "emerald",
        label = "Zumrut",
        panel_rgb = { R = 0.03, G = 0.09, B = 0.07 },
        colors = build_palette({
            base = { R = 0.035, G = 0.085, B = 0.068 },
            accent = { R = 0.20, G = 0.86, B = 0.56 },
            highlight = { R = 0.36, G = 0.96, B = 0.70 }
        })
    },
    {
        id = "purple",
        label = "Mor",
        panel_rgb = { R = 0.07, G = 0.04, B = 0.12 },
        colors = build_palette({
            base = { R = 0.065, G = 0.045, B = 0.110 },
            accent = { R = 0.66, G = 0.42, B = 0.98 },
            highlight = { R = 0.78, G = 0.60, B = 1.00 }
        })
    },
    {
        id = "crimson",
        label = "Kirmizi",
        panel_rgb = { R = 0.10, G = 0.04, B = 0.05 },
        colors = build_palette({
            base = { R = 0.095, G = 0.040, B = 0.052 },
            accent = { R = 0.92, G = 0.28, B = 0.36 },
            highlight = { R = 1.00, G = 0.48, B = 0.54 }
        })
    },
    {
        id = "gold",
        label = "Altin",
        panel_rgb = { R = 0.09, G = 0.07, B = 0.03 },
        colors = build_palette({
            base = { R = 0.085, G = 0.065, B = 0.032 },
            accent = { R = 0.94, G = 0.72, B = 0.20 },
            highlight = { R = 1.00, G = 0.84, B = 0.38 }
        })
    }
}

local THEMES_BY_ID = {}
for idx, t in ipairs(M.THEMES) do
    t.index = idx
    THEMES_BY_ID[t.id] = t
end

M.COLORS = {}
M.active_theme_id = "night_blue"

--- Resolve a theme entry by string ID, falling back to night_blue.
---@param theme_id string|nil
---@return table
function M.get_theme(theme_id)
    if type(theme_id) == "string" and THEMES_BY_ID[theme_id] then
        return THEMES_BY_ID[theme_id]
    end
    return M.THEMES[1]
end

--- Return 1-based theme index for a theme ID.
---@param theme_id string|nil
---@return number
function M.get_theme_index(theme_id)
    return M.get_theme(theme_id).index
end

--- Return theme entry for a 1-based index (clamped).
---@param idx number|nil
---@return table
function M.get_theme_by_index(idx)
    local n = math.floor((tonumber(idx) or 1) + 0.5)
    if n < 1 then
        n = 1
    elseif n > #M.THEMES then
        n = #M.THEMES
    end
    return M.THEMES[n]
end

--- Return localized human-readable theme label for a theme ID.
---@param theme_id string|nil
---@return string
function M.get_theme_label(theme_id)
    local entry = M.get_theme(theme_id)
    return i18n.t("theme." .. entry.id)
end

--- Return localized human-readable theme label for a 1-based theme index.
---@param idx number|nil
---@return string
function M.get_theme_label_by_index(idx)
    local entry = M.get_theme_by_index(idx)
    return i18n.t("theme." .. entry.id)
end

--- Apply a theme palette into M.COLORS in-place so all modules read updated tokens.
---@param theme_id string|nil
---@return table Applied theme entry
function M.apply_theme(theme_id)
    local entry = M.get_theme(theme_id)
    M.active_theme_id = entry.id
    for k, v in pairs(entry.colors) do
        M.COLORS[k] = v
    end
    return entry
end

M.apply_theme("night_blue")

--- Build main panel background color with configurable opacity and active theme tint.
---@param opacity number|nil Opacity in [0.1, 1.0], defaults to 0.94
---@param theme_id string|nil Optional theme ID override
---@return table RGBA color table
function M.panel_bg(opacity, theme_id)
    local a = tonumber(opacity) or 0.94
    if a < 0.1 then
        a = 0.1
    elseif a > 1.0 then
        a = 1.0
    end
    local entry = M.get_theme(theme_id or M.active_theme_id)
    local rgb = entry.panel_rgb
    return { R = rgb.R, G = rgb.G, B = rgb.B, A = a }
end

--- Compute fixed panel width in Slate units scaled to the configured base font size.
---@param font_size number|nil Base font size (defaults to 20)
---@return number Clamped panel width in [540, 820]
function M.compute_panel_width(font_size)
    local base = tonumber(font_size) or 20
    local w = math.floor(620 + (base - 20) * 16)
    if w < 540 then
        w = 540
    elseif w > 820 then
        w = 820
    end
    return w
end

--- Compute derived typography sizes from a base font size.
---@param base_size number|nil Base font size (defaults to 20)
---@return table { title, subtitle, tab, subtab, quick, row, badge, button, footer }
function M.compute_font_sizes(base_size)
    local base = tonumber(base_size) or 20
    return {
        title    = base + 2,
        subtitle = math.max(11, base - 6),
        tab      = math.max(12, base - 3),
        subtab   = math.max(12, base - 4),
        quick    = math.max(11, base - 5),
        row      = math.max(12, base - 2),
        badge    = math.max(12, base - 4),
        button   = math.max(12, base - 3),
        footer   = math.max(11, base - 6)
    }
end

return M
