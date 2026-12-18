-- NCX1 v5. Apply after 20_currency_vendors.sql, including on realms with v4 packing quests.
-- TrinityCore forever 2026_11_04_50 Read Label and classic_crate_bundle,
-- 2026_12_03_67 Stock Crate results and 2026_11_29_50 Crate Return (93862).
-- Keep autocommit enabled on mixed MyISAM/InnoDB realms.
SET NAMES utf8mb4;

-- Stop offering the old eight cloth shortcuts. Preserve existing quest logs and turn-ins.
DELETE r FROM creature_questrelation r JOIN quest_template q ON q.entry=r.quest
WHERE r.id IN (256386,256390) AND q.entry BETWEEN 59150 AND 59157
  AND q.ReqItemId1=248549 AND q.RewItemId1 IN (248765,248766,248767,248768,248770,248771,248772,248773);

INSERT IGNORE INTO item_template (entry,class,name,display_id,quality,item_level,stackable,bonding) VALUES
    (248682,15,'遭劫的板条箱：初级草药',8928,1,1,20,1),
    (248683,15,'遭劫的板条箱：初级矿石',8928,1,1,20,1),
    (248684,15,'遭劫的板条箱：初级纺织品',8928,1,1,20,1),
    (248685,15,'遭劫的板条箱：初级奇珍',8928,1,1,20,1),
    (248686,15,'遭劫的板条箱：中级草药',8928,1,1,20,1),
    (248687,15,'遭劫的板条箱：中级矿石',8928,1,1,20,1),
    (248688,15,'遭劫的板条箱：中级纺织品',8928,1,1,20,1),
    (248689,15,'遭劫的板条箱：中级奇珍',8928,1,1,20,1),
    (248690,15,'遭劫的板条箱：高级根茎草药',8928,1,1,20,1),
    (248691,15,'遭劫的板条箱：高级开花草药',8928,1,1,20,1),
    (248692,15,'遭劫的板条箱：高级矿石',8928,1,1,20,1),
    (248693,15,'遭劫的板条箱：高级纺织品',8928,1,1,20,1),
    (248694,15,'遭劫的板条箱：高级奇珍',8928,1,1,20,1),
    (248695,15,'遭劫的板条箱：大师级根茎草药',8928,1,1,20,1),
    (248696,15,'遭劫的板条箱：大师级开花草药',8928,1,1,20,1),
    (248697,15,'遭劫的板条箱：大师级矿石',8928,1,1,20,1),
    (248698,15,'遭劫的板条箱：大师级纺织品',8928,1,1,20,1),
    (248699,15,'遭劫的板条箱：大师级奇珍',8928,1,1,20,1),
    (248702,15,'遭劫的板条箱：初级布料',8928,2,1,20,1),
    (248703,15,'遭劫的板条箱：初级锭',8928,2,1,20,1),
    (248704,15,'遭劫的板条箱：初级零件',8928,2,1,20,1),
    (248705,15,'遭劫的板条箱：中级布料',8928,2,1,20,1),
    (248706,15,'遭劫的板条箱：中级锭',8928,2,1,20,1),
    (248707,15,'遭劫的板条箱：中级零件',8928,2,1,20,1),
    (248708,15,'遭劫的板条箱：高级布料',8928,2,1,20,1),
    (248709,15,'遭劫的板条箱：高级锭',8928,2,1,20,1),
    (248710,15,'遭劫的板条箱：高级零件',8928,2,1,20,1),
    (248711,15,'遭劫的板条箱：大师级布料',8928,2,1,20,1),
    (248712,15,'遭劫的板条箱：大师级锭',8928,2,1,20,1),
    (248713,15,'遭劫的板条箱：大师级零件',8928,2,1,20,1),
    (262902,15,'伪造的送货收据',7726,1,1,20,1),
    (262917,15,'公证的集装箱',8928,1,1,20,1);

