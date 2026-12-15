--- Unit tests for menu_model.lua

local i18n = require("i18n")
local menu_model = require("menu_model")

i18n.set_language("en")

local function make_sample_model()
    local m = menu_model.create()
    local state_val = 20
    local flag_val = false
    local action_ran = false

    m.register_page("home", {
        title = "Home",
        items = {
            { label = "Disabled 1", kind = "info", disabled = true },
            { label = "Subpage", kind = "page", target = "sub" },
            {
                label = "Action",
                kind = "action",
                on_select = function()
                    action_ran = true
                end
            },
            { label = "Disabled 2", kind = "info", disabled = true }
        }
    })

    m.register_page("sub", {
        title = "Sub",
        items = {
            {
                label = "Size",
                kind = "range",
                min = 16,
                max = 24,
                step = 2,
                get = function() return state_val end,
                set = function(v) state_val = v end
            },
            {
                label = "Flag",
                kind = "toggle",
                get = function() return flag_val end,
                set = function(v) flag_val = v end
            }
        }
    })

    return m, function() return state_val end, function() return flag_val end, function() return action_ran end
end

-- Test initial open selects first non-disabled item (index 2)
do
    local m = make_sample_model()
    m.open()
    _G.T.assert_true(m.is_open, "menu should be open")
    local st = m.get_render_state()
    _G.T.assert_eq(st.cursor, 2, "initial cursor skips disabled row 1")
    _G.T.assert_eq(st.rows[2].selected, true, "row 2 marked selected")
    _G.T.assert_eq(st.rows[1].disabled, true, "row 1 marked disabled")
end

-- Test navigation wraps around and skips disabled rows
do
    local m = make_sample_model()
    m.open()
    m.move_down()
    _G.T.assert_eq(m.get_render_state().cursor, 3, "move_down goes to 3")
    m.move_down()
    _G.T.assert_eq(m.get_render_state().cursor, 2, "move_down skips disabled 4 and wraps to 2")
    m.move_up()
    _G.T.assert_eq(m.get_render_state().cursor, 3, "move_up wraps from 2 across disabled 1 & 4 to 3")
end

-- Test push_page, range clamping, toggle, and back
do
    local m, get_val, get_flag = make_sample_model()
    m.open()
    local pushed = m.activate() -- enters "sub"
    _G.T.assert_true(pushed, "activate on page item pushes subpage")
    local st = m.get_render_state()
    _G.T.assert_eq(st.page_id, "sub", "active page is sub")
    _G.T.assert_eq(st.title, "Home / Sub", "breadcrumb shows stack")

    m.adjust_right()
    _G.T.assert_eq(get_val(), 22, "range increments by step 2")
    m.adjust_right()
    _G.T.assert_eq(get_val(), 24, "range increments to max 24")
    m.adjust_right()
    _G.T.assert_eq(get_val(), 24, "range clamps at max 24")

    m.adjust_left()
    m.adjust_left()
    m.adjust_left()
    m.adjust_left()
    m.adjust_left()
    _G.T.assert_eq(get_val(), 16, "range clamps at min 16")

    m.move_down()
    m.activate()
    _G.T.assert_true(get_flag(), "toggle flips to true on activate")
    m.adjust_left()
    _G.T.assert_false(get_flag(), "toggle flips to false on adjust_left")

    m.back()
    _G.T.assert_true(m.is_open, "back from subpage keeps menu open")
    _G.T.assert_eq(m.get_render_state().page_id, "home", "back returns to home")
    m.back()
    _G.T.assert_false(m.is_open, "back from root closes menu")
end

-- Test action callback
do
    local m, _, _, get_action_ran = make_sample_model()
    m.open()
    m.move_down() -- index 3 (Action)
    local ok = m.activate()
    _G.T.assert_true(ok, "action activate returns true")
    _G.T.assert_true(get_action_ran(), "action callback invoked")
end

