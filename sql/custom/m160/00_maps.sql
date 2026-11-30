-- Classic 1.60 (WoW Forever) world maps for vmangos.
--
-- The terrain tiles for all of these were produced by contrib/m160/convert_maps.py from the
-- TrinityCore 1.60 client data (MAPS v10 -> vmangos z1.4) and are already in data/maps.
-- A map without a map_template row cannot be created by the MapManager, so every converted
-- map id needs one here.
--
-- map_type 0 = outdoor world map, 1 = dungeon, 2 = raid. The 1.60 repack only ships terrain
-- for these ids; instance flags are left at 0 until the client's Map.db2 tells us which of
-- them are instanced.
--
-- Names come from the client's loading-screen table (docs/camelot160-loading-screens.md) where
-- it names the map, otherwise "Map <id>" is used - the name string is only shown in logs and
-- `.server info`, the client renders its own zone name from AreaTable.

DELETE FROM `map_template` WHERE `entry` BETWEEN 2700 AND 3200;

INSERT INTO `map_template`
    (`entry`, `patch`, `parent`, `map_type`, `linked_zone`, `player_limit`, `reset_delay`,
     `ghost_entrance_map`, `ghost_entrance_x`, `ghost_entrance_y`, `map_name`, `script_name`)
VALUES
    (2720, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2720', ''),
    (2784, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2784', ''),
    (2789, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2789', ''),
    (2791, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2791', ''),
    (2804, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2804', ''),
    (2806, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2806', ''),
    (2807, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2807', ''),
    (2817, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2817', ''),
    (2832, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2832', ''),
    (2853, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2853', ''),
    (2856, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2856', ''),
    (2868, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2868', ''),
    (2875, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2875', ''),
    (2902, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2902', ''),
    (2921, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2921', ''),
    (2959, 0, 0, 0, 2959, 0, 0, -1, 0, 0, 'City of Dalaran', ''),
    (2970, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2970', ''),
    (2974, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2974', ''),
    (2980, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2980', ''),
    (2991, 0, 0, 0, 16593, 0, 0, -1, 0, 0, 'Zephras Isle', ''),
    (2994, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2994', ''),
    (2995, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2995', ''),
    (2996, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 2996', ''),
    (2997, 0, 0, 0,  2997, 0, 0, -1, 0, 0, 'Darkspear Islands', ''),
    (2998, 0, 0, 0,  2998, 0, 0, -1, 0, 0, 'Excavation Site: Wetlands', ''),
    (2999, 0, 0, 0,  2999, 0, 0, -1, 0, 0, 'Ruins of Lordaeron', ''),
    (3001, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 3001', ''),
    (3005, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 3005', ''),
    (3021, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 3021', ''),
    (3039, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 3039', ''),
    (3065, 0, 0, 0,  3065, 0, 0, -1, 0, 0, 'The Hall of Thanes', ''),
    (3104, 0, 0, 0,    0, 0, 0, -1, 0, 0, 'Map 3104', '');

-- The zone the Skyborne start in. Terrain already carries the area ids, this row gives the
-- server its AreaEntry (flags/level/team) for it. Only ids the 1.60 client actually uses are
-- added here - guessed ids would collide with real 1.12 areas.
DELETE FROM `area_template` WHERE `entry` = 16593;

INSERT INTO `area_template`
    (`entry`, `map_id`, `zone_id`, `explore_flag`, `flags`, `area_level`, `name`, `team`, `liquid_type`)
VALUES
    (16593, 2991, 16593, 0, 0, 0, 'Zephras Isle', 0, 0);
