--!nolint
-- Client bootstrap: camera, input and HUD.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Hud = require(script.Parent.Hud)

local player = Players.LocalPlayer
local hud = Hud.new()

local remotes = ReplicatedStorage:WaitForChild("Remotes", 30) or {}
local matchState = {}

local function fire(name, ...)
	local remote = remotes and remotes[name]
	if remote then
		remote:FireServer(...)
	end
end

if remotes.MatchState then
	remotes.MatchState.OnClientEvent:Connect(function(state)
		matchState = state or {}
	end)
end

-- Camera: fixed behind the home team, looking at the net.
local camera = workspace.CurrentCamera
if camera then
	camera.CameraType = Enum.CameraType.Scriptable
end

RunService.RenderStepped:Connect(function()
	if not camera then
		camera = workspace.CurrentCamera
	end
	if not camera then
		return
	end

	local x = 0
	local char = player.Character
	if char and char:FindFirstChild("HumanoidRootPart") then
		x = char.HumanoidRootPart.Position.X * 0.45
	end

	camera.CFrame = CFrame.new(Vector3.new(x, 16, -38), Vector3.new(x, 4, 0))
end)

-- Input: hit, set, serve, special and dive.
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		if matchState.servePhase and matchState.yourServe then
			fire("Serve")
		elseif matchState.active then
			fire("Hit", "", 0, 0)
		end
	elseif input.UserInputType == Enum.UserInputType.Keyboard then
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.E then
			fire("Hit", "set", 0, 0)
		elseif input.KeyCode == Enum.KeyCode.F then
			fire("Special")
		elseif input.KeyCode == Enum.KeyCode.Q then
			fire("Dive")
		end
	end
end)
