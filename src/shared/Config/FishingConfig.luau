--!strict
-- Phase 3 / Ocean rework fishing tuning: species, rarity weights, bite timing,
-- and the cozy timing-bar parameters sent to the client.
--
-- Each fishing region has its own weighted pool. Fish rarities still use the
-- weights from ExplorationConfig.Rarity; deeper pools simply hold rarer fish,
-- which naturally improves the odds of a rare or mythic catch. LuckMultiplier
-- is the Phase 4/5 hook and gently boosts Rare/Mythic odds as before.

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
	-- Original four (mostly Shallows / OpenSea, with their old profiles).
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

	-- Ocean rework additions (10 new species across the four regions).
	{
		Id = "fish_sandbar_goby",
		DisplayName = "Sandbar Goby",
		Description = "A tiny amber goby that darts between the warm sand ripples.",
		Icon = "G",
		AccentColor = Color3.fromRGB(212, 180, 118),
		Order = 5,
		SellPrice = 22,
		Rarity = "Common",
		SweetSpotSize = 0.36,
		MarkerSpeed = 0.48,
	},
	{
		Id = "fish_opal_sardine",
		DisplayName = "Opal Sardine",
		Description = "A slim silver schooler that catches dawn light like sea opal.",
		Icon = "O",
		AccentColor = Color3.fromRGB(184, 206, 214),
		Order = 6,
		SellPrice = 26,
		Rarity = "Common",
		SweetSpotSize = 0.35,
		MarkerSpeed = 0.5,
	},
	{
		Id = "fish_reef_clownfish",
		DisplayName = "Coral Clownfish",
		Description = "A cheerful orange reef dweller that never strays far from home coral.",
		Icon = "C",
		AccentColor = Color3.fromRGB(232, 138, 88),
		Order = 7,
		SellPrice = 46,
		Rarity = "Uncommon",
		SweetSpotSize = 0.3,
		MarkerSpeed = 0.56,
	},
	{
		Id = "fish_coral_pipefish",
		DisplayName = "Coral Pipefish",
		Description = "A slender lavender dancer that threads slowly through the reef garden.",
		Icon = "P",
		AccentColor = Color3.fromRGB(172, 140, 218),
		Order = 8,
		SellPrice = 54,
		Rarity = "Uncommon",
		SweetSpotSize = 0.28,
		MarkerSpeed = 0.6,
	},
	{
		Id = "fish_kelp_seahorse",
		DisplayName = "Kelp Seahorse",
		Description = "A tiny curling seahorse the color of new sage, wrapped around one frond.",
		Icon = "H",
		AccentColor = Color3.fromRGB(150, 186, 128),
		Order = 9,
		SellPrice = 62,
		Rarity = "Uncommon",
		SweetSpotSize = 0.27,
		MarkerSpeed = 0.6,
	},
	{
		Id = "fish_twilight_mackerel",
		DisplayName = "Twilight Mackerel",
		Description = "A dusky blue runner with silver bars that shine only in evening light.",
		Icon = "M",
		AccentColor = Color3.fromRGB(108, 136, 180),
		Order = 10,
		SellPrice = 58,
		Rarity = "Uncommon",
		SweetSpotSize = 0.29,
		MarkerSpeed = 0.58,
	},
	{
		Id = "fish_moonlit_halibut",
		DisplayName = "Moonlit Halibut",
		Description = "A broad pale flatfish that drifts along the seabed like a fallen moonpetal.",
		Icon = "B",
		AccentColor = Color3.fromRGB(196, 202, 190),
		Order = 11,
		SellPrice = 132,
		Rarity = "Rare",
		SweetSpotSize = 0.21,
		MarkerSpeed = 0.68,
	},
	{
		Id = "fish_angler_lanternfish",
		DisplayName = "Angler Lanternfish",
		Description = "A small dark angler with a glowing lure that bobs like a far-off porch light.",
		Icon = "A",
		AccentColor = Color3.fromRGB(96, 170, 196),
		Order = 12,
		SellPrice = 148,
		Rarity = "Rare",
		SweetSpotSize = 0.2,
		MarkerSpeed = 0.7,
	},
	{
		Id = "fish_tideglass_marlin",
		DisplayName = "Tideglass Marlin",
		Description = "A swift glass-blue marlin whose bill leaves a thin bright wake.",
		Icon = "N",
		AccentColor = Color3.fromRGB(86, 176, 190),
		Order = 13,
		SellPrice = 246,
		Rarity = "Mythic",
		SweetSpotSize = 0.15,
		MarkerSpeed = 0.78,
	},
	{
		Id = "fish_abyssal_gulper",
		DisplayName = "Abyssal Gulper",
		Description = "A deep-water myth said to swallow lantern light whole and glow from within.",
		Icon = "U",
		AccentColor = Color3.fromRGB(140, 118, 196),
		Order = 14,
		SellPrice = 285,
		Rarity = "Mythic",
		SweetSpotSize = 0.14,
		MarkerSpeed = 0.8,
	},
}

