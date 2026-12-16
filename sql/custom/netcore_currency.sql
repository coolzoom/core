-- Apply to the characters database before starting mangosd. Safe to reapply.
-- Existing 1.12 rank points and weekly contribution records are independent of this balance.
CREATE TABLE IF NOT EXISTS `character_netcore_currency` (
  `guid` int unsigned NOT NULL,
  `currency` int unsigned NOT NULL,
  `quantity` int unsigned NOT NULL DEFAULT 0,
  PRIMARY KEY (`guid`, `currency`)
) ENGINE=InnoDB;
