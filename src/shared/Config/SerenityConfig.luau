--!strict
-- Phase 5 serenity tuning. Resting at your own shelter slowly fills a serenity
-- charge. Comfortable, well-furnished shelters fill it faster and unlock three
-- comfort-scaled buff tiers. The server owns the charge; the client only draws
-- the meter and hints.

local Types = require(script.Parent.Parent.Types)

local tiers: { Types.SerenityTierDef } = {
	{
		Tier = 1,
		Name = "Calm",
		MinCharge = 25,
		MinComfort = 0,
		GrowthMultiplier = 1.05,
		LuckMultiplier = 1.04,
		ForageMultiplier = 1.04,
		DoubleDropBonus = 0,
		Blurb = "A quiet breath. Crops grow a little faster.",
	},
	{
		Tier = 2,
		Name = "Cozy",
		MinCharge = 55,
		MinComfort = 40,
		GrowthMultiplier = 1.1,
		LuckMultiplier = 1.1,
		ForageMultiplier = 1.1,
		DoubleDropBonus = 0.02,
		Blurb = "Warm and unhurried. Better luck while fishing and foraging.",
	},
	{
		Tier = 3,
		Name = "Serene",
		MinCharge = 85,
		MinComfort = 80,
		GrowthMultiplier = 1.18,
		LuckMultiplier = 1.2,
		ForageMultiplier = 1.2,
		DoubleDropBonus = 0.05,
		Blurb = "The cove feels perfectly still. Everything you tend flourishes.",
	},
}

local SerenityConfig = {}

SerenityConfig.RestRadius = 30
SerenityConfig.StillSeconds = 6
SerenityConfig.MaxCharge = 100
SerenityConfig.BaseChargePerSecond = 4.5
SerenityConfig.ComfortChargePerSecond = 0.07
SerenityConfig.DecayPerSecond = 2.2
SerenityConfig.DecayGraceSeconds = 8
SerenityConfig.MaxComfortForCharge = 220
SerenityConfig.Tiers = tiers
SerenityConfig.MaxTier = #tiers

function SerenityConfig.getTier(charge: number, comfort: number): Types.SerenityTierDef?
	local best: Types.SerenityTierDef? = nil
	for _, tier in tiers do
		if charge >= tier.MinCharge and comfort >= tier.MinComfort then
			best = tier
		end
	end
	return best
end

function SerenityConfig.comfortTier(comfort: number): number
	local tier = 0
	for _, def in tiers do
		if comfort >= def.MinComfort then
			tier = def.Tier
		end
	end
	return tier
end

function SerenityConfig.chargeForTier(tier: number): number
	local def = tiers[math.clamp(tier, 1, #tiers)]
	return if def then def.MinCharge else 0
end

function SerenityConfig.hintFor(tier: number, resting: boolean): string
	if resting then
		if tier <= 0 then
			return "Resting... let the cove settle around you."
		end
		local def = tiers[math.clamp(tier, 1, #tiers)]
		return if def then `Resting - {def.Name} - growth +{math.round((def.GrowthMultiplier - 1) * 100)}%` else "Resting..."
	end
	if tier <= 0 then
		return "Rest at your shelter to recharge serenity."
	end
	local def = tiers[math.clamp(tier, 1, #tiers)]
	if def then
		return `{def.Name} - growth +{math.round((def.GrowthMultiplier - 1) * 100)}% - luck +{math.round((def.LuckMultiplier - 1) * 100)}%`
	end
	return "Rest at your shelter to recharge serenity."
end

return SerenityConfig
