--- Pure Lua Slate-coordinate layout geometry and rect hit-testing for AVCModMenu.
--- Anchored to panel_size_box width (SSOT in menu_theme) for zero horizontal drift.

local theme = require("menu_theme")

local M = {}

--- Check whether a 2D point lies inside a { x, y, w, h } rectangle.
---@param mx number|nil
---@param my number|nil
---@param rect table|nil { x, y, w, h }
---@return boolean
function M.point_in_rect(mx, my, rect)
    if not (mx and my and rect) then
        return false
    end
    local w = tonumber(rect.w) or 0
    local h = tonumber(rect.h) or 0
    if w <= 0 or h <= 0 then
        return false
    end
    local x = tonumber(rect.x) or 0
    local y = tonumber(rect.y) or 0
    return mx >= x and mx <= (x + w) and my >= y and my <= (y + h)
end

--- Compute exact viewport-space bounding rectangles from measured panel dimensions and theme metrics.
---@param spec table { px0, py0, pw, oh, hh, th, sth, qh, sh, sch, tab_count, subtab_count, quick_count, has_scroll, rows, metrics }
---@return table { panel, header, btn_close, tabs, subtabs, quick_actions, btn_scroll_up, btn_scroll_down, rows }
function M.compute_layout_rects_from_metrics(spec)
    local out = {
        tabs = {},
        subtabs = {},
        quick_actions = {},
        rows = {}
    }
    if not spec then
        return out
    end
    local m = spec.metrics or theme.METRICS
    local px0 = tonumber(spec.px0) or 40.0
    local py0 = tonumber(spec.py0) or 40.0
    local pw = tonumber(spec.pw) or theme.compute_panel_width(20)
    local oh = tonumber(spec.oh) or 0

    local cx = px0 + 2.0
    local cy = py0 + 2.0
    local cw = pw - 4.0

    local hh = (tonumber(spec.hh) and spec.hh > 0) and spec.hh or 74.0
    local th = (tonumber(spec.th) and spec.th > 0) and spec.th or 40.0
    local tab_count = tonumber(spec.tab_count) or 0
    local subtab_count = tonumber(spec.subtab_count) or 0
    local quick_count = tonumber(spec.quick_count) or 0
    local sth = (subtab_count > 0) and ((tonumber(spec.sth) and spec.sth > 0) and spec.sth or 40.0) or 0
    local qh = (quick_count > 0) and ((tonumber(spec.qh) and spec.qh > 0) and spec.qh or 40.0) or 0
    local sh = (tonumber(spec.sh) and spec.sh > 0) and spec.sh or 0
    local sch = spec.has_scroll and ((tonumber(spec.sch) and spec.sch > 0) and spec.sch or 38.0) or 0

    -- 1. Header Bar
    local close_x = cx + cw - 12.0 - m.btn_close_w
    out.btn_close = {
        x = close_x,
        y = cy + (hh - m.btn_close_h) * 0.5,
        w = m.btn_close_w,
        h = m.btn_close_h
    }
    out.header = {
        x = cx,
        y = cy,
        w = math.max(40.0, close_x - 6.0 - cx),
        h = hh
    }
    cy = cy + hh

    -- 2. Top Tab Bar + 2px Accent Divider
    if tab_count > 0 then
        local slot_w = (cw - 16.0) / tab_count
        for i = 1, tab_count do
            out.tabs[i] = {
                x = cx + 8.0 + (i - 1) * slot_w + 2.0,
                y = cy + 4.0,
                w = math.max(20.0, slot_w - 4.0),
                h = m.tab_h
            }
        end
    end
    cy = cy + th + 2.0

    -- 3. Sub-Tab Bar
    if subtab_count > 0 then
        local slot_w = (cw - 20.0) / subtab_count
        for i = 1, subtab_count do
            out.subtabs[i] = {
                x = cx + 10.0 + (i - 1) * slot_w + 3.0,
                y = cy + 6.0,
                w = math.max(20.0, slot_w - 6.0),
                h = m.subtab_h
            }
        end
        cy = cy + sth
    end

    -- 4. Quick-Action Bar
    if quick_count > 0 then
        local slot_w = (cw - 20.0) / quick_count
        for i = 1, quick_count do
            out.quick_actions[i] = {
                x = cx + 10.0 + (i - 1) * slot_w + 3.0,
                y = cy + 4.0,
                w = math.max(20.0, slot_w - 6.0),
                h = m.quick_btn_h
            }
        end
        cy = cy + qh
    end

    -- 5. Status Strip
    if sh > 0 then
        cy = cy + sh
    end

    -- 6. Scroll Bar
    if spec.has_scroll then
        local dn_x = cx + cw - 12.0 - m.scroll_btn_w
        out.btn_scroll_down = {
            x = dn_x,
            y = cy + (sch - m.scroll_btn_h) * 0.5,
            w = m.scroll_btn_w,
            h = m.scroll_btn_h
        }
        out.btn_scroll_up = {
            x = dn_x - 6.0 - m.scroll_btn_w,
            y = cy + (sch - m.scroll_btn_h) * 0.5,
            w = m.scroll_btn_w,
            h = m.scroll_btn_h
        }
        cy = cy + sch
    end

    -- 7. Rows Pool (rows_pad top=6, left/right=10; per-row slot top/bottom=2)
    local rx = cx + 10.0
    local rw = cw - 20.0
    local ry = cy + 6.0
    if spec.rows then
        for _, r in ipairs(spec.rows) do
            local slot_idx = r.slot_index
            local rh = tonumber(r.rh)
            if not rh or rh <= 0 then
                rh = (r.kind == "range") and 44.0 or 38.0
            end
            local card_y = ry + 2.0
            local entry = {
                row_card = {
                    x = rx,
                    y = card_y,
                    w = rw,
                    h = rh
                }
            }
            if r.kind == "range" then
                local plus_x = rx + rw - 10.0 - m.range_btn_w
                entry.btn_plus = {
                    x = plus_x,
                    y = card_y + (rh - m.range_btn_h) * 0.5,
                    w = m.range_btn_w,
                    h = m.range_btn_h
                }
                local minus_x = plus_x - 4.0 - m.range_val_w - 4.0 - m.range_btn_w
                entry.btn_minus = {
                    x = minus_x,
                    y = card_y + (rh - m.range_btn_h) * 0.5,
                    w = m.range_btn_w,
                    h = m.range_btn_h
                }
            end
            out.rows[slot_idx] = entry
            ry = ry + rh + 4.0
        end
    end

    local estimated_h = (ry - py0) + 6.0 + 32.0
    local panel_h = (oh > 10.0) and oh or estimated_h
    out.panel = {
        x = px0,
        y = py0,
        w = pw,
        h = panel_h
    }
    return out
end

return M
