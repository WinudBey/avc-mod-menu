--- Unit tests for i18n.lua (EN/TR localization, parity, ASCII safety, and formatting)

local i18n = require("i18n")

-- 1. Default language, normalization, and language index helpers
do
    _G.T.assert_eq(i18n.DEFAULT_LANGUAGE, "en", "DEFAULT_LANGUAGE is en")
    _G.T.assert_eq(i18n.get_language(), "en", "initial active language is en")
    _G.T.assert_eq(#i18n.LANGUAGES, 2, "two languages registered")
    _G.T.assert_eq(i18n.LANGUAGES[1].id, "en", "first language is en")
    _G.T.assert_eq(i18n.LANGUAGES[2].id, "tr", "second language is tr")

    _G.T.assert_true(i18n.is_valid("en"), "en is valid")
    _G.T.assert_true(i18n.is_valid("TR"), "TR is valid (case-insensitive)")
    _G.T.assert_false(i18n.is_valid("fr"), "fr is invalid")
    _G.T.assert_false(i18n.is_valid(nil), "nil is invalid")

    _G.T.assert_eq(i18n.normalize(" TR "), "tr", "normalize trims and lowercases")
    _G.T.assert_eq(i18n.normalize("de"), "en", "normalize falls back to en")
    _G.T.assert_eq(i18n.normalize(123), "en", "normalize non-string falls back to en")

    _G.T.assert_eq(i18n.get_language_index("en"), 1, "index for en is 1")
    _G.T.assert_eq(i18n.get_language_index("tr"), 2, "index for tr is 2")
    _G.T.assert_eq(i18n.get_language_by_index(0).id, "en", "index 0 clamps to en")
    _G.T.assert_eq(i18n.get_language_by_index(99).id, "tr", "index 99 clamps to tr")
end

-- 2. Translation lookup, formatting, language switching, and fallback
do
    i18n.set_language("en")
    _G.T.assert_eq(i18n.t("tab.settings"), "Settings", "EN tab.settings")
    _G.T.assert_eq(i18n.t("switcher.applied", 3), "Applied (3 comp.)", "EN formatted string")
    _G.T.assert_eq(i18n.t("missing.key.check"), "missing.key.check", "missing key falls back to key name")

    _G.T.assert_eq(i18n.set_language("tr"), "tr", "set_language('tr') returns tr")
    _G.T.assert_eq(i18n.get_language(), "tr", "active language is tr")
    _G.T.assert_eq(i18n.t("tab.settings"), "Ayarlar", "TR tab.settings")
    _G.T.assert_eq(i18n.t("switcher.applied", 3), "Uygulandi (3 bilesen)", "TR formatted string")

    _G.T.assert_eq(i18n.set_language("invalid"), "en", "invalid language resets to default en")
    _G.T.assert_eq(i18n.get_language(), "en", "active language restored to en")
end

-- 3. Exact bidirectional key parity and non-empty ASCII-only strings in both dictionaries
do
    local en = i18n.STRINGS.en
    local tr = i18n.STRINGS.tr
    local en_count = 0
    local tr_count = 0

    for k, v in pairs(en) do
        en_count = en_count + 1
        _G.T.assert_true(type(v) == "string" and #v > 0, "EN non-empty string for " .. k)
        _G.T.assert_true(string.match(v, "^[\032-\126]+$") ~= nil, "EN ASCII-safe string for " .. k)
        _G.T.assert_true(tr[k] ~= nil, "TR dictionary contains key " .. k)
    end

    for k, v in pairs(tr) do
        tr_count = tr_count + 1
        _G.T.assert_true(type(v) == "string" and #v > 0, "TR non-empty string for " .. k)
        _G.T.assert_true(string.match(v, "^[\032-\126]+$") ~= nil, "TR ASCII-safe string for " .. k)
        _G.T.assert_true(en[k] ~= nil, "EN dictionary contains key " .. k)
    end

    _G.T.assert_eq(en_count, tr_count, "EN and TR dictionary counts match")
    _G.T.assert_true(en_count >= 100, "at least 100 localized keys present")
end

i18n.set_language("en")
