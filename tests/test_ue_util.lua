--- Unit tests for ue_util.lua game-thread timer helpers and fallbacks.

local ue_util = require("ue_util")

local function with_globals(overrides, fn)
    local saved = {}
    for k, v in pairs(overrides) do
        saved[k] = _G[k]
        if v == false then
            _G[k] = nil
        else
            _G[k] = v
        end
    end
    local ok, err = pcall(fn)
    for k, _ in pairs(overrides) do
        _G[k] = saved[k]
    end
    if not ok then
        error(err, 2)
    end
end

-- 1. run_in_game_thread_delayed prefers ExecuteInGameThreadWithDelay
do
    local calls = { egt_delay = 0, ewd = 0, egt = 0, body = 0 }
    with_globals({
        ExecuteInGameThreadWithDelay = function(ms, cb)
            calls.egt_delay = calls.egt_delay + 1
            _G.T.assert_eq(ms, 1500, "passes delay_ms to ExecuteInGameThreadWithDelay")
            cb()
            return 42
        end,
        ExecuteWithDelay = function()
            calls.ewd = calls.ewd + 1
        end,
        ExecuteInGameThread = function()
            calls.egt = calls.egt + 1
        end
    }, function()
        local handle, backend = ue_util.run_in_game_thread_delayed(1500, "test_pref", function()
            calls.body = calls.body + 1
        end)
        _G.T.assert_eq(handle, 42, "returns handle from ExecuteInGameThreadWithDelay")
        _G.T.assert_eq(backend, "ExecuteInGameThreadWithDelay", "backend is ExecuteInGameThreadWithDelay")
        _G.T.assert_eq(calls.egt_delay, 1, "called ExecuteInGameThreadWithDelay once")
        _G.T.assert_eq(calls.ewd, 0, "did not call ExecuteWithDelay")
        _G.T.assert_eq(calls.egt, 0, "did not call ExecuteInGameThread")
        _G.T.assert_eq(calls.body, 1, "callback executed once")
    end)
end

-- 2. run_in_game_thread_delayed falls back to ExecuteWithDelay -> ExecuteInGameThread
do
    local calls = { ewd = 0, egt = 0, body = 0 }
    with_globals({
        ExecuteInGameThreadWithDelay = false,
        ExecuteWithDelay = function(ms, cb)
            calls.ewd = calls.ewd + 1
            _G.T.assert_eq(ms, 500, "passes delay_ms to ExecuteWithDelay fallback")
            cb()
            return 99
        end,
        ExecuteInGameThread = function(cb)
            calls.egt = calls.egt + 1
            cb()
        end
    }, function()
        local handle, backend = ue_util.run_in_game_thread_delayed(500, "test_fb", function()
            calls.body = calls.body + 1
        end)
        _G.T.assert_eq(handle, 99, "returns ExecuteWithDelay handle")
        _G.T.assert_eq(backend, "ExecuteWithDelay", "backend is ExecuteWithDelay")
        _G.T.assert_eq(calls.ewd, 1, "called ExecuteWithDelay")
        _G.T.assert_eq(calls.egt, 1, "wrapped fallback in ExecuteInGameThread")
        _G.T.assert_eq(calls.body, 1, "fallback callback executed once")
    end)
end

-- 3. run_in_game_thread_delayed runs synchronously if no delay API exists
do
    local ran = 0
    with_globals({
        ExecuteInGameThreadWithDelay = false,
        ExecuteWithDelay = false,
        ExecuteInGameThread = false
    }, function()
        local handle, backend = ue_util.run_in_game_thread_delayed(250, "test_sync", function()
            ran = ran + 1
        end)
        _G.T.assert_eq(handle, nil, "sync fallback returns nil handle")
        _G.T.assert_eq(backend, "sync", "sync fallback backend is sync")
        _G.T.assert_eq(ran, 1, "sync fallback executes callback immediately")
    end)
end

-- 4. loop_in_game_thread prefers LoopInGameThreadWithDelay and guards re-entrancy
do
    local calls = { loop_gt = 0, loop_async = 0, egt = 0, body = 0 }
    local captured_cb = nil
    with_globals({
        LoopInGameThreadWithDelay = function(ms, cb)
            calls.loop_gt = calls.loop_gt + 1
            _G.T.assert_eq(ms, 20, "passes interval to LoopInGameThreadWithDelay")
            captured_cb = cb
            return 77
        end,
        LoopAsync = function()
            calls.loop_async = calls.loop_async + 1
        end,
        ExecuteInGameThread = function()
            calls.egt = calls.egt + 1
        end
    }, function()
        local handle, backend = ue_util.loop_in_game_thread(20, "test_loop", function()
            calls.body = calls.body + 1
            if calls.body == 1 then
                -- Simulate re-entrant invocation while in_flight == true
                captured_cb()
            end
        end)
        _G.T.assert_eq(handle, 77, "returns handle from LoopInGameThreadWithDelay")
        _G.T.assert_eq(backend, "LoopInGameThreadWithDelay", "backend is LoopInGameThreadWithDelay")
        _G.T.assert_eq(calls.loop_gt, 1, "registered LoopInGameThreadWithDelay once")
        _G.T.assert_eq(calls.loop_async, 0, "did not call LoopAsync")
        captured_cb()
        _G.T.assert_eq(calls.body, 1, "re-entrant tick suppressed while in_flight")
        captured_cb()
        _G.T.assert_eq(calls.body, 2, "subsequent tick runs after first finishes")
        _G.T.assert_eq(calls.egt, 0, "did not call ExecuteInGameThread")
    end)
end

-- 5. loop_in_game_thread falls back to LoopAsync -> ExecuteInGameThread when absent
do
    local calls = { loop_async = 0, egt = 0, body = 0 }
    local captured_cb = nil
    with_globals({
        LoopInGameThreadWithDelay = false,
        LoopAsync = function(ms, cb)
            calls.loop_async = calls.loop_async + 1
            _G.T.assert_eq(ms, 40, "passes interval to LoopAsync fallback")
            captured_cb = cb
        end,
        ExecuteInGameThread = function(cb)
            calls.egt = calls.egt + 1
            cb()
        end
    }, function()
        local handle, backend = ue_util.loop_in_game_thread(40, "test_loop_fb", function()
            calls.body = calls.body + 1
        end)
        _G.T.assert_eq(handle, nil, "LoopAsync fallback returns nil handle")
        _G.T.assert_eq(backend, "LoopAsync", "backend is LoopAsync")
        local res = captured_cb()
        _G.T.assert_false(res, "LoopAsync wrapper returns false to keep looping")
        _G.T.assert_eq(calls.egt, 1, "LoopAsync fallback dispatches via ExecuteInGameThread")
        _G.T.assert_eq(calls.body, 1, "LoopAsync callback executed")
    end)
end
