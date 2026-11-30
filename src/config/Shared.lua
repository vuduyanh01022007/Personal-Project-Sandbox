--!nolint
-- Shared game constants: rarities, court, match rules, ranks, codes and hitbox
-- tuning. Require from both the server and the client.

local Shared = {}

Shared.GameName = "VOLLEYBALL LEGENDS"
Shared.DataStoreName = "VolleyballLegends_v2"

-- Court geometry (studs). Court runs along Z, net at Z=0.
Shared.CourtLength = 60
Shared.CourtWidth = 30
Shared.NetHeight = 7.5
Shared.BallRadius = 1.0
Shared.Gravity = 196.2

-- Match rules.
Shared.TargetScore = 25
Shared.WinBy = 2
Shared.MatchDuration = 300 -- optional time cap (seconds); 0 = disabled
Shared.MaxPlayersPerTeam = 6
Shared.AutoBalanceThreshold = 2 -- force to lesser side when teams differ by this

-- Hitbox / contact tuning.
Shared.HitReach = 12
Shared.BlockReachX = 5
Shared.BlockReachZ = 4

-- Height of the court playing surface. Ball floor = CourtTop + BallRadius.
Shared.CourtTop = 0.17

Shared.Rarities = {
	Common = Color3.fromRGB(178, 190, 205),
	Rare = Color3.fromRGB(96, 224, 132),
	Legendary = Color3.fromRGB(255, 192, 64),
	Godly = Color3.fromRGB(255, 84, 84),
	Secret = Color3.fromRGB(255, 255, 255),
	Ultra = Color3.fromRGB(255, 215, 0),
	Evo = Color3.fromRGB(120, 240, 255),
}

Shared.RarityOrder = { "Common", "Rare", "Legendary", "Godly", "Secret", "Ultra", "Evo" }

Shared.Roles = { "Spiker", "Setter", "Blocker", "Libero", "Server", "All-Rounder" }

Shared.Ranks = {
	{ name = "Bronze", minRp = 0 },
	{ name = "Silver", minRp = 400 },
	{ name = "Gold", minRp = 1000 },
	{ name = "Diamond", minRp = 2200 },
	{ name = "Legend", minRp = 4000 },
}

Shared.Level = {
	xpForLevel = function(level)
		return math.floor(100 * (level ^ 1.5) + 50)
	end,
}

Shared.MatchReward = {
	winYen = 200,
	loseYen = 75,
	mvpYen = 100,
	xpPerPoint = 6,
	rpWin = 28,
	rpLoss = 14,
}

Shared.Codes = {
	UPDATE_965 = 500,
	RIKU_REWORK = 500,
	NEW_CHAT_BUBBLES = 300,
	LEGEND = 500,
	VOLLEYBALL = 250,
	SPIKE = 1000,
	AKARI = 500,
	ACE = 1500,
}

Shared.Level15Gate = 15 -- unlocks Ranked, codes and Secret/Ultra/Evo pools

function Shared.rarityColor(rarity)
	return Shared.Rarities[rarity] or Shared.Rarities.Common
end

function Shared.getRank(rp)
	local rank = Shared.Ranks[1]
	for _, r in ipairs(Shared.Ranks) do
		if rp >= r.minRp then
			rank = r
		end
	end
	return rank
end

return Shared
