--- Pure Lua keybind catalog, formatting, and interactive capture state machine.
--- Authoritative UE4SS Key names verified against UE4SS Keybinds mod.

local i18n = require("i18n")

local M = {}

local BINDABLE_KEYS = {
    { id = "F1", label = "F1" },
    { id = "F2", label = "F2" },
    { id = "F3", label = "F3" },
    { id = "F4", label = "F4" },
    { id = "F5", label = "F5" },
    { id = "F6", label = "F6" },
    { id = "F7", label = "F7" },
    { id = "F8", label = "F8" },
    { id = "F9", label = "F9" },
    { id = "F10", label = "F10" },
    { id = "F11", label = "F11" },
    { id = "F12", label = "F12" },
    { id = "INS", label = "Insert" },
    { id = "DEL", label = "Delete" },
    { id = "HOME", label = "Home" },
    { id = "END", label = "End" },
    { id = "PAGE_UP", label = "PageUp" },
    { id = "PAGE_DOWN", label = "PageDown" },
    { id = "PAUSE", label = "Pause" },
    { id = "SCROLL_LOCK", label = "ScrollLock" },
    { id = "TAB", label = "Tab" },
    { id = "NUM_ZERO", label = "Num 0" },
    { id = "NUM_ONE", label = "Num 1" },
    { id = "NUM_TWO", label = "Num 2" },
    { id = "NUM_THREE", label = "Num 3" },
    { id = "NUM_FOUR", label = "Num 4" },
    { id = "NUM_FIVE", label = "Num 5" },
    { id = "NUM_SIX", label = "Num 6" },
    { id = "NUM_SEVEN", label = "Num 7" },
    { id = "NUM_EIGHT", label = "Num 8" },
    { id = "NUM_NINE", label = "Num 9" },
    { id = "MULTIPLY", label = "Num *" },
    { id = "ADD", label = "Num +" },
    { id = "SUBTRACT", label = "Num -" },
    { id = "DIVIDE", label = "Num /" },
    { id = "ZERO", label = "0" },
    { id = "ONE", label = "1" },
    { id = "TWO", label = "2" },
    { id = "THREE", label = "3" },
    { id = "FOUR", label = "4" },
    { id = "FIVE", label = "5" },
    { id = "SIX", label = "6" },
    { id = "SEVEN", label = "7" },
    { id = "EIGHT", label = "8" },
    { id = "NINE", label = "9" },
    { id = "A", label = "A" },
    { id = "B", label = "B" },
    { id = "C", label = "C" },
    { id = "D", label = "D" },
    { id = "F", label = "F" },
    { id = "G", label = "G" },
    { id = "H", label = "H" },
    { id = "I", label = "I" },
    { id = "J", label = "J" },
    { id = "K", label = "K" },
    { id = "L", label = "L" },
    { id = "M", label = "M" },
    { id = "N", label = "N" },
    { id = "O", label = "O" },
    { id = "P", label = "P" },
    { id = "R", label = "R" },
    { id = "S", label = "S" },
    { id = "T", label = "T" },
    { id = "U", label = "U" },
    { id = "V", label = "V" },
    { id = "W", label = "W" },
    { id = "X", label = "X" },
    { id = "Y", label = "Y" },
    { id = "Z", label = "Z" }
}

local LABEL_BY_ID = {}
for _, entry in ipairs(BINDABLE_KEYS) do
    LABEL_BY_ID[entry.id] = entry.label
end

M.BINDABLE_KEYS = BINDABLE_KEYS

--- Check whether a UE4SS Key identifier is valid for user shortcut assignment.
---@param key_id any
---@return boolean
function M.is_bindable(key_id)
    return type(key_id) == "string" and LABEL_BY_ID[key_id] ~= nil
end

--- Convert a UE4SS Key identifier to a concise UI display label.
---@param key_id string|nil
---@return string
function M.format_key(key_id)
    if type(key_id) ~= "string" or key_id == "" then
        return i18n.t("common.none")
    end
    return LABEL_BY_ID[key_id] or key_id
end

