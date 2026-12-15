--- Logger module for AVCModMenu.
--- Writes formatted DEBUG/INFO/WARN/ERROR lines to a file cleared on startup
--- and mirrors output to print() for the UE4SS console.

local M = {}

M.LEVELS = {
    DEBUG = 1,
    INFO  = 2,
    WARN  = 3,
    ERROR = 4
}

local LEVEL_NAMES = {
    [1] = "DEBUG",
    [2] = "INFO",
    [3] = "WARN",
    [4] = "ERROR"
}

--- Resolve the mod root directory from the running script path.
---@return string|nil Directory path ending without slash, or nil if unavailable.
function M.detect_mod_dir()
    if not debug or not debug.getinfo then
        return nil
    end
    local info = debug.getinfo(1, "S")
    if not info or not info.source then
        return nil
    end
    local src = info.source
    if string.sub(src, 1, 1) == "@" then
        src = string.sub(src, 2)
    end
    src = string.gsub(src, "\\", "/")
    -- Expected: .../AVCModMenu/Scripts/logger.lua -> .../AVCModMenu
    local scripts_dir = string.match(src, "^(.*)/[^/]+$")
    if not scripts_dir then
        return nil
    end
    local mod_dir = string.match(scripts_dir, "^(.*)/[^/]+$")
    return mod_dir or scripts_dir
end

--- Create a new logger instance.
---@param opts table|nil Configuration table: { path, level, writer, printer, time_fn }
---@return table Logger instance
function M.create(opts)
    opts = opts or {}
    local self = {
        level = opts.level or M.LEVELS.DEBUG,
        path = opts.path,
        writer = opts.writer,
        owns_writer = false,
        printer = opts.printer or print,
        time_fn = opts.time_fn or os.date
    }

    if not self.writer and self.path and io and io.open then
        -- Open with "w" on startup so previous run logs are cleared automatically.
        local fh, err = io.open(self.path, "w")
        if fh then
            self.writer = fh
            self.owns_writer = true
        elseif self.printer then
            self.printer("[AVCModMenu][WARN] Failed to open log file '" .. tostring(self.path) .. "': " .. tostring(err))
        end
    end

    --- Format a log line with timestamp and level tag.
    ---@param lvl number Numeric log level
    ---@param msg string Message body
    ---@return string Formatted line
    function self.format(lvl, msg)
        local ts = "00:00:00"
        if self.time_fn then
            local ok, res = pcall(self.time_fn, "%H:%M:%S")
            if ok and type(res) == "string" then
                ts = res
            end
        end
        local name = LEVEL_NAMES[lvl] or "INFO"
        return string.format("[%s][%s] %s", ts, name, tostring(msg))
    end

    --- Write a message if its level is >= configured threshold.
    ---@param lvl number Numeric log level
    ---@param msg string Message body
    function self.log(lvl, msg)
        if lvl < self.level then
            return
        end
        local line = self.format(lvl, msg)
        if self.writer then
            pcall(function()
                self.writer:write(line .. "\n")
                if self.writer.flush then
                    self.writer:flush()
                end
            end)
        end
        if self.printer then
            pcall(self.printer, "[AVCModMenu] " .. line)
        end
    end

    ---@param msg string
    function self.debug(msg) self.log(M.LEVELS.DEBUG, msg) end
    ---@param msg string
    function self.info(msg)  self.log(M.LEVELS.INFO, msg)  end
    ---@param msg string
    function self.warn(msg)  self.log(M.LEVELS.WARN, msg)  end
    ---@param msg string
    function self.error(msg) self.log(M.LEVELS.ERROR, msg) end

    --- Close owned file handle if open.
    function self.close()
        if self.owns_writer and self.writer and self.writer.close then
            pcall(function() self.writer:close() end)
            self.writer = nil
            self.owns_writer = false
        end
    end

    return self
end

local default_logger = M.create({ level = M.LEVELS.DEBUG })

--- Initialize the shared module-level logger.
---@param mod_dir string|nil Base directory for ModMenu.log
---@param level number|nil Minimum log level (defaults to DEBUG)
---@return table Shared logger instance
function M.init(mod_dir, level)
    default_logger.close()
    local dir = mod_dir or M.detect_mod_dir()
    local log_path = dir and (dir .. "/ModMenu.log") or "ModMenu.log"
    default_logger = M.create({
        path = log_path,
        level = level or M.LEVELS.DEBUG
    })
    default_logger.info("Logger initialized at: " .. tostring(log_path))
    return default_logger
end

---@return table
function M.get()
    return default_logger
end

---@param msg string
function M.debug(msg) default_logger.debug(msg) end
---@param msg string
function M.info(msg)  default_logger.info(msg)  end
---@param msg string
function M.warn(msg)  default_logger.warn(msg)  end
---@param msg string
function M.error(msg) default_logger.error(msg) end

return M
