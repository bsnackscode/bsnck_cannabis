-- helpers/constants.lua
-- Centralized constants & event names (rename-proof)

local RES_NAME = (GetCurrentResourceName and GetCurrentResourceName()) or 'resource'
local RES_VER  = (GetResourceMetadata and GetResourceMetadata(RES_NAME, 'version')) or '0.0.0'
local PREFIX   = RES_NAME .. ':'

local M        = {
    Resource = {
        Name    = RES_NAME,
        Version = RES_VER,
    },

    -- ============================================================================
    -- NETWORK EVENTS
    -- ============================================================================
    Events = {
        -- Client notifications
        ClientNotify    = PREFIX .. 'client:notify',

        -- Plant management events
        RequestSync     = PREFIX .. 'server:requestSync',
        InspectPlant    = PREFIX .. 'server:inspectPlant',
        WaterPlant      = PREFIX .. 'server:waterPlant',
        FeedPlant       = PREFIX .. 'server:feedPlant',
        HarvestPlant    = PREFIX .. 'server:harvestPlant',
        DestroyPlant    = PREFIX .. 'server:destroyPlant',
        UseSeed         = PREFIX .. 'server:useSeed',

        -- Training method events
        ApplyLST        = PREFIX .. 'server:applyLST',
        ApplyTrellis    = PREFIX .. 'server:applyTrellis',
        ApplyFIM        = PREFIX .. 'server:applyFIM',

        -- Client sync events
        AddPlant        = PREFIX .. 'client:addPlant',
        UpdatePlant     = PREFIX .. 'client:updatePlant',
        RemovePlant     = PREFIX .. 'client:removePlant',
        SyncPlants      = PREFIX .. 'client:syncPlants',
        OpenPlantMenu   = PREFIX .. 'client:openPlantMenu',

        -- Processing station events
        PlaceStation    = PREFIX .. 'server:placeStation',
        PickupStation   = PREFIX .. 'server:pickupStation',
        StartDrying     = PREFIX .. 'server:startDrying',
        CollectDried    = PREFIX .. 'server:collectDried',
        StartCuring     = PREFIX .. 'server:startCuring',
        CollectCured    = PREFIX .. 'server:collectCured',
        BagBuds         = PREFIX .. 'server:bagBuds',
        RollJoint       = PREFIX .. 'server:rollJoint',
        RollBlunt       = PREFIX .. 'server:rollBlunt',

        -- Processing station client sync
        AddStation      = PREFIX .. 'client:addStation',
        UpdateStation   = PREFIX .. 'client:updateStation',
        RemoveStation   = PREFIX .. 'client:removeStation',
        SyncStations    = PREFIX .. 'client:syncStations',
        OpenStationMenu = PREFIX .. 'client:openStationMenu',
    },

    -- ============================================================================
    -- PLANT PROPS (GTA V Biker DLC Assets)
    -- ============================================================================
    PlantProps = {
        [1] = `bkr_prop_weed_01_small_01a`, -- Seedling (Stage 1)
        [2] = `bkr_prop_weed_med_01a`,      -- Vegetative (Stage 2)
        [3] = `bkr_prop_weed_lrg_01a`,      -- Flowering (Stage 3)
    },

    -- ============================================================================
    -- PROCESSING STATION PROPS
    -- ============================================================================
    StationProps = {
        DryingRack      = `prop_clothes_rail_01`,    -- Drying rack prop
        CuringStation   = `prop_crate_01a`,          -- Curing station (crate/box)
        ProcessingTable = `bkr_prop_weed_table_01a`, -- Processing table
    },

    -- ============================================================================
    -- ANIMATIONS (standardized across all actions)
    -- ============================================================================
    Animations = {
        Planting = {
            dict = 'amb@world_human_gardener_plant@male@base',
            anim = 'base'
        },
        Watering = {
            dict = 'weapon@w_sp_jerrycan',
            anim = 'fire'
        },
        Feeding = {
            dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
            anim = 'machinic_loop_mechandplayer'
        },
        Harvesting = {
            dict = 'amb@world_human_gardener_plant@male@base',
            anim = 'base'
        },
        ApplyingLST = {
            dict = 'amb@world_human_gardener_plant@male@base',
            anim = 'base'
        },
        ApplyingTrellis = {
            dict = 'amb@world_human_hammering@male@base',
            anim = 'base'
        },
        ApplyingFIM = {
            dict = 'amb@world_human_gardener_plant@male@base',
            anim = 'base'
        },
        -- Processing animations
        PlacingStation = {
            dict = 'amb@world_human_hammering@male@base',
            anim = 'base'
        },
        Collecting = {
            dict = 'amb@world_human_gardener_plant@male@base',
            anim = 'base'
        },
        Processing = {
            dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
            anim = 'machinic_loop_mechandplayer'
        },
    },

    -- ============================================================================
    -- ANIMATION PROPS
    -- ============================================================================
    AnimationProps = {
        WateringCan = `prop_wateringcan`,
    },

    -- ============================================================================
    -- ITEM NAMES (for consistency and easy renaming)
    -- ============================================================================
    Items = {
        -- Required items for planting/maintenance
        PlantPot = 'plant_pot',
        Shears = 'shears',
        BudClips = 'bud_clips',
        TrellisNet = 'trellis_net',
        WateringCan = 'watering_can',
        Fertilizer = 'fertilizer',

        -- Processing station items (placeable)
        DryingRack = 'drying_rack',
        CuringJar = 'curing_jar',
        CuringStation = 'curing_station',
        ProcessingTable = 'processing_table',

        -- Processing consumables
        PlasticBag = 'plastic_bag',
        RollingPaper = 'rolling_paper',
        BluntWrap = 'blunt_wrap',
    },

    -- ============================================================================
    -- DATABASE TABLES
    -- ============================================================================
    Database = {
        PlayerData = 'bsnck_cannabis_player_data',
        ActivePlants = 'bsnck_cannabis_active_plants',
        ProcessingStations = 'bsnck_cannabis_processing_stations',
    },

    -- ============================================================================
    -- STAGE NAMES (for display)
    -- ============================================================================
    StageNames = {
        [1] = 'Seedling',
        [2] = 'Vegetative',
        [3] = 'Flowering',
    },

    -- ============================================================================
    -- ACCOUNT TYPES
    -- ============================================================================
    Accounts = {
        cash = 'cash',
    },

    -- ============================================================================
    -- DEBUG COMMANDS (only registered when Config.Debug = true)
    -- ============================================================================
    Commands = {
        -- System diagnostics
        Test = 'weed:test',
        TestNotify = 'weed:testnotify',

        -- Player management (admin)
        GetStats = 'weed:getstats',
        SetLevel = 'weed:setlevel',
        AddXP = 'weed:addxp',

        -- Plant management (admin)
        SpawnPlant = 'weed:spawn',
        SpawnStage = 'weed:spawnstage',
        GrowPlant = 'weed:grow',

        -- Future expansion slots (uncomment when implementing)
        -- DeletePlant = 'weed:delete',
        -- ViewAllPlants = 'weed:viewall',
        -- WipePlants = 'weed:wipe',
        -- InstantDry = 'weed:instantdry',
        -- InstantCure = 'weed:instantcure',
    },
}

return M
