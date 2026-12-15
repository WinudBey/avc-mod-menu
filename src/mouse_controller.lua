--- Mouse input controller for AVCModMenu.
--- Manages UE5 cursor visibility, calibrated Slate-coordinate rect hit-testing + IsHovered(),
--- click-outside-to-close, safe range row selection, wheel scrolling, and header drag-to-move.

local logger = require("logger")
local ue_util = require("ue_util")
local theme = require("menu_theme")
local layout = require("menu_layout")

local M = {}

local CLICK_DEBOUNCE_SEC = 0.14
local OUTSIDE_OPEN_GRACE_SEC = 0.15

M.point_in_rect = layout.point_in_rect
M.compute_layout_rects_from_metrics = layout.compute_layout_rects_from_metrics

--- Clamp dragged panel coordinates within safe viewport bounds.
---@param x number
---@param y number
---@param max_x number|nil Defaults to 1600
---@param max_y number|nil Defaults to 900
---@return number, number Clamped x, y
function M.clamp_panel_pos(x, y, max_x, max_y)
    local mx = max_x or 1600
    local my = max_y or 900
    local cx = tonumber(x) or 0
    local cy = tonumber(y) or 0
    if cx < 0 then
        cx = 0
    elseif cx > mx then
        cx = mx
    end
    if cy < 0 then
        cy = 0
    elseif cy > my then
        cy = my
    end
    return math.floor(cx + 0.5), math.floor(cy + 0.5)
end

--- Resolve a hit target descriptor from ordered widget hover/rect probes.
---@param probes table { btn_close, tabs, subtabs, quick_actions, btn_scroll_up, btn_scroll_down, rows, header, panel }
---@return table|nil Hit descriptor or nil if outside panel
function M.resolve_hit(probes)
    if not probes then
        return nil
    end
    if probes.btn_close then
        return { kind = "close" }
    end
    if probes.tabs then
        for _, t in ipairs(probes.tabs) do
            if t.hovered then
                return { kind = "tab", tab_id = t.id, slot_index = t.slot_index }
            end
        end
    end
    if probes.subtabs then
        for _, st in ipairs(probes.subtabs) do
            if st.hovered then
                return { kind = "subtab", page_id = st.id, slot_index = st.slot_index }
            end
        end
    end
    if probes.quick_actions then
        for _, qa in ipairs(probes.quick_actions) do
            if qa.hovered then
                return {
                    kind = "quick_action",
                    action_index = qa.action_index,
                    slot_index = qa.slot_index,
                    disabled = qa.disabled
                }
            end
        end
    end
    if probes.btn_scroll_up then
        return { kind = "scroll_up" }
    end
    if probes.btn_scroll_down then
        return { kind = "scroll_down" }
    end
    if probes.rows then
        for _, r in ipairs(probes.rows) do
            if r.kind == "range" and not r.disabled then
                if r.btn_minus then
                    return {
                        kind = "range_minus",
                        slot_index = r.slot_index,
                        item_index = r.item_index,
                        row_kind = r.kind,
                        disabled = r.disabled
                    }
                end
                if r.btn_plus then
                    return {
                        kind = "range_plus",
                        slot_index = r.slot_index,
                        item_index = r.item_index,
                        row_kind = r.kind,
                        disabled = r.disabled
                    }
                end
            end
            if r.row_card then
                return {
                    kind = "row",
                    slot_index = r.slot_index,
                    item_index = r.item_index,
                    row_kind = r.kind,
                    disabled = r.disabled
                }
            end
        end
    end
    if probes.header then
        return { kind = "header" }
    end
    if probes.panel then
        return { kind = "panel" }
    end
    return nil
end

