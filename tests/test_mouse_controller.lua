--- Unit tests for menu_theme.lua and pure-Slate mouse_controller.lua

local menu_theme = require("menu_theme")
local menu_model = require("menu_model")
local mouse_controller = require("mouse_controller")

-- 1. Test menu_theme metrics, palette, and layout helpers
do
    local bg = menu_theme.panel_bg(0.75)
    _G.T.assert_eq(bg.A, 0.75, "panel_bg preserves valid opacity")
    _G.T.assert_eq(menu_theme.panel_bg(0.0).A, 0.1, "panel_bg clamps min opacity to 0.1")
    _G.T.assert_eq(menu_theme.panel_bg(2.0).A, 1.0, "panel_bg clamps max opacity to 1.0")

    _G.T.assert_eq(menu_theme.compute_panel_width(20), 620, "default width at font 20 is 620")
    _G.T.assert_eq(menu_theme.compute_panel_width(10), 540, "width clamps to min 540")
    _G.T.assert_eq(menu_theme.compute_panel_width(40), 820, "width clamps to max 820")

    _G.T.assert_eq(menu_theme.METRICS.range_btn_w, 38, "fixed range button width is 38")
    _G.T.assert_eq(menu_theme.METRICS.range_val_w, 136, "fixed range value box width is 136")
    _G.T.assert_eq(menu_theme.METRICS.tab_h, 36, "tab height is 36")

    local fs = menu_theme.compute_font_sizes(20)
    _G.T.assert_eq(fs.title, 22, "title font size = base + 2")
    _G.T.assert_eq(fs.tab, 17, "tab font size = base - 3")
    _G.T.assert_eq(fs.row, 18, "row font size = base - 2")
    _G.T.assert_eq(fs.footer, 14, "footer font size = base - 6")

    local fs_small = menu_theme.compute_font_sizes(12)
    _G.T.assert_eq(fs_small.subtitle, 11, "subtitle clamps to min 11")
    _G.T.assert_eq(fs_small.badge, 12, "badge clamps to min 12")
end

-- 2. Test resolve_hit priority ordering (close > tab > subtab > quick_action > scroll > minus/plus > row > header > panel)
do
    _G.T.assert_eq(mouse_controller.resolve_hit(nil), nil, "nil probes returns nil")
    _G.T.assert_eq(mouse_controller.resolve_hit({}), nil, "empty probes returns nil")

    local h_close = mouse_controller.resolve_hit({
        btn_close = true,
        tabs = { { slot_index = 1, id = "models", hovered = true } },
        header = true,
        panel = true
    })
    _G.T.assert_eq(h_close.kind, "close", "btn_close has highest priority")

    local h_tab = mouse_controller.resolve_hit({
        tabs = {
            { slot_index = 1, id = "models", hovered = false },
            { slot_index = 2, id = "glasses", hovered = true }
        },
        header = true,
        panel = true
    })
    _G.T.assert_eq(h_tab.kind, "tab", "tab resolved")
    _G.T.assert_eq(h_tab.tab_id, "glasses", "tab_id preserved")
    _G.T.assert_eq(h_tab.slot_index, 2, "tab slot_index preserved")

    local h_subtab = mouse_controller.resolve_hit({
        subtabs = { { slot_index = 2, id = "glasses_fit", hovered = true } },
        panel = true
    })
    _G.T.assert_eq(h_subtab.kind, "subtab", "subtab resolved")
    _G.T.assert_eq(h_subtab.page_id, "glasses_fit", "subtab page_id preserved")

    local h_qa = mouse_controller.resolve_hit({
        quick_actions = { { slot_index = 1, action_index = 1, disabled = false, hovered = true } },
        panel = true
    })
    _G.T.assert_eq(h_qa.kind, "quick_action", "quick_action resolved")
    _G.T.assert_eq(h_qa.action_index, 1, "quick_action action_index preserved")

    local h_scroll = mouse_controller.resolve_hit({
        btn_scroll_up = true,
        panel = true
    })
    _G.T.assert_eq(h_scroll.kind, "scroll_up", "scroll_up resolved")

    local h_minus = mouse_controller.resolve_hit({
        rows = {
            { slot_index = 1, item_index = 3, kind = "range", disabled = false, btn_minus = true, row_card = true }
        },
        panel = true
    })
    _G.T.assert_eq(h_minus.kind, "range_minus", "range_minus takes priority over row_card")
    _G.T.assert_eq(h_minus.item_index, 3, "range_minus carries item_index")

    local h_plus = mouse_controller.resolve_hit({
        rows = {
            { slot_index = 2, item_index = 4, kind = "range", disabled = false, btn_plus = true, row_card = true }
        },
        panel = true
    })
    _G.T.assert_eq(h_plus.kind, "range_plus", "range_plus takes priority over row_card")
    _G.T.assert_eq(h_plus.slot_index, 2, "range_plus carries slot_index")

    local h_row = mouse_controller.resolve_hit({
        rows = {
            { slot_index = 1, item_index = 2, kind = "action", disabled = false, row_card = true }
        },
        panel = true
    })
    _G.T.assert_eq(h_row.kind, "row", "row card hit resolved")

    local h_hdr = mouse_controller.resolve_hit({ header = true, panel = true })
    _G.T.assert_eq(h_hdr.kind, "header", "header hit resolved before panel")

    local h_pnl = mouse_controller.resolve_hit({ panel = true })
    _G.T.assert_eq(h_pnl.kind, "panel", "panel fallback hit resolved")
