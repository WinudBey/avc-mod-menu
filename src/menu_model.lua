--- Pure Lua menu state machine (no Unreal Engine dependencies).
--- Manages registered tabs, sub-tabs, quick actions, pages, navigation stack,
--- cursor movement, disabled items, and value adjustments.

local i18n = require("i18n")

local M = {}

local function resolve_text(v)
    if type(v) == "function" then
        return tostring(v() or "")
    end
    return tostring(v or "")
end

--- Round and clamp a numeric value to [min_v, max_v].
---@param val number
---@param min_v number|nil
---@param max_v number|nil
---@return number
local function clamp(val, min_v, max_v)
    if min_v ~= nil and val < min_v then
        val = min_v
    end
    if max_v ~= nil and val > max_v then
        val = max_v
    end
    return math.floor(val * 10000 + 0.5) / 10000
end

--- Compute a sliding window [start_idx, end_idx] so the cursor row remains visible.
--- When `current_start` is provided, preserves the existing scroll window unless `cursor` falls outside it.
---@param total number Total number of rows
---@param cursor number 1-based cursor position
---@param max_visible number|nil Maximum visible rows (defaults to 10)
---@param current_start number|nil Optional current 1-based window start offset
---@return table { start_idx, end_idx }
function M.compute_window(total, cursor, max_visible, current_start)
    max_visible = max_visible or 10
    if total <= 0 or max_visible <= 0 then
        return { start_idx = 0, end_idx = 0 }
    end
    if total <= max_visible then
        return { start_idx = 1, end_idx = total }
    end
    if cursor < 1 then
        cursor = 1
    elseif cursor > total then
        cursor = total
    end
    local max_start = total - max_visible + 1
    local start_idx
    if current_start ~= nil then
        start_idx = math.floor(tonumber(current_start) or 1)
        if start_idx < 1 then
            start_idx = 1
        elseif start_idx > max_start then
            start_idx = max_start
        end
        if cursor < start_idx then
            start_idx = cursor
        elseif cursor > (start_idx + max_visible - 1) then
            start_idx = cursor - max_visible + 1
        end
    else
        local half = math.floor(max_visible / 2)
        start_idx = cursor - half
    end
    if start_idx < 1 then
        start_idx = 1
    elseif start_idx > max_start then
        start_idx = max_start
    end
    local end_idx = start_idx + max_visible - 1
    return { start_idx = start_idx, end_idx = end_idx }
end

