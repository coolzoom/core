-- Two probe characters for the 1.60 port: one human standing on map 2991 (terrain check),
-- one Skyborne (race 95) in Elwynn (race check). Cloned from an existing character so every
-- NOT NULL column is filled. guid is assigned explicitly: this server runs with
-- NO_AUTO_VALUE_ON_ZERO, so inserting 0 does not allocate a new id.
DROP TEMPORARY TABLE IF EXISTS c160;
CREATE TEMPORARY TABLE c160 LIKE characters;
INSERT INTO c160 SELECT * FROM characters WHERE guid > 0 ORDER BY guid LIMIT 1;

DELETE FROM characters WHERE name IN ('Mapper', 'Skyborne') OR guid = 0;
SET @g := (SELECT IFNULL(MAX(guid), 0) FROM characters) + 1;

UPDATE c160 SET guid=@g, name='Mapper', race=1, class=1, gender=0, level=1,
  map=2991, zone=16593, position_x=2148.17, position_y=711.715, position_z=662.367,
  orientation=0, online=0, logout_time=0;
INSERT INTO characters SELECT * FROM c160;

UPDATE c160 SET guid=@g + 1, name='Skyborne', race=95, class=11, gender=0, level=1,
  map=0, zone=12, position_x=-8949.95, position_y=-132.493, position_z=83.5312,
  orientation=0, online=0, logout_time=0;
INSERT INTO characters SELECT * FROM c160;

SELECT guid, name, race, class, map, zone, position_x, position_y, position_z
FROM characters WHERE name IN ('Mapper', 'Skyborne') ORDER BY guid;