end

-- 3. Test dispatch_left_click (outside_close, tabs, subtabs, quick_action, safe range row_select) and dispatch_right_click
do
    local m = menu_model.create()
    local slider = 20
    local flag = false
    local ran = false
    local quick_ran = false

    m.register_page("p1", {
        title = "P1",
        items = {
            { label = "Info", kind = "info", disabled = true },
            { label = "Sub", kind = "page", target = "nested" },
            { label = "Run", kind = "action", on_select = function() ran = true end }
        }
    })
    m.register_page("p1_alt", {
        title = "P1 Alt",
        items = {
            { label = "Size", kind = "range", min = 10, max = 30, step = 5,
              get = function() return slider end, set = function(v) slider = v end },
            { label = "Flag", kind = "toggle",
              get = function() return flag end, set = function(v) flag = v end }
        }
    })
    m.register_page("nested", {
        title = "Nested",
        items = { { label = "Back", kind = "action", on_select = function(mm) mm.back() end } }
    })
    m.register_tab({
        id = "tab1",
        label = "Tab1",
        page_id = "p1",
        subtabs = {
            { id = "p1", label = "Main" },
            { id = "p1_alt", label = "Alt" }
        },
        quick_actions = {
            { label = "Quick", kind = "action", on_select = function() quick_ran = true end }
        }
    })
    m.register_tab({
        id = "tab2",
        label = "Tab2",
        page_id = "p1_alt"
    })

    m.open()
    _G.T.assert_eq(mouse_controller.dispatch_left_click({ kind = "header" }, m, 10), "start_drag", "header click starts drag")
    _G.T.assert_eq(mouse_controller.dispatch_left_click({ kind = "panel" }, m, 10), "panel", "panel click stays open")
    _G.T.assert_true(m.is_open, "menu remains open on panel click")

    _G.T.assert_eq(mouse_controller.dispatch_left_click({ kind = "row", item_index = 1, disabled = true }, m, 10), nil, "disabled row click ignored")
    _G.T.assert_eq(mouse_controller.dispatch_left_click({ kind = "row", item_index = 3, disabled = false, row_kind = "action" }, m, 10), "row", "action row click runs")
    _G.T.assert_true(ran, "action callback invoked")

    _G.T.assert_eq(mouse_controller.dispatch_left_click({ kind = "quick_action", action_index = 1, disabled = false }, m, 10), "quick_action", "quick_action click runs")
    _G.T.assert_true(quick_ran, "quick_action callback invoked")

    _G.T.assert_eq(mouse_controller.dispatch_left_click({ kind = "subtab", page_id = "p1_alt" }, m, 10), "subtab", "subtab click switches page")
    _G.T.assert_eq(m.get_render_state(10).page_id, "p1_alt", "now on p1_alt")

    -- Clicking body of a range row selects it safely WITHOUT altering slider value
    _G.T.assert_eq(mouse_controller.dispatch_left_click({ kind = "row", item_index = 1, disabled = false, row_kind = "range" }, m, 10), "row_select", "range row body click only selects")
    _G.T.assert_eq(slider, 20, "range value unchanged after clicking row body")

    _G.T.assert_eq(mouse_controller.dispatch_left_click({ kind = "range_plus", item_index = 1 }, m, 10), "range_plus", "range_plus increments")
    _G.T.assert_eq(slider, 25, "slider became 25")
    _G.T.assert_eq(mouse_controller.dispatch_left_click({ kind = "range_minus", item_index = 1 }, m, 10), "range_minus", "range_minus decrements")
    _G.T.assert_eq(slider, 20, "slider back to 20")

    _G.T.assert_eq(mouse_controller.dispatch_left_click({ kind = "row", item_index = 2, disabled = false, row_kind = "toggle" }, m, 10), "row", "toggle row click flips flag")
    _G.T.assert_true(flag, "flag flipped to true")

    _G.T.assert_eq(mouse_controller.dispatch_left_click({ kind = "tab", tab_id = "tab2" }, m, 10), "tab", "tab click switches top tab")
    _G.T.assert_eq(m.active_tab_id, "tab2", "active_tab_id is tab2")

    -- Right click at root tabbed view does NOT close menu
    _G.T.assert_eq(mouse_controller.dispatch_right_click({ kind = "panel" }, m), nil, "right click at root does nothing")
    _G.T.assert_true(m.is_open, "menu stays open on root right click")

    -- Right click inside nested sub-page pops back
    m.select_tab("tab1")
    m.select_subtab("p1")
    m.push_page("nested")
    _G.T.assert_eq(mouse_controller.dispatch_right_click({ kind = "panel" }, m), "back", "right click on nested stack pops back")
    _G.T.assert_eq(m.get_render_state(10).page_id, "p1", "returned to p1")

    -- Left click outside panel closes menu
    _G.T.assert_eq(mouse_controller.dispatch_left_click(nil, m, 10), "outside_close", "outside left click closes menu")
    _G.T.assert_false(m.is_open, "menu closed on outside left click")

    -- Close button closes menu
    m.open()
    _G.T.assert_eq(mouse_controller.dispatch_left_click({ kind = "close" }, m, 10), "close", "close button closes menu")
    _G.T.assert_false(m.is_open, "menu is closed")

    local cx, cy = mouse_controller.clamp_panel_pos(-40, 1200, 1600, 900)
    _G.T.assert_eq(cx, 0, "clamp_panel_pos clamps negative X to 0")
    _G.T.assert_eq(cy, 900, "clamp_panel_pos clamps excessive Y to max_y")

    -- Test point_in_rect and compute_layout_rects_from_metrics against verified ScreenShot00040 bounds
    local r = { x = 100, y = 200, w = 80, h = 30 }
    _G.T.assert_true(mouse_controller.point_in_rect(140, 215, r), "point inside rect")
    _G.T.assert_true(mouse_controller.point_in_rect(100, 200, r), "point on top-left edge")
    _G.T.assert_true(mouse_controller.point_in_rect(180, 230, r), "point on bottom-right edge")
    _G.T.assert_false(mouse_controller.point_in_rect(99, 215, r), "point left of rect")
    _G.T.assert_false(mouse_controller.point_in_rect(140, 231, r), "point below rect")
    _G.T.assert_false(mouse_controller.point_in_rect(140, 215, { x = 0, y = 0, w = 0, h = 30 }), "zero-width rect returns false")
    _G.T.assert_false(mouse_controller.point_in_rect(140, 215, nil), "nil rect returns false")

    local rects = mouse_controller.compute_layout_rects_from_metrics({
        px0 = 40,
        py0 = 40,
        pw = 620,
        oh = 522,
        hh = 74,
        th = 40,
        sth = 40,
        qh = 40,
        sh = 33,
        sch = 38,
        tab_count = 4,
        subtab_count = 2,
        quick_count = 3,
        has_scroll = true,
        rows = {
            { slot_index = 1, kind = "range", rh = 44 },
            { slot_index = 2, kind = "action", rh = 38 }
        }
    })
    _G.T.assert_eq(rects.panel.w, 620, "panel width uses fixed 620")
    _G.T.assert_eq(rects.btn_close.x, 610, "btn_close left edge = 610")
    _G.T.assert_eq(rects.btn_close.x + rects.btn_close.w, 646, "btn_close right edge = 646")
    _G.T.assert_eq(rects.subtabs[2].x, 353, "subtab 2 left edge = 353")
    _G.T.assert_eq(rects.subtabs[2].x + rects.subtabs[2].w, 645, "subtab 2 right edge = 645")
    _G.T.assert_eq(rects.quick_actions[1].x, 55, "quick action 1 left edge = 55")
    _G.T.assert_true(rects.btn_scroll_up.x < rects.btn_scroll_down.x, "scroll_up is left of scroll_down")
    _G.T.assert_eq(rects.rows[1].btn_plus.x, 600, "range btn_plus left edge = 600")
    _G.T.assert_eq(rects.rows[1].btn_plus.x + rects.rows[1].btn_plus.w, 638, "range btn_plus right edge = 638")
    _G.T.assert_eq(rects.rows[1].btn_minus.x, 418, "range btn_minus left edge = 418")
    _G.T.assert_eq(rects.rows[1].btn_minus.x + rects.rows[1].btn_minus.w, 456, "range btn_minus right edge = 456")
    _G.T.assert_true(mouse_controller.point_in_rect(437, 340, rects.rows[1].btn_minus), "btn_minus center inside rect")
    _G.T.assert_false(mouse_controller.point_in_rect(470, 340, rects.rows[1].btn_minus), "value pill is outside btn_minus")
    _G.T.assert_true(mouse_controller.point_in_rect(470, 340, rects.rows[1].row_card), "value pill hits row_card -> safe select")
