--- Model & outfit switcher menu tab and sub-tab pages for AVCModMenu.

local i18n = require("i18n")

local M = {}

--- Build dynamic items for a catalog category sub-tab page.
---@param catalog table
---@param switcher table
---@param cat_id string
---@return table Array of menu items
local function build_category_items(catalog, switcher, cat_id)
    local cat = catalog.get_category(cat_id)
    local status = switcher.get_status()
    local active_txt = i18n.t("common.active")
    local items = {}
    local groups = catalog.get_grouped_items and catalog.get_grouped_items(cat_id) or {}
    if #groups > 0 then
        for _, grp in ipairs(groups) do
            table.insert(items, {
                label = "-> " .. tostring(grp.name),
                value_text = "",
                kind = "header",
                disabled = true
            })
            for _, entry in ipairs(grp.items) do
                local is_active = (status.active_id == entry.id)
                local short_lbl = catalog.get_item_short_label
                    and catalog.get_item_short_label(entry)
                    or tostring(entry.short_label or entry.label)
                table.insert(items, {
                    label = "  " .. short_lbl,
                    value_text = is_active and active_txt or "",
                    is_active = is_active,
                    kind = "action",
                    on_select = function()
                        switcher.select_and_apply(entry)
                    end
                })
            end
        end
    elseif cat and cat.items then
        for _, entry in ipairs(cat.items) do
            local is_active = (status.active_id == entry.id)
            local lbl = catalog.get_item_label and catalog.get_item_label(entry) or entry.label
            table.insert(items, {
                label = lbl,
                value_text = is_active and active_txt or "",
                is_active = is_active,
                kind = "action",
                on_select = function()
                    switcher.select_and_apply(entry)
                end
            })
        end
    end
    return items
end

--- Register model sub-tab pages and top-level "models" tab.
---@param model table Menu model instance
---@param catalog table model_catalog module
---@param switcher table model_switcher instance
function M.register(model, catalog, switcher)
    local nodoka_cat = catalog.get_category("nodoka")
    local heroines_cat = catalog.get_category("heroines")

    local nodoka_count = nodoka_cat and #nodoka_cat.items or 0
    local heroines_count = heroines_cat and #heroines_cat.items or 0

    model.register_page("models_nodoka", {
        title = function() return i18n.t("page.models_nodoka") end,
        items = function()
            return build_category_items(catalog, switcher, "nodoka")
        end
    })

    model.register_page("models_heroines", {
        title = function() return i18n.t("page.models_heroines") end,
        items = function()
            return build_category_items(catalog, switcher, "heroines")
        end
    })

    model.register_tab({
        id = "models",
        label = function() return i18n.t("tab.models") end,
        page_id = "models_nodoka",
        subtabs = {
            { id = "models_nodoka", label = function() return i18n.t("subtab.models_nodoka", nodoka_count) end },
            { id = "models_heroines", label = function() return i18n.t("subtab.models_heroines", heroines_count) end }
        },
        quick_actions = function()
            return {
                {
                    label = i18n.t("qa.auto_lock"),
                    kind = "toggle",
                    get = function() return switcher.get_auto_lock() end,
                    set = function(v) switcher.set_auto_lock(v) end
                },
                {
                    label = i18n.t("qa.apply"),
                    kind = "action",
                    on_select = function()
                        switcher.reapply_now()
                    end
                },
                {
                    label = i18n.t("qa.original"),
                    kind = "action",
                    on_select = function()
                        switcher.restore_original()
                    end
                }
            }
        end,
        status_line = function()
            local status = switcher.get_status()
            return i18n.t("models.status_line", tostring(status.active_label), tostring(status.last_status))
        end
    })
end

return M
