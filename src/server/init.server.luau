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
local EnvironmentService = require(script.Services.EnvironmentService)
local JournalService = require(script.Services.JournalService)
local ExplorationService = require(script.Services.ExplorationService)
local FishingService = require(script.Services.FishingService)
local TravelService = require(script.Services.TravelService)
local ToolService = require(script.Services.ToolService)
local LandService = require(script.Services.LandService)
local MerchantService = require(script.Services.MerchantService)
local AtmosphereService = require(script.Services.AtmosphereService)
local SerenityService = require(script.Services.SerenityService)
local SocialService = require(script.Services.SocialService)

Net.init()
DataService.init()
JournalService.init()
-- Build the market plaza/trails before the stands so their ground raycasts
-- land on the plaza surface rather than the baseplate.
EnvironmentService.init()
ExplorationService.init()
FishingService.init()
TravelService.init()
EconomyService.init()
FarmingService.init()
ToolService.init()
LandService.init()
MerchantService.init()
EquipService.init()
ShelterService.init()
AtmosphereService.init()
SerenityService.init()
SocialService.init()

local function buildSnapshot(player: Player): Types.ClientSnapshot
	local data = DataService.getData(player)
	if not data then
		return {
			Coins = 0,
			Inventory = {},
			Plots = {},
			Shelter = ShelterService.getState(player),
			Journal = {},
			Tools = {},
			UnlockedZones = {},
			Settings = { Privacy = "Everyone" },
			Guestbook = {},
		}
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
		return {
			Coins = 0,
			Inventory = {},
			Plots = {},
			Shelter = ShelterService.getState(player),
			Journal = {},
			Tools = {},
			UnlockedZones = {},
			Settings = { Privacy = "Everyone" },
			Guestbook = {},
		}
	end
	return buildSnapshot(player)
end)

print("[SaltpineCove] Phase 5 server ready: dynamic atmosphere, serenity buffs, and neighbour visits are live.")