end

-- 4. Test poll_tick IsHovered() probing, click coalescing, and outside-click closing
do
    local ue_util = require("ue_util")
    local m = menu_model.create()
    m.register_page("p1", { title = "P1", items = { { label = "A", kind = "action", on_select = function() end } } })
    m.register_page("p2", { title = "P2", items = { { label = "B", kind = "action", on_select = function() end } } })
    m.register_tab({ id = "t1", label = "T1", page_id = "p1" })
    m.register_tab({ id = "t2", label = "T2", page_id = "p2" })

    local saved_fn = _G.FName
    local saved_find = _G.StaticFindObject
    local saved_fall = _G.FindAllOf
    local lmb_just_pressed = false
    local rmb_just_pressed = true
    local lmb_down = false
    local rmb_down = true
    local hover_calls = 0
    local tab2_hovered = false
    local panel_hovered = true

    _G.FName = function(s) return s end
    _G.StaticFindObject = function() return nil end
    local mock_pc = {
        IsValid = function() return true end,
        IsLocalController = function() return true end,
        IsInputKeyDown = function(_, key)
            if key and key.KeyName == "RightMouseButton" then return rmb_down end
            if key and key.KeyName == "LeftMouseButton" then return lmb_down end
            return false
        end,
        WasInputKeyJustPressed = function(_, key)
            if key and key.KeyName == "RightMouseButton" then return rmb_just_pressed end
            if key and key.KeyName == "LeftMouseButton" then return lmb_just_pressed end
            return false
        end
    }
    _G.FindAllOf = function(cls)
        if cls == "PlayerController" then return { mock_pc } end
        return {}
    end
    ue_util.invalidate_cache()

    local mock_view = {
        widget = { IsValid = function() return true end },
        hit_targets = {
            panel = { IsValid = function() return true end, IsHovered = function() return panel_hovered end },
            tab_count = 2,
            tabs = {
                { id = "t1", card = { IsValid = function() return true end, IsHovered = function() return false end } },
                { id = "t2", card = { IsValid = function() return true end, IsHovered = function() return tab2_hovered end } }
            },
            subtab_count = 0,
            quick_count = 0,
            rows = {}
        },
        get_panel_pos = function() return 40, 40 end,
        set_panel_pos = function() end,
        set_hover_target = function() hover_calls = hover_calls + 1 end
    }

    local ctrl = mouse_controller.create(m, mock_view, { mouse_enabled = true }, 10)
    m.open()
    m.push_page("p2") -- nested depth 2

    -- Coalesced ext_rmb_clicked + WasInputKeyJustPressed pops once
    ctrl.poll_tick(false, true)
    _G.T.assert_eq(m.get_render_state(10).page_id, "p1", "coalesced right click pops exactly one page")
    _G.T.assert_true(hover_calls >= 1, "hover state updated/cleared during poll_tick")

    -- Next tick at root with RMB held -> does not repeat or close
    rmb_just_pressed = false
    ctrl.poll_tick(false, false)
    _G.T.assert_true(m.is_open, "root menu remains open on held RMB")

    -- Hovering tab2 + left click switches tab
    tab2_hovered = true
    lmb_just_pressed = true
    lmb_down = true
    ctrl.poll_tick(true, false)
    _G.T.assert_eq(m.active_tab_id, "t2", "poll_tick left click on hovered tab2 switched to t2")

    -- Outside click (no widgets hovered) after grace/debounce closes menu
    tab2_hovered = false
    panel_hovered = false
    ctrl.last_left_time = -1
    ctrl.opened_at = -1
    ctrl.poll_tick(true, false)
    _G.T.assert_false(m.is_open, "poll_tick left click outside panel closed menu")

    ue_util.invalidate_cache()
    _G.FName = saved_fn
    _G.StaticFindObject = saved_find
    _G.FindAllOf = saved_fall
