--!strict
-- Server-authoritative fast travel. The client only sends a destination id;
-- the server looks up the safe arrival point and pivots the character there.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local TravelConfig = require(Config:WaitForChild("TravelConfig"))

local FishingService = require(script.Parent.FishingService)
local SocialService = require(script.Parent.SocialService)
local ShelterService = require(script.Parent.ShelterService)

local cooldowns: { [Player]: number } = {}
local initialised = false

local TravelService = {}

local function groundYAt(x: number, z: number): number
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if character then
			table.insert(ignore, character)
		end
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -1000, 0), params)
	if hit then
		return hit.Position.Y
	end
	return 0
end

local function travelTo(player: Player, destinationId: any)
	if typeof(destinationId) ~= "string" then
		return
	end
	local destination = TravelConfig.get(destinationId)
	if not destination then
		return
	end

	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not character or not humanoid or humanoid.Health <= 0 then
		return
	end

	local now = os.clock()
	local last = cooldowns[player]
	if last and now - last < TravelConfig.CooldownSeconds then
		Net.fireClient(player, Net.Events.Toast, "You just travelled — give it a moment.", "info")
		return
	end
	cooldowns[player] = now

	SocialService.leaveForTravel(player)

	-- A cast would keep waiting after the player jumps; pack it up first.
	FishingService.cancelForPlayer(player, "You packed up your line and set off.")

	-- "Shelter" must resolve to the traveller's own lane, not a fixed spot
	-- that belongs to whoever claimed lane 0 on this server.
	local arrivalPosition = destination.Position
	if destination.Id == "shelter" then
		local ownPoint = ShelterService.getTravelPoint(player)
		if ownPoint then
			arrivalPosition = ownPoint
		end
	end

	local x = arrivalPosition.X
	local z = arrivalPosition.Z
	local y = groundYAt(x, z) + TravelConfig.ArrivalHeight
	local arrivalYaw = if destination.Id == "shelter" then 180 else destination.Yaw
	local arrival = CFrame.new(Vector3.new(x, y, z)) * CFrame.Angles(0, math.rad(arrivalYaw), 0)
	character:PivotTo(arrival)

	-- The client camera uses this to face the arrival point instead of keeping
	-- the yaw it had before the jump.
	player:SetAttribute("ArrivalYaw", arrivalYaw)
	task.delay(2, function()
		if player.Parent and player:GetAttribute("ArrivalYaw") == arrivalYaw then
			player:SetAttribute("ArrivalYaw", nil)
		end
	end)

	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end

	Net.fireClient(player, Net.Events.Toast, `Travelled to {destination.DisplayName}.`, "success")
end

function TravelService.init()
	if initialised then
		return
	end
	initialised = true

	Net.on(Net.Events.TeleportRequest, function(player: Player, destinationId: any)
		travelTo(player, destinationId)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		cooldowns[player] = nil
	end)

	print("[SaltpineCove][Travel] fast travel ready")
end

return TravelService
