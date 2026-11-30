--!nolint
-- All 14 abilities. `effect` is the keyword the AbilityHandler maps to behaviour.

local AbilitiesConfig = {}

AbilitiesConfig.Abilities = {
	-- Common (3)
	{ id = "rollingthunder", name = "Rolling Thunder", rarity = "Common",
		desc = "High-speed super dive that covers extra distance to cleanly bump hard spikes.",
		effect = "dive", limited = false },
	{ id = "supersprint", name = "Super Sprint", rarity = "Common",
		desc = "Temporary burst of movement speed for fast court repositioning.",
		effect = "speed", limited = false },
	{ id = "teamspirit", name = "Team Spirit", rarity = "Common",
		desc = "Temporary movement-speed aura applied to the whole team.",
		effect = "teamSpeed", limited = false },

	-- Rare (2)
	{ id = "boomjump", name = "Boom Jump", rarity = "Rare",
		desc = "Massively increases the height of your next jump.",
		effect = "jump", limited = false },
	{ id = "moonball", name = "Moonball", rarity = "Rare",
		desc = "Next bump launches the ball extremely high so it drops steeply into the backcourt.",
		effect = "moonball", limited = false },

	-- Legendary (2)
	{ id = "steelblock", name = "Steel Block", rarity = "Legendary",
		desc = "Enhances block hitbox and downward reflection; counters Shield Breaker.",
		effect = "block", limited = false },
	{ id = "zerogravity", name = "Zero Gravity Set", rarity = "Legendary",
		desc = "Ground-only set that hangs in mid-air with near-zero gravity.",
		effect = "zeroGrav", limited = false },

	-- Godly (3)
	{ id = "curvespike", name = "Curve Spike", rarity = "Godly",
		desc = "Next spike or serve bends strongly using A/S/D tilt.",
		effect = "curve", limited = false },
	{ id = "divinestrength", name = "Divine Strength", rarity = "Godly",
		desc = "Massive raw spike/serve power for a short duration.",
		effect = "power", limited = false },
	{ id = "redirectionjump", name = "Redirection Jump", rarity = "Godly",
		desc = "Mid-air directional jump to spike at any angle.",
		effect = "redirect", limited = false },

	-- Secret (4: 3 permanent + 1 limited)
	{ id = "extratouch", name = "Extra Touch", rarity = "Secret",
		desc = "Grants an extra team touch without a 3-touch violation.",
		effect = "extra", limited = false },
	{ id = "magneticpull", name = "Magnetic Pull", rarity = "Secret",
		desc = "Pulls a nearby ball directly toward you for an emergency save.",
		effect = "pull", limited = false },
	{ id = "shieldbreaker", name = "Shield Breaker", rarity = "Secret",
		desc = "Next spike pierces straight through normal blocks.",
		effect = "breaker", limited = false },
	{ id = "leadfeet", name = "Lead Feet", rarity = "Secret",
		desc = "Airborne: instantly cancels momentum and drops you to the ground.",
		effect = "leadFeet", limited = true },
}

function AbilitiesConfig.getAbility(id)
	for _, ability in ipairs(AbilitiesConfig.Abilities) do
		if ability.id == id then
			return ability
		end
	end
	return AbilitiesConfig.Abilities[1]
end

function AbilitiesConfig.getAbilityByName(name)
	for _, ability in ipairs(AbilitiesConfig.Abilities) do
		if ability.name == name then
			return ability
		end
	end
	return nil
end

return AbilitiesConfig
