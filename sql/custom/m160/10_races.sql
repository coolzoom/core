-- Classic 1.60 (WoW Forever) player races: 95 = High Order Skyborne (Alliance),
-- 96 = Windshaper Skyborne (Horde).
--
-- Source of truth: D:/GitHub/blizzard/TrinityCore (branch forever), sql/custom/world/
-- 2026_09_27_00_world_classic_skyborne.sql and src/server/game/Miscellaneous/RaceMask.h
-- (RACE_SKYBORNE_ALLIANCE = 95, RACE_SKYBORNE_HORDE = 96, both starting on map 2991,
-- area 16593 "Zephras Isle" at 2148.17 / 711.715 / 662.367).
--
-- Class lists: 95 = Warrior, Hunter, Rogue, Mage, Druid; 96 = Warrior, Hunter, Rogue,
-- Shaman, Druid. ChrRaces.dbc / CharBaseInfo.dbc rows for both races are added by
-- contrib/m160/add_races_dbc.py; this file is the database half.
--
-- Stat/action/spell rows are cloned from the closest vanilla race per class (a 32-bit race
-- mask cannot address race 95/96, see RaceMaskProxyRace in SharedDefines.h). The racial
-- spells themselves are 1.60 content and are not part of the 1.12 spell table yet.

DELETE FROM `playercreateinfo`        WHERE `race` IN (95, 96);
DELETE FROM `player_levelstats`       WHERE `race` IN (95, 96);
DELETE FROM `playercreateinfo_action` WHERE `race` IN (95, 96);
DELETE FROM `playercreateinfo_spell`  WHERE `race` IN (95, 96);

INSERT INTO `playercreateinfo` (`race`, `class`, `map`, `zone`, `position_x`, `position_y`, `position_z`, `orientation`) VALUES
    (95, 1,  2991, 16593, 2148.17, 711.715, 662.367, 0),
    (95, 3,  2991, 16593, 2148.17, 711.715, 662.367, 0),
    (95, 4,  2991, 16593, 2148.17, 711.715, 662.367, 0),
    (95, 8,  2991, 16593, 2148.17, 711.715, 662.367, 0),
    (95, 11, 2991, 16593, 2148.17, 711.715, 662.367, 0),
    (96, 1,  2991, 16593, 2148.17, 711.715, 662.367, 0),
    (96, 3,  2991, 16593, 2148.17, 711.715, 662.367, 0),
    (96, 4,  2991, 16593, 2148.17, 711.715, 662.367, 0),
    (96, 7,  2991, 16593, 2148.17, 711.715, 662.367, 0),
    (96, 11, 2991, 16593, 2148.17, 711.715, 662.367, 0);

-- Level stats: per class, copy the lowest-numbered vanilla race that has it (so druid comes
-- from night elf, shaman from orc, everything else from human).
INSERT INTO `player_levelstats` (`race`, `class`, `level`, `str`, `agi`, `sta`, `inte`, `spi`)
SELECT 95, l.`class`, l.`level`, l.str, l.agi, l.sta, l.inte, l.spi
FROM `player_levelstats` l
JOIN (SELECT `class`, MIN(`race`) AS min_race FROM `player_levelstats` WHERE `race` <= 8 GROUP BY `class`) d
  ON d.`class` = l.`class` AND d.min_race = l.`race`
WHERE l.`class` IN (1, 3, 4, 8, 11);

INSERT INTO `player_levelstats` (`race`, `class`, `level`, `str`, `agi`, `sta`, `inte`, `spi`)
SELECT 96, l.`class`, l.`level`, l.str, l.agi, l.sta, l.inte, l.spi
FROM `player_levelstats` l
JOIN (SELECT `class`, MIN(`race`) AS min_race FROM `player_levelstats` WHERE `race` <= 8 GROUP BY `class`) d
  ON d.`class` = l.`class` AND d.min_race = l.`race`
WHERE l.`class` IN (1, 3, 4, 7, 11);

-- Starting action bars.
INSERT INTO `playercreateinfo_action` (`race`, `class`, `button`, `action`, `type`)
SELECT 95, a.`class`, a.`button`, a.`action`, a.`type`
FROM `playercreateinfo_action` a
JOIN (SELECT `class`, MIN(`race`) AS min_race FROM `playercreateinfo_action` WHERE `race` <= 8 GROUP BY `class`) d
  ON d.`class` = a.`class` AND d.min_race = a.`race`
WHERE a.`class` IN (1, 3, 4, 8, 11) AND a.`race` <= 8;

INSERT INTO `playercreateinfo_action` (`race`, `class`, `button`, `action`, `type`)
SELECT 96, a.`class`, a.`button`, a.`action`, a.`type`
FROM `playercreateinfo_action` a
JOIN (SELECT `class`, MIN(`race`) AS min_race FROM `playercreateinfo_action` WHERE `race` <= 8 GROUP BY `class`) d
  ON d.`class` = a.`class` AND d.min_race = a.`race`
WHERE a.`class` IN (1, 3, 4, 7, 11) AND a.`race` <= 8;

-- Base spells (the class trainer's first abilities plus the vanilla racials). The 1.60 racials
-- (Ley Line Reading / Skysight for the High Order, Windshaper totems) are not in the 1.12
-- spell table and will be added with the 1.60 spell import.
INSERT INTO `playercreateinfo_spell` (`race`, `class`, `spell`, `build_min`, `build_max`, `note`)
SELECT 95, s.`class`, s.`spell`, 0, 5875, 'M160 Skyborne (Alliance) clone'
FROM `playercreateinfo_spell` s
JOIN (SELECT `class`, MIN(`race`) AS min_race FROM `playercreateinfo_spell` WHERE `race` <= 8 GROUP BY `class`) d
  ON d.`class` = s.`class` AND d.min_race = s.`race`
WHERE s.`class` IN (1, 3, 4, 8, 11) AND s.`race` <= 8;

INSERT INTO `playercreateinfo_spell` (`race`, `class`, `spell`, `build_min`, `build_max`, `note`)
SELECT 96, s.`class`, s.`spell`, 0, 5875, 'M160 Skyborne (Horde) clone'
FROM `playercreateinfo_spell` s
JOIN (SELECT `class`, MIN(`race`) AS min_race FROM `playercreateinfo_spell` WHERE `race` <= 8 GROUP BY `class`) d
  ON d.`class` = s.`class` AND d.min_race = s.`race`
WHERE s.`class` IN (1, 3, 4, 7, 11) AND s.`race` <= 8;
