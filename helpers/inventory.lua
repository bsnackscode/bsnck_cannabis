-- helpers/inventory.lua
-- ox_inventory wrapper functions (server-only)

local bsnck = require 'helpers.utils'
local M = {}

-- Only run on server
if not IsDuplicityVersion() then
    bsnck.warn('inventory.lua loaded on client; functions will be no-ops')
    function M.addItem() return false end

    function M.removeItem() return false end

    function M.count() return 0 end

    function M.hasItem() return false end

    function M.getItemLabel() return nil end

    function M.canCarry() return false end

    return M
end

-- Verify ox_inventory is available
local hasOxInv = GetResourceState('ox_inventory') == 'started'
if not hasOxInv then
    bsnck.error('ox_inventory not found - inventory functions will fail')
end

--- Add item(s) to a player's inventory
---@param src number Player source
---@param item string Item name
---@param count number Amount to add
---@param metadata table|nil Optional metadata
---@return boolean success
function M.addItem(src, item, count, metadata)
    if not hasOxInv then return false end
    if type(src) ~= 'number' or src <= 0 then return false end
    if type(item) ~= 'string' or item == '' then return false end
    count = tonumber(count) or 1

    local success = exports.ox_inventory:AddItem(src, item, count, metadata)

    if Config.Debug then
        bsnck.debug(('inventory.addItem: src=%d, item=%s, count=%d, success=%s'):format(
            src, item, count, tostring(success)
        ))
    end

    return success ~= false
end

--- Remove item(s) from a player's inventory
---@param src number Player source
---@param item string Item name
---@param count number Amount to remove
---@param metadata table|nil Optional metadata to match
---@param slot number|nil Specific slot to remove from
---@return boolean success
function M.removeItem(src, item, count, metadata, slot)
    if not hasOxInv then return false end
    if type(src) ~= 'number' or src <= 0 then return false end
    if type(item) ~= 'string' or item == '' then return false end
    count = tonumber(count) or 1

    local success = exports.ox_inventory:RemoveItem(src, item, count, metadata, slot)

    if Config.Debug then
        bsnck.debug(('inventory.removeItem: src=%d, item=%s, count=%d, success=%s'):format(
            src, item, count, tostring(success)
        ))
    end

    return success ~= false
end

--- Count how many of an item a player has
---@param src number Player source
---@param item string Item name
---@param metadata table|nil Optional metadata to match
---@return number count
function M.count(src, item, metadata)
    if not hasOxInv then return 0 end
    if type(src) ~= 'number' or src <= 0 then return 0 end
    if type(item) ~= 'string' or item == '' then return 0 end

    local count = exports.ox_inventory:GetItemCount(src, item, metadata)
    return tonumber(count) or 0
end

--- Check if player has at least X of an item
---@param src number Player source
---@param item string Item name
---@param count number Minimum required amount
---@param metadata table|nil Optional metadata to match
---@return boolean hasItem
function M.hasItem(src, item, count, metadata)
    count = tonumber(count) or 1
    local have = M.count(src, item, metadata)
    return have >= count
end

--- Get an item's display label
---@param item string Item name
---@return string|nil label
function M.getItemLabel(item)
    if not hasOxInv then return nil end
    if type(item) ~= 'string' or item == '' then return nil end

    local itemData = exports.ox_inventory:Items(item)
    return itemData and itemData.label or nil
end

--- Check if player can carry additional weight/slots
---@param src number Player source
---@param item string Item name
---@param count number Amount to add
---@param metadata table|nil Optional metadata
---@return boolean canCarry
function M.canCarry(src, item, count, metadata)
    if not hasOxInv then return false end
    if type(src) ~= 'number' or src <= 0 then return false end
    if type(item) ~= 'string' or item == '' then return false end
    count = tonumber(count) or 1

    local canCarry = exports.ox_inventory:CanCarryItem(src, item, count, metadata)
    return canCarry ~= false
end

--- Get item from specific slot
---@param src number Player source
---@param slot number Slot number
---@return table|nil item
function M.getSlot(src, slot)
    if not hasOxInv then return nil end
    if type(src) ~= 'number' or src <= 0 then return nil end
    if type(slot) ~= 'number' then return nil end

    local item = exports.ox_inventory:GetSlot(src, slot)
    return item
end

--- Get all items in player inventory
---@param src number Player source
---@return table|nil items
function M.getInventory(src)
    if not hasOxInv then return nil end
    if type(src) ~= 'number' or src <= 0 then return nil end

    local items = exports.ox_inventory:GetInventoryItems(src)
    return items
end

--- Set item metadata (updates existing item)
---@param src number Player source
---@param slot number Slot number
---@param metadata table New metadata
---@return boolean success
function M.setMetadata(src, slot, metadata)
    if not hasOxInv then return false end
    if type(src) ~= 'number' or src <= 0 then return false end
    if type(slot) ~= 'number' then return false end
    if type(metadata) ~= 'table' then return false end

    local success = exports.ox_inventory:SetMetadata(src, slot, metadata)
    return success ~= false
end

--- Clear/confiscate player inventory
---@param src number Player source
---@return boolean success
function M.clearInventory(src)
    if not hasOxInv then return false end
    if type(src) ~= 'number' or src <= 0 then return false end

    local success = exports.ox_inventory:ClearInventory(src)
    return success ~= false
end

return M
