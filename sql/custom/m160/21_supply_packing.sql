-- Optional acquisition path for 1.12 realms. Run 20_currency_vendors.sql first.
-- 1.12 has no 1247168 / Stock Crate client spells. At the two depots the same
-- quantity of cloth or bolts plus a Waylaid Crate can instead be packed by quest.
-- Material counts: TrinityCore forever 2026_11_04_50, drops: 2026_11_20_41.
SET NAMES utf8mb4;
-- Keep autocommit on for MyISAM world tables on GTID-enabled MySQL.
INSERT IGNORE INTO creature_loot_template (entry,item,ChanceOrQuestChance,groupid,mincountOrRef,maxcount)
SELECT t.loot_id,248549,MAX(IF(t.rank BETWEEN 1 AND 4,8,2)),0,1,1
FROM creature_template t
JOIN item_template i ON i.entry=248549
WHERE t.entry < 20000 AND t.loot_id>0 AND t.level_min>=10 AND t.type NOT IN (8,11,12,13,14)
  AND t.patch=(SELECT MAX(t2.patch) FROM creature_template t2 WHERE t2.entry=t.entry AND t2.patch<=10)
GROUP BY t.loot_id;

CREATE TEMPORARY TABLE nc_packing (quest INT PRIMARY KEY, material INT, amount INT, crate INT, label VARCHAR(60));
INSERT INTO nc_packing VALUES
    (59150,2589,40,248765,'初级'), (59151,2592,20,248766,'中级'),
    (59152,4338,40,248767,'高级'), (59153,14047,40,248768,'大师级'),
    (59154,2996,20,248770,'优质初级'), (59155,2997,6,248771,'优质中级'),
    (59156,4339,8,248772,'优质高级'), (59157,14048,8,248773,'优质大师级');
INSERT IGNORE INTO conditions (condition_entry,type,value1,value2) VALUES (159150,2,248549,1);
INSERT IGNORE INTO quest_template
    (entry,Method,MinLevel,QuestLevel,QuestFlags,SpecialFlags,RequiredCondition,Title,Details,Objectives,
     RequestItemsText,OfferRewardText,ReqItemId1,ReqItemCount1,ReqItemId2,ReqItemCount2,RewItemId1,RewItemCount1)
SELECT quest,0,1,1,8,1,159150,CONCAT('装填',label,'补给箱'),
    '带来一个被劫掠的补给箱和所需的布料。','把补给箱和布料交给收货员。',
    '请确认布料数量。','补给箱已封好。交付密封的补给箱即可获得商人青睐。',248549,1,material,amount,crate,1
FROM nc_packing;
INSERT IGNORE INTO creature_questrelation (id,quest)
SELECT c.entry,q.quest FROM creature_template c CROSS JOIN nc_packing q WHERE c.entry IN (256386,256390);
INSERT IGNORE INTO creature_involvedrelation (id,quest)
SELECT c.entry,q.quest FROM creature_template c CROSS JOIN nc_packing q WHERE c.entry IN (256386,256390);
DROP TEMPORARY TABLE nc_packing;
