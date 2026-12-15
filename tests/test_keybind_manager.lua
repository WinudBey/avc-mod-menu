--- Unit tests for keybind_manager.lua

local i18n = require("i18n")
local keybind_manager = require("keybind_manager")

i18n.set_language("en")

-- 1. Bindable key catalog & reserved key exclusions
do
    _G.T.assert_true(keybind_manager.is_bindable("F8"), "F8 is bindable")
    _G.T.assert_true(keybind_manager.is_bindable("F9"), "F9 is bindable")
    _G.T.assert_true(keybind_manager.is_bindable("INS"), "INS is bindable")
    _G.T.assert_true(keybind_manager.is_bindable("DEL"), "DEL is bindable")
    _G.T.assert_true(keybind_manager.is_bindable("NUM_ONE"), "NUM_ONE is bindable")
    _G.T.assert_true(keybind_manager.is_bindable("K"), "K is bindable")

    _G.T.assert_false(keybind_manager.is_bindable("Q"), "Q reserved for prev tab")
    _G.T.assert_false(keybind_manager.is_bindable("E"), "E reserved for next tab")
    _G.T.assert_false(keybind_manager.is_bindable("ESCAPE"), "ESCAPE reserved for cancel")
    _G.T.assert_false(keybind_manager.is_bindable("BACKSPACE"), "BACKSPACE reserved for clear/back")
    _G.T.assert_false(keybind_manager.is_bindable("UP_ARROW"), "UP_ARROW reserved for navigation")
    _G.T.assert_false(keybind_manager.is_bindable("RETURN"), "RETURN reserved for activate")
    _G.T.assert_false(keybind_manager.is_bindable(""), "empty key is not bindable")

    _G.T.assert_eq(keybind_manager.format_key(""), "None", "empty key formats as None in EN")
    _G.T.assert_eq(keybind_manager.format_key(nil), "None", "nil key formats as None in EN")
    i18n.set_language("tr")
    _G.T.assert_eq(keybind_manager.format_key(""), "Yok", "empty key formats as Yok in TR")
    i18n.set_language("en")
    _G.T.assert_eq(keybind_manager.format_key("INS"), "Insert", "INS formats as Insert")
    _G.T.assert_eq(keybind_manager.format_key("NUM_FIVE"), "Num 5", "NUM_FIVE formats as Num 5")
end

-- 2. Interactive capture: assign, ESC cancel, Backspace clear/protect, conflict swap & protection
do
    local cfg = { toggle_key = "F8", glasses_key = "" }
    local save_count = 0
    local change_count = 0
    local kb = keybind_manager.create(cfg, function(should_save)
        change_count = change_count + 1
        if should_save then
            save_count = save_count + 1
        end
    end)

    _G.T.assert_false(kb.is_capturing(), "not capturing initially")
    _G.T.assert_eq(kb.get_display_value("toggle_key"), "F8", "toggle_key display is F8")
    _G.T.assert_eq(kb.get_display_value("glasses_key"), "None", "glasses_key display is None in EN")

    -- Start capture on toggle_key and cancel with ESC
    _G.T.assert_true(kb.start_capture("toggle_key"), "start_capture toggle_key succeeds")
    _G.T.assert_true(kb.is_capturing(), "is_capturing true")
    _G.T.assert_eq(kb.get_display_value("toggle_key"), "Press a key...", "capturing row shows EN prompt")
    i18n.set_language("tr")
    _G.T.assert_eq(kb.get_display_value("toggle_key"), "Tusa basin...", "capturing row switches dynamically to TR prompt")
    _G.T.assert_match(kb.get_status_message(), "ESC: Iptal", "capture status switches dynamically to TR")
    i18n.set_language("en")
    _G.T.assert_match(kb.get_status_message(), "ESC: Cancel", "capture status switches back to EN")
    _G.T.assert_true(kb.handle_capture_key("ESCAPE"), "ESCAPE handled")
    _G.T.assert_false(kb.is_capturing(), "capture cleared after ESC")
    _G.T.assert_eq(cfg.toggle_key, "F8", "toggle_key unchanged on ESC")
    _G.T.assert_eq(save_count, 0, "ESC does not trigger save")

    -- Backspace on toggle_key is rejected (cannot be cleared)
    kb.start_capture("toggle_key")
    _G.T.assert_true(kb.handle_capture_key("BACKSPACE"), "BACKSPACE consumed on toggle_key")
    _G.T.assert_false(kb.is_capturing(), "capture stops after toggle_key Backspace")
    _G.T.assert_eq(cfg.toggle_key, "F8", "toggle_key remains F8")
    _G.T.assert_eq(save_count, 0, "rejected Backspace does not save")

    -- Assign toggle_key to F7
    kb.start_capture("toggle_key")
    _G.T.assert_true(kb.handle_capture_key("F7"), "F7 assigned to toggle_key")
    _G.T.assert_eq(cfg.toggle_key, "F7", "cfg.toggle_key is F7")
    _G.T.assert_eq(save_count, 1, "assigning toggle_key triggers save")

    -- Trying to assign F7 (currently toggle_key) to empty glasses_key is blocked
    kb.start_capture("glasses_key")
    _G.T.assert_true(kb.handle_capture_key("F7"), "conflict consumed")
    _G.T.assert_eq(cfg.toggle_key, "F7", "toggle_key protected from becoming empty")
    _G.T.assert_eq(cfg.glasses_key, "", "glasses_key remains empty")
    _G.T.assert_eq(save_count, 1, "blocked conflict does not save")

    -- Assign glasses_key to F9
    kb.start_capture("glasses_key")
    _G.T.assert_true(kb.handle_capture_key("F9"), "F9 assigned to glasses_key")
    _G.T.assert_eq(cfg.glasses_key, "F9", "cfg.glasses_key is F9")
    _G.T.assert_eq(save_count, 2, "assigning glasses_key triggers save")

    -- Swap on conflict when both keys are populated (assign toggle_key to F9 -> swaps to F7/F9)
    kb.start_capture("toggle_key")
    _G.T.assert_true(kb.handle_capture_key("F9"), "conflict swap succeeds")
    _G.T.assert_eq(cfg.toggle_key, "F9", "toggle_key swapped to F9")
    _G.T.assert_eq(cfg.glasses_key, "F7", "glasses_key swapped to F7")
    _G.T.assert_eq(save_count, 3, "swap triggers save")

    -- Clear glasses_key with Backspace
    kb.start_capture("glasses_key")
    _G.T.assert_true(kb.handle_capture_key("BACKSPACE"), "BACKSPACE clears glasses_key")
    _G.T.assert_eq(cfg.glasses_key, "", "glasses_key cleared to empty")
    _G.T.assert_eq(save_count, 4, "clearing glasses_key triggers save")
    _G.T.assert_true(change_count >= 8, "on_change invoked across capture transitions")
end
