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

Net.init()
DataService.init()
EconomyService.init()
FarmingService.init()
EquipService.init()
ShelterService.init()

local function buildSnapshot(player: Player): Types.ClientSnapshot
	local data = DataService.getData(player)
	if not data then
		return {
			Coins = 0,
			Inventory = {},
			Plots = {},
			Shelter = ShelterService.getState(player),
		}
	end

	return {
		Coins = data.Coins,
		Inventory = InventoryService.copyInventory(data.Inventory),
		Plots = FarmingService.getPlotsForPlayer(player),
		Shelter = ShelterService.getState(player),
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
		}
	end
	return buildSnapshot(player)
end)

print("[SaltpineCove] Phase 2 server ready: farm, carpentry stand, and shelters are live.")
