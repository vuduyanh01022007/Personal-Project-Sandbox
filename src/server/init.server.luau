--!strict
-- Phase 1 server bootstrap. Order matters: networking, persistence, then the
-- gameplay services, then the initial state sync hook.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))

local DataService = require(script.Services.DataService)
local InventoryService = require(script.Services.InventoryService)
local EconomyService = require(script.Services.EconomyService)
local FarmingService = require(script.Services.FarmingService)
local EquipService = require(script.Services.EquipService)

Net.init()
DataService.init()
EconomyService.init()
FarmingService.init()
EquipService.init()

local function buildSnapshot(player: Player): Types.ClientSnapshot
	local data = DataService.getData(player)
	if not data then
		return {
			Coins = 0,
			Inventory = {},
			Plots = {},
		}
	end

	return {
		Coins = data.Coins,
		Inventory = InventoryService.copyInventory(data.Inventory),
		Plots = FarmingService.getPlotsForPlayer(player),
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
		}
	end
	return buildSnapshot(player)
end)

print("[SaltpineCove] Phase 1 server ready: farm, seed shop, and selling stand are live.")