end

-- 6. Test header theme colors and disabled header row click protection
do
    _G.T.assert_true(type(menu_theme.COLORS.row_header) == "table", "row_header color defined")
    _G.T.assert_true(type(menu_theme.COLORS.bar_header) == "table", "bar_header color defined")
    _G.T.assert_true(type(menu_theme.COLORS.text_header) == "table", "text_header color defined")

    local m = menu_model.create()
    local ran = false
    m.register_page("p_hdr", {
        title = "HeaderTest",
        items = {
            { label = "-> Maiko", kind = "header", disabled = true },
            { label = "  Kiyafet 01", kind = "action", on_select = function() ran = true end }
        }
    })
    m.open()

    local hit_hdr = mouse_controller.resolve_hit({
        rows = {
            { slot_index = 1, item_index = 1, kind = "header", disabled = true, row_card = true }
        },
        panel = true
    })
    _G.T.assert_eq(hit_hdr.kind, "row", "disabled header resolves as row hit")
    _G.T.assert_eq(hit_hdr.disabled, true, "disabled header hit preserves disabled=true")

    local act = mouse_controller.dispatch_left_click(hit_hdr, m, 10)
    _G.T.assert_eq(act, nil, "clicking disabled header returns nil")
    _G.T.assert_false(ran, "clicking disabled header does not trigger action")
    _G.T.assert_true(m.is_open, "clicking disabled header keeps menu open")
