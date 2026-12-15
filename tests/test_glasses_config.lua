--- Unit tests for glasses_config.lua

local glasses_config = require("glasses_config")

-- 1. Defaults & presets
do
    local cfg = glasses_config.defaults()
    _G.T.assert_false(cfg.enabled, "default enabled is false")
    _G.T.assert_eq(cfg.style_index, 1, "default style_index=1")
    _G.T.assert_eq(cfg.color_index, 1, "default color_index=1")
    _G.T.assert_eq(cfg.lens_index, 1, "default lens_index=1")
    _G.T.assert_eq(cfg.offset_forward, 0.0, "default offset_forward=0")
    _G.T.assert_eq(cfg.offset_up, 0.0, "default offset_up=0")
    _G.T.assert_eq(cfg.offset_right, 0.0, "default offset_right=0")
    _G.T.assert_eq(cfg.rot_pitch, 0.0, "default rot_pitch=0")
    _G.T.assert_eq(cfg.scale, 1.0, "default scale=1.0")

    _G.T.assert_eq(glasses_config.get_style(cfg).id, "classic", "style 1 is classic")
    _G.T.assert_eq(glasses_config.get_color(cfg).id, "black", "color 1 is black")
    _G.T.assert_eq(glasses_config.get_lens(cfg).id, "clear", "lens 1 is clear")
    _G.T.assert_eq(#glasses_config.STYLES, 4, "4 styles defined")
    _G.T.assert_eq(#glasses_config.COLORS, 6, "6 colors defined")
    _G.T.assert_eq(#glasses_config.LENS_MODES, 4, "4 lens modes defined")
end

-- 2. Sanitization and clamping
do
    local dirty = {
        enabled = true,
        style_index = 99,
        color_index = -5,
        lens_index = 3.7,
        offset_forward = 42.0,
        offset_up = -99.0,
        offset_right = "not_a_number",
        rot_pitch = -80,
        scale = 0.05
    }
    local clean = glasses_config.sanitize(dirty)
    _G.T.assert_true(clean.enabled, "enabled preserved")
    _G.T.assert_eq(clean.style_index, 4, "style_index clamped to max")
    _G.T.assert_eq(clean.color_index, 1, "color_index clamped to min")
    _G.T.assert_eq(clean.lens_index, 4, "lens_index rounded & clamped")
    _G.T.assert_eq(clean.offset_forward, 4.0, "offset_forward clamped to 4.0")
    _G.T.assert_eq(clean.offset_up, -4.0, "offset_up clamped to -4.0")
    _G.T.assert_eq(clean.offset_right, 0.0, "invalid offset_right falls back to 0.0")
    _G.T.assert_eq(clean.rot_pitch, -30.0, "rot_pitch clamped to -30")
    _G.T.assert_eq(clean.scale, 0.60, "scale clamped to 0.60")
    _G.T.assert_eq(glasses_config.sanitize({ scale = 5.0 }).scale, 2.0, "scale clamped to 2.00")
end

-- 3. reset_fit preserves look and enabled state
do
    local cfg = {
        enabled = true,
        style_index = 3,
        color_index = 5,
        lens_index = 2,
        offset_forward = 1.4,
        offset_up = -0.8,
        offset_right = 0.6,
        rot_pitch = 12,
        scale = 1.25
    }
    glasses_config.reset_fit(cfg)
    _G.T.assert_true(cfg.enabled, "reset_fit preserves enabled")
    _G.T.assert_eq(cfg.style_index, 3, "reset_fit preserves style_index")
    _G.T.assert_eq(cfg.color_index, 5, "reset_fit preserves color_index")
    _G.T.assert_eq(cfg.lens_index, 2, "reset_fit preserves lens_index")
    _G.T.assert_eq(cfg.offset_forward, 0.0, "reset_fit clears offset_forward")
    _G.T.assert_eq(cfg.offset_up, 0.0, "reset_fit clears offset_up")
    _G.T.assert_eq(cfg.offset_right, 0.0, "reset_fit clears offset_right")
    _G.T.assert_eq(cfg.rot_pitch, 0.0, "reset_fit clears rot_pitch")
    _G.T.assert_eq(cfg.scale, 1.0, "reset_fit resets scale")
end

-- 4. JSON serialize / deserialize round-trip & corrupt input handling
do
    local orig = {
        enabled = true,
        style_index = 2,
        color_index = 4,
        lens_index = 3,
        offset_forward = 1.2,
        offset_up = -0.6,
        offset_right = 0.4,
        rot_pitch = -8.0,
        scale = 1.15
    }
    local text = glasses_config.serialize(orig)
    _G.T.assert_match(text, '"enabled": true', "serialized enabled")
    _G.T.assert_match(text, '"style_index": 2', "serialized style_index")

    local parsed, ok = glasses_config.deserialize(text)
    _G.T.assert_true(ok, "deserialize succeeds")
    _G.T.assert_true(parsed.enabled, "round-trip enabled")
    _G.T.assert_eq(parsed.style_index, 2, "round-trip style_index")
    _G.T.assert_eq(parsed.color_index, 4, "round-trip color_index")
    _G.T.assert_eq(parsed.lens_index, 3, "round-trip lens_index")
    _G.T.assert_eq(parsed.offset_forward, 1.2, "round-trip offset_forward")
    _G.T.assert_eq(parsed.offset_up, -0.6, "round-trip offset_up")
    _G.T.assert_eq(parsed.offset_right, 0.4, "round-trip offset_right")
    _G.T.assert_eq(parsed.rot_pitch, -8.0, "round-trip rot_pitch")
    _G.T.assert_eq(parsed.scale, 1.15, "round-trip scale")

    local bad, bad_ok = glasses_config.deserialize("{not json at all")
    _G.T.assert_false(bad_ok, "corrupt text returns ok=false")
    _G.T.assert_false(bad.enabled, "corrupt text falls back to default enabled=false")
end

-- 5. File save / load / missing file fallback (using virtual VFS opener when io.open is absent in fengari)
do
    local vfs = {}
    local function mem_open(path, mode)
        if mode == "w" then
            local chunks = {}
            return {
                write = function(_, s) table.insert(chunks, s) end,
                flush = function() end,
                close = function() vfs[path] = table.concat(chunks, "") end
            }
        elseif mode == "r" then
            local data = vfs[path]
            if not data then
                return nil, "no such file"
            end
            return {
                read = function() return data end,
                close = function() end
            }
        end
        return nil, "unsupported mode"
    end

    local test_path = "glasses_config_test.json"
    local cfg = glasses_config.defaults()
    cfg.enabled = true
    cfg.style_index = 4
    cfg.scale = 1.1
    local ok_save = glasses_config.save(test_path, cfg, mem_open)
    _G.T.assert_true(ok_save, "save succeeded")

    local loaded, ok_load = glasses_config.load(test_path, mem_open)
    _G.T.assert_true(ok_load, "load succeeded")
    _G.T.assert_true(loaded.enabled, "loaded enabled=true")
    _G.T.assert_eq(loaded.style_index, 4, "loaded style_index=4")
    _G.T.assert_eq(loaded.scale, 1.1, "loaded scale=1.1")

    local missing_cfg, missing_ok = glasses_config.load("missing_file.json", mem_open)
    _G.T.assert_false(missing_ok, "missing file returns ok=false")
    _G.T.assert_eq(missing_cfg.style_index, 1, "missing file returns default style_index")
end