-- Region pools: fish ids in each fishing region. Rarity weights come from
-- ExplorationConfig.Rarity, so deep water naturally yields rarer catches.
local RegionPools: { [Types.OceanRegion]: { string } } = {
	Shallows = {
		"fish_tide_minnow",
		"fish_sandbar_goby",
		"fish_opal_sardine",
		"fish_kelp_perch",
		"fish_reef_snapper",
		"fish_lantern_koi",
	},
	Reef = {
		"fish_reef_clownfish",
		"fish_coral_pipefish",
		"fish_reef_snapper",
		"fish_tideglass_marlin",
	},
	OpenSea = {
		"fish_opal_sardine",
		"fish_kelp_perch",
		"fish_twilight_mackerel",
		"fish_kelp_seahorse",
		"fish_reef_snapper",
		"fish_moonlit_halibut",
		"fish_lantern_koi",
	},
	DeepTrench = {
		"fish_twilight_mackerel",
		"fish_moonlit_halibut",
		"fish_angler_lanternfish",
		"fish_tideglass_marlin",
		"fish_lantern_koi",
		"fish_abyssal_gulper",
	},
}

local function getFish(fishId: string): FishRecord?
	for _, fish in Fish do
		if fish.Id == fishId then
			return fish
		end
	end
	return nil
end

local function getRegionFish(region: Types.OceanRegion): { FishRecord }
	local result: { FishRecord } = {}
	for _, fishId in RegionPools[region] do
		local fish = getFish(fishId)
		if fish then
			table.insert(result, fish)
		end
	end
	return result
end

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

local function rollFish(luckMultiplier: number?, region: Types.OceanRegion?): FishRecord
	local luck = luckMultiplier or 1.0
	local chosenRegion: Types.OceanRegion = region or "Shallows"
	local pool = getRegionFish(chosenRegion)
	if #pool == 0 then
		pool = getRegionFish("Shallows")
	end
	if #pool == 0 then
		return Fish[1]
	end

	local totalWeight = 0
	for _, fish in pool do
		totalWeight += adjustedWeight(fish.Rarity, luck)
	end

	local roll = math.random() * totalWeight
	local cursor = 0
	for _, fish in pool do
		cursor += adjustedWeight(fish.Rarity, luck)
		if roll <= cursor then
			return fish
		end
	end
	return pool[#pool]
end

local FishingConfig = {
	Fish = Fish,
	RegionPools = RegionPools,
	BiteMinSeconds = 2.5,
	BiteMaxSeconds = 6.0,
	MinReelSeconds = 0.3,
	MaxReelSeconds = 15.0,
	MinCastDistance = 2,
	MaxCastDistance = 60,
	CastDistance = 24,
	CancelDistance = 30,
	ReelTimeoutSeconds = 16,
	-- Boat casting cancels if the hull is moving faster than these thresholds.
	BoatCastSpeed = 3.0,
	BoatCancelSpeed = 4.0,
	BoatCastDistanceBonus = 10,

	rollFish = rollFish,
	getFish = getFish,
	getRegionFish = getRegionFish,
}

return FishingConfig
