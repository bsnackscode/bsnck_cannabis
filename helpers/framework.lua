local bsnck = require('helpers.utils')

local M = {}

-- Hard-configured target; we stay quiet here and let server/main do the hard fail.
local FW_NAME = (Config and Config.Framework) or 'qbox'
if FW_NAME ~= 'qbox' then
    if Config.Debug then
        bsnck.debug(('framework.lua: Unsupported framework "%s" (expected "qbox")'):format(tostring(FW_NAME)))
    end
    function M.name() return tostring(FW_NAME) end

    function M.core() return nil end

    function M.coreResource() return nil end

    function M.getPlayer(_) return nil end

    function M.getIdentifier(_) return nil end

    return M
end

-- Preferred resource candidates (export order matters)
local candidates = { 'qb-core', 'qbx_core' }
-- Try known export function names in order (covers qb-core and some Qbox forks)
local exportFns = { 'GetCoreObject', 'GetQBCoreObject', 'GetQBCore', 'GetCore' }

local core, coreResName

local function tryExport(res, fn)
    local ok, obj = pcall(function()
        return (exports[res] and type(exports[res][fn]) == 'function') and exports[res][fn]() or nil
    end)
    return ok and obj or nil
end

local function getViaExports()
    for _, res in ipairs(candidates) do
        local state = GetResourceState(res)
        if Config.Debug then bsnck.debug(('framework: candidate "%s" state=%s'):format(res, state)) end
        if state == 'started' then
            for _, fn in ipairs(exportFns) do
                local obj = tryExport(res, fn)
                if obj then
                    if Config.Debug then bsnck.debug(('framework: acquired Core via %s.%s()'):format(res, fn)) end
                    coreResName = res
                    return obj
                end
            end
        end
    end
    return nil
end

-- Legacy event fallbacks (quiet). Some stacks still trigger these.
local function getViaEvents()
    local obj
    pcall(function() TriggerEvent('QBCore:GetObject', function(o) obj = o end) end)
    if obj then
        if Config.Debug then bsnck.debug('framework: acquired Core via event QBCore:GetObject') end
        return obj
    end
    pcall(function() TriggerEvent('QBCore:GetCoreObject', function(o) obj = o end) end)
    if obj then
        if Config.Debug then bsnck.debug('framework: acquired Core via event QBCore:GetCoreObject') end
        return obj
    end
    pcall(function() TriggerEvent('QBCore:Server:GetObject', function(o) obj = o end) end)
    if obj then
        if Config.Debug then bsnck.debug('framework: acquired Core via event QBCore:Server:GetObject') end
        return obj
    end
    return nil
end

local function resolveCore()
    return getViaExports() or getViaEvents() or nil
end

core = resolveCore()

function M.name()
    return 'qbox'
end

function M.core()
    return core
end

function M.coreResource()
    return coreResName
end

function M.getPlayer(src)
    if not IsDuplicityVersion() then return nil end
    if not core or not core.Functions or not core.Functions.GetPlayer then return nil end
    local ok, player = pcall(function() return core.Functions.GetPlayer(tonumber(src)) end)
    return ok and player or nil
end

function M.getIdentifier(player)
    if not player then return nil end
    local pd = player.PlayerData
    return (pd and pd.citizenid) or nil
end

return M
