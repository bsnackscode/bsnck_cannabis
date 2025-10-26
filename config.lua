Config = {}

Config.Framework = 'qbox'         -- | 'qbox' | 'qbcore' |
Config.Inventory = 'ox_inventory' -- | 'ox_inventory' |
Config.Notify = 'ox_lib'          -- | 'ox_lib' |

Config.Debug = true

--==============================================================
-- 🌱 CANNABIS GROWING CONFIGURATION
--==============================================================

Config.Weed = {
    --────────────── Growth & Stage Settings ──────────────--
    growth = {
        timeToFullSec      = 60 * 60,    -- 0% → 100% total time for growth (1 hour default)
        stageBreaks        = { 33, 66 }, -- Stage 1: 0–33%, Stage 2: 34–66%, Stage 3: 67–100%
        maxPlantsPerPlayer = 0,          -- Max active plants per player (0 = unlimited, enforced via RP/gameplay)
        updateIntervalSec  = 60          -- How often to update plants (1 minute)
    },

    --────────────── Planting Settings ──────────────--
    planting = {
        duration = 5000, -- Time to plant seed in milliseconds (5000 = 5 seconds)
        canCancel = true -- Allow players to cancel planting
        -- Animation: Constants.Animations.Planting
    },

    --────────────── Watering Settings ──────────────--
    watering = {
        duration = 3000, -- Time to water plant (milliseconds)
        canCancel = true
        -- Animation: Constants.Animations.Watering
    },

    --────────────── Feeding Settings ──────────────--
    feeding = {
        duration = 4000, -- Time to feed plant (milliseconds)
        canCancel = true
        -- Animation: Constants.Animations.Feeding
    },

    --────────────── LST (Bud Clips) Action Settings ──────────────--
    lstAction = {
        duration = 3000, -- Time to apply LST clips (milliseconds)
        canCancel = true
        -- Animation: Constants.Animations.ApplyingLST
    },

    --────────────── Trellis Net Action Settings ──────────────--
    trellisAction = {
        duration = 5000, -- Time to install trellis net (milliseconds)
        canCancel = true
        -- Animation: Constants.Animations.ApplyingTrellis
    },

    --────────────── FIM (Topping) Action Settings ──────────────--
    fimAction = {
        duration = 3000, -- Time to perform FIM technique (milliseconds)
        canCancel = true
        -- Animation: Constants.Animations.ApplyingFIM
    },

    --────────────── Harvest Action Settings ──────────────--
    harvestAction = {
        duration = 6000, -- Time to harvest plant (6 seconds)
        canCancel = true,
        requiresShears = true
        -- Animation: Constants.Animations.Harvesting
        -- Item: Constants.Items.Shears
    },
    --────────────── Destroy Action Settings ──────────────--
    destroyAction = {
        duration = 3000, -- Time to destroy plant (3 seconds)
        canCancel = true
        -- Animation: Constants.Animations.Planting (reused)
    },

    --────────────── Item Requirements & Durability ──────────────--
    items = {
        -- Watering Can
        waterRequiresItem = true,    -- Require watering can to water plants
        wateringCanDurability = 100, -- Number of uses before breaking (0 = infinite)
        -- Item: Constants.Items.WateringCan

        -- Fertilizer
        feedRequiresItem = true,  -- Require fertilizer to feed plants
        fertilizerDurability = 50 -- Number of uses before breaking (0 = infinite)
        -- Item: Constants.Items.Fertilizer
    },

    --────────────── Care & Stats ──────────────--
    care = {
        minThreshold      = 50,  -- If either stat < 50%, health starts decaying
        hungerPerFeed     = 10,  -- Hunger restored per feed action
        thirstPerWater    = 10,  -- Thirst restored per water action
        hungerDecayPerMin = 1.5, -- Hunger decreases by 1% per minute
        thirstDecayPerMin = 1.5, -- Thirst decreases by 1% per minute
        startHunger       = 50,  -- Starting hunger when planted
        startThirst       = 50   -- Starting thirst when planted
    },

    --────────────── Health Decay ──────────────--
    health = {
        start           = 100,  -- Starting health
        decayPerMinLow  = 0.75, -- Health loss per min if ONE stat < threshold
        decayPerMinBoth = 1.5,  -- Health loss per min if BOTH stats < threshold
        deathOnZeroStat = true  -- Plant dies if hunger OR thirst reaches 0
    },

    --────────────── Training Methods ──────────────--
    -- LST (Low Stress Training / Bud Clips) - Stage 1 Only
    lst = {
        enabled     = true,
        unlockLevel = 2,
        thcBonus    = 2, -- Fixed +2% THC
        yieldBonus  = 0  -- No yield bonus
    },

    -- Trellis Net (SCROG) - Stage 2 Only
    trellis = {
        enabled     = true,
        unlockLevel = 4,
        thcBonus    = 0, -- No THC bonus
        yieldBonus  = 10 -- Fixed +10% yield
    },

    -- FIM (Fimming/Topping) - Stage 1 Only
    fim = {
        enabled     = true,
        unlockLevel = 6,
        thcBonus    = 0, -- No THC bonus
        yieldBonus  = 5  -- Fixed +5% yield
    },

    --────────────── Passive Level Bonuses ──────────────--
    -- Bonuses that apply to ALL plants as you level up
    passiveBonuses = {
        enabled = true,
        bonuses = {
            [3] = { yield = 2.0, thc = 1.0 }, -- Level 3: +2% yield, +1% THC
            [5] = { yield = 1.5, thc = 1.0 }, -- Level 5: +1.5% yield, +1% THC
            [7] = { yield = 1.0, thc = 0.5 }, -- Level 7: +1% yield, +0.5% THC
            [9] = { yield = 0.5, thc = 0.5 }  -- Level 9: +0.5% yield, +0.5% THC
        }
        -- Total possible: +5% yield, +3% THC
    },

    --────────────── Quality (THC %) ──────────────--
    quality = {
        hardCap = 35, -- Absolute maximum THC % (nothing can exceed this)

        -- Per-strain ranges defined in strains table below
        -- Final THC = (Genetics × Health%) + Training + Passives + Mastery
    },

    --────────────── Strains ──────────────--
    strains = {
        -- Level 1: Basic Strain (Tutorial/Starter)
        basic = {
            name = 'Basic Strain',
            unlockLevel = 1,
            seedItem = 'weed_seed_basic',
            harvestItem = 'weed_bud_basic_raw',

            -- Genetics range (rolled at planting)
            thcMin = 8,
            thcMax = 13,

            -- Yield range
            yieldMin = 15,
            yieldMax = 20,

            -- Economy
            xpMultiplier = 1.0,
            sellPricePerBud = 50
        },

        -- Level 2: Northern Lights (Classic beginner-friendly)
        northern_lights = {
            name = 'Northern Lights',
            unlockLevel = 2,
            seedItem = 'weed_seed_northern_lights',
            harvestItem = 'weed_bud_northern_lights_raw',

            thcMin = 10,
            thcMax = 15,

            yieldMin = 18,
            yieldMax = 24,

            xpMultiplier = 1.1,
            sellPricePerBud = 75
        },

        -- Level 4: Sour Diesel (Mid-tier premium)
        sour_diesel = {
            name = 'Sour Diesel',
            unlockLevel = 4,
            seedItem = 'weed_seed_sour_diesel',
            harvestItem = 'weed_bud_sour_diesel_raw',

            thcMin = 14,
            thcMax = 20,

            yieldMin = 20,
            yieldMax = 28,

            xpMultiplier = 1.25,
            sellPricePerBud = 100
        },

        -- Level 6: Wedding Cake (High-end exotic)
        wedding_cake = {
            name = 'Wedding Cake',
            unlockLevel = 6,
            seedItem = 'weed_seed_wedding_cake',
            harvestItem = 'weed_bud_wedding_cake_raw',

            thcMin = 17,
            thcMax = 23,

            yieldMin = 22,
            yieldMax = 30,

            xpMultiplier = 1.4,
            sellPricePerBud = 135
        },

        -- Level 8: Zkittlez (Rare candy genetics)
        zkittlez = {
            name = 'Zkittlez',
            unlockLevel = 8,
            seedItem = 'weed_seed_zkittlez',
            harvestItem = 'weed_bud_zkittlez_raw',

            thcMin = 20,
            thcMax = 26,

            yieldMin = 24,
            yieldMax = 32,

            xpMultiplier = 1.6,
            sellPricePerBud = 175
        },

        -- Level 10: Runtz (Master grower ultimate strain)
        runtz = {
            name = 'Runtz',
            unlockLevel = 10,
            seedItem = 'weed_seed_runtz',
            harvestItem = 'weed_bud_runtz_raw',

            thcMin = 22,
            thcMax = 28,

            yieldMin = 26,
            yieldMax = 35,

            xpMultiplier = 1.8,
            sellPricePerBud = 225
        }
    },

    --────────────── Mastery System ──────────────--
    mastery = {
        enabled = true,
        trackPerStrain = true,

        -- Tier system (milestone-based progression)
        tiers = {
            [0] = { -- Beginner (no harvests yet)
                harvests = 0,
                yieldBonus = 0,
                thcBonus = 0,
                geneticsWeight = 0.3, -- Base 30% chance for high-end genetics
                title = "Beginner"
            },
            [1] = { -- Novice
                harvests = 5,
                yieldBonus = 2,
                thcBonus = 0,
                geneticsWeight = 0.4, -- 40% chance for high-end genetics
                title = "Novice Grower"
            },
            [2] = {                   -- Experienced
                harvests = 10,
                yieldBonus = 5,       -- +5% yield
                thcBonus = 0.25,
                geneticsWeight = 0.5, -- 50% chance
                title = "Experienced Grower"
            },
            [3] = {                   -- Master
                harvests = 15,
                yieldBonus = 8,       -- +8% yield total
                thcBonus = 0.50,      -- +.75% THC
                geneticsWeight = 0.6, -- 60% chance
                title = "Master Grower"
            },
            [4] = {                   -- Legendary
                harvests = 25,
                yieldBonus = 10,      -- +10% yield total
                thcBonus = 0.75,      -- +1% THC total
                geneticsWeight = 0.7, -- 70% chance (best genetics)
                title = "Legendary Grower"
            }
        },

        -- Legacy settings (kept for compatibility, not used in tier system)
        harvestsRequired = 25, -- Max tier harvests
        yieldBonusMax = 5,
        geneticsWeighting = true,
        masteryInfluence = 0.7
    },

    --────────────── XP & Leveling ──────────────--
    xp = {
        -- NO XP for basic maintenance
        plant = 0, -- Planting is just setup
        water = 0, -- Watering is maintenance
        feed = 0,  -- Feeding is maintenance

        -- XP for training techniques (skill-based)
        applyLST = 5,     -- Low Stress Training
        applyTrellis = 5, -- Trellis net
        applyFIM = 5,     -- Fimming/Topping

        -- XP for completion milestones
        harvest = 25, -- Successfully harvest mature plant

        -- XP for processing (future implementation)
        dry = 10,      -- Drying buds
        cure = 15,     -- Curing buds
        bag = 5,       -- Bagging for sale
        rollJoint = 3, -- Rolling joints
        rollBlunt = 3  -- Rolling blunts
    },

    --────────────── Level Requirements ──────────────--
    levels = {
        [1]  = {
            xp = 0,
            unlocks = { 'Basic Strain', 'Planting System' }
        },
        [2]  = {
            xp = 150,
            unlocks = { 'LST (Bud Clips)', 'Northern Lights Strain' }
        },
        [3]  = {
            xp = 400,
            unlocks = { 'Passive Bonus: +2% Yield, +1% THC' }
        },
        [4]  = {
            xp = 800,
            unlocks = { 'Trellis Net (SCROG)', 'Sour Diesel Strain' }
        },
        [5]  = {
            xp = 1400,
            unlocks = { 'Passive Bonus: +1.5% Yield, +1% THC' }
        },
        [6]  = {
            xp = 2200,
            unlocks = { 'FIM (Topping)', 'Breeding System (Future)', 'Wedding Cake Strain' }
        },
        [7]  = {
            xp = 3500,
            unlocks = { 'Passive Bonus: +1% Yield, +0.5% THC' }
        },
        [8]  = {
            xp = 5500,
            unlocks = { 'Zkittlez Strain' }
        },
        [9]  = {
            xp = 8000,
            unlocks = { 'Passive Bonus: +0.5% Yield, +0.5% THC' }
        },
        [10] = {
            xp = 12000,
            unlocks = { 'Runtz Strain', 'Master Grower Title' }
        }
    },


    --────────────── Processing System ──────────────--
    processing = {
        updateIntervalSec = 60,   -- NEW: How often to check drying/curing timers
        maxStationsPerPlayer = 0, -- 0 = unlimited

        -- Auto-cleanup for abandoned stations
        autoCleanupDays = 7, -- Remove stations from players inactive for X days (0 = disabled)

        -- Drying Rack
        drying = {
            enabled = true,
            duration = 3 * 60,      -- Time in seconds (5 minutes = 5 * 60)
            maxCapacity = 50,       -- Max buds per rack (configurable by server owner)
            trimLoss = 10,          -- % lost during drying
            collectDuration = 2000, -- Progress bar (ms)
            canCancel = true
        },

        -- Curing Station
        curing = {
            enabled = true,
            duration = 15 * 60, -- Time in seconds (15 minutes)
            thcBonus = 2,       -- +2% THC
            collectDuration = 2000,
            canCancel = true
        },

        -- Processing Table Actions
        bagging = {
            duration = 1000, -- 1 second
            canCancel = true
        },

        rollJoint = {
            duration = 1000,
            canCancel = true,
            budsPerJoint = 1
        },

        rollBlunt = {
            duration = 1000,
            canCancel = true,
            budsPerBlunt = 2
        }
    },

    --────────────── Ownership & Protection Settings ──────────────--
    ownership = {
        -- Harvest Protection
        protectHarvest = true,  -- true = only owner can harvest, false = anyone can harvest

        -- Destroy Protection
        protectDestroy = true,  -- true = only owner can destroy, false = anyone can destroy

        -- Care Actions (Water/Feed)
        protectCare = false,    -- true = only owner can water/feed, false = anyone can help

        -- Training Actions (LST/Trellis/FIM)
        protectTraining = false, -- true = only owner can train, false = anyone can train

        -- Allow specific jobs to bypass protection (for police raids, admin actions, etc.)
        bypassJobs = {
            'police',
            'admin'
        }
    },
}
--==============================================================
-- 📊 SUMMARY OF MAXIMUM POSSIBLE BONUSES
--==============================================================
--[[
    THC BONUSES:
    - Training: +2% (LST)
    - Passives: +3% (Levels 3,5,7,9)
    - Mastery: Affects genetics weighting only
    Total possible THC bonus: +5%

    YIELD BONUSES:
    - Training: +15% (Trellis +10%, FIM +5%)
    - Passives: +5% (Levels 3,5,7,9)
    - Mastery: +5% (at 100% mastery)
    Total possible yield bonus: +25%

    THEORETICAL MAXIMUM:
    Runtz with perfect execution:
    - Genetics: 28% (max roll)
    - Health: 100%
    - Base: 28%
    - LST: +2%
    - Passives: +3%
    Total: 33% → Capped at 35% if other factors apply

    Note: Achieving 35% requires near-perfect genetics (28%),
    perfect health (100%), all bonuses applied, AND luck.
]]
