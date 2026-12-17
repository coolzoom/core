-- Removes map and race data from 00_maps and 10_races only. Restore the pre-install
-- world backup before reverting the NCX1 v4 server if 20/21 were installed.
-- The DBC rows (ChrRaces 95/96, CharBaseInfo) are
-- restored from the .bak copies contrib/m160/add_races_dbc.py leaves next to the files.

DELETE FROM `map_template` WHERE `entry` BETWEEN 2700 AND 3200;
DELETE FROM `area_template` WHERE `entry` = 16593;
DELETE FROM `playercreateinfo`        WHERE `race` IN (95, 96);
DELETE FROM `player_levelstats`       WHERE `race` IN (95, 96);
DELETE FROM `playercreateinfo_action` WHERE `race` IN (95, 96);
DELETE FROM `playercreateinfo_spell`  WHERE `race` IN (95, 96);
