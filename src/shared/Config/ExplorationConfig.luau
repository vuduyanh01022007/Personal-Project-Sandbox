--!strict
-- Phase 3 exploration tuning: rarity tiers, biome forage tables, hints, and
-- respawn timers. Items here are registered into ItemsConfig automatically.
--
-- Luck hooks: rollForage(biome, luckMultiplier) gently boosts Rare/Mythic odds
-- so Phase 4 tool tiers and Phase 5 Serenity buffs can pass a multiplier later.

local Types = require(script.Parent.Parent.Types)

export type RarityDef = {
	Name: Types.RarityTier,
	Color: Color3,
	Order: number,
	Weight: number,
}

local Rarity: { [Types.RarityTier]: RarityDef } = {
	Common = {
		Name = "Common",
		Color = Color3.fromRGB(142, 139, 130),
		Order = 1,
		Weight = 55,
	},
	Uncommon = {
		Name = "Uncommon",
		Color = Color3.fromRGB(121, 150, 112),
		Order = 2,
		Weight = 28,
	},
	Rare = {
		Name = "Rare",
		Color = Color3.fromRGB(74, 148, 156),
		Order = 3,
		Weight = 13,
	},
	Mythic = {
		Name = "Mythic",
		Color = Color3.fromRGB(214, 156, 74),
		Order = 4,
		Weight = 4,
	},
}

local Items: { Types.ItemDef } = {
	-- Mountain foraging
	{
		Id = "forage_pine_cone",
		DisplayName = "Wild Pine Cone",
		Category = "Forage",
		Description = "A resinous cone from the high pines. The mountain keeps its warmth.",
		Icon = "P",
		AccentColor = Color3.fromRGB(132, 96, 63),
		Order = 1,
		SellPrice = 12,
		Rarity = "Common",
		Biome = "Mountain",
		JournalTab = "Mountain",
	},
	{
		Id = "forage_chanterelle",
		DisplayName = "Mountain Chanterelle",
		Category = "Forage",
		Description = "A golden woodland mushroom that smells faintly of apricots.",
		Icon = "C",
		AccentColor = Color3.fromRGB(214, 156, 74),
		Order = 2,
		SellPrice = 28,
		Rarity = "Uncommon",
		Biome = "Mountain",
		JournalTab = "Mountain",
	},
	{
		Id = "forage_ginseng",
		DisplayName = "Mist-Kissed Ginseng",
		Category = "Forage",
		Description = "A rare root grown where the cloud mist pools between the stones.",
		Icon = "G",
		AccentColor = Color3.fromRGB(126, 168, 118),
		Order = 3,
		SellPrice = 65,
		Rarity = "Rare",
		Biome = "Mountain",
		JournalTab = "Mountain",
	},
	{
		Id = "rare_heartwood_bloom",
		DisplayName = "Heartwood Bloom",
		Category = "RareFind",
		Description = "A luminous bloom from the ancient Heartwood tree, found only in the hidden grove.",
		Icon = "H",
		AccentColor = Color3.fromRGB(240, 190, 90),
		Order = 5,
		SellPrice = 250,
		Rarity = "Mythic",
		Biome = "Mountain",
		JournalTab = "Mountain",
		Forageable = false,
	},
	{
		Id = "rare_quartz_crystal",
		DisplayName = "Quartz Summit Crystal",
		Category = "RareFind",
		Description = "A singing quartz cluster found only at the mountain summit.",
		Icon = "Q",
		AccentColor = Color3.fromRGB(196, 168, 232),
		Order = 4,
		SellPrice = 160,
		Rarity = "Mythic",
		Biome = "Mountain",
		JournalTab = "Mountain",
	},

	-- Coastal foraging
	{
		Id = "forage_driftwood",
		DisplayName = "Smooth Driftwood",
		Category = "Forage",
		Description = "Sea-smoothed timber, pale as bone and warm from the sun.",
		Icon = "D",
		AccentColor = Color3.fromRGB(180, 156, 120),
		Order = 1,
		SellPrice = 14,
		Rarity = "Common",
		Biome = "Coast",
		JournalTab = "Coast",
	},
	{
		Id = "forage_sea_glass",
		DisplayName = "Tumbled Sea Glass",
		Category = "Forage",
		Description = "A frosty shard of glass worn round by the tide.",
		Icon = "S",
		AccentColor = Color3.fromRGB(122, 190, 178),
		Order = 2,
		SellPrice = 32,
		Rarity = "Uncommon",
		Biome = "Coast",
		JournalTab = "Coast",
	},
	{
		Id = "forage_moon_shell",
		DisplayName = "Spiral Moon Shell",
		Category = "Forage",
		Description = "A pearly spiral shell that hums when held to the ear.",
		Icon = "M",
		AccentColor = Color3.fromRGB(232, 220, 199),
		Order = 3,
		SellPrice = 70,
		Rarity = "Rare",
		Biome = "Coast",
		JournalTab = "Coast",
	},
	{
		Id = "rare_amber_pearl",
		DisplayName = "Sunken Amber Pearl",
		Category = "RareFind",
		Description = "A sunset-colored pearl coughed up by the deep cove.",
		Icon = "A",
		AccentColor = Color3.fromRGB(226, 150, 74),
		Order = 4,
		SellPrice = 175,
		Rarity = "Mythic",
		Biome = "Coast",
		JournalTab = "Coast",
	},
}

local BiomeHints: { [Types.JournalTab]: string } = {
	Mountain = "Found along the misty mountain trail",
	Coast = "Found along the coastal shore",
	Fish = "Caught from the cove waters",
}

local RespawnSeconds: { [Types.Biome]: number } = {
	Mountain = 38,
	Coast = 46,
	Sea = 0,
}

local function adjustedWeight(rarity: Types.RarityTier, luckMultiplier: number): number
	local def = Rarity[rarity]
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

local function rollForage(biome: Types.Biome, luckMultiplier: number?): Types.ItemDef
	local luck = luckMultiplier or 1.0
	local candidates: { Types.ItemDef } = {}
	local totalWeight = 0

	for _, item in Items do
		if item.Biome == biome and item.Rarity and item.Forageable ~= false then
			local weight = adjustedWeight(item.Rarity, luck)
			if weight > 0 then
				table.insert(candidates, item)
				totalWeight += weight
			end
		end
	end

	if totalWeight <= 0 or #candidates == 0 then
		return Items[1]
	end

	local roll = math.random() * totalWeight
	local cursor = 0
	for _, item in candidates do
		local rarity = item.Rarity
		if rarity then
			cursor += adjustedWeight(rarity :: Types.RarityTier, luck)
			if roll <= cursor then
				return item
			end
		end
	end

	return candidates[#candidates]
end

local ExplorationConfig = {
	Rarity = Rarity,
	Items = Items,
	BiomeHints = BiomeHints,
	RespawnSeconds = RespawnSeconds,

	getRarity = function(tier: Types.RarityTier): RarityDef?
		return Rarity[tier]
	end,

	getRarityColor = function(tier: Types.RarityTier?): Color3
		if tier and Rarity[tier] then
			return Rarity[tier].Color
		end
		return Color3.fromRGB(142, 139, 130)
	end,

	getRarityOrder = function(tier: Types.RarityTier?): number
		if tier and Rarity[tier] then
			return Rarity[tier].Order
		end
		return 0
	end,

	rollForage = rollForage,
}

return ExplorationConfig
