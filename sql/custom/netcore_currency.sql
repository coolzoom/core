-- Apply to the characters database before starting mangosd. Safe to reapply.
-- Existing 1.12 rank points and weekly contribution records are independent of this balance.
CREATE TABLE IF NOT EXISTS `character_netcore_currency` (
  `guid` int unsigned NOT NULL,
  `currency` int unsigned NOT NULL,
  `quantity` int unsigned NOT NULL DEFAULT 0,
  PRIMARY KEY (`guid`, `currency`)
) ENGINE=InnoDB;

-- A single row per character and dungeon boss, updated on the next day's first loot.
CREATE TABLE IF NOT EXISTS `character_netcore_daily` (
  `guid` int unsigned NOT NULL,
  `boss` int unsigned NOT NULL,
  `claim_day` int unsigned NOT NULL,
  PRIMARY KEY (`guid`, `boss`)
) ENGINE=InnoDB;
