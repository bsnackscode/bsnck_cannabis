-- ============================================================
-- MIGRATION: Rename existing tables (for existing installations)
-- ============================================================
-- Run these ONLY if you have existing tables with old names:
-- RENAME TABLE `player_cannabis_data` TO `bsnck_cannabis_player_data`;
-- RENAME TABLE `active_cannabis_plants` TO `bsnck_cannabis_active_plants`;

-- ============================================================
-- Player progression table (level & XP & mastery)
-- ============================================================
CREATE TABLE IF NOT EXISTS `bsnck_cannabis_player_data` (
    `citizenid` VARCHAR(50) NOT NULL PRIMARY KEY,
    `level` INT NOT NULL DEFAULT 1,
    `xp` INT NOT NULL DEFAULT 0,
    `strain_mastery` JSON DEFAULT NULL,
    INDEX `idx_citizenid` (`citizenid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================
-- Active plants table (14 columns - streamlined)
-- ============================================================
CREATE TABLE IF NOT EXISTS `bsnck_cannabis_active_plants` (
    `id` INT AUTO_INCREMENT PRIMARY KEY,
    `citizenid` VARCHAR(50) NOT NULL,
    `plant_id` VARCHAR(100) NOT NULL UNIQUE,
    `strain` VARCHAR(50) NOT NULL,
    `coords` JSON NOT NULL,
    `growth` FLOAT NOT NULL DEFAULT 0.0,
    `health` FLOAT NOT NULL DEFAULT 100.0,
    `hunger` FLOAT NOT NULL DEFAULT 50.0,
    `thirst` FLOAT NOT NULL DEFAULT 50.0,
    `genetic_thc` FLOAT NOT NULL DEFAULT 0.0,
    `genetic_yield` INT NOT NULL DEFAULT 0,
    `training_bonuses` JSON DEFAULT NULL,
    `planted_at` BIGINT NOT NULL,
    `last_update` BIGINT NOT NULL,
    INDEX `idx_citizenid` (`citizenid`),
    INDEX `idx_plant_id` (`plant_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================
-- Processing stations table (drying, curing, processing)
-- ============================================================
CREATE TABLE IF NOT EXISTS `bsnck_cannabis_processing_stations` (
    `id` INT AUTO_INCREMENT PRIMARY KEY,
    `station_id` VARCHAR(100) NOT NULL UNIQUE,
    `station_type` VARCHAR(20) NOT NULL,
    `citizenid` VARCHAR(50) NOT NULL,
    `coords` JSON NOT NULL,
    `buds_data` JSON DEFAULT NULL,
    `started_at` BIGINT DEFAULT NULL,
    `ready_at` BIGINT DEFAULT NULL,
    `placed_at` BIGINT NOT NULL,
    INDEX `idx_station_id` (`station_id`),
    INDEX `idx_citizenid` (`citizenid`),
    INDEX `idx_station_type` (`station_type`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================
-- Notes:
-- ============================================================
-- Plants:
-- - stage: Calculated from growth % (not stored)
-- - training_bonuses JSON format: {"lst": false, "trellis": false, "fim": false}
-- - strain_mastery JSON format: {"basic": {"grown": 10, "harvested": 8, "total_quality": 750, "mastery": 25.5}}
--
-- Processing Stations:
-- - station_type: 'drying_rack', 'curing_station', 'processing_table'
-- - buds_data: NULL when empty, array when processing
--   Format: [{"item": "weed_bud_basic_raw", "thc": 12.5, "strain": "Basic"}, ...]
-- - started_at/ready_at: NULL when empty, timestamps when processing
-- - citizenid: For per-player station limits (not ownership protection)