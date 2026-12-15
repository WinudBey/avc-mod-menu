--- Unit tests for menu_config.lua

local menu_config = require("menu_config")

-- 1. Defaults & limits
do
    local cfg = menu_config.defaults()
    _G.T.assert_eq(cfg.language, "en", "default language=en")
    _G.T.assert_eq(cfg.font_size, 20, "default font_size=20")
    _G.T.assert_eq(cfg.pos_x, 40.0, "default pos_x=40")
    _G.T.assert_eq(cfg.pos_y, 40.0, "default pos_y=40")
    _G.T.assert_eq(cfg.opacity, 0.94, "default opacity=0.94")
    _G.T.assert_true(cfg.mouse_enabled, "default mouse_enabled=true")
    _G.T.assert_true(cfg.close_on_outside_click, "default close_on_outside_click=true")
    _G.T.assert_eq(cfg.theme_id, "night_blue", "default theme_id=night_blue")
    _G.T.assert_eq(cfg.toggle_key, "F8", "default toggle_key=F8")
    _G.T.assert_eq(cfg.glasses_key, "", "default glasses_key=''")
    _G.T.assert_eq(menu_config.MOD_VERSION, "0.5.0", "MOD_VERSION is 0.5.0")
    _G.T.assert_eq(menu_config.MOD_AUTHOR, "Winud", "MOD_AUTHOR is Winud")

    _G.T.assert_eq(menu_config.LIMITS.font_size.min, 16, "font_size min=16")
    _G.T.assert_eq(menu_config.LIMITS.font_size.max, 28, "font_size max=28")
    _G.T.assert_eq(menu_config.LIMITS.pos_x.max, 1600, "pos_x max=1600")
    _G.T.assert_eq(menu_config.LIMITS.pos_y.max, 900, "pos_y max=900")
end

-- 2. Sanitization & clamping
do
    local dirty = {
        language = "TR",
        font_size = 99,
        pos_x = -50,
        pos_y = 2500,
        opacity = "invalid",
        mouse_enabled = false,
        close_on_outside_click = false,
        theme_id = "invalid_theme",
        toggle_key = "Q",
        glasses_key = "f9"
    }
    local clean = menu_config.sanitize(dirty)
    _G.T.assert_eq(clean.language, "tr", "uppercase TR normalized to tr")
    _G.T.assert_eq(clean.font_size, 28, "font_size clamped to max 28")
    _G.T.assert_eq(clean.pos_x, 0, "pos_x clamped to min 0")
    _G.T.assert_eq(clean.pos_y, 900, "pos_y clamped to max 900")
    _G.T.assert_eq(clean.opacity, 0.94, "invalid opacity falls back to 0.94")
    _G.T.assert_false(clean.mouse_enabled, "mouse_enabled=false preserved")
    _G.T.assert_false(clean.close_on_outside_click, "close_on_outside_click=false preserved")
    _G.T.assert_eq(clean.theme_id, "night_blue", "invalid theme_id falls back to night_blue")
    _G.T.assert_eq(clean.toggle_key, "F8", "reserved Q toggle_key falls back to F8")
    _G.T.assert_eq(clean.glasses_key, "F9", "lowercase f9 normalized to F9")

    local conflict = menu_config.sanitize({ language = "jp", toggle_key = "F10", glasses_key = "F10", theme_id = "emerald" })
    _G.T.assert_eq(conflict.language, "en", "invalid language falls back to en")
    _G.T.assert_eq(conflict.theme_id, "emerald", "valid theme_id emerald preserved")
    _G.T.assert_eq(conflict.toggle_key, "F10", "toggle_key F10 preserved")
    _G.T.assert_eq(conflict.glasses_key, "", "duplicate glasses_key cleared on conflict")

    _G.T.assert_eq(menu_config.sanitize({ font_size = 4, opacity = 0.0 }).font_size, 16, "font_size clamps to min 16")
    _G.T.assert_eq(menu_config.sanitize({ opacity = 0.0 }).opacity, 0.3, "opacity clamps to min 0.3")
    _G.T.assert_eq(menu_config.sanitize({ opacity = 2.5 }).opacity, 1.0, "opacity clamps to max 1.0")
    _G.T.assert_eq(menu_config.sanitize(nil).pos_x, 40.0, "nil input returns defaults")
end

