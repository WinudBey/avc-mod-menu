--- Single Source of Truth (SSOT) catalog of Nodoka outfits and other heroine
--- skeletal mesh assets verified from Manifest_UFSFiles_Win64.txt.

local i18n = require("i18n")

local M = {}

local CATEGORIES = {
    nodoka = {
        id = "nodoka",
        title = "Nodoka Kiyafetleri",
        items = {
            { id = "SK_H1_001", label = "Nodoka - Kiyafet 01 (Varsayilan)", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_001" },
            { id = "SK_H1_002", label = "Nodoka - Kiyafet 02", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_002" },
            { id = "SK_H1_003", label = "Nodoka - Kiyafet 03", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_003" },
            { id = "SK_H1_003NoBoots", label = "Nodoka - Kiyafet 03 (Botsuz)", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_003NoBoots" },
            { id = "SK_H1_003BrowseOff", label = "Nodoka - Kiyafet 03 (Ust Yok)", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_003BrowseOff" },
            { id = "SK_H1_003_BrowseOffPantieON", label = "Nodoka - Kiyafet 03 (Ust Yok / Ic Camasirli)", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_003_BrowseOffPantieON" },
            { id = "SK_H1_003_HalfNude", label = "Nodoka - Kiyafet 03 (Yari Ciplak)", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_003_HalfNude" },
            { id = "SK_H1_004", label = "Nodoka - Kiyafet 04", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_004" },
            { id = "SK_H1_004N", label = "Nodoka - Kiyafet 04 (N)", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_004N" },
            { id = "SK_H1_005", label = "Nodoka - Kiyafet 05", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_005" },
            { id = "SK_H1_005N", label = "Nodoka - Kiyafet 05 (N)", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_005N" },
            { id = "SK_H1_006", label = "Nodoka - Kiyafet 06", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_006" },
            { id = "SK_H1_006N", label = "Nodoka - Kiyafet 06 (N)", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_006N" },
            { id = "SK_H1_007a", label = "Nodoka - Kiyafet 07a", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_007a" },
            { id = "SK_H1_007Na", label = "Nodoka - Kiyafet 07a (N)", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_007Na" },
            { id = "SK_H1_008", label = "Nodoka - Kiyafet 08", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_008" },
            { id = "SK_H1_008N", label = "Nodoka - Kiyafet 08 (N)", path = "/Game/AVC/Mesh/H1_Nodoka/SK_H1_008N" }
        }
    },
    heroines = {
        id = "heroines",
        title = "Diger Ana Karakterler",
        items = {
            { id = "SK_H2_001", group = "Maiko", short_label = "Kiyafet 01", label = "Maiko - Kiyafet 01", path = "/Game/AVC/Mesh/H2_Maiko/SK_H2_001" },
            { id = "SK_H2_002", group = "Maiko", short_label = "Kiyafet 02", label = "Maiko - Kiyafet 02", path = "/Game/AVC/Mesh/H2_Maiko/SK_H2_002" },
            { id = "SK_H2_003", group = "Maiko", short_label = "Kiyafet 03", label = "Maiko - Kiyafet 03", path = "/Game/AVC/Mesh/H2_Maiko/SK_H2_003" },
            { id = "SK_H2_003_OuterOff", group = "Maiko", short_label = "Kiyafet 03 (Dislik Yok)", label = "Maiko - Kiyafet 03 (Dislik Yok)", path = "/Game/AVC/Mesh/H2_Maiko/SK_H2_003_OuterOff" },
            { id = "SK_H2_003_Topless", group = "Maiko", short_label = "Kiyafet 03 (Ustsuz)", label = "Maiko - Kiyafet 03 (Ustsuz)", path = "/Game/AVC/Mesh/H2_Maiko/SK_H2_003_Topless" },
            { id = "SK_H3_001", group = "Rem", short_label = "Kiyafet 01", label = "Rem - Kiyafet 01", path = "/Game/AVC/Mesh/H3_Rem/SK_H3_001" },
            { id = "SK_H3_002", group = "Rem", short_label = "Kiyafet 02", label = "Rem - Kiyafet 02", path = "/Game/AVC/Mesh/H3_Rem/SK_H3_002" },
            { id = "SK_H3_003", group = "Rem", short_label = "Kiyafet 03", label = "Rem - Kiyafet 03", path = "/Game/AVC/Mesh/H3_Rem/SK_H3_003" },
            { id = "SK_H4_001", group = "Yuna", short_label = "Kiyafet 01", label = "Yuna - Kiyafet 01", path = "/Game/AVC/Mesh/H4_Yuna/SK_H4_001" },
            { id = "SK_H4_002", group = "Yuna", short_label = "Kiyafet 02", label = "Yuna - Kiyafet 02", path = "/Game/AVC/Mesh/H4_Yuna/SK_H4_002" },
            { id = "SK_H4_002_WithOuter", group = "Yuna", short_label = "Kiyafet 02 (Dislikli)", label = "Yuna - Kiyafet 02 (Dislikli)", path = "/Game/AVC/Mesh/H4_Yuna/SK_H4_002_WithOuter" },
            { id = "SK_H4_003", group = "Yuna", short_label = "Kiyafet 03", label = "Yuna - Kiyafet 03", path = "/Game/AVC/Mesh/H4_Yuna/SK_H4_003" },
            { id = "SK_H4_003_OuterOnly", group = "Yuna", short_label = "Kiyafet 03 (Sadece Dislik)", label = "Yuna - Kiyafet 03 (Sadece Dislik)", path = "/Game/AVC/Mesh/H4_Yuna/SK_H4_003_OuterOnly" },
            { id = "SK_H5_001", group = "Mobuko", short_label = "Kiyafet 01", label = "Mobuko - Kiyafet 01", path = "/Game/AVC/Mesh/H5_Mobuko/SK_H5_001" },
            { id = "SK_H7_001", group = "Kaitou", short_label = "Kiyafet 01", label = "Kaitou - Kiyafet 01", path = "/Game/AVC/Mesh/H7_Kaitou/SK_H7_001" }
        }
    }
}

--- Convert a UE package path like "/Game/AVC/Mesh/H1_Nodoka/SK_H1_004"
--- into a full UE object path "/Game/AVC/Mesh/H1_Nodoka/SK_H1_004.SK_H1_004".
---@param pkg_path string
---@return string
function M.to_object_path(pkg_path)
    if type(pkg_path) ~= "string" then
        return ""
    end
    local asset_name = string.match(pkg_path, "([^/]+)$")
    if not asset_name or asset_name == "" then
        return pkg_path
    end
    if string.find(asset_name, ".", 1, true) then
        return pkg_path
    end
    return pkg_path .. "." .. asset_name
end

--- Return a category table by id ("nodoka", "heroines").
---@param cat_id string
---@return table|nil
function M.get_category(cat_id)
    return CATEGORIES[cat_id]
end

--- Return localized category title for a category id.
---@param cat_id string
---@return string
function M.get_category_title(cat_id)
    return i18n.t("page.models_" .. tostring(cat_id))
end

--- Return localized short label for a catalog item (e.g. "Outfit 01" / "Kiyafet 01").
---@param entry table|nil
---@return string
function M.get_item_short_label(entry)
    if not entry then
        return ""
    end
    if entry.group then
        return i18n.t("outfit_short." .. tostring(entry.id))
    end
    return i18n.t("outfit." .. tostring(entry.id))
end

--- Return localized full display label for a catalog item (e.g. "Maiko - Outfit 01").
---@param entry table|nil
---@return string
function M.get_item_label(entry)
    if not entry then
        return ""
    end
    if entry.group then
        return tostring(entry.group) .. " - " .. M.get_item_short_label(entry)
    end
    return i18n.t("outfit." .. tostring(entry.id))
end

--- Group items of a category sequentially by `item.group`, preserving first-seen group order
--- and item order within each group. Returns an empty table for ungrouped/unknown categories.
---@param cat_id string
---@return table Array of { name: string, items: table }
function M.get_grouped_items(cat_id)
    local cat = CATEGORIES[cat_id]
    if not cat or not cat.items then
        return {}
    end
    local groups = {}
    local by_name = {}
    for _, item in ipairs(cat.items) do
        local gname = item.group
        if type(gname) == "string" and gname ~= "" then
            local grp = by_name[gname]
            if not grp then
                grp = { name = gname, items = {} }
                by_name[gname] = grp
                table.insert(groups, grp)
            end
            table.insert(grp.items, item)
        end
    end
    return groups
end

--- Return all categories keyed by id.
---@return table
function M.categories()
    return CATEGORIES
end

--- Find an entry across all categories by its unique id.
---@param id string
---@return table|nil
function M.find_by_id(id)
    for _, cat in pairs(CATEGORIES) do
        for _, item in ipairs(cat.items) do
            if item.id == id then
                return item
            end
        end
    end
    return nil
end

return M
