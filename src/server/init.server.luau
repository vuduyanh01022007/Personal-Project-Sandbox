--!strict
-- Server bootstrap. Order matters: networking, persistence, gameplay services,
-- then the initial state sync hook.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))

local DataService = require(script.Services.DataService)
local InventoryService = require(script.Services.InventoryService)
local EconomyService = require(script.Services.EconomyService)
local FarmingService = require(script.Services.FarmingService)
local EquipService = require(script.Services.EquipService)
local ShelterService = require(script.Services.ShelterService)
local ForestService = require(script.Services.ForestService)
local TransportService = require(script.Services.TransportService)
local EnvironmentService = require(script.Services.EnvironmentService)
local JournalService = require(script.Services.JournalService)
local ExplorationService = require(script.Services.ExplorationService)
local FishingService = require(script.Services.FishingService)
local TravelService = require(script.Services.TravelService)
local BoatService = require(script.Services.BoatService)
local ToolService = require(script.Services.ToolService)
local LandService = require(script.Services.LandService)
local MerchantService = require(script.Services.MerchantService)
local AtmosphereService = require(script.Services.AtmosphereService)
local SerenityService = require(script.Services.SerenityService)
local SocialService = require(script.Services.SocialService)
local AdminService = require(script.Services.AdminService)
local OnboardingService = require(script.Services.OnboardingService)
local ForestSafetyService = require(script.Services.ForestSafetyService)

Net.init()
DataService.init()
JournalService.init()
-- Build the market plaza/trails before the stands so their ground raycasts
-- land on the plaza surface rather than the baseplate.
EnvironmentService.init()
ExplorationService.init()
FishingService.init()
TravelService.init()
BoatService.init()
EconomyService.init()
AdminService.init()
OnboardingService.setEconomyService(EconomyService)
OnboardingService.init()
FarmingService.init()
ToolService.init()
LandService.init()
MerchantService.init()
EquipService.init()
ShelterService.init()
-- Forest needs AdminService (top-up state) and EquipService (axe checks)
-- live, plus the terrain ExplorationService built; Shelter zones may exist
-- by now too, which its ground raycasts exclude.
ForestService.init()
AtmosphereService.init()
ForestSafetyService.init()
SerenityService.init()
SocialService.init()
TransportService.init()

local function emptySnapshot(player: Player): Types.ClientSnapshot
	return {
		Coins = 0,
		Inventory = {},
		Plots = {},
		Shelter = ShelterService.getState(player),
		Journal = {},
		Tools = {},
		UnlockedZones = {},
		Settings = {
			Privacy = "Everyone",
			BlockedVisitors = {},
			MusicEnabled = true,
			SoundEnabled = true,
			WeatherEffectsEnabled = true,
			OceanWavesEnabled = true,
			FirstPerson = false,
			PlotPrivacy = "Everyone",
			AudioMuted = false,
			MusicVolume = 0.7,
			AmbienceVolume = 0.75,
			SfxVolume = 0.85,
			GraphicsQuality = "High",
			ProtectUpgradeMaterials = true,
			SailCoveIdeaSeen = false,
		},
		Guestbook = {},
		LockedItems = {},
		Onboarding = { Steps = {}, Claimed = {}, Dismissed = false },
	}
end

local function buildSnapshot(player: Player): Types.ClientSnapshot
	local data = DataService.getData(player)
	if not data then
		return emptySnapshot(player)
	end

	local lockedItems: Types.LockedItems = {}
	for itemId, locked in data.LockedItems do
		lockedItems[itemId] = locked == true
	end
	local onboardingSteps: { [string]: boolean } = {}
	for stepId, done in data.Onboarding.Steps do
		onboardingSteps[stepId] = done == true
	end
	local onboardingClaimed: { [string]: boolean } = {}
	for stepId, claimed in data.Onboarding.Claimed do
		onboardingClaimed[stepId] = claimed == true
	end

	return {
		Coins = data.Coins,
		Inventory = InventoryService.copyInventory(data.Inventory),
		Plots = FarmingService.getPlotsForPlayer(player),
		Shelter = ShelterService.getState(player),
		Journal = JournalService.getState(player),
		Tools = data.Tools,
		UnlockedZones = data.UnlockedZones,
		Settings = data.Settings,
		Guestbook = data.Guestbook,
		LockedItems = lockedItems,
		Onboarding = {
			Steps = onboardingSteps,
			Claimed = onboardingClaimed,
			Dismissed = data.Onboarding.Dismissed == true,
		},
	}
end

-- FarmingService registers its restore hook first, so plots are rebuilt before
-- the initial snapshot is assembled. Clients also request a snapshot explicitly
-- in case this event is fired before their LocalScript connects.
DataService.onPlayerDataLoaded(function(player: Player)
	Net.fireClient(player, Net.Events.DataSync, buildSnapshot(player))
end)
DataService.forEachLoadedPlayer(function(player: Player)
	Net.fireClient(player, Net.Events.DataSync, buildSnapshot(player))
end)

Net.handleFunction(Net.Functions.GetSnapshot, function(player: Player): Types.ClientSnapshot
	local data = DataService.waitForData(player, 20)
	if not data then
		return emptySnapshot(player)
	end
	return buildSnapshot(player)
end)

print("[SaltpineCove] Server ready: farming, expansion, atmosphere, serenity, and neighbour visits are live.")
