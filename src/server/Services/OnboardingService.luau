--!strict
-- Phase 6 onboarding. Gameplay services call markStep() when the player does
-- the thing a step asks for; the client then offers the coin reward explicitly
-- through OnboardingClaim so rewards are never granted silently, twice, or
-- without the player seeing them. State lives on the profile
-- (Data.Onboarding) and is mirrored to the client with OnboardingSync.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local OnboardingConfig = require(Config:WaitForChild("OnboardingConfig"))

local DataService = require(script.Parent.DataService)

-- EconomyService requires this module (to mark the market step on sales), so
-- requiring EconomyService back here would be a require cycle. Instead the
-- server bootstrap injects EconomyService via setEconomyService() before any
-- claim can arrive; claims fall back to a direct coin credit (same cap and
-- CoinsChanged sync as EconomyService.addCoins) if it was never injected.
type CoinAward = { addCoins: (player: Player, amount: number) -> boolean }

local economyService: CoinAward? = nil

local OnboardingService = {}

local initialised = false

function OnboardingService.setEconomyService(service: CoinAward)
	economyService = service
end

local function awardCoins(player: Player, amount: number)
	if economyService then
		economyService.addCoins(player, amount)
		return
	end
	local data = DataService.getData(player)
	if not data then
		return
	end
	local delta = math.floor(amount)
	if delta <= 0 then
		return
	end
	data.Coins = math.min(1_000_000_000_000, data.Coins + delta)
	Net.fireClient(player, Net.Events.CoinsChanged, data.Coins)
end

local function copyMap(source: { [string]: boolean }): { [string]: boolean }
	local copy: { [string]: boolean } = {}
	for key, value in source do
		copy[key] = value == true
	end
	return copy
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

function OnboardingService.getState(player: Player): Types.OnboardingState
	local data = DataService.getData(player)
	if not data then
		return { Steps = {}, Claimed = {}, Dismissed = false }
	end
	return {
		Steps = copyMap(data.Onboarding.Steps),
		Claimed = copyMap(data.Onboarding.Claimed),
		Dismissed = data.Onboarding.Dismissed == true,
	}
end

function OnboardingService.sync(player: Player)
	if not DataService.getData(player) then
		return
	end
	Net.fireClient(player, Net.Events.OnboardingSync, OnboardingService.getState(player))
end

function OnboardingService.markStep(player: Player, stepId: string)
	if typeof(stepId) ~= "string" or OnboardingConfig.get(stepId) == nil then
		return
	end
	local data = DataService.getData(player)
	if not data then
		return
	end
	if data.Onboarding.Steps[stepId] == true then
		return
	end
	data.Onboarding.Steps[stepId] = true
	OnboardingService.sync(player)
end

local function onClaim(player: Player, stepId: any)
	if typeof(stepId) ~= "string" then
		return
	end
	local step = OnboardingConfig.get(stepId)
	if not step then
		return
	end
	local data = DataService.getData(player)
	if not data then
		return
	end
	if data.Onboarding.Steps[stepId] ~= true then
		return
	end
	if data.Onboarding.Claimed[stepId] == true then
		return
	end
	data.Onboarding.Claimed[stepId] = true
	awardCoins(player, step.Reward)
	Net.fireClient(player, Net.Events.Toast, `+{step.Reward} Coins · {step.Title} complete!`, "success")
	local root = rootPosition(player)
	if root then
		local event: Types.FeedbackEvent = {
			Position = root + Vector3.new(0, 3, 0),
			Kind = "CoinClink",
			Label = `+{step.Reward} Coins`,
			ColorHex = "#f2c75c",
		}
		Net.fireClient(player, Net.Events.WorldFeedback, event)
	end
	OnboardingService.sync(player)
end

local function onDismiss(player: Player)
	local data = DataService.getData(player)
	if not data then
		return
	end
	data.Onboarding.Dismissed = true
	OnboardingService.sync(player)
end

function OnboardingService.init()
	if initialised then
		return
	end
	initialised = true

	Net.on(Net.Events.OnboardingClaim, onClaim)
	Net.on(Net.Events.OnboardingDismiss, onDismiss)

	DataService.onPlayerDataLoaded(function(player: Player)
		OnboardingService.sync(player)
	end)
	DataService.forEachLoadedPlayer(function(player: Player)
		OnboardingService.sync(player)
	end)
end

return OnboardingService
