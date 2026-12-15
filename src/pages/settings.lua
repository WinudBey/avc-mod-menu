--- Settings tab definition for AVCModMenu.
--- Controls language, keybinds, live color theme, layout metrics, mouse/outside-click behavior, and reset.

local i18n = require("i18n")
local menu_config = require("menu_config")
local theme = require("menu_theme")

local M = {}

--- Register the "settings" page and top-level "settings" tab on the menu model.
---@param model table Menu model instance
---@param view_config table Shared view configuration table
---@param keybinds table|nil keybind_manager instance
---@param on_style_change function|nil Callback invoked when visual or persistent settings change
---@param on_mouse_toggle function|nil Callback invoked when mouse_enabled changes
---@param on_reset function|nil Callback invoked when resetting settings to defaults
function M.register(model, view_config, keybinds, on_style_change, on_mouse_toggle, on_reset)
    local limits = menu_config.LIMITS

    local function changed()
        if on_style_change then
            on_style_change(view_config)
        end
    end

    model.register_page("settings", {
        title = function() return i18n.t("tab.settings") end,
        items = function()
            local capturing = keybinds and keybinds.get_capturing_target() or nil
            local toggle_val = keybinds and keybinds.get_display_value("toggle_key") or tostring(view_config.toggle_key or "F8")
            local glasses_val = keybinds and keybinds.get_display_value("glasses_key") or
                ((view_config.glasses_key and view_config.glasses_key ~= "") and view_config.glasses_key or i18n.t("common.none"))

            return {
                {
                    label = i18n.t("settings.language"),
                    kind = "range",
                    min = 1,
                    max = #i18n.LANGUAGES,
                    step = 1,
                    wrap = true,
                    format = function(v)
                        return i18n.get_language_by_index(v).label
                    end,
                    get = function()
                        return i18n.get_language_index(view_config.language)
                    end,
                    set = function(v)
                        local lang = i18n.get_language_by_index(v).id
                        view_config.language = lang
                        i18n.set_language(lang)
                        if keybinds then
                            keybinds.clear_status()
                        end
                        changed()
                    end
                },
                {
                    label = i18n.t("settings.toggle_key"),
                    kind = "action",
                    value_text = toggle_val,
                    is_active = (capturing == "toggle_key"),
                    on_select = function()
                        if keybinds then
                            keybinds.start_capture("toggle_key")
                        end
                    end
                },
                {
                    label = i18n.t("settings.glasses_key"),
                    kind = "action",
                    value_text = glasses_val,
                    is_active = (capturing == "glasses_key"),
                    on_select = function()
                        if keybinds then
                            keybinds.start_capture("glasses_key")
                        end
                    end
                },
                {
                    label = i18n.t("settings.theme"),
                    kind = "range",
                    min = 1,
                    max = #theme.THEMES,
                    step = 1,
                    wrap = true,
                    format = function(v)
                        return theme.get_theme_label_by_index(v)
                    end,
                    get = function()
                        return theme.get_theme_index(view_config.theme_id)
                    end,
                    set = function(v)
                        view_config.theme_id = theme.get_theme_by_index(v).id
                        if keybinds then
                            keybinds.clear_status()
                        end
                        changed()
                    end
                },
                {
                    label = i18n.t("settings.font_size"),
                    kind = "range",
                    min = limits.font_size.min,
                    max = limits.font_size.max,
                    step = limits.font_size.step,
                    format = function(v) return string.format("%d pt", math.floor((tonumber(v) or 20) + 0.5)) end,
                    get = function() return view_config.font_size end,
                    set = function(v)
                        view_config.font_size = v
                        changed()
                    end
                },
                {
                    label = i18n.t("settings.pos_x"),
                    kind = "range",
                    min = limits.pos_x.min,
                    max = limits.pos_x.max,
                    step = limits.pos_x.step,
                    format = function(v) return string.format("%.0f px", tonumber(v) or 0) end,
                    get = function() return view_config.pos_x end,
                    set = function(v)
                        view_config.pos_x = v
                        changed()
                    end
                },
                {
                    label = i18n.t("settings.pos_y"),
                    kind = "range",
                    min = limits.pos_y.min,
                    max = limits.pos_y.max,
                    step = limits.pos_y.step,
                    format = function(v) return string.format("%.0f px", tonumber(v) or 0) end,
                    get = function() return view_config.pos_y end,
                    set = function(v)
                        view_config.pos_y = v
                        changed()
                    end
                },
                {
                    label = i18n.t("settings.opacity"),
                    kind = "range",
                    min = limits.opacity.min,
                    max = limits.opacity.max,
                    step = limits.opacity.step,
                    format = function(v) return string.format("%.1f", tonumber(v) or 0.94) end,
                    get = function() return view_config.opacity end,
                    set = function(v)
                        view_config.opacity = v
                        changed()
                    end
                },
                {
                    label = i18n.t("settings.mouse_enabled"),
                    kind = "toggle",
                    get = function() return view_config.mouse_enabled ~= false end,
                    set = function(v)
                        view_config.mouse_enabled = (v == true)
                        if on_mouse_toggle then
                            on_mouse_toggle(view_config.mouse_enabled)
                        end
                        changed()
                    end
                },
                {
                    label = i18n.t("settings.close_outside"),
                    kind = "toggle",
                    get = function() return view_config.close_on_outside_click ~= false end,
                    set = function(v)
                        view_config.close_on_outside_click = (v == true)
                        changed()
                    end
                },
                {
                    label = i18n.t("settings.reset"),
                    kind = "action",
                    on_select = function()
                        if keybinds then
                            keybinds.cancel_capture(true)
                        end
                        if on_reset then
                            on_reset()
                        else
                            menu_config.reset(view_config)
                            i18n.set_language(view_config.language)
                            changed()
                        end
                    end
                }
            }
        end
    })

    model.register_tab({
        id = "settings",
        label = function() return i18n.t("tab.settings") end,
        page_id = "settings",
        status_line = function()
            if keybinds then
                return keybinds.get_status_message()
            end
            return ""
        end
    })
end

return M
