-- weed/client.lua
-- Cannabis growing system - Client-side (visual plants and interactions)

local bsnck = require 'helpers.utils'
local Constants = require 'helpers.constants'

-- Active plant objects in the world
local activePlants = {}

-- ============================================================================
-- PLANT SPAWNING & MANAGEMENT
-- ============================================================================

--- Spawn a plant prop in the world
---@param plantId string Plant ID
---@param coords table {x, y, z, heading}
---@param stage number Growth stage (1-3)
---@return number|nil objectHandle
local function spawnPlantProp(plantId, coords, stage)
    local prop = Constants.PlantProps[stage] or Constants.PlantProps[1]

    -- Request model
    RequestModel(prop)
    while not HasModelLoaded(prop) do
        Wait(10)
    end

    -- Create object
    local obj = CreateObject(prop, coords.x, coords.y, coords.z - 1.0, false, false, false)

    if obj and obj ~= 0 then
        SetEntityHeading(obj, coords.heading or 0.0)
        PlaceObjectOnGroundProperly(obj)
        FreezeEntityPosition(obj, true)
        SetEntityAsMissionEntity(obj, true, true)

        if Config.Debug then
            bsnck.debug(('Spawned plant %s at stage %d'):format(plantId, stage))
        end

        return obj
    end

    return nil
end

--- Add a plant to the client
---@param plantData table Plant data from server
function AddPlant(plantData)
    if activePlants[plantData.plant_id] then
        if Config.Debug then
            bsnck.debug(('Plant %s already exists, updating instead'):format(plantData.plant_id))
        end
        UpdatePlant(plantData)
        return
    end

    local coords = json.decode(plantData.coords)
    local obj = spawnPlantProp(plantData.plant_id, coords, plantData.stage)

    if obj then
        activePlants[plantData.plant_id] = {
            object = obj,
            data = plantData,
            coords = coords
        }

        -- Add ox_target interaction
        exports.ox_target:addLocalEntity(obj, {
            {
                name = 'inspect_plant_' .. plantData.plant_id,
                icon = 'fa-solid fa-cannabis',
                label = 'Inspect Plant',
                plantId = plantData.plant_id,
                onSelect = function(data)
                    local pid = data.plantId or plantData.plant_id
                    if Config.Debug then
                        bsnck.debug(('Client sending inspect for plantId: %s'):format(tostring(pid)))
                    end
                    TriggerServerEvent(Constants.Events.InspectPlant, pid)
                end
            }
        })
    end
end

--- Update a plant's appearance (when stage changes)
---@param plantData table Updated plant data
function UpdatePlant(plantData)
    local plant = activePlants[plantData.plant_id]
    if not plant then return end

    -- Check if stage changed
    if plant.data.stage ~= plantData.stage then
        -- Delete old prop
        if DoesEntityExist(plant.object) then
            exports.ox_target:removeLocalEntity(plant.object)
            DeleteEntity(plant.object)
        end

        -- Spawn new prop for new stage
        local obj = spawnPlantProp(plantData.plant_id, plant.coords, plantData.stage)
        if obj then
            plant.object = obj

            -- Re-add ox_target
            exports.ox_target:addLocalEntity(obj, {
                {
                    name = 'inspect_plant',
                    icon = 'fa-solid fa-cannabis',
                    label = 'Inspect Plant',
                    onSelect = function()
                        TriggerServerEvent(Constants.Events.InspectPlant, plantData.plant_id)
                    end
                }
            })
        end
    end

    -- Update data
    plant.data = plantData
end

--- Remove a plant from the client
---@param plantId string Plant ID
function RemovePlant(plantId)
    local plant = activePlants[plantId]
    if not plant then return end

    -- Remove ox_target
    if DoesEntityExist(plant.object) then
        exports.ox_target:removeLocalEntity(plant.object)
        DeleteEntity(plant.object)
    end

    activePlants[plantId] = nil

    if Config.Debug then
        bsnck.debug(('Removed plant %s'):format(plantId))
    end
end

-- ============================================================================
-- SERVER EVENTS
-- ============================================================================

RegisterNetEvent(Constants.Events.AddPlant, function(plantData)
    AddPlant(plantData)
end)

RegisterNetEvent(Constants.Events.UpdatePlant, function(plantData)
    UpdatePlant(plantData)
end)

RegisterNetEvent(Constants.Events.RemovePlant, function(plantId)
    RemovePlant(plantId)
end)

