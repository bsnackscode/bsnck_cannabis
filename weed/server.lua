-- weed/server.lua
-- Cannabis growing system - Server-side logic (v2 - Clean Schema)

local bsnck = require 'helpers.utils'
local player = require 'helpers.player'
local db = require 'helpers.db'
local Constants = require 'helpers.constants'

local Weed = {}

-- ============================================================================
-- RATE LIMITING SYSTEM (Prevent Spam/Exploits)
-- ============================================================================

-- Action cooldowns (in seconds)
local ACTION_COOLDOWNS = {
    water = 2,      -- 2 seconds between watering
    feed = 2,       -- 2 seconds between feeding
    harvest = 3,    -- 3 seconds between harvests
    destroy = 2,    -- 2 seconds between destroys
    lst = 3,        -- 3 seconds between LST applications
    trellis = 3,    -- 3 seconds between trellis applications
    fim = 3,        -- 3 seconds between FIM applications
    plant = 3,      -- 3 seconds between planting seeds
}

-- Tracks last action time for each player
local actionCooldowns = {}

--- Check if player can perform action (cooldown check)
---@param src number Player source
---@param action string Action name (water, feed, harvest, etc.)
---@param customCooldown number|nil Optional custom cooldown time in seconds
---@return boolean canPerform
---@return number|nil remainingCooldown Remaining cooldown time in seconds (if on cooldown)
local function checkCooldown(src, action, customCooldown)
    local cooldownTime = customCooldown or ACTION_COOLDOWNS[action] or 2
    local key = ('%d_%s'):format(src, action)
    local now = os.time()

    if actionCooldowns[key] then
        local elapsed = now - actionCooldowns[key]
        if elapsed < cooldownTime then
            local remaining = cooldownTime - elapsed
            if Config.Debug then
                bsnck.debug(('Cooldown active for src=%d, action=%s, remaining=%.1fs'):format(src, action, remaining))
            end
            return false, remaining
        end
    end

    -- Set cooldown
    actionCooldowns[key] = now
    return true
end

-- ============================================================================
-- PLAYER PROGRESSION SYSTEM (Level & XP)
-- ============================================================================

--- Get player's cannabis data (level & XP)
---@param src number Player source
---@return table|nil data { level, xp, citizenid }
function Weed.getPlayerData(src)
    local citizenid = player.id(src)
    if not citizenid or citizenid:sub(1, 4) == 'src:' then
        bsnck.warn(('Weed.getPlayerData: invalid citizenid for source %d'):format(src))
        return nil
    end

    local result = db.fetch([[
        SELECT level, xp, citizenid, strain_mastery
        FROM bsnck_cannabis_player_data
        WHERE citizenid = ?
    ]], { citizenid })

    if result then
        if Config.Debug then
            bsnck.debug(('Weed.getPlayerData: %s - Level %d, XP %d'):format(citizenid, result.level, result.xp))
        end
        -- Parse strain_mastery JSON if exists
        if result.strain_mastery then
            result.strain_mastery = json.decode(result.strain_mastery)
        else
            result.strain_mastery = {}
        end
        return result
    end

    -- Player doesn't exist, create default entry
    if Config.Debug then
        bsnck.debug(('Weed.getPlayerData: creating new entry for %s'):format(citizenid))
    end

    db.execute([[
        INSERT INTO bsnck_cannabis_player_data (citizenid, level, xp, strain_mastery)
        VALUES (?, 1, 0, '{}')
    ]], { citizenid })

    return { citizenid = citizenid, level = 1, xp = 0, strain_mastery = {} }
end

--- Get player's current level
---@param src number Player source
---@return number level
function Weed.getLevel(src)
    local data = Weed.getPlayerData(src)
    return data and data.level or 1
end

--- Get player's current XP
---@param src number Player source
---@return number xp
function Weed.getXP(src)
    local data = Weed.getPlayerData(src)
    return data and data.xp or 0
end

--- Add XP to player and handle level ups
---@param src number Player source
---@param amount number XP to add
---@return boolean success
---@return number|nil newLevel (if leveled up)
function Weed.addXP(src, amount)
    amount = tonumber(amount) or 0
    if amount <= 0 then return false end

    local data = Weed.getPlayerData(src)
    if not data then return false end

    local citizenid = data.citizenid
    local currentLevel = data.level
    local currentXP = data.xp
    local newXP = currentXP + amount

    -- Check for level up
    local newLevel = currentLevel
    local leveledUp = false

    for lvl = currentLevel + 1, Config.Weed.levels and 10 or 10 do
        local requirement = Config.Weed.levels and Config.Weed.levels[lvl] and Config.Weed.levels[lvl].xp or 99999
        if newXP >= requirement then
            newLevel = lvl
            leveledUp = true
        else
            break
        end
    end

    -- Update database
    local success = db.update([[
        UPDATE bsnck_cannabis_player_data
        SET xp = ?, level = ?
        WHERE citizenid = ?
    ]], { newXP, newLevel, citizenid })

    if Config.Debug then
        bsnck.debug(('Weed.addXP: %s gained %d XP (Total: %d, Level: %d)'):format(
            citizenid, amount, newXP, newLevel
        ))
    end

    return success and success > 0, leveledUp and newLevel or nil
end

--- Set player level (admin command)
---@param src number Player source
---@param level number New level
---@return boolean success
function Weed.setLevel(src, level)
    level = tonumber(level) or 1
    if level < 1 then level = 1 end
    if level > 10 then level = 10 end

    local data = Weed.getPlayerData(src)
    if not data then return false end

    local citizenid = data.citizenid
    local requirement = Config.Weed.levels and Config.Weed.levels[level] and Config.Weed.levels[level].xp or 0

    local success = db.update([[
        UPDATE bsnck_cannabis_player_data
        SET level = ?, xp = ?
        WHERE citizenid = ?
    ]], { level, requirement, citizenid })

    if Config.Debug then
        bsnck.debug(('Weed.setLevel: %s set to Level %d'):format(citizenid, level))
    end

    return success and success > 0
end

--- Check if player can unlock something at their current level
---@param src number Player source
---@param requiredLevel number Required level
---@return boolean canUnlock
function Weed.canUnlock(src, requiredLevel)
    local level = Weed.getLevel(src)
    return level >= requiredLevel
end

--- Get XP required for next level
---@param src number Player source
---@return number|nil xpNeeded, number|nil nextLevel
function Weed.getXPToNextLevel(src)
    local data = Weed.getPlayerData(src)
    if not data then return nil, nil end

    local currentLevel = data.level
    local currentXP = data.xp

    if currentLevel >= 10 then
        return 0, nil -- Max level
    end

    local nextLevel = currentLevel + 1
    local requirement = Config.Weed.levels and Config.Weed.levels[nextLevel] and Config.Weed.levels[nextLevel].xp or
        99999
    local needed = requirement - currentXP

    return needed > 0 and needed or 0, nextLevel
end

-- ============================================================================
-- PLANT MANAGEMENT SYSTEM
-- ============================================================================

-- Active plants cache (in-memory for fast access)
local activePlants = {}
-- Active drying racks cache (in-memory for fast access)
local activeDryingRacks = {}


-- Debounce protection for planting (prevent double-triggers)
local plantingCooldown = {}

--- Generate unique plant ID
---@param citizenid string Player's citizenid
---@return string plantId
local function generatePlantId(citizenid)
    return ('%s_%d'):format(citizenid, os.time())
end

--- Get strain configuration
---@param strainName string Strain name
---@return table|nil strainConfig
local function getStrainConfig(strainName)
    return Config.Weed.strains[strainName]
end

