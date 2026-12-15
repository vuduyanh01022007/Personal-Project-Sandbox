--!strict
-- Phase 6 onboarding steps. Five gentle first-week goals in a fixed order;
-- the server marks a step complete when the player does the thing, and the
-- client offers the coin reward as an explicit claim (OnboardingClaim), so a
-- reward is never handed out silently or twice.

export type Step = {
	Id: string,
	Title: string,
	Description: string,
	Reward: number,
	Order: number,
}

local STEPS: { Step } = {
	{
		Id = "first_sprouts",
		Title = "First Sprouts",
		Description = "Plant and water a crop",
		Reward = 25,
		Order = 1,
	},
	{
		Id = "market_visit",
		Title = "Market Visit",
		Description = "Sell a harvest at Market Plaza",
		Reward = 30,
		Order = 2,
	},
	{
		Id = "make_it_home",
		Title = "Make It Home",
		Description = "Place any furniture item on your Homestead",
		Reward = 40,
		Order = 3,
	},
	{
		Id = "explore_the_cove",
		Title = "Explore the Cove",
		Description = "Forage a mountain/coast find or catch a fish",
		Reward = 40,
		Order = 4,
	},
	{
		Id = "find_serenity",
		Title = "Find Serenity",
		Description = "Rest at your Homestead to activate a Serenity buff",
		Reward = 65,
		Order = 5,
	},
}

local byId: { [string]: Step } = {}
local total = 0
for _, step in STEPS do
	byId[step.Id] = step
	total += step.Reward
end

local OnboardingConfig = {}

OnboardingConfig.Steps = STEPS
OnboardingConfig.ById = byId
OnboardingConfig.TotalReward = total
OnboardingConfig.totalReward = total

function OnboardingConfig.get(stepId: string): Step?
	if typeof(stepId) ~= "string" then
		return nil
	end
	return byId[stepId]
end

function OnboardingConfig.getTotalReward(): number
	return total
end

return OnboardingConfig
