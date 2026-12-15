--- UMG widget construction helpers for AVCModMenu.
--- Uses cached UClass lookups and pure Border/SizeBox/Box/TextBlock primitives (no UButton/SetStyle).

local logger = require("logger")
local ue_util = require("ue_util")
local theme = require("menu_theme")

local M = {}

M.VIS_VISIBLE = 0
M.VIS_COLLAPSED = 1
M.VIS_HIT_TEST_INVISIBLE = 3
M.VIS_SELF_HIT_TEST_INVISIBLE = 4

M.HALIGN_FILL = 0
M.HALIGN_LEFT = 1
M.HALIGN_CENTER = 2
M.HALIGN_RIGHT = 3
M.VALIGN_FILL = 0
M.VALIGN_CENTER = 2
local SIZE_RULE_FILL = 1

local class_cache = {}

--- Resolve and cache a UClass by full path to avoid repeated GUObjectArray scans.
---@param class_path string
---@return userdata|nil
function M.find_class(class_path)
    local cls = class_cache[class_path]
    if ue_util.is_valid(cls) then
        return cls
    end
    cls = StaticFindObject(class_path)
    if ue_util.is_valid(cls) then
        class_cache[class_path] = cls
        return cls
    end
    class_cache[class_path] = nil
    return nil
end

--- Apply color and opacity to a UMG TextBlock.
---@param tb userdata UTextBlock
---@param rgba table { R, G, B, A }
function M.set_text_color(tb, rgba)
    if not ue_util.is_valid(tb) then
        return
    end
    pcall(function()
        tb:SetColorAndOpacity({
            SpecifiedColor = rgba,
            ColorUseRule = 0
        })
    end)
end

--- Apply background color to a UMG Border safely.
---@param bdr userdata UBorder
---@param rgba table { R, G, B, A }
function M.set_border_color(bdr, rgba)
    if not ue_util.is_valid(bdr) then
        return
    end
    pcall(function()
        bdr:SetBrushColor(rgba)
    end)
end

--- Center content inside a UMG Border safely.
---@param bdr userdata UBorder
function M.center_border_content(bdr)
    if not ue_util.is_valid(bdr) then
        return
    end
    pcall(function()
        if bdr.SetHorizontalAlignment then
            bdr:SetHorizontalAlignment(M.HALIGN_CENTER)
        end
        if bdr.SetVerticalAlignment then
            bdr:SetVerticalAlignment(M.VALIGN_CENTER)
        end
    end)
end

--- Apply font size to a single TextBlock, logging a single WARN if unsupported.
---@param tb userdata UTextBlock
---@param size number Font size in Slate units
---@param state_flags table|nil Optional { font_warned } table
function M.apply_tb_font(tb, size, state_flags)
    if not ue_util.is_valid(tb) then
        return
    end
    local ok, err = pcall(function()
        local f = tb.Font
        f.Size = size
        tb:SetFont(f)
    end)
    if not ok and state_flags and not state_flags.font_warned then
        state_flags.font_warned = true
        logger.warn("SetFont struct update unsupported, using default font size: " .. tostring(err))
    end
end

--- Construct a UMG child widget inside WidgetTree using cached UClass lookup.
---@param class_path string Unreal class path
---@param outer userdata Outer object (WidgetTree)
---@param obj_name string Unique object name
---@return userdata|nil
function M.construct_umg(class_path, outer, obj_name)
    local cls = M.find_class(class_path)
    if not ue_util.is_valid(cls) then
        logger.error("StaticFindObject failed for class: " .. class_path)
        return nil
    end
    local obj = StaticConstructObject(cls, outer, FName(obj_name))
    if not ue_util.is_valid(obj) then
        logger.error("StaticConstructObject failed for: " .. obj_name .. " (" .. class_path .. ")")
        return nil
    end
    return obj
end

