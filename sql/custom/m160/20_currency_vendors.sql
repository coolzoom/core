-- Optional world data for vmangos 1.12 with the NCX1 v4 server. Install the character
-- tables first. Stop the old world server before loading any currency-only stock.
-- Sources: TrinityCore forever 2026_11_05_99, 2026_11_24_61 and 2026_11_29_50.
SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS netcore_vendor_cost (
    entry MEDIUMINT UNSIGNED NOT NULL,
    item MEDIUMINT UNSIGNED NOT NULL,
    currency INT UNSIGNED NOT NULL,
    price INT UNSIGNED NOT NULL,
    PRIMARY KEY (entry, item)
) ENGINE=InnoDB;

-- Keep autocommit on for MyISAM world tables on GTID-enabled MySQL.

-- The original NPC IDs and locations use compatible vanilla models and factions.
INSERT IGNORE INTO creature_template
    (entry, name, subname, level_min, level_max, faction, npc_flags, display_id1,
     display_probability1, display_total_probability, type, unit_class, static_flags1, flags_extra)
VALUES
    (256386,'多基米','补给箱收货员',25,25,29,2,1386,1,1,7,1,138412102,2),
    (256390,'玛西·贝克','补给箱收货员',25,25,12,2,3268,1,1,7,1,138412102,2),
    (256384,'吉莎','杜隆塔尔运输后勤部',25,25,29,4,3866,1,1,7,1,138412102,2),
    (256389,'塔梅琳·奥尔德里奇','艾泽拉斯贸易局',25,25,12,4,8191,1,1,7,1,138412102,2),
    (227853,'皮克斯·希兹克斯','安德麦商人',60,60,120,4,7190,1,1,7,1,134217798,2);

INSERT IGNORE INTO creature (guid,id,map,position_x,position_y,position_z,orientation,wander_distance) VALUES
    (784100,256386,1,-371.5208,-2457.0435,93.3125,4.905372,0),
    (784101,256390,0,-9603.02,-1885.31,58.593,0,0),
    (784102,256384,1,-376.2691,-2382.217,91.7528,0.64621,0),
    (784103,256389,0,-9608.81,-1907.02,60.822,0,0),
    (784104,227853,0,-14393.4,408.558,6.91344,0,0);

-- Correct only the original Forever imports. Indoor spawns need the walkable
-- floor below the NPC, not the roof returned by a ray from above the building.
UPDATE creature SET position_z=6.91344
WHERE guid=784104 AND id=227853 AND map=0 AND ABS(position_z-9.11)<0.001
  AND ABS(position_x+14393.4)<0.01 AND ABS(position_y-408.558)<0.01;
UPDATE creature SET position_z=91.7528
WHERE guid=784102 AND id=256384 AND map=1 AND ABS(position_z-92.0565)<0.001
  AND ABS(position_x+376.2691)<0.01 AND ABS(position_y+2382.217)<0.01;
UPDATE creature SET position_z=93.3125
WHERE guid=784100 AND id=256386 AND map=1 AND ABS(position_z-94.4152)<0.001
  AND ABS(position_x+371.5208)<0.01 AND ABS(position_y+2457.0435)<0.01;

-- ItemModifiedAppearance for the two tabards, vanilla crate icon for the containers.
INSERT IGNORE INTO item_template
    (entry,class,subclass,name,display_id,quality,flags,inventory_type,item_level,stackable,bonding)
VALUES
    (262764,4,0,'杜隆塔尔运输后勤部战袍',744528,1,0,19,1,1,1),
    (262765,4,0,'艾泽拉斯贸易局战袍',744527,1,0,19,1,1,1),
    (272151,15,0,'受损的安德麦补给箱',8928,2,4,0,55,1,1),
    (248549,15,0,'被劫掠的补给箱',8928,1,0,0,1,20,1);

-- Use new local quest IDs, preserving the unrelated Haradon quests 91899 through 91908.
CREATE TEMPORARY TABLE nc_crates (quest INT PRIMARY KEY, item INT, label VARCHAR(60), quality INT, favor INT);
INSERT INTO nc_crates VALUES
    (59140,248765,'初级',1,5),  (59141,248766,'中级',1,10),
    (59142,248767,'高级',1,15), (59143,248768,'大师级',1,20),
    (59144,248769,'精英',1,25), (59145,248770,'优质初级',2,10),
    (59146,248771,'优质中级',2,20), (59147,248772,'优质高级',2,30),
    (59148,248773,'优质大师级',2,40), (59149,248774,'优质精英',2,50);