-- Test page with all disabled items does not hang
do
    local m = menu_model.create()
    m.register_page("home", {
        title = "AllDisabled",
        items = {
            { label = "A", kind = "info", disabled = true },
            { label = "B", kind = "info", disabled = true }
        }
    })
    m.open()
    _G.T.assert_eq(m.get_render_state().cursor, 0, "cursor is 0 when all disabled")
    m.move_down()
    _G.T.assert_eq(m.get_render_state().cursor, 0, "move_down stays 0 when all disabled")
    _G.T.assert_false(m.activate(), "activate returns false when no selection")
end

-- Test compute_window and scrolled get_render_state
do
    local w0 = menu_model.compute_window(0, 1, 10)
    _G.T.assert_eq(w0.start_idx, 0, "empty list start_idx=0")
    _G.T.assert_eq(w0.end_idx, 0, "empty list end_idx=0")

    local w_small = menu_model.compute_window(6, 4, 10)
    _G.T.assert_eq(w_small.start_idx, 1, "small list starts at 1")
    _G.T.assert_eq(w_small.end_idx, 6, "small list ends at 6")

    local w_top = menu_model.compute_window(18, 2, 10)
    _G.T.assert_eq(w_top.start_idx, 1, "top cursor clamps window start to 1")
    _G.T.assert_eq(w_top.end_idx, 10, "top cursor window end is 10")

    local w_mid = menu_model.compute_window(18, 12, 10)
    _G.T.assert_true(w_mid.start_idx <= 12 and 12 <= w_mid.end_idx, "cursor 12 inside window")
    _G.T.assert_eq(w_mid.end_idx - w_mid.start_idx + 1, 10, "window size is 10")

    local w_bot = menu_model.compute_window(18, 18, 10)
    _G.T.assert_eq(w_bot.start_idx, 9, "bottom cursor clamps window start to 9")
    _G.T.assert_eq(w_bot.end_idx, 18, "bottom cursor clamps window end to 18")

    local m = menu_model.create()
    local long_items = {}
    for i = 1, 18 do
        table.insert(long_items, { label = "Item " .. tostring(i), kind = "action", on_select = function() end })
    end
    m.register_page("home", { title = "LongList", items = long_items })
    m.open()
    for _ = 1, 11 do
        m.move_down()
    end
    local st = m.get_render_state(10)
    _G.T.assert_eq(st.cursor, 12, "cursor moved to 12")
    _G.T.assert_eq(#st.rows, 18, "all 18 rows preserved in st.rows")
    _G.T.assert_eq(#st.visible_rows, 10, "visible_rows sliced to 10")
    _G.T.assert_match(st.scroll_hint, "^%d+%-%d+ / 18$", "scroll_hint formatted correctly")
    local found_selected = false
    for _, vr in ipairs(st.visible_rows) do
        if vr.selected and vr.index == 12 then
            found_selected = true
        end
    end
    _G.T.assert_true(found_selected, "selected row 12 is inside visible_rows")
    _G.T.assert_eq(st.has_scroll, true, "has_scroll is true for 18 rows")
    _G.T.assert_eq(st.can_scroll_up, true, "can_scroll_up is true when window starts > 1")
    _G.T.assert_eq(st.can_scroll_down, true, "can_scroll_down is true when window ends < 18")
end

-- Test mouse-ready methods: select_index, activate_index, adjust_index, scroll_window, render metadata
do
    local m, get_val, get_flag, get_action_ran = make_sample_model()
    local changes = 0
    m.on_change = function()
        changes = changes + 1
    end
    m.open()
    local c_after_open = changes

    -- select_index ignores disabled, out-of-bounds, and already-selected
    _G.T.assert_false(m.select_index(1), "select_index rejects disabled row 1")
    _G.T.assert_false(m.select_index(99), "select_index rejects out-of-bounds")
    _G.T.assert_false(m.select_index(2), "select_index returns false when already selected")
    _G.T.assert_eq(changes, c_after_open, "no extra notify on no-op select_index")

    _G.T.assert_true(m.select_index(3), "select_index selects valid row 3")
    _G.T.assert_eq(m.get_render_state().cursor, 3, "cursor updated to 3")
    _G.T.assert_true(m.activate_index(3), "activate_index triggers action")
    _G.T.assert_true(get_action_ran(), "action ran via activate_index")

    -- activate_index on page item pushes subpage
    _G.T.assert_true(m.activate_index(2), "activate_index pushes subpage")
    local st_sub = m.get_render_state(10)
    _G.T.assert_eq(st_sub.page_id, "sub", "pushed to sub")
    _G.T.assert_eq(st_sub.page_title, "Sub", "page_title is Sub")
    _G.T.assert_eq(st_sub.breadcrumb, "Home", "breadcrumb shows parent Home")
    _G.T.assert_eq(st_sub.can_go_back, true, "can_go_back true on subpage")

    -- adjust_index on range and toggle
    _G.T.assert_true(m.adjust_index(1, 1), "adjust_index increments range")
    _G.T.assert_eq(get_val(), 22, "range value is 22")
    _G.T.assert_true(m.adjust_index(1, -1), "adjust_index decrements range")
    _G.T.assert_eq(get_val(), 20, "range value is 20")
    _G.T.assert_true(m.adjust_index(2, 1), "adjust_index flips toggle")
    _G.T.assert_true(get_flag(), "toggle flipped to true")

    -- scroll_window clamps without wrapping
    _G.T.assert_eq(m.scroll_window(-1, 10), 1, "scroll_window -1 moves from 2 to 1")
    _G.T.assert_eq(m.scroll_window(-1, 10), 1, "scroll_window -1 clamps at 1 (no wrap)")
    _G.T.assert_eq(m.scroll_window(1, 10), 2, "scroll_window +1 moves from 1 to 2")
    _G.T.assert_eq(m.scroll_window(1, 10), 2, "scroll_window +1 clamps at 2 (no wrap)")

    m.back()
    local st_home = m.get_render_state(10)
    _G.T.assert_eq(st_home.can_go_back, false, "can_go_back false at root")
    _G.T.assert_eq(st_home.breadcrumb, "In-Game Mod Menu", "root breadcrumb text in EN")
end

-- Test viewport-preserving scroll_offset (no auto-scroll when selecting/clicking visible edge rows)
do
    local w_keep = menu_model.compute_window(18, 9, 10, 1)
    _G.T.assert_eq(w_keep.start_idx, 1, "compute_window keeps start_idx=1 when cursor=9 is inside 1..10")
    _G.T.assert_eq(w_keep.end_idx, 10, "compute_window keeps end_idx=10 when cursor=9 is inside 1..10")

    local w_down = menu_model.compute_window(18, 11, 10, 1)
    _G.T.assert_eq(w_down.start_idx, 2, "compute_window scrolls minimally down to start_idx=2 for cursor=11")
    _G.T.assert_eq(w_down.end_idx, 11, "compute_window scrolls minimally down to end_idx=11 for cursor=11")

    local w_up = menu_model.compute_window(18, 4, 10, 5)
    _G.T.assert_eq(w_up.start_idx, 4, "compute_window scrolls minimally up to start_idx=4 for cursor=4")
    _G.T.assert_eq(w_up.end_idx, 13, "compute_window scrolls minimally up to end_idx=13 for cursor=4")

    local m = menu_model.create()
    local items = {}
    for i = 1, 18 do
        table.insert(items, { label = "Item " .. tostring(i), kind = "action", on_select = function() end })
    end
    m.register_page("home", { title = "Long", items = items })
    m.open()

    m.select_index(10)
    local st1 = m.get_render_state(10)
    _G.T.assert_eq(st1.window_start, 1, "select_index(10) keeps window_start=1")
    _G.T.assert_eq(st1.window_end, 10, "select_index(10) keeps window_end=10")

    m.activate_index(9)
    local st2 = m.get_render_state(10)
    _G.T.assert_eq(st2.window_start, 1, "activate_index(9) keeps window_start=1")
    _G.T.assert_eq(st2.window_end, 10, "activate_index(9) keeps window_end=10")

    m.scroll_window(1, 10)
    local st3 = m.get_render_state(10)
    _G.T.assert_eq(st3.window_start, 2, "scroll_window(1) shifts window_start to 2")
    _G.T.assert_eq(st3.window_end, 11, "scroll_window(1) shifts window_end to 11")

    m.scroll_window(-1, 10)
    local st4 = m.get_render_state(10)
    _G.T.assert_eq(st4.window_start, 1, "scroll_window(-1) shifts window_start back to 1")
    _G.T.assert_eq(st4.window_end, 10, "scroll_window(-1) shifts window_end back to 10")

    m.scroll_window(20, 10)
    local st5 = m.get_render_state(10)
    _G.T.assert_eq(st5.window_start, 9, "scroll_window(20) clamps window_start at 9")
    _G.T.assert_eq(st5.window_end, 18, "scroll_window(20) clamps window_end at 18")

    m.scroll_window(-20, 10)
    local st6 = m.get_render_state(10)
    _G.T.assert_eq(st6.window_start, 1, "scroll_window(-20) clamps window_start at 1")
    _G.T.assert_eq(st6.window_end, 10, "scroll_window(-20) clamps window_end at 10")
end

-- 7. Wrap-around range items, top tabs, sub-tabs, quick actions & glasses pages integration
do
    local glasses_config = require("glasses_config")
    local page_glasses = require("pages.glasses")

    local cfg = glasses_config.defaults()
    local sync_calls = 0
    local reset_calls = 0
    local fake_mgr = {
        get_config = function() return cfg end,
        get_status = function()
            return {
                enabled = cfg.enabled,
                active_count = 0,
                style_label = glasses_config.get_style(cfg).label,
                color_label = glasses_config.get_color(cfg).label,
                lens_label = glasses_config.get_lens(cfg).label,
                last_status = cfg.enabled and i18n.t("glasses.status_ready_on") or i18n.t("glasses.status_off")
            }
        end,
        set_enabled = function(v) cfg.enabled = (v == true) end,
        set_style_index = function(v) cfg.style_index = v end,
        set_color_index = function(v) cfg.color_index = v end,
        set_lens_index = function(v) cfg.lens_index = v end,
        set_fit_param = function(k, v) cfg[k] = v end,
        reset_fit = function()
            glasses_config.reset_fit(cfg)
            reset_calls = reset_calls + 1
        end,
        sync_now = function() sync_calls = sync_calls + 1 end
    }

    local m = menu_model.create()
    m.register_page("dummy_first", {
        title = "First",
        items = { { label = "Item 1", kind = "action", on_select = function() end } }
    })
    m.register_tab({
        id = "first",
        label = "First",
        page_id = "dummy_first"
    })
    page_glasses.register(m, glasses_config, fake_mgr)
    m.open()
    _G.T.assert_eq(m.get_render_state(10).active_tab_id, "first", "initial active tab is first")
    _G.T.assert_eq(m.get_render_state(10).page_id, "dummy_first", "initial page is dummy_first")

    m.next_tab(1)
    local st = m.get_render_state(10)
    _G.T.assert_eq(st.active_tab_id, "glasses", "next_tab switched to glasses")
    _G.T.assert_eq(st.page_id, "glasses_general", "glasses default subtab is glasses_general")
    _G.T.assert_eq(#st.subtabs, 2, "glasses has 2 subtabs")
    _G.T.assert_eq(#st.quick_actions, 3, "glasses has 3 quick actions")
    _G.T.assert_eq(st.status_line, "Status: Off", "glasses status_line reflects Off in EN")

    -- Quick action 1 toggles glasses enabled
    _G.T.assert_true(m.activate_quick_action(1), "quick action 1 toggles glasses")
    _G.T.assert_true(cfg.enabled, "glasses enabled via quick action")
    _G.T.assert_eq(m.get_render_state(10).status_line, "Status: Ready (On)", "status_line reflects Ready (On) in EN")

    -- Quick action 2 runs sync_now
    _G.T.assert_true(m.activate_quick_action(2), "quick action 2 triggers sync_now")
    _G.T.assert_eq(sync_calls, 1, "sync_calls incremented")

    -- Range wrap-around on Gozluk Stili (index 1) and Cerceve Rengi (index 2)
    m.adjust_left() -- wraps 1 -> 4
    _G.T.assert_eq(cfg.style_index, 4, "wrap range adjust_left wraps 1 -> 4")
    m.adjust_right() -- wraps 4 -> 1
    _G.T.assert_eq(cfg.style_index, 1, "wrap range adjust_right wraps 4 -> 1")
    m.adjust_index(2, -1)
    _G.T.assert_eq(cfg.color_index, 6, "wrap adjust_index(-1) wraps 1 -> 6")

    -- Switch to Konum / Olcek sub-tab and verify sub-tab memory across tab switches
    _G.T.assert_true(m.select_subtab("glasses_fit"), "select_subtab switches to glasses_fit")
    local st_fit = m.get_render_state(10)
    _G.T.assert_eq(st_fit.page_id, "glasses_fit", "active page is glasses_fit")
    _G.T.assert_true(st_fit.rows[1].ratio ~= nil, "range row computes progress ratio")
    _G.T.assert_eq(st_fit.rows[1].ratio, 0.5, "default offset_forward=0.0 gives ratio=0.5")

    m.adjust_index(1, 1) -- Ileri / Geri +0.2
    _G.T.assert_eq(cfg.offset_forward, 0.2, "fit forward adjusted to 0.2")

    -- Switch to first tab and back -> remembers glasses_fit!
    m.next_tab(-1)
    _G.T.assert_eq(m.get_render_state(10).active_tab_id, "first", "next_tab(-1) returned to first")
    m.next_tab(1)
    _G.T.assert_eq(m.get_render_state(10).page_id, "glasses_fit", "glasses tab remembered glasses_fit subtab")

    -- Quick action 3 resets fit
    _G.T.assert_true(m.activate_quick_action(3), "quick action 3 resets fit")
    _G.T.assert_eq(reset_calls, 1, "reset_fit called")
    _G.T.assert_eq(cfg.offset_forward, 0.0, "fit forward reset to 0.0")
end

-- 8. Grouped heroines list in pages.models (static headers, indented short names, navigation & scroll)
do
    local catalog = require("model_catalog")
    local page_models = require("pages.models")

    local active_entry = nil
    local auto_lock = true
    local applied_calls = 0
    local fake_switcher = {
        get_status = function()
            return {
                active_id = active_entry and active_entry.id or nil,
                active_label = active_entry and catalog.get_item_label(active_entry) or i18n.t("switcher.original_label"),
                last_status = active_entry and i18n.t("switcher.applied", 1) or i18n.t("switcher.ready")
            }
        end,
        get_auto_lock = function() return auto_lock end,
        set_auto_lock = function(v) auto_lock = (v == true) end,
        select_and_apply = function(entry)
            active_entry = entry
            applied_calls = applied_calls + 1
        end,
        reapply_now = function() end,
        restore_original = function() active_entry = nil end
    }

    local m = menu_model.create()
    page_models.register(m, catalog, fake_switcher)
    m.open()

    local st_nodoka = m.get_render_state(10)
    _G.T.assert_eq(st_nodoka.page_id, "models_nodoka", "default subtab is models_nodoka")
    _G.T.assert_eq(#st_nodoka.rows, 17, "nodoka remains flat 17 items")
    _G.T.assert_eq(st_nodoka.rows[1].label, "Nodoka - Outfit 01 (Default)", "nodoka row 1 uses EN label")
    _G.T.assert_eq(st_nodoka.subtabs[2].label, "Characters (15)", "subtab 2 shows Characters (15) in EN")

    _G.T.assert_true(m.select_subtab("models_heroines"), "switch to models_heroines")
    local st = m.get_render_state(10)
    _G.T.assert_eq(#st.rows, 20, "heroines has 5 headers + 15 outfits = 20 rows")
    _G.T.assert_eq(st.cursor, 2, "initial cursor skips Maiko header at row 1")
    _G.T.assert_eq(st.window_start, 1, "initial window keeps Maiko header visible at row 1")

    local expected_headers = {
        { idx = 1, label = "-> Maiko" },
        { idx = 7, label = "-> Rem" },
        { idx = 11, label = "-> Yuna" },
        { idx = 17, label = "-> Mobuko" },
        { idx = 19, label = "-> Kaitou" }
    }
    for _, h in ipairs(expected_headers) do
        local r = st.rows[h.idx]
        _G.T.assert_eq(r.kind, "header", "row " .. tostring(h.idx) .. " is header")
        _G.T.assert_eq(r.disabled, true, "row " .. tostring(h.idx) .. " is disabled")
        _G.T.assert_eq(r.label, h.label, "row " .. tostring(h.idx) .. " label matches")
        _G.T.assert_eq(r.value_text, "", "row " .. tostring(h.idx) .. " has no right badge")
    end

    _G.T.assert_eq(st.rows[2].label, "  Outfit 01", "Maiko outfit 1 indented short label in EN")
    _G.T.assert_eq(st.rows[5].label, "  Outfit 03 (No Outer)", "Maiko outfit 4 indented short label in EN")
    _G.T.assert_eq(st.rows[20].label, "  Outfit 01", "Kaitou outfit indented short label in EN")

    -- Activate Maiko outfit 1 (row 2)
    _G.T.assert_true(m.activate_index(2), "activate_index(2) selects Maiko - Outfit 01")
    _G.T.assert_eq(applied_calls, 1, "select_and_apply called once")
    local st_active = m.get_render_state(10)
    _G.T.assert_eq(st_active.rows[2].value_text, "Active", "row 2 shows Active badge in EN")
    _G.T.assert_true(st_active.rows[2].is_active, "row 2 is_active true")
    _G.T.assert_match(st_active.status_line, "^Active: Maiko %- Outfit 01 |", "status_line keeps full character + outfit name in EN")

    -- Selecting/activating headers is ignored
    _G.T.assert_false(m.select_index(1), "select_index rejects header row 1")
    _G.T.assert_false(m.activate_index(1), "activate_index rejects header row 1")
    _G.T.assert_false(m.activate_index(7), "activate_index rejects header row 7")
    _G.T.assert_eq(applied_calls, 1, "header clicks did not trigger select_and_apply")

    -- Wrap up from row 2 -> lands on row 20 (Kaitou) with Kaitou header visible
    m.move_up()
    local st_wrap_up = m.get_render_state(10)
    _G.T.assert_eq(st_wrap_up.cursor, 20, "move_up from row 2 wraps to row 20")
    _G.T.assert_eq(st_wrap_up.window_end, 20, "window_end is 20 so row 19 -> Kaitou is visible")

    -- Wrap down from row 20 -> lands on row 2 and reveals Maiko header at row 1
    m.move_down()
    local st_wrap_dn = m.get_render_state(10)
    _G.T.assert_eq(st_wrap_dn.cursor, 2, "move_down from row 20 wraps to row 2")
    _G.T.assert_eq(st_wrap_dn.window_start, 1, "move_down wrap reveals Maiko header at row 1")

    -- Mouse wheel scroll_window(1, 10) from window_start=1 is NOT stuck by header logic
    m.scroll_window(1, 10)
    local st_wheel = m.get_render_state(10)
    _G.T.assert_eq(st_wheel.window_start, 2, "mouse wheel scroll_window(1) advances window_start to 2")
    _G.T.assert_eq(st_wheel.cursor, 2, "cursor remains on row 2 inside window 2..11")

    -- Keyboard move_down -> move_up back to row 2 reveals header row 1 again
    m.move_down()
    _G.T.assert_eq(m.get_render_state(10).cursor, 3, "move_down moves to row 3")
    m.move_up()
    local st_up_reveal = m.get_render_state(10)
    _G.T.assert_eq(st_up_reveal.cursor, 2, "move_up returns to row 2")
    _G.T.assert_eq(st_up_reveal.window_start, 1, "move_up to group start reveals preceding header row 1")
end

-- 9. Revamped Settings (11 rows with Language, key capture, theme range, outside-click toggle) & About (Winud, v0.5.0, EN<->TR live switch)
do
    local menu_config = require("menu_config")
    local keybind_manager = require("keybind_manager")
    local page_settings = require("pages.settings")
    local page_about = require("pages.about")

    i18n.set_language("en")
    local cfg = menu_config.defaults()
    local style_calls = 0
    local reset_calls = 0
    local nav_reasons = {}
    local m = menu_model.create()
    local kb = keybind_manager.create(cfg)

    m.footer_provider = function()
        if kb.is_capturing() then
            return "CAPTURE_FOOTER"
        end
        return cfg.toggle_key .. ": " .. i18n.t("common.off")
    end
    m.on_navigation = function(_, reason)
        table.insert(nav_reasons, reason)
        kb.cancel_capture(true)
    end

    page_settings.register(m, cfg, kb, function()
        style_calls = style_calls + 1
    end, nil, function()
        menu_config.reset(cfg)
        i18n.set_language(cfg.language)
        reset_calls = reset_calls + 1
    end)
    page_about.register(m, cfg)

    m.open()
    local st_set = m.get_render_state(10)
    _G.T.assert_eq(st_set.active_tab_id, "settings", "settings tab active")
    _G.T.assert_eq(st_set.page_title, "Settings", "settings title is English")
    _G.T.assert_eq(#st_set.rows, 11, "settings has 11 flat rows")
    _G.T.assert_true(st_set.has_scroll, "settings scrolls when 11 rows > 10 visible")
    _G.T.assert_eq(st_set.scroll_hint, "1-10 / 11", "scroll_hint shows 1-10 / 11")
    _G.T.assert_eq(st_set.rows[1].label, "Language", "row 1 is Language")
    _G.T.assert_eq(st_set.rows[1].value_text, "English (EN)", "row 1 defaults to English (EN)")
    _G.T.assert_eq(st_set.rows[2].label, "Menu Toggle Key", "row 2 is Menu Toggle Key")
    _G.T.assert_eq(st_set.rows[2].value_text, "F8", "row 2 defaults to F8")
    _G.T.assert_eq(st_set.rows[3].label, "Glasses Toggle Key", "row 3 is Glasses Toggle Key")
    _G.T.assert_eq(st_set.rows[3].value_text, "None", "row 3 defaults to None")
    _G.T.assert_eq(st_set.rows[4].label, "Theme Color", "row 4 is Theme Color")
    _G.T.assert_eq(st_set.rows[4].value_text, "Night Blue", "row 4 defaults to Night Blue")
    _G.T.assert_eq(st_set.rows[10].label, "Close on Outside Click", "row 10 is Close on Outside Click")
    _G.T.assert_eq(st_set.rows[10].value_text, "On", "row 10 defaults to On")
    _G.T.assert_eq(st_set.footer, "F8: Off", "footer_provider supplies dynamic footer")

    -- Switch language live from EN to TR via Row 1
    _G.T.assert_true(m.adjust_index(1, 1), "adjust_index(1, 1) switches EN -> TR")
    _G.T.assert_eq(cfg.language, "tr", "cfg.language is tr")
    _G.T.assert_eq(i18n.get_language(), "tr", "i18n active language is tr")
    local st_tr = m.get_render_state(10)
    _G.T.assert_eq(st_tr.page_title, "Ayarlar", "settings title updates to Ayarlar")
    _G.T.assert_eq(st_tr.rows[1].label, "Dil", "row 1 updates to Dil")
    _G.T.assert_eq(st_tr.rows[1].value_text, "Turkce (TR)", "row 1 shows Turkce (TR)")
    _G.T.assert_eq(st_tr.rows[3].value_text, "Yok", "row 3 updates to Yok")
    _G.T.assert_eq(st_tr.rows[4].value_text, "Gece Mavi", "row 4 updates to Gece Mavi")
    _G.T.assert_eq(st_tr.rows[10].value_text, "Acik", "row 10 updates to Acik")

    -- Activate row 2 -> enters capture mode with active badge & capture status line in TR
    _G.T.assert_true(m.activate_index(2), "activate row 2 starts toggle_key capture")
    local st_cap = m.get_render_state(10)
    _G.T.assert_eq(st_cap.rows[2].value_text, "Tusa basin...", "capturing row shows TR prompt")
    _G.T.assert_true(st_cap.rows[2].is_active, "capturing action row sets is_active=true")
    _G.T.assert_eq(st_cap.footer, "CAPTURE_FOOTER", "footer updates during capture")
    _G.T.assert_match(st_cap.status_line, "ESC: Iptal", "status_line shows TR capture hint")

    -- Assign F7 to toggle_key and F9 to glasses_key
    _G.T.assert_true(kb.handle_capture_key("F7"), "assign F7 to toggle_key")
    _G.T.assert_true(m.activate_index(3), "start glasses_key capture")
    _G.T.assert_true(kb.handle_capture_key("F9"), "assign F9 to glasses_key")

    -- Cycle Tema Rengi (row 4) and toggle Disa tiklayinca kapat (row 10)
    _G.T.assert_true(m.adjust_index(4, 1), "theme advances night_blue -> emerald")
    _G.T.assert_eq(cfg.theme_id, "emerald", "cfg.theme_id is emerald")
    _G.T.assert_eq(m.get_render_state(10).rows[4].value_text, "Zumrut", "row 4 shows Zumrut")
    _G.T.assert_true(m.activate_index(10), "toggle Disa tiklayinca kapat")
    _G.T.assert_false(cfg.close_on_outside_click, "close_on_outside_click becomes false")
    _G.T.assert_true(style_calls >= 3, "style callback fired")

    -- Switch to About tab in TR and verify dynamic values, then switch back to EN
    _G.T.assert_true(m.select_tab("about"), "switch to about tab")
    _G.T.assert_true(#nav_reasons >= 1 and nav_reasons[1] == "tab", "on_navigation fired on tab switch")
    local st_abt = m.get_render_state(10)
    _G.T.assert_eq(#st_abt.rows, 10, "about has 10 rows")
    _G.T.assert_false(st_abt.has_scroll, "about fits without scroll")
    _G.T.assert_eq(st_abt.rows[1].kind, "header", "about row 1 is header")
    _G.T.assert_eq(st_abt.rows[1].label, "-> Mod Bilgisi", "about header 1 in TR")
    _G.T.assert_eq(st_abt.rows[3].value_text, "v0.5.0", "about shows v0.5.0")
    _G.T.assert_eq(st_abt.rows[4].value_text, "Winud", "about shows creator Winud")
    _G.T.assert_eq(st_abt.rows[6].label, "-> Kisayollar ve Fare", "about header 2 in TR")
    _G.T.assert_eq(st_abt.rows[7].value_text, "F7", "about reflects updated Menu Ac/Kapa key F7")
    _G.T.assert_eq(st_abt.rows[8].value_text, "F9", "about reflects updated Gozluk Ac/Kapa key F9")

    -- Reset restores everything including default EN language
    m.select_tab("settings")
    _G.T.assert_true(m.activate_index(11), "activate Varsayilana Sifirla")
    _G.T.assert_eq(reset_calls, 1, "on_reset called")
    _G.T.assert_eq(cfg.language, "en", "language reset to en")
    _G.T.assert_eq(i18n.get_language(), "en", "i18n active language reset to en")
    _G.T.assert_eq(cfg.toggle_key, "F8", "toggle_key reset to F8")
    _G.T.assert_eq(cfg.glasses_key, "", "glasses_key reset to empty")
    _G.T.assert_eq(cfg.theme_id, "night_blue", "theme_id reset to night_blue")
    _G.T.assert_true(cfg.close_on_outside_click, "close_on_outside_click reset to true")
    _G.T.assert_eq(m.get_render_state(10).page_title, "Settings", "settings title restored to English")
    i18n.set_language("en")
end