--- Attach a child widget to a single-child container (Border, SizeBox).
---@param parent userdata
---@param child userdata
---@return userdata|nil Slot if returned
function M.set_single_child(parent, child)
    local ok_set, slot = pcall(function()
        return parent:SetContent(child)
    end)
    if ok_set then
        return slot
    end
    local ok_add, add_slot = pcall(function()
        return parent:AddChild(child)
    end)
    if ok_add then
        return add_slot
    end
    logger.error("Failed attaching child widget to single-child container")
    return nil
end

--- Configure a VerticalBox or HorizontalBox slot safely.
---@param slot userdata|nil
---@param opts table|nil { fill, halign, valign, padding }
---@param state_flags table|nil Optional { slot_warned } table
function M.configure_box_slot(slot, opts, state_flags)
    if not ue_util.is_valid(slot) or not opts then
        return
    end
    local ok, err = pcall(function()
        if opts.fill and slot.SetSize then
            slot:SetSize({ SizeRule = SIZE_RULE_FILL, Value = opts.fill })
        end
        if opts.halign ~= nil and slot.SetHorizontalAlignment then
            slot:SetHorizontalAlignment(opts.halign)
        end
        if opts.valign ~= nil and slot.SetVerticalAlignment then
            slot:SetVerticalAlignment(opts.valign)
        end
        if opts.padding and slot.SetPadding then
            slot:SetPadding(opts.padding)
        end
    end)
    if not ok and state_flags and not state_flags.slot_warned then
        state_flags.slot_warned = true
        logger.warn("configure_box_slot partial failure: " .. tostring(err))
    end
end

--- Create a TextBlock with initial text, color, hit-test-invisible visibility, and font size.
---@param tree userdata WidgetTree
---@param name string
---@param text string
---@param size number
---@param rgba table
---@param state_flags table|nil
---@param centered boolean|nil
---@return userdata|nil
function M.make_text(tree, name, text, size, rgba, state_flags, centered)
    local tb = M.construct_umg("/Script/UMG.TextBlock", tree, name)
    if not tb then
        return nil
    end
    pcall(function()
        tb:SetText(FText(text or ""))
        M.set_text_color(tb, rgba)
        tb:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        if centered and tb.SetJustification then
            tb:SetJustification(1)
        end
    end)
    M.apply_tb_font(tb, size, state_flags)
    return tb
end

--- Create a fixed-size Border-backed button inside a SizeBox with centered text.
---@param tree userdata
---@param name string
---@param label string
---@param font_size number
---@param w number|nil Fixed width override
---@param h number|nil Fixed height override
---@param bg_rgba table
---@param txt_rgba table
---@param state_flags table|nil
---@return userdata|nil, userdata|nil, userdata|nil (size_box, border, label_tb)
function M.make_fixed_button(tree, name, label, font_size, w, h, bg_rgba, txt_rgba, state_flags)
    local sb = M.construct_umg("/Script/UMG.SizeBox", tree, name .. "_SB")
    local bdr = M.construct_umg("/Script/UMG.Border", tree, name)
    local tb = M.make_text(tree, name .. "_Label", label, font_size, txt_rgba, state_flags, true)
    if not (sb and bdr and tb) then
        return nil, nil, nil
    end
    pcall(function()
        if w then
            sb:SetWidthOverride(w)
        end
        if h then
            sb:SetHeightOverride(h)
        end
        sb:SetVisibility(M.VIS_SELF_HIT_TEST_INVISIBLE)
        bdr:SetBrushColor(bg_rgba)
        bdr:SetPadding({ Left = 4.0, Top = 2.0, Right = 4.0, Bottom = 2.0 })
        bdr:SetVisibility(M.VIS_VISIBLE)
    end)
    M.center_border_content(bdr)
    M.set_single_child(sb, bdr)
    M.set_single_child(bdr, tb)
    return sb, bdr, tb
end

