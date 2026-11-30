--!nolint
-- Shared game data: styles, rarities, abilities, balance and codes.

local Config = {}

Config.GameName = "VOLLEYBALL LEGENDS"
Config.Tagline = "2v2 volleyball. Spikes. Sets. Aces."
Config.DataStoreName = "VolleyballLegends_v1"

-- Court geometry (studs). Court runs along Z, net at Z=0.
Config.CourtLength = 60
Config.CourtWidth = 30
Config.NetHeight = 7.5
Config.BallRadius = 1.0
Config.Gravity = 196.2

Config.TargetScore = 15
Config.WinBy = 2

Config.HitReach = 12
Config.BlockReachX = 5
Config.BlockReachZ = 4

Config.Rarities = {
	Common = Color3.fromRGB(178, 190, 205),
	Rare = Color3.fromRGB(96, 224, 132),
	Epic = Color3.fromRGB(188, 120, 255),
	Legendary = Color3.fromRGB(255, 192, 64),
	Godly = Color3.fromRGB(255, 84, 84),
	Secret = Color3.fromRGB(255, 255, 255),
	Ultra = Color3.fromRGB(255, 215, 0),
}

Config.RarityOrder = { "Common", "Rare", "Epic", "Legendary", "Godly", "Secret", "Ultra" }

-- Universal abilities (equipped by styles without a signature special).
Config.Abilities = {
	"Super Sprint",
	"Rolling Thunder",
	"Boom Jump",
	"Moonball",
	"Zero Gravity Set",
	"Steel Block",
	"Magnetic Pull",
	"Shield Breaker",
	"Divine Strength",
	"Extra Touch",
}

-- Styles (characters). stats are 0-100.
Config.Styles = {
	{ id = "hinto", name = "Hinto", rarity = "Common", role = "All-Rounder",
		spike = 65, set = 65, block = 60, speed = 65, jump = 65, serve = 65,
		special = nil, ability = "Super Sprint", color = Color3.fromRGB(120, 200, 255) },
	{ id = "encho", name = "ENCHO", rarity = "Rare", role = "All-Rounder",
		spike = 75, set = 72, block = 68, speed = 72, jump = 74, serve = 74,
		special = "Stretch", ability = nil, color = Color3.fromRGB(96, 224, 132) },
	{ id = "ibara", name = "Ibara", rarity = "Rare", role = "Blocker",
		spike = 66, set = 64, block = 94, speed = 62, jump = 66, serve = 66,
		special = "Vine Wall", ability = nil, color = Color3.fromRGB(52, 150, 92) },
	{ id = "jinko", name = "Jinko", rarity = "Rare", role = "Spiker",
		spike = 88, set = 66, block = 60, speed = 82, jump = 86, serve = 86,
		special = "Curve Break", ability = nil, color = Color3.fromRGB(255, 210, 90) },
	{ id = "roketto", name = "Roketto", rarity = "Epic", role = "Spiker",
		spike = 90, set = 68, block = 62, speed = 92, jump = 95, serve = 88,
		special = "Jetpack", ability = nil, color = Color3.fromRGB(90, 220, 240) },
	{ id = "akari", name = "Akari", rarity = "Legendary", role = "Spiker",
		spike = 95, set = 70, block = 60, speed = 88, jump = 90, serve = 90,
		special = "Blink Dash", ability = nil, color = Color3.fromRGB(86, 162, 255) },
	{ id = "mamori", name = "Mamori", rarity = "Legendary", role = "Blocker",
		spike = 70, set = 60, block = 98, speed = 70, jump = 72, serve = 70,
		special = "Parry", ability = nil, color = Color3.fromRGB(255, 132, 186) },
	{ id = "yogan", name = "Yogan", rarity = "Legendary", role = "Spiker",
		spike = 98, set = 60, block = 62, speed = 78, jump = 90, serve = 92,
		special = "Rage", ability = nil, color = Color3.fromRGB(255, 84, 84) },
	{ id = "kyamo", name = "Timeskip Kyamo", rarity = "Godly", role = "Setter",
		spike = 65, set = 100, block = 65, speed = 80, jump = 78, serve = 78,
		special = "Super Set", ability = nil, color = Color3.fromRGB(180, 120, 255) },
	{ id = "okazu", name = "Timeskip Okazu", rarity = "Godly", role = "Spiker",
		spike = 92, set = 82, block = 66, speed = 86, jump = 92, serve = 96,
		special = "Rainbow Serve", ability = nil, color = Color3.fromRGB(255, 150, 60) },
	{ id = "mikage", name = "Mikage", rarity = "Godly", role = "Setter",
		spike = 68, set = 98, block = 66, speed = 86, jump = 80, serve = 80,
		special = "Ghost Arms", ability = nil, color = Color3.fromRGB(200, 170, 255) },
	{ id = "hakka", name = "Hakka", rarity = "Secret", role = "Setter",
		spike = 70, set = 96, block = 64, speed = 84, jump = 80, serve = 80,
		special = "Clone Toss", ability = nil, color = Color3.fromRGB(90, 230, 210) },
	{ id = "riku", name = "Riku", rarity = "Secret", role = "Blocker",
		spike = 74, set = 66, block = 97, speed = 70, jump = 74, serve = 74,
		special = "REBOUND", ability = nil, color = Color3.fromRGB(150, 170, 220) },
	{ id = "twins", name = "The Twins", rarity = "Ultra", role = "All-Rounder",
		spike = 88, set = 88, block = 84, speed = 88, jump = 88, serve = 88,
		special = "Mode Switch", ability = nil, color = Color3.fromRGB(255, 215, 0) },
}