--- Dispatch a left mouse click using a resolved hit descriptor.
---@param hit table|nil
---@param model table Menu model instance
---@param max_visible number|nil
---@param allow_outside_close boolean|nil Defaults to true
---@return string|nil Action taken
function M.dispatch_left_click(hit, model, max_visible, allow_outside_close)
    if not hit then
        if allow_outside_close == false then
            return nil
        end
        model.close()
        return "outside_close"
    end
    if hit.kind == "close" then
        model.close()
        return "close"
    elseif hit.kind == "tab" then
        model.select_tab(hit.tab_id)
        return "tab"
    elseif hit.kind == "subtab" then
        model.select_subtab(hit.page_id)
        return "subtab"
    elseif hit.kind == "quick_action" then
        if not hit.disabled then
            model.activate_quick_action(hit.action_index)
            return "quick_action"
        end
        return nil
    elseif hit.kind == "scroll_up" then
        model.scroll_window(-1, max_visible)
        return "scroll_up"
    elseif hit.kind == "scroll_down" then
        model.scroll_window(1, max_visible)
        return "scroll_down"
    elseif hit.kind == "range_minus" then
        model.adjust_index(hit.item_index, -1)
        return "range_minus"
    elseif hit.kind == "range_plus" then
        model.adjust_index(hit.item_index, 1)
        return "range_plus"
    elseif hit.kind == "row" then
        if hit.disabled then
            return nil
        end
        if hit.row_kind == "range" then
            model.select_index(hit.item_index)
            return "row_select"
        end
        model.activate_index(hit.item_index)
        return "row"
    elseif hit.kind == "header" then
        return "start_drag"
    elseif hit.kind == "panel" then
        return "panel"
    end
    return nil
end

--- Dispatch a right mouse click inside the menu panel.
--- Pops nested sub-pages when stack depth > 1; never closes root tabbed menu.
---@param hit table|nil
---@param model table Menu model instance
---@return string|nil "back" or nil
function M.dispatch_right_click(hit, model)
    if not hit then
        return nil
    end
    if model.stack and #model.stack > 1 then
        model.back()
        return "back"
    end
    return nil
end

--- Build a stable string key for hover deduplication.
---@param hit table|nil
---@return string
local function make_hover_key(hit)
    if not hit then
        return "none"
    end
    return string.format("%s:%s:%s", tostring(hit.kind), tostring(hit.slot_index or 0), tostring(hit.item_index or 0))
end

--- Safely check UWidget:IsHovered().
---@param widget userdata|nil
---@return boolean
local function is_widget_hovered(widget)
    if not ue_util.is_valid(widget) then
        return false
    end
    local ok, res = pcall(function()
        return widget:IsHovered()
    end)
    return ok and res == true
end

--- Safely query APlayerController:IsInputKeyDown for a key name.
---@param pc userdata
---@param key_name string
---@return boolean
local function is_key_down(pc, key_name)
    local ok, res = pcall(function()
        return pc:IsInputKeyDown({ KeyName = FName(key_name) }) == true
    end)
    return ok and res == true
end

--- Safely query APlayerController:WasInputKeyJustPressed for a key name.
---@param pc userdata
---@param key_name string
---@return boolean
local function was_key_just_pressed(pc, key_name)
    local ok, res = pcall(function()
        if pc.WasInputKeyJustPressed then
            return pc:WasInputKeyJustPressed({ KeyName = FName(key_name) }) == true
        end
        return false
    end)
    return ok and res == true
end

--- Extract numeric X, Y from a Vector2D userdata/table.
---@param v any
---@return number|nil, number|nil
local function read_vec2(v)
    if v == nil then
        return nil, nil
    end
    local ok, x, y = pcall(function()
        return tonumber(v.X), tonumber(v.Y)
    end)
    if ok and x and y then
        return x, y
    end
    return nil, nil
end

--- Safely read a visible (non-collapsed) widget's DesiredSize.Y.
---@param widget userdata|nil
---@return number
local function get_desired_h(widget)
    if not ue_util.is_valid(widget) then
        return 0
    end
    local vis = 0
    if widget.GetVisibility then
        local ok_v, v = pcall(function()
            return widget:GetVisibility()
        end)
        if ok_v and v ~= nil then
            vis = v
        end
    end
    if vis == 1 then
        return 0
    end
    local ok_sz, sz = pcall(function()
        return widget:GetDesiredSize()
    end)
    if ok_sz then
        local _, h = read_vec2(sz)
        if h and h > 0.5 then
            return h
        end
    end
    return 0
