--!strict
-- Economy tuning shared by persistence and the economy service.
--
-- MinimumCoins is the "cove safety net". Every balance is clamped up to it on
-- load, and non-recovery purchases (furniture, shelter upgrades, future shop
-- goods) may never push a player below it. Seed purchases are the recovery
-- path, so they are allowed to spend down to zero normally.

local EconomyConfig = {
	StartingCoins = 100,
	MinimumCoins = 75,
}

return EconomyConfig
