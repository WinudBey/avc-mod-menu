--- Safe Unreal Engine / UE4SS helper wrappers.
--- Guards all UObject calls against nil/invalid references and thread misuse.

local logger = require("logger")

local M = {}

local cached_pc = nil
local cached_gi = nil

--- Drop cached PlayerController and GameInstance proxies (call on map travel).
function M.invalidate_cache()
    cached_pc = nil
    cached_gi = nil
end

--- Check whether a UE4SS UObject proxy is non-nil and valid.
---@param obj any UE4SS UObject userdata or nil
---@return boolean
function M.is_valid(obj)
    if obj == nil then
        return false
    end
    local ok, res = pcall(function()
        return obj:IsValid()
    end)
    return ok and res == true
end

--- Run a function inside pcall and log any error with a context label.
---@param label string Context label for error logging
---@param fn function Function to execute
---@return boolean, any
function M.safe_call(label, fn)
    local ok, res = pcall(fn)
    if not ok then
        logger.error("safe_call(" .. tostring(label) .. ") failed: " .. tostring(res))
        return false, nil
    end
    return true, res
end

--- Dispatch a callback onto the Unreal Engine game thread when available.
---@param label string Context label
---@param fn function Callback to execute on game thread
function M.run_in_game_thread(label, fn)
    if type(ExecuteInGameThread) == "function" then
        ExecuteInGameThread(function()
            M.safe_call(label, fn)
        end)
    else
        M.safe_call(label, fn)
    end
end

--- Schedule a one-shot callback on the Unreal Engine game thread after `delay_ms`.
--- Prefers UE4SS ExecuteInGameThreadWithDelay to avoid process_simple_actions contention.
---@param delay_ms number Delay in milliseconds
---@param label string Context label for error logging
---@param fn function Callback to execute on game thread
---@return any, string Handle (if any) and backend name
function M.run_in_game_thread_delayed(delay_ms, label, fn)
    if type(ExecuteInGameThreadWithDelay) == "function" then
        local handle = ExecuteInGameThreadWithDelay(delay_ms, function()
            M.safe_call(label, fn)
        end)
        return handle, "ExecuteInGameThreadWithDelay"
    end
    if type(ExecuteWithDelay) == "function" then
        local handle = ExecuteWithDelay(delay_ms, function()
            M.run_in_game_thread(label, fn)
        end)
        return handle, "ExecuteWithDelay"
    end
    M.safe_call(label, fn)
    return nil, "sync"
end

--- Start a repeating game-thread timer with re-entrancy guard.
--- Prefers UE4SS LoopInGameThreadWithDelay (avoids LoopAsync + ExecuteInGameThread races).
---@param delay_ms number Interval in milliseconds
---@param label string Context label for error logging
---@param fn function Callback to run on each tick
---@return any, string Handle (if any) and backend name
function M.loop_in_game_thread(delay_ms, label, fn)
    local in_flight = false
    if type(LoopInGameThreadWithDelay) == "function" then
        local handle = LoopInGameThreadWithDelay(delay_ms, function()
            if in_flight then
                return
            end
            in_flight = true
            M.safe_call(label, fn)
            in_flight = false
        end)
        return handle, "LoopInGameThreadWithDelay"
    end
    if type(LoopAsync) == "function" then
        LoopAsync(delay_ms, function()
            if in_flight then
                return false
            end
            in_flight = true
            M.run_in_game_thread(label, function()
                M.safe_call(label, fn)
                in_flight = false
            end)
            return false
        end)
        return nil, "LoopAsync"
    end
    return nil, "unavailable"
end

--- Locate the first valid local PlayerController (cached until invalid or invalidated).
---@return userdata|nil
function M.find_player_controller()
    if M.is_valid(cached_pc) then
        return cached_pc
    end
    cached_pc = nil
    if type(FindAllOf) == "function" then
        local ok, list = pcall(FindAllOf, "PlayerController")
        if ok and type(list) == "table" then
            for _, pc in ipairs(list) do
                if M.is_valid(pc) then
                    local ok_local, is_local = pcall(function()
                        if pc.IsLocalController then
                            return pc:IsLocalController()
                        end
                        return true
                    end)
                    if ok_local and is_local then
                        cached_pc = pc
                        return pc
                    end
                end
            end
            for _, pc in ipairs(list) do
                if M.is_valid(pc) then
                    cached_pc = pc
                    return pc
                end
            end
        end
    end
    if type(FindFirstOf) == "function" then
        local ok, pc = pcall(FindFirstOf, "PlayerController")
        if ok and M.is_valid(pc) then
            cached_pc = pc
            return pc
        end
    end
    return nil
end

--- Locate the active GameInstance (cached until invalid or invalidated).
---@return userdata|nil
function M.find_game_instance()
    if M.is_valid(cached_gi) then
        return cached_gi
    end
    cached_gi = nil
    if type(FindFirstOf) == "function" then
        local ok, gi = pcall(FindFirstOf, "GameInstance")
        if ok and M.is_valid(gi) then
            cached_gi = gi
            return gi
        end
    end
    return nil
end

return M
