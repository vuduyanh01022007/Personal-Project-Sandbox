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
		CraftCost = { mat_wood = 4, mat_stone = 3 },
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
		CraftCost = { mat_wood = 3, mat_resin = 1, mat_fiber = 2 },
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
		CraftCost = { mat_wood = 4, mat_fiber = 2 },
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
		CraftCost = { mat_wood = 5, mat_resin = 1 },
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
		CraftCost = { mat_wood = 1, mat_fiber = 5 },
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
		CraftCost = { mat_wood = 4, mat_fiber = 3, mat_hardwood = 1 },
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
		CraftCost = { mat_hardwood = 2, mat_fiber = 2, mat_resin = 1 },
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
		CraftCost = { mat_stone = 5, mat_hardwood = 3 },
		Footprint = Vector2.new(2, 2),
		ComfortScore = 28,
		Interaction = "None",
		DefaultIsLit = nil,
		Icon = "K",
		AccentColor = Color3.fromRGB(108, 158, 160),
		Order = 8,
		MerchantOnly = true,
	},
	furn_bed = {
		ItemId = "furn_bed",
		DisplayName = "Pine Bed",
		Description = "A sturdy pine bed with a quilted blanket, made for deep homestead naps.",
		Price = 45,
		CraftCost = { mat_wood = 8, mat_hardwood = 2, mat_fiber = 6 },
		Footprint = Vector2.new(2, 3),
		ComfortScore = 22,
		Interaction = "None",
		DefaultIsLit = nil,
		Icon = "B",
		AccentColor = Color3.fromRGB(150, 118, 86),
		Order = 9,
	},
	furn_cupboard = {
		ItemId = "furn_cupboard",
		DisplayName = "Pantry Cupboard",
		Description = "A tall pantry cupboard with twin doors, ready for jars, linens, and seed tins.",
		Price = 30,
		CraftCost = { mat_wood = 6, mat_hardwood = 3, mat_resin = 1 },
		Footprint = Vector2.new(2, 1),
		ComfortScore = 16,
		Interaction = "None",
		DefaultIsLit = nil,
		Icon = "U",
		AccentColor = Color3.fromRGB(146, 110, 76),
		Order = 10,
	},
	furn_painting = {
		ItemId = "furn_painting",
		DisplayName = "Framed Cove Painting",
		Description = "A framed painting of the cove at first light, easel-mounted for the parlour wall.",
		Price = 20,
		CraftCost = { mat_wood = 3, mat_fiber = 2, mat_resin = 1 },
		Footprint = Vector2.new(1, 1),
		ComfortScore = 10,
		Interaction = "None",
		DefaultIsLit = nil,
		Icon = "P",
		AccentColor = Color3.fromRGB(180, 140, 90),
		Order = 11,
	},
	furn_dining_table = {
		ItemId = "furn_dining_table",
		DisplayName = "Pine Dining Table",
		Description = "A generous pine dining table with plates set for a slow homestead supper.",
		Price = 40,
		CraftCost = { mat_wood = 7, mat_hardwood = 2, mat_resin = 1 },
		Footprint = Vector2.new(3, 2),
		ComfortScore = 18,
		Interaction = "None",
		DefaultIsLit = nil,
		Icon = "T",
		AccentColor = Color3.fromRGB(150, 118, 86),
		Order = 12,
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