RegisterNetEvent(Constants.Events.SyncPlants, function(plants)
    for plantId in pairs(activePlants) do
        RemovePlant(plantId)
    end

    for _, plantData in ipairs(plants) do
        AddPlant(plantData)
    end

    if Config.Debug then
        bsnck.debug(('Synced %d plants'):format(#plants))
    end
end)

RegisterNetEvent(Constants.Events.OpenPlantMenu, function(plantData, playerData)
    if not plantData or not playerData then return end

    local strain = Config.Weed.strains[plantData.strain]
    local strainName = strain and strain.name or plantData.strain

    -- Use utility function to get stage name
    local stageName = bsnck.getStageName(plantData.stage)

    local menuOptions = {
        {
            title = 'Statistics',
            description = 'Click to view your growing statistics',
            icon = 'chart-bar',
            iconColor = 'purple',
            onSelect = function()
                -- Calculate tier info from playerData (if mastery exists)
                local strainMastery = playerData.strain_mastery and playerData.strain_mastery[plantData.strain]
                local tierInfo = {
                    tier = 0,
                    title = 'Beginner',
                    harvests = 0,
                    nextHarvests = 5,
                    bonus = 'None'
                }

                if strainMastery then
                    local harvests = strainMastery.harvested or 0
                    tierInfo.harvests = harvests

                    -- Determine tier based on harvests
                    if harvests >= 25 then
                        tierInfo.tier = 4
                        tierInfo.title = 'Legendary Grower'
                        tierInfo.nextHarvests = nil -- Max tier
                        tierInfo.bonus = '+5% yield, +2% THC, Best genetics'
                    elseif harvests >= 15 then
                        tierInfo.tier = 3
                        tierInfo.title = 'Master Grower'
                        tierInfo.nextHarvests = 25
                        tierInfo.bonus = '+3% yield, +1% THC'
                    elseif harvests >= 10 then
                        tierInfo.tier = 2
                        tierInfo.title = 'Experienced Grower'
                        tierInfo.nextHarvests = 15
                        tierInfo.bonus = '+2% yield'
                    elseif harvests >= 5 then
                        tierInfo.tier = 1
                        tierInfo.title = 'Novice Grower'
                        tierInfo.nextHarvests = 10
                        tierInfo.bonus = 'Better genetics'
                    else
                        tierInfo.nextHarvests = 5
                    end
                end

                local statsOptions = {
                    -- Level Progress
                    {
                        title = ('Level %d / 10'):format(playerData.level),
                        description = playerData.nextLevel and
                            ('XP: %d | Next: %d'):format(playerData.xp, playerData.xp + playerData.xpNeeded) or
                            'Maximum Level Reached!',
                        icon = 'trophy',
                        iconColor = 'gold',
                        progress = (playerData.level / 10) * 100,
                        colorScheme = 'yellow',
                        readOnly = true
                    },
                    -- Strain Mastery
                    {
                        title = ('Tier %d: %s'):format(tierInfo.tier, tierInfo.title),
                        description = tierInfo.nextHarvests and
                            ('%d/%d harvests to next tier'):format(tierInfo.harvests, tierInfo.nextHarvests) or
                            'Maximum Tier Achieved!',
                        icon = 'star',
                        iconColor = 'purple',
                        progress = tierInfo.nextHarvests and (tierInfo.harvests / tierInfo.nextHarvests * 100) or 100,
                        colorScheme = 'purple',
                        readOnly = true
                    },
                    -- Active Bonuses
                    {
                        title = 'Active Bonuses',
                        description = tierInfo.bonus,
                        icon = 'bolt',
                        iconColor = 'green',
                        readOnly = true
                    }
                }

                lib.registerContext({
                    id = 'player_stats_menu',
                    title = 'Growing Statistics',
                    menu = 'plant_inspection_menu',
                    options = statsOptions
                })

                lib.showContext('player_stats_menu')
            end
        },
        {
            title = ('Growth Progress (%s)'):format(stageName),
            description = ('%.1f%%'):format(plantData.growth),
            icon = 'chart-line',
            progress = plantData.growth,
            colorScheme = plantData.growth >= 100 and 'green' or 'blue',
            readOnly = true
        },
        {
            title = 'Health',
            description = ('%.1f%%'):format(plantData.health),
            icon = 'heart',
            progress = plantData.health,
            colorScheme = plantData.health >= 75 and 'green' or (plantData.health >= 50 and 'yellow' or 'red'),
            readOnly = true
        },
        {
            title = 'Feed Plant',
            description = ('Hunger: %.1f%%'):format(plantData.hunger),
            icon = 'drumstick-bite',
            progress = plantData.hunger,
            colorScheme = plantData.hunger >= 50 and 'green' or (plantData.hunger >= 25 and 'yellow' or 'red'),
            disabled = plantData.hunger >= 100,
            onSelect = function()
                local feedingConfig = Config.Weed.feeding
                local anim = Constants.Animations.Feeding
                local ped = PlayerPedId()

                -- Request animation
                RequestAnimDict(anim.dict)
                while not HasAnimDictLoaded(anim.dict) do
                    Wait(10)
                end

                lib.hideContext() -- Hide NOW, right before progress bar
                TaskPlayAnim(ped, anim.dict, anim.anim, 8.0, -8.0, -1, 1, 0, false,
                    false, false)

                -- Show progress bar
                if lib.progressBar({
                        duration = feedingConfig.duration,
                        label = 'Feeding plant...',
                        useWhileDead = false,
                        canCancel = feedingConfig.canCancel,
                        disable = {
                            car = true,
                            move = true,
                            combat = true
                        }
                    }) then
                    -- Success
                    ClearPedTasks(ped)
                    TriggerServerEvent(Constants.Events.FeedPlant, plantData.plant_id, true)
                else
                    -- Cancelled
                    ClearPedTasks(ped)
                    lib.notify({
                        description = 'Feeding cancelled',
                        type = 'error',
                        duration = 2000
                    })
                end
            end
        },
        {
            title = 'Water Plant',
            description = ('Thirst: %.1f%%'):format(plantData.thirst),
            icon = 'droplet',
            progress = plantData.thirst,
            colorScheme = plantData.thirst >= 50 and 'green' or (plantData.thirst >= 25 and 'yellow' or 'red'),
            disabled = plantData.thirst >= 100,
            onSelect = function()
                local wateringConfig = Config.Weed.watering
                local anim = Constants.Animations.Watering
                local ped = PlayerPedId()

                -- Spawn watering can prop using Constants
                local propModel = Constants.AnimationProps.WateringCan
                RequestModel(propModel)
                while not HasModelLoaded(propModel) do
                    Wait(10)
                end

                local propObj = CreateObject(propModel, 0, 0, 0, true, true, true)
                local boneIndex = GetPedBoneIndex(ped, 28422)
                AttachEntityToEntity(propObj, ped, boneIndex, 0.05, 0.05, -0.05, -90.0, 0.0, 0.0, true, true, false, true,
                    1, true)

                -- Request animation
                RequestAnimDict(anim.dict)
                while not HasAnimDictLoaded(anim.dict) do
                    Wait(10)
                end

                lib.hideContext() -- Hide NOW, right before progress bar
                TaskPlayAnim(ped, anim.dict, anim.anim, 8.0, -8.0, -1, 1, 0,
                    false, false, false)

                if lib.progressBar({
                        duration = wateringConfig.duration,
                        label = 'Watering plant...',
                        useWhileDead = false,
                        canCancel = wateringConfig.canCancel,
                        disable = {
                            car = true,
                            move = true,
                            combat = true
                        }
                    }) then
                    ClearPedTasks(ped)
                    DeleteObject(propObj)
                    SetModelAsNoLongerNeeded(propModel)
                    TriggerServerEvent(Constants.Events.WaterPlant, plantData.plant_id, true)
                else
                    ClearPedTasks(ped)
                    DeleteObject(propObj)
                    SetModelAsNoLongerNeeded(propModel)
                    lib.notify({
                        description = 'Watering cancelled',
                        type = 'error',
                        duration = 2000
                    })
                end
            end
        }
    }

    -- LST
    if plantData.stage == 1 and not plantData.lst_applied and playerData.level >= Config.Weed.lst.unlockLevel then
        table.insert(menuOptions, {
            title = 'Apply LST (Bud Clips)',
            description = 'Low-Stress Training - Increases THC',
            icon = 'scissors',
            iconColor = 'purple',
            onSelect = function()
                lib.hideContext()

                -- Check if player has bud clips
                local hasBudClips = exports.ox_inventory:Search('count', Constants.Items.BudClips) > 0

                if not hasBudClips then
                    lib.notify({
                        description = 'You need bud clips to apply LST!',
                        type = 'error',
                        duration = 3000
                    })
                    return
                end

                local lstConfig = Config.Weed.lstAction
                local anim = Constants.Animations.ApplyingLST
                local ped = PlayerPedId()

                -- Request animation
                RequestAnimDict(anim.dict)
                while not HasAnimDictLoaded(anim.dict) do
                    Wait(10)
                end

                -- Play animation
                TaskPlayAnim(ped, anim.dict, anim.anim, 8.0, -8.0, -1, 1, 0, false, false,
                    false)

                -- Show progress bar
                if lib.progressBar({
                        duration = lstConfig.duration,
                        label = 'Applying LST clips...',
                        useWhileDead = false,
                        canCancel = lstConfig.canCancel,
                        disable = {
                            car = true,
                            move = true,
                            combat = true
                        }
                    }) then
                    -- Success
                    ClearPedTasks(ped)
                    TriggerServerEvent(Constants.Events.ApplyLST, plantData.plant_id)
                else
                    -- Cancelled
                    ClearPedTasks(ped)
                    lib.notify({
                        description = 'LST application cancelled',
                        type = 'error',
                        duration = 2000
                    })
                end
            end
        })
    elseif plantData.stage == 1 and not plantData.lst_applied and playerData.level < Config.Weed.lst.unlockLevel then
        table.insert(menuOptions, {
            title = 'Apply LST (Bud Clips)',
            description = ('Requires Level %d'):format(Config.Weed.lst.unlockLevel),
            icon = 'lock',
            iconColor = 'red',
            disabled = true
        })
    end

    -- Trellis
    if plantData.stage == 2 and not plantData.trellis_applied and playerData.level >= Config.Weed.trellis.unlockLevel then
        table.insert(menuOptions, {
            title = 'Apply Trellis Net',
            description = 'Supports growth - Increases yield',
            icon = 'border-all',
            iconColor = 'green',
            onSelect = function()
                lib.hideContext()

                -- Check if player has trellis net
                local hasTrellisNet = exports.ox_inventory:Search('count', Constants.Items.TrellisNet) > 0

                if not hasTrellisNet then
                    lib.notify({
                        description = 'You need a trellis net to apply SCROG!',
                        type = 'error',
                        duration = 3000
                    })
                    return
                end

                local trellisConfig = Config.Weed.trellisAction
                local anim = Constants.Animations.ApplyingTrellis
                local ped = PlayerPedId()

                -- Request animation
                RequestAnimDict(anim.dict)
                while not HasAnimDictLoaded(anim.dict) do
                    Wait(10)
                end

                -- Play animation
                TaskPlayAnim(ped, anim.dict, anim.anim, 8.0, -8.0, -1, 1, 0, false,
                    false, false)

                -- Show progress bar
                if lib.progressBar({
                        duration = trellisConfig.duration,
                        label = 'Installing trellis net...',
                        useWhileDead = false,
                        canCancel = trellisConfig.canCancel,
                        disable = {
                            car = true,
                            move = true,
                            combat = true
                        }
                    }) then
                    -- Success
                    ClearPedTasks(ped)
                    TriggerServerEvent(Constants.Events.ApplyTrellis, plantData.plant_id)
                else
                    -- Cancelled
                    ClearPedTasks(ped)
                    lib.notify({
                        description = 'Trellis installation cancelled',
                        type = 'error',
                        duration = 2000
                    })
                end
            end
        })
    elseif plantData.stage == 2 and not plantData.trellis_applied and playerData.level < Config.Weed.trellis.unlockLevel then
        table.insert(menuOptions, {
            title = 'Apply Trellis Net',
            description = ('Requires Level %d'):format(Config.Weed.trellis.unlockLevel),
            icon = 'lock',
            iconColor = 'red',
            disabled = true
        })
    end

    -- FIM (if enabled in config)
    if Config.Weed.fim.enabled then
        if plantData.stage == 1 and not plantData.fim_applied and playerData.level >= Config.Weed.fim.unlockLevel then
            table.insert(menuOptions, {
                title = 'Apply FIM (Topping)',
                description = 'Fimming technique - Increases yield',
                icon = 'cut',
                iconColor = 'orange',
                onSelect = function()
                    lib.hideContext()

                    local fimConfig = Config.Weed.fimAction
                    local anim = Constants.Animations.ApplyingFIM
                    local ped = PlayerPedId()

                    -- Request animation
                    RequestAnimDict(anim.dict)
                    while not HasAnimDictLoaded(anim.dict) do
                        Wait(10)
                    end

                    -- Play animation
                    TaskPlayAnim(ped, anim.dict, anim.anim, 8.0, -8.0, -1, 1, 0, false,
                        false, false)

                    -- Show progress bar
                    if lib.progressBar({
                            duration = fimConfig.duration,
                            label = 'Performing FIM technique...',
                            useWhileDead = false,
                            canCancel = fimConfig.canCancel,
                            disable = {
                                car = true,
                                move = true,
                                combat = true
                            }
                        }) then
                        -- Success
                        ClearPedTasks(ped)
                        TriggerServerEvent(Constants.Events.ApplyFIM, plantData.plant_id)
                    else
                        -- Cancelled
                        ClearPedTasks(ped)
                        lib.notify({
                            description = 'FIM technique cancelled',
                            type = 'error',
                            duration = 2000
                        })
                    end
                end
            })
        elseif plantData.stage == 1 and not plantData.fim_applied and playerData.level < Config.Weed.fim.unlockLevel then
            table.insert(menuOptions, {
                title = 'Apply FIM (Topping)',
                description = ('Requires Level %d'):format(Config.Weed.fim.unlockLevel),
                icon = 'lock',
                iconColor = 'red',
                disabled = true
            })
        end
    end

    -- Show applied modifiers
    if plantData.lst_applied then
        table.insert(menuOptions, {
            title = 'LST Applied',
            description = ('THC Bonus: +%.1f%%'):format(Config.Weed.lst.thcBonus),
            icon = 'check-circle',
            iconColor = 'green',
            readOnly = true
        })
    end

    if plantData.trellis_applied then
        table.insert(menuOptions, {
            title = 'Trellis Applied',
            description = ('Yield Bonus: +%.1f%%'):format(Config.Weed.trellis.yieldBonus),
            icon = 'check-circle',
            iconColor = 'green',
            readOnly = true
        })
    end

    if plantData.fim_applied then
        table.insert(menuOptions, {
            title = 'FIM Applied',
            description = ('Yield Bonus: +%.1f%%'):format(Config.Weed.fim.yieldBonus),
            icon = 'check-circle',
            iconColor = 'green',
            readOnly = true
        })
    end

    -- Harvest
    if plantData.growth >= 100 then
        table.insert(menuOptions, {
            title = 'Harvest Plant',
            description = 'Plant is ready to harvest!',
            icon = 'hand-holding-heart',
            iconColor = 'green',
            onSelect = function()
                lib.hideContext()

                -- Check if player has shears
                local hasShears = exports.ox_inventory:Search('count', Constants.Items.Shears) > 0

                if not hasShears then
                    lib.notify({
                        description = 'You need shears to harvest plants!',
                        type = 'error',
                        duration = 3000
                    })
                    return
                end

                local harvestConfig = Config.Weed.harvestAction
                local anim = Constants.Animations.Harvesting
                local ped = PlayerPedId()

                -- Request animation
                RequestAnimDict(anim.dict)
                while not HasAnimDictLoaded(anim.dict) do
                    Wait(10)
                end

                -- Play animation
                TaskPlayAnim(ped, anim.dict, anim.anim, 8.0, -8.0, -1, 1, 0, false,
                    false, false)

                -- Show progress bar
                if lib.progressBar({
                        duration = harvestConfig.duration,
                        label = 'Harvesting plant...',
                        useWhileDead = false,
                        canCancel = harvestConfig.canCancel,
                        disable = {
                            car = true,
                            move = true,
                            combat = true
                        }
                    }) then
                    -- Success
                    ClearPedTasks(ped)
                    TriggerServerEvent(Constants.Events.HarvestPlant, plantData.plant_id)
                else
                    -- Cancelled
                    ClearPedTasks(ped)
                    lib.notify({
                        description = 'Harvest cancelled',
                        type = 'error',
                        duration = 2000
                    })
                end
            end
        })
    end

    -- Destroy
    table.insert(menuOptions, {
        title = 'Destroy Plant',
        description = 'Permanently remove this plant',
        icon = 'trash',
        iconColor = 'red',
        onSelect = function()
            local alert = lib.alertDialog({
                header = 'Destroy Plant?',
                content = 'Are you sure? This cannot be undone.',
                centered = true,
                cancel = true
            })

            if alert == 'confirm' then
                lib.hideContext() -- Hide menu before progress bar

                local ped = PlayerPedId()

                -- Play destroy animation (same as planting but reversed feeling)
                local anim = Constants.Animations.Planting
                RequestAnimDict(anim.dict)
                while not HasAnimDictLoaded(anim.dict) do
                    Wait(10)
                end

                TaskPlayAnim(ped, anim.dict, anim.anim, 8.0, -8.0, -1, 1, 0, false, false, false)

                -- Show progress bar
                local destroyConfig = Config.Weed.destroyAction
                if lib.progressBar({
                        duration = destroyConfig.duration,
                        label = 'Destroying plant...',
                        useWhileDead = false,
                        canCancel = destroyConfig.canCancel,
                        disable = {
                            car = true,
                            move = true,
                            combat = true
                        }
                    }) then
                    -- Success - destroy the plant
                    ClearPedTasks(ped)
                    TriggerServerEvent(Constants.Events.DestroyPlant, plantData.plant_id)
                else
                    -- Cancelled
                    ClearPedTasks(ped)
                    lib.notify({
                        description = 'Destruction cancelled',
                        type = 'inform',
                        duration = 2000
                    })
                end
            end
        end
    })

    lib.registerContext({
        id = 'plant_inspection_menu',
        title = strainName,
        options = menuOptions
    })

    lib.showContext('plant_inspection_menu')
end)

-- ============================================================================
-- SEED USAGE DETECTION
-- ============================================================================

--- Validate placement location (client-side checks)
---@param coords vector3 Coordinates to validate
---@return boolean valid, string|nil errorMessage
local function validateClientPlacement(coords)
    -- Check if player is in water
    if IsEntityInWater(PlayerPedId()) then
        return false, "You can't plant in water!"
    end

    -- Check if player is in interior
    if GetInteriorFromEntity(PlayerPedId()) ~= 0 then
        return false, "You can't plant indoors!"
    end

    -- Check ground level (make sure we're on solid ground)
    local groundZ = coords.z
    local testZ = coords.z + 2.0 -- Start 2m above
    local foundGround, groundCoords = GetGroundZFor_3dCoord(coords.x, coords.y, testZ, false)

    if not foundGround then
        return false, "You must be on solid ground to plant!"
    end

    -- Check if too far above ground (prevent floating plants)
    local heightAboveGround = coords.z - groundCoords
    if heightAboveGround > 1.0 then
        return false, "You're too high above the ground!"
    end

    return true
end

--- Get planting position in front of player
---@return table coords {x, y, z, heading}
local function getPlacementPosition()
    local ped = PlayerPedId()
    local pedCoords = GetEntityCoords(ped)
    local pedHeading = GetEntityHeading(ped)
    local pedForward = GetEntityForwardVector(ped)

    -- Place 1.0 meter in front of player
    local plantCoords = pedCoords + (pedForward * 1.0)

    -- Get proper ground Z coordinate
    local foundGround, groundZ = GetGroundZFor_3dCoord(plantCoords.x, plantCoords.y, plantCoords.z + 2.0, false)

    if foundGround then
        plantCoords = vector3(plantCoords.x, plantCoords.y, groundZ)
    end

    return {
        x = plantCoords.x,
        y = plantCoords.y,
        z = plantCoords.z,
        heading = pedHeading
    }
end

-- Seed-to-strain mapping from config
local SEED_ITEMS = {}
for strainKey, strainConfig in pairs(Config.Weed.strains) do
    if strainConfig.seedItem then
        SEED_ITEMS[strainConfig.seedItem] = strainKey
    end
end

RegisterNetEvent('ox_inventory:usedItem', function(itemName, slotId, metadata)
    -- Check if it's a seed
    local strain = SEED_ITEMS[itemName]

    if strain then
        local hasPot = exports.ox_inventory:Search('count', Constants.Items.PlantPot) > 0

        if not hasPot then
            lib.notify({
                description = 'You need a plant pot to plant seeds!',
                type = 'error',
                duration = 3000
            })
            return
        end

        -- Get placement position (in front of player)
        local plantCoords = getPlacementPosition()

        -- Validate placement (water, interior, ground checks)
        local valid, errorMsg = validateClientPlacement(vector3(plantCoords.x, plantCoords.y, plantCoords.z))
        if not valid then
            lib.notify({
                description = errorMsg or 'Invalid planting location!',
                type = 'error',
                duration = 3000
            })
            return
        end

        local strainData = Config.Weed.strains[strain]
        local strainName = strainData and strainData.name or 'Cannabis'

        local ped = PlayerPedId()
        local plantingConfig = Config.Weed.planting
        local anim = Constants.Animations.Planting

        local animDict = anim.dict
        local animName = anim.anim

        RequestAnimDict(animDict)
        while not HasAnimDictLoaded(animDict) do
            Wait(10)
        end

        TaskPlayAnim(ped, animDict, animName, 8.0, -8.0, -1, 1, 0, false, false, false)

        if lib.progressBar({
                duration = plantingConfig.duration,
                label = 'Planting ' .. strainName .. ' seed...',
                useWhileDead = false,
                canCancel = plantingConfig.canCancel,
                disable = {
                    car = true,
                    move = true,
                    combat = true
                }
            }) then
            ClearPedTasks(ped)
            TriggerServerEvent(Constants.Events.UseSeed, strain, itemName, plantCoords)
        else
            ClearPedTasks(ped)
            lib.notify({
                description = 'Planting cancelled',
                type = 'error',
                duration = 2000
            })
        end

        -- Check if it's a drying rack
    elseif itemName == Constants.Items.DryingRack then
        local coords = getPlacementPosition()
        local valid, errorMsg = validateClientPlacement(vector3(coords.x, coords.y, coords.z))

        if not valid then
            lib.notify({ description = errorMsg or 'Invalid location!', type = 'error', duration = 3000 })
            return
        end

        local ped = PlayerPedId()
        local anim = Constants.Animations.PlacingStation

        RequestAnimDict(anim.dict)
        while not HasAnimDictLoaded(anim.dict) do Wait(10) end

        TaskPlayAnim(ped, anim.dict, anim.anim, 8.0, -8.0, -1, 1, 0, false, false, false)

        if lib.progressBar({
                duration = 5000,
                label = 'Placing drying rack...',
                useWhileDead = false,
                canCancel = true,
                disable = { car = true, move = true, combat = true }
            }) then
            ClearPedTasks(ped)
            TriggerServerEvent(Constants.Events.PlaceStation, itemName, coords)
        else
            ClearPedTasks(ped)
            lib.notify({ description = 'Placement cancelled', type = 'error', duration = 2000 })
        end
    end
end)


-- ============================================================================
-- DRYING RACK SYSTEM
-- ============================================================================

local activeDryingRacks = {}

--- Spawn drying rack prop
local function spawnRackProp(rackId, coords)
    local prop = Constants.StationProps.DryingRack

    RequestModel(prop)
    while not HasModelLoaded(prop) do Wait(10) end

    local obj = CreateObject(prop, coords.x, coords.y, coords.z - 1.0, false, false, false)

    if obj and obj ~= 0 then
        SetEntityHeading(obj, coords.heading or 0.0)
        PlaceObjectOnGroundProperly(obj)
        FreezeEntityPosition(obj, true)
        SetEntityAsMissionEntity(obj, true, true)
        return obj
    end
    return nil
end

--- Add rack with new menu system
local function AddDryingRack(rackData)
    if activeDryingRacks[rackData.station_id] then
        UpdateDryingRack(rackData)
        return
    end

    local coords = json.decode(rackData.coords)
    local obj = spawnRackProp(rackData.station_id, coords)

    if obj then
        activeDryingRacks[rackData.station_id] = {
            object = obj,
            data = rackData,
            coords = coords
        }

        -- Add ox_target - now requests from SERVER
        exports.ox_target:addLocalEntity(obj, {
            {
                name = 'open_drying_rack_menu',
                icon = 'fa-solid fa-cannabis',
                label = 'Open Drying Rack',
                rackId = rackData.station_id,
                onSelect = function(data)
                    local rackId = data.rackId
                    if Config.Debug then
                        print('[DEBUG] Rack target clicked, requesting from server:', rackId)
                    end
                    -- Ask SERVER for current state (server-authoritative)
                    TriggerServerEvent(Constants.Events.OpenStationMenu, rackId)
                end
            }
        })
    end
end

--- Calculate drying progress percentage
local function calculateDryingProgress(rack)
    if not rack.started_at or not rack.ready_at then
        return 0
    end

    local now = GetGameTimer() / 1000
    local total = rack.ready_at - rack.started_at
    local elapsed = now - rack.started_at

    if elapsed >= total then
        return 100
    end

    return (elapsed / total) * 100
end

--- Open drying rack menu (triggered by server)
RegisterNetEvent(Constants.Events.OpenStationMenu, function(rackData, playerData)
    if not rackData or not playerData then return end

    local rack = activeDryingRacks[rackData.station_id]
    if not rack then return end

    local menuOptions = {
        -- Statistics Option (same as plants)
        {
            title = 'Statistics',
            description = 'Click to view your growing statistics',
            icon = 'chart-bar',
            iconColor = 'purple',
            onSelect = function()
                -- Calculate tier info from playerData
                local tierInfo = {
                    tier = 0,
                    title = 'Beginner',
                    harvests = 0,
                    nextHarvests = 5,
                    bonus = 'None'
                }

                -- Determine tier based on harvests (example - adjust based on your mastery system)
                local strainMastery = playerData.strain_mastery and playerData.strain_mastery['basic'] or
                    { harvested = 0 }
                local harvests = strainMastery.harvested or 0
                tierInfo.harvests = harvests

                if harvests >= 25 then
                    tierInfo.tier = 4
                    tierInfo.title = 'Legendary Grower'
                    tierInfo.nextHarvests = nil
                    tierInfo.bonus = '+5% yield, +2% THC, Best genetics'
                elseif harvests >= 15 then
                    tierInfo.tier = 3
                    tierInfo.title = 'Master Grower'
                    tierInfo.nextHarvests = 25
                    tierInfo.bonus = '+3% yield, +1% THC'
                elseif harvests >= 10 then
                    tierInfo.tier = 2
                    tierInfo.title = 'Experienced Grower'
                    tierInfo.nextHarvests = 15
                    tierInfo.bonus = '+2% yield'
                elseif harvests >= 5 then
                    tierInfo.tier = 1
                    tierInfo.title = 'Novice Grower'
                    tierInfo.nextHarvests = 10
                    tierInfo.bonus = 'Better genetics'
                else
                    tierInfo.nextHarvests = 5
                end

                local statsOptions = {
                    {
                        title = ('Level %d / 10'):format(playerData.level),
                        description = playerData.nextLevel and
                            ('XP: %d | Next: %d'):format(playerData.xp, playerData.xp + playerData.xpNeeded) or
                            'Maximum Level Reached!',
                        icon = 'trophy',
                        iconColor = 'gold',
                        progress = (playerData.level / 10) * 100,
                        colorScheme = 'yellow',
                        readOnly = true
                    },
                    {
                        title = ('Tier %d: %s'):format(tierInfo.tier, tierInfo.title),
                        description = tierInfo.nextHarvests and
                            ('%d/%d harvests to next tier'):format(tierInfo.harvests, tierInfo.nextHarvests) or
                            'Maximum Tier Achieved!',
                        icon = 'star',
                        iconColor = 'purple',
                        progress = tierInfo.nextHarvests and (tierInfo.harvests / tierInfo.nextHarvests * 100) or 100,
                        colorScheme = 'purple',
                        readOnly = true
                    },
                    {
                        title = 'Active Bonuses',
                        description = tierInfo.bonus,
                        icon = 'bolt',
                        iconColor = 'green',
                        readOnly = true
                    }
                }

                lib.registerContext({
                    id = 'rack_stats_menu',
                    title = 'Growing Statistics',
                    menu = 'drying_rack_menu',
                    options = statsOptions
                })

                lib.showContext('rack_stats_menu')
            end
        }
    }

    -- Drying Progress Section (using SERVER state)
    local budCount = rackData.buds_data and #rackData.buds_data or 0
    local isReady = rackData.isReady or false -- Server told us if it's ready

    if budCount == 0 then
        -- Empty rack
        table.insert(menuOptions, {
            title = 'Drying Progress',
            description = 'Empty',
            icon = 'wind',
            iconColor = 'gray',
            readOnly = true
        })
    elseif isReady then
        -- Ready to collect (server confirmed)
        table.insert(menuOptions, {
            title = 'Drying Progress',
            description = 'Ready to collect!',
            icon = 'check-circle',
            iconColor = 'green',
            progress = 100,
            colorScheme = 'green',
            readOnly = true
        })
    else
        -- Currently drying - show progress bar
        local progress = rackData.progress or 0
        table.insert(menuOptions, {
            title = 'Drying Progress',
            description = ('%d buds drying - %.1f%% complete'):format(budCount, progress),
            icon = 'wind',
            iconColor = 'blue',
            progress = progress,
            colorScheme = 'blue',
            readOnly = true
        })
    end

    -- Start Drying Button (only if empty)
    if budCount == 0 then
        table.insert(menuOptions, {
            title = 'Start Drying',
            description = 'Place buds on rack',
            icon = 'play',
            iconColor = 'green',
            onSelect = function()
                lib.hideContext()

                -- Get max capacity from config
                local maxCap = Config.Weed.processing.drying.maxCapacity

                -- Count player's raw buds
                local rawBudCount = 0
                -- Check each strain's harvestItem directly
                for strainKey, strainConfig in pairs(Config.Weed.strains) do
                    if strainConfig.harvestItem then
                        local count = exports.ox_inventory:Search('count', strainConfig.harvestItem) or 0
                        rawBudCount = rawBudCount + count
                    end
                end

                if rawBudCount == 0 then
                    lib.notify({
                        description = 'You have no raw buds to dry!',
                        type = 'error',
                        duration = 3000
                    })
                    return
                end

                -- Show input dialog
                local input = lib.inputDialog('Start Drying', {
                    {
                        type = 'number',
                        label = ('How many buds to dry? (1-%d)'):format(maxCap),
                        description = ('You have %d raw buds'):format(rawBudCount),
                        required = true,
                        min = 1,
                        max = maxCap
                    }
                })

                if not input or not input[1] then return end

                local amount = tonumber(input[1])
                if not amount or amount < 1 or amount > maxCap then
                    lib.notify({
                        description = 'Invalid amount!',
                        type = 'error',
                        duration = 2000
                    })
                    return
                end

                -- Send to server
                TriggerServerEvent(Constants.Events.StartDrying, rackData.station_id, amount)
            end
        })
    end

    -- Collect Dried Buds (only if ready - SERVER CONFIRMED)
    if budCount > 0 and isReady then
        table.insert(menuOptions, {
            title = 'Collect Dried Buds',
            description = ('Retrieve %d dried buds'):format(budCount),
            icon = 'hand-holding',
            iconColor = 'green',
            onSelect = function()
                lib.hideContext()

                local ped = PlayerPedId()
                local anim = Constants.Animations.Collecting

                RequestAnimDict(anim.dict)
                while not HasAnimDictLoaded(anim.dict) do Wait(10) end

                TaskPlayAnim(ped, anim.dict, anim.anim, 8.0, -8.0, -1, 1, 0, false, false, false)

                if lib.progressBar({
                        duration = Config.Weed.processing.drying.collectDuration,
                        label = 'Collecting dried buds...',
                        useWhileDead = false,
                        canCancel = true,
                        disable = { car = true, move = true, combat = true }
                    }) then
                    ClearPedTasks(ped)
                    TriggerServerEvent(Constants.Events.CollectDried, rackData.station_id)
                else
                    ClearPedTasks(ped)
                end
            end
        })
    end

    -- Pickup Rack Button (always available)
    table.insert(menuOptions, {
        title = 'Pickup Rack',
        description = 'Remove this station',
        icon = 'box',
        iconColor = 'red',
        onSelect = function()
            -- Build confirmation message
            local confirmMsg = 'Are you sure you want to pick up this drying rack?'
            if budCount > 0 and not isReady then
                confirmMsg = confirmMsg ..
                    ('\n\nThis will cancel drying and return %d buds to your inventory.'):format(budCount)
            end

            local alert = lib.alertDialog({
                header = 'Pickup Rack?',
                content = confirmMsg,
                centered = true,
                cancel = true
            })

            if alert == 'confirm' then
                lib.hideContext()

                local ped = PlayerPedId()
                local anim = Constants.Animations.PlacingStation

                RequestAnimDict(anim.dict)
                while not HasAnimDictLoaded(anim.dict) do Wait(10) end

                TaskPlayAnim(ped, anim.dict, anim.anim, 8.0, -8.0, -1, 1, 0, false, false, false)

                if lib.progressBar({
                        duration = 3000,
                        label = 'Picking up rack...',
                        useWhileDead = false,
                        canCancel = true,
                        disable = { car = true, move = true, combat = true }
                    }) then
                    ClearPedTasks(ped)
                    TriggerServerEvent(Constants.Events.PickupStation, rackData.station_id)
                else
                    ClearPedTasks(ped)
                end
            end
        end
    })

    -- Register and show menu
    lib.registerContext({
        id = 'drying_rack_menu',
        title = 'Drying Rack',
        options = menuOptions
    })

    lib.showContext('drying_rack_menu')
end)

--- Update rack
function UpdateDryingRack(rackData)
    local rack = activeDryingRacks[rackData.station_id]
    if rack then
        rack.data = rackData
    end
end

--- Remove rack
function RemoveDryingRack(rackId)
    local rack = activeDryingRacks[rackId]
    if not rack then return end

    if DoesEntityExist(rack.object) then
        exports.ox_target:removeLocalEntity(rack.object)
        DeleteEntity(rack.object)
    end

    activeDryingRacks[rackId] = nil
end

-- Events
RegisterNetEvent(Constants.Events.AddStation, function(rackData)
    if rackData.station_type == 'drying_rack' then
        AddDryingRack(rackData)
    end
end)

RegisterNetEvent(Constants.Events.UpdateStation, function(rackData)
    if rackData.station_type == 'drying_rack' then
        UpdateDryingRack(rackData)
    end
end)

RegisterNetEvent(Constants.Events.RemoveStation, function(rackId)
    RemoveDryingRack(rackId)
end)

RegisterNetEvent(Constants.Events.SyncStations, function(stations)
    for rackId in pairs(activeDryingRacks) do
        RemoveDryingRack(rackId)
    end
    for _, rackData in ipairs(stations) do
        if rackData.station_type == 'drying_rack' then
            AddDryingRack(rackData)
        end
    end
end)


-- ============================================================================
-- INITIALIZATION
-- ============================================================================

CreateThread(function()
    while not NetworkIsPlayerActive(PlayerId()) do
        Wait(100)
    end

    Wait(1000)
    TriggerServerEvent(Constants.Events.RequestSync)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end

    -- Clean up plants (already exists)
    for plantId in pairs(activePlants) do
        RemovePlant(plantId)
    end

    -- Clean up drying racks (NEW)
    for rackId in pairs(activeDryingRacks) do
        RemoveDryingRack(rackId)
    end

    if Config.Debug then
        bsnck.debug('Resource stopped - cleaned up all props')
    end
end)