end

--- Create a runtime mouse controller bound to model, view, and config.
---@param model table Menu model instance
---@param view table Menu view instance
---@param view_config table Shared view configuration
---@param max_visible number|nil Visible row pool size (defaults to 10)
---@param on_pos_commit function|nil Optional callback(x, y) invoked when header drag ends
---@return table Controller instance
function M.create(model, view, view_config, max_visible, on_pos_commit)
    local ctrl = {
        cursor_managed = false,
        saved_cursor_state = false,
        applied_look_lock = false,
        is_dragging = false,
        drag_offset_x = 0,
        drag_offset_y = 0,
        last_hover_key = "none",
        prev_lmb_down = false,
        prev_rmb_down = false,
        last_left_time = -1,
        last_right_time = -1,
        opened_at = -1,
        input_warned = false,
        cached_wll = nil,
        cached_wbl = nil,
        max_visible = max_visible or 10,
        on_pos_commit = on_pos_commit
    }

    --- Get cached WidgetLayoutLibrary CDO without per-tick GUObjectArray scan.
    ---@return userdata|nil
    local function get_wll()
        if ue_util.is_valid(ctrl.cached_wll) then
            return ctrl.cached_wll
        end
        local wll = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
        if ue_util.is_valid(wll) then
            ctrl.cached_wll = wll
            return wll
        end
        ctrl.cached_wll = nil
        return nil
    end

    --- Get cached WidgetBlueprintLibrary CDO without repeated GUObjectArray scans.
    ---@return userdata|nil
    local function get_wbl()
        if ue_util.is_valid(ctrl.cached_wbl) then
            return ctrl.cached_wbl
        end
        local wbl = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
        if ue_util.is_valid(wbl) then
            ctrl.cached_wbl = wbl
            return wbl
        end
        ctrl.cached_wbl = nil
        return nil
    end

    --- Read viewport-space mouse position (DPI-independent Slate coordinates).
    ---@param pc userdata PlayerController
    ---@return number|nil, number|nil
    local function get_viewport_mouse_pos(pc)
        local wll = get_wll()
        if wll then
            local ok, vec = pcall(function()
                return wll:GetMousePositionOnViewport(pc)
            end)
            if ok then
                local vx, vy = read_vec2(vec)
                if vx and vy and math.abs(vx) < 100000 and math.abs(vy) < 100000 then
                    return vx, vy
                end
            end
        end
        local ok_raw, r1, r2, r3 = pcall(function()
            return pc:GetMousePosition(0, 0)
        end)
        if ok_raw then
            local rx, ry = nil, nil
            if type(r1) == "boolean" and r1 then
                rx, ry = tonumber(r2), tonumber(r3)
            elseif type(r1) == "number" and type(r2) == "number" then
                rx, ry = r1, r2
            end
            if rx and ry then
                local scale = 1.0
                if wll then
                    local ok_sc, s = pcall(function()
                        return wll:GetViewportScale(pc)
                    end)
                    if ok_sc and tonumber(s) and tonumber(s) > 0.01 then
                        scale = tonumber(s)
                    end
                end
                return rx / scale, ry / scale
            end
        end
        return nil, nil
    end

    --- Build calibrated Slate-coordinate bounding rectangles from live view widget sizes.
    ---@return table
    local function compute_layout_rects()
        local ht = view.hit_targets
        if not ht then
            return { tabs = {}, subtabs = {}, quick_actions = {}, rows = {} }
        end
        local px0, py0 = view.get_panel_pos()
        local row_specs = {}
        if ht.rows then
            for i, r in ipairs(ht.rows) do
                if r.visible then
                    local rw_obj = view.row_widgets and view.row_widgets[i]
                    table.insert(row_specs, {
                        slot_index = i,
                        kind = r.kind,
                        rh = get_desired_h(rw_obj and rw_obj.row_sb)
                    })
                end
            end
        end
        return M.compute_layout_rects_from_metrics({
            px0 = px0,
            py0 = py0,
            pw = theme.compute_panel_width(view_config.font_size),
            oh = get_desired_h(view.outer_frame),
            hh = get_desired_h(view.header_bar),
            th = get_desired_h(view.tab_bar),
            sth = get_desired_h(view.subtab_bar),
            qh = get_desired_h(view.quick_bar),
            sh = get_desired_h(view.status_bar),
            sch = get_desired_h(view.scroll_bar),
            tab_count = ht.tab_count or 0,
            subtab_count = ht.subtab_count or 0,
            quick_count = ht.quick_count or 0,
            has_scroll = (ht.has_scroll == true),
            rows = row_specs,
            metrics = theme.METRICS
        })
    end

    --- Sample current Slate coordinates (or IsHovered() fallback when cursor coords unavailable).
    ---@param pc userdata|nil
    ---@return table|nil Resolved hit descriptor
    local function probe_current_hit(pc)
        local ht = view.hit_targets
        if not ht then
            return nil
        end
        local mx, my = nil, nil
        if ue_util.is_valid(pc) then
            mx, my = get_viewport_mouse_pos(pc)
        end
        local use_rects = (mx ~= nil and my ~= nil)
        local rects = use_rects and compute_layout_rects() or nil

        local function is_hit(widget, rect)
            if use_rects then
                return M.point_in_rect(mx, my, rect)
            end
            return is_widget_hovered(widget)
        end

        local tab_probes = {}
        for i = 1, (ht.tab_count or 0) do
            local t = ht.tabs and ht.tabs[i]
            if t then
                table.insert(tab_probes, {
                    slot_index = i,
                    id = t.id,
                    hovered = is_hit(t.card, rects and rects.tabs[i])
                })
            end
        end

        local subtab_probes = {}
        for i = 1, (ht.subtab_count or 0) do
            local st = ht.subtabs and ht.subtabs[i]
            if st then
                table.insert(subtab_probes, {
                    slot_index = i,
                    id = st.id,
                    hovered = is_hit(st.card, rects and rects.subtabs[i])
                })
            end
        end

        local quick_probes = {}
        for i = 1, (ht.quick_count or 0) do
            local qa = ht.quick_actions and ht.quick_actions[i]
            if qa then
                table.insert(quick_probes, {
                    slot_index = i,
                    action_index = qa.action_index,
                    disabled = qa.disabled,
                    hovered = is_hit(qa.card, rects and rects.quick_actions[i])
                })
            end
        end

        local row_probes = {}
        if ht.rows then
            for i, r in ipairs(ht.rows) do
                if r.visible then
                    local rr = rects and rects.rows[i]
                    local is_range = (r.kind == "range" and not r.disabled)
                    table.insert(row_probes, {
                        slot_index = i,
                        item_index = r.item_index,
                        kind = r.kind,
                        disabled = r.disabled,
                        btn_minus = is_range and is_hit(r.btn_minus, rr and rr.btn_minus) or false,
                        btn_plus = is_range and is_hit(r.btn_plus, rr and rr.btn_plus) or false,
                        row_card = is_hit(r.row_card, rr and rr.row_card)
                    })
                end
            end
        end

        return M.resolve_hit({
            btn_close = is_hit(ht.btn_close, rects and rects.btn_close),
            tabs = tab_probes,
            subtabs = subtab_probes,
            quick_actions = quick_probes,
            btn_scroll_up = (ht.has_scroll and ht.can_scroll_up) and
                is_hit(ht.btn_scroll_up, rects and rects.btn_scroll_up) or false,
            btn_scroll_down = (ht.has_scroll and ht.can_scroll_down) and
                is_hit(ht.btn_scroll_down, rects and rects.btn_scroll_down) or false,
            rows = row_probes,
            header = is_hit(ht.header, rects and rects.header),
            panel = is_hit(ht.panel, rects and rects.panel)
        })
    end

    --- Clear active hover highlight (e.g., on page transition or menu close).
    local function clear_hover()
        ctrl.last_hover_key = "none"
        view.set_hover_target(nil)
    end

    --- Execute a debounced left-click action for a resolved hit target.
    ---@param hit table|nil
    ---@param pc userdata|nil
    ---@param source string Diagnostic channel name
    local function execute_left_click(hit, pc, source)
        local now = os.clock()
        if (now - ctrl.last_left_time) < CLICK_DEBOUNCE_SEC then
            return
        end
        if hit == nil and view_config.close_on_outside_click == false then
            return
        end
        if hit == nil and ctrl.opened_at >= 0 and (now - ctrl.opened_at) < OUTSIDE_OPEN_GRACE_SEC then
            return
        end
        ctrl.last_left_time = now

        local action = M.dispatch_left_click(hit, model, ctrl.max_visible, view_config.close_on_outside_click ~= false)
        if action == "start_drag" then
            if ue_util.is_valid(pc) then
                local mx, my = get_viewport_mouse_pos(pc)
                if mx and my then
                    local px, py = view.get_panel_pos()
                    ctrl.drag_offset_x = mx - px
                    ctrl.drag_offset_y = my - py
                    ctrl.is_dragging = true
                    logger.debug(string.format("Header drag started (%s mouse=%.0f,%.0f panel=%.0f,%.0f)", source, mx, my, px, py))
                end
            end
        elseif action then
            if action == "close" or action == "outside_close" or action == "tab"
                or action == "subtab" or action == "quick_action" or action == "row"
                or action == "scroll_up" or action == "scroll_down" then
                clear_hover()
            end
            logger.debug("Mouse left click (" .. source .. ") -> " .. tostring(action) ..
                " item=" .. tostring(hit and (hit.tab_id or hit.page_id or hit.item_index) or "nil"))
        end
    end

    --- Execute a debounced right-click action for a resolved hit target.
    ---@param hit table|nil
    ---@param source string Diagnostic channel name
    local function execute_right_click(hit, source)
        local now = os.clock()
        if (now - ctrl.last_right_time) < CLICK_DEBOUNCE_SEC then
            return
        end
        ctrl.last_right_time = now

        local action = M.dispatch_right_click(hit, model)
        if action then
            clear_hover()
            logger.debug("Mouse right click (" .. source .. ") -> " .. tostring(action))
        end
    end

    --- Acquire or release UE5 cursor and input mode when menu opens or closes.
    ---@param is_open boolean
    function ctrl.on_visibility_changed(is_open)
        local should_manage = (is_open == true) and (view_config.mouse_enabled ~= false)
        local pc = ue_util.find_player_controller()

        if should_manage and not ctrl.cursor_managed then
            if not ue_util.is_valid(pc) then
                return
            end
            local prev_cursor = false
            pcall(function()
                prev_cursor = (pc.bShowMouseCursor == true)
            end)
            ctrl.saved_cursor_state = prev_cursor
            ctrl.applied_look_lock = false

            pcall(function()
                pc.bShowMouseCursor = true
                pc.bEnableClickEvents = true
                pc.bEnableMouseOverEvents = true
            end)

            if not prev_cursor then
                local wbl = get_wbl()
                if wbl and ue_util.is_valid(view.widget) then
                    pcall(function()
                        wbl:SetInputMode_GameAndUIEx(pc, view.widget, 0, false)
                    end)
                end
                pcall(function()
                    pc:SetIgnoreLookInput(true)
                    ctrl.applied_look_lock = true
                end)
            end
            ctrl.cursor_managed = true
            ctrl.opened_at = os.clock()
            ctrl.last_hover_key = "none"
            ctrl.prev_lmb_down = is_key_down(pc, "LeftMouseButton")
            ctrl.prev_rmb_down = is_key_down(pc, "RightMouseButton")
            logger.debug("Mouse cursor enabled (saved_cursor=" .. tostring(prev_cursor) ..
                ", look_lock=" .. tostring(ctrl.applied_look_lock) .. ")")
        elseif not should_manage and ctrl.cursor_managed then
            ctrl.is_dragging = false
            ctrl.last_hover_key = "none"
            view.set_hover_target(nil)
            if ue_util.is_valid(pc) then
                if ctrl.applied_look_lock then
                    pcall(function()
                        pc:SetIgnoreLookInput(false)
                    end)
                end
                pcall(function()
                    pc.bShowMouseCursor = ctrl.saved_cursor_state
                end)
                if not ctrl.saved_cursor_state then
                    local wbl = get_wbl()
                    if wbl then
                        pcall(function()
                            wbl:SetInputMode_GameOnly(pc)
                        end)
                    end
                end
            end
            ctrl.applied_look_lock = false
            ctrl.cursor_managed = false
            logger.debug("Mouse cursor restored (saved_cursor=" .. tostring(ctrl.saved_cursor_state) .. ")")
        end
    end

    --- Reset cached mouse/drag state and UE library proxies after map load.
    function ctrl.on_map_loaded()
        ctrl.cursor_managed = false
        ctrl.saved_cursor_state = false
        ctrl.applied_look_lock = false
        ctrl.is_dragging = false
        ctrl.last_hover_key = "none"
        ctrl.prev_lmb_down = false
        ctrl.prev_rmb_down = false
        ctrl.cached_wll = nil
        ctrl.cached_wbl = nil
    end

    --- Poll hover, key edge clicks, active header drag, and wheel on the game thread.
    ---@param ext_lmb_clicked boolean|nil Coalesced left-click flag from keybind buffer
    ---@param ext_rmb_clicked boolean|nil Coalesced right-click flag from keybind buffer
    function ctrl.poll_tick(ext_lmb_clicked, ext_rmb_clicked)
        if not model.is_open or view_config.mouse_enabled == false then
            return
        end
        if not ue_util.is_valid(view.widget) then
            return
        end
        local pc = ue_util.find_player_controller()
        if not ue_util.is_valid(pc) then
            return
        end

        local lmb_down = is_key_down(pc, "LeftMouseButton")
        local rmb_down = is_key_down(pc, "RightMouseButton")
        local lmb_just_pressed = (lmb_down and not ctrl.prev_lmb_down) or was_key_just_pressed(pc, "LeftMouseButton")
        local rmb_just_pressed = (rmb_down and not ctrl.prev_rmb_down) or was_key_just_pressed(pc, "RightMouseButton")
        ctrl.prev_lmb_down = lmb_down
        ctrl.prev_rmb_down = rmb_down
        local lmb_trigger = (ext_lmb_clicked == true) or lmb_just_pressed
        local rmb_trigger = (ext_rmb_clicked == true) or rmb_just_pressed

        if ctrl.is_dragging then
            if lmb_down then
                local mx, my = get_viewport_mouse_pos(pc)
                if mx and my then
                    local nx, ny = M.clamp_panel_pos(mx - ctrl.drag_offset_x, my - ctrl.drag_offset_y, 1600, 900)
                    view.set_panel_pos(nx, ny)
                end
            else
                ctrl.is_dragging = false
                local px, py = view.get_panel_pos()
                if ctrl.on_pos_commit then
                    ctrl.on_pos_commit(px, py)
                end
                logger.debug(string.format("Header drag ended at (%.0f, %.0f)", px, py))
            end
            return
        end

        local hit = probe_current_hit(pc)
        local hkey = make_hover_key(hit)
        if hkey ~= ctrl.last_hover_key then
            ctrl.last_hover_key = hkey
            view.set_hover_target(hit)
        end

        if lmb_trigger then
            execute_left_click(hit, pc, ext_lmb_clicked and "KeyBind" or "PollLMB")
            return
        end
        if rmb_trigger and hit ~= nil then
            execute_right_click(hit, ext_rmb_clicked and "KeyBind" or "PollRMB")
            return
        end

        if hit ~= nil then
            local scroll_dir = 0
            local ok_wheel, err_wheel = pcall(function()
                if pc:WasInputKeyJustPressed({ KeyName = FName("MouseScrollUp") }) then
                    scroll_dir = -1
                elseif pc:WasInputKeyJustPressed({ KeyName = FName("MouseScrollDown") }) then
                    scroll_dir = 1
                elseif pc.GetInputAnalogKeyState then
                    local axis = tonumber(pc:GetInputAnalogKeyState({ KeyName = FName("MouseWheelAxis") })) or 0
                    if axis > 0.05 then
                        scroll_dir = -1
                    elseif axis < -0.05 then
                        scroll_dir = 1
                    end
                end
            end)
            if not ok_wheel and not ctrl.input_warned then
                ctrl.input_warned = true
                logger.warn("Mouse wheel query failed: " .. tostring(err_wheel))
            end
            if scroll_dir ~= 0 then
                model.scroll_window(scroll_dir, ctrl.max_visible)
            end
        end
    end

    --- Handle left mouse click directly (used by autotests/diagnostics).
    function ctrl.on_left_click()
        if not model.is_open or view_config.mouse_enabled == false then
            return
        end
        local pc = ue_util.find_player_controller()
        local hit = probe_current_hit(pc)
        execute_left_click(hit, pc, "Direct")
    end

    --- Handle right mouse click directly (used by autotests/diagnostics).
    function ctrl.on_right_click()
        if not model.is_open or view_config.mouse_enabled == false then
            return
        end
        local pc = ue_util.find_player_controller()
        local hit = probe_current_hit(pc)
        execute_right_click(hit, "Direct")
    end

    --- Probe current hit using live viewport coords + IsHovered() (for diagnostics/autotests).
    ---@return table|nil
    function ctrl.probe_hit()
        local pc = ue_util.find_player_controller()
        return probe_current_hit(pc)
    end

    --- Read current viewport-space cursor coordinates (for diagnostics/autotests).
    ---@return number|nil, number|nil
    function ctrl.get_viewport_mouse_pos()
        local pc = ue_util.find_player_controller()
        if not ue_util.is_valid(pc) then
            return nil, nil
        end
        return get_viewport_mouse_pos(pc)
    end

    --- Return current computed layout rects (for diagnostics/autotests).
    ---@return table
    function ctrl.get_layout_rects()
        return compute_layout_rects()
    end

    --- Return current viewport DPI scale (defaults to 1.0) for diagnostics.
    ---@return number
    function ctrl.get_viewport_scale()
        local pc = ue_util.find_player_controller()
        if not ue_util.is_valid(pc) then
            return 1.0
        end
        local wll = get_wll()
        if wll then
            local ok_sc, s = pcall(function()
                return wll:GetViewportScale(pc)
            end)
            if ok_sc and tonumber(s) and tonumber(s) > 0.01 then
                return tonumber(s)
            end
        end
        return 1.0
    end

    --- Collect runtime mouse diagnostics for logging.
    ---@return string
    function ctrl.get_mouse_diagnostics()
        local pc = ue_util.find_player_controller()
        if not ue_util.is_valid(pc) then
            return "pc=invalid"
        end
        local cursor_vis = "err"
        pcall(function() cursor_vis = tostring(pc.bShowMouseCursor) end)
        local mx, my = get_viewport_mouse_pos(pc)
        local pos_str = (mx and my) and string.format("%.1f,%.1f", mx, my) or "err"
        local ht = view.hit_targets
        local close_hov = ht and is_widget_hovered(ht.btn_close) or false
        local hit = probe_current_hit(pc)
        return string.format("cursor_managed=%s bShowMouseCursor=%s mouse_vp=%s close_hov=%s hit=%s",
            tostring(ctrl.cursor_managed), cursor_vis, pos_str, tostring(close_hov), tostring(hit and hit.kind or "nil"))
    end

    return ctrl
end

return M
