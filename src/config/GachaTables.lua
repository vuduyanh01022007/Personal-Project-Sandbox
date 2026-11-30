--!nolint
-- Gacha economy tables: spin costs, odds and pity counters.

local GachaTables = {}

GachaTables.Costs = {
	styleNormal = 100, -- yen
	abilityNormal = 250, -- yen
	lucky = 40, -- gems
}

GachaTables.Pity = {
	normal = 50, -- every 50 normal spins -> Legendary (~95%) / Godly (~5%)
	secret = 200, -- every 200 lucky spins -> Secret
	ultra = 400, -- every 400 lucky spins -> Ultra/Evo
}

-- Normal style spin pool (weighted).
GachaTables.StyleNormalOdds = {
	{ rarity = "Common", weight = 62.49 },
	{ rarity = "Rare", weight = 30 },
	{ rarity = "Legendary", weight = 5 },
	{ rarity = "Godly", weight = 2 },
	{ rarity = "Secret", weight = 0.5 },
	{ rarity = "Ultra", weight = 0.01 },
}

-- Lucky spin pool (removes Common, higher rates).
GachaTables.StyleLuckyOdds = {
	{ rarity = "Rare", weight = 40 },
	{ rarity = "Legendary", weight = 30 },
	{ rarity = "Godly", weight = 20 },
	{ rarity = "Secret", weight = 8 },
	{ rarity = "Ultra", weight = 1.5 },
	{ rarity = "Evo", weight = 0.5 },
}

-- Ability spin pool.
GachaTables.AbilityOdds = {
	{ rarity = "Common", weight = 60 },
	{ rarity = "Rare", weight = 25 },
	{ rarity = "Legendary", weight = 10 },
	{ rarity = "Godly", weight = 4 },
	{ rarity = "Secret", weight = 1 },
}

GachaTables.XpByRarity = {
	Common = 10,
	Rare = 25,
	Legendary = 150,
	Godly = 400,
	Secret = 1000,
	Ultra = 2500,
	Evo = 5000,
}

return GachaTables