--- Roll genetics for a new plant
---@param strain table Strain config
---@param masteryPercent number Player's mastery % for this strain (0-100)
---@return number thc, number yield
local function rollGenetics(strain, masteryPercent)
    local thcRange = strain.thcMax - strain.thcMin
    local yieldRange = strain.yieldMax - strain.yieldMin

    -- Weight roll based on mastery (higher mastery = better odds of high genetics)
    local masteryWeight = masteryPercent / 100
    local roll = math.random()

    local thc, yieldVal

    if roll < masteryWeight then
        -- High end (weighted by mastery)
        thc = strain.thcMin + (thcRange * 0.66) + (math.random() * thcRange * 0.34)
        yieldVal = math.floor(strain.yieldMin + (yieldRange * 0.66) + (math.random() * yieldRange * 0.34))
    else
        -- Full range
        thc = strain.thcMin + (math.random() * thcRange)
        yieldVal = math.floor(strain.yieldMin + (math.random() * yieldRange))
    end

    -- Round THC to 2 decimals using utility function
    thc = bsnck.roundDecimal(thc, 2)

    return thc, yieldVal
end

--- Get player's current tier for a strain
---@param playerData table Player cannabis data
---@param strainName string Strain name
---@return table tierInfo { tier, yieldBonus, thcBonus, geneticsWeight }
local function getPlayerTier(playerData, strainName)
    if not Config.Weed.mastery.enabled or not Config.Weed.mastery.trackPerStrain then
        return { tier = 0, yieldBonus = 0, thcBonus = 0, geneticsWeight = 0.3 }
    end

    local strainMastery = playerData.strain_mastery[strainName] or { harvested = 0 }
    local harvests = strainMastery.harvested or 0

    -- Find highest tier the player has reached
    local currentTier = Config.Weed.mastery.tiers[0] -- Default to tier 0

    for tierNum = 4, 0, -1 do                        -- Check from highest to lowest
        local tierConfig = Config.Weed.mastery.tiers[tierNum]
        if tierConfig and harvests >= tierConfig.harvests then
            currentTier = tierConfig
            currentTier.tier = tierNum
            break
        end
    end

    return {
        tier = currentTier.tier or 0,
        yieldBonus = currentTier.yieldBonus or 0,
        thcBonus = currentTier.thcBonus or 0,
        geneticsWeight = currentTier.geneticsWeight or 0.3
    }
end

-- ============================================================================
-- CLIENT SYNC FUNCTIONS
-- ============================================================================

--- Notify all clients to add a new plant
---@param plantId string Plant ID
local function notifyClientsPlantAdded(plantId)
    local plant = activePlants[plantId]
    if not plant then return end

    -- Calculate stage for client using utility function
    plant.stage = bsnck.calculateGrowthStage(plant.growth, Config.Weed.growth.stageBreaks)

    TriggerClientEvent(Constants.Events.AddPlant, -1, plant)
end

--- Notify all clients to update a plant
---@param plantId string Plant ID
local function notifyClientsPlantUpdated(plantId)
    local plant = activePlants[plantId]
    if not plant then return end

    -- Calculate stage for client using utility function
    plant.stage = bsnck.calculateGrowthStage(plant.growth, Config.Weed.growth.stageBreaks)

    TriggerClientEvent(Constants.Events.UpdatePlant, -1, plant)
end

--- Notify all clients to remove a plant
---@param plantId string Plant ID
local function notifyClientsPlantRemoved(plantId)
    TriggerClientEvent(Constants.Events.RemovePlant, -1, plantId)
end

-- ============================================================================
-- PLANT SPAWNING & MANAGEMENT
-- ============================================================================

--- Validate plant placement location (server-side distance check only)
---@param coords table {x, y, z, heading}
---@return boolean valid, string|nil errorReason
local function validatePlacement(coords)
    -- Check if coordinates are valid
    if not coords or not coords.x or not coords.y or not coords.z then
        return false, 'invalid_coords'
    end

    -- Check minimum distance from other plants (0.5 meters)
    local minDist = 0.5

    for _, plant in pairs(activePlants) do
        local plantCoords = json.decode(plant.coords)
        if plantCoords then
            local distance = #(vector3(coords.x, coords.y, coords.z) - vector3(plantCoords.x, plantCoords.y, plantCoords.z))

            if distance < minDist then
                if Config.Debug then
                    bsnck.debug(('Placement blocked: too close to another plant (%.2fm)'):format(distance))
                end
                return false, 'too_close'
            end
        end
    end

    return true
end

--- Spawn a new plant
---@param src number Player source
---@param strainName string Strain to plant
---@param coords table {x, y, z, heading}
---@return boolean success
---@return string|nil plantId or error message
function Weed.spawnPlant(src, strainName, coords)
    local citizenid = player.id(src)
    if not citizenid or citizenid:sub(1, 4) == 'src:' then
        return false, 'invalid_player'
    end

    -- Check strain exists
    local strain = getStrainConfig(strainName)
    if not strain then
        return false, 'invalid_strain'
    end

    -- Check player level
    if not Weed.canUnlock(src, strain.unlockLevel) then
        return false, 'level_too_low'
    end

    -- Validate placement location (distance check)
    local validPlacement, validationError = validatePlacement(coords)
    if not validPlacement then
        if Config.Debug then
            bsnck.debug(('Placement validation failed: %s'):format(validationError or 'unknown'))
        end
        return false, validationError or 'invalid_placement'
    end

    -- Check max plants (ONLY if config value is greater than 0)
    local maxPlants = Config.Weed.growth.maxPlantsPerPlayer
    if maxPlants and maxPlants > 0 then
        local playerPlantCount = 0
        for _, plant in pairs(activePlants) do
            if plant.citizenid == citizenid then
                playerPlantCount = playerPlantCount + 1
            end
        end

        if playerPlantCount >= maxPlants then
            if Config.Debug then
                bsnck.debug(('spawnPlant blocked: %s has %d/%d plants'):format(citizenid, playerPlantCount, maxPlants))
            end
            return false, 'max_plants_reached'
        end
    end

    -- Get player mastery for this strain
    local playerData = Weed.getPlayerData(src)
    local masteryData = playerData.strain_mastery[strainName] or { mastery = 0 }
    local masteryPercent = masteryData.mastery or 0

    -- Roll genetics
    local geneticTHC, geneticYield = rollGenetics(strain, masteryPercent)

    -- Generate plant ID
    local plantId = generatePlantId(citizenid)
    local now = os.time()

    -- Create plant data
    local plantData = {
        id = nil, -- Will be set after DB insert
        citizenid = citizenid,
        plant_id = plantId,
        strain = strainName,
        coords = json.encode(coords),
        growth = 0.0,
        health = Config.Weed.health.start,
        hunger = Config.Weed.care.startHunger,
        thirst = Config.Weed.care.startThirst,
        genetic_thc = geneticTHC,
        genetic_yield = geneticYield,
        training_bonuses = json.encode({ lst = false, trellis = false, fim = false }),
        planted_at = now,
        last_update = now
    }

    -- Insert into database (14 columns)
    local insertId = db.insert([[
        INSERT INTO bsnck_cannabis_active_plants
        (citizenid, plant_id, strain, coords, growth, health, hunger, thirst,
         genetic_thc, genetic_yield, training_bonuses, planted_at, last_update)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ]], {
        plantData.citizenid,
        plantData.plant_id,
        plantData.strain,
        plantData.coords,
        plantData.growth,
        plantData.health,
        plantData.hunger,
        plantData.thirst,
        plantData.genetic_thc,
        plantData.genetic_yield,
        plantData.training_bonuses,
        plantData.planted_at,
        plantData.last_update
    })

    if not insertId then
        return false, 'database_error'
    end

    plantData.id = insertId

    -- Parse training_bonuses for in-memory cache
    plantData.training_bonuses = json.decode(plantData.training_bonuses)

    activePlants[plantId] = plantData

    if Config.Debug then
        bsnck.debug(('Weed.spawnPlant: %s planted %s (THC: %.2f%%, Yield: %d)'):format(
            citizenid, strainName, geneticTHC, geneticYield
        ))
    end

    -- Award XP for planting (0 in new config)
    if Config.Weed.xp.plant > 0 then
        Weed.addXP(src, Config.Weed.xp.plant)
    end

    -- Notify all clients to spawn the plant
    notifyClientsPlantAdded(plantId)

    return true, plantId
