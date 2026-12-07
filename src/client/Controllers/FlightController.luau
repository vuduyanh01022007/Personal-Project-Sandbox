--!strict
-- Client flight controller.
--
-- The character is driven with a LinearVelocity + AlignOrientation pair instead
-- of teleporting the root part every frame. That keeps Roblox's character
-- physics, animation, and collision intact while still giving the player direct
-- control of direction and speed.
--
-- Controls
--   F            toggle flight
--   WASD         steer relative to the camera (W also climbs)
--   Space        ascend
--   LeftControl  descend
--   Shift        boost
--
-- The server grants flight, caps speed, and restores ground movement on landing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FlightConfig = require(Shared:WaitForChild("Config"):WaitForChild("FlightConfig"))
local FlightMath = require(Shared:WaitForChild("Utils"):WaitForChild("FlightMath"))
local Net = require(Shared:WaitForChild("Net"))

local FlightController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local flying = false
local boosting = false
local speed = 0
local roll = 0
local boomArmed = true
local boomCooldown = 0
local flightTime = 0

local humanoid: Humanoid? = nil
local root: BasePart? = nil
local velocityConstraint: LinearVelocity? = nil
local orientationConstraint: AlignOrientation? = nil
local flightFolder: Folder? = nil
local trail: Trail? = nil

-- HUD -----------------------------------------------------------------------

local hud: ScreenGui? = nil
local speedLabel: TextLabel? = nil
local modeLabel: TextLabel? = nil
local promptLabel: TextLabel? = nil

local function buildHud()
	local gui = Instance.new("ScreenGui")
	gui.Name = "SkylineHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")

	local card = Instance.new("Frame")
	card.Name = "FlightCard"
	card.AnchorPoint = Vector2.new(0.5, 1)
	card.Position = UDim2.new(0.5, 0, 1, -28)
	card.Size = UDim2.fromOffset(300, 84)
	card.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	card.BackgroundTransparency = 0.18
	card.BorderSizePixel = 0
	card.Visible = false
	card.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = card

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(120, 210, 255)
	stroke.Transparency = 0.55
	stroke.Thickness = 1.5
	stroke.Parent = card

	local speedText = Instance.new("TextLabel")
	speedText.Name = "Speed"
	speedText.BackgroundTransparency = 1
	speedText.Position = UDim2.fromOffset(18, 12)
	speedText.Size = UDim2.fromOffset(180, 40)
	speedText.Font = Enum.Font.GothamBold
	speedText.TextSize = 32
	speedText.TextXAlignment = Enum.TextXAlignment.Left
	speedText.TextColor3 = Color3.fromRGB(235, 248, 255)
	speedText.Text = "0"
	speedText.Parent = card

	local unit = Instance.new("TextLabel")
	unit.BackgroundTransparency = 1
	unit.Position = UDim2.fromOffset(18, 48)
	unit.Size = UDim2.fromOffset(180, 22)
	unit.Font = Enum.Font.GothamMedium
	unit.TextSize = 13
	unit.TextXAlignment = Enum.TextXAlignment.Left
	unit.TextColor3 = Color3.fromRGB(140, 170, 190)
	unit.Text = "STUDS / SECOND"
	unit.Parent = card

	local mode = Instance.new("TextLabel")
	mode.Name = "Mode"
	mode.BackgroundTransparency = 1
	mode.AnchorPoint = Vector2.new(1, 0)
	mode.Position = UDim2.new(1, -18, 0, 16)
	mode.Size = UDim2.fromOffset(110, 26)
	mode.Font = Enum.Font.GothamBold
	mode.TextSize = 16
	mode.TextXAlignment = Enum.TextXAlignment.Right
	mode.TextColor3 = Color3.fromRGB(120, 210, 255)
	mode.Text = "CRUISE"
	mode.Parent = card

	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.AnchorPoint = Vector2.new(1, 0)
	hint.Position = UDim2.new(1, -18, 0, 44)
	hint.Size = UDim2.fromOffset(120, 22)
	hint.Font = Enum.Font.GothamMedium
	hint.TextSize = 12
	hint.TextXAlignment = Enum.TextXAlignment.Right
	hint.TextColor3 = Color3.fromRGB(120, 148, 168)
	hint.Text = "SHIFT BOOST"
	hint.Parent = card

	local prompt = Instance.new("TextLabel")
	prompt.Name = "Prompt"
	prompt.AnchorPoint = Vector2.new(0.5, 1)
	prompt.Position = UDim2.new(0.5, 0, 1, -122)
	prompt.Size = UDim2.fromOffset(420, 24)
	prompt.BackgroundTransparency = 1
	prompt.Font = Enum.Font.GothamMedium
	prompt.TextSize = 14
	prompt.TextColor3 = Color3.fromRGB(228, 240, 250)
	prompt.TextStrokeTransparency = 0.6
	prompt.Text = "PRESS  F  TO FLY"
	prompt.Parent = gui

	hud = gui
	speedLabel = speedText
	modeLabel = mode
	promptLabel = prompt
