--!strict
-- Keeps the third-person camera behind the character after a server teleport.
-- Fast travel and shelter visits can jump a character across the map; the
-- default camera otherwise keeps its old yaw and can leave the player looking
-- away from the place they just arrived at.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TravelCameraController = {}

local lastPosition: Vector3? = nil
local lastAlign = 0
local JUMP_DISTANCE = 35
local ALIGN_COOLDOWN = 1

local function arrivalForward(player: Player, root: BasePart): Vector3
	local yaw = player:GetAttribute("ArrivalYaw")
	if typeof(yaw) == "number" then
		local radians = math.rad(yaw)
		return Vector3.new(-math.sin(radians), 0, -math.cos(radians))
	end

	local look = root.CFrame.LookVector
	return Vector3.new(look.X, 0, look.Z)
end

function TravelCameraController.start()
	RunService.RenderStepped:Connect(function()
		local player = Players.LocalPlayer
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			lastPosition = nil
			return
		end

		local position = root.Position
		local jumped = lastPosition ~= nil and (position - lastPosition).Magnitude > JUMP_DISTANCE
		-- First-person already follows the head; do not swing it behind the
		-- character after a teleport.
		if player.CameraMode == Enum.CameraMode.LockFirstPerson then
			lastPosition = position
			return
		end
		if jumped and os.clock() - lastAlign > ALIGN_COOLDOWN then
			lastAlign = os.clock()
			local camera = Workspace.CurrentCamera
			if camera and camera.CameraType ~= Enum.CameraType.Scriptable then
				local forward = arrivalForward(player, root)
				if forward.Magnitude < 0.1 then
					forward = Vector3.new(0, 0, -1)
				else
					forward = forward.Unit
				end
				local eye = position - forward * 16 + Vector3.new(0, 7, 0)
				camera.CFrame = CFrame.lookAt(eye, position + Vector3.new(0, 3, 0))
			end
		end
		lastPosition = position
	end)
end

return TravelCameraController
