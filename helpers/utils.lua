-- ===========================================================================
-- bsnck_utils | Shared Utility Functions
-- Author: Barsnack
-- Description: Logging, validation, and small helpers (no raw print)
-- ===========================================================================

local M = {}

-- Helper: prefix logs with current resource name
local function prefix()
    local name = (GetCurrentResourceName and GetCurrentResourceName()) or 'resource'
    return ('[%s]'):format(name)
end

-- Unified log output (prefers ox_lib if present)

local function out(level, ...)
    local msg = table.concat({ ... }, ' ')
    local pfx = prefix()

    -- ox_lib case: lib.print.<level>(string)
    if lib and type(lib.print) == 'table' then
        local printer =
            (level == 'debug' and lib.print.debug)
            or (level == 'info' and lib.print.info)
            or (level == 'warn' and lib.print.warn)
            or (level == 'error' and lib.print.error)
            or lib.print.info

        -- ox_lib print functions expect a single string
        printer(("%s %s"):format(pfx, msg))
        return
    end

    -- Fallback: Citizen.Trace
    Citizen.Trace(("%s [%s] %s\n"):format(pfx, level, msg))
end


-- ╔══════════════════════════════════════════════════════════════════════╗
-- ║ 🧰 Logging helpers                                                   ║
-- ╚══════════════════════════════════════════════════════════════════════╝

function M.debug(...)
    if Config and Config.Debug then out('debug', ...) end
end

function M.info(...)
    out('info', ...)
end

function M.warn(...)
    out('warn', ...)
end

function M.error(...)
    out('error', ...)
end

-- ╔══════════════════════════════════════════════════════════════════════╗
-- ║ 🧩 General small utilities                                           ║
-- ╚══════════════════════════════════════════════════════════════════════╝

--- Clamp a number between min and max
---@param v number
---@param min number
---@param max number
---@return number
function M.clamp(v, min, max)
    if v < min then return min end
    if v > max then return max end
    return v
end

--- Check if another resource is currently running
---@param name string
---@return boolean
function M.hasResource(name)
    if not name or name == '' then return false end
    local state = GetResourceState(name)
    return state == 'started' or state == 'starting'
end

-- ╔══════════════════════════════════════════════════════════════════════╗
-- ║ 🌱 Cannabis System Utilities (NEW)                                   ║
-- ╚══════════════════════════════════════════════════════════════════════╝

--- Calculate growth stage from growth percentage
---@param growth number Growth percentage (0-100)
---@param stageBreaks table Stage breakpoints from config (e.g., {33, 66})
---@return number stage Stage number (1, 2, or 3)
function M.calculateGrowthStage(growth, stageBreaks)
    if not stageBreaks or #stageBreaks < 2 then
        -- Fallback to default breakpoints if not provided
        stageBreaks = { 33, 66 }
    end

    if growth < stageBreaks[1] then
        return 1 -- Seedling
    elseif growth < stageBreaks[2] then
        return 2 -- Vegetative
    else
        return 3 -- Flowering
    end
end

--- Get stage name from stage number
---@param stage number Stage number (1-3)
---@return string stageName Human-readable stage name
function M.getStageName(stage)
    local Constants = require 'helpers.constants'
    return Constants.StageNames[stage] or 'Unknown'
end

--- Clamp a value to 0-100 range (for percentages)
---@param value number Value to clamp
---@return number clamped Value clamped between 0 and 100
function M.clampPercent(value)
    return M.clamp(value, 0, 100)
end

--- Round a decimal value to specified number of places
---@param value number Value to round
---@param places number Number of decimal places (default: 2)
---@return number rounded Rounded value
function M.roundDecimal(value, places)
    places = places or 2
    local multiplier = 10 ^ places
    return math.floor(value * multiplier + 0.5) / multiplier
end

--- Parse JSON coordinate string to table
---@param jsonString string JSON string containing coords
---@return table|nil coords {x, y, z, heading} or nil on error
function M.parseCoords(jsonString)
    if type(jsonString) ~= 'string' or jsonString == '' then
        return nil
    end

    local success, coords = pcall(json.decode, jsonString)
    if not success or type(coords) ~= 'table' then
        return nil
    end

    return coords
end

--- Convert coordinate table to JSON string
---@param coords table Coordinate table {x, y, z, heading}
---@return string|nil json JSON string or nil on error
function M.stringifyCoords(coords)
    if type(coords) ~= 'table' then
        return nil
    end

    local success, jsonString = pcall(json.encode, coords)
    if not success then
        return nil
    end

    return jsonString
end

return M