end

local function hideTakeoffPrompt()
	if promptLabel and promptLabel.Parent then
		promptLabel:Destroy()
		promptLabel = nil
	end
end

local function setHudVisible(visible: boolean)
	if not hud then
		return
	end
	local card = hud:FindFirstChild("FlightCard")
	if card and card:IsA("Frame") then
		card.Visible = visible
	end
end

-- Rig -----------------------------------------------------------------------

local function buildFlightRig(character: Model, characterRoot: BasePart)
	local folder = Instance.new("Folder")
	folder.Name = "FlightRig"
	folder.Parent = character
	flightFolder = folder

	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "FlightVelocity"
	velocity.Attachment0 = (function()
		local attachment = Instance.new("Attachment")
		attachment.Name = "FlightAttachment"
		attachment.Parent = characterRoot
		return attachment
	end)()
	velocity.MaxForce = math.huge
	velocity.VectorVelocity = Vector3.zero
	velocity.Parent = folder

	local orientation = Instance.new("AlignOrientation")
	orientation.Name = "FlightOrientation"
	orientation.Attachment0 = velocity.Attachment0
	orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orientation.RigidityEnabled = false
	orientation.MaxTorque = 400000
	orientation.Responsiveness = FlightConfig.TurnResponsiveness
	orientation.Parent = folder

	-- Speed trail. A Trail needs two attachments to render, so the anchor sits
	-- at the character's centre and the second point trails behind the hips.
	local trailPart = Instance.new("Part")
	trailPart.Name = "TrailAnchor"
	trailPart.Size = Vector3.new(0.2, 0.2, 0.2)
	trailPart.Transparency = 1
	trailPart.CanCollide = false
	trailPart.CanQuery = false
	trailPart.CanTouch = false
	trailPart.Massless = true
	trailPart.Anchored = false
	trailPart.CFrame = characterRoot.CFrame
	trailPart.Parent = folder

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = trailPart
	weld.Part1 = characterRoot
	weld.Parent = trailPart

	local a0 = Instance.new("Attachment")
	a0.Name = "TrailHead"
	a0.Position = Vector3.new(0, 1.4, 0)
	a0.Parent = trailPart

	local a1 = Instance.new("Attachment")
	a1.Name = "TrailTail"
	a1.Position = Vector3.new(0, -1.6, 0)
	a1.Parent = trailPart

	local speedTrail = Instance.new("Trail")
	speedTrail.Attachment0 = a0
	speedTrail.Attachment1 = a1
	speedTrail.Lifetime = 0.42
	speedTrail.MinLength = 0
	speedTrail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0),
	})
	speedTrail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	speedTrail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(160, 225, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 150, 230)),
	})
	speedTrail.Enabled = false
	speedTrail.Parent = trailPart
	trail = speedTrail

	velocityConstraint = velocity
	orientationConstraint = orientation
end

local function destroyRig()
	if flightFolder then
		flightFolder:Destroy()
		flightFolder = nil
	end
	velocityConstraint = nil
	orientationConstraint = nil
	trail = nil
end

local function bindCharacter(character: Model)
	local newHumanoid = character:WaitForChild("Humanoid", 10)
	local newRoot = character:WaitForChild("HumanoidRootPart", 10)
	if not newHumanoid or not newHumanoid:IsA("Humanoid") then
		return
	end
	if not newRoot or not newRoot:IsA("BasePart") then
		return
	end

	humanoid = newHumanoid
	root = newRoot

	destroyRig()
	flying = false
	boosting = false
	speed = 0
	roll = 0
	setHudVisible(false)

	newHumanoid.AutoRotate = true

	newHumanoid.Died:Connect(function()
		if flying then
			flying = false
			destroyRig()
			setHudVisible(false)
		end
	end)
end

-- Flight --------------------------------------------------------------------