end

-- 7. Test 5 color themes and allow_outside_close guard
do
    _G.T.assert_eq(#menu_theme.THEMES, 5, "5 themes defined")
    local expected_ids = { "night_blue", "emerald", "purple", "crimson", "gold" }
    for idx, id in ipairs(expected_ids) do
        local applied = menu_theme.apply_theme(id)
        _G.T.assert_eq(applied.id, id, "apply_theme sets " .. id)
        _G.T.assert_eq(menu_theme.get_theme_index(id), idx, "get_theme_index matches " .. id)
        _G.T.assert_true(type(menu_theme.COLORS.outer_frame) == "table", "outer_frame populated for " .. id)
        _G.T.assert_true(type(menu_theme.COLORS.header_bg) == "table", "header_bg populated for " .. id)
        local pbg = menu_theme.panel_bg(0.85)
        _G.T.assert_eq(pbg.A, 0.85, "panel_bg keeps opacity for " .. id)
    end
    menu_theme.apply_theme("night_blue")

    local m2 = menu_model.create()
    m2.register_page("p_out", {
        title = "OutsideTest",
        items = { { label = "Item", kind = "action", on_select = function() end } }
    })
    m2.open()
    _G.T.assert_eq(mouse_controller.dispatch_left_click(nil, m2, 10, false), nil, "allow_outside_close=false ignores outside click")
    _G.T.assert_true(m2.is_open, "menu stays open when allow_outside_close=false")
    _G.T.assert_eq(mouse_controller.dispatch_left_click(nil, m2, 10, true), "outside_close", "allow_outside_close=true closes menu")
    _G.T.assert_false(m2.is_open, "menu closed when allow_outside_close=true")
end