--- Create a top-level tab button with centered label and bottom active underline bar.
---@param tree userdata
---@param name string
---@param label string
---@param font_size number
---@param h number
---@param underline_h number
---@param state_flags table|nil
---@return table|nil { box, card, label_tb, underline }
function M.make_tab_button(tree, name, label, font_size, h, underline_h, state_flags)
    local sb = M.construct_umg("/Script/UMG.SizeBox", tree, name .. "_SB")
    local card = M.construct_umg("/Script/UMG.Border", tree, name .. "_Card")
    local vbox = M.construct_umg("/Script/UMG.VerticalBox", tree, name .. "_VBox")
    local lbl_bdr = M.construct_umg("/Script/UMG.Border", tree, name .. "_LblBdr")
    local tb = M.make_text(tree, name .. "_Label", label, font_size, theme.COLORS.text_tab_idle, state_flags, true)
    local ul_sb = M.construct_umg("/Script/UMG.SizeBox", tree, name .. "_ULSB")
    local ul_bdr = M.construct_umg("/Script/UMG.Border", tree, name .. "_UL")
    if not (sb and card and vbox and lbl_bdr and tb and ul_sb and ul_bdr) then
        return nil
    end
    pcall(function()
        sb:SetHeightOverride(h)
        sb:SetVisibility(M.VIS_SELF_HIT_TEST_INVISIBLE)
        card:SetBrushColor(theme.COLORS.tab_idle)
        card:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 0.0 })
        card:SetVisibility(M.VIS_VISIBLE)
        vbox:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        lbl_bdr:SetBrushColor(theme.COLORS.transparent)
        lbl_bdr:SetPadding({ Left = 6.0, Top = 2.0, Right = 6.0, Bottom = 2.0 })
        lbl_bdr:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        ul_sb:SetHeightOverride(underline_h)
        ul_sb:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        ul_bdr:SetBrushColor(theme.COLORS.tab_underline_idle)
        ul_bdr:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
    end)
    M.center_border_content(lbl_bdr)
    M.set_single_child(sb, card)
    M.set_single_child(card, vbox)
    M.set_single_child(lbl_bdr, tb)
    M.set_single_child(ul_sb, ul_bdr)
    M.configure_box_slot(vbox:AddChildToVerticalBox(lbl_bdr), { fill = 1.0, halign = M.HALIGN_FILL }, state_flags)
    M.configure_box_slot(vbox:AddChildToVerticalBox(ul_sb), { halign = M.HALIGN_FILL }, state_flags)
    return {
        box = sb,
        card = card,
        label_tb = tb,
        underline = ul_bdr
    }
end

--- Create a pill-style button for sub-tabs and quick-action bars.
---@param tree userdata
---@param name string
---@param label string
---@param font_size number
---@param h number
---@param state_flags table|nil
---@return table|nil { box, card, label_tb }
function M.make_pill_button(tree, name, label, font_size, h, state_flags)
    local sb, card, tb = M.make_fixed_button(
        tree, name, label, font_size, nil, h,
        theme.COLORS.subtab_idle, theme.COLORS.text_normal, state_flags
    )
    if not sb then
        return nil
    end
    return {
        box = sb,
        card = card,
        label_tb = tb
    }
end

--- Add a horizontal divider line inside a VerticalBox.
---@param tree userdata
---@param vbox userdata
---@param name string
---@param height number
---@param rgba table
---@param state_flags table|nil
function M.add_divider(tree, vbox, name, height, rgba, state_flags)
    local sb = M.construct_umg("/Script/UMG.SizeBox", tree, name .. "_SB")
    local bdr = M.construct_umg("/Script/UMG.Border", tree, name .. "_Bdr")
    if not (sb and bdr) then
        return
    end
    pcall(function()
        sb:SetHeightOverride(height)
        sb:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        bdr:SetBrushColor(rgba)
        bdr:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
    end)
    M.set_single_child(sb, bdr)
    local slot = vbox:AddChildToVerticalBox(sb)
    M.configure_box_slot(slot, { halign = M.HALIGN_FILL }, state_flags)
    return bdr
end