INSERT IGNORE INTO item_template (entry,class,name,display_id,quality,item_level,stackable,bonding)
SELECT item,15,CONCAT('密封的',label,'补给箱'),8928,quality,1,20,1 FROM nc_crates;
INSERT IGNORE INTO conditions (condition_entry,type,value1,value2)
SELECT 100000+quest,2,item,1 FROM nc_crates;
INSERT IGNORE INTO quest_template
    (entry,Method,MinLevel,QuestLevel,QuestFlags,SpecialFlags,RequiredCondition,Title,Details,Objectives,
     RequestItemsText,OfferRewardText,ReqItemId1,ReqItemCount1)
SELECT quest,0,1,1,8,1,100000+quest,CONCAT('交付',label,'补给箱（',favor,'点商人青睐）'),
    '将密封的补给箱交给收货员。',CONCAT('交付一个密封的',label,'补给箱。'),
    '请把密封的补给箱交给我。',CONCAT('货物已经登记。你获得了',favor,'点商人青睐。'),item,1 FROM nc_crates;
INSERT IGNORE INTO creature_questrelation (id,quest)
SELECT c.entry,q.quest FROM creature_template c CROSS JOIN nc_crates q WHERE c.entry IN (256386,256390);
INSERT IGNORE INTO creature_involvedrelation (id,quest)
SELECT c.entry,q.quest FROM creature_template c CROSS JOIN nc_crates q WHERE c.entry IN (256386,256390);
DROP TEMPORARY TABLE nc_crates;

-- Entry 227853: the items with real 1.12 templates, plus the 1.60 supply crate.
-- ItemExtendedCost 9077/9078/9083/9084 (10/15/5/50 Reals), 11041 (200 Favor).
INSERT IGNORE INTO netcore_vendor_cost (entry,item,currency,price) VALUES
    (227853,272151,3469,5),(227853,17012,3469,10),
    (227853,17010,3469,15),(227853,17011,3469,15),
    (227853,13518,3469,50),(227853,13519,3469,50),(227853,13520,3469,50),
    (227853,13521,3469,50),(227853,13522,3469,50),
    (256384,262764,3402,200),(256389,262765,3402,200);
INSERT IGNORE INTO npc_vendor (entry,slot,item,itemflags)
SELECT entry,price,item,4 FROM netcore_vendor_cost WHERE entry IN (227853,256384,256389);

-- Gelvas remains tied to the two original Faire events. Mirror his repeatable
-- ticket turn-ins, including their minimum levels. Do not copy one-off rewards.
UPDATE creature_template SET npc_flags = npc_flags | 4 WHERE entry=14828 AND (npc_flags & 4)=0;
INSERT IGNORE INTO conditions (condition_entry,type,value1,value2)
SELECT 160000+q.entry,15,q.MinLevel,1 FROM quest_template q
WHERE q.entry IN (7930,7931,7932,7933,7934,7935,7936,7940,7981) AND q.ReqItemId1=19182 AND q.SpecialFlags & 1;
INSERT IGNORE INTO netcore_vendor_cost (entry,item,currency,price)
SELECT 14828,q.RewItemId1,515,q.ReqItemCount1 FROM quest_template q
WHERE q.entry IN (7930,7931,7932,7933,7934,7935,7936,7940,7981) AND q.ReqItemId1=19182 AND q.SpecialFlags & 1;
-- conditions has a unique key on its values. Several prizes share the same
-- level requirement, and a matching condition can already exist on the realm.
INSERT IGNORE INTO npc_vendor (entry,slot,item,itemflags,condition_id)
SELECT 14828,q.entry,q.RewItemId1,4,c.condition_entry FROM quest_template q
JOIN conditions c ON c.type=15 AND c.value1=q.MinLevel AND c.value2=1 AND c.value3=0 AND c.value4=0 AND c.flags=0
WHERE q.entry IN (7930,7931,7932,7933,7934,7935,7936,7940,7981) AND q.ReqItemId1=19182 AND q.SpecialFlags & 1;

-- 272151, independent rolls and stack bounds from the Forever container data.
INSERT IGNORE INTO item_loot_template (entry,item,ChanceOrQuestChance,groupid,mincountOrRef,maxcount) VALUES
    (272151,13467,10.77,0,2,5),(272151,13466,10.77,0,2,5),(272151,13465,10.77,0,3,5),
    (272151,15417,10,0,2,3),(272151,13463,9.23,0,2,5),(272151,10620,8.46,0,2,5),
    (272151,13755,8.46,0,2,4),(272151,13422,7.69,0,2,5),(272151,8846,6.92,0,2,5),
    (272151,7082,6.15,0,1,1),(272151,7080,5.38,0,1,1),(272151,13468,5.38,0,1,1),
    (272151,12820,5.38,0,2,3),(272151,14344,4.62,0,1,3),(272151,7078,4.62,0,1,1),
    (272151,16203,3.85,0,2,2),(272151,12363,3.08,0,1,1),(272151,12811,2.31,0,1,1),
    (272151,12364,0.77,0,1,1);
