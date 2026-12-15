--- Unit tests for logger.lua

local logger = require("logger")

local function make_fake_writer()
    local buf = {}
    local flushed = 0
    return {
        write = function(_, s)
            table.insert(buf, s)
        end,
        flush = function()
            flushed = flushed + 1
        end,
        get_text = function()
            return table.concat(buf, "")
        end,
        get_lines = function()
            return buf
        end,
        get_flushed = function()
            return flushed
        end
    }
end

-- Test level filtering and formatting
do
    local fw = make_fake_writer()
    local printed = {}
    local log = logger.create({
        level = logger.LEVELS.WARN,
        writer = fw,
        printer = function(s) table.insert(printed, s) end,
        time_fn = function() return "12:34:56" end
    })

    log.debug("hidden debug")
    log.info("hidden info")
    log.warn("visible warn")
    log.error("visible error")

    local lines = fw.get_lines()
    _G.T.assert_eq(#lines, 2, "only WARN and ERROR logged when threshold is WARN")
    _G.T.assert_eq(fw.get_flushed(), 2, "flush called for every written log line")
    _G.T.assert_match(lines[1], "^%[12:34:56%]%[WARN%] visible warn\n$", "WARN format check")
    _G.T.assert_match(lines[2], "^%[12:34:56%]%[ERROR%] visible error\n$", "ERROR format check")
    _G.T.assert_eq(#printed, 2, "printer also received 2 lines")
end

-- Test DEBUG threshold logs everything
do
    local fw = make_fake_writer()
    local log = logger.create({
        level = logger.LEVELS.DEBUG,
        writer = fw,
        printer = function() end,
        time_fn = function() return "01:02:03" end
    })
    log.debug("d1")
    log.info("i1")
    _G.T.assert_eq(#fw.get_lines(), 2, "DEBUG threshold writes debug and info")
    _G.T.assert_match(fw.get_lines()[1], "^%[01:02:03%]%[DEBUG%] d1\n$", "DEBUG tag check")
end
