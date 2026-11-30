--!nolint
-- Client bootstrap: camera, input and the set-target aim line.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Hud = require(script.Parent.Hud)

local player = Players.LocalPlayer
local hud = Hud.new()

local remotes = ReplicatedStorage:WaitForChild("Remotes", 30) or {}
local state = { mode = "practice", ballState = "idle", servePhase = false, yourServe = false }

local function fire(name, ...)
	local remote = remotes and remotes[name]
	if remote then
		remote:FireServer(...)
	end
end

if remotes.MatchState then
	remotes.MatchState.OnClientEvent:Connect(function(s)
		state = s or state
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

	camera.CFrame = CFrame.new(Vector3.new(x, 15, -40), Vector3.new(x, 4, 0))
end)

-- Input: LMB (bump/spike or serve), Q set/block, Ctrl dive, F special.
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		if state.mode == "2v2" then
			if state.servePhase and state.yourServe then
				fire("Serve")
			elseif state.active then
				fire("Hit", "", 0, 0)
			end
		else
			if state.ballState == "idle" or state.ballState == "tossed" then
				fire("Serve")
			else
				fire("Hit", "", 0, 0)
			end
		end
	elseif input.UserInputType == Enum.UserInputType.Keyboard then
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q then
			fire("Hit", "set", 0, 0)
		elseif input.KeyCode == Enum.KeyCode.F then
			fire("Special")
		elseif input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.RightControl then
			fire("Dive")
		end
	end
end)

-- Set-target aim line (practice mode, drawn locally).
local aimLine = nil
local aimMarker = nil
local ballPart = nil

local function findBallPart()
	if ballPart and ballPart.Parent then
		return ballPart
	end
	local folder = workspace:FindFirstChild("Practice_" .. player.Name)
	if folder then
		ballPart = folder:FindFirstChild("Ball")
	end
	return ballPart
end

local function ensureAimParts()
	if not aimLine then
		aimLine = Instance.new("Part")
		aimLine.Name = "AimLine"
		aimLine.Anchored = true
		aimLine.CanCollide = false
		aimLine.CanQuery = false
		aimLine.CanTouch = false
		aimLine.CastShadow = false
		aimLine.Shape = Enum.PartType.Cylinder
		aimLine.Material = Enum.Material.Neon
		aimLine.Color = Color3.fromRGB(120, 240, 210)
		aimLine.Transparency = 0.3
		aimLine.Parent = workspace
	end
	if not aimMarker then
		aimMarker = Instance.new("Part")
		aimMarker.Name = "AimMarker"
		aimMarker.Anchored = true
		aimMarker.CanCollide = false
		aimMarker.CanQuery = false
		aimMarker.CanTouch = false
		aimMarker.CastShadow = false
		aimMarker.Shape = Enum.PartType.Ball
		aimMarker.Size = Vector3.new(0.8, 0.8, 0.8)
		aimMarker.Material = Enum.Material.Neon
		aimMarker.Color = Color3.fromRGB(255, 120, 120)
		aimMarker.Parent = workspace

		local bill = Instance.new("BillboardGui")
		bill.Size = UDim2.fromOffset(90, 24)
		bill.StudsOffset = Vector3.new(0, 1.4, 0)
		bill.AlwaysOnTop = true
		bill.Parent = aimMarker
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = "0.5s"
		label.Font = Enum.Font.GothamBlack
		label.TextSize = 18
		label.TextColor3 = Color3.fromRGB(255, 120, 120)
		label.Parent = bill
	end
end

local function clearAimParts()
	if aimLine then
		aimLine:Destroy()
		aimLine = nil
	end
	if aimMarker then
		aimMarker:Destroy()
		aimMarker = nil
	end
end

RunService.RenderStepped:Connect(function()
	if state.mode == "practice" and state.setTarget then
		ensureAimParts()
		local bp = findBallPart()
		if bp then
			local from = bp.Position
			local target = Vector3.new(from.X, 8, 0)
			local dir = (target - from)
			local length = dir.Magnitude
			if length > 0.05 then
				local unit = dir.Unit
				local mid = (from + target) / 2
				local up = Vector3.new(0, 1, 0)
				local back = unit:Cross(up)
				aimLine.Size = Vector3.new(length, 0.14, 0.14)
				aimLine.CFrame = CFrame.fromMatrix(mid, unit, up, back)
			end
			aimMarker.CFrame = CFrame.new(target)
		end
	else
		clearAimParts()
	end
end)
