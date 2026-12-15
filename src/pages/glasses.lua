--- Glasses accessory menu tab and sub-tab pages for AVCModMenu.
--- Controls toggle, style, frame color, lens mode, and live head-fit offsets for all heroines.

local i18n = require("i18n")

local M = {}

--- Register "glasses_general", "glasses_fit" pages and top-level "glasses" tab.
---@param model table Menu model instance
---@param config_mod table glasses_config module
---@param glasses_mgr table glasses_manager instance
function M.register(model, config_mod, glasses_mgr)
    local limits = config_mod.LIMITS

    model.register_page("glasses_general", {
        title = function() return i18n.t("page.glasses_general") end,
        items = function()
            local cfg = glasses_mgr.get_config()
            return {
                {
                    label = i18n.t("glasses.style"),
                    kind = "range",
                    min = 1,
                    max = #config_mod.STYLES,
                    step = 1,
                    wrap = true,
                    format = function(v)
                        if config_mod.get_style_label then
                            return config_mod.get_style_label(v)
                        end
                        local idx = math.floor((tonumber(v) or 1) + 0.5)
                        local st = config_mod.STYLES[idx]
                        return st and st.label or tostring(idx)
                    end,
                    get = function() return cfg.style_index end,
                    set = function(v) glasses_mgr.set_style_index(v) end
                },
                {
                    label = i18n.t("glasses.color"),
                    kind = "range",
                    min = 1,
                    max = #config_mod.COLORS,
                    step = 1,
                    wrap = true,
                    format = function(v)
                        if config_mod.get_color_label then
                            return config_mod.get_color_label(v)
                        end
                        local idx = math.floor((tonumber(v) or 1) + 0.5)
                        local col = config_mod.COLORS[idx]
                        return col and col.label or tostring(idx)
                    end,
                    get = function() return cfg.color_index end,
                    set = function(v) glasses_mgr.set_color_index(v) end
                },
                {
                    label = i18n.t("glasses.lens"),
                    kind = "range",
                    min = 1,
                    max = #config_mod.LENS_MODES,
                    step = 1,
                    wrap = true,
                    format = function(v)
                        if config_mod.get_lens_label then
                            return config_mod.get_lens_label(v)
                        end
                        local idx = math.floor((tonumber(v) or 1) + 0.5)
                        local ln = config_mod.LENS_MODES[idx]
                        return ln and ln.label or tostring(idx)
                    end,
                    get = function() return cfg.lens_index end,
                    set = function(v) glasses_mgr.set_lens_index(v) end
                }
            }
        end
    })

    model.register_page("glasses_fit", {
        title = function() return i18n.t("page.glasses_fit") end,
        items = function()
            local cfg = glasses_mgr.get_config()
            return {
                {
                    label = i18n.t("glasses.offset_forward"),
                    kind = "range",
                    min = limits.offset_forward.min,
                    max = limits.offset_forward.max,
                    step = limits.offset_forward.step,
                    format = function(v) return string.format("%.1f cm", tonumber(v) or 0.0) end,
                    get = function() return cfg.offset_forward end,
                    set = function(v) glasses_mgr.set_fit_param("offset_forward", v) end
                },
                {
                    label = i18n.t("glasses.offset_up"),
                    kind = "range",
                    min = limits.offset_up.min,
                    max = limits.offset_up.max,
                    step = limits.offset_up.step,
                    format = function(v) return string.format("%.1f cm", tonumber(v) or 0.0) end,
                    get = function() return cfg.offset_up end,
                    set = function(v) glasses_mgr.set_fit_param("offset_up", v) end
                },
                {
                    label = i18n.t("glasses.offset_right"),
                    kind = "range",
                    min = limits.offset_right.min,
                    max = limits.offset_right.max,
                    step = limits.offset_right.step,
                    format = function(v) return string.format("%.1f cm", tonumber(v) or 0.0) end,
                    get = function() return cfg.offset_right end,
                    set = function(v) glasses_mgr.set_fit_param("offset_right", v) end
                },
                {
                    label = i18n.t("glasses.rot_pitch"),
                    kind = "range",
                    min = limits.rot_pitch.min,
                    max = limits.rot_pitch.max,
                    step = limits.rot_pitch.step,
                    format = function(v) return string.format("%.0f deg", tonumber(v) or 0.0) end,
                    get = function() return cfg.rot_pitch end,
                    set = function(v) glasses_mgr.set_fit_param("rot_pitch", v) end
                },
                {
                    label = i18n.t("glasses.scale"),
                    kind = "range",
                    min = limits.scale.min,
                    max = limits.scale.max,
                    step = limits.scale.step,
                    format = function(v) return string.format("%.2fx", tonumber(v) or 1.0) end,
                    get = function() return cfg.scale end,
                    set = function(v) glasses_mgr.set_fit_param("scale", v) end
                }
            }
        end
    })

    model.register_tab({
        id = "glasses",
        label = function() return i18n.t("tab.glasses") end,
        page_id = "glasses_general",
        subtabs = {
            { id = "glasses_general", label = function() return i18n.t("subtab.glasses_general") end },
            { id = "glasses_fit", label = function() return i18n.t("subtab.glasses_fit") end }
        },
        quick_actions = function()
            return {
                {
                    label = i18n.t("qa.glasses"),
                    kind = "toggle",
                    get = function() return glasses_mgr.get_config().enabled == true end,
                    set = function(v) glasses_mgr.set_enabled(v) end
                },
                {
                    label = i18n.t("qa.apply"),
                    kind = "action",
                    on_select = function()
                        glasses_mgr.sync_now(false)
                    end
                },
                {
                    label = i18n.t("qa.reset_fit"),
                    kind = "action",
                    on_select = function()
                        glasses_mgr.reset_fit()
                    end
                }
            }
        end,
        status_line = function()
            local status = glasses_mgr.get_status()
            return i18n.t("glasses.status_line", tostring(status.last_status))
        end
    })
end

return M
