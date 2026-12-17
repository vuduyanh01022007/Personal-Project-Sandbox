--!strict
-- Phase 4 traveling Ferryman tuning.
--
-- While the ferryman is away, a server-side roulette spins once per minute with
-- a fixed chance to summon him. The roulette pauses for the whole docked visit
-- (5 / 7.5 / 10 minutes) and resumes once he departs. Shorter visits carry
-- higher-rarity cargo and a stronger featured-goods multiplier.
--
-- Each visit rolls one featured Crop, one featured Fish, and one featured
-- Forage/RareFind at the visit tier's multiplier. Two exclusives from the
-- visit tier's RareItems list are offered with per-visit stock.

local Types = require(script.Parent.Parent.Types)

export type FerrymanVisitTier = {
	Id: string,
	Label: string,
	Rarity: Types.RarityTier,
	DurationSeconds: number,
	Weight: number,
	RareItems: { string },
	FeaturedMultiplierMin: number?,
	FeaturedMultiplierMax: number?,
	ArrivalMessage: string?,
}

export type FerrymanRareDef = {
	ItemId: string,
	StockLimit: number,
	Price: number,
	Rarity: Types.RarityTier?,
}

local MerchantConfig = {}

-- Roulette tuning -----------------------------------------------------------
-- 25% chance per minute while away: average ~4 minutes between departures
-- and ~76% chance he appears within 5 minutes. The first spin waits one full
-- minute after server start so he never arrives on top of startup.
MerchantConfig.RouletteIntervalSeconds = 60
MerchantConfig.RouletteChancePerMinute = 0.25
MerchantConfig.InitialDelaySeconds = 60
MerchantConfig.ToastOnArrival = true

-- Legacy names kept for any external tooling; the roulette is authoritative.
MerchantConfig.DockSeconds = 300
MerchantConfig.AwaySeconds = 60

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

-- Visit tiers ---------------------------------------------------------------
-- Shorter dock = rarer cargo and richer featured multipliers. Weights sum to 1.
MerchantConfig.VisitTiers = {
	{
		Id = "mythic",
		Label = "Mythic Cargo",
		Rarity = "Mythic",
		DurationSeconds = 300, -- 5 minutes
		Weight = 0.20,
		RareItems = { "furn_koi_pond", "seed_moon_orchid" },
		FeaturedMultiplierMin = 1.8,
		FeaturedMultiplierMax = 2.25,
		ArrivalMessage = "The Ferryman has docked with rare Mythic cargo!",
	},
	{
		Id = "rare",
		Label = "Rare Cargo",
		Rarity = "Rare",
		DurationSeconds = 450, -- 7.5 minutes
		Weight = 0.35,
		RareItems = { "furn_koi_pond", "furn_wind_chime" },
		FeaturedMultiplierMin = 1.6,
		FeaturedMultiplierMax = 2.0,
		ArrivalMessage = "The Ferryman has docked with Rare cargo!",
	},
	{
		Id = "uncommon",
		Label = "Uncommon Cargo",
		Rarity = "Uncommon",
		DurationSeconds = 600, -- 10 minutes
		Weight = 0.45,
		RareItems = { "seed_moon_orchid", "furn_wind_chime" },
		FeaturedMultiplierMin = 1.4,
		FeaturedMultiplierMax = 1.8,
		ArrivalMessage = "The Ferryman has docked with Uncommon cargo.",
	},
} :: { FerrymanVisitTier }

MerchantConfig.RarePool = {
	{ ItemId = "seed_moon_orchid", StockLimit = 5, Price = 120, Rarity = "Rare" },
	{ ItemId = "furn_wind_chime", StockLimit = 1, Price = 140, Rarity = "Uncommon" },
	{ ItemId = "furn_koi_pond", StockLimit = 1, Price = 260, Rarity = "Mythic" },
} :: { FerrymanRareDef }

-- Kept for older docs/tools; the live service uses VisitTiers.
MerchantConfig.RareRotations = {
	{ "seed_moon_orchid", "furn_wind_chime" },
	{ "furn_koi_pond", "seed_moon_orchid" },
	{ "furn_koi_pond", "furn_wind_chime" },
}

function MerchantConfig.rareDef(itemId: string): FerrymanRareDef?
	for _, def in MerchantConfig.RarePool do
		if def.ItemId == itemId then
			return def
		end
	end
	return nil
end

function MerchantConfig.getVisitTier(tierId: string): FerrymanVisitTier?
	for _, tier in MerchantConfig.VisitTiers do
		if tier.Id == tierId then
			return tier
		end
	end
	return nil
end

return MerchantConfig