--- Recolor static chrome surfaces, dividers, text blocks, and pooled range controls from active theme.
---@param view table Menu view instance
---@param opacity number|nil Panel background opacity
function M.apply_theme_to_view(view, opacity)
    local c = theme.COLORS
    M.set_border_color(view.outer_frame, c.outer_frame)
    M.set_border_color(view.card_bg, theme.panel_bg(opacity))
    M.set_border_color(view.hdr_line, c.accent_line)
    M.set_border_color(view.tab_bar, c.tab_bar_bg)
    M.set_border_color(view.subtab_bar, c.subtab_bar_bg)
    M.set_border_color(view.quick_bar, c.quick_bar_bg)
    M.set_border_color(view.status_bar, c.status_bar_bg)
    M.set_border_color(view.scroll_bar, c.scroll_bar_bg)
    M.set_border_color(view.ftr_line, c.subtle_divider)
    M.set_border_color(view.footer_bar, c.footer_bg)

    M.set_text_color(view.title_tb, c.text_title)
    M.set_text_color(view.subtitle_tb, c.text_subtitle)
    M.set_text_color(view.btn_close_tb, c.text_title)
    M.set_text_color(view.status_tb, c.text_value)
    M.set_text_color(view.scroll_hint_tb, c.text_value)
    M.set_text_color(view.footer_tb, c.text_footer)

    if view.row_widgets then
        for _, rw in ipairs(view.row_widgets) do
            M.set_border_color(rw.range_pill, c.pill_value)
            M.set_text_color(rw.range_val_tb, c.text_value)
            M.set_border_color(rw.pb_track, c.progress_track)
            M.set_border_color(rw.pb_fill, c.progress_fill)
            M.set_text_color(rw.btn_minus_tb, c.text_title)
            M.set_text_color(rw.btn_plus_tb, c.text_title)
        end
    end
end

