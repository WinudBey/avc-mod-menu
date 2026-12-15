--- Runtime UMG tabbed card-based widget renderer for AVCModMenu.
--- Uses umg_factory and menu_theme to render top tabs, sub-tabs, quick actions,
--- status bar, scroll controls, and fixed-width pooled rows with pure Border/Box/TextBlock widgets.

local logger = require("logger")
local ue_util = require("ue_util")
local theme = require("menu_theme")
local menu_config = require("menu_config")
local i18n = require("i18n")
local uf = require("umg_factory")

local M = {}

local MAX_TOP_TABS = 4
local MAX_SUB_TABS = 3
local MAX_QUICK_ACTIONS = 3
local MAX_ROW_POOL = theme.MAX_VISIBLE_ROWS

--- Create a UMG widget view controller.
---@param initial_cfg table|nil { font_size, pos_x, pos_y, opacity }
---@return table View instance
function M.create(initial_cfg)
    local view = {
        widget = nil,
        panel_size_box = nil,
        border_slot = nil,
        outer_frame = nil,
        card_bg = nil,
        header_bar = nil,
        hdr_line = nil,
        subtitle_tb = nil,
        title_tb = nil,
        btn_close = nil,
        btn_close_tb = nil,
        tab_bar = nil,
        top_tabs = {},
        subtab_bar = nil,
        sub_tabs = {},
        quick_bar = nil,
        quick_btns = {},
        status_bar = nil,
        status_tb = nil,
        scroll_bar = nil,
        scroll_hint_tb = nil,
        btn_scroll_up = nil,
        btn_scroll_up_tb = nil,
        btn_scroll_down = nil,
        btn_scroll_down_tb = nil,
        row_widgets = {},
        ftr_line = nil,
        footer_bar = nil,
        footer_tb = nil,
        hover_target = nil,
        hit_targets = nil,
        cached_wbl = nil,
        build_gen = 0,
        warn_flags = { font_warned = false, slot_warned = false },
        cfg = initial_cfg or menu_config.defaults()
    }
    theme.apply_theme(view.cfg.theme_id)

    --- Drop cached UObject references (e.g. after map travel).
    function view.invalidate()
        view.widget = nil
        view.panel_size_box = nil
        view.border_slot = nil
        view.outer_frame = nil
        view.card_bg = nil
        view.header_bar = nil
        view.hdr_line = nil
        view.subtitle_tb = nil
        view.title_tb = nil
        view.btn_close = nil
        view.btn_close_tb = nil
        view.tab_bar = nil
        view.top_tabs = {}
        view.subtab_bar = nil
        view.sub_tabs = {}
        view.quick_bar = nil
        view.quick_btns = {}
        view.status_bar = nil
        view.status_tb = nil
        view.scroll_bar = nil
        view.scroll_hint_tb = nil
        view.btn_scroll_up = nil
        view.btn_scroll_up_tb = nil
        view.btn_scroll_down = nil
        view.btn_scroll_down_tb = nil
        view.row_widgets = {}
        view.ftr_line = nil
        view.footer_bar = nil
        view.footer_tb = nil
        view.hover_target = nil
        view.hit_targets = nil
        view.cached_wbl = nil
    end

    --- Refresh chrome, tab, sub-tab, quick-action, and scroll button hover colors.
    local function apply_chrome_visuals()
        local ht = view.hit_targets
        if not ht then
            return
        end
        local hv = view.hover_target
        local hv_kind = hv and hv.kind or ""

        if ue_util.is_valid(view.header_bar) then
            uf.set_border_color(view.header_bar,
                (hv_kind == "header") and theme.COLORS.header_drag_hover or theme.COLORS.header_bg)
        end
        if ue_util.is_valid(view.btn_close) then
            uf.set_border_color(view.btn_close,
                (hv_kind == "close") and theme.COLORS.btn_close_hover or theme.COLORS.btn_close_normal)
        end

        for i = 1, ht.tab_count do
            local tw = view.top_tabs[i]
            local tm = ht.tabs[i]
            if tw and tm then
                local is_hv = (hv_kind == "tab" and hv.slot_index == i)
                local bg = tm.active and theme.COLORS.tab_active or (is_hv and theme.COLORS.tab_hover or theme.COLORS.tab_idle)
                local ul = tm.active and theme.COLORS.tab_underline_active or theme.COLORS.tab_underline_idle
                local tc = (tm.active or is_hv) and theme.COLORS.text_tab_active or theme.COLORS.text_tab_idle
                uf.set_border_color(tw.card, bg)
                uf.set_border_color(tw.underline, ul)
                uf.set_text_color(tw.label_tb, tc)
            end
        end

        for i = 1, ht.subtab_count do
            local sw = view.sub_tabs[i]
            local sm = ht.subtabs[i]
            if sw and sm then
                local is_hv = (hv_kind == "subtab" and hv.slot_index == i)
                local bg = sm.active and theme.COLORS.subtab_active or (is_hv and theme.COLORS.subtab_hover or theme.COLORS.subtab_idle)
                local tc = (sm.active or is_hv) and theme.COLORS.text_title or theme.COLORS.text_tab_idle
                uf.set_border_color(sw.card, bg)
                uf.set_text_color(sw.label_tb, tc)
            end
        end

        for i = 1, ht.quick_count do
            local qw = view.quick_btns[i]
            local qm = ht.quick_actions[i]
            if qw and qm then
                local is_hv = (hv_kind == "quick_action" and hv.slot_index == i)
                local bg, tc
                if qm.disabled then
                    bg = theme.COLORS.btn_disabled
                    tc = theme.COLORS.text_disabled
                elseif qm.is_active then
                    bg = is_hv and theme.COLORS.quick_btn_active_hover or theme.COLORS.quick_btn_active
                    tc = theme.COLORS.text_pill_on
                else
                    bg = is_hv and theme.COLORS.quick_btn_hover or theme.COLORS.quick_btn_idle
                    tc = is_hv and theme.COLORS.text_title or theme.COLORS.text_normal
                end
                uf.set_border_color(qw.card, bg)
                uf.set_text_color(qw.label_tb, tc)
            end
        end

        if ht.has_scroll then
            if ue_util.is_valid(view.btn_scroll_up) then
                if not ht.can_scroll_up then
                    uf.set_border_color(view.btn_scroll_up, theme.COLORS.btn_disabled)
                    uf.set_text_color(view.btn_scroll_up_tb, theme.COLORS.text_disabled)
                elseif hv_kind == "scroll_up" then
                    uf.set_border_color(view.btn_scroll_up, theme.COLORS.btn_hover)
                    uf.set_text_color(view.btn_scroll_up_tb, theme.COLORS.text_title)
                else
                    uf.set_border_color(view.btn_scroll_up, theme.COLORS.btn_normal)
                    uf.set_text_color(view.btn_scroll_up_tb, theme.COLORS.text_normal)
                end
            end
            if ue_util.is_valid(view.btn_scroll_down) then
                if not ht.can_scroll_down then
                    uf.set_border_color(view.btn_scroll_down, theme.COLORS.btn_disabled)
                    uf.set_text_color(view.btn_scroll_down_tb, theme.COLORS.text_disabled)
                elseif hv_kind == "scroll_down" then
                    uf.set_border_color(view.btn_scroll_down, theme.COLORS.btn_hover)
                    uf.set_text_color(view.btn_scroll_down_tb, theme.COLORS.text_title)
                else
                    uf.set_border_color(view.btn_scroll_down, theme.COLORS.btn_normal)
                    uf.set_text_color(view.btn_scroll_down_tb, theme.COLORS.text_normal)
                end
            end
        end
    end

    --- Refresh card, accent bar, label, and control colors for one row slot.
    ---@param slot_idx number 1-based slot index
    local function apply_row_visual(slot_idx)
        local rw = view.row_widgets[slot_idx]
        local meta = view.hit_targets and view.hit_targets.rows[slot_idx]
        if not (rw and meta and meta.visible) then
            return
        end
        local hv = view.hover_target
        local is_hovered = (hv ~= nil and hv.slot_index == slot_idx)
        local is_minus_hover = (is_hovered and hv.kind == "range_minus")
        local is_plus_hover = (is_hovered and hv.kind == "range_plus")
        local is_row_hover = (is_hovered and (hv.kind == "row" or is_minus_hover or is_plus_hover))

        local card_bg = (slot_idx % 2 == 1) and theme.COLORS.row_odd or theme.COLORS.row_even
        local bar_col = theme.COLORS.bar_idle
        local lbl_col = theme.COLORS.text_normal

        if meta.kind == "header" then
            card_bg = theme.COLORS.row_header
            bar_col = theme.COLORS.bar_header
            lbl_col = theme.COLORS.text_header
        elseif meta.disabled then
            card_bg = theme.COLORS.row_info
            bar_col = theme.COLORS.bar_info
            lbl_col = (meta.kind == "info" and meta.has_value) and theme.COLORS.text_normal or theme.COLORS.text_disabled
        elseif meta.selected then
            card_bg = theme.COLORS.row_selected
            bar_col = theme.COLORS.bar_selected
            lbl_col = theme.COLORS.text_selected
        elseif is_row_hover then
            card_bg = theme.COLORS.row_hover
            bar_col = theme.COLORS.bar_hover
            lbl_col = theme.COLORS.text_title
        end

        uf.set_border_color(rw.row_card, card_bg)
        uf.set_border_color(rw.accent_bar, bar_col)
        uf.set_text_color(rw.label_tb, lbl_col)

        if meta.kind == "range" then
            uf.set_border_color(rw.btn_minus, is_minus_hover and theme.COLORS.btn_hover or theme.COLORS.btn_normal)
            uf.set_border_color(rw.btn_plus, is_plus_hover and theme.COLORS.btn_hover or theme.COLORS.btn_normal)
        end
    end

    --- Update current hover target and refresh affected chrome and row highlights immediately.
    ---@param target table|nil Hit descriptor returned by mouse_controller.resolve_hit
    function view.set_hover_target(target)
        view.hover_target = target
        if not ue_util.is_valid(view.widget) or not view.hit_targets then
            return
        end
        apply_chrome_visuals()
        for i = 1, MAX_ROW_POOL do
            apply_row_visual(i)
        end
    end

    --- Move the menu panel to a new viewport position and sync cfg.
    ---@param x number
    ---@param y number
    function view.set_panel_pos(x, y)
        view.cfg.pos_x = x
        view.cfg.pos_y = y
        if ue_util.is_valid(view.border_slot) then
            pcall(function()
                view.border_slot:SetPosition({ X = x, Y = y })
            end)
        end
    end

    --- Get current configured menu position.
    ---@return number, number
    function view.get_panel_pos()
        return tonumber(view.cfg.pos_x) or 40.0, tonumber(view.cfg.pos_y) or 40.0
    end

    --- Apply current visual style settings (font size, position, width, background opacity).
    ---@param cfg table|nil
    function view.apply_style(cfg)
        cfg = cfg or view.cfg
        view.cfg = cfg
        theme.apply_theme(cfg.theme_id)
        if not ue_util.is_valid(view.widget) then
            return
        end
        uf.apply_theme_to_view(view, cfg.opacity)
        if ue_util.is_valid(view.border_slot) then
            ue_util.safe_call("Slot:SetPosition", function()
                view.border_slot:SetPosition({ X = cfg.pos_x, Y = cfg.pos_y })
            end)
        end
        if ue_util.is_valid(view.panel_size_box) then
            ue_util.safe_call("SizeBox:SetWidthOverride", function()
                view.panel_size_box:SetWidthOverride(theme.compute_panel_width(cfg.font_size))
            end)
        end
        local fs = theme.compute_font_sizes(cfg.font_size)
        uf.apply_tb_font(view.title_tb, fs.title, view.warn_flags)
        uf.apply_tb_font(view.subtitle_tb, fs.subtitle, view.warn_flags)
        uf.apply_tb_font(view.btn_close_tb, fs.button, view.warn_flags)
        for _, tw in ipairs(view.top_tabs) do
            uf.apply_tb_font(tw.label_tb, fs.tab, view.warn_flags)
        end
        for _, sw in ipairs(view.sub_tabs) do
            uf.apply_tb_font(sw.label_tb, fs.subtab, view.warn_flags)
        end
        for _, qw in ipairs(view.quick_btns) do
            uf.apply_tb_font(qw.label_tb, fs.quick, view.warn_flags)
        end
        uf.apply_tb_font(view.status_tb, fs.subtitle, view.warn_flags)
        uf.apply_tb_font(view.scroll_hint_tb, fs.subtitle, view.warn_flags)
        uf.apply_tb_font(view.btn_scroll_up_tb, fs.button, view.warn_flags)
        uf.apply_tb_font(view.btn_scroll_down_tb, fs.button, view.warn_flags)
        for _, rw in ipairs(view.row_widgets) do
            uf.apply_tb_font(rw.label_tb, fs.row, view.warn_flags)
            uf.apply_tb_font(rw.value_tb, fs.badge, view.warn_flags)
            uf.apply_tb_font(rw.range_val_tb, fs.badge, view.warn_flags)
            uf.apply_tb_font(rw.btn_minus_tb, fs.button, view.warn_flags)
            uf.apply_tb_font(rw.btn_plus_tb, fs.button, view.warn_flags)
        end
        uf.apply_tb_font(view.footer_tb, fs.footer, view.warn_flags)
        apply_chrome_visuals()
        for i = 1, MAX_ROW_POOL do
            apply_row_visual(i)
        end
    end

    --- Create or retrieve root UUserWidget and ensure WidgetTree exists.
    ---@param pfx string Generation prefix for fallback object names
    ---@return userdata|nil
    local function acquire_root_widget(pfx)
        local pc = ue_util.find_player_controller()
        local uw_class = uf.find_class("/Script/UMG.UserWidget")
        if not ue_util.is_valid(uw_class) then
            logger.error("ensure_widget: /Script/UMG.UserWidget not found")
            return nil
        end
        local w = nil
        if ue_util.is_valid(pc) then
            if not ue_util.is_valid(view.cached_wbl) then
                local ok_wbl, wbl = ue_util.safe_call("FindWBL", function()
                    return StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
                end)
                if ok_wbl and ue_util.is_valid(wbl) then
                    view.cached_wbl = wbl
                end
            end
            if ue_util.is_valid(view.cached_wbl) then
                local ok_create, created = ue_util.safe_call("WBL:Create", function()
                    return view.cached_wbl:Create(pc, uw_class, pc)
                end)
                if ok_create and ue_util.is_valid(created) then
                    w = created
                    logger.debug("ensure_widget: created UserWidget via WidgetBlueprintLibrary:Create")
                else
                    logger.warn("ensure_widget: WidgetBlueprintLibrary:Create did not return a valid widget")
                end
            end
        end
        if not ue_util.is_valid(w) then
            local gi = ue_util.find_game_instance()
            local outer = gi or pc
            if not ue_util.is_valid(outer) then
                logger.error("ensure_widget: neither PlayerController nor GameInstance is valid")
                return nil
            end
            local ok_sc, constructed = ue_util.safe_call("StaticConstructObject(UserWidget)", function()
                return StaticConstructObject(uw_class, outer, FName(pfx .. "Root"))
            end)
            if ok_sc and ue_util.is_valid(constructed) then
                w = constructed
                logger.debug("ensure_widget: created UserWidget via fallback StaticConstructObject")
            else
                return nil
            end
        end
        local ok_tree_chk, has_tree = pcall(function() return ue_util.is_valid(w.WidgetTree) end)
        if not (ok_tree_chk and has_tree) then
            local wt = uf.construct_umg("/Script/UMG.WidgetTree", w, pfx .. "Tree")
            if not wt then return nil end
            local ok_assign, err_assign = pcall(function() w.WidgetTree = wt end)
            if not ok_assign then
                logger.error("ensure_widget: failed assigning WidgetTree: " .. tostring(err_assign))
                return nil
            end
        end
        return w
    end

    --- Build or reuse the UMG widget hierarchy and attach it to the viewport.
    ---@param cfg table|nil
    ---@return boolean True if widget is valid and ready
    function view.ensure_widget(cfg)
        cfg = cfg or view.cfg
        view.cfg = cfg
        theme.apply_theme(cfg.theme_id)

        if ue_util.is_valid(view.widget) then
            return true
        end
        view.invalidate()

        view.build_gen = view.build_gen + 1
        local pfx = "AVCMM_g" .. tostring(view.build_gen) .. "_"
        local m = theme.METRICS
        logger.debug("ensure_widget: building tabbed UMG hierarchy (gen=" .. tostring(view.build_gen) .. ")")

        local w = acquire_root_widget(pfx)
        if not w then return false end

        local tree = w.WidgetTree
        local canvas = uf.construct_umg("/Script/UMG.CanvasPanel", tree, pfx .. "Canvas")
        if not canvas then return false end
        pcall(function() canvas:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE) end)

        local ok_root, err_root = pcall(function() tree.RootWidget = canvas end)
        if not ok_root then
            logger.error("ensure_widget: failed setting tree.RootWidget: " .. tostring(err_root))
            return false
        end

        local panel_sb = uf.construct_umg("/Script/UMG.SizeBox", tree, pfx .. "PanelSizeBox")
        if not panel_sb then return false end
        local ok_slot, border_slot = ue_util.safe_call("Canvas:AddChildToCanvas", function()
            return canvas:AddChildToCanvas(panel_sb)
        end)
        if not ok_slot or not ue_util.is_valid(border_slot) then return false end

        local fs = theme.compute_font_sizes(cfg.font_size)
        ue_util.safe_call("PanelSizeBoxConfig", function()
            border_slot:SetAutoSize(true)
            border_slot:SetPosition({ X = cfg.pos_x, Y = cfg.pos_y })
            panel_sb:SetWidthOverride(theme.compute_panel_width(cfg.font_size))
            panel_sb:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
        end)

        local outer_frame = uf.construct_umg("/Script/UMG.Border", tree, pfx .. "OuterFrame")
        local card_bg = uf.construct_umg("/Script/UMG.Border", tree, pfx .. "CardBg")
        local main_vbox = uf.construct_umg("/Script/UMG.VerticalBox", tree, pfx .. "MainVBox")
        if not (outer_frame and card_bg and main_vbox) then return false end
        pcall(function()
            outer_frame:SetBrushColor(theme.COLORS.outer_frame)
            outer_frame:SetPadding({ Left = 2.0, Top = 2.0, Right = 2.0, Bottom = 2.0 })
            outer_frame:SetVisibility(uf.VIS_VISIBLE)
            card_bg:SetBrushColor(theme.panel_bg(cfg.opacity))
            card_bg:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 0.0 })
            card_bg:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
            main_vbox:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
        end)
        uf.set_single_child(panel_sb, outer_frame)
        uf.set_single_child(outer_frame, card_bg)
        uf.set_single_child(card_bg, main_vbox)

        -- 1. Header Bar (drag handle + fixed X button)
        local header_bar = uf.construct_umg("/Script/UMG.Border", tree, pfx .. "HeaderBar")
        local header_hbox = uf.construct_umg("/Script/UMG.HorizontalBox", tree, pfx .. "HeaderHBox")
        local title_vbox = uf.construct_umg("/Script/UMG.VerticalBox", tree, pfx .. "TitleVBox")
        if not (header_bar and header_hbox and title_vbox) then return false end
        pcall(function()
            header_bar:SetBrushColor(theme.COLORS.header_bg)
            header_bar:SetPadding({ Left = 14.0, Top = 8.0, Right = 12.0, Bottom = 8.0 })
            header_bar:SetVisibility(uf.VIS_VISIBLE)
            header_hbox:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
            title_vbox:SetVisibility(uf.VIS_HIT_TEST_INVISIBLE)
        end)
        uf.configure_box_slot(main_vbox:AddChildToVerticalBox(header_bar), { halign = uf.HALIGN_FILL }, view.warn_flags)
        uf.set_single_child(header_bar, header_hbox)
        uf.configure_box_slot(header_hbox:AddChildToHorizontalBox(title_vbox), { fill = 1.0, valign = uf.VALIGN_CENTER }, view.warn_flags)

        local title_tb = uf.make_text(tree, pfx .. "Title", menu_config.MOD_NAME, fs.title, theme.COLORS.text_title, view.warn_flags, false)
        local subtitle_tb = uf.make_text(tree, pfx .. "Subtitle", i18n.t("chrome.subtitle_init", menu_config.MOD_VERSION), fs.subtitle, theme.COLORS.text_subtitle, view.warn_flags, false)
        if not (title_tb and subtitle_tb) then return false end
        title_vbox:AddChildToVerticalBox(title_tb)
        title_vbox:AddChildToVerticalBox(subtitle_tb)

        local btn_close_sb, btn_close, btn_close_tb = uf.make_fixed_button(
            tree, pfx .. "BtnClose", "X", fs.button, m.btn_close_w, m.btn_close_h,
            theme.COLORS.btn_close_normal, theme.COLORS.text_title, view.warn_flags
        )
        if not btn_close_sb then return false end
        uf.configure_box_slot(header_hbox:AddChildToHorizontalBox(btn_close_sb), { valign = uf.VALIGN_CENTER }, view.warn_flags)

        -- 2. Top Tab Bar (4 equal-width slots)
        local tab_bar = uf.construct_umg("/Script/UMG.Border", tree, pfx .. "TabBar")
        local tab_hbox = uf.construct_umg("/Script/UMG.HorizontalBox", tree, pfx .. "TabHBox")
        if not (tab_bar and tab_hbox) then return false end
        pcall(function()
            tab_bar:SetBrushColor(theme.COLORS.tab_bar_bg)
            tab_bar:SetPadding({ Left = 8.0, Top = 4.0, Right = 8.0, Bottom = 0.0 })
            tab_bar:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
            tab_hbox:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
        end)
        uf.configure_box_slot(main_vbox:AddChildToVerticalBox(tab_bar), { halign = uf.HALIGN_FILL }, view.warn_flags)
        uf.set_single_child(tab_bar, tab_hbox)

        local top_tabs = {}
        local hit_tabs = {}
        for i = 1, MAX_TOP_TABS do
            local tw = uf.make_tab_button(tree, pfx .. "Tab" .. tostring(i), "", fs.tab, m.tab_h, m.tab_underline_h, view.warn_flags)
            if not tw then return false end
            uf.configure_box_slot(tab_hbox:AddChildToHorizontalBox(tw.box), {
                fill = 1.0,
                valign = uf.VALIGN_CENTER,
                padding = { Left = 2.0, Top = 0.0, Right = 2.0, Bottom = 0.0 }
            }, view.warn_flags)
            top_tabs[i] = tw
            hit_tabs[i] = { card = tw.card, id = "", active = false }
        end

        -- 3. Accent Divider
        local hdr_line = uf.add_divider(tree, main_vbox, pfx .. "HdrLine", 2.0, theme.COLORS.accent_line, view.warn_flags)

        -- 4. Sub-Tab Bar
        local subtab_bar = uf.construct_umg("/Script/UMG.Border", tree, pfx .. "SubTabBar")
        local subtab_hbox = uf.construct_umg("/Script/UMG.HorizontalBox", tree, pfx .. "SubTabHBox")
        if not (subtab_bar and subtab_hbox) then return false end
        pcall(function()
            subtab_bar:SetBrushColor(theme.COLORS.subtab_bar_bg)
            subtab_bar:SetPadding({ Left = 10.0, Top = 6.0, Right = 10.0, Bottom = 4.0 })
            subtab_bar:SetVisibility(uf.VIS_COLLAPSED)
            subtab_hbox:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
        end)
        uf.configure_box_slot(main_vbox:AddChildToVerticalBox(subtab_bar), { halign = uf.HALIGN_FILL }, view.warn_flags)
        uf.set_single_child(subtab_bar, subtab_hbox)

        local sub_tabs = {}
        local hit_subtabs = {}
        for i = 1, MAX_SUB_TABS do
            local sw = uf.make_pill_button(tree, pfx .. "SubTab" .. tostring(i), "", fs.subtab, m.subtab_h, view.warn_flags)
            if not sw then return false end
            uf.configure_box_slot(subtab_hbox:AddChildToHorizontalBox(sw.box), {
                fill = 1.0,
                valign = uf.VALIGN_CENTER,
                padding = { Left = 3.0, Top = 0.0, Right = 3.0, Bottom = 0.0 }
            }, view.warn_flags)
            sub_tabs[i] = sw
            hit_subtabs[i] = { card = sw.card, id = "", active = false }
        end

        -- 5. Quick-Action Bar
        local quick_bar = uf.construct_umg("/Script/UMG.Border", tree, pfx .. "QuickBar")
        local quick_hbox = uf.construct_umg("/Script/UMG.HorizontalBox", tree, pfx .. "QuickHBox")
        if not (quick_bar and quick_hbox) then return false end
        pcall(function()
            quick_bar:SetBrushColor(theme.COLORS.quick_bar_bg)
            quick_bar:SetPadding({ Left = 10.0, Top = 4.0, Right = 10.0, Bottom = 6.0 })
            quick_bar:SetVisibility(uf.VIS_COLLAPSED)
            quick_hbox:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
        end)
        uf.configure_box_slot(main_vbox:AddChildToVerticalBox(quick_bar), { halign = uf.HALIGN_FILL }, view.warn_flags)
        uf.set_single_child(quick_bar, quick_hbox)

        local quick_btns = {}
        local hit_quick = {}
        for i = 1, MAX_QUICK_ACTIONS do
            local qw = uf.make_pill_button(tree, pfx .. "Quick" .. tostring(i), "", fs.quick, m.quick_btn_h, view.warn_flags)
            if not qw then return false end
            uf.configure_box_slot(quick_hbox:AddChildToHorizontalBox(qw.box), {
                fill = 1.0,
                valign = uf.VALIGN_CENTER,
                padding = { Left = 3.0, Top = 0.0, Right = 3.0, Bottom = 0.0 }
            }, view.warn_flags)
            quick_btns[i] = qw
            hit_quick[i] = { card = qw.card, action_index = i, is_active = false, disabled = false }
        end

        -- 6. Compact Status Strip
        local status_bar = uf.construct_umg("/Script/UMG.Border", tree, pfx .. "StatusBar")
        local status_tb = uf.make_text(tree, pfx .. "StatusText", "", fs.subtitle, theme.COLORS.text_value, view.warn_flags, false)
        if not (status_bar and status_tb) then return false end
        pcall(function()
            status_bar:SetBrushColor(theme.COLORS.status_bar_bg)
            status_bar:SetPadding({ Left = 14.0, Top = 5.0, Right = 14.0, Bottom = 5.0 })
            status_bar:SetVisibility(uf.VIS_COLLAPSED)
        end)
        uf.configure_box_slot(main_vbox:AddChildToVerticalBox(status_bar), { halign = uf.HALIGN_FILL }, view.warn_flags)
        uf.set_single_child(status_bar, status_tb)

        -- 7. Scroll Bar
        local scroll_bar = uf.construct_umg("/Script/UMG.Border", tree, pfx .. "ScrollBar")
        local scroll_hbox = uf.construct_umg("/Script/UMG.HorizontalBox", tree, pfx .. "ScrollHBox")
        local scroll_hint_tb = uf.make_text(tree, pfx .. "ScrollHint", "", fs.subtitle, theme.COLORS.text_value, view.warn_flags, false)
        if not (scroll_bar and scroll_hbox and scroll_hint_tb) then return false end
        pcall(function()
            scroll_bar:SetBrushColor(theme.COLORS.scroll_bar_bg)
            scroll_bar:SetPadding({ Left = 14.0, Top = 5.0, Right = 12.0, Bottom = 5.0 })
            scroll_bar:SetVisibility(uf.VIS_COLLAPSED)
            scroll_hbox:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
        end)
        uf.configure_box_slot(main_vbox:AddChildToVerticalBox(scroll_bar), { halign = uf.HALIGN_FILL }, view.warn_flags)
        uf.set_single_child(scroll_bar, scroll_hbox)
        uf.configure_box_slot(scroll_hbox:AddChildToHorizontalBox(scroll_hint_tb), { fill = 1.0, valign = uf.VALIGN_CENTER }, view.warn_flags)

        local btn_up_sb, btn_scroll_up, btn_scroll_up_tb = uf.make_fixed_button(
            tree, pfx .. "ScrollUp", i18n.t("chrome.scroll_up"), fs.button, m.scroll_btn_w, m.scroll_btn_h,
            theme.COLORS.btn_normal, theme.COLORS.text_normal, view.warn_flags
        )
        local btn_dn_sb, btn_scroll_down, btn_scroll_down_tb = uf.make_fixed_button(
            tree, pfx .. "ScrollDown", i18n.t("chrome.scroll_down"), fs.button, m.scroll_btn_w, m.scroll_btn_h,
            theme.COLORS.btn_normal, theme.COLORS.text_normal, view.warn_flags
        )
        if not (btn_up_sb and btn_dn_sb) then return false end
        uf.configure_box_slot(scroll_hbox:AddChildToHorizontalBox(btn_up_sb), {
            valign = uf.VALIGN_CENTER,
            padding = { Left = 0.0, Top = 0.0, Right = 6.0, Bottom = 0.0 }
        }, view.warn_flags)
        uf.configure_box_slot(scroll_hbox:AddChildToHorizontalBox(btn_dn_sb), { valign = uf.VALIGN_CENTER }, view.warn_flags)

        -- 8. Rows Pool Container
        local rows_pad = uf.construct_umg("/Script/UMG.Border", tree, pfx .. "RowsPad")
        local rows_vbox = uf.construct_umg("/Script/UMG.VerticalBox", tree, pfx .. "RowsVBox")
        if not (rows_pad and rows_vbox) then return false end
        pcall(function()
            rows_pad:SetBrushColor(theme.COLORS.transparent)
            rows_pad:SetPadding({ Left = 10.0, Top = 6.0, Right = 10.0, Bottom = 6.0 })
            rows_pad:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
            rows_vbox:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
        end)
        uf.configure_box_slot(main_vbox:AddChildToVerticalBox(rows_pad), { halign = uf.HALIGN_FILL }, view.warn_flags)
        uf.set_single_child(rows_pad, rows_vbox)

        local row_widgets = {}
        local hit_rows = {}
        for i = 1, MAX_ROW_POOL do
            local rw = uf.build_row_widget(tree, rows_vbox, i, fs, view.warn_flags, pfx)
            if not rw then return false end
            row_widgets[i] = rw
            hit_rows[i] = {
                row_card = rw.row_card,
                btn_minus = rw.btn_minus,
                btn_plus = rw.btn_plus,
                visible = false,
                item_index = 0,
                kind = "info",
                disabled = false,
                selected = false,
                has_value = false
            }
        end

        -- 9. Footer Divider & Bar
        local ftr_line = uf.add_divider(tree, main_vbox, pfx .. "FtrLine", 1.0, theme.COLORS.subtle_divider, view.warn_flags)
        local footer_bar = uf.construct_umg("/Script/UMG.Border", tree, pfx .. "FooterBar")
        local footer_tb = uf.make_text(tree, pfx .. "Footer", "", fs.footer, theme.COLORS.text_footer, view.warn_flags, false)
        if not (footer_bar and footer_tb) then return false end
        pcall(function()
            footer_bar:SetBrushColor(theme.COLORS.footer_bg)
            footer_bar:SetPadding({ Left = 14.0, Top = 7.0, Right = 14.0, Bottom = 7.0 })
            footer_bar:SetVisibility(uf.VIS_HIT_TEST_INVISIBLE)
            footer_tb:SetAutoWrapText(true)
        end)
        uf.configure_box_slot(main_vbox:AddChildToVerticalBox(footer_bar), { halign = uf.HALIGN_FILL }, view.warn_flags)
        uf.set_single_child(footer_bar, footer_tb)

        local ok_vp, err_vp = pcall(function()
            w:AddToViewport(10000)
        end)
        if not ok_vp then
            logger.error("ensure_widget: AddToViewport(10000) failed: " .. tostring(err_vp))
            return false
        end

        view.widget = w
        view.panel_size_box = panel_sb
        view.border_slot = border_slot
        view.outer_frame = outer_frame
        view.card_bg = card_bg
        view.header_bar = header_bar
        view.hdr_line = hdr_line
        view.subtitle_tb = subtitle_tb
        view.title_tb = title_tb
        view.btn_close = btn_close
        view.btn_close_tb = btn_close_tb
        view.tab_bar = tab_bar
        view.top_tabs = top_tabs
        view.subtab_bar = subtab_bar
        view.sub_tabs = sub_tabs
        view.quick_bar = quick_bar
        view.quick_btns = quick_btns
        view.status_bar = status_bar
        view.status_tb = status_tb
        view.scroll_bar = scroll_bar
        view.scroll_hint_tb = scroll_hint_tb
        view.btn_scroll_up = btn_scroll_up
        view.btn_scroll_up_tb = btn_scroll_up_tb
        view.btn_scroll_down = btn_scroll_down
        view.btn_scroll_down_tb = btn_scroll_down_tb
        view.row_widgets = row_widgets
        view.ftr_line = ftr_line
        view.footer_bar = footer_bar
        view.footer_tb = footer_tb
        view.hit_targets = {
            panel = outer_frame,
            header = header_bar,
            btn_close = btn_close,
            btn_scroll_up = btn_scroll_up,
            btn_scroll_down = btn_scroll_down,
            has_scroll = false,
            can_scroll_up = false,
            can_scroll_down = false,
            tab_count = 0,
            tabs = hit_tabs,
            subtab_count = 0,
            subtabs = hit_subtabs,
            quick_count = 0,
            quick_actions = hit_quick,
            rows = hit_rows
        }
        logger.info("ensure_widget: UMG tabbed card menu created (ZOrder=10000)")
        return true
    end

    --- Update pooled tabs, sub-tabs, quick actions, status bar, and rows from model render state.
    ---@param state table Output of model.get_render_state()
    ---@param cfg table|nil Visual configuration
    function view.render(state, cfg)
        if cfg then
            view.cfg = cfg
        end
        if not state.is_open then
            if ue_util.is_valid(view.widget) then
                ue_util.safe_call("Widget:Collapse", function()
                    view.widget:SetVisibility(uf.VIS_COLLAPSED)
                end)
            end
            return
        end

        if not view.ensure_widget(view.cfg) then
            return
        end

        ue_util.safe_call("Widget:Show", function()
            view.widget:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
        end)

        local ht = view.hit_targets
        ht.has_scroll = (state.has_scroll == true)
        ht.can_scroll_up = (state.can_scroll_up == true)
        ht.can_scroll_down = (state.can_scroll_down == true)

        ue_util.safe_call("RenderHeaderTabs", function()
            view.title_tb:SetText(FText(menu_config.MOD_NAME))
            view.subtitle_tb:SetText(FText(tostring(state.page_title or ("v" .. menu_config.MOD_VERSION))))

            local tabs = state.tabs or {}
            ht.tab_count = math.min(#tabs, MAX_TOP_TABS)
            for i = 1, MAX_TOP_TABS do
                local tw = view.top_tabs[i]
                local tm = ht.tabs[i]
                local tdata = tabs[i]
                if tdata then
                    tm.id = tdata.id
                    tm.active = (tdata.active == true)
                    tw.box:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
                    tw.label_tb:SetText(FText(tostring(tdata.label or "")))
                else
                    tm.id = ""
                    tm.active = false
                    tw.box:SetVisibility(uf.VIS_COLLAPSED)
                end
            end

            local subtabs = state.subtabs or {}
            ht.subtab_count = math.min(#subtabs, MAX_SUB_TABS)
            if ht.subtab_count > 0 then
                view.subtab_bar:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
                for i = 1, MAX_SUB_TABS do
                    local sw = view.sub_tabs[i]
                    local sm = ht.subtabs[i]
                    local sdata = subtabs[i]
                    if sdata then
                        sm.id = sdata.id
                        sm.active = (sdata.active == true)
                        sw.box:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
                        sw.label_tb:SetText(FText(tostring(sdata.label or "")))
                    else
                        sm.id = ""
                        sm.active = false
                        sw.box:SetVisibility(uf.VIS_COLLAPSED)
                    end
                end
            else
                view.subtab_bar:SetVisibility(uf.VIS_COLLAPSED)
            end

            local qas = state.quick_actions or {}
            ht.quick_count = math.min(#qas, MAX_QUICK_ACTIONS)
            if ht.quick_count > 0 then
                view.quick_bar:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
                for i = 1, MAX_QUICK_ACTIONS do
                    local qw = view.quick_btns[i]
                    local qm = ht.quick_actions[i]
                    local qdata = qas[i]
                    if qdata then
                        qm.action_index = qdata.index or i
                        qm.is_active = (qdata.is_active == true)
                        qm.disabled = (qdata.disabled == true)
                        qw.box:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
                        local txt = tostring(qdata.label or "")
                        if qdata.kind == "toggle" and qdata.value_text ~= "" then
                            txt = txt .. ": " .. tostring(qdata.value_text)
                        end
                        qw.label_tb:SetText(FText(txt))
                    else
                        qm.is_active = false
                        qm.disabled = true
                        qw.box:SetVisibility(uf.VIS_COLLAPSED)
                    end
                end
            else
                view.quick_bar:SetVisibility(uf.VIS_COLLAPSED)
            end

            local sline = tostring(state.status_line or "")
            if sline ~= "" then
                view.status_tb:SetText(FText(sline))
                view.status_bar:SetVisibility(uf.VIS_HIT_TEST_INVISIBLE)
            else
                view.status_bar:SetVisibility(uf.VIS_COLLAPSED)
            end
        end)

        ue_util.safe_call("RenderScrollBar", function()
            if ht.has_scroll then
                view.scroll_hint_tb:SetText(FText(i18n.t("chrome.list_prefix", tostring(state.scroll_hint or ""))))
                view.btn_scroll_up_tb:SetText(FText(i18n.t("chrome.scroll_up")))
                view.btn_scroll_down_tb:SetText(FText(i18n.t("chrome.scroll_down")))
                view.scroll_bar:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
            else
                view.scroll_bar:SetVisibility(uf.VIS_COLLAPSED)
            end
        end)
        apply_chrome_visuals()

        local rows = state.visible_rows or state.rows or {}
        local bar_w = theme.METRICS.range_bar_w
        for i = 1, MAX_ROW_POOL do
            local rw = view.row_widgets[i]
            local meta = ht.rows[i]
            local row = rows[i]
            if rw and meta then
                if row then
                    meta.visible = true
                    meta.item_index = row.index or i
                    meta.kind = row.kind or "info"
                    meta.disabled = (row.disabled == true)
                    meta.selected = (row.selected == true)
                    meta.has_value = (tostring(row.value_text or "") ~= "")

                    ue_util.safe_call("RenderRow_" .. tostring(i), function()
                        rw.row_sb:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
                        rw.row_card:SetVisibility(uf.VIS_VISIBLE)
                        rw.label_tb:SetText(FText(tostring(row.label or "")))

                        local is_range = (meta.kind == "range")
                        local vt = tostring(row.value_text or "")
                        if is_range then
                            rw.value_pill_sb:SetVisibility(uf.VIS_COLLAPSED)
                            rw.range_hbox:SetVisibility(uf.VIS_SELF_HIT_TEST_INVISIBLE)
                            rw.range_val_tb:SetText(FText(vt))
                            if row.ratio ~= nil then
                                rw.pb_track_sb:SetVisibility(uf.VIS_HIT_TEST_INVISIBLE)
                                if row.ratio > 0 then
                                    local fill_w = math.max(4, math.floor(row.ratio * bar_w + 0.5))
                                    rw.pb_fill_sb:SetWidthOverride(fill_w)
                                    rw.pb_fill_sb:SetVisibility(uf.VIS_HIT_TEST_INVISIBLE)
                                else
                                    rw.pb_fill_sb:SetVisibility(uf.VIS_COLLAPSED)
                                end
                            else
                                rw.pb_track_sb:SetVisibility(uf.VIS_COLLAPSED)
                            end
                        else
                            rw.range_hbox:SetVisibility(uf.VIS_COLLAPSED)
                            if vt ~= "" then
                                rw.value_tb:SetText(FText(vt))
                                if meta.kind == "toggle" then
                                    uf.set_border_color(rw.value_pill,
                                        row.is_active and theme.COLORS.pill_active or theme.COLORS.pill_inactive)
                                    uf.set_text_color(rw.value_tb,
                                        row.is_active and theme.COLORS.text_pill_on or theme.COLORS.text_pill_off)
                                elseif row.is_active then
                                    uf.set_border_color(rw.value_pill, theme.COLORS.pill_active)
                                    uf.set_text_color(rw.value_tb, theme.COLORS.text_pill_on)
                                else
                                    uf.set_border_color(rw.value_pill, theme.COLORS.pill_value)
                                    uf.set_text_color(rw.value_tb, theme.COLORS.text_value)
                                end
                                rw.value_pill_sb:SetVisibility(uf.VIS_HIT_TEST_INVISIBLE)
                            else
                                rw.value_pill_sb:SetVisibility(uf.VIS_COLLAPSED)
                            end
                        end
                    end)
                    apply_row_visual(i)
                else
                    meta.visible = false
                    meta.item_index = 0
                    meta.selected = false
                    ue_util.safe_call("CollapseRow_" .. tostring(i), function()
                        rw.row_sb:SetVisibility(uf.VIS_COLLAPSED)
                    end)
                end
            end
        end

        ue_util.safe_call("RenderFooter", function()
            view.footer_tb:SetText(FText(tostring(state.footer or "")))
        end)
    end

    --- Check whether the menu widget is currently in the viewport.
    ---@return boolean
    function view.is_in_viewport()
        if not ue_util.is_valid(view.widget) then
            return false
        end
        local ok, res = pcall(function()
            return view.widget:IsInViewport()
        end)
        return ok and res == true
    end

    --- Collect runtime visibility and layout diagnostics for the menu widget.
    ---@return string Formatted diagnostic summary
    function view.get_diagnostics()
        if not ue_util.is_valid(view.widget) then
            return "widget=invalid"
        end
        local in_vp = "err"
        local vis = "err"
        local is_vis = "err"
        local desired = "err"
        pcall(function() in_vp = tostring(view.widget:IsInViewport()) end)
        pcall(function() vis = tostring(view.widget:GetVisibility()) end)
        pcall(function() is_vis = tostring(view.widget:IsVisible()) end)
        if ue_util.is_valid(view.outer_frame) then
            pcall(function()
                local sz = view.outer_frame:GetDesiredSize()
                if sz then
                    desired = string.format("%.1fx%.1f", tonumber(sz.X) or 0, tonumber(sz.Y) or 0)
                end
            end)
        end
        local px, py = view.get_panel_pos()
        return string.format("IsInViewport=%s GetVisibility=%s IsVisible=%s BorderDesiredSize=%s PanelPos=%.0f,%.0f",
            in_vp, vis, is_vis, desired, px, py)
    end

    return view
end

return M