-- 3. In-place reset
do
    local cfg = {
        language = "tr",
        font_size = 26,
        pos_x = 320,
        pos_y = 180,
        opacity = 0.5,
        mouse_enabled = false,
        close_on_outside_click = false,
        theme_id = "purple",
        toggle_key = "F7",
        glasses_key = "F9"
    }
    local res = menu_config.reset(cfg)
    _G.T.assert_eq(res, cfg, "reset mutates and returns same table")
    _G.T.assert_eq(cfg.language, "en", "reset restores language to en")
    _G.T.assert_eq(cfg.font_size, 20, "reset restores font_size")
    _G.T.assert_eq(cfg.pos_x, 40.0, "reset restores pos_x")
    _G.T.assert_eq(cfg.pos_y, 40.0, "reset restores pos_y")
    _G.T.assert_eq(cfg.opacity, 0.94, "reset restores opacity")
    _G.T.assert_true(cfg.mouse_enabled, "reset restores mouse_enabled")
    _G.T.assert_true(cfg.close_on_outside_click, "reset restores close_on_outside_click")
    _G.T.assert_eq(cfg.theme_id, "night_blue", "reset restores theme_id")
    _G.T.assert_eq(cfg.toggle_key, "F8", "reset restores toggle_key")
    _G.T.assert_eq(cfg.glasses_key, "", "reset restores glasses_key")
end

-- 4. JSON serialize / deserialize & corrupt input handling
do
    local orig = {
        language = "tr",
        font_size = 24,
        pos_x = 120.0,
        pos_y = 200.0,
        opacity = 0.8,
        mouse_enabled = false,
        close_on_outside_click = false,
        theme_id = "gold",
        toggle_key = "F7",
        glasses_key = "INS"
    }
    local text = menu_config.serialize(orig)
    _G.T.assert_match(text, '"language": "tr"', "serialized language")
    _G.T.assert_match(text, '"font_size": 24', "serialized font_size")
    _G.T.assert_match(text, '"mouse_enabled": false', "serialized mouse_enabled")
    _G.T.assert_match(text, '"close_on_outside_click": false', "serialized close_on_outside_click")
    _G.T.assert_match(text, '"theme_id": "gold"', "serialized theme_id")
    _G.T.assert_match(text, '"toggle_key": "F7"', "serialized toggle_key")
    _G.T.assert_match(text, '"glasses_key": "INS"', "serialized glasses_key")

    local parsed, ok = menu_config.deserialize(text)
    _G.T.assert_true(ok, "deserialize succeeds")
    _G.T.assert_eq(parsed.language, "tr", "round-trip language")
    _G.T.assert_eq(parsed.font_size, 24, "round-trip font_size")
    _G.T.assert_eq(parsed.pos_x, 120.0, "round-trip pos_x")
    _G.T.assert_eq(parsed.pos_y, 200.0, "round-trip pos_y")
    _G.T.assert_eq(parsed.opacity, 0.8, "round-trip opacity")
    _G.T.assert_false(parsed.mouse_enabled, "round-trip mouse_enabled")
    _G.T.assert_false(parsed.close_on_outside_click, "round-trip close_on_outside_click")
    _G.T.assert_eq(parsed.theme_id, "gold", "round-trip theme_id")
    _G.T.assert_eq(parsed.toggle_key, "F7", "round-trip toggle_key")
    _G.T.assert_eq(parsed.glasses_key, "INS", "round-trip glasses_key")

    local empty_gk, ok_empty = menu_config.deserialize('{"glasses_key": ""}')
    _G.T.assert_true(ok_empty, "empty string glasses_key parses cleanly")
    _G.T.assert_eq(empty_gk.glasses_key, "", "empty string glasses_key stays empty")

    local bad_cfg, bad_ok = menu_config.deserialize("{not valid json")
    _G.T.assert_false(bad_ok, "malformed json returns ok=false")
    _G.T.assert_eq(bad_cfg.font_size, 20, "malformed json falls back to default font_size")
end

-- 5. Mock file save / load
do
    local mem_files = {}
    local function mock_open(path, mode)
        if mode == "w" then
            return {
                write = function(_, data) mem_files[path] = data end,
                flush = function() end,
                close = function() end
            }
        elseif mode == "r" then
            local data = mem_files[path]
            if not data then return nil end
            return {
                read = function() return data end,
                close = function() end
            }
        end
        return nil
    end

    local missing, ok_miss = menu_config.load("missing.json", mock_open)
    _G.T.assert_false(ok_miss, "missing file load returns false")
    _G.T.assert_eq(missing.pos_x, 40.0, "missing file returns defaults")

    local ok_save = menu_config.save("menu_config.json", {
        font_size = 22,
        pos_x = 300,
        pos_y = 140,
        opacity = 0.7,
        mouse_enabled = true
    }, mock_open)
    _G.T.assert_true(ok_save, "mock save succeeds")

    local loaded, ok_load = menu_config.load("menu_config.json", mock_open)
    _G.T.assert_true(ok_load, "mock load succeeds")
    _G.T.assert_eq(loaded.font_size, 22, "loaded font_size=22")
    _G.T.assert_eq(loaded.pos_x, 300, "loaded pos_x=300")
    _G.T.assert_eq(loaded.pos_y, 140, "loaded pos_y=140")
    _G.T.assert_eq(loaded.opacity, 0.7, "loaded opacity=0.7")
    _G.T.assert_true(loaded.mouse_enabled, "loaded mouse_enabled=true")
end