--- Create a new menu model instance.
---@return table Menu model object
function M.create()
    local model = {
        pages = {},
        tabs = {},
        tabs_by_id = {},
        active_tab_id = nil,
        tab_sub_memory = {},
        stack = {},
        is_open = false,
        home_id = "home",
        on_change = nil,
        on_navigation = nil,
        footer_provider = nil
    }

    local function notify()
        if model.on_change then
            model.on_change(model)
        end
    end

    local function notify_navigation(reason)
        if model.on_navigation then
            model.on_navigation(model, reason)
        end
    end

    --- Find the first selectable (non-disabled) item index starting at `start_idx`.
    ---@param items table
    ---@param start_idx number
    ---@param dir number +1 or -1
    ---@return number 1-based index or 0 if all disabled/empty
    local function find_selectable(items, start_idx, dir)
        local count = #items
        if count == 0 then
            return 0
        end
        local idx = start_idx
        for _ = 1, count do
            if idx < 1 then
                idx = count
            elseif idx > count then
                idx = 1
            end
            local item = items[idx]
            if item and not item.disabled then
                return idx
            end
            idx = idx + dir
        end
        return 0
    end

    --- Resolve an array field that may be a static table or a builder function.
    ---@param source table|function|nil
    ---@return table
    local function resolve_list(source)
        if type(source) == "function" then
            return source(model) or {}
        end
        return source or {}
    end

    --- Resolve the items list of a page (static array or builder function).
    ---@param page table|nil
    ---@return table
    local function resolve_items(page)
        if not page then
            return {}
        end
        return resolve_list(page.items)
    end

    --- Resolve the default target page ID for a tab definition.
    ---@param tab_def table
    ---@return string|nil
    local function resolve_tab_target_page(tab_def)
        local remembered = model.tab_sub_memory[tab_def.id]
        if remembered and model.pages[remembered] then
            if tab_def.subtabs then
                for _, st in ipairs(tab_def.subtabs) do
                    if st.id == remembered then
                        return remembered
                    end
                end
            elseif tab_def.page_id == remembered then
                return remembered
            end
        end
        if tab_def.subtabs and #tab_def.subtabs > 0 then
            return tab_def.subtabs[1].id
        end
        return tab_def.page_id
    end

    --- Register a page definition.
    ---@param id string Unique page identifier
    ---@param page_def table { title: string, items: table|function }
    function model.register_page(id, page_def)
        model.pages[id] = page_def
    end

    --- Register a top-level tab definition.
    ---@param tab_def table { id, label, page_id, subtabs, quick_actions, status_line }
    function model.register_tab(tab_def)
        if not tab_def or not tab_def.id then
            return
        end
        if not model.tabs_by_id[tab_def.id] then
            table.insert(model.tabs, tab_def)
        else
            for i, existing in ipairs(model.tabs) do
                if existing.id == tab_def.id then
                    model.tabs[i] = tab_def
                    break
                end
            end
        end
        model.tabs_by_id[tab_def.id] = tab_def
        if not model.active_tab_id then
            model.active_tab_id = tab_def.id
            local first_page = resolve_tab_target_page(tab_def)
            if first_page then
                model.home_id = first_page
            end
        end
    end

    --- Select a top-level tab and switch stack to its active/default page.
    ---@param tab_id string
    ---@return boolean True if tab existed and was selected
    function model.select_tab(tab_id)
        local tab_def = model.tabs_by_id[tab_id]
        if not tab_def then
            return false
        end
        local target_page = resolve_tab_target_page(tab_def)
        if not target_page or not model.pages[target_page] then
            return false
        end
        model.active_tab_id = tab_id
        local items = resolve_items(model.pages[target_page])
        local cursor = find_selectable(items, 1, 1)
        model.stack = { { id = target_page, cursor = cursor, scroll_offset = 1 } }
        notify_navigation("tab")
        notify()
        return true
    end

    --- Select a sub-tab page inside the active tab and remember it.
    ---@param page_id string
    ---@return boolean True if page existed and was activated
    function model.select_subtab(page_id)
        local page = model.pages[page_id]
        if not page then
            return false
        end
        local active_tab = model.active_tab_id and model.tabs_by_id[model.active_tab_id]
        if active_tab and active_tab.subtabs then
            local valid_for_tab = false
            for _, st in ipairs(active_tab.subtabs) do
                if st.id == page_id then
                    valid_for_tab = true
                    break
                end
            end
            if not valid_for_tab then
                return false
            end
            model.tab_sub_memory[active_tab.id] = page_id
        end
        local items = resolve_items(page)
        local cursor = find_selectable(items, 1, 1)
        model.stack = { { id = page_id, cursor = cursor, scroll_offset = 1 } }
        notify()
        return true
    end

    --- Cycle to the next (+1) or previous (-1) registered top tab with wrap-around.
    ---@param dir number|nil +1 or -1 (defaults to +1)
    ---@return boolean True if tab changed
    function model.next_tab(dir)
        local count = #model.tabs
        if count == 0 then
            return false
        end
        local step = (tonumber(dir) or 1) >= 0 and 1 or -1
        local cur_idx = 1
        for i, tab_def in ipairs(model.tabs) do
            if tab_def.id == model.active_tab_id then
                cur_idx = i
                break
            end
        end
        local next_idx = ((cur_idx - 1 + step) % count) + 1
        return model.select_tab(model.tabs[next_idx].id)
    end

    --- Activate a quick-action button belonging to the active tab.
    ---@param action_idx number 1-based index into quick_actions
    ---@return boolean True if action executed
    function model.activate_quick_action(action_idx)
        local tab_def = model.active_tab_id and model.tabs_by_id[model.active_tab_id]
        if not tab_def then
            return false
        end
        local actions = resolve_list(tab_def.quick_actions)
        local idx = tonumber(action_idx)
        local item = idx and actions[idx]
        if not item or item.disabled then
            return false
        end
        if item.kind == "toggle" and item.get and item.set then
            item.set(not item.get())
            notify()
            return true
        elseif item.kind == "action" and type(item.on_select) == "function" then
            item.on_select(model, item)
            notify()
            return true
        end
        return false
    end

    --- Return the top stack entry, initializing to home/active tab if empty.
    ---@return table|nil
    function model.current_frame()
        if #model.stack == 0 then
            local init_id = model.home_id
            if model.active_tab_id and model.tabs_by_id[model.active_tab_id] then
                local resolved = resolve_tab_target_page(model.tabs_by_id[model.active_tab_id])
                if resolved and model.pages[resolved] then
                    init_id = resolved
                end
            end
            if init_id and model.pages[init_id] then
                local page = model.pages[init_id]
                local items = resolve_items(page)
                local cursor = find_selectable(items, 1, 1)
                table.insert(model.stack, { id = init_id, cursor = cursor, scroll_offset = 1 })
            end
        end
        return model.stack[#model.stack]
    end

    --- Push a target page onto the navigation stack.
    ---@param page_id string
    ---@return boolean True if page existed and was pushed
    function model.push_page(page_id)
        local page = model.pages[page_id]
        if not page then
            return false
        end
        local items = resolve_items(page)
        local cursor = find_selectable(items, 1, 1)
        table.insert(model.stack, { id = page_id, cursor = cursor, scroll_offset = 1 })
        notify()
        return true
    end

    --- Pop the current page, or close the menu if at root.
    ---@return boolean True if popped or closed
    function model.back()
        if #model.stack > 1 then
            table.remove(model.stack)
            notify()
            return true
        end
        if model.is_open then
            model.close()
            return true
        end
        return false
    end

    --- Open the menu (ensures root frame is present).
    function model.open()
        model.current_frame()
        model.is_open = true
        notify()
    end

    --- Close the menu.
    function model.close()
        model.is_open = false
        notify_navigation("close")
        notify()
    end

    --- Toggle menu visibility.
    ---@return boolean New open state
    function model.toggle()
        if model.is_open then
            model.close()
        else
            model.open()
        end
        return model.is_open
    end

    --- Move selection cursor up or down, wrapping around and skipping disabled rows.
    ---@param dir number -1 for up, +1 for down
    ---@return number New cursor index (0 if none selectable)
    function model.move(dir)
        local frame = model.current_frame()
        if not frame then
            return 0
        end
        local page = model.pages[frame.id]
        local items = resolve_items(page)
        if #items == 0 then
            frame.cursor = 0
            return 0
        end
        local start = frame.cursor
        if start < 1 or start > #items then
            start = (dir >= 0) and 1 or #items
        else
            start = start + dir
        end
        frame.cursor = find_selectable(items, start, dir)
        local cur = frame.cursor
        if cur > 1 and items[cur - 1] and items[cur - 1].kind == "header" then
            local cur_scroll = math.floor(tonumber(frame.scroll_offset) or 1)
            if cur < cur_scroll or (dir < 0 and cur <= cur_scroll) then
                frame.scroll_offset = cur - 1
            end
        end
        notify()
        return frame.cursor
    end

    ---@return number
    function model.move_up()
        return model.move(-1)
    end

    ---@return number
    function model.move_down()
        return model.move(1)
    end

    --- Return currently selected item table or nil.
    ---@return table|nil
    function model.selected_item()
        local frame = model.current_frame()
        if not frame or frame.cursor == 0 then
            return nil
        end
        local page = model.pages[frame.id]
        local items = resolve_items(page)
        return items[frame.cursor]
    end

    --- Activate the selected item (Enter key).
    ---@return boolean True if an action or transition occurred
    function model.activate()
        local item = model.selected_item()
        if not item or item.disabled then
            return false
        end
        if item.kind == "page" and item.target then
            return model.push_page(item.target)
        elseif item.kind == "action" and type(item.on_select) == "function" then
            item.on_select(model, item)
            notify()
            return true
        elseif item.kind == "toggle" and item.get and item.set then
            item.set(not item.get())
            notify()
            return true
        end
        return false
    end

    --- Adjust a range or toggle item left (-1) or right (+1).
    ---@param dir number -1 or +1
    ---@return boolean True if value changed
    function model.adjust(dir)
        local item = model.selected_item()
        if not item or item.disabled then
            return false
        end
        if item.kind == "range" and item.get and item.set then
            local step = item.step or 1
            local current = tonumber(item.get()) or 0
            local raw_next = current + dir * step
            local next_val
            if item.wrap and item.min ~= nil and item.max ~= nil then
                if raw_next > item.max then
                    next_val = item.min
                elseif raw_next < item.min then
                    next_val = item.max
                else
                    next_val = clamp(raw_next, item.min, item.max)
                end
            else
                next_val = clamp(raw_next, item.min, item.max)
            end
            if next_val ~= current then
                item.set(next_val)
                notify()
                return true
            end
            return false
        elseif item.kind == "toggle" and item.get and item.set then
            item.set(not item.get())
            notify()
            return true
        end
        return false
    end

    ---@return boolean
    function model.adjust_left()
        return model.adjust(-1)
    end

    ---@return boolean
    function model.adjust_right()
        return model.adjust(1)
    end

    --- Select a specific 1-based item index (used by mouse hover/click).
    --- Returns true only if cursor changed to a valid selectable item.
    ---@param index number 1-based item index
    ---@return boolean True if cursor changed
    function model.select_index(index)
        local frame = model.current_frame()
        if not frame then
            return false
        end
        local idx = tonumber(index)
        if not idx then
            return false
        end
        local page = model.pages[frame.id]
        local items = resolve_items(page)
        local item = items[idx]
        if not item or item.disabled then
            return false
        end
        if frame.cursor == idx then
            return false
        end
        frame.cursor = idx
        notify()
        return true
    end

    --- Activate an item at a specific 1-based index (used by mouse left-click).
    ---@param index number 1-based item index
    ---@return boolean True if an action or transition occurred
    function model.activate_index(index)
        local frame = model.current_frame()
        if not frame then
            return false
        end
        local idx = tonumber(index)
        if not idx then
            return false
        end
        local page = model.pages[frame.id]
        local items = resolve_items(page)
        local item = items[idx]
        if not item or item.disabled then
            return false
        end
        frame.cursor = idx
        if item.kind == "page" and item.target then
            return model.push_page(item.target)
        elseif item.kind == "action" and type(item.on_select) == "function" then
            item.on_select(model, item)
            notify()
            return true
        elseif item.kind == "toggle" and item.get and item.set then
            item.set(not item.get())
            notify()
            return true
        elseif item.kind == "range" and item.get and item.set then
            local step = item.step or 1
            local current = tonumber(item.get()) or 0
            local next_val = clamp(current + step, item.min, item.max)
            if next_val == current and item.min ~= nil and item.max ~= nil and current >= item.max then
                next_val = clamp(item.min, item.min, item.max)
            end
            item.set(next_val)
            notify()
            return true
        end
        return false
    end

    --- Adjust a specific 1-based range or toggle item left (-1) or right (+1).
    ---@param index number 1-based item index
    ---@param dir number -1 or +1
    ---@return boolean True if value changed or cursor moved
    function model.adjust_index(index, dir)
        local frame = model.current_frame()
        if not frame then
            return false
        end
        local idx = tonumber(index)
        if not idx then
            return false
        end
        local page = model.pages[frame.id]
        local items = resolve_items(page)
        local item = items[idx]
        if not item or item.disabled then
            return false
        end
        local cursor_moved = (frame.cursor ~= idx)
        frame.cursor = idx
        local changed = false
        if item.kind == "range" and item.get and item.set then
            local step = item.step or 1
            local current = tonumber(item.get()) or 0
            local raw_next = current + dir * step
            local next_val
            if item.wrap and item.min ~= nil and item.max ~= nil then
                if raw_next > item.max then
                    next_val = item.min
                elseif raw_next < item.min then
                    next_val = item.max
                else
                    next_val = clamp(raw_next, item.min, item.max)
                end
            else
                next_val = clamp(raw_next, item.min, item.max)
            end
            if next_val ~= current then
                item.set(next_val)
                changed = true
            end
        elseif item.kind == "toggle" and item.get and item.set then
            item.set(not item.get())
            changed = true
        end
        if changed or cursor_moved then
            notify()
            return true
        end
        return false
    end

    --- Scroll viewport window or selection up (delta < 0) or down (delta > 0) without wrapping around.
    ---@param delta number Signed step count (e.g. -1 or +1)
    ---@param max_visible number|nil Maximum visible rows (defaults to 10)
    ---@return number New cursor index (0 if none selectable)
    function model.scroll_window(delta, max_visible)
        local max_vis = max_visible or 10
        local frame = model.current_frame()
        if not frame then
            return 0
        end
        local page = model.pages[frame.id]
        local items = resolve_items(page)
        if #items == 0 then
            frame.cursor = 0
            frame.scroll_offset = 1
            return 0
        end
        local steps = math.floor(math.abs(tonumber(delta) or 0))
        if steps == 0 then
            return frame.cursor
        end
        local dir = (delta >= 0) and 1 or -1

        if #items > max_vis and max_vis > 0 then
            local max_start = #items - max_vis + 1
            local prev_start = math.floor(tonumber(frame.scroll_offset) or 1)
            if prev_start < 1 then
                prev_start = 1
            elseif prev_start > max_start then
                prev_start = max_start
            end

            local new_start = prev_start + dir * steps
            if new_start < 1 then
                new_start = 1
            elseif new_start > max_start then
                new_start = max_start
            end
            local new_end = new_start + max_vis - 1
            frame.scroll_offset = new_start

            local prev_cursor = frame.cursor
            if frame.cursor < new_start then
                local chosen = new_start
                for idx = new_start, new_end do
                    if items[idx] and not items[idx].disabled then
                        chosen = idx
                        break
                    end
                end
                frame.cursor = chosen
            elseif frame.cursor > new_end then
                local chosen = new_end
                for idx = new_end, new_start, -1 do
                    if items[idx] and not items[idx].disabled then
                        chosen = idx
                        break
                    end
                end
                frame.cursor = chosen
            end

            if new_start ~= prev_start or frame.cursor ~= prev_cursor then
                notify()
            end
            return frame.cursor
        end

        local cur = frame.cursor
        if cur < 1 or cur > #items then
            cur = find_selectable(items, 1, 1)
        end
        if cur == 0 then
            frame.cursor = 0
            return 0
        end
        local next_cur = cur
        for _ = 1, steps do
            local probe = next_cur + dir
            local found = nil
            while probe >= 1 and probe <= #items do
                if items[probe] and not items[probe].disabled then
                    found = probe
                    break
                end
                probe = probe + dir
            end
            if found then
                next_cur = found
            else
                break
            end
        end
        if next_cur ~= frame.cursor then
            frame.cursor = next_cur
            notify()
        end
        return frame.cursor
    end

    --- Build tab, sub-tab, quick-action, and status-line metadata for the active tab.
    ---@param frame_id string|nil
    ---@return table, table, table, string
    local function build_tab_snapshot(frame_id)
        local tabs_out = {}
        local subtabs_out = {}
        local quick_out = {}
        local status_str = ""

        for _, t in ipairs(model.tabs) do
            table.insert(tabs_out, {
                id = t.id,
                label = resolve_text(t.label or t.id),
                active = (t.id == model.active_tab_id)
            })
        end

        local active_tab = model.active_tab_id and model.tabs_by_id[model.active_tab_id]
        if active_tab then
            if active_tab.subtabs then
                for _, st in ipairs(active_tab.subtabs) do
                    table.insert(subtabs_out, {
                        id = st.id,
                        label = resolve_text(st.label or st.id),
                        active = (st.id == frame_id)
                    })
                end
            end
            local raw_qa = resolve_list(active_tab.quick_actions)
            for idx, qa in ipairs(raw_qa) do
                local is_active = false
                local lbl = resolve_text(qa.label or "")
                local val_txt = ""
                if qa.kind == "toggle" and qa.get then
                    is_active = (qa.get() == true)
                    val_txt = is_active and i18n.t("common.on") or i18n.t("common.off")
                end
                table.insert(quick_out, {
                    index = idx,
                    label = lbl,
                    value_text = val_txt,
                    kind = qa.kind or "action",
                    is_active = is_active,
                    disabled = (qa.disabled == true)
                })
            end
            if type(active_tab.status_line) == "function" then
                status_str = tostring(active_tab.status_line(model) or "")
            elseif type(active_tab.status_line) == "string" then
                status_str = active_tab.status_line
            end
        end
        return tabs_out, subtabs_out, quick_out, status_str
    end

    --- Build a snapshot of the current page for rendering.
    ---@param max_visible number|nil Maximum visible rows in the sliding window (defaults to 10)
    ---@return table Render state snapshot
    function model.get_render_state(max_visible)
        max_visible = max_visible or 10
        local frame = model.current_frame()
        if not frame then
            local tabs_out, subtabs_out, quick_out, status_str = build_tab_snapshot(nil)
            return {
                is_open = model.is_open,
                title = "AVC Mod Menu",
                page_title = "AVC Mod Menu",
                breadcrumb = i18n.t("chrome.breadcrumb_root"),
                page_id = "",
                active_tab_id = model.active_tab_id,
                tabs = tabs_out,
                subtabs = subtabs_out,
                quick_actions = quick_out,
                status_line = status_str,
                can_go_back = false,
                cursor = 0,
                rows = {},
                visible_rows = {},
                total_rows = 0,
                window_start = 0,
                window_end = 0,
                has_scroll = false,
                can_scroll_up = false,
                can_scroll_down = false,
                scroll_hint = "",
                footer = i18n.t("footer.default")
            }
        end
        local page = model.pages[frame.id]
        local items = resolve_items(page)
        if frame.cursor < 1 or frame.cursor > #items or (items[frame.cursor] and items[frame.cursor].disabled) then
            frame.cursor = find_selectable(items, 1, 1)
        end

        local rows = {}
        for i, item in ipairs(items) do
            local val_text = item.value_text or ""
            local is_active = false
            local ratio = nil
            if item.kind == "range" and item.get then
                local v = tonumber(item.get()) or 0
                if item.format then
                    val_text = item.format(v)
                else
                    val_text = tostring(v)
                end
                if item.min ~= nil and item.max ~= nil and item.max > item.min then
                    local raw_ratio = (v - item.min) / (item.max - item.min)
                    if raw_ratio < 0 then
                        raw_ratio = 0
                    elseif raw_ratio > 1 then
                        raw_ratio = 1
                    end
                    ratio = raw_ratio
                end
            elseif item.kind == "toggle" and item.get then
                local flag = (item.get() == true)
                val_text = flag and i18n.t("common.on") or i18n.t("common.off")
                is_active = flag
            elseif item.kind == "page" then
                val_text = "->"
            elseif item.is_active == true or val_text == i18n.t("common.active") then
                is_active = true
            end
            table.insert(rows, {
                index = i,
                label = item.label or "",
                value_text = val_text,
                ratio = ratio,
                is_active = is_active,
                selected = (i == frame.cursor),
                disabled = (item.disabled == true),
                kind = item.kind or "info"
            })
        end

        local win = M.compute_window(#rows, frame.cursor, max_visible, frame.scroll_offset or 1)
        frame.scroll_offset = (win.start_idx >= 1) and win.start_idx or 1
        local visible_rows = {}
        if win.start_idx >= 1 and win.end_idx >= win.start_idx then
            for idx = win.start_idx, win.end_idx do
                table.insert(visible_rows, rows[idx])
            end
        end
        local has_scroll = (#rows > max_visible)
        local scroll_hint = ""
        if has_scroll then
            scroll_hint = string.format("%d-%d / %d", win.start_idx, win.end_idx, #rows)
        end

        local breadcrumb_parts = {}
        for _, f in ipairs(model.stack) do
            local p = model.pages[f.id]
            table.insert(breadcrumb_parts, (p and p.title and resolve_text(p.title)) or f.id)
        end
        local page_title = (page and page.title and resolve_text(page.title)) or frame.id
        local parent_crumb = i18n.t("chrome.breadcrumb_root")
        if #breadcrumb_parts > 1 then
            local parents = {}
            for i = 1, #breadcrumb_parts - 1 do
                table.insert(parents, breadcrumb_parts[i])
            end
            parent_crumb = table.concat(parents, " / ")
        end

        local tabs_out, subtabs_out, quick_out, status_str = build_tab_snapshot(frame.id)

        local footer_text = i18n.t("footer.default")
        if type(model.footer_provider) == "function" then
            footer_text = tostring(model.footer_provider(model) or footer_text)
        end

        return {
            is_open = model.is_open,
            title = table.concat(breadcrumb_parts, " / "),
            page_title = page_title,
            breadcrumb = parent_crumb,
            page_id = frame.id,
            active_tab_id = model.active_tab_id,
            tabs = tabs_out,
            subtabs = subtabs_out,
            quick_actions = quick_out,
            status_line = status_str,
            can_go_back = (#model.stack > 1),
            cursor = frame.cursor,
            rows = rows,
            visible_rows = visible_rows,
            total_rows = #rows,
            window_start = win.start_idx,
            window_end = win.end_idx,
            has_scroll = has_scroll,
            can_scroll_up = (win.start_idx > 1),
            can_scroll_down = (win.end_idx < #rows),
            scroll_hint = scroll_hint,
            footer = footer_text
        }
    end

    return model
end

return M