Config.Spin = {
	standardCost = 100,
	luckyCost = 40,
	standardPity = 40,
	luckyPity = 60,
	standard = {
		{ rarity = "Common", weight = 58 },
		{ rarity = "Rare", weight = 30 },
		{ rarity = "Epic", weight = 8 },
		{ rarity = "Legendary", weight = 3 },
		{ rarity = "Godly", weight = 0.8 },
		{ rarity = "Secret", weight = 0.18 },
		{ rarity = "Ultra", weight = 0.02 },
	},
	lucky = {
		{ rarity = "Rare", weight = 40 },
		{ rarity = "Epic", weight = 25 },
		{ rarity = "Legendary", weight = 20 },
		{ rarity = "Godly", weight = 12 },
		{ rarity = "Secret", weight = 2.5 },
		{ rarity = "Ultra", weight = 0.5 },
	},
	xpByRarity = {
		Common = 10,
		Rare = 25,
		Epic = 60,
		Legendary = 150,
		Godly = 400,
		Secret = 1000,
		Ultra = 2500,
	},
}

Config.Level = {
	xpForLevel = function(level)
		return math.floor(100 * (level ^ 1.5) + 50)
	end,
}

Config.Ranks = {
	{ name = "Bronze", minRp = 0 },
	{ name = "Silver", minRp = 400 },
	{ name = "Gold", minRp = 1000 },
	{ name = "Diamond", minRp = 2200 },
	{ name = "Legend", minRp = 4000 },
}

Config.MatchReward = {
	winYen = 150,
	loseYen = 50,
	xpPerPoint = 8,
	rpWin = 28,
	rpLoss = 14,
}

Config.Codes = {
	LEGEND = 500,
	VOLLEYBALL = 250,
	SPIKE = 1000,
	AKARI = 500,
	RAINBOW = 750,
	SETTER = 400,
	ACE = 1500,
}

function Config.rarityColor(rarity)
	return Config.Rarities[rarity] or Config.Rarities.Common
end

function Config.getStyle(id)
	for _, style in ipairs(Config.Styles) do
		if style.id == id then
			return style
		end
	end
	return Config.Styles[1]
end

function Config.getRank(rp)
	local rank = Config.Ranks[1]
	for _, r in ipairs(Config.Ranks) do
		if rp >= r.minRp then
			rank = r
		end
	end
	return rank
end

function Config.stylesOfRarity(rarity)
	local list = {}
	for _, style in ipairs(Config.Styles) do
		if style.rarity == rarity then
			table.insert(list, style)
		end
	end
	return list
end

return Config
