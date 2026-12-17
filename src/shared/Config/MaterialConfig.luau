--!strict
-- Crafting materials gathered from the forest, wild supply caches, and the
-- Heartwood Grove. Materials are never sold directly; they are spent when
-- crafting homestead furniture at the carpentry bench.

local Types = require(script.Parent.Parent.Types)

type MaterialModule = {
	All: { Types.ItemDef },
	get: (itemId: string) -> Types.ItemDef?,
	isMaterial: (itemId: string) -> boolean,
}

local items: { Types.ItemDef } = {
	{
		Id = "mat_wood",
		DisplayName = "Cedar Timber",
		Category = "Material",
		Description = "Fresh-cut cedar timber from the Saltpine Forest. The backbone of every homestead build.",
		Icon = "W",
		AccentColor = Color3.fromRGB(156, 119, 84),
		Order = 1,
	},
	{
		Id = "mat_hardwood",
		DisplayName = "Heartwood Plank",
		Category = "Material",
		Description = "Dense heartwood planks with a warm grain. Prized for sturdy furniture and fine joinery.",
		Icon = "P",
		AccentColor = Color3.fromRGB(132, 92, 58),
		Order = 2,
	},
	{
		Id = "mat_fiber",
		DisplayName = "Forest Fiber",
		Category = "Material",
		Description = "Long, soft forest fibers stripped from bark and fern. Woven into cushions, rugs, and bindings.",
		Icon = "F",
		AccentColor = Color3.fromRGB(121, 150, 112),
		Order = 3,
	},
	{
		Id = "mat_resin",
		DisplayName = "Pine Resin",
		Category = "Material",
		Description = "Golden pine resin tapped from old trunks. A sticky, amber finish for timber and lanterns.",
		Icon = "R",
		AccentColor = Color3.fromRGB(224, 175, 92),
		Order = 4,
	},
	{
		Id = "mat_stone",
		DisplayName = "River Stone",
		Category = "Material",
		Description = "Smooth river stones gathered along trails and caches. Solid foundations and hearth work.",
		Icon = "S",
		AccentColor = Color3.fromRGB(136, 136, 126),
		Order = 5,
	},
	{
		Id = "mat_ironwood",
		DisplayName = "Ironwood Core",
		Category = "Material",
		Description = "Dense heartwood cut from the largest forest trees. The key material for reforging your axe.",
		Icon = "I",
		AccentColor = Color3.fromRGB(92, 74, 64),
		Order = 6,
	},
}

local byId: { [string]: Types.ItemDef } = {}
for _, item in items do
	byId[item.Id] = item
end

local MaterialConfig: MaterialModule = {
	All = items,

	get = function(itemId: string): Types.ItemDef?
		return byId[itemId]
	end,

	isMaterial = function(itemId: string): boolean
		return byId[itemId] ~= nil
	end,
}

return MaterialConfig
