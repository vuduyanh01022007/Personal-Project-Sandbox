--!strict
-- Phase 2 shelter tier definitions. UpgradeCost on a tier is the cost required
-- to reach that tier, so Tier 2 costs 250 and Tier 3 costs 750.

local Types = require(script.Parent.Parent.Types)

type ShelterModule = {
	Tiers: { Types.ShelterTierDef },
	MaxTier: number,
	get: (tier: number) -> Types.ShelterTierDef?,
	getNext: (tier: number) -> Types.ShelterTierDef?,
}

local tiers: { Types.ShelterTierDef } = {
	{
		Tier = 1,
		Name = "Canvas Camp Tent",
		Description = "A warm pitched-canvas tent on a quiet stone clearing.",
		GridCellsX = 16,
		GridCellsZ = 16,
		MaxFurniture = 12,
		UpgradeCost = nil,
	},
	{
		Tier = 2,
		Name = "Pine Mountain Cabin",
		Description = "A cedar cabin with a porch and room for a proper homestead.",
		GridCellsX = 24,
		GridCellsZ = 24,
		MaxFurniture = 28,
		UpgradeCost = {
			Coins = 250,
			Items = {},
		},
	},
	{
		Tier = 3,
		Name = "Sea-View Coastal Cottage",
		Description = "A whitewashed cottage with a wrap-around deck and sea-window.",
		GridCellsX = 28,
		GridCellsZ = 28,
		MaxFurniture = 48,
		UpgradeCost = {
			Coins = 750,
			Items = {},
		},
	},
}

local ShelterConfig: ShelterModule = {
	Tiers = tiers,
	MaxTier = #tiers,

	get = function(tier: number): Types.ShelterTierDef?
		return tiers[tier]
	end,

	getNext = function(tier: number): Types.ShelterTierDef?
		return tiers[tier + 1]
	end,
}

return ShelterConfig
