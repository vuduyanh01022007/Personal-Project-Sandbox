--!strict
-- Phase 4 tool progression. Each line has exactly three tiers; tier 1 is the
-- starter tool granted by DataService. ToolService reads these definitions for
-- upgrade costs and live gameplay stats.

local Types = require(script.Parent.Parent.Types)

export type ToolLine = "WateringCan" | "FishingRod" | "ForageBasket" | "Axe"

local ToolsConfig = {}

ToolsConfig.LineOrder = { "WateringCan", "FishingRod", "ForageBasket", "Axe" } :: { ToolLine }

function ToolsConfig.lines(): { string }
	return { "WateringCan", "FishingRod", "ForageBasket", "Axe" }
end

ToolsConfig.LineNames = {
	WateringCan = "Watering Can",
	FishingRod = "Fishing Rod",
	ForageBasket = "Forage Basket",
	Axe = "Woodcutter's Axe",
} :: { [ToolLine]: string }

ToolsConfig.LineBlurbs = {
	WateringCan = "Water faster. The brass can also reach neighbouring plots.",
	FishingRod = "Better rare-fish luck and a wider timing sweet spot.",
	ForageBasket = "Better forage rarity and a chance for bonus finds.",
	Axe = "Stronger strikes need fewer chops and open up the biggest forest trees.",
} :: { [ToolLine]: string }

ToolsConfig.Tiers = {
	WateringCan = {
		{
			Tier = 1,
			Name = "Tin Watering Can",
			ItemId = "tool_watering_can",
			Cost = 0,
			Materials = {},
			WaterSpeedMultiplier = 1.5,
			WaterRadius = 0,
		},
		{
			Tier = 2,
			Name = "Copper Watering Can",
			ItemId = "tool_watering_can_copper",
			Cost = 180,
			Materials = { forage_driftwood = 3 },
			WaterSpeedMultiplier = 2.0,
			WaterRadius = 0,
		},
		{
			Tier = 3,
			Name = "Artisan Brass Can",
			ItemId = "tool_watering_can_brass",
			Cost = 500,
			Materials = { rare_quartz_crystal = 2 },
			WaterSpeedMultiplier = 2.5,
			-- Starter plots are 12 studs apart; 13 reaches the four neighbours.
			WaterRadius = 13,
		},
	},
	FishingRod = {
		{
			Tier = 1,
			Name = "Bamboo Rod",
			ItemId = "tool_fishing_rod",
			Cost = 0,
			Materials = {},
			LuckMultiplier = 1.0,
			SweetSpotBonus = 0.0,
		},
		{
			Tier = 2,
			Name = "Cedar Fly Rod",
			ItemId = "tool_fishing_rod_cedar",
			Cost = 200,
			Materials = { forage_sea_glass = 3 },
			LuckMultiplier = 1.35,
			SweetSpotBonus = 0.06,
		},
		{
			Tier = 3,
			Name = "Tideweaver Rod",
			ItemId = "tool_fishing_rod_tideweaver",
			Cost = 550,
			Materials = { rare_amber_pearl = 2 },
			LuckMultiplier = 1.8,
			SweetSpotBonus = 0.12,
		},
	},
	ForageBasket = {
		{
			Tier = 1,
			Name = "Woven Reed Basket",
			ItemId = "tool_forage_basket_reed",
			Cost = 0,
			Materials = {},
			LuckMultiplier = 1.0,
			DoubleDropChance = 0.0,
		},
		{
			Tier = 2,
			Name = "Cedar Pack Basket",
			ItemId = "tool_forage_basket_cedar",
			Cost = 160,
			Materials = { forage_pine_cone = 3 },
			LuckMultiplier = 1.3,
			DoubleDropChance = 0.20,
		},
		{
			Tier = 3,
			Name = "Summit Explorer Pack",
			ItemId = "tool_forage_basket_summit",
			Cost = 480,
			Materials = { forage_ginseng = 2 },
			LuckMultiplier = 1.75,
			DoubleDropChance = 0.40,
		},
	},
	Axe = {
		{
			Tier = 1,
			Name = "Woodcutter's Axe",
			ItemId = "tool_axe",
			Cost = 0,
			Materials = {},
			ChopPower = 1,
			MaxTreeScale = 1.75,
			ChopBonus = 0,
			Blurb = "A sturdy forest axe. Chops small and mid-sized trees; bigger trunks need a stronger axe.",
		},
		{
			Tier = 2,
			Name = "Reforged Ironwood Axe",
			ItemId = "tool_axe_ironwood",
			Cost = 350,
			Materials = { mat_hardwood = 6, mat_resin = 4, mat_stone = 3 },
			ChopPower = 1.75,
			MaxTreeScale = 2.25,
			ChopBonus = 1,
			Blurb = "A reforged haft and broader bit. Chops faster and fells tall, mature forest trees.",
		},
		{
			Tier = 3,
			Name = "Runewood Feller",
			ItemId = "tool_axe_runewood",
			Cost = 900,
			Materials = { mat_ironwood = 4, mat_hardwood = 10, mat_resin = 6 },
			ChopPower = 2.5,
			MaxTreeScale = 3.2,
			ChopBonus = 2,
			Blurb = "An ancient ironwood axe. Every forest tree is yours to fell, with richer timber yields.",
		},
	},
} :: { [ToolLine]: { Types.ToolTierDef } }

function ToolsConfig.getTier(line: ToolLine, tier: number): Types.ToolTierDef?
	return ToolsConfig.Tiers[line][math.clamp(tier, 1, 3)]
end

function ToolsConfig.getLine(line: ToolLine): { Types.ToolTierDef }
	return ToolsConfig.Tiers[line]
end

function ToolsConfig.maxTier(): number
	return 3
end

function ToolsConfig.nextTier(line: ToolLine, current: number): Types.ToolTierDef?
	if current >= 3 then
		return nil
	end
	return ToolsConfig.Tiers[line][current + 1]
end

function ToolsConfig.tierForItem(itemId: string): (ToolLine?, number?)
	local order: { ToolLine } = { "WateringCan", "FishingRod", "ForageBasket", "Axe" }
	for _, line in order do
		local tiers = (ToolsConfig.Tiers :: any)[line] :: { Types.ToolTierDef }
		for _, def in tiers do
			if def.ItemId == itemId then
				return line :: ToolLine, def.Tier
			end
		end
	end
	return nil, nil
end

return ToolsConfig
