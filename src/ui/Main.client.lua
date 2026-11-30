--!nolint
-- Client bootstrap: camera, landing shadow, set-target aim line and input.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local HUD = require(script.Parent.HUD)
local InputController = require(script.Parent.InputController)

local player = Players.LocalPlayer
local hud = HUD.new()
local input = InputController.new()

local remotes = ReplicatedStorage:WaitForChild("Remotes", 30) or {}
local state = { mode = "practice", ballState = "idle", servePhase = false, yourServe = false }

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

local shakeUntil = 0
local shakeIntensity = 0
if remotes.Shake then
	remotes.Shake.OnClientEvent:Connect(function(intensity)
		shakeUntil = os.clock() + 0.35
		shakeIntensity = intensity or 0.5
	end)
end

RunService.RenderStepped:Connect(function()
	camera = workspace.CurrentCamera
	if not camera then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable

	local x = 0
	local char = player.Character
	if char and char:FindFirstChild("HumanoidRootPart") then
		x = char.HumanoidRootPart.Position.X * 0.5
	end

	local camCF = CFrame.new(Vector3.new(x, 9, -28), Vector3.new(x, 4, 6))
	local now = os.clock()
	if now < shakeUntil then
		local k = (shakeUntil - now) / 0.35
		local amp = shakeIntensity * 1.4 * k
		camCF = camCF * CFrame.new((math.random() - 0.5) * amp, (math.random() - 0.5) * amp, 0)
	end
	camera.CFrame = camCF
end)

-- Find the active ball (practice or match).
local function findBall()
	for _, folder in ipairs(workspace:GetChildren()) do
		if folder:IsA("Folder") and (folder.Name:find("Practice_") == 1 or folder.Name:find("Match_") == 1) then
			local ball = folder:FindFirstChild("Ball")
			if ball then
				return ball
			end
		end
	end
	return nil
end

-- ---- Landing shadow / ring ----
local shadow = Instance.new("Part")
shadow.Name = "LandingShadow"
shadow.Shape = Enum.PartType.Cylinder
shadow.Anchored = true
shadow.CanCollide = false
shadow.CanQuery = false
shadow.CanTouch = false
shadow.CastShadow = false
shadow.Material = Enum.Material.Neon
shadow.Color = Color3.fromRGB(255, 255, 255)
shadow.Size = Vector3.new(0.12, 5, 5)
shadow.Parent = workspace

-- ---- Set-target aim line (practice) ----
local aimLine = nil
local aimMarker = nil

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
	local ball = findBall()

	-- Landing shadow.
	if ball then
		local h = math.clamp(ball.Position.Y, 0, 30)
		local diameter = math.clamp(1.2 + h * 0.12, 1.1, 6)
		local alpha = math.clamp(0.05 + h * 0.03, 0.05, 0.8)
		shadow.Size = Vector3.new(0.12, diameter, diameter)
		shadow.Transparency = alpha
		shadow.CFrame = CFrame.new(ball.Position.X, 0.28, ball.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
	else
		shadow.Transparency = 1
	end

	-- Aim line.
	if state.mode == "practice" and state.setTarget and ball then
		ensureAimParts()
		local from = ball.Position
		local target = Vector3.new(from.X, 8, 0)
		local dir = target - from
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
	else
		clearAimParts()
	end
end)
