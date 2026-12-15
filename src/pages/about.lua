--- About tab definition for AVCModMenu.
--- Displays mod metadata, creator credit, and live active shortcuts in grouped badge rows.

local i18n = require("i18n")
local menu_config = require("menu_config")
local keybind_manager = require("keybind_manager")

local M = {}

--- Register the "about" page and top-level "about" tab on the menu model.
---@param model table Menu model instance
---@param view_config table|nil Shared view configuration table
function M.register(model, view_config)
    model.register_page("about", {
        title = function() return i18n.t("tab.about") end,
        items = function()
            local cfg = view_config or menu_config.defaults()
            return {
                {
                    label = i18n.t("about.header_mod"),
                    value_text = "",
                    kind = "header",
                    disabled = true
                },
                {
                    label = i18n.t("about.mod"),
                    value_text = menu_config.MOD_NAME,
                    kind = "info",
                    disabled = true
                },
                {
                    label = i18n.t("about.version"),
                    value_text = "v" .. menu_config.MOD_VERSION,
                    kind = "info",
                    disabled = true
                },
                {
                    label = i18n.t("about.author"),
                    value_text = menu_config.MOD_AUTHOR,
                    kind = "info",
                    disabled = true
                },
                {
                    label = i18n.t("about.features"),
                    value_text = i18n.t("about.features_val"),
                    kind = "info",
                    disabled = true
                },
                {
                    label = i18n.t("about.header_controls"),
                    value_text = "",
                    kind = "header",
                    disabled = true
                },
                {
                    label = i18n.t("about.menu_key"),
                    value_text = keybind_manager.format_key(cfg.toggle_key),
                    kind = "info",
                    disabled = true
                },
                {
                    label = i18n.t("about.glasses_key"),
                    value_text = keybind_manager.format_key(cfg.glasses_key),
                    kind = "info",
                    disabled = true
                },
                {
                    label = i18n.t("about.keyboard"),
                    value_text = i18n.t("about.keyboard_val"),
                    kind = "info",
                    disabled = true
                },
                {
                    label = i18n.t("about.mouse"),
                    value_text = i18n.t("about.mouse_val"),
                    kind = "info",
                    disabled = true
                }
            }
        end
    })

    model.register_tab({
        id = "about",
        label = function() return i18n.t("tab.about") end,
        page_id = "about"
    })
end

return M