local function startFlight()
	if flying then
		return
	end
	if not humanoid or not root then
		return
	end
	if humanoid.Health <= 0 then
		return
	end

	buildFlightRig(root.Parent :: Model, root)

	flying = true
	boosting = false
	speed = FlightConfig.CruiseSpeed * 0.35
	roll = 0
	flightTime = 0
	hideTakeoffPrompt()

	humanoid.AutoRotate = false
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)

	-- A small upward kick so takeoff reads as a launch rather than a float.
	local look = camera.CFrame.LookVector
	root.AssemblyLinearVelocity = look * FlightConfig.LaunchForward + Vector3.new(0, FlightConfig.LaunchUp, 0)

	Net.fireServer(Net.Events.FlightRequest, true)
	setHudVisible(true)
end

local function stopFlight(landed: boolean)
	if not flying then
		return
	end

	flying = false
	boosting = false
	speed = 0
	roll = 0

	if humanoid then
		humanoid.AutoRotate = true
	end

	destroyRig()
	Net.fireServer(Net.Events.FlightRequest, false)
	setHudVisible(false)

	if landed and humanoid and root then
		humanoid:ChangeState(Enum.HumanoidStateType.Landed)
	end
end

local function toggleFlight()
	if flying then
		stopFlight(false)
	else
		startFlight()
	end
end

-- Landing probe: if the ground is close and the player is not climbing, land.
local function shouldLand(): boolean
	if not root then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	params.IgnoreWater = true

	local hit = workspace:Raycast(
		root.Position,
		Vector3.new(0, -FlightConfig.LandProbeDistance, 0),
		params
	)
	if not hit then
		return false
	end
	local humanoid = humanoid
	return root.AssemblyLinearVelocity.Y < -6
		or (humanoid ~= nil and humanoid:GetState() == Enum.HumanoidStateType.Landed)
end

-- Sonic boom: a ring that expands at the moment the player crosses the sound
-- barrier. Purely cosmetic, but it is the moment that sells the speed.
local function spawnSonicBoom()
	if not root then
		return
	end
	local character = player.Character
	if not character then
		return
	end

	local ring = Instance.new("Part")
	ring.Name = "SonicBoom"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.6, 8, 8)
	ring.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(200, 240, 255)
	ring.Transparency = 0.25
	ring.Parent = workspace

	local tweenService = game:GetService("TweenService")
	local tween = tweenService:Create(ring, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.6, 120, 120),
		Transparency = 1,
	})
	tween:Play()
	tween.Completed:Connect(function()
		ring:Destroy()
	end)
end

-- Per-frame flight -----------------------------------------------------------

local function computeInputDirection(): (Vector3, number)
	local move = Vector3.zero
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then
		move += Vector3.new(0, 0, -1)
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then
		move += Vector3.new(0, 0, 1)
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		move += Vector3.new(-1, 0, 0)
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		move += Vector3.new(1, 0, 0)
	end

	local look = camera.CFrame.LookVector
	local right = camera.CFrame.RightVector

	local direction = right * move.X + look * -move.Z
	if direction.Magnitude > 0.001 then
		direction = direction.Unit
	end

	return direction, move.X
end

