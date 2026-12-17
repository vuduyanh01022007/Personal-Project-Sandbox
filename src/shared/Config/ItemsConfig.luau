--!strict
-- Master item registry. Seeds and crops are generated from CropsConfig so the
-- two sources cannot drift. Phase 2+ items (furniture) and Phase 3+ finds can
-- be appended here without touching inventory or UI code.

local Types = require(script.Parent.Parent.Types)
local CropsConfig = require(script.Parent.CropsConfig)
local FurnitureConfig = require(script.Parent.FurnitureConfig)
local ExplorationConfig = require(script.Parent.ExplorationConfig)
local FishingConfig = require(script.Parent.FishingConfig)
local ToolsConfig = require(script.Parent.ToolsConfig)
local MaterialConfig = require(script.Parent.MaterialConfig)

type ItemsModule = {
	Items: { [string]: Types.ItemDef },
	get: (itemId: string) -> Types.ItemDef?,
	getByCategory: (category: Types.ItemCategory) -> { Types.ItemDef },
	getSorted: () -> { Types.ItemDef },
	getCrops: () -> { Types.CropDef },
	getCropBySeed: (seedId: string) -> Types.CropDef?,
	getJournalItems: (tab: Types.JournalTab) -> { Types.ItemDef },
	getAllJournalItems: () -> { Types.ItemDef },
}

local items: { [string]: Types.ItemDef } = {}
local crops: { Types.CropDef } = {}

local MUTATION_ACCENT = Color3.fromRGB(201, 137, 234)

for _, crop in CropsConfig do
	table.insert(crops, crop)

	items[crop.SeedId] = {
		Id = crop.SeedId,
		DisplayName = crop.SeedDisplayName,
		Category = "Seed",
		Description = crop.Description,
		Icon = crop.Icon,
		AccentColor = crop.AccentColor,
		Order = crop.Order,
		BuyPrice = crop.SeedPrice,
		CropId = crop.CropId,
		MerchantOnly = crop.MerchantOnly,
	}

	items[crop.CropId] = {
		Id = crop.CropId,
		DisplayName = crop.CropDisplayName,
		Category = "Crop",
		Description = "A fresh harvest. Take it to the Selling Stand.",
		Icon = crop.Icon,
		AccentColor = crop.AccentColor,
		Order = crop.Order,
		SellPrice = crop.SellPrice,
		SeedId = crop.SeedId,
		MerchantOnly = crop.MerchantOnly,
	}

	-- Mutated harvests are separate items so they get their own satchel slot
	-- and their own row in the Selling Stand.
	if crop.MutatedCropId then
		items[crop.MutatedCropId] = {
			Id = crop.MutatedCropId,
			DisplayName = `Mutated {crop.CropDisplayName}`,
			Category = "Crop",
			Description = `A rare mutated harvest. It sells for far more than a normal {crop.CropDisplayName}.`,
			Icon = crop.Icon,
			AccentColor = crop.AccentColor:Lerp(MUTATION_ACCENT, 0.55),
			Order = crop.Order + 0.5,
			SellPrice = math.ceil(crop.SellPrice * (crop.MutationMultiplier or 2.5)),
			SeedId = crop.SeedId,
			IsMutated = true,
		}
	end
end

items.tool_forage_basket_reed = {
	Id = "tool_forage_basket_reed",
	DisplayName = "Woven Reed Basket",
	Category = "Tool",
	Description = "A light reed basket for mountain and shore foraging.",
	Icon = "B",
	AccentColor = Color3.fromRGB(150, 132, 92),
	Order = 3,
	ToolKind = "ForageBasket",
}

-- Generate every tool tier from ToolsConfig so names, icons, and upgrade stats
-- cannot drift. Order keeps the three starter tools first.
for _, rawLine in ToolsConfig.lines() do
	local line = rawLine :: any
	for _, def in (ToolsConfig.Tiers :: any)[rawLine] do
		local accent = if line == "WateringCan"
			then Color3.fromRGB(104, 156, 168)
			elseif line == "FishingRod" then Color3.fromRGB(168, 146, 100)
			elseif line == "Axe" then
				if def.Tier == 1 then Color3.fromRGB(150, 116, 82)
				elseif def.Tier == 2 then Color3.fromRGB(108, 126, 138)
				else Color3.fromRGB(126, 96, 170)
			else Color3.fromRGB(131, 160, 116)
		local icon = if line == "WateringCan" then "W" elseif line == "FishingRod" then "R" elseif line == "Axe" then "A" else "B"
		items[def.ItemId] = {
			Id = def.ItemId,
			DisplayName = def.Name,
			Category = "Tool",
			Description = def.Blurb or ToolsConfig.LineBlurbs[line],
			Icon = icon,
			AccentColor = accent,
			Order = def.Tier + (if line == "WateringCan" then 0 elseif line == "FishingRod" then 10 elseif line == "ForageBasket" then 20 else 3),
			ToolKind = line :: Types.ToolKind,
		} :: Types.ItemDef
	end
