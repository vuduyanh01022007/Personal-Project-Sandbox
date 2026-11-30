--!strict
-- Crop definitions. Each crop owns its seed and harvested-crop item IDs so
-- Phase 3/4 can add foraged goods and tool tiers without changing this shape.

local Types = require(script.Parent.Parent.Types)

local function stageTable(): { Types.CropStageDef }
	return {
		{ Name = "Sprout", Threshold = 0 },
		{ Name = "Growing", Threshold = 0.5 },
		{ Name = "Mature", Threshold = 1 },
	}
end

local CropsConfig: { [string]: Types.CropDef } = {
	coastal_turnip = {
		SeedId = "seed_turnip",
		CropId = "crop_turnip",
		DisplayName = "Coastal Turnip",
		SeedDisplayName = "Coastal Turnip Seeds",
		CropDisplayName = "Coastal Turnip",
		Description = "A cheerful root vegetable that loves salty air. Quick and forgiving.",
		SeedPrice = 10,
		SellPrice = 18,
		GrowthTimeSeconds = 30,
		WaterSpeedMultiplier = 1.5,
		Yield = 1,
		Stages = stageTable(),
		AccentColor = Color3.fromRGB(177, 129, 163),
		Icon = "T",
		Order = 1,
	},

	mountain_mint = {
		SeedId = "seed_mint",
		CropId = "crop_mint",
		DisplayName = "Mountain Mint",
		SeedDisplayName = "Mountain Mint Seeds",
		CropDisplayName = "Mountain Mint",
		Description = "Cool, bright leaves gathered from the high slopes. A steady seller.",
		SeedPrice = 25,
		SellPrice = 46,
		GrowthTimeSeconds = 60,
		WaterSpeedMultiplier = 1.5,
		Yield = 1,
		Stages = stageTable(),
		AccentColor = Color3.fromRGB(126, 168, 118),
		Icon = "M",
		Order = 2,
	},

	sea_lavender = {
		SeedId = "seed_lavender",
		CropId = "crop_lavender",
		DisplayName = "Sea Lavender",
		SeedDisplayName = "Sea Lavender Seeds",
		CropDisplayName = "Sea Lavender",
		Description = "Silvery-purple blooms that smell of the tide. Worth the wait.",
		SeedPrice = 55,
		SellPrice = 110,
		GrowthTimeSeconds = 120,
		WaterSpeedMultiplier = 1.6,
		Yield = 1,
		Stages = stageTable(),
		AccentColor = Color3.fromRGB(150, 139, 205),
		Icon = "L",
		Order = 3,
	},

	golden_tea = {
		SeedId = "seed_tea",
		CropId = "crop_tea",
		DisplayName = "Golden Tea Leaf",
		SeedDisplayName = "Golden Tea Seeds",
		CropDisplayName = "Golden Tea Leaf",
		Description = "A rare hillside cultivar with honeyed leaves. The cove's premium crop.",
		SeedPrice = 120,
		SellPrice = 260,
		GrowthTimeSeconds = 240,
		WaterSpeedMultiplier = 1.75,
		Yield = 1,
		Stages = stageTable(),
		AccentColor = Color3.fromRGB(211, 171, 77),
		Icon = "G",
		Order = 4,
	},
}

return CropsConfig