local function updateFlight(dt: number)
	if not flying or not root or not humanoid then
		return
	end

	flightTime += dt

	local direction, lateral = computeInputDirection()

	local ascending = UserInputService:IsKeyDown(Enum.KeyCode.Space)
	local descending = UserInputService:IsKeyDown(FlightConfig.DescendKey)

	local boostHeld = UserInputService:IsKeyDown(FlightConfig.BoostKey)
		or UserInputService:IsKeyDown(FlightConfig.AltBoostKey)
	if boostHeld ~= boosting then
		boosting = boostHeld
		Net.fireServer(Net.Events.BoostRequest, boosting)
	end

	-- Target speed: cruise when steering, faster when boosting. Holding no
	-- input settles to a gentle hover drift rather than stopping dead.
	local moving = direction.Magnitude > 0.001
	local targetSpeed = FlightMath.targetSpeed(
		FlightConfig.CruiseSpeed,
		FlightConfig.BoostSpeed,
		boosting,
		moving
	)
	speed = FlightMath.stepSpeed(
		speed,
		targetSpeed,
		FlightConfig.Acceleration,
		FlightConfig.BoostAcceleration,
		FlightConfig.BrakeRate,
		boosting,
		dt
	)

	local velocity = direction * speed
	-- A short assisted climb after takeoff keeps the launch off the ground
	-- before the landing probe is allowed to run.
	local assistLift = 0
	if flightTime < FlightConfig.TakeoffAssist then
		local t = 1 - flightTime / FlightConfig.TakeoffAssist
		assistLift = FlightConfig.AscendSpeed * t
	end

	if ascending then
		velocity += Vector3.new(0, FlightConfig.AscendSpeed, 0)
	elseif descending then
		velocity -= Vector3.new(0, FlightConfig.DescendSpeed, 0)
	end
	velocity += Vector3.new(0, assistLift, 0)

	if velocityConstraint then
		velocityConstraint.VectorVelocity = velocity
	end

	-- Orientation: face where the camera looks, bank into lateral movement.
	local targetRoll = FlightMath.targetRoll(lateral, FlightConfig.MaxRoll)
	roll = FlightMath.approach(roll, targetRoll, FlightConfig.RollResponse, dt)

	local lookTarget = if moving then direction else camera.CFrame.LookVector
	local targetCFrame = CFrame.lookAt(root.Position, root.Position + lookTarget)
		* CFrame.Angles(0, 0, roll)

	if orientationConstraint then
		orientationConstraint.CFrame = targetCFrame
	end

	if trail then
		trail.Enabled = speed > FlightConfig.CruiseSpeed * 0.75
	end

	-- Sonic boom crossing.
	boomCooldown = math.max(0, boomCooldown - dt)
	if speed >= FlightConfig.SonicBoomSpeed and boomArmed and boomCooldown <= 0 then
		boomArmed = false
		boomCooldown = FlightConfig.SonicBoomCooldown
		spawnSonicBoom()
	elseif speed < FlightConfig.SonicBoomSpeed - FlightConfig.SonicBoomRearm * 20 then
		boomArmed = true
	end

	-- Camera FOV punch.
	local targetFov = FlightMath.targetFov(
		FlightConfig.GroundFov,
		FlightConfig.CruiseFov,
		FlightConfig.BoostFov,
		boosting,
		moving
	)
	camera.FieldOfView = FlightMath.approach(camera.FieldOfView, targetFov, FlightConfig.FovResponse, dt)

	-- HUD.
	if speedLabel then
		speedLabel.Text = string.format("%d", math.floor(speed))
	end
	if modeLabel then
		modeLabel.Text = if boosting then "BOOST" elseif moving then "CRUISE" else "HOVER"
		modeLabel.TextColor3 = if boosting
			then Color3.fromRGB(255, 170, 90)
			else Color3.fromRGB(120, 210, 255)
	end

	if shouldLand() and not ascending and flightTime > FlightConfig.LandGrace then
		stopFlight(true)
	end
end

local function restoreCamera(dt: number)
	if flying then
		return
	end
	if math.abs(camera.FieldOfView - FlightConfig.GroundFov) > 0.1 then
		camera.FieldOfView = FlightMath.approach(camera.FieldOfView, FlightConfig.GroundFov, FlightConfig.FovResponse, dt)
	end
end

-- Camera roll is applied after Roblox updates the camera so it never fights the
-- default camera controller.
local function applyCameraRoll()
	if not flying then
		return
	end
	local share = FlightConfig.CameraRollShare
	if math.abs(roll) < 0.001 then
		return
	end
	local cf = camera.CFrame
	local rolled = cf * CFrame.Angles(0, 0, roll * share)
	camera.CFrame = rolled
end

function FlightController.start()
	buildHud()

	if player.Character then
		bindCharacter(player.Character)
	end
	player.CharacterAdded:Connect(bindCharacter)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == FlightConfig.ToggleKey then
			toggleFlight()
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		updateFlight(dt)
		restoreCamera(dt)
	end)

	RunService:BindToRenderStep("SkylineCameraRoll", Enum.RenderPriority.Camera.Value + 1, applyCameraRoll)

	Net.on(Net.Events.Toast, function(message: string, tone: string)
		if tone == "error" then
			local gui = hud
			if gui then
				local card = gui:FindFirstChild("FlightCard")
				if card and card:IsA("Frame") then
					local stroke = card:FindFirstChildOfClass("UIStroke")
					if stroke then
						stroke.Color = Color3.fromRGB(255, 110, 100)
						task.delay(0.6, function()
							if stroke.Parent then
								stroke.Color = Color3.fromRGB(120, 210, 255)
							end
						end)
					end
				end
			end
		end
	end)
end

return FlightController