end

-- Storm lantern: every player owns one and toggles it when the forest turns
-- dark. It hangs on the character while lit and reveals the way through fog.
items["tool_lantern"] = {
	Id = "tool_lantern",
	DisplayName = "Storm Lantern",
	Category = "Tool",
	Description = "A warm brass lantern. Toggle it with F or the lantern button when exploring a dark, foggy, or rainy forest.",
	Icon = "L",
	AccentColor = Color3.fromRGB(224, 170, 84),
	Order = 5,
	ToolKind = "Lantern",
}

for _, item in MaterialConfig.All do
	items[item.Id] = item
end

for _, item in ExplorationConfig.Items do
	items[item.Id] = item
end

for _, fish in FishingConfig.Fish do
	items[fish.Id] = {
		Id = fish.Id,
		DisplayName = fish.DisplayName,
		Category = "Fish",
		Description = fish.Description,
		Icon = fish.Icon,
		AccentColor = fish.AccentColor,
		Order = fish.Order,
		SellPrice = fish.SellPrice,
		Rarity = fish.Rarity,
		Biome = "Sea",
		JournalTab = "Fish",
	}
end

for _, furniture in FurnitureConfig.All do
	items[furniture.ItemId] = {
		Id = furniture.ItemId,
		DisplayName = furniture.DisplayName,
		Category = "Furniture",
		Description = furniture.Description,
		Icon = furniture.Icon,
		AccentColor = furniture.AccentColor,
		Order = furniture.Order,
		BuyPrice = furniture.Price,
		MerchantOnly = furniture.MerchantOnly,
	}
end

table.sort(crops, function(a: Types.CropDef, b: Types.CropDef): boolean
	return a.Order < b.Order
end)

local CATEGORY_RANK: { [Types.ItemCategory]: number } = {
	Seed = 1,
	Tool = 2,
	Crop = 3,
	Forage = 4,
	Fish = 5,
	Material = 6,
	RareFind = 7,
	Furniture = 8,
}

local function sortItems(list: { Types.ItemDef })
	table.sort(list, function(a: Types.ItemDef, b: Types.ItemDef): boolean
		local rankA = CATEGORY_RANK[a.Category]
		local rankB = CATEGORY_RANK[b.Category]
		if rankA ~= rankB then
			return rankA < rankB
		end
		if a.Order ~= b.Order then
			return a.Order < b.Order
		end
		return a.DisplayName < b.DisplayName
	end)
end

local ItemsConfig: ItemsModule = {
	Items = items,

	get = function(itemId: string): Types.ItemDef?
		return items[itemId]
	end,

	getByCategory = function(category: Types.ItemCategory): { Types.ItemDef }
		local result: { Types.ItemDef } = {}
		for _, item in items do
			if item.Category == category then
				table.insert(result, item)
			end
		end
		sortItems(result)
		return result
	end,

	getSorted = function(): { Types.ItemDef }
		local result: { Types.ItemDef } = {}
		for _, item in items do
			table.insert(result, item)
		end
		sortItems(result)
		return result
	end,

	getJournalItems = function(tab: Types.JournalTab): { Types.ItemDef }
		local result: { Types.ItemDef } = {}
		for _, item in items do
			if item.JournalTab == tab then
				table.insert(result, item)
			end
		end
		table.sort(result, function(a: Types.ItemDef, b: Types.ItemDef): boolean
			local rankA = ExplorationConfig.getRarityOrder(a.Rarity)
			local rankB = ExplorationConfig.getRarityOrder(b.Rarity)
			if rankA ~= rankB then
				return rankA < rankB
			end
			if a.Order ~= b.Order then
				return a.Order < b.Order
			end
			return a.DisplayName < b.DisplayName
		end)
		return result
	end,

	getAllJournalItems = function(): { Types.ItemDef }
		local result: { Types.ItemDef } = {}
		for _, item in items do
			if item.JournalTab then
				table.insert(result, item)
			end
		end
		return result
	end,

	getCrops = function(): { Types.CropDef }
		local copy: { Types.CropDef } = table.clone(crops)
		return copy
	end,

	getCropBySeed = function(seedId: string): Types.CropDef?
		for _, crop in crops do
			if crop.SeedId == seedId then
				return crop
			end
		end
		return nil
	end,
}

return ItemsConfig
