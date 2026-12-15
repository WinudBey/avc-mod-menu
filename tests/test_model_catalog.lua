--- Unit tests for model_catalog.lua

local i18n = require("i18n")
local catalog = require("model_catalog")

-- Test category counts (17 nodoka, 15 heroines, npcs removed)
do
    local nodoka = catalog.get_category("nodoka")
    local heroines = catalog.get_category("heroines")
    local npcs = catalog.get_category("npcs")

    _G.T.assert_true(nodoka ~= nil and type(nodoka.items) == "table", "nodoka category exists")
    _G.T.assert_true(heroines ~= nil and type(heroines.items) == "table", "heroines category exists")
    _G.T.assert_eq(npcs, nil, "npcs category removed")

    _G.T.assert_eq(#nodoka.items, 17, "nodoka category has 17 items")
    _G.T.assert_eq(#heroines.items, 15, "heroines category has 15 items")
end

-- Test unique IDs, /Game/AVC/Mesh/ prefix, and to_object_path formatting
do
    local seen = {}
    local cats = catalog.categories()
    for cat_id, cat in pairs(cats) do
        for _, item in ipairs(cat.items) do
            _G.T.assert_true(type(item.id) == "string" and item.id ~= "", "item id non-empty in " .. cat_id)
            _G.T.assert_false(seen[item.id] == true, "duplicate id detected: " .. item.id)
            seen[item.id] = true

            _G.T.assert_match(item.path, "^/Game/AVC/Mesh/", "path starts with /Game/AVC/Mesh/: " .. item.path)
            _G.T.assert_false(string.find(item.path, "%.uasset$") ~= nil, "path must not end with .uasset")

            local obj_path = catalog.to_object_path(item.path)
            local tail = string.match(item.path, "([^/]+)$")
            _G.T.assert_eq(obj_path, item.path .. "." .. tail, "to_object_path appends .AssetName")
        end
    end
end

-- Test find_by_id lookup
do
    local h1 = catalog.find_by_id("SK_H1_004")
    _G.T.assert_true(h1 ~= nil, "SK_H1_004 found")
    _G.T.assert_eq(h1.path, "/Game/AVC/Mesh/H1_Nodoka/SK_H1_004", "SK_H1_004 path matches")

    local h2 = catalog.find_by_id("SK_H2_001")
    _G.T.assert_true(h2 ~= nil, "SK_H2_001 found")
    _G.T.assert_eq(catalog.to_object_path(h2.path), "/Game/AVC/Mesh/H2_Maiko/SK_H2_001.SK_H2_001", "SK_H2_001 object path matches")

    _G.T.assert_eq(catalog.find_by_id("NON_EXISTENT"), nil, "unknown id returns nil")
end

-- Test heroines group metadata and get_grouped_items()
do
    local heroines = catalog.get_category("heroines")
    for _, item in ipairs(heroines.items) do
        _G.T.assert_true(type(item.group) == "string" and item.group ~= "", "heroine item has group: " .. item.id)
        _G.T.assert_true(type(item.short_label) == "string" and item.short_label ~= "", "heroine item has short_label: " .. item.id)
        _G.T.assert_eq(item.label, item.group .. " - " .. item.short_label, "label matches group - short_label for " .. item.id)
    end

    local groups = catalog.get_grouped_items("heroines")
    _G.T.assert_eq(#groups, 5, "heroines has 5 character groups")

    local expected = {
        { name = "Maiko", count = 5 },
        { name = "Rem", count = 3 },
        { name = "Yuna", count = 5 },
        { name = "Mobuko", count = 1 },
        { name = "Kaitou", count = 1 }
    }
    for i, exp in ipairs(expected) do
        _G.T.assert_eq(groups[i].name, exp.name, "group " .. tostring(i) .. " name is " .. exp.name)
        _G.T.assert_eq(#groups[i].items, exp.count, "group " .. exp.name .. " count matches")
    end

    local nodoka_groups = catalog.get_grouped_items("nodoka")
    _G.T.assert_eq(#nodoka_groups, 0, "nodoka returns 0 groups (flat category)")
    local unknown_groups = catalog.get_grouped_items("unknown")
    _G.T.assert_eq(#unknown_groups, 0, "unknown category returns 0 groups")
end

-- Test localized category/item helpers in EN and TR
do
    i18n.set_language("en")
    _G.T.assert_eq(catalog.get_category_title("nodoka"), "Nodoka Outfits", "EN nodoka category title")
    _G.T.assert_eq(catalog.get_category_title("heroines"), "Other Main Heroines", "EN heroines category title")
    local h1 = catalog.find_by_id("SK_H1_001")
    local h2 = catalog.find_by_id("SK_H2_003_OuterOff")
    _G.T.assert_eq(catalog.get_item_label(h1), "Nodoka - Outfit 01 (Default)", "EN SK_H1_001 label")
    _G.T.assert_eq(catalog.get_item_short_label(h2), "Outfit 03 (No Outer)", "EN SK_H2_003_OuterOff short label")
    _G.T.assert_eq(catalog.get_item_label(h2), "Maiko - Outfit 03 (No Outer)", "EN SK_H2_003_OuterOff full label")

    i18n.set_language("tr")
    _G.T.assert_eq(catalog.get_category_title("nodoka"), "Nodoka Kiyafetleri", "TR nodoka category title")
    _G.T.assert_eq(catalog.get_category_title("heroines"), "Diger Ana Karakterler", "TR heroines category title")
    _G.T.assert_eq(catalog.get_item_label(h1), "Nodoka - Kiyafet 01 (Varsayilan)", "TR SK_H1_001 label")
    _G.T.assert_eq(catalog.get_item_short_label(h2), "Kiyafet 03 (Dislik Yok)", "TR SK_H2_003_OuterOff short label")
    _G.T.assert_eq(catalog.get_item_label(h2), "Maiko - Kiyafet 03 (Dislik Yok)", "TR SK_H2_003_OuterOff full label")

    i18n.set_language("en")
end
