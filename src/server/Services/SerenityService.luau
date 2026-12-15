--!strict
-- Phase 5 serenity. A 1 Hz server detector watches each player at their own
-- shelter. Standing still (or sitting) inside the rest radius charges serenity;
-- leaving it decays the charge after a short grace period. Comfort raises both
-- the charge rate and the ceiling of the three buff tiers.
--
-- The service publishes multipliers as player attributes for systems that
-- already read them (fishing luck) and exposes direct getters for farming.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local SerenityConfig = require(Config:WaitForChild("SerenityConfig"))

local DataService = require(script.Parent.DataService)
local ShelterService = require(script.Parent.ShelterService)
local OnboardingService = require(script.Parent.OnboardingService)

type Runtime = {
	Charge: number,
	Resting: boolean,
	StillFor: number,
	LastPosition: Vector3?,
	LastTier: number,
	Grace: number,
	RestProgress: number,
}

local SerenityService = {}

local runtimes: { [Player]: Runtime } = {}
type LastSent = { Charge: number, Tier: number, Resting: boolean, Comfort: number, At: number }

local lastSent: { [Player]: LastSent } = {}
local initialised = false

local function defaultRuntime(): Runtime
	return {
		Charge = 0,
		Resting = false,
		StillFor = 0,
		LastPosition = nil,
		LastTier = 0,
		Grace = 0,
		RestProgress = 0,
	}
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

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	if not character then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

local function comfortFor(player: Player): number
	return ShelterService.getComfortScore(player)
end

local function tierFor(charge: number, comfort: number): Types.SerenityTierDef?
	return SerenityConfig.getTier(charge, comfort)
end

local function multipliersFor(tier: Types.SerenityTierDef?): (number, number, number, number, string)
	if tier then
		return tier.GrowthMultiplier,
			tier.LuckMultiplier,
			tier.ForageMultiplier,
			tier.DoubleDropBonus,
			tier.Name
	end
	return 1, 1, 1, 0, "Restless"
end

local function publishAttributes(player: Player, tier: Types.SerenityTierDef?)
	local growth, luck, forage, doubleDrop, _name = multipliersFor(tier)
	player:SetAttribute("SerenityGrowthMultiplier", growth)
	player:SetAttribute("LuckMultiplier", luck)
	player:SetAttribute("ForageLuckMultiplier", forage)
	player:SetAttribute("ForageDoubleDropBonus", doubleDrop)
end

local function buildState(player: Player, runtime: Runtime, comfort: number): Types.SerenityState
	local tier = tierFor(runtime.Charge, comfort)
	local growth, luck, forage, doubleDrop, tierName = multipliersFor(tier)
	return {
		Charge = runtime.Charge,
		MaxCharge = SerenityConfig.MaxCharge,
		Tier = if tier then tier.Tier else 0,
		TierName = tierName,
		Comfort = comfort,
		Resting = runtime.Resting,
		RestProgress = runtime.RestProgress,
		GrowthMultiplier = growth,
		LuckMultiplier = luck,
		ForageMultiplier = forage,
		DoubleDropBonus = doubleDrop,
		Hint = SerenityConfig.hintFor(if tier then tier.Tier else 0, runtime.Resting),
		ChangedAt = os.time(),
	}
end

function SerenityService.getState(player: Player): Types.SerenityState
	local runtime = runtimes[player] or defaultRuntime()
	local comfort = comfortFor(player)
	return buildState(player, runtime, comfort)
end

function SerenityService.getGrowthMultiplier(userId: number): number
	local player = Players:GetPlayerByUserId(userId)
	if not player then
		return 1
	end
	local runtime = runtimes[player]
	if not runtime then
		return 1
	end
	local tier = tierFor(runtime.Charge, comfortFor(player))
	return if tier then tier.GrowthMultiplier else 1
end

function SerenityService.getLuckMultiplier(player: Player): number
	local runtime = runtimes[player]
	local tier = if runtime then tierFor(runtime.Charge, comfortFor(player)) else nil
	return if tier then tier.LuckMultiplier else 1
end

function SerenityService.getForageMultiplier(player: Player): number
	local runtime = runtimes[player]
	local tier = if runtime then tierFor(runtime.Charge, comfortFor(player)) else nil
	return if tier then tier.ForageMultiplier else 1
end

function SerenityService.getDoubleDropBonus(player: Player): number
	local runtime = runtimes[player]
	local tier = if runtime then tierFor(runtime.Charge, comfortFor(player)) else nil
	return if tier then tier.DoubleDropBonus else 0
end

function SerenityService.sync(player: Player)
	local state = SerenityService.getState(player)
	lastSent[player] = {
		Charge = state.Charge,
		Tier = state.Tier,
		Resting = state.Resting,
		Comfort = state.Comfort,
		At = os.clock(),
	}
	Net.fireClient(player, Net.Events.SerenitySync, state)
