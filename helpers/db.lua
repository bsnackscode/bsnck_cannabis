-- helpers/db.lua
-- oxmysql wrapper functions (server-only)

local bsnck = require 'helpers.utils'
local M = {}

-- Only run on server
if not IsDuplicityVersion() then
    bsnck.warn('db.lua loaded on client; functions will be no-ops')
    function M.query() return nil end

    function M.execute() return false end

    function M.fetch() return nil end

    function M.insert() return nil end

    function M.update() return false end

    function M.transaction() return false end

    return M
end

-- Verify oxmysql is available
local hasMySQL = GetResourceState('oxmysql') == 'started'
if not hasMySQL then
    bsnck.warn('oxmysql not found - database functions will fail.')
end

--- Execute a query that returns rows (SELECT)
---@param query string SQL query
---@param params table|nil Query parameters
---@return table|nil rows
function M.query(query, params)
    if not hasMySQL then
        bsnck.error('db.query failed: oxmysql not available')
        return nil
    end

    local success, result = pcall(function()
        return exports.oxmysql:executeSync(query, params or {})
    end)

    if not success then
        bsnck.error(('db.query failed: %s'):format(tostring(result)))
        return nil
    end

    if Config.Debug then
        bsnck.debug(('db.query: returned %d rows'):format(result and #result or 0))
    end

    return result
end

--- Execute a query that doesn't return rows (INSERT, UPDATE, DELETE)
---@param query string SQL query
---@param params table|nil Query parameters
---@return boolean success
---@return number|nil affectedRows or insertId
function M.execute(query, params)
    if not hasMySQL then
        bsnck.error('db.execute failed: oxmysql not available')
        return false, nil
    end

    local success, result = pcall(function()
        return exports.oxmysql:executeSync(query, params or {})
    end)

    if not success then
        bsnck.error(('db.execute failed: %s'):format(tostring(result)))
        return false, nil
    end

    if Config.Debug then
        local resultStr = type(result) == 'table' and 'table' or tostring(result)
        bsnck.debug(('db.execute: result=%s'):format(resultStr))
    end

    return true, result
end

--- Fetch a single row (SELECT with LIMIT 1 or expecting one result)
---@param query string SQL query
---@param params table|nil Query parameters
---@return table|nil row
function M.fetch(query, params)
    if not hasMySQL then
        bsnck.error('db.fetch failed: oxmysql not available')
        return nil
    end

    local success, result = pcall(function()
        return exports.oxmysql:fetchSync(query, params or {})
    end)

    if not success then
        bsnck.error(('db.fetch failed: %s'):format(tostring(result)))
        return nil
    end

    -- fetchSync returns an array, get first result
    if result and #result > 0 then
        if Config.Debug then
            bsnck.debug('db.fetch: returned row')
        end
        return result[1]
    end

    if Config.Debug then
        bsnck.debug('db.fetch: returned nil')
    end

    return nil
end

--- Insert a row and return the insert ID
---@param query string SQL INSERT query
---@param params table|nil Query parameters
---@return number|nil insertId
function M.insert(query, params)
    if not hasMySQL then
        bsnck.error('db.insert failed: oxmysql not available')
        return nil
    end

    local success, result = pcall(function()
        return exports.oxmysql:insertSync(query, params or {})
    end)

    if not success then
        bsnck.error(('db.insert failed: %s'):format(tostring(result)))
        return nil
    end

    if Config.Debug then
        bsnck.debug(('db.insert: insertId=%s'):format(tostring(result)))
    end

    return result
end

--- Update rows and return affected count
---@param query string SQL UPDATE query
---@param params table|nil Query parameters
---@return number|nil affectedRows
function M.update(query, params)
    if not hasMySQL then
        bsnck.error('db.update failed: oxmysql not available')
        return nil
    end

    local success, result = pcall(function()
        return exports.oxmysql:updateSync(query, params or {})
    end)

    if not success then
        bsnck.error(('db.update failed: %s'):format(tostring(result)))
        return nil
    end

    if Config.Debug then
        bsnck.debug(('db.update: affected %d rows'):format(result or 0))
    end

    return result
end

--- Execute a scalar query (single value like COUNT, SUM, etc.)
---@param query string SQL query
---@param params table|nil Query parameters
---@return any|nil value
function M.scalar(query, params)
    if not hasMySQL then
        bsnck.error('db.scalar failed: oxmysql not available')
        return nil
    end

    local success, result = pcall(function()
        return exports.oxmysql:scalarSync(query, params or {})
    end)

    if not success then
        bsnck.error(('db.scalar failed: %s'):format(tostring(result)))
        return nil
    end

    if Config.Debug then
        bsnck.debug(('db.scalar: returned %s'):format(tostring(result)))
    end

    return result
end

--- Execute multiple queries in a transaction
---@param queries table Array of {query = string, parameters = table}
---@return boolean success
function M.transaction(queries)
    if not hasMySQL then
        bsnck.error('db.transaction failed: oxmysql not available')
        return false
    end

    if type(queries) ~= 'table' or #queries == 0 then
        bsnck.error('db.transaction: queries must be a non-empty array')
        return false
    end

    local success, result = pcall(function()
        return exports.oxmysql:transactionSync(queries)
    end)

    if not success then
        bsnck.error(('db.transaction failed: %s'):format(tostring(result)))
        return false
    end

    if Config.Debug then
        bsnck.debug(('db.transaction: completed %d queries'):format(#queries))
    end

    return result
end

--- Check if a table exists in the database
---@param tableName string Table name to check
---@return boolean exists
function M.tableExists(tableName)
    if not hasMySQL then return false end

    local result = M.scalar([[
        SELECT COUNT(*)
        FROM information_schema.tables
        WHERE table_schema = DATABASE()
        AND table_name = ?
    ]], { tableName })

    return tonumber(result) and tonumber(result) > 0 or false
end

--- Get the current database name
---@return string|nil databaseName
function M.getDatabaseName()
    if not hasMySQL then return nil end
    return M.scalar('SELECT DATABASE()')
end

return M
