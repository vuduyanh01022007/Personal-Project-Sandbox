--!strict
-- Cozy furniture catalog. Phase 5's serenity system can read ComfortScore
-- without changing the placement or persistence schema.

local Types = require(script.Parent.Parent.Types)

type FurnitureModule = {
	All: { Types.FurnitureDef },
	get: (itemId: string) -> Types.FurnitureDef?,
	getAll: () -> { Types.FurnitureDef },
}

local furniture: { [string]: Types.FurnitureDef } = {
	furn_campfire = {
		ItemId = "furn_campfire",
		DisplayName = "Cozy Campfire",
		Description = "Crackling logs and warm stones for long evenings by the cove.",
		Price = 60,
		Footprint = Vector2.new(2, 2),
		ComfortScore = 15,
		Interaction = "ToggleLight",
		DefaultIsLit = true,
		Icon = "F",
		AccentColor = Color3.fromRGB(214, 128, 74),
		Order = 1,
	},
	furn_lantern = {
		ItemId = "furn_lantern",
		DisplayName = "Warm Paper Lantern",
		Description = "A soft amber lantern on a cedar post.",
		Price = 35,
		Footprint = Vector2.new(1, 1),
		ComfortScore = 8,
		Interaction = "ToggleLight",
		DefaultIsLit = true,
		Icon = "L",
		AccentColor = Color3.fromRGB(224, 175, 92),
		Order = 2,
	},
	furn_chair = {
		ItemId = "furn_chair",
		DisplayName = "Cedar Lounge Chair",
		Description = "A low wooden chair with a sage cushion. Sit and stay a while.",
		Price = 45,
		Footprint = Vector2.new(1, 1),
		ComfortScore = 10,
		Interaction = "Sit",
		DefaultIsLit = nil,
		Icon = "C",
		AccentColor = Color3.fromRGB(140, 118, 86),
		Order = 3,
	},
	furn_tea_table = {
		ItemId = "furn_tea_table",
		DisplayName = "Low Tea Table",
		Description = "A wide pine table with a teapot ready for two cups.",
		Price = 55,
		Footprint = Vector2.new(2, 1),
		ComfortScore = 10,
		Interaction = "None",
		DefaultIsLit = nil,
		Icon = "T",
		AccentColor = Color3.fromRGB(159, 120, 80),
		Order = 4,
	},
	furn_rug = {
		ItemId = "furn_rug",
		DisplayName = "Woven Floor Rug",
		Description = "A soft woven rug in warm sand and sage.",
		Price = 40,
		Footprint = Vector2.new(2, 2),
		ComfortScore = 12,
		Interaction = "None",
		DefaultIsLit = nil,
		Icon = "R",
		AccentColor = Color3.fromRGB(176, 143, 100),
		Order = 5,
	},
	furn_herb_rack = {
		ItemId = "furn_herb_rack",
		DisplayName = "Herb Drying Rack",
		Description = "A wooden A-frame with bundles of mountain mint drying in the air.",
		Price = 75,
		Footprint = Vector2.new(2, 1),
		ComfortScore = 14,
		Interaction = "None",
		DefaultIsLit = nil,
		Icon = "H",
		AccentColor = Color3.fromRGB(116, 146, 98),
		Order = 6,
	},
	furn_wind_chime = {
		ItemId = "furn_wind_chime",
		DisplayName = "Bamboo Wind Chime",
		Description = "Hollow bamboo tubes that knock softly when the sea breeze passes.",
		Price = 140,
		Footprint = Vector2.new(1, 1),
		ComfortScore = 18,
		Interaction = "None",
		DefaultIsLit = nil,
		Icon = "W",
		AccentColor = Color3.fromRGB(164, 181, 146),
		Order = 7,
		MerchantOnly = true,
	},
	furn_koi_pond = {
		ItemId = "furn_koi_pond",
		DisplayName = "Miniature Koi Pond",
		Description = "A shallow stone basin with two lazy koi circling under lily pads.",
		Price = 260,
		Footprint = Vector2.new(2, 2),
		ComfortScore = 28,
		Interaction = "None",
		DefaultIsLit = nil,
		Icon = "K",
		AccentColor = Color3.fromRGB(108, 158, 160),
		Order = 8,
		MerchantOnly = true,
	},
}

local furnitureList: { Types.FurnitureDef } = {}
for _, def in furniture do
	table.insert(furnitureList, def)
end
table.sort(furnitureList, function(a: Types.FurnitureDef, b: Types.FurnitureDef): boolean
	return a.Order < b.Order
end)

local FurnitureConfig: FurnitureModule = {
	All = furnitureList,

	get = function(itemId: string): Types.FurnitureDef?
		return furniture[itemId]
	end,

	getAll = function(): { Types.FurnitureDef }
		local copy: { Types.FurnitureDef } = table.clone(furnitureList)
		return copy
	end,
}

return FurnitureConfig
