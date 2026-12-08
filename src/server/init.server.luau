--!strict
-- Server bootstrap. Builds the city, starts flight authority, and answers the
-- initial snapshot request.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local AvatarService = require(script.Services.AvatarService)
local FlightService = require(script.Services.FlightService)
local CityBuilder = require(script.Services.CityBuilder)
local DestructionService = require(script.Services.DestructionService)

Net.init()

local world = Instance.new("Folder")
world.Name = "World"
world.Parent = workspace

CityBuilder.build(world)

AvatarService.init()
FlightService.init()
DestructionService.init(world)

local function snapshotFor(player: Player)
	return {
		Flight = FlightService.getState(player),
	}
end

Net.handleFunction(Net.Functions.GetSnapshot, function(player: Player)
	return snapshotFor(player)
end)

Players.PlayerAdded:Connect(function(player: Player)
	Net.fireClient(player, Net.Events.Toast, "Press F to fly. Hold Space to charge.", "info")
end)

print("[Skyline] Server ready: city built, flight authority online.")
