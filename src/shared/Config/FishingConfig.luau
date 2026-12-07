--!strict
-- Phase 3 fishing tuning: species, rarity weights, bite timing, and the cozy
-- timing-bar parameters sent to the client.
--
-- LuckMultiplier is a Phase 4/5 hook and gently boosts Rare/Mythic odds.

local Types = require(script.Parent.Parent.Types)
local ExplorationConfig = require(script.Parent.ExplorationConfig)

export type FishRecord = {
	Id: string,
	DisplayName: string,
	Description: string,
	Icon: string,
	AccentColor: Color3,
	Order: number,
	SellPrice: number,
	Rarity: Types.RarityTier,
	SweetSpotSize: number,
	MarkerSpeed: number,
}

local Fish: { FishRecord } = {
	{
		Id = "fish_tide_minnow",
		DisplayName = "Silver Tide Minnow",
		Description = "A quick little fish that flashes like a coin in the shallows.",
		Icon = "T",
		AccentColor = Color3.fromRGB(176, 190, 196),
		Order = 1,
		SellPrice = 18,
		Rarity = "Common",
		SweetSpotSize = 0.34,
		MarkerSpeed = 0.5,
	},
	{
		Id = "fish_kelp_perch",
		DisplayName = "Kelp Forest Perch",
		Description = "A mossy-green perch that hides between the swaying kelp fronds.",
		Icon = "K",
		AccentColor = Color3.fromRGB(112, 150, 110),
		Order = 2,
		SellPrice = 38,
		Rarity = "Uncommon",
		SweetSpotSize = 0.28,
		MarkerSpeed = 0.58,
	},
	{
		Id = "fish_reef_snapper",
		DisplayName = "Azure Reef Snapper",
		Description = "A bright teal snapper with scales like chips of sea glass.",
		Icon = "R",
		AccentColor = Color3.fromRGB(74, 148, 156),
		Order = 3,
		SellPrice = 85,
		Rarity = "Rare",
		SweetSpotSize = 0.22,
		MarkerSpeed = 0.66,
	},
	{
		Id = "fish_lantern_koi",
		DisplayName = "Golden Lantern Koi",
		Description = "A mythic koi said to carry a lantern's warmth in its scales.",
		Icon = "L",
		AccentColor = Color3.fromRGB(214, 156, 74),
		Order = 4,
		SellPrice = 210,
		Rarity = "Mythic",
		SweetSpotSize = 0.16,
		MarkerSpeed = 0.74,
	},
}

local function adjustedWeight(rarity: Types.RarityTier, luckMultiplier: number): number
	local def = ExplorationConfig.getRarity(rarity)
	if not def then
		return 1
	end
	local luck = math.max(1, luckMultiplier)
	if rarity == "Rare" then
		return def.Weight * luck
	elseif rarity == "Mythic" then
		return def.Weight * (1 + (luck - 1) * 1.5)
	end
	return def.Weight
end

local function rollFish(luckMultiplier: number?): FishRecord
	local luck = luckMultiplier or 1.0
	local totalWeight = 0
	for _, fish in Fish do
		totalWeight += adjustedWeight(fish.Rarity, luck)
	end

	local roll = math.random() * totalWeight
	local cursor = 0
	for _, fish in Fish do
		cursor += adjustedWeight(fish.Rarity, luck)
		if roll <= cursor then
			return fish
		end
	end
	return Fish[#Fish]
end

local function getFish(fishId: string): FishRecord?
	for _, fish in Fish do
		if fish.Id == fishId then
			return fish
		end
	end
	return nil
end

local FishingConfig = {
	Fish = Fish,
	BiteMinSeconds = 2.5,
	BiteMaxSeconds = 6.0,
	MinReelSeconds = 0.3,
	MaxReelSeconds = 15.0,
	MinCastDistance = 2,
	MaxCastDistance = 60,
	CastDistance = 24,
	CancelDistance = 30,
	ReelTimeoutSeconds = 16,

	rollFish = rollFish,
	getFish = getFish,
}

return FishingConfig