--- Create a stateful interactive keybind manager bound to `view_config`.
---@param view_config table Shared persistent menu config
---@param on_change function|nil Callback(should_save: boolean) triggered on state changes
---@return table Keybind manager instance
function M.create(view_config, on_change)
    local kb = {
        capturing_target = nil,
        status_key = nil,
        status_arg = nil
    }

    local function notify(should_save)
        if on_change then
            on_change(should_save == true)
        end
    end

    local function set_status(key, arg)
        kb.status_key = key
        kb.status_arg = arg
    end

    --- Return true while waiting for a key press.
    ---@return boolean
    function kb.is_capturing()
        return kb.capturing_target ~= nil
    end

    --- Return the target field currently capturing ("toggle_key", "glasses_key", or nil).
    ---@return string|nil
    function kb.get_capturing_target()
        return kb.capturing_target
    end

    --- Return the current localized status hint or feedback message for the Settings status bar.
    ---@return string
    function kb.get_status_message()
        if not kb.status_key then
            return ""
        end
        if kb.status_arg ~= nil then
            return i18n.t(kb.status_key, M.format_key(kb.status_arg))
        end
        return i18n.t(kb.status_key)
    end

    --- Clear any transient status message.
    function kb.clear_status()
        kb.status_key = nil
        kb.status_arg = nil
    end

    --- Enter interactive capture mode for "toggle_key" or "glasses_key".
    ---@param target string
    ---@return boolean
    function kb.start_capture(target)
        if target ~= "toggle_key" and target ~= "glasses_key" then
            return false
        end
        if kb.capturing_target == target then
            return kb.cancel_capture(false)
        end
        kb.capturing_target = target
        if target == "glasses_key" then
            set_status("keybind.capture_glasses", nil)
        else
            set_status("keybind.capture_menu", nil)
        end
        notify(false)
        return true
    end

    --- Exit capture mode without modifying saved keybinds.
    ---@param silent boolean|nil If true, suppresses cancellation status text
    ---@return boolean True if capture was active
    function kb.cancel_capture(silent)
        if not kb.capturing_target then
            if silent then
                kb.clear_status()
            end
            return false
        end
        kb.capturing_target = nil
        if silent then
            kb.clear_status()
        else
            set_status("keybind.canceled", nil)
        end
        notify(false)
        return true
    end

    --- Process a pressed key during capture mode.
    ---@param key_id string UE4SS Key identifier (e.g., "F9", "ESCAPE", "BACKSPACE")
    ---@return boolean True if the key was consumed by capture mode
    function kb.handle_capture_key(key_id)
        local target = kb.capturing_target
        if not target then
            return false
        end
        if key_id == "ESCAPE" then
            kb.cancel_capture(false)
            return true
        end
        if key_id == "BACKSPACE" then
            kb.capturing_target = nil
            if target == "glasses_key" then
                view_config.glasses_key = ""
                set_status("keybind.glasses_cleared", nil)
                notify(true)
            else
                set_status("keybind.menu_required", nil)
                notify(false)
            end
            return true
        end
        if not M.is_bindable(key_id) then
            return false
        end

        local other = (target == "toggle_key") and "glasses_key" or "toggle_key"
        local prev_self = view_config[target] or ""
        if view_config[other] == key_id then
            if other == "toggle_key" and prev_self == "" then
                kb.capturing_target = nil
                set_status("keybind.in_use_menu", nil)
                notify(false)
                return true
            end
            view_config[other] = prev_self
            view_config[target] = key_id
            kb.capturing_target = nil
            set_status("keybind.swapped", key_id)
            notify(true)
            return true
        end

        view_config[target] = key_id
        kb.capturing_target = nil
        set_status("keybind.assigned", key_id)
        notify(true)
        return true
    end

    --- Return the display text for a shortcut setting row.
    ---@param target string "toggle_key" or "glasses_key"
    ---@return string
    function kb.get_display_value(target)
        if kb.capturing_target == target then
            return i18n.t("keybind.press_prompt")
        end
        return M.format_key(view_config[target])
    end

    return kb
end

return M