-- Each row is one alternative full bundle. Neither 248769 nor 248774 has a production rule.
CREATE TABLE IF NOT EXISTS netcore_crate_bundle (
    label MEDIUMINT UNSIGNED NOT NULL,
    material MEDIUMINT UNSIGNED NOT NULL,
    amount TINYINT UNSIGNED NOT NULL,
    sealed MEDIUMINT UNSIGNED NOT NULL,
    PRIMARY KEY (label,material)
) ENGINE=InnoDB;
START TRANSACTION;
DELETE FROM netcore_crate_bundle WHERE label BETWEEN 248682 AND 248699 OR label BETWEEN 248702 AND 248713;
INSERT INTO netcore_crate_bundle (label,material,amount,sealed) VALUES
    (248682,2447,20,248765),(248682,765,20,248765),(248682,2449,10,248765),
    (248682,785,10,248765),(248682,2450,10,248765),(248683,2770,20,248765),
    (248683,2771,20,248765),(248684,2589,40,248765),(248684,2318,20,248765),
    (248685,10940,20,248765),(248685,10939,4,248765),(248685,10978,6,248765),
    (248685,11084,2,248765),(248686,3820,10,248766),(248686,2453,10,248766),
    (248686,3355,10,248766),(248686,3369,10,248766),(248686,3356,10,248766),
    (248687,2775,10,248766),(248687,2772,20,248766),(248688,2592,20,248766),
    (248688,4306,40,248766),(248688,2319,20,248766),(248689,11083,20,248766),
    (248689,11082,4,248766),(248689,11138,6,248766),(248689,11139,2,248766),
    (248690,3357,20,248767),(248690,3818,10,248767),(248690,3821,10,248767),
    (248690,3358,10,248767),(248691,3819,10,248767),(248691,4625,10,248767),
    (248691,8831,20,248767),(248691,8836,10,248767),(248692,2776,10,248767),
    (248692,3858,20,248767),(248693,4338,40,248767),(248693,4234,20,248767),
    (248694,11137,20,248767),(248694,11135,4,248767),(248694,11177,6,248767),
    (248694,11178,2,248767),(248695,13464,10,248768),(248695,8838,20,248768),
    (248695,8839,10,248768),(248695,8845,10,248768),(248695,8846,10,248768),
    (248696,13463,20,248768),(248696,13465,20,248768),(248696,13466,20,248768),
    (248696,13467,20,248768),(248697,7911,10,248768),(248697,10620,20,248768),
    (248697,11370,20,248768),(248698,14047,40,248768),(248698,4304,20,248768),
    (248698,8170,20,248768),(248699,11176,20,248768),(248699,11175,4,248768),
    (248699,14343,6,248768),(248699,14344,2,248768),(248702,4231,2,248770),
    (248702,2996,20,248770),(248703,2840,20,248770),(248703,3576,20,248770),
    (248703,2841,10,248770),(248704,4359,16,248770),(248704,4361,16,248770),
    (248704,4363,4,248770),(248705,2997,6,248771),(248705,4305,10,248771),
    (248705,4233,2,248771),(248706,2842,10,248771),(248706,3575,20,248771),
    (248707,4371,8,248771),(248707,4375,7,248771),(248707,4382,4,248771),
    (248707,10558,45,248771),(248708,4339,8,248772),(248708,4236,2,248772),
    (248709,3860,20,248772),(248709,3859,15,248772),(248709,3577,10,248772),
    (248710,4387,8,248772),(248710,10559,5,248772),(248710,10560,12,248772),
    (248710,10561,5,248772),(248711,14048,8,248773),(248711,8172,2,248773),
    (248712,11371,2,248773),(248712,6037,10,248773),(248712,12359,20,248773),
    (248713,15994,5,248773),(248713,18631,5,248773),(248713,16000,2,248773);
COMMIT;

-- The smuggling vendors at the two depots. Vanilla display substitutes.
INSERT IGNORE INTO creature_template
    (entry,name,subname,level_min,level_max,faction,npc_flags,display_id1,
     display_probability1,display_total_probability,type,unit_class,static_flags1,flags_extra)
VALUES
    (256672,'库尔维克·影蹄','',25,25,29,4,2092,1,1,7,1,138412102,2),
    (256742,'迪安娜·轻步','',25,25,12,4,3260,1,1,7,1,138412102,2);
INSERT IGNORE INTO creature (guid,id,map,position_x,position_y,position_z,orientation,wander_distance) VALUES
    (784105,256672,1,-420.7691,-2426.0764,91.67504,3.450518,0),
    (784106,256742,0,-9681.21,-1880.97,54.141,0,0);
-- Align just the original Shadowhoof spawn to the 1.12 walkable floor.
UPDATE creature SET position_z=91.67504 WHERE guid=784105 AND id=256672 AND map=1
    AND ABS(position_z-91.7584)<0.001 AND ABS(position_x+420.7691)<0.01 AND ABS(position_y+2426.0764)<0.01;
-- ItemExtendedCost 11047/11048.
INSERT IGNORE INTO netcore_vendor_cost (entry,item,currency,price) VALUES (256672,262902,3402,15),(256742,262902,3402,15);
INSERT IGNORE INTO npc_vendor (entry,slot,item,itemflags) VALUES (256672,1,262902,4),(256742,1,262902,4);

-- Faction indices 49 and 55 from 1.60 are unused in 1.12.1. Split the quest
-- by race so one hand-in credits only the player's faction in the vanilla core.
INSERT IGNORE INTO faction (id,build,reputation_list_id,base_rep_race_mask1,reputation_flags1,name,description) VALUES
    (2586,5875,49,77,16,'艾泽拉斯贸易局',''),
    (2587,5875,55,178,16,'杜隆塔尔运输后勤部','');
INSERT IGNORE INTO conditions (condition_entry,type,value1,value2) VALUES (159158,2,262917,1);
INSERT IGNORE INTO quest_template
    (entry,Method,MinLevel,QuestLevel,QuestFlags,SpecialFlags,RequiredRaces,RequiredCondition,Title,Details,
     Objectives,RequestItemsText,OfferRewardText,ReqItemId1,ReqItemCount1,RewRepFaction1,RewRepValue1)
SELECT q.quest,0,1,0,8,1,q.races,c.condition_entry,'退还板条箱','把公证的集装箱退还给当地的贸易代表。',
    '退还一个公证的集装箱。','请出示公证的集装箱。','已登记退回的集装箱。',262917,1,q.faction_id,50
FROM (SELECT 59158 quest,77 races,2586 faction_id UNION ALL SELECT 59159,178,2587) q
JOIN conditions c ON c.type=2 AND c.value1=262917 AND c.value2=1 AND c.value3=0 AND c.value4=0 AND c.flags=0;
INSERT IGNORE INTO creature_questrelation (id,quest) VALUES (256390,59158),(256386,59159);
INSERT IGNORE INTO creature_involvedrelation (id,quest) VALUES (256390,59158),(256386,59159);