end

-- The detector runs at 1 Hz; only replicate when the meter, tier, or rest
-- state actually moved, plus a slow heartbeat so late clients catch up.
local function syncIfChanged(player: Player)
	local state = SerenityService.getState(player)
	local previous = lastSent[player]
	local now = os.clock()
	local changed = previous == nil
		or math.abs(state.Charge - previous.Charge) >= 0.5
		or state.Tier ~= previous.Tier
		or state.Resting ~= previous.Resting
		or state.Comfort ~= previous.Comfort
	if not changed and previous and now - previous.At < 5 then
		return
	end
	lastSent[player] = {
		Charge = state.Charge,
		Tier = state.Tier,
		Resting = state.Resting,
		Comfort = state.Comfort,
		At = now,
	}
	Net.fireClient(player, Net.Events.SerenitySync, state)
end

local function updatePlayer(player: Player, dt: number)
	local runtime = runtimes[player]
	if not runtime then
		runtime = defaultRuntime()
		runtimes[player] = runtime
	end

	local comfort = comfortFor(player)
	local root = rootPosition(player)
	local humanoid = humanoidOf(player)
	local restPosition, halfX, halfZ = ShelterService.getRestBounds(player)

	local withinRadius = false
	if root and restPosition then
		-- Rectangle test in pad space; a fixed 30-stud circle excluded the
		-- corners of the larger tier-3 pad.
		withinRadius = math.abs(root.X - restPosition.X) <= halfX
			and math.abs(root.Z - restPosition.Z) <= halfZ
	end

	if withinRadius and root then
		local last = runtime.LastPosition
		if last then
			local dx = root.X - last.X
			local dz = root.Z - last.Z
			if dx * dx + dz * dz > 1.44 then
				runtime.StillFor = 0
			else
				runtime.StillFor = math.min(SerenityConfig.StillSeconds, runtime.StillFor + dt)
			end
		end
		runtime.LastPosition = root
	else
		runtime.StillFor = 0
		runtime.LastPosition = root
	end

	local seated = humanoid ~= nil and humanoid.Sit
	local resting = withinRadius and (seated or runtime.StillFor >= SerenityConfig.StillSeconds)
	runtime.Resting = resting
	runtime.RestProgress = if resting
		then 1
		else math.clamp(runtime.StillFor / SerenityConfig.StillSeconds, 0, 1)

	if resting then
		local rate = SerenityConfig.BaseChargePerSecond
			+ math.min(comfort, SerenityConfig.MaxComfortForCharge) * SerenityConfig.ComfortChargePerSecond
		runtime.Charge = math.min(SerenityConfig.MaxCharge, runtime.Charge + rate * dt)
		runtime.Grace = SerenityConfig.DecayGraceSeconds
	else
		if runtime.Grace > 0 then
			runtime.Grace = math.max(0, runtime.Grace - dt)
		else
			runtime.Charge = math.max(0, runtime.Charge - SerenityConfig.DecayPerSecond * dt)
		end
	end

	local tier = tierFor(runtime.Charge, comfort)
	local tierNumber = if tier then tier.Tier else 0
	publishAttributes(player, tier)

	if tierNumber > runtime.LastTier and tier and tierNumber > 0 then
		Net.fireClient(
			player,
			Net.Events.Toast,
			`Serenity rises: {tier.Name}. {tier.Blurb}`,
			"success"
		)
		OnboardingService.markStep(player, "find_serenity")
		if root then
			local event: Types.FeedbackEvent = {
				Position = root + Vector3.new(0, 3, 0),
				Kind = "SerenityActivated",
				Label = tier.Name,
				ColorHex = "#c989ea",
			}
			Net.fireClient(player, Net.Events.WorldFeedback, event)
		end
	end
	runtime.LastTier = tierNumber

	syncIfChanged(player)
end

local lastTick = os.clock()

local function loop()
	while true do
		task.wait(1)
		local now = os.clock()
		local dt = math.clamp(now - lastTick, 0.25, 2)
		lastTick = now

		for _, player in Players:GetPlayers() do
			if DataService.getData(player) then
				updatePlayer(player, dt)
			end
		end
	end
end

function SerenityService.init()
	if initialised then
		return
	end
	initialised = true

	DataService.onPlayerDataLoaded(function(player: Player)
		runtimes[player] = defaultRuntime()
		publishAttributes(player, nil)
		SerenityService.sync(player)
	end)
	DataService.forEachLoadedPlayer(function(player: Player)
		if not runtimes[player] then
			runtimes[player] = defaultRuntime()
		end
		SerenityService.sync(player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		runtimes[player] = nil
		lastSent[player] = nil
	end)

	task.spawn(loop)
	print("[SaltpineCove][Serenity] rest detector and three comfort-scaled buff tiers ready")
end

return SerenityService
