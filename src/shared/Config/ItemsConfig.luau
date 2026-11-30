--!strict
-- Master item registry. Seeds and crops are generated from CropsConfig so the
-- two sources cannot drift. Phase 2+ items (furniture) and Phase 3+ finds can
-- be appended here without touching inventory or UI code.

local Types = require(script.Parent.Parent.Types)
local CropsConfig = require(script.Parent.CropsConfig)
local FurnitureConfig = require(script.Parent.FurnitureConfig)

type ItemsModule = {
	Items: { [string]: Types.ItemDef },
	get: (itemId: string) -> Types.ItemDef?,
	getByCategory: (category: Types.ItemCategory) -> { Types.ItemDef },
	getSorted: () -> { Types.ItemDef },
	getCrops: () -> { Types.CropDef },
	getCropBySeed: (seedId: string) -> Types.CropDef?,
}

local items: { [string]: Types.ItemDef } = {}
local crops: { Types.CropDef } = {}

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
	}
end

items.tool_watering_can = {
	Id = "tool_watering_can",
	DisplayName = "Copper Watering Can",
	Category = "Tool",
	Description = "Water a growing crop to speed up the rest of its growth.",
	Icon = "W",
	AccentColor = Color3.fromRGB(104, 156, 168),
	Order = 1,
	SeedId = nil,
	ToolKind = "WateringCan",
}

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
	}
end

table.sort(crops, function(a: Types.CropDef, b: Types.CropDef): boolean
	return a.Order < b.Order
end)

local CATEGORY_RANK: { [Types.ItemCategory]: number } = {
	Seed = 1,
	Tool = 2,
	Crop = 3,
	Furniture = 4,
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