--- Build one pooled row card inside rows_vbox using pure Border/SizeBox/Box/TextBlock widgets.
---@param tree userdata
---@param rows_vbox userdata
---@param idx number
---@param fs table Font sizes table
---@param state_flags table|nil
---@param name_prefix string|nil Generation prefix for unique FNames
---@return table|nil Row widget bundle
function M.build_row_widget(tree, rows_vbox, idx, fs, state_flags, name_prefix)
    local m = theme.METRICS
    local pfx = (name_prefix or "AVCMM_") .. "Row_" .. tostring(idx)
    local row_sb = M.construct_umg("/Script/UMG.SizeBox", tree, pfx .. "_SB")
    local row_card = M.construct_umg("/Script/UMG.Border", tree, pfx .. "_Card")
    if not (row_sb and row_card) then
        return nil
    end

    pcall(function()
        if row_sb.SetMinDesiredHeight then
            row_sb:SetMinDesiredHeight(m.row_min_h)
        end
        row_sb:SetVisibility(M.VIS_SELF_HIT_TEST_INVISIBLE)
        row_card:SetBrushColor(theme.COLORS.row_odd)
        row_card:SetPadding({ Left = 10.0, Top = 5.0, Right = 10.0, Bottom = 5.0 })
        row_card:SetVisibility(M.VIS_VISIBLE)
    end)
    M.set_single_child(row_sb, row_card)
    local card_slot = rows_vbox:AddChildToVerticalBox(row_sb)
    M.configure_box_slot(card_slot, {
        halign = M.HALIGN_FILL,
        padding = { Left = 0.0, Top = 2.0, Right = 0.0, Bottom = 2.0 }
    }, state_flags)

    local hbox = M.construct_umg("/Script/UMG.HorizontalBox", tree, pfx .. "_HBox")
    if not hbox then return nil end
    pcall(function() hbox:SetVisibility(M.VIS_SELF_HIT_TEST_INVISIBLE) end)
    M.set_single_child(row_card, hbox)

    local accent_box = M.construct_umg("/Script/UMG.SizeBox", tree, pfx .. "_AccBox")
    local accent_bar = M.construct_umg("/Script/UMG.Border", tree, pfx .. "_AccBar")
    if not (accent_box and accent_bar) then return nil end
    pcall(function()
        accent_box:SetWidthOverride(4.0)
        accent_box:SetHeightOverride(22.0)
        accent_box:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        accent_bar:SetBrushColor(theme.COLORS.bar_idle)
        accent_bar:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
    end)
    M.set_single_child(accent_box, accent_bar)
    M.configure_box_slot(hbox:AddChildToHorizontalBox(accent_box), {
        valign = M.VALIGN_CENTER,
        padding = { Left = 0.0, Top = 0.0, Right = 10.0, Bottom = 0.0 }
    }, state_flags)

    local label_tb = M.make_text(tree, pfx .. "_Label", "", fs.row, theme.COLORS.text_normal, state_flags, false)
    if not label_tb then return nil end
    M.configure_box_slot(hbox:AddChildToHorizontalBox(label_tb), { fill = 1.0, valign = M.VALIGN_CENTER }, state_flags)

    -- Fixed-size value pill for toggle/active badges
    local value_pill_sb = M.construct_umg("/Script/UMG.SizeBox", tree, pfx .. "_PillSB")
    local value_pill = M.construct_umg("/Script/UMG.Border", tree, pfx .. "_Pill")
    local value_tb = M.make_text(tree, pfx .. "_Val", "", fs.badge, theme.COLORS.text_value, state_flags, true)
    if not (value_pill_sb and value_pill and value_tb) then return nil end
    pcall(function()
        if value_pill_sb.SetMinDesiredWidth then
            value_pill_sb:SetMinDesiredWidth(m.toggle_pill_w)
        end
        value_pill_sb:SetHeightOverride(m.toggle_pill_h)
        value_pill_sb:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        value_pill:SetBrushColor(theme.COLORS.pill_value)
        value_pill:SetPadding({ Left = 10.0, Top = 2.0, Right = 10.0, Bottom = 2.0 })
        value_pill:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
    end)
    M.center_border_content(value_pill)
    M.set_single_child(value_pill_sb, value_pill)
    M.set_single_child(value_pill, value_tb)
    M.configure_box_slot(hbox:AddChildToHorizontalBox(value_pill_sb), {
        valign = M.VALIGN_CENTER,
        padding = { Left = 6.0, Top = 0.0, Right = 0.0, Bottom = 0.0 }
    }, state_flags)

    -- Fixed-width range control container: [-] [Value + ProgressBar] [+]
    local range_hbox = M.construct_umg("/Script/UMG.HorizontalBox", tree, pfx .. "_RangeCtrl")
    if not range_hbox then return nil end
    pcall(function() range_hbox:SetVisibility(M.VIS_COLLAPSED) end)
    M.configure_box_slot(hbox:AddChildToHorizontalBox(range_hbox), {
        valign = M.VALIGN_CENTER,
        padding = { Left = 6.0, Top = 0.0, Right = 0.0, Bottom = 0.0 }
    }, state_flags)

    local btn_minus_sb, btn_minus, btn_minus_tb = M.make_fixed_button(
        tree, pfx .. "_Minus", "-", fs.button, m.range_btn_w, m.range_btn_h,
        theme.COLORS.btn_normal, theme.COLORS.text_title, state_flags
    )
    if not btn_minus_sb then return nil end
    M.configure_box_slot(range_hbox:AddChildToHorizontalBox(btn_minus_sb), {
        valign = M.VALIGN_CENTER,
        padding = { Left = 0.0, Top = 0.0, Right = 4.0, Bottom = 0.0 }
    }, state_flags)

    local range_val_sb = M.construct_umg("/Script/UMG.SizeBox", tree, pfx .. "_RangeValSB")
    local range_pill = M.construct_umg("/Script/UMG.Border", tree, pfx .. "_RangePill")
    local range_vbox = M.construct_umg("/Script/UMG.VerticalBox", tree, pfx .. "_RangeVBox")
    local range_val_tb = M.make_text(tree, pfx .. "_RangeVal", "", fs.badge, theme.COLORS.text_value, state_flags, true)
    local pb_track_sb = M.construct_umg("/Script/UMG.SizeBox", tree, pfx .. "_PBTrackSB")
    local pb_track = M.construct_umg("/Script/UMG.Border", tree, pfx .. "_PBTrack")
    local pb_track_hbox = M.construct_umg("/Script/UMG.HorizontalBox", tree, pfx .. "_PBHBox")
    local pb_fill_sb = M.construct_umg("/Script/UMG.SizeBox", tree, pfx .. "_PBFillSB")
    local pb_fill = M.construct_umg("/Script/UMG.Border", tree, pfx .. "_PBFill")
    if not (range_val_sb and range_pill and range_vbox and range_val_tb and pb_track_sb and pb_track and pb_track_hbox and pb_fill_sb and pb_fill) then
        return nil
    end
    pcall(function()
        range_val_sb:SetWidthOverride(m.range_val_w)
        range_val_sb:SetHeightOverride(m.range_val_h)
        range_val_sb:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        range_pill:SetBrushColor(theme.COLORS.pill_value)
        range_pill:SetPadding({ Left = 6.0, Top = 2.0, Right = 6.0, Bottom = 3.0 })
        range_pill:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        range_vbox:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        pb_track_sb:SetWidthOverride(m.range_bar_w)
        pb_track_sb:SetHeightOverride(m.range_bar_h)
        pb_track_sb:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        pb_track:SetBrushColor(theme.COLORS.progress_track)
        pb_track:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 0.0 })
        pb_track:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        pb_track_hbox:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        pb_fill_sb:SetWidthOverride(math.floor(m.range_bar_w * 0.5))
        pb_fill_sb:SetHeightOverride(m.range_bar_h)
        pb_fill_sb:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
        pb_fill:SetBrushColor(theme.COLORS.progress_fill)
        pb_fill:SetVisibility(M.VIS_HIT_TEST_INVISIBLE)
    end)
    M.center_border_content(range_pill)
    M.set_single_child(range_val_sb, range_pill)
    M.set_single_child(range_pill, range_vbox)
    M.configure_box_slot(range_vbox:AddChildToVerticalBox(range_val_tb), { fill = 1.0, halign = M.HALIGN_FILL }, state_flags)
    M.set_single_child(pb_track_sb, pb_track)
    M.set_single_child(pb_track, pb_track_hbox)
    M.set_single_child(pb_fill_sb, pb_fill)
    M.configure_box_slot(pb_track_hbox:AddChildToHorizontalBox(pb_fill_sb), { valign = M.VALIGN_CENTER }, state_flags)
    M.configure_box_slot(range_vbox:AddChildToVerticalBox(pb_track_sb), { halign = M.HALIGN_CENTER }, state_flags)
    M.configure_box_slot(range_hbox:AddChildToHorizontalBox(range_val_sb), { valign = M.VALIGN_CENTER }, state_flags)

    local btn_plus_sb, btn_plus, btn_plus_tb = M.make_fixed_button(
        tree, pfx .. "_Plus", "+", fs.button, m.range_btn_w, m.range_btn_h,
        theme.COLORS.btn_normal, theme.COLORS.text_title, state_flags
    )
    if not btn_plus_sb then return nil end
    M.configure_box_slot(range_hbox:AddChildToHorizontalBox(btn_plus_sb), {
        valign = M.VALIGN_CENTER,
        padding = { Left = 4.0, Top = 0.0, Right = 0.0, Bottom = 0.0 }
    }, state_flags)

    return {
        row_sb = row_sb,
        row_card = row_card,
        accent_box = accent_box,
        accent_bar = accent_bar,
        label_tb = label_tb,
        value_pill_sb = value_pill_sb,
        value_pill = value_pill,
        value_tb = value_tb,
        range_hbox = range_hbox,
        btn_minus = btn_minus,
        btn_minus_tb = btn_minus_tb,
        range_pill = range_pill,
        range_val_tb = range_val_tb,
        pb_track_sb = pb_track_sb,
        pb_track = pb_track,
        pb_fill_sb = pb_fill_sb,
        pb_fill = pb_fill,
        btn_plus = btn_plus,
        btn_plus_tb = btn_plus_tb
    }
end

return M
