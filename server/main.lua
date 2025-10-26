local bsnck = require 'helpers.utils'
local Constants = require 'helpers.constants'

local function hardFail(msg)
    bsnck.error(msg)
    StopResource(GetCurrentResourceName())
end

if type(Config) ~= 'table' then
    return hardFail('Config table not loaded. Ensure config.lua exists at resource root.')
end

-- Helper to capitalize first letter for display (e.g., "qbox" -> "Qbox")
local function capFirst(s)
    if type(s) ~= 'string' or s == '' then return '' end
    return s:sub(1, 1):upper() .. s:sub(2)
end

CreateThread(function()
    -- Hard deps
    if not bsnck.hasResource('ox_lib') then
        return hardFail(Locales.err_missing_ox_lib)
    end
    if not bsnck.hasResource('ox_inventory') then
        return hardFail(Locales.err_missing_ox_inventory)
    end
    if not bsnck.hasResource('oxmysql') then
        return hardFail('^1Missing dependency:^7 oxmysql is required.')
    end

    -- Centralized backend enforcement
    if Config.Inventory ~= 'ox_inventory' then
        return hardFail(('Unsupported inventory "%s". Expected "ox_inventory".'):format(Config.Inventory))
    end
    if Config.Notify ~= 'ox_lib' then
        return hardFail(('Unsupported notifications "%s". Expected "ox_lib".'):format(Config.Notify))
    end

    -- Framework selection (Qbox-only for now)
    if Config.Framework ~= 'qbox' then
        return hardFail(('Unsupported framework "%s". Set Config.Framework = "qbox".'):format(Config.Framework))
    end

    -- Acquire core via helper
    local fw = require 'helpers.framework'
    if not fw.core() then
        return hardFail('Core not found. Ensure qb-core (Qbox bridge) is started before this resource.')
    end

    if Config.Debug then
        local coreFrom = fw.coreResource() or 'qb-core'
        bsnck.debug(('framework: using core from "%s"'):format(coreFrom))
    end

    -- Test that all helpers load
    local playerHelper = require 'helpers.player'
    local inv = require 'helpers.inventory'
    local notify = require 'helpers.notify'
    local db = require 'helpers.db'

    -- Clean startup log
    local name = Constants.Resource.Name
    local version = Constants.Resource.Version
    local fwPretty = capFirst(Config.Framework)
    local inventory = Config.Inventory
    local notifyLib = Config.Notify

    bsnck.info('┌───────────────────────────────────────┐')
    bsnck.info(('%s v%s'):format(name, version))
    bsnck.info('Cannabis Growing System')
    bsnck.info(('Framework: %s'):format(fwPretty))
    bsnck.info(('Inventory: %s | Notifications: %s'):format(inventory, notifyLib))
    bsnck.info('└───────────────────────────────────────┘')
    bsnck.info('✓ All helpers loaded successfully')

    -- Load weed system
    local Weed = require 'weed.server'
    bsnck.info('✓ Cannabis system loaded')

    -- Initialize plant system (load from DB and start growth tick)
    CreateThread(function()
        Wait(500) -- Brief wait for database to be ready
        Weed.loadAllPlants()
        Weed.loadDryingRacks()

        -- Start growth tick timer
        SetInterval(function()
            Weed.growthTick()
        end, Config.Weed.growth.updateIntervalSec * 1000)
    end)

    bsnck.info('✓ Resource initialized and ready!')

    -- ============================================================================
    -- AUTO-CLEANUP SYSTEM FOR ABANDONED PROCESSING STATIONS
    -- ============================================================================
    -- Automatically removes drying racks/stations from players who haven't
    -- logged in for X days (prevents database bloat over time)

    if Config.Weed.processing and Config.Weed.processing.autoCleanupDays and Config.Weed.processing.autoCleanupDays > 0 then
        CreateThread(function()
            -- Wait for initial startup to complete
            Wait(60000) -- Wait 1 minute after server start

            while true do
                Wait(3600000) -- Run every 1 hour

                local cutoffDays = Config.Weed.processing.autoCleanupDays
                local cutoffTime = os.time() - (cutoffDays * 24 * 60 * 60)

                -- Query inactive players (adjust this query based on your framework's player table structure)
                local inactivePlayers = db.query([[
                    SELECT citizenid FROM players
                    WHERE last_updated < FROM_UNIXTIME(?)
                ]], { cutoffTime })

                if inactivePlayers and #inactivePlayers > 0 then
                    local totalRemoved = 0

                    for _, playerData in ipairs(inactivePlayers) do
                        -- Remove their processing stations
                        local removed = db.execute([[
                            DELETE FROM bsnck_cannabis_processing_stations
                            WHERE citizenid = ?
                        ]], { playerData.citizenid })

                        if removed and removed > 0 then
                            totalRemoved = totalRemoved + removed
                        end
                    end

                    if totalRemoved > 0 then
                        -- Reload racks to update cache
                        Weed.loadDryingRacks()

                        -- Sync to all clients
                        local allRacks = {}
                        for _, rack in pairs(activeDryingRacks or {}) do
                            table.insert(allRacks, rack)
                        end
                        TriggerClientEvent(Constants.Events.SyncStations, -1, allRacks)

                        bsnck.info(('Auto-cleanup: Removed %d abandoned stations from %d inactive players'):format(
                            totalRemoved, #inactivePlayers
                        ))
                    end
                end
            end
        end)

        bsnck.info(('✓ Auto-cleanup enabled (removes stations from players inactive >%d days)'):format(Config.Weed.processing.autoCleanupDays))
    else
        bsnck.info('Auto-cleanup disabled in config')
    end
end)

-- ============================================================================
-- OX_INVENTORY SERVER EXPORT FOR SEED USAGE
-- ============================================================================

exports('useSeed', function(event, item, inventory, slot, data)
    if event == 'usingItem' then
        local source = inventory.id

        if Config.Debug then
            bsnck.debug(('useSeed export: event=%s, item=%s, source=%d'):format(event, item.name, source))
        end

        -- Build seed-to-strain mapping dynamically from config
        local strain = nil
        for strainKey, strainConfig in pairs(Config.Weed.strains) do
            if strainConfig.seedItem == item.name then
                strain = strainKey
                break
            end
        end

        if strain then
            -- Trigger the planting event
            TriggerEvent(Constants.Events.UseSeed, source, strain, item.name)

            if Config.Debug then
                bsnck.debug(('Seed usage triggered: strain=%s, item=%s'):format(strain, item.name))
            end
        end

        -- Return false to prevent ox_inventory from auto-consuming
        return false
    end
end)

-- ============================================================================
-- DRYING RACK EVENTS
-- ============================================================================

-- ============================================================================
-- DRYING RACK EVENTS
-- ============================================================================

RegisterNetEvent(Constants.Events.PlaceStation, function(itemName, coords)
    local src = source
    if itemName ~= Constants.Items.DryingRack then return end

    local inv = require 'helpers.inventory'
    local notify = require 'helpers.notify'

    if not inv.hasItem(src, itemName, 1) then
        notify.to(src, 'You do not have this item!', 'error', 3000)
        return
    end

    local Weed = require 'weed.server'
    local success, result = Weed.placeDryingRack(src, coords)

    if success then
        inv.removeItem(src, itemName, 1)
        notify.to(src, 'Drying rack placed!', 'success', 3000)
    else
        local msg = result == 'too_close' and 'Too close to another rack!' or 'Failed to place rack'
        notify.to(src, msg, 'error', 3000)
    end
end)

RegisterNetEvent(Constants.Events.OpenStationMenu, function(rackId)
    local src = source
    local Weed = require 'weed.server'

    if Config.Debug then
        bsnck.debug(('OpenStationMenu request: src=%d, rackId=%s'):format(src, tostring(rackId)))
    end

    local rack = Weed.getDryingRack(rackId)
    if not rack then
        local notify = require 'helpers.notify'
        notify.to(src, 'Rack not found!', 'error', 2000)
        return
    end

    -- Calculate drying progress and state (server-authoritative)
    local now = os.time()
    local isReady = false
    local progress = 0

    if rack.started_at and rack.ready_at then
        local total = rack.ready_at - rack.started_at
        local elapsed = now - rack.started_at

        if elapsed >= total then
            isReady = true
            progress = 100
        else
            progress = (elapsed / total) * 100
        end

        if Config.Debug then
            bsnck.debug(('Rack %s: now=%d, started=%d, ready=%d, elapsed=%d, total=%d, progress=%.1f%%, isReady=%s')
                :format(
                    rackId, now, rack.started_at, rack.ready_at, elapsed, total, progress, tostring(isReady)
                ))
        end
    end

    -- Add calculated state to rack data
    local rackWithState = {}
    for k, v in pairs(rack) do
        rackWithState[k] = v
    end
    rackWithState.isReady = isReady
    rackWithState.progress = progress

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

    -- Send to client with server-calculated state
    TriggerClientEvent(Constants.Events.OpenStationMenu, src, rackWithState, playerInfo)
end)

RegisterNetEvent(Constants.Events.StartDrying, function(rackId, amount)
    local src = source
    local Weed = require 'weed.server'

    if Config.Debug then
        bsnck.debug(('StartDrying event received: src=%d, rackId=%s, amount=%s'):format(src, tostring(rackId),
            tostring(amount)))
    end

    Weed.startDrying(src, rackId, amount)
end)

RegisterNetEvent(Constants.Events.CollectDried, function(rackId)
    local src = source
    local Weed = require 'weed.server'

    if Config.Debug then
        bsnck.debug(('CollectDried event received: src=%d, rackId=%s'):format(src, tostring(rackId)))
    end

    Weed.collectDried(src, rackId)
end)

RegisterNetEvent(Constants.Events.PickupStation, function(rackId)
    local src = source
    local Weed = require 'weed.server'
    local notify = require 'helpers.notify'

    if Config.Debug then
        bsnck.debug(('PickupStation event received: src=%d, rackId=%s'):format(src, tostring(rackId)))
    end

    if Weed.pickupRack(src, rackId) then
        notify.to(src, 'Rack picked up!', 'success', 2000)
    end
end)

-- ============================================================================
-- SYNC REQUEST (handles both plants and stations)
-- ============================================================================

RegisterNetEvent(Constants.Events.RequestSync, function()
    local src = source
    local Weed = require 'weed.server'

    Weed.syncPlantsToClient(src)
    Weed.syncRacksToClient(src) -- ADDED THIS LINE
end)

-- ============================================================================
-- DEBUG COMMANDS (only available when Config.Debug = true)
-- ============================================================================

if Config.Debug then
    -- === SYSTEM DIAGNOSTICS ===

    RegisterCommand(Constants.Commands.Test, function(source)
        if source <= 0 then
            bsnck.warn('Run this in-game, not from console.')
            return
        end

        local notify = require 'helpers.notify'
        local playerHelper = require 'helpers.player'

        local name = playerHelper.name(source)
        local id = playerHelper.id(source)
        local job = playerHelper.job(source)

        -- Test notification
        notify.to(source, ('Hello %s! Your ID: %s'):format(name, id), 'success', 5000)

        -- Console log
        bsnck.info(('Test command run by %s (%s)'):format(name, id))
        if job then
            bsnck.info(('  Job: %s (%s)'):format(job.label, job.grade.name))
        end
    end, false)

    RegisterCommand(Constants.Commands.TestNotify, function(source)
        if source <= 0 then
            bsnck.warn('Run this in-game, not from the console.')
            return
        end

        local notify = require 'helpers.notify'
        notify.to(source, 'This is a test notification!', 'success', 3000)
    end, false)

    -- === PLAYER MANAGEMENT (ADMIN) ===

    RegisterCommand(Constants.Commands.GetStats, function(source, args)
        if source <= 0 then
            bsnck.warn('Run this in-game, not from console.')
            return
        end

        local targetId = tonumber(args[1])
        if not targetId then
            local notify = require 'helpers.notify'
            notify.to(source, 'Usage: /weed:getstats [playerID]', 'error', 3000)
            return
        end

        local Weed = require 'weed.server'
        local notify = require 'helpers.notify'
        local playerHelper = require 'helpers.player'

        -- Check if target player exists
        if not playerHelper.exists(targetId) then
            notify.to(source, ('Player ID %d not found or offline'):format(targetId), 'error', 3000)
            return
        end

        local targetName = playerHelper.name(targetId)
        local data = Weed.getPlayerData(targetId)

        if data then
            local xpNeeded, nextLevel = Weed.getXPToNextLevel(targetId)
            local msg = ('%s (ID: %d)\nLevel: %d | XP: %d'):format(targetName, targetId, data.level, data.xp)
            if nextLevel then
                msg = msg .. ('\nNext Level: %d XP needed'):format(xpNeeded)
            else
                msg = msg .. '\nMAX LEVEL REACHED'
            end
            notify.to(source, msg, 'inform', 7000)
            bsnck.info(('Stats checked by admin %d: %s (ID: %d) - Level %d, XP %d'):format(
                source, data.citizenid, targetId, data.level, data.xp
            ))
        else
            notify.to(source, ('Failed to get stats for player %d'):format(targetId), 'error', 3000)
        end
    end, false)

    RegisterCommand(Constants.Commands.AddXP, function(source, args)
        if source <= 0 then
            bsnck.warn('Run this in-game, not from console.')
            return
        end

        local amount = tonumber(args[1]) or 10
        local Weed = require 'weed.server'
        local notify = require 'helpers.notify'

        local success, newLevel = Weed.addXP(source, amount)
        if success then
            if newLevel then
                notify.to(source, ('LEVEL UP! You are now Level %d!'):format(newLevel), 'success', 7000)
            else
                notify.to(source, ('Added %d XP!'):format(amount), 'success', 3000)
            end
        else
            notify.to(source, 'Failed to add XP', 'error', 3000)
        end
    end, false)

    RegisterCommand(Constants.Commands.SetLevel, function(source, args)
        if source <= 0 then
            bsnck.warn('Run this in-game, not from console.')
            return
        end

        local level = tonumber(args[1]) or 1
        local Weed = require 'weed.server'
        local notify = require 'helpers.notify'

        if Weed.setLevel(source, level) then
            notify.to(source, ('Level set to %d'):format(level), 'success', 3000)
        else
            notify.to(source, 'Failed to set level', 'error', 3000)
        end
    end, false)

    -- === PLANT MANAGEMENT (ADMIN) ===

    RegisterCommand(Constants.Commands.SpawnPlant, function(source)
        if source <= 0 then
            bsnck.warn('Run this in-game, not from console.')
            return
        end

        local Weed = require 'weed.server'
        local notify = require 'helpers.notify'

        -- Get player coords
        local ped = GetPlayerPed(source)
        local coords = GetEntityCoords(ped)
        local heading = GetEntityHeading(ped)

        -- Spawn test plant
        local success, result = Weed.spawnPlant(source, 'basic', {
            x = coords.x,
            y = coords.y,
            z = coords.z,
            heading = heading
        })

        if success then
            notify.to(source, ('Plant spawned! ID: %s'):format(result), 'success', 5000)
            bsnck.info(('Test plant spawned by source %d: %s'):format(source, result))
        else
            notify.to(source, ('Failed to spawn plant: %s'):format(result), 'error', 3000)
        end
    end, false)

    RegisterCommand(Constants.Commands.SpawnStage, function(source, args)
        if source <= 0 then
            bsnck.warn('Run this in-game, not from console.')
            return
        end

        local stage = tonumber(args[1]) or 1
        if stage < 1 or stage > 3 then
            local notify = require 'helpers.notify'
            notify.to(source, 'Invalid stage! Use 1, 2, or 3', 'error', 3000)
            return
        end

        local Weed = require 'weed.server'
        local notify = require 'helpers.notify'

        -- Get player coords
        local ped = GetPlayerPed(source)
        local coords = GetEntityCoords(ped)
        local heading = GetEntityHeading(ped)

        -- Spawn plant at basic strain
        local success, result = Weed.spawnPlant(source, 'basic', {
            x = coords.x,
            y = coords.y,
            z = coords.z,
            heading = heading
        })

        if success then
            -- Manually set the plant growth % (stage is calculated from this)
            local plant = Weed.getPlant(result)
            if plant then
                -- Set growth % based on desired stage
                if stage == 1 then
                    plant.growth = 15 -- Mid-seedling
                elseif stage == 2 then
                    plant.growth = 50 -- Mid-vegetative
                elseif stage == 3 then
                    plant.growth = 85 -- Mid-flowering
                end

                -- Calculate stage using utility function
                plant.stage = bsnck.calculateGrowthStage(plant.growth, Config.Weed.growth.stageBreaks)

                -- Update in database
                local db = require 'helpers.db'
                db.update([[
                    UPDATE bsnck_cannabis_active_plants
                    SET growth = ?
                    WHERE plant_id = ?
                ]], { plant.growth, result })

                -- Notify all clients to update
                TriggerClientEvent(Constants.Events.UpdatePlant, -1, plant)

                notify.to(source, ('Stage %d plant spawned! ID: %s'):format(stage, result), 'success', 5000)
            end
        else
            notify.to(source, ('Failed to spawn plant: %s'):format(result), 'error', 3000)
        end
    end, false)

    RegisterCommand(Constants.Commands.GrowPlant, function(source)
        if source <= 0 then
            bsnck.warn('Run this in-game, not from console.')
            return
        end

        local Weed = require 'weed.server'
        local notify = require 'helpers.notify'
        local playerHelper = require 'helpers.player'

        local citizenid = playerHelper.id(source)
        bsnck.info(('growplant: Getting plants for %s'):format(citizenid))

        local plants = Weed.getPlayerPlants(citizenid)
        bsnck.info(('growplant: Found %d plants'):format(#plants))

        if #plants == 0 then
            notify.to(source, 'You have no plants to grow', 'error', 3000)
            return
        end

        -- Get the plant ID, then get the ACTUAL cached plant
        local plantId = plants[1].plant_id
        local plant = Weed.getPlant(plantId)

        if not plant then
            notify.to(source, 'Plant not found in cache', 'error', 3000)
            return
        end

        bsnck.info(('growplant: Growing plant %s from %.1f%% to 100%%'):format(plant.plant_id, plant.growth))

        -- Store old growth for debugging
        local oldGrowth = plant.growth

        -- Modify the cached plant directly
        plant.growth = 100
        plant.last_update = os.time()

        -- Calculate stage using utility function
        plant.stage = bsnck.calculateGrowthStage(plant.growth, Config.Weed.growth.stageBreaks)

        bsnck.info(('growplant: Plant updated - Growth: %.1f%% -> %.1f%%, Stage: %d'):format(
            oldGrowth, plant.growth, plant.stage
        ))

        -- Update in database
        local db = require 'helpers.db'
        local success = db.update([[
            UPDATE bsnck_cannabis_active_plants
            SET growth = 100, last_update = ?
            WHERE plant_id = ?
        ]], { plant.last_update, plant.plant_id })

        bsnck.info(('growplant: DB update success=%s'):format(tostring(success)))

        -- Force sync to ALL clients
        bsnck.info('growplant: Broadcasting update to all clients...')
        TriggerClientEvent(Constants.Events.UpdatePlant, -1, plant)

        notify.to(source, ('Plant grown to 100%% (Stage %d)!'):format(plant.stage), 'success', 3000)
    end, false)

    bsnck.info('✓ Debug commands registered')
else
    bsnck.info('Debug mode disabled - commands not registered')
end
