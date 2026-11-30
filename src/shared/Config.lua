--!nolint
-- Shared game data: styles, rarities, abilities, balance and codes.

local Config = {}

Config.GameName = "VOLLEYBALL LEGENDS"
Config.DataStoreName = "VolleyballLegends_v1"

-- Court geometry (studs). Court runs along Z, net at Z=0.
Config.CourtLength = 60
Config.CourtWidth = 30
Config.NetHeight = 7.5
Config.BallRadius = 1.0
Config.Gravity = 196.2

Config.TargetScore = 15
Config.WinBy = 2
Config.MatchDuration = 180 -- seconds; match ends when timer hits 0 too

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
	Evo = Color3.fromRGB(120, 240, 255),
}

Config.RarityOrder = { "Common", "Rare", "Epic", "Legendary", "Godly", "Secret", "Ultra", "Evo" }

-- Universal abilities (equipped separately from styles).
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

-- Styles (characters). 8 stats, 0-100.
Config.Styles = {
	{ id = "hinto", name = "Hinto", rarity = "Common", role = "All-Rounder",
		block = 50, bump = 50, dive = 50, jump = 50, serve = 50, set = 50, speed = 50, spike = 50,
		special = nil, ability = "Super Sprint", color = Color3.fromRGB(120, 200, 255) },
	{ id = "encho", name = "ENCHO", rarity = "Rare", role = "All-Rounder",
		block = 65, bump = 68, dive = 66, jump = 72, serve = 72, set = 70, speed = 70, spike = 74,
		special = "Stretch", color = Color3.fromRGB(96, 224, 132) },
	{ id = "kijo", name = "Kijo", rarity = "Rare", role = "Spiker",
		block = 55, bump = 60, dive = 62, jump = 78, serve = 80, set = 60, speed = 78, spike = 84,
		special = nil, ability = "Rolling Thunder", color = Color3.fromRGB(255, 210, 90) },
	{ id = "ibara", name = "Ibara", rarity = "Rare", role = "Blocker",
		block = 94, bump = 60, dive = 55, jump = 66, serve = 62, set = 62, speed = 60, spike = 66,
		special = "Vine Wall", color = Color3.fromRGB(52, 150, 92) },
	{ id = "jinko", name = "Jinko", rarity = "Rare", role = "Spiker",
		block = 58, bump = 62, dive = 64, jump = 86, serve = 86, set = 64, speed = 82, spike = 88,
		special = "Curve Break", color = Color3.fromRGB(255, 190, 80) },
	{ id = "akari", name = "Akari", rarity = "Legendary", role = "Spiker",
		block = 60, bump = 70, dive = 72, jump = 90, serve = 90, set = 70, speed = 88, spike = 95,
		special = "Blink Dash", color = Color3.fromRGB(86, 162, 255) },
	{ id = "mamori", name = "Mamori", rarity = "Legendary", role = "Blocker",
		block = 98, bump = 60, dive = 58, jump = 72, serve = 70, set = 60, speed = 70, spike = 70,
		special = "Parry", color = Color3.fromRGB(255, 132, 186) },
	{ id = "yogan", name = "Yogan", rarity = "Legendary", role = "Spiker",
		block = 62, bump = 60, dive = 62, jump = 90, serve = 92, set = 60, speed = 78, spike = 98,
		special = "Rage", color = Color3.fromRGB(255, 84, 84) },
	{ id = "mikage", name = "Mikage", rarity = "Godly", role = "Setter",
		block = 66, bump = 82, dive = 80, jump = 80, serve = 80, set = 98, speed = 86, spike = 68,
		special = "Ghost Arms", color = Color3.fromRGB(200, 170, 255) },
	{ id = "akuto", name = "Akuto", rarity = "Secret", role = "Spiker",
		block = 64, bump = 84, dive = 82, jump = 96, serve = 97, set = 78, speed = 90, spike = 96,
		special = "Float Serve", color = Color3.fromRGB(240, 240, 255) },
	{ id = "kazana", name = "Kazana", rarity = "Secret", role = "Spiker",
		block = 50, bump = 92, dive = 78, jump = 100, serve = 88, set = 60, speed = 82, spike = 100,
		special = "Super Jump", color = Color3.fromRGB(255, 170, 80) },
	{ id = "taichou", name = "Taichou", rarity = "Secret", role = "Spiker",
		block = 60, bump = 74, dive = 72, jump = 94, serve = 92, set = 68, speed = 88, spike = 98,
		special = "Super Spike", color = Color3.fromRGB(255, 120, 120) },
	{ id = "sanju", name = "Sanju", rarity = "Secret", role = "All-Rounder",
		block = 82, bump = 86, dive = 84, jump = 88, serve = 86, set = 88, speed = 86, spike = 88,
		special = "Mode Shift", color = Color3.fromRGB(160, 220, 255) },
	{ id = "tshinto", name = "Timeskip Hinto", rarity = "Secret", role = "All-Rounder",
		block = 88, bump = 90, dive = 88, jump = 90, serve = 90, set = 92, speed = 90, spike = 92,
		special = "Timeskip", color = Color3.fromRGB(180, 255, 220) },
	{ id = "twins", name = "The Miya Twins", rarity = "Ultra", role = "All-Rounder",
		block = 88, bump = 88, dive = 88, jump = 90, serve = 90, set = 90, speed = 90, spike = 90,
		special = "Mode Switch", color = Color3.fromRGB(255, 215, 0) },
	{ id = "koruto", name = "Koruto", rarity = "Secret", role = "Spiker",
		block = 66, bump = 82, dive = 80, jump = 96, serve = 98, set = 76, speed = 90, spike = 98,
		special = "Rift Spike", color = Color3.fromRGB(200, 140, 255) },
}

-- Spin odds (matching the real game's numbers).
Config.Spin = {
	standardCost = 100,
	luckyCost = 40,
	standardPity = 50,
	secretPity = 100,
	standard = {
		{ rarity = "Common", weight = 62.49 },
		{ rarity = "Rare", weight = 35 },
		{ rarity = "Legendary", weight = 2 },
		{ rarity = "Godly", weight = 0.49 },
		{ rarity = "Secret", weight = 0.02 },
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
		Evo = 5000,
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
	UPDATE_965 = 500,
	RIKU_REWORK = 500,
	NEW_CHAT_BUBBLES = 300,
	LEGEND = 500,
	VOLLEYBALL = 250,
	SPIKE = 1000,
	AKARI = 500,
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