end

--- Load all plants from database
---@return number count Number of plants loaded
function Weed.loadAllPlants()
    local plants = db.query('SELECT * FROM bsnck_cannabis_active_plants')
    if not plants then
        bsnck.warn('Weed.loadAllPlants: Failed to load plants from database')
        return 0
    end

    activePlants = {}
    for _, plant in ipairs(plants) do
        -- Parse JSON fields
        if plant.training_bonuses then
            plant.training_bonuses = json.decode(plant.training_bonuses)
        else
            plant.training_bonuses = { lst = false, trellis = false, fim = false }
        end

        activePlants[plant.plant_id] = plant
    end

    bsnck.info(('Loaded %d active plant(s)'):format(#plants))
    return #plants
end

--- Get a plant by ID
---@param plantId string Plant ID
---@return table|nil plant
function Weed.getPlant(plantId)
    return activePlants[plantId]
end

--- Get all plants for a player
---@param citizenid string Player's citizenid
---@return table plants
function Weed.getPlayerPlants(citizenid)
    local plants = {}
    for _, plant in pairs(activePlants) do
        if plant.citizenid == citizenid then
            table.insert(plants, plant)
        end
    end
    return plants
end

--- Update plant stats (called by growth tick)
---@param plantId string Plant ID
---@param deltaMinutes number Minutes since last update
---@return boolean success
local function updatePlantStats(plantId, deltaMinutes)
    local plant = activePlants[plantId]
    if not plant then return false end

    -- Decay hunger and thirst (clamp to 0-100 using utility)
    plant.hunger = bsnck.clampPercent(plant.hunger - (Config.Weed.care.hungerDecayPerMin * deltaMinutes))
    plant.thirst = bsnck.clampPercent(plant.thirst - (Config.Weed.care.thirstDecayPerMin * deltaMinutes))

    -- Check for death
    if Config.Weed.health.deathOnZeroStat and (plant.hunger <= 0 or plant.thirst <= 0) then
        plant.health = 0
        if Config.Debug then
            bsnck.debug(('Plant %s died (hunger or thirst reached 0)'):format(plantId))
        end
        return true
    end

    -- Health decay if stats are low
    local threshold = Config.Weed.care.minThreshold
    local hungerLow = plant.hunger < threshold
    local thirstLow = plant.thirst < threshold

    if hungerLow or thirstLow then
        local decayRate = (hungerLow and thirstLow)
            and Config.Weed.health.decayPerMinBoth
            or Config.Weed.health.decayPerMinLow

        plant.health = bsnck.clampPercent(plant.health - (decayRate * deltaMinutes))
    end

    -- Grow the plant (only if not dead)
    if plant.health > 0 then
        local growthPerMinute = 100 / (Config.Weed.growth.timeToFullSec / 60)
        plant.growth = bsnck.clampPercent(plant.growth + (growthPerMinute * deltaMinutes))
    end

    plant.last_update = os.time()

    -- NOTE: Database update is now batched in growthTick() for performance
    -- Individual updates have been removed to reduce DB load

    return true
end

--- Growth tick - updates all plants (with batched database updates)
function Weed.growthTick()
    local now = os.time()
    local updated = 0
    local deadPlants = {}
    local dbUpdates = {} -- Batch database updates

    for plantId, plant in pairs(activePlants) do
        local deltaSeconds = now - plant.last_update
        local deltaMinutes = deltaSeconds / 60

        if deltaMinutes >= 1 then
            if updatePlantStats(plantId, deltaMinutes) then
                updated = updated + 1

                -- Check if plant died
                if plant.health <= 0 then
                    table.insert(deadPlants, plantId)
                    if Config.Debug then
                        bsnck.debug(('Plant %s died and will be removed'):format(plantId))
                    end
                else
                    -- Add to batch update instead of immediate DB write
                    table.insert(dbUpdates, {
                        query = [[
                            UPDATE bsnck_cannabis_active_plants
                            SET growth = ?, health = ?, hunger = ?, thirst = ?, last_update = ?
                            WHERE plant_id = ?
                        ]],
                        parameters = {
                            plant.growth,
                            plant.health,
                            plant.hunger,
                            plant.thirst,
                            plant.last_update,
                            plantId
                        }
                    })

                    -- Notify clients of update (only if alive)
                    notifyClientsPlantUpdated(plantId)
                end
            end
        end
    end

    -- Execute all database updates in a single transaction
    if #dbUpdates > 0 then
        local success = db.transaction(dbUpdates)
        if not success then
            bsnck.warn(('Failed to batch update %d plants in database'):format(#dbUpdates))
        end
    end

    -- Remove dead plants
    for _, plantId in ipairs(deadPlants) do
        Weed.removePlant(plantId)
        notifyClientsPlantRemoved(plantId)
    end

    if Config.Debug and updated > 0 then
        bsnck.debug(('Weed.growthTick: Updated %d plants (%d batched DB writes), removed %d dead plants'):format(
            updated, #dbUpdates, #deadPlants
        ))
    end
end

--- Processing tick - checks drying/curing stations for completion
function Weed.processingTick()
    local now = os.time()
    local checked = 0

    for rackId, rack in pairs(activeDryingRacks) do
        -- Check if rack is drying and ready
        if rack.started_at and rack.ready_at and now >= rack.ready_at then
            checked = checked + 1
            -- Rack is ready - player must collect manually
        end
    end

    if Config.Debug and checked > 0 then
        bsnck.debug(('processingTick: %d racks ready for collection'):format(checked))
    end
end

--- Remove a plant (harvest or death)
---@param plantId string Plant ID
---@return boolean success
function Weed.removePlant(plantId)
    if not activePlants[plantId] then
        return false
    end

    -- Remove from database
    local success = db.execute('DELETE FROM bsnck_cannabis_active_plants WHERE plant_id = ?', { plantId })

    -- Remove from cache
    activePlants[plantId] = nil

    if Config.Debug then
        bsnck.debug(('Weed.removePlant: Removed plant %s'):format(plantId))
    end

    return success ~= false
end

-- ============================================================================
-- SERVER EVENTS
-- ============================================================================

--- Sync all plants to a client
---@param src number Player source
function Weed.syncPlantsToClient(src)
    local allPlants = {}
    for _, plant in pairs(activePlants) do
        -- Calculate stage for each plant using utility function
        local plantCopy = {}
        for k, v in pairs(plant) do
            plantCopy[k] = v
        end
        plantCopy.stage = bsnck.calculateGrowthStage(plant.growth, Config.Weed.growth.stageBreaks)
        table.insert(allPlants, plantCopy)
    end

    TriggerClientEvent(Constants.Events.SyncPlants, src, allPlants)

    if Config.Debug then
        bsnck.debug(('Synced %d plants to source %d'):format(#allPlants, src))
    end
end

RegisterNetEvent(Constants.Events.RequestSync, function()
    local src = source
    Weed.syncPlantsToClient(src)
end)

RegisterNetEvent(Constants.Events.InspectPlant, function(plantId)
    local src = source

    if Config.Debug then
        bsnck.debug(('Inspect request: plantId=%s, source=%d'):format(tostring(plantId), src))
    end

    local plant = Weed.getPlant(plantId)

    if not plant then
        if Config.Debug then
            bsnck.debug(('Plant not found: %s'):format(tostring(plantId)))
        end
        return
    end

    -- Get player data
    local playerData = Weed.getPlayerData(src)
    local xpNeeded, nextLevel = Weed.getXPToNextLevel(src)

    local playerInfo = {
        level = playerData.level,
        xp = playerData.xp,
        nextLevel = nextLevel,
        xpNeeded = xpNeeded,
        strain_mastery = playerData.strain_mastery
    }

    -- Send plant data with calculated stage using utility function
    local plantWithStage = {}
    for k, v in pairs(plant) do
        plantWithStage[k] = v
    end
    plantWithStage.stage = bsnck.calculateGrowthStage(plant.growth, Config.Weed.growth.stageBreaks)

    -- Flatten training_bonuses for client compatibility
    local trainingBonuses = plant.training_bonuses or { lst = false, trellis = false, fim = false }
    plantWithStage.lst_applied = trainingBonuses.lst
    plantWithStage.trellis_applied = trainingBonuses.trellis
    plantWithStage.fim_applied = trainingBonuses.fim

    -- Send to client
    TriggerClientEvent(Constants.Events.OpenPlantMenu, src, plantWithStage, playerInfo)
end)

-- ============================================================================
-- ITEM DURABILITY SYSTEM
-- ============================================================================

--- Get item durability from metadata
---@param itemMetadata table Item metadata
---@param maxDurability number Maximum durability
---@return number durability
local function getItemDurability(itemMetadata, maxDurability)
    if not itemMetadata then
        return maxDurability -- New item, full durability
    end
    return itemMetadata.durability or maxDurability
end

--- Use an item with durability
---@param src number Player source
---@param itemName string Item name
---@param maxDurability number Max durability (0 = infinite)
---@return boolean success, number|nil remainingDurability
local function useItemWithDurability(src, itemName, maxDurability)
    local inv = require 'helpers.inventory'

    -- If durability is 0, item is infinite use
    if maxDurability == 0 then
        if inv.hasItem(src, itemName, 1) then
            return true, nil -- Infinite uses
        end
        return false, nil
    end

    -- Get player's inventory
    local items = inv.getInventory(src)
    if not items then return false, nil end

    -- Find the item with highest durability
    local bestSlot = nil
    local bestDurability = 0

    for slot, item in pairs(items) do
        if item.name == itemName then
            local durability = getItemDurability(item.metadata, maxDurability)
            if durability > bestDurability then
                bestDurability = durability
                bestSlot = slot
            end
        end
    end

    if not bestSlot then
        return false, nil -- Don't have the item
    end

    -- Decrease durability
    local newDurability = bestDurability - 1

    if newDurability <= 0 then
        -- Item broke, remove it
        inv.removeItem(src, itemName, 1, nil, bestSlot)
        return true, 0
    else
        -- Update durability metadata
        local newMetadata = {
            durability = newDurability,
            description = ('Durability: %d/%d uses remaining'):format(newDurability, maxDurability)
        }
        inv.setMetadata(src, bestSlot, newMetadata)
        return true, newDurability
    end
end

-- ============================================================================
-- PLANT CARE EVENTS (WITH DURABILITY)
-- ============================================================================

RegisterNetEvent(Constants.Events.WaterPlant, function(plantId, reopenMenu)
    local src = source
    local plant = Weed.getPlant(plantId)

    if not plant then return end

    local inv = require 'helpers.inventory'
    local notify = require 'helpers.notify'

    -- Rate limiting check
    local canPerform, remaining = checkCooldown(src, 'water')
    if not canPerform then
        notify.to(src, ('Please wait %.1f seconds'):format(remaining), 'error', 2000)
        return
    end

    -- Ownership protection check (if enabled)
    if Config.Weed.ownership.protectCare then
        local canWater = player.canPerformAction(src, plant.citizenid, Config.Weed.ownership.bypassJobs)
        if not canWater then
            notify.to(src, 'This is not your plant!', 'error', 3000)
            return
        end
    end

    -- Check if watering can is required
    if Config.Weed.items.waterRequiresItem then
        local wateringCan = Constants.Items.WateringCan
        local maxDurability = Config.Weed.items.wateringCanDurability

        if not inv.hasItem(src, wateringCan, 1) then
            notify.to(src, 'You need a watering can to water plants!', 'error', 3000)
            return
        end

        -- Use item with durability
        local success, remainingDurability = useItemWithDurability(src, wateringCan, maxDurability)

        if not success then
            notify.to(src, 'Failed to use watering can', 'error', 3000)
            return
        end

        -- Notify about durability
        if remainingDurability then
            if remainingDurability == 0 then
                notify.to(src, 'Your watering can broke!', 'error', 3000)
            elseif remainingDurability <= 10 then
                notify.to(src, ('Watering can: %d uses remaining'):format(remainingDurability), 'inform', 2000)
            end
        end
    end

    -- Increase thirst (clamp to 100 using utility)
    plant.thirst = bsnck.clampPercent(plant.thirst + Config.Weed.care.thirstPerWater)

    -- Save to DB
    db.update('UPDATE bsnck_cannabis_active_plants SET thirst = ? WHERE plant_id = ?', { plant.thirst, plantId })

    -- Notify client
    notifyClientsPlantUpdated(plantId)

    notify.to(src, 'Plant watered!', 'success', 2000)

    -- Award XP
    if Config.Weed.xp.water > 0 then
        Weed.addXP(src, Config.Weed.xp.water)
    end

    -- Re-open menu with fresh data if requested
    if reopenMenu then
        -- Get fresh player data
        local playerData = Weed.getPlayerData(src)
        local xpNeeded, nextLevel = Weed.getXPToNextLevel(src)

        local playerInfo = {
            level = playerData.level,
            xp = playerData.xp,
            nextLevel = nextLevel,
            xpNeeded = xpNeeded,
            strain_mastery = playerData.strain_mastery
        }

        -- Calculate stage for display using utility function
        local plantWithStage = {}
        for k, v in pairs(plant) do
            plantWithStage[k] = v
        end
        plantWithStage.stage = bsnck.calculateGrowthStage(plant.growth, Config.Weed.growth.stageBreaks)

        -- Flatten training_bonuses for client
        local trainingBonuses = plant.training_bonuses or { lst = false, trellis = false, fim = false }
        plantWithStage.lst_applied = trainingBonuses.lst
        plantWithStage.trellis_applied = trainingBonuses.trellis
        plantWithStage.fim_applied = trainingBonuses.fim

        -- Re-open menu with updated stats
        TriggerClientEvent(Constants.Events.OpenPlantMenu, src, plantWithStage, playerInfo)
    end
end)

RegisterNetEvent(Constants.Events.FeedPlant, function(plantId, reopenMenu)
    local src = source
    local plant = Weed.getPlant(plantId)

    if not plant then return end

    local inv = require 'helpers.inventory'
    local notify = require 'helpers.notify'

    -- Rate limiting check
    local canPerform, remaining = checkCooldown(src, 'feed')
    if not canPerform then
        notify.to(src, ('Please wait %.1f seconds'):format(remaining), 'error', 2000)
        return
    end

    -- Ownership protection check (if enabled)
    if Config.Weed.ownership.protectCare then
        local canFeed = player.canPerformAction(src, plant.citizenid, Config.Weed.ownership.bypassJobs)
        if not canFeed then
            notify.to(src, 'This is not your plant!', 'error', 3000)
            return
        end
    end

    -- Check if fertilizer is required
    if Config.Weed.items.feedRequiresItem then
        local fertilizer = Constants.Items.Fertilizer
        local maxDurability = Config.Weed.items.fertilizerDurability

        if not inv.hasItem(src, fertilizer, 1) then
            notify.to(src, 'You need fertilizer to feed plants!', 'error', 3000)
            return
        end

        -- Use item with durability
        local success, remainingDurability = useItemWithDurability(src, fertilizer, maxDurability)

        if not success then
            notify.to(src, 'Failed to use fertilizer', 'error', 3000)
            return
        end

        -- Notify about durability
        if remainingDurability then
            if remainingDurability == 0 then
                notify.to(src, 'Your fertilizer bag is empty!', 'error', 3000)
            elseif remainingDurability <= 5 then
                notify.to(src, ('Fertilizer: %d uses remaining'):format(remainingDurability), 'inform', 2000)
            end
        end
    end

    -- Increase hunger (clamp to 100 using utility)
    plant.hunger = bsnck.clampPercent(plant.hunger + Config.Weed.care.hungerPerFeed)

    -- Save to DB
    db.update('UPDATE bsnck_cannabis_active_plants SET hunger = ? WHERE plant_id = ?', { plant.hunger, plantId })

    -- Notify client
    notifyClientsPlantUpdated(plantId)

    notify.to(src, 'Plant fed!', 'success', 2000)

    -- Award XP
    if Config.Weed.xp.feed > 0 then
        Weed.addXP(src, Config.Weed.xp.feed)
    end

    -- Re-open menu with fresh data if requested
    if reopenMenu then
        -- Get fresh player data
        local playerData = Weed.getPlayerData(src)
        local xpNeeded, nextLevel = Weed.getXPToNextLevel(src)

        local playerInfo = {
            level = playerData.level,
            xp = playerData.xp,
            nextLevel = nextLevel,
            xpNeeded = xpNeeded,
            strain_mastery = playerData.strain_mastery
        }

        -- Calculate stage for display using utility function
        local plantWithStage = {}
        for k, v in pairs(plant) do
            plantWithStage[k] = v
        end
        plantWithStage.stage = bsnck.calculateGrowthStage(plant.growth, Config.Weed.growth.stageBreaks)

        -- Flatten training_bonuses for client
        local trainingBonuses = plant.training_bonuses or { lst = false, trellis = false, fim = false }
        plantWithStage.lst_applied = trainingBonuses.lst
        plantWithStage.trellis_applied = trainingBonuses.trellis
        plantWithStage.fim_applied = trainingBonuses.fim

        -- Re-open menu with updated stats
        TriggerClientEvent(Constants.Events.OpenPlantMenu, src, plantWithStage, playerInfo)
    end
end)

RegisterNetEvent(Constants.Events.HarvestPlant, function(plantId)
    local src = source
    local plant = Weed.getPlant(plantId)
    local inv = require 'helpers.inventory'
    local notify = require 'helpers.notify'

    if not plant then
        notify.to(src, 'Plant not found', 'error', 3000)
        return
    end

    -- Rate limiting check
    local canPerform, remaining = checkCooldown(src, 'harvest')
    if not canPerform then
        notify.to(src, ('Please wait %.1f seconds'):format(remaining), 'error', 2000)
        return
    end

    -- Ownership protection check (if enabled)
    if Config.Weed.ownership.protectHarvest then
        local canHarvest, reason = player.canPerformAction(src, plant.citizenid, Config.Weed.ownership.bypassJobs)
        if not canHarvest then
            if reason == 'bypass_job' then
                notify.to(src, 'You seized this plant!', 'inform', 3000)
            else
                notify.to(src, 'This is not your plant!', 'error', 3000)
                return
            end
        end
    end

    if plant.growth < 100 then
        notify.to(src, 'Plant is not ready to harvest yet', 'error', 3000)
        return
    end

    -- Check for shears (server-side validation)
    if Config.Weed.harvestAction.requiresShears then
        if not inv.hasItem(src, Constants.Items.Shears, 1) then
            notify.to(src, 'You need shears to harvest plants!', 'error', 3000)
            return
        end
    end

    -- Get strain config
    local strain = getStrainConfig(plant.strain)
    if not strain then
        notify.to(src, 'Invalid strain', 'error', 3000)
        return
    end

    -- Get player data for level-based bonuses
    local playerData = Weed.getPlayerData(src)
    if not playerData then
        notify.to(src, 'Failed to get player data', 'error', 3000)
        return
    end

    -- Get player's tier for this strain
    local tierInfo = getPlayerTier(playerData, plant.strain)

    -- ============================================================================
    -- YIELD CALCULATION
    -- ============================================================================

    local baseYield = plant.genetic_yield
    local yieldMultiplier = 1.0

    -- Training bonuses
    local trainingBonuses = plant.training_bonuses or { lst = false, trellis = false, fim = false }
    if trainingBonuses.trellis and Config.Weed.trellis.enabled then
        yieldMultiplier = yieldMultiplier + (Config.Weed.trellis.yieldBonus / 100)
    end
    if trainingBonuses.fim and Config.Weed.fim.enabled then
        yieldMultiplier = yieldMultiplier + (Config.Weed.fim.yieldBonus / 100)
    end

    -- Passive level bonuses
    if Config.Weed.passiveBonuses.enabled then
        local passiveYieldBonus = 0
        for level, bonuses in pairs(Config.Weed.passiveBonuses.bonuses) do
            if playerData.level >= level then
                passiveYieldBonus = passiveYieldBonus + (bonuses.yield or 0)
            end
        end
        yieldMultiplier = yieldMultiplier + (passiveYieldBonus / 100)
    end

    -- Mastery tier bonus (NEW - TIER SYSTEM)
    if tierInfo.yieldBonus > 0 then
        yieldMultiplier = yieldMultiplier + (tierInfo.yieldBonus / 100)
    end

    -- Apply health modifier
    local healthModifier = plant.health / 100

    -- Calculate final yield
    local finalYield = math.floor(baseYield * yieldMultiplier * healthModifier)
    finalYield = math.max(1, finalYield) -- Minimum 1 bud

    -- ============================================================================
    -- THC CALCULATION
    -- ============================================================================

    local baseTHC = plant.genetic_thc
    local thcBonus = 0

    -- Training bonuses
    if trainingBonuses.lst and Config.Weed.lst.enabled then
        thcBonus = thcBonus + Config.Weed.lst.thcBonus
    end

    -- Passive level bonuses
    if Config.Weed.passiveBonuses.enabled then
        for level, bonuses in pairs(Config.Weed.passiveBonuses.bonuses) do
            if playerData.level >= level then
                thcBonus = thcBonus + (bonuses.thc or 0)
            end
        end
    end

    -- Mastery tier bonus (NEW - TIER SYSTEM)
    if tierInfo.thcBonus > 0 then
        thcBonus = thcBonus + tierInfo.thcBonus
    end

    -- Apply health modifier to base THC, then add flat bonuses
    local finalTHC = (baseTHC * healthModifier) + thcBonus

    -- Cap at maximum
    finalTHC = math.min(finalTHC, Config.Weed.quality.hardCap)

    -- Round to 2 decimals using utility function
    finalTHC = bsnck.roundDecimal(finalTHC, 2)

    -- ============================================================================
    -- GIVE REWARDS
    -- ============================================================================

    -- Create item metadata with THC %
    local itemMetadata = {
        thc = finalTHC,
        description = ('THC: %.2f%%'):format(finalTHC),
        strain = strain.name or plant.strain
    }

    -- Check if player can carry harvest
    local harvestItem = strain.harvestItem
    if not inv.canCarry(src, harvestItem, finalYield, itemMetadata) then
        notify.to(src, 'Inventory full! Clear space before harvesting.', 'error', 5000)
        return -- Don't harvest, don't remove plant
    end

    -- Give harvest items
    inv.addItem(src, harvestItem, finalYield, itemMetadata)

    -- ============================================================================
    -- UPDATE MASTERY (TIER SYSTEM)
    -- ============================================================================

    if Config.Weed.mastery.enabled and Config.Weed.mastery.trackPerStrain then
        local strainMastery = playerData.strain_mastery[plant.strain] or {
            harvested = 0,
            total_quality = 0
        }

        strainMastery.harvested = (strainMastery.harvested or 0) + 1
        strainMastery.total_quality = (strainMastery.total_quality or 0) + finalTHC

        -- Update in database
        playerData.strain_mastery[plant.strain] = strainMastery
        db.update([[
            UPDATE bsnck_cannabis_player_data
            SET strain_mastery = ?
            WHERE citizenid = ?
        ]], { json.encode(playerData.strain_mastery), playerData.citizenid })
    end

    -- ============================================================================
    -- AWARD XP & CLEANUP
    -- ============================================================================

    -- Award harvest XP (with strain multiplier)
    local xpGained = Config.Weed.xp.harvest * (strain.xpMultiplier or 1.0)
    local success, newLevel = Weed.addXP(src, xpGained)

    if newLevel then
        notify.to(src, ('LEVEL UP! You are now Level %d!'):format(newLevel), 'success', 7000)
    end

    -- Remove plant
    Weed.removePlant(plantId)
    notifyClientsPlantRemoved(plantId)

    -- Success notification with details
    local harvestMsg = ('Harvested %d buds at %.2f%% THC!'):format(finalYield, finalTHC)
    notify.to(src, harvestMsg, 'success', 5000)

    if Config.Debug then
        bsnck.debug(('Harvest: %s - %s - %d buds @ %.2f%% THC (Base: %d buds, %.2f%% THC, Health: %.1f%%, Tier: %d)')
            :format(
                playerData.citizenid,
                strain.name,
                finalYield,
                finalTHC,
                baseYield,
                baseTHC,
                plant.health,
                tierInfo.tier
            ))
    end
end)

RegisterNetEvent(Constants.Events.ApplyLST, function(plantId)
    local src = source
    local plant = Weed.getPlant(plantId)
    local notify = require 'helpers.notify'

    if not plant then return end

    -- Rate limiting check
    local canPerform, remaining = checkCooldown(src, 'lst')
    if not canPerform then
        notify.to(src, ('Please wait %.1f seconds'):format(remaining), 'error', 2000)
        return
    end

    -- Ownership protection check (if enabled)
    if Config.Weed.ownership.protectTraining then
        local canTrain = player.canPerformAction(src, plant.citizenid, Config.Weed.ownership.bypassJobs)
        if not canTrain then
            notify.to(src, 'This is not your plant!', 'error', 3000)
            return
        end
    end

    -- Calculate current stage using utility function
    local stage = bsnck.calculateGrowthStage(plant.growth, Config.Weed.growth.stageBreaks)

    -- Check stage and if already applied
    if stage ~= 1 or plant.training_bonuses.lst then return end

    -- Check level requirement
    if not Weed.canUnlock(src, Config.Weed.lst.unlockLevel) then
        notify.to(src, ('Requires Level %d'):format(Config.Weed.lst.unlockLevel), 'error', 3000)
        return
    end

    -- Apply LST
    plant.training_bonuses.lst = true

    -- Save to DB
    db.update([[
        UPDATE bsnck_cannabis_active_plants
        SET training_bonuses = ?
        WHERE plant_id = ?
    ]], { json.encode(plant.training_bonuses), plantId })

    -- Notify
    local notify = require 'helpers.notify'
    notify.to(src, ('LST applied! +%d%% THC'):format(Config.Weed.lst.thcBonus), 'success', 5000)

    -- Award XP
    Weed.addXP(src, Config.Weed.xp.applyLST)

    -- Update clients
    notifyClientsPlantUpdated(plantId)
end)

RegisterNetEvent(Constants.Events.ApplyTrellis, function(plantId)
    local src = source
    local plant = Weed.getPlant(plantId)
    local notify = require 'helpers.notify'

    if not plant then return end

    -- Rate limiting check
    local canPerform, remaining = checkCooldown(src, 'trellis')
    if not canPerform then
        notify.to(src, ('Please wait %.1f seconds'):format(remaining), 'error', 2000)
        return
    end

    -- Ownership protection check (if enabled)
    if Config.Weed.ownership.protectTraining then
        local canTrain = player.canPerformAction(src, plant.citizenid, Config.Weed.ownership.bypassJobs)
        if not canTrain then
            notify.to(src, 'This is not your plant!', 'error', 3000)
            return
        end
    end

    -- Calculate current stage using utility function
    local stage = bsnck.calculateGrowthStage(plant.growth, Config.Weed.growth.stageBreaks)

    -- Check stage and if already applied
    if stage ~= 2 or plant.training_bonuses.trellis then return end

    -- Check level requirement
    if not Weed.canUnlock(src, Config.Weed.trellis.unlockLevel) then
        notify.to(src, ('Requires Level %d'):format(Config.Weed.trellis.unlockLevel), 'error', 3000)
        return
    end

    -- Apply Trellis
    plant.training_bonuses.trellis = true

    -- Save to DB
    db.update([[
        UPDATE bsnck_cannabis_active_plants
        SET training_bonuses = ?
        WHERE plant_id = ?
    ]], { json.encode(plant.training_bonuses), plantId })

    -- Notify
    local notify = require 'helpers.notify'
    notify.to(src, ('Trellis applied! +%d%% yield'):format(Config.Weed.trellis.yieldBonus), 'success', 5000)

    -- Award XP
    Weed.addXP(src, Config.Weed.xp.applyTrellis)

    -- Update clients
    notifyClientsPlantUpdated(plantId)
end)

RegisterNetEvent(Constants.Events.ApplyFIM, function(plantId)
    local src = source
    local plant = Weed.getPlant(plantId)
    local notify = require 'helpers.notify'

    if not plant then return end

    -- Rate limiting check
    local canPerform, remaining = checkCooldown(src, 'fim')
    if not canPerform then
        notify.to(src, ('Please wait %.1f seconds'):format(remaining), 'error', 2000)
        return
    end

    -- Ownership protection check (if enabled)
    if Config.Weed.ownership.protectTraining then
        local canTrain = player.canPerformAction(src, plant.citizenid, Config.Weed.ownership.bypassJobs)
        if not canTrain then
            notify.to(src, 'This is not your plant!', 'error', 3000)
            return
        end
    end

    -- Calculate current stage using utility function
    local stage = bsnck.calculateGrowthStage(plant.growth, Config.Weed.growth.stageBreaks)

    -- Check stage and if already applied
    if stage ~= 1 or plant.training_bonuses.fim then return end

    -- Check level requirement
    if not Weed.canUnlock(src, Config.Weed.fim.unlockLevel) then
        notify.to(src, ('Requires Level %d'):format(Config.Weed.fim.unlockLevel), 'error', 3000)
        return
    end

    -- Apply FIM
    plant.training_bonuses.fim = true

    -- Save to DB
    db.update([[
        UPDATE bsnck_cannabis_active_plants
        SET training_bonuses = ?
        WHERE plant_id = ?
    ]], { json.encode(plant.training_bonuses), plantId })

    -- Notify
    local notify = require 'helpers.notify'
    notify.to(src, ('FIM applied! +%d%% yield'):format(Config.Weed.fim.yieldBonus), 'success', 5000)

    -- Award XP
    Weed.addXP(src, Config.Weed.xp.applyFIM)

    -- Update clients
    notifyClientsPlantUpdated(plantId)
end)

RegisterNetEvent(Constants.Events.DestroyPlant, function(plantId)
    local src = source
    local plant = Weed.getPlant(plantId)
    local notify = require 'helpers.notify'

    if not plant then return end

    -- Rate limiting check
    local canPerform, remaining = checkCooldown(src, 'destroy')
    if not canPerform then
        notify.to(src, ('Please wait %.1f seconds'):format(remaining), 'error', 2000)
        return
    end

    -- Ownership protection check (if enabled)
    if Config.Weed.ownership.protectDestroy then
        local canDestroy, reason = player.canPerformAction(src, plant.citizenid, Config.Weed.ownership.bypassJobs)
        if not canDestroy then
            if reason == 'bypass_job' then
                notify.to(src, 'You destroyed an illegal plant!', 'inform', 3000)
            else
                notify.to(src, 'This is not your plant!', 'error', 3000)
                return
            end
        end
    end

    -- Remove plant
    Weed.removePlant(plantId)
    notifyClientsPlantRemoved(plantId)

    notify.to(src, 'Plant destroyed', 'inform', 3000)
end)

-- ============================================================================
-- SEED PLANTING FUNCTION
-- ============================================================================

--- Plant a seed from inventory use
---@param src number Player source
---@param strain string Strain name
---@param seedItem string Seed item name
---@param coords table|nil Coordinates from client {x, y, z, heading}
---@return boolean success
function Weed.useSeed(src, strain, seedItem, coords)
    -- Check cooldown (prevent double-triggers)
    local now = os.time()
    if plantingCooldown[src] and (now - plantingCooldown[src]) < 2 then
        if Config.Debug then
            bsnck.debug(('Planting blocked for src=%d - cooldown active'):format(src))
        end
        return false
    end

    plantingCooldown[src] = now

    local inv = require 'helpers.inventory'
    local notify = require 'helpers.notify'

    if Config.Debug then
        bsnck.debug(('useSeed: src=%d, strain=%s, seedItem=%s'):format(src, strain, seedItem or 'nil'))
    end

    -- Check if player has the seed (shouldn't happen, but safety check)
    if not inv.hasItem(src, seedItem, 1) then
        notify.to(src, 'You do not have this seed!', 'error', 3000)
        plantingCooldown[src] = nil -- Clear cooldown on failure
        return false
    end

    -- Check if player has plant pot
    if not inv.hasItem(src, Constants.Items.PlantPot, 1) then
        notify.to(src, 'You need a plant pot to plant seeds!', 'error', 3000)
        plantingCooldown[src] = nil -- Clear cooldown on failure
        return false
    end

    -- Use coords from client (already validated client-side) or fallback to player position
    if not coords or not coords.x then
        local ped = GetPlayerPed(src)
        coords = GetEntityCoords(ped)
        local heading = GetEntityHeading(ped)
        coords = {
            x = coords.x,
            y = coords.y,
            z = coords.z,
            heading = heading
        }
    end

    -- Try to spawn plant (this checks level requirements, max plants, and distance)
    local success, result = Weed.spawnPlant(src, strain, coords)

    if success then
        -- SUCCESS! Now remove both items
        inv.removeItem(src, seedItem, 1)
        inv.removeItem(src, Constants.Items.PlantPot, 1)
        notify.to(src, 'Plant successfully planted!', 'success', 3000)

        -- Clear cooldown after 1 second
        SetTimeout(1000, function()
            plantingCooldown[src] = nil
        end)

        return true
    else
        -- FAILED - provide helpful error messages, don't consume items
        local errorMsg = 'Failed to plant seed'
        if result == 'level_too_low' then
            errorMsg = 'Your level is too low to plant this strain'
        elseif result == 'max_plants_reached' then
            errorMsg = 'You have reached your maximum plant limit'
        elseif result == 'invalid_strain' then
            errorMsg = 'Invalid seed type'
        elseif result == 'database_error' then
            errorMsg = 'Database error - contact an administrator'
        elseif result == 'too_close' then
            errorMsg = 'Too close to another plant! Move further away'
        elseif result == 'invalid_placement' then
            errorMsg = 'Invalid planting location'
        end

        notify.to(src, errorMsg, 'error', 3000)
        plantingCooldown[src] = nil -- Clear cooldown on failure
        return false
    end
end

-- ============================================================================
-- END OF SEED PLANTING FUNCTION
-- ============================================================================

-- ============================================================================
-- DRYING RACK SYSTEM
-- ============================================================================


--- Place a drying rack
function Weed.placeDryingRack(src, coords)
    local citizenid = player.id(src)
    if not citizenid or citizenid:sub(1, 4) == 'src:' then
        return false, 'invalid_player'
    end

    -- Validate placement (same distance check as plants)
    local minDist = 1.5
    for _, rack in pairs(activeDryingRacks) do
        local rackCoords = json.decode(rack.coords)
        if rackCoords then
            local distance = #(vector3(coords.x, coords.y, coords.z) -
                vector3(rackCoords.x, rackCoords.y, rackCoords.z))
            if distance < minDist then
                return false, 'too_close'
            end
        end
    end

    -- Create rack
    local rackId = ('%s_rack_%d'):format(citizenid, os.time())
    local now = os.time()

    local rackData = {
        station_id = rackId,
        station_type = 'drying_rack',
        citizenid = citizenid,
        coords = json.encode(coords),
        buds_data = nil,
        started_at = nil,
        ready_at = nil,
        placed_at = now
    }

    local insertId = db.insert([[
        INSERT INTO bsnck_cannabis_processing_stations
        (station_id, station_type, citizenid, coords, buds_data, started_at, ready_at, placed_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ]], {
        rackData.station_id,
        rackData.station_type,
        rackData.citizenid,
        rackData.coords,
        rackData.buds_data,
        rackData.started_at,
        rackData.ready_at,
        rackData.placed_at
    })

    if not insertId then
        return false, 'database_error'
    end

    rackData.id = insertId
    activeDryingRacks[rackId] = rackData

    -- Notify clients
    TriggerClientEvent(Constants.Events.AddStation, -1, rackData)

    return true, rackId
end

function Weed.startDrying(src, rackId, amount)
    if Config.Debug then
        bsnck.debug(('startDrying called: src=%d, rackId=%s, amount=%s'):format(src, tostring(rackId), tostring(amount)))
    end

    local rack = activeDryingRacks[rackId]
    if not rack then
        bsnck.warn(('startDrying: rack %s not found'):format(tostring(rackId)))
        return false
    end

    if rack.started_at then
        if Config.Debug then
            bsnck.debug(('startDrying: rack %s already drying'):format(rackId))
        end
        return false
    end

    local inv = require 'helpers.inventory'
    local notify = require 'helpers.notify'

    -- Validate amount
    amount = tonumber(amount)
    if not amount or amount < 1 then
        notify.to(src, 'Invalid amount!', 'error', 3000)
        return false
    end

    local maxCapacity = Config.Weed.processing.drying.maxCapacity
    if amount > maxCapacity then
        notify.to(src, ('Maximum capacity is %d buds per rack!'):format(maxCapacity), 'error', 3000)
        return false
    end

    -- Get all raw buds from inventory
    local items = inv.getInventory(src)

    if Config.Debug then
        bsnck.debug(('startDrying: got inventory, items=%s'):format(items and 'table' or 'nil'))
        if items then
            bsnck.debug(('startDrying: inventory has %d items'):format(#items or 0))
        end
    end

    local rawBuds = {}

    if items then
        for slot, item in pairs(items) do
            if Config.Debug then
                bsnck.debug(('startDrying: checking slot %s, item=%s'):format(tostring(slot), tostring(item.name)))
            end

            if item.name and item.name:match('_bud_.*_raw$') then
                if Config.Debug then
                    bsnck.debug(('startDrying: FOUND raw bud: %s, count=%d'):format(item.name, item.count or 1))
                end

                table.insert(rawBuds, {
                    item = item.name,
                    thc = item.metadata and item.metadata.thc or 0,
                    strain = item.metadata and item.metadata.strain or 'Unknown',
                    count = item.count or 1
                })
            end
        end
    end

    if Config.Debug then
        bsnck.debug(('startDrying: found %d types of raw buds'):format(#rawBuds))
    end

    if #rawBuds == 0 then
        notify.to(src, 'You have no raw buds to dry!', 'error', 3000)
        return false
    end

    -- Check if player has enough buds
    local totalBuds = 0
    for _, bud in ipairs(rawBuds) do
        totalBuds = totalBuds + bud.count
    end

    if Config.Debug then
        bsnck.debug(('startDrying: player has %d total raw buds'):format(totalBuds))
    end

    if totalBuds < amount then
        notify.to(src, ('You only have %d raw buds!'):format(totalBuds), 'error', 3000)
        return false
    end

    -- Remove the requested amount of buds
    local budsToStore = {}
    local remaining = amount

    for _, bud in ipairs(rawBuds) do
        if remaining <= 0 then break end

        local toTake = math.min(remaining, bud.count)

        if Config.Debug then
            bsnck.debug(('startDrying: removing %d x %s'):format(toTake, bud.item))
        end

        inv.removeItem(src, bud.item, toTake)

        -- Store each individual bud with its metadata
        for i = 1, toTake do
            table.insert(budsToStore, {
                item = bud.item,
                thc = bud.thc,
                strain = bud.strain
            })
        end

        remaining = remaining - toTake
    end

    if Config.Debug then
        bsnck.debug(('startDrying: stored %d buds'):format(#budsToStore))
    end

    -- Start drying
    local now = os.time()
    local duration = Config.Weed.processing.drying.duration

    rack.buds_data = budsToStore
    rack.started_at = now
    rack.ready_at = now + duration

    if Config.Debug then
        bsnck.debug(('startDrying: now=%d, duration=%d, ready_at=%d'):format(now, duration, rack.ready_at))
    end

    db.update([[
        UPDATE bsnck_cannabis_processing_stations
        SET buds_data = ?, started_at = ?, ready_at = ?
        WHERE station_id = ?
    ]], { json.encode(rack.buds_data), rack.started_at, rack.ready_at, rackId })

    TriggerClientEvent(Constants.Events.UpdateStation, -1, rack)

    notify.to(src, ('Started drying %d buds!'):format(amount), 'success', 3000)

    return true
end

--- Collect dried buds
function Weed.collectDried(src, rackId)
    local rack = activeDryingRacks[rackId]
    if not rack or not rack.ready_at or os.time() < rack.ready_at then
        return false
    end

    if not rack.buds_data or #rack.buds_data == 0 then
        return false
    end

    local inv = require 'helpers.inventory'
    local notify = require 'helpers.notify'

    for _, bud in ipairs(rack.buds_data) do
        local driedItem = bud.item:gsub('_raw$', '_dried')
        local metadata = {
            thc = bud.thc,
            strain = bud.strain,
            description = ('THC: %.2f%% | Dried'):format(bud.thc)
        }

        if not inv.canCarry(src, driedItem, 1, metadata) then
            notify.to(src, 'Inventory full!', 'error', 3000)
            return false
        end

        inv.addItem(src, driedItem, 1, metadata)
    end

    local count = #rack.buds_data

    -- Clear rack
    rack.buds_data = nil
    rack.started_at = nil
    rack.ready_at = nil

    db.update([[
        UPDATE bsnck_cannabis_processing_stations
        SET buds_data = NULL, started_at = NULL, ready_at = NULL
        WHERE station_id = ?
    ]], { rackId })

    TriggerClientEvent(Constants.Events.UpdateStation, -1, rack)

    notify.to(src, ('Collected %d dried buds!'):format(count), 'success', 3000)

    -- Award XP
    if Config.Weed.xp.dry > 0 then
        Weed.addXP(src, Config.Weed.xp.dry * count)
    end

    return true
end

--- Pickup rack
function Weed.pickupRack(src, rackId)
    local rack = activeDryingRacks[rackId]
    if not rack then
        return false
    end

    local inv = require 'helpers.inventory'
    local notify = require 'helpers.notify'

    -- If rack is drying, return buds to inventory
    if rack.buds_data and #rack.buds_data > 0 then
        for _, bud in ipairs(rack.buds_data) do
            local metadata = {
                thc = bud.thc,
                strain = bud.strain,
                description = ('THC: %.2f%%'):format(bud.thc)
            }
            inv.addItem(src, bud.item, 1, metadata)
        end

        local budCount = #rack.buds_data
        notify.to(src, ('Returned %d raw buds to inventory'):format(budCount), 'inform', 3000)
    end

    -- Remove rack from DB and cache
    db.execute('DELETE FROM bsnck_cannabis_processing_stations WHERE station_id = ?', { rackId })
    activeDryingRacks[rackId] = nil

    -- Give back rack item
    inv.addItem(src, Constants.Items.DryingRack, 1)

    -- Remove from all clients
    TriggerClientEvent(Constants.Events.RemoveStation, -1, rackId)

    return true
end

--- Get a drying rack by ID
---@param rackId string Rack ID
---@return table|nil rack
function Weed.getDryingRack(rackId)
    return activeDryingRacks[rackId]
end

--- Load racks from DB
function Weed.loadDryingRacks()
    local racks = db.query('SELECT * FROM bsnck_cannabis_processing_stations WHERE station_type = ?', { 'drying_rack' })
    if not racks then return 0 end

    activeDryingRacks = {}
    for _, rack in ipairs(racks) do
        if rack.buds_data then
            rack.buds_data = json.decode(rack.buds_data)
        end
        activeDryingRacks[rack.station_id] = rack
    end

    return #racks
end

--- Sync racks to client
function Weed.syncRacksToClient(src)
    local allRacks = {}
    for _, rack in pairs(activeDryingRacks) do
        table.insert(allRacks, rack)
    end
    TriggerClientEvent(Constants.Events.SyncStations, src, allRacks)
end

-- Network event wrapper for client calls
RegisterNetEvent(Constants.Events.UseSeed, function(strain, seedItem, coords)
    local src = source -- source is automatically available in network events
    Weed.useSeed(src, strain, seedItem, coords)
end)

-- ============================================================================
-- END OF DRYING RACK SYSTEM
-- ============================================================================

-- ============================================================================
-- PLAYER DISCONNECT - CLEANUP COOLDOWNS
-- ============================================================================

AddEventHandler('playerDropped', function()
    local src = source

    -- Clean up planting cooldown to prevent memory leak
    if plantingCooldown[src] then
        plantingCooldown[src] = nil
        if Config.Debug then
            bsnck.debug(('Cleaned up planting cooldown for disconnected player %d'):format(src))
        end
    end

    -- Clean up action cooldowns
    local cleanedCount = 0
    for key in pairs(actionCooldowns) do
        if key:match('^' .. src .. '_') then
            actionCooldowns[key] = nil
            cleanedCount = cleanedCount + 1
        end
    end

    if Config.Debug and cleanedCount > 0 then
        bsnck.debug(('Cleaned up %d action cooldowns for disconnected player %d'):format(cleanedCount, src))
    end
end)

-- ============================================================================
-- EXPORTS
-- ============================================================================

return Weed
