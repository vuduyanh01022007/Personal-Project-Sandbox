--!strict
-- Phase 4 traveling Ferryman tuning. The first visit waits InitialDelaySeconds
-- so the boat does not arrive on top of server start-up.
--
-- Each visit rolls one featured Crop, one featured Fish, and one featured
-- Forage/RareFind. The three featured items sell at a random 1.5x-2.0x value.
-- Two exclusive items rotate from RarePool with per-visit stock.

local MerchantConfig = {}

MerchantConfig.DockSeconds = 300
MerchantConfig.AwaySeconds = 75
MerchantConfig.InitialDelaySeconds = 15
MerchantConfig.ToastOnArrival = true

-- Alongside the end of the pier. The hull is eight studs wide, so x = 13
-- leaves a small water gap instead of parking the boat far offshore.
MerchantConfig.BoatPosition = Vector3.new(13, 0.4, -194)
MerchantConfig.NpcPosition = Vector3.new(3.2, 3.3, -193)
MerchantConfig.PromptRadius = 18

MerchantConfig.FeaturedMultiplierMin = 1.5
MerchantConfig.FeaturedMultiplierMax = 2.0
MerchantConfig.FeaturedCounts = {
	Crop = 1,
	Fish = 1,
	Other = 1,
}

MerchantConfig.RarePool = {
	{ ItemId = "seed_moon_orchid", StockLimit = 5, Price = 120 },
	{ ItemId = "furn_wind_chime", StockLimit = 1, Price = 140 },
	{ ItemId = "furn_koi_pond", StockLimit = 1, Price = 260 },
}

-- Rotate through these pairs so each docked visit offers two different
-- exclusives. Pairs are indexed by visit number.
MerchantConfig.RareRotations = {
	{ "seed_moon_orchid", "furn_wind_chime" },
	{ "seed_moon_orchid", "furn_koi_pond" },
	{ "furn_wind_chime", "furn_koi_pond" },
}

function MerchantConfig.rareDef(itemId: string): { ItemId: string, StockLimit: number, Price: number }?
	for _, def in MerchantConfig.RarePool do
		if def.ItemId == itemId then
			return def
		end
	end
	return nil
end

return MerchantConfig
