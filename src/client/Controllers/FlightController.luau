--!strict
-- Client flight controller.
--
-- The character is driven with a LinearVelocity + AlignOrientation pair instead
-- of teleporting the root part every frame. That keeps Roblox's character
-- physics and collision intact while still giving the player direct control of
-- direction and speed.
--
-- Controls while flying
--   F            toggle flight
--   Mouse        steer (the mouse is locked to the centre, shift-lock style)
--   W            fly toward where the camera looks, up to 120 mph
--   S            move back, or brake when already fast
--   A, D         strafe, until 100 mph
--   Space        hold to charge, release to launch
--   V            call a massive asteroid down on the point you are looking at
--
-- Below 100 mph a charge has a notch: releasing there dashes to 150 mph, and
-- holding to full breaks it into a 300 mph sonic boom. From 100 mph a full
-- charge boosts to 300 mph, and a second one from 270 mph or more to 600 mph.
-- A boosted speed holds while W is held and decays slowly without it.
--
-- The server grants flight, caps speed, and restores ground movement on landing.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FlightConfig = require(Shared:WaitForChild("Config"):WaitForChild("FlightConfig"))
local DestructionConfig = require(Shared:WaitForChild("Config"):WaitForChild("DestructionConfig"))
local CityConfig = require(Shared:WaitForChild("Config"):WaitForChild("CityConfig"))
local FlightMath = require(Shared:WaitForChild("Utils"):WaitForChild("FlightMath"))
local BodyMath = require(Shared:WaitForChild("Utils"):WaitForChild("BodyMath"))
local BodyPoses = require(Shared:WaitForChild("Config"):WaitForChild("BodyPoses"))
local Net = require(Shared:WaitForChild("Net"))
local FlightBody = require(script.Parent:WaitForChild("FlightBody"))
local FlightVfx = require(script.Parent:WaitForChild("FlightVfx"))
local StormSky = require(script.Parent:WaitForChild("StormSky"))
local RealityBreak = require(script.Parent:WaitForChild("RealityBreak"))

local FlightController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local flying = false
local state: FlightBody.State = "Hover"
local speed = 0
local charge = 0
local boomCooldown = 0
local boomFovTime = 0
local flightTime = 0
local travelDirection = Vector3.zero
local groundHolding = false
local groundHoldTime = 0
local launchLiftTime = 0
local launchingFromGround = false
-- Flight only begins when the server grants it; movement stays grounded
-- while the request is pending.
local flightPending = false
-- Monotonic id per flight request; the server tags its grant with it so a
-- stale grant can never consume a newer request's pending state.
local flightRequestSeq = 0
local pendingRequestId = 0
local pendingSince = 0
-- True when the pending request came from a ground charge; the grant then
-- starts the planted charge instead of a normal takeoff.
local pendingFromGround = false
-- True when the pending request came from F: the grant starts with the jump
-- takeoff and the blast cluster.
local pendingJump = false
-- Set by releaseCharge so the pitched launch direction survives the release
-- frame; camera steering resumes on the next frame.
local steerLock = false
-- A FlightBody recovering from a landing. Kept so it can be destroyed before
-- a new attach instead of both writing the same joints.
local recoveringBody: FlightBody.Handle? = nil
local takeoffAssistActive = false
-- Local cooldown for the V asteroid skill. The server enforces its own copy.
local asteroidCooldown = 0
-- Short debounce while an asteroid request is in flight; the full cooldown
-- starts only when the server accepts.
local asteroidPending = false
-- Successful casts this session, shown in the HUD skill counter.
local asteroidCasts = 0
-- Local cooldown for the C lightning skill. The server enforces its own copy.
local lightningCooldown = 0
-- Short debounce while a lightning request is in flight.
local lightningPending = false
-- Successful lightning casts this session, shown in the HUD skill counter.
local lightningCasts = 0
-- X skill: reality break. Local cooldown, debounce, cast count and the active
-- movement state.
local realityCooldown = 0
local realityPending = false
local realityCasts = 0
local realityActive = false
local realityPath: { Vector3 } = {}
local realitySegment = 1
local realitySegmentTime = 0
local realityGhostTime = 0
local realityLastGhost: Vector3? = nil
-- Bumped whenever a dash starts or ends. A delayed safety timeout checks this
-- token so an old dash can never clear a newer one.
local realityToken = 0
-- The X body timeline: seconds since the cast, the dash's path time, and
-- whether the timeline still runs (it outlasts the dash by the recovery).
local realityClock = 0
local realityDashTime = 0
local realityLive = false
-- The body the X skill drives on the ground. In flight the flight body does it.
local realityBody: FlightBody.Handle? = nil
-- Where the dash should put a grounded caster back if the final ground probe
-- finds nothing. It is the standing position at cast time.
local realityReturn: Vector3? = nil
-- Shift lock: a dedicated third-person orbit that follows the avatar. The
-- mouse turns yaw and pitch, and the camera is rebuilt around the body every
-- frame, so it never parks in one place. While it is on the default camera is
-- Scriptable, which keeps the two from fighting over the view.
local shiftYaw = 0
local shiftPitch = 0
local shiftDistance = FlightConfig.ShiftLockDistance
local shiftRayParams = RaycastParams.new()
shiftRayParams.FilterType = Enum.RaycastFilterType.Exclude
shiftRayParams.IgnoreWater = true
local shiftLock = false

-- The launch ramp of the current dash.
local dashStartSpeed = 0
local dashTargetSpeed = 0
local dashRampTime = 0
local dashElapsed = 0
local boomPending = false
-- Which boom the current dash is, 1 or 2, for the view punch.
local boomStage = 1
local boomStreak = 0
local boomFovPunch = 0

-- Walking sideways and backwards while slow.
local lateralVelocity = Vector3.zero
-- The charge has passed its notch this hold.
local notchBroken = false
-- Camera bank into a turn, degrees.
local cameraRoll = 0
-- Impact shake from a nearby building collapse, in studs.
local crashShake = 0
-- Crash recovery: landing checks pause, and the body follows a bounce
-- velocity for a moment so a collision does not end flight.
local crashGrace = 0
local crashBounceTime = 0
local crashBounceVelocity = Vector3.zero
-- Drives the Crash body pose, 0 to 1, and fades out over CrashPoseDuration.
local crashPose = 0
-- F takeoff: a crouch, a legs-out leap, then a tucked pose with a blast
-- behind.
local jumpPose = 0
local jumpExtendPose = 0
-- Planted crouch before the leap. While takeoffHoldTime is above zero the body
-- stays on the ground and only then launches.
local jumpCrouchPose = 0
local takeoffHoldTime = 0
local jumpBoostTime = 0

-- Measured motion, smoothed, for the body and the effects.
local previousVelocity = Vector3.zero
local smoothedAccel = Vector3.zero
local previousYaw = 0
local yawRate = 0

local humanoid: Humanoid? = nil
local root: BasePart? = nil
local velocityConstraint: LinearVelocity? = nil
local orientationConstraint: AlignOrientation? = nil
local flightFolder: Folder? = nil
local body: FlightBody.Handle? = nil
local vfx: FlightVfx.Handle? = nil
-- Kept after landing so its shake can finish once flight has ended.
local landingShake: FlightVfx.Handle? = nil

-- HUD -----------------------------------------------------------------------

local CYAN = Color3.fromRGB(120, 210, 255)
local ORANGE = Color3.fromRGB(255, 170, 90)
local ENHANCED = Color3.fromRGB(255, 96, 64)
local MUTED = Color3.fromRGB(140, 170, 190)
local WHITE = Color3.fromRGB(235, 248, 255)

local hud: ScreenGui? = nil
local speedLabel: TextLabel? = nil
local modeLabel: TextLabel? = nil
local promptLabel: TextLabel? = nil
local toastLabel: TextLabel? = nil
local chargeBar: Frame? = nil
local chargeFill: Frame? = nil
local notchMarker: Frame? = nil
local stagePips: { Frame } = {}
local skillLabel: TextLabel? = nil
local lightningLabel: TextLabel? = nil
local realityLabel: TextLabel? = nil
local boomLabel: TextLabel? = nil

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
	stroke.Color = CYAN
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
	unit.TextColor3 = MUTED
	unit.Text = "MILES / HOUR"
	unit.Parent = card

	local mode = Instance.new("TextLabel")
	mode.Name = "Mode"
	mode.BackgroundTransparency = 1
	mode.AnchorPoint = Vector2.new(1, 0)
	mode.Position = UDim2.new(1, -18, 0, 16)
	mode.Size = UDim2.fromOffset(130, 26)
	mode.Font = Enum.Font.GothamBold
	mode.TextSize = 16
	mode.TextXAlignment = Enum.TextXAlignment.Right
	mode.TextColor3 = CYAN
	mode.Text = "HOVER"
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
	hint.Text = "HOLD SPACE"
	hint.Parent = card

	-- Charge bar and sonic boom readout sit above the card and share its
	-- visibility.
	local bar = Instance.new("Frame")
	bar.Name = "ChargeBar"
	bar.Position = UDim2.new(0, 0, 0, -14)
	bar.Size = UDim2.new(1, 0, 0, 6)
	bar.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	bar.BackgroundTransparency = 0.3
	bar.BorderSizePixel = 0
	bar.Visible = false
	bar.Parent = card

	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(1, 0)
	barCorner.Parent = bar

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = CYAN
	fill.BorderSizePixel = 0
	fill.Parent = bar

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	-- The notch below 100 mph: release here for the 150 mph dash.
	local notch = Instance.new("Frame")
	notch.Name = "Notch"
	notch.AnchorPoint = Vector2.new(0.5, 0.5)
	notch.Position = UDim2.new(FlightConfig.NotchCharge, 0, 0.5, 0)
	notch.Size = UDim2.fromOffset(3, 14)
	notch.BackgroundColor3 = Color3.fromRGB(235, 248, 255)
	notch.BorderSizePixel = 0
	notch.Visible = false
	notch.ZIndex = 3
	notch.Parent = bar

	local boom = Instance.new("TextLabel")
	boom.Name = "SonicBoom"
	boom.BackgroundTransparency = 1
	boom.Position = UDim2.new(0, 0, 0, -38)
	boom.Size = UDim2.new(1, 0, 0, 18)
	boom.Font = Enum.Font.GothamBold
	boom.TextSize = 13
	boom.TextStrokeTransparency = 0.6
	boom.TextColor3 = ORANGE
	boom.Text = "SONIC BOOM READY"
	boom.Parent = card

	-- Three pips for the arm stages: arms back, one arm forward, both forward.
	local pipRow = Instance.new("Frame")
	pipRow.Name = "Stages"
	pipRow.BackgroundTransparency = 1
	pipRow.AnchorPoint = Vector2.new(1, 0)
	pipRow.Position = UDim2.new(1, 0, 0, -36)
	pipRow.Size = UDim2.fromOffset(52, 14)
	pipRow.Parent = card

	local pipLayout = Instance.new("UIListLayout")
	pipLayout.FillDirection = Enum.FillDirection.Horizontal
	pipLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	pipLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	pipLayout.Padding = UDim.new(0, 6)
	pipLayout.Parent = pipRow

	local pips: { Frame } = {}
	for index = 1, 3 do
		local pip = Instance.new("Frame")
		pip.Name = "Stage" .. index
		pip.Size = UDim2.fromOffset(10, 10)
		pip.BackgroundColor3 = MUTED
		pip.BackgroundTransparency = 0.5
		pip.BorderSizePixel = 0
		pip.LayoutOrder = index
		pip.Parent = pipRow
		local pipCorner = Instance.new("UICorner")
		pipCorner.CornerRadius = UDim.new(1, 0)
		pipCorner.Parent = pip
		table.insert(pips, pip)
	end

	local prompt = Instance.new("TextLabel")
	prompt.Name = "Prompt"
	prompt.AnchorPoint = Vector2.new(0.5, 1)
	prompt.Position = UDim2.new(0.5, 0, 1, -122)
	prompt.Size = UDim2.fromOffset(560, 24)
	prompt.BackgroundTransparency = 1
	prompt.Font = Enum.Font.GothamMedium
	prompt.TextSize = 14
	prompt.TextColor3 = Color3.fromRGB(228, 240, 250)
	prompt.TextStrokeTransparency = 0.6
	prompt.Text = "HOLD  SPACE  TO LAUNCH     •     F  TO FLY     •     V  ASTEROID     •     C  LIGHTNING     •     X  REALITY BREAK     •     SHIFT  LOCK"
	prompt.Parent = gui

	-- Standalone message line: toasts stay visible outside flight, above the
	-- flight card and where the takeoff prompt used to sit.
	local toast = Instance.new("TextLabel")
	toast.Name = "Toast"
	toast.AnchorPoint = Vector2.new(0.5, 1)
	toast.Position = UDim2.new(0.5, 0, 1, -150)
	toast.Size = UDim2.fromOffset(460, 22)
	toast.BackgroundTransparency = 1
	toast.Font = Enum.Font.GothamMedium
	toast.TextSize = 14
	toast.TextColor3 = WHITE
	toast.TextStrokeTransparency = 0.6
	toast.Text = ""
	toast.Parent = gui

	local skill = Instance.new("TextLabel")
	skill.Name = "SkillCounter"
	skill.AnchorPoint = Vector2.new(1, 0)
	skill.Position = UDim2.new(1, -18, 0, 16)
	skill.Size = UDim2.fromOffset(330, 40)
	skill.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	skill.BackgroundTransparency = 0.25
	skill.BorderSizePixel = 0
	skill.Font = Enum.Font.GothamBold
	skill.TextSize = 14
	skill.TextXAlignment = Enum.TextXAlignment.Center
	skill.TextYAlignment = Enum.TextYAlignment.Center
	skill.TextColor3 = ORANGE
	skill.Text = "V  ASTEROID       0 CASTS  ·  READY"
	skill.Parent = gui
	local skillCorner = Instance.new("UICorner")
	skillCorner.CornerRadius = UDim.new(0, 10)
	skillCorner.Parent = skill
	local skillStroke = Instance.new("UIStroke")
	skillStroke.Color = ORANGE
	skillStroke.Transparency = 0.5
	skillStroke.Thickness = 1.5
	skillStroke.Parent = skill
	skillLabel = skill

	-- The lightning skill gets its own row so both cooldowns are readable at a
	-- glance without one hiding the other.
	local lightning = skill:Clone()
	lightning.Name = "LightningCounter"
	lightning.Position = UDim2.new(1, -18, 0, 62)
	lightning.Text = "C  LIGHTNING      0 CASTS  ·  READY"
	lightning.TextColor3 = CYAN
	local lightningStroke = lightning:FindFirstChildOfClass("UIStroke")
	if lightningStroke then
		lightningStroke.Color = CYAN
	end
	lightning.Parent = gui
	lightningLabel = lightning

	-- The reality break gets a third row.
	local reality = skill:Clone()
	reality.Name = "RealityCounter"
	reality.Position = UDim2.new(1, -18, 0, 100)
	reality.Text = "X  REALITY BREAK      0 CASTS  ·  READY"
	reality.TextColor3 = Color3.fromRGB(255, 236, 160)
	local realityStroke = reality:FindFirstChildOfClass("UIStroke")
	if realityStroke then
		realityStroke.Color = Color3.fromRGB(255, 236, 160)
	end
	reality.Parent = gui
	realityLabel = reality

	-- Reset lives in the top-right corner, clear of the flight card and the
	-- Roblox menu. R does the same thing for keyboard players.
	local reset = Instance.new("TextButton")
	reset.Name = "ResetCity"
	reset.AnchorPoint = Vector2.new(0, 1)
	reset.Position = UDim2.new(0, 24, 1, -120)
	reset.Size = UDim2.fromOffset(140, 38)
	reset.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	reset.BackgroundTransparency = 0.15
	reset.BorderSizePixel = 0
	reset.AutoButtonColor = true
	reset.Font = Enum.Font.GothamBold
	reset.TextSize = 13
	reset.TextColor3 = WHITE
	reset.Text = "RESET CITY"
	reset.Parent = gui

	local resetCorner = Instance.new("UICorner")
	resetCorner.CornerRadius = UDim.new(0, 10)
	resetCorner.Parent = reset

	local resetStroke = Instance.new("UIStroke")
	resetStroke.Color = CYAN
	resetStroke.Transparency = 0.45
	resetStroke.Thickness = 1.5
	resetStroke.Parent = reset

	local resetClickAt = 0
	local function requestReset()
		local now = os.clock()
		if now - resetClickAt < 1 then
			return
		end
		resetClickAt = now
		Net.fireServer(Net.Events.ResetCityRequest)
	end
	reset.Activated:Connect(requestReset)
	reset.MouseButton1Click:Connect(requestReset)

	hud = gui
	speedLabel = speedText
	modeLabel = mode
	promptLabel = prompt
	toastLabel = toast
	chargeBar = bar
	chargeFill = fill
	notchMarker = notch
	stagePips = pips
	boomLabel = boom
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

local MODE_TEXT = {
	Hover = "HOVER",
	Fly = "CRUISE",
	Charge = "CHARGING",
	Dash = "DASH",
}

local function updateHud()
	if speedLabel and root then
		-- The readout shows the measured speed, which matches what the player
		-- sees even while the takeoff assist or a collision changes it.
		speedLabel.Text = string.format("%d", math.floor(FlightMath.mph(root.AssemblyLinearVelocity.Magnitude, FlightConfig)))
	end
	if modeLabel then
		modeLabel.Text = MODE_TEXT[state]
		modeLabel.TextColor3 = if state == "Dash" or state == "Charge" then ORANGE else CYAN
	end

	local boomReady = boomCooldown <= 0
	local belowFast = speed < FlightConfig.FastSpeed
	if chargeBar and chargeFill then
		chargeBar.Visible = state == "Charge"
		chargeFill.Size = UDim2.fromScale(charge, 1)
		if charge >= 1 and boomReady then
			chargeFill.BackgroundColor3 = ORANGE
		elseif not belowFast and not boomReady then
			chargeFill.BackgroundColor3 = MUTED
		elseif belowFast and charge >= FlightConfig.NotchCharge then
			chargeFill.BackgroundColor3 = WHITE
		else
			chargeFill.BackgroundColor3 = CYAN
		end
	end
	if notchMarker then
		notchMarker.Visible = belowFast
	end
	if #stagePips == 3 then
		local _, oneForward, bothForward = FlightMath.stageWeights(speed, FlightConfig)
		local lit = { speed >= FlightConfig.FastSpeed, oneForward >= 0.5, bothForward >= 0.5 }
		for index, pip in stagePips do
			pip.BackgroundColor3 = if lit[index] then CYAN else MUTED
			pip.BackgroundTransparency = if lit[index] then 0 else 0.5
		end
	end
	if boomLabel then
		local enhancedReady = boomReady and boomStreak >= FlightConfig.BoomStreakToEnhance
		boomLabel.Text = if not boomReady
			then string.format("SONIC BOOM %.1fs", boomCooldown)
			elseif enhancedReady then "ENHANCED BOOM READY"
			else "SONIC BOOM READY"
		boomLabel.TextColor3 = if enhancedReady then ENHANCED elseif boomReady then ORANGE else MUTED
	end
end

local function updateSkillHud()
	if not skillLabel then
		return
	end
	local casts = if asteroidCasts == 1 then "1 CAST" else string.format("%d CASTS", asteroidCasts)
	if asteroidCooldown > 0 then
		skillLabel.Text = string.format("V  ASTEROID       %s  ·  %.1fs", casts, asteroidCooldown)
		skillLabel.TextColor3 = MUTED
	else
		skillLabel.Text = string.format("V  ASTEROID       %s  ·  READY", casts)
		skillLabel.TextColor3 = ORANGE
	end
	if not lightningLabel then
		return
	end
	local bolts = if lightningCasts == 1 then "1 STORM" else string.format("%d STORMS", lightningCasts)
	if lightningCooldown > 0 then
		lightningLabel.Text = string.format("C  LIGHTNING      %s  ·  %.1fs", bolts, lightningCooldown)
		lightningLabel.TextColor3 = MUTED
	else
		lightningLabel.Text = string.format("C  LIGHTNING      %s  ·  READY", bolts)
		lightningLabel.TextColor3 = CYAN
	end
	if not realityLabel then
		return
	end
	local breaks = if realityCasts == 1 then "1 BREAK" else string.format("%d BREAKS", realityCasts)
	if realityActive then
		realityLabel.Text = "X  REALITY BREAK      ACTIVE"
		realityLabel.TextColor3 = Color3.fromRGB(255, 236, 160)
	elseif realityCooldown > 0 then
		realityLabel.Text = string.format("X  REALITY BREAK      %s  ·  %.1fs", breaks, realityCooldown)
		realityLabel.TextColor3 = MUTED
	else
		realityLabel.Text = string.format("X  REALITY BREAK      %s  ·  READY", breaks)
		realityLabel.TextColor3 = Color3.fromRGB(255, 236, 160)
	end
end

-- Rig -----------------------------------------------------------------------

local function buildFlightRig(character: Model, characterRoot: BasePart)
	local folder = Instance.new("Folder")
	folder.Name = "FlightRig"
	folder.Parent = character
	flightFolder = folder

	local attachment = Instance.new("Attachment")
	attachment.Name = "FlightAttachment"
	attachment.Parent = characterRoot

	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "FlightVelocity"
	velocity.Attachment0 = attachment
	velocity.MaxForce = math.huge
	velocity.VectorVelocity = Vector3.zero
	velocity.Parent = folder

	local orientation = Instance.new("AlignOrientation")
	orientation.Name = "FlightOrientation"
	orientation.Attachment0 = attachment
	orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orientation.RigidityEnabled = false
	orientation.MaxTorque = 400000
	orientation.Responsiveness = FlightConfig.TurnResponsiveness
	orientation.Parent = folder

	velocityConstraint = velocity
	orientationConstraint = orientation
end

local function destroyRig()
	if flightFolder then
		flightFolder:Destroy()
		flightFolder = nil
	end
	if root then
		local attachment = root:FindFirstChild("FlightAttachment")
		if attachment then
			attachment:Destroy()
		end
	end
	if vfx then
		vfx.destroy()
		vfx = nil
	end
	velocityConstraint = nil
	orientationConstraint = nil
end

-- The mouse is locked to the centre and the camera shifted right, like
-- Roblox's shift lock, so moving the mouse turns the camera and the flight
-- direction with it.
local function setMouseLock(locked: boolean)
	UserInputService.MouseBehavior = if locked then Enum.MouseBehavior.LockCenter else Enum.MouseBehavior.Default
	if humanoid then
		humanoid.CameraOffset = if locked then FlightConfig.CameraOffset else Vector3.zero
	end
end

-- Shift lock. The camera orbits the body at a fixed distance: the mouse turns
-- yaw and pitch, and the orbit position is rebuilt from the avatar every frame
-- so the view tracks the player instead of staying at the point where the mode
-- was toggled.
local function beginShiftCamera(): boolean
	if not camera or not root then
		return false
	end
	local look = camera.CFrame.LookVector
	shiftYaw = math.atan2(-look.X, -look.Z)
	shiftPitch = math.clamp(
		math.asin(math.clamp(look.Y, -1, 1)),
		FlightConfig.ShiftLockPitchMin,
		FlightConfig.ShiftLockPitchMax
	)
	shiftDistance = FlightConfig.ShiftLockDistance
	shiftRayParams.FilterDescendantsInstances = if player.Character then { player.Character } else {}
	camera.CameraType = Enum.CameraType.Scriptable
	return true
end

-- A short local message in the same line the server toasts use, so toggling a
-- mode has visible feedback without a round trip.
local function flashToast(message: string)
	if not toastLabel or not toastLabel.Parent then
		return
	end
	toastLabel.Text = message
	task.delay(2, function()
		if toastLabel and toastLabel.Text == message then
			toastLabel.Text = ""
		end
	end)
end

local function setShiftLock(enabled: boolean, silent: boolean?)
	if enabled then
		if shiftLock then
			return
		end
		shiftLock = beginShiftCamera()
		if not silent then
			flashToast(if shiftLock then "SHIFT LOCK ON" else "SHIFT LOCK UNAVAILABLE")
		end
	else
		if not shiftLock then
			return
		end
		shiftLock = false
		shiftRayParams.FilterDescendantsInstances = {}
		if camera then
			camera.CameraType = Enum.CameraType.Custom
		end
		-- The orbit owns the locked mouse; hand it back when the mode ends
		-- outside flight (flight re-locks it every frame anyway).
		if not flying then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		if not silent then
			flashToast("SHIFT LOCK OFF")
		end
	end
end

local function updateShiftCamera()
	if not shiftLock or not camera or not root then
		return
	end
	local focus = root.Position + Vector3.new(0, FlightConfig.ShiftLockFocusHeight, 0)
	local cosPitch = math.cos(shiftPitch)
	local look = Vector3.new(
		-math.sin(shiftYaw) * cosPitch,
		math.sin(shiftPitch),
		-math.cos(shiftYaw) * cosPitch
	)
	local desired = focus - look * shiftDistance

	-- Keep the camera out of walls and the ground. Effect parts are
	-- CanQuery false, so only real world geometry stops the ray.
	local hit = workspace:Raycast(focus, desired - focus, shiftRayParams)
	if hit then
		desired = hit.Position + hit.Normal * 0.6
	end
	-- A wall right next to the focus could collapse the offset to zero, and
	-- CFrame.lookAt rejects two identical points. Fall back to a short offset
	-- along the same look direction.
	if (desired - focus).Magnitude < 0.5 then
		desired = focus - look * 0.5
	end

	camera.CFrame = CFrame.lookAt(desired, focus)
	camera.Focus = CFrame.new(focus)
end

-- State ---------------------------------------------------------------------

-- The camera's heading on the horizontal plane. Falls back to the character's
-- facing when the camera looks straight up or down.
local function cameraHeading(characterRoot: BasePart): Vector3
	local look = camera.CFrame.LookVector
	local heading = Vector3.new(look.X, 0, look.Z)
	if heading.Magnitude < 0.001 then
		return characterRoot.CFrame.LookVector
	end
	return heading.Unit
end

-- Heading angle about the vertical axis. Positive turns to the left, the same
-- way a positive Y rotation does.
local function headingYaw(heading: Vector3): number
	return math.atan2(-heading.X, -heading.Z)
end

local function setState(newState: FlightBody.State)
	if newState == state then
		return
	end
	if state == "Dash" then
		Net.fireServer(Net.Events.BoostRequest, false)
	elseif newState == "Dash" then
		Net.fireServer(Net.Events.BoostRequest, true)
	end
	state = newState
end

type Ground = { altitude: number, position: Vector3?, color: Color3 }

-- What is below the body: height of the feet above it, the hit point, and
-- its colour (dust takes the colour of the ground it comes from).
local function probeGround(characterRoot: BasePart, characterHumanoid: Humanoid): Ground
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	params.IgnoreWater = true
	params.RespectCanCollide = true

	local feetDrop = characterHumanoid.HipHeight + characterRoot.Size.Y / 2
	local reach = feetDrop + FlightConfig.GroundProbeDistance
	local hit = workspace:Raycast(characterRoot.Position, Vector3.new(0, -reach, 0), params)
	if not hit then
		return { altitude = math.huge, position = nil, color = Color3.new(0.5, 0.5, 0.5) }
	end
	local color = Color3.new(0.5, 0.5, 0.5)
	if hit.Instance:IsA("Terrain") then
		color = workspace.Terrain:GetMaterialColor(hit.Material)
	elseif hit.Instance:IsA("BasePart") then
		color = hit.Instance.Color
	end
	return {
		altitude = characterRoot.Position.Y - hit.Position.Y - feetDrop,
		position = hit.Position,
		color = color,
	}
end

-- Flight --------------------------------------------------------------------

-- Puts the humanoid back into a normal grounded state after a grounded X body.
local function restoreRealityHumanoid()
	if not humanoid then
		return
	end
	humanoid.AutoRotate = true
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
	-- The body disables Animate while it drives the joints. Hand it back here
	-- as well, so a body that fails to destroy cannot leave a bind pose.
	local character = player.Character
	local animate = character and character:FindFirstChild("Animate")
	if animate and animate:IsA("BaseScript") then
		animate.Disabled = false
	end
end

-- Drops the grounded X body at once. Its joints and default animations go
-- back to the character straight away.
local function dropRealityBody()
	if realityBody then
		realityBody.destroy()
		realityBody = nil
		restoreRealityHumanoid()
	end
end

-- fromGround starts a charge on the spot instead of a forward takeoff kick.
local function startFlight(fromGround: boolean, jump: boolean?)
	if recoveringBody then
		-- The recovering body still writes the same joints; end it before a
		-- new one attaches.
		recoveringBody.destroy()
		recoveringBody = nil
	end
	-- A grounded X body writes the same joints too; a flight body takes over.
	dropRealityBody()
	if flying then
		return
	end
	if not humanoid or not root then
		return
	end
	if humanoid.Health <= 0 then
		return
	end

	local character = root.Parent :: Model
	buildFlightRig(character, root)
	local flightBody = FlightBody.attach(character)
	if not fromGround then
		flightBody.takeoff()
	end
	body = flightBody
	vfx = FlightVfx.attach(character, root, FlightConfig.Vfx)
	landingShake = nil

	flying = true
	state = "Hover"
	speed = 0
	charge = 0
	lateralVelocity = Vector3.zero
	notchBroken = false
	cameraRoll = 0
	flightTime = 0
	crashGrace = 0
	crashBounceTime = 0
	crashBounceVelocity = Vector3.zero
	crashPose = 0
	jumpPose = 0
	jumpExtendPose = 0
	jumpCrouchPose = 0
	takeoffHoldTime = 0
	jumpBoostTime = 0
	dashElapsed = 0
	boomPending = false
	-- A boom punch from the previous flight must not resume here.
	boomFovTime = 0
	boomFovPunch = 0
	steerLock = false
	takeoffAssistActive = not fromGround and not jump
	hideTakeoffPrompt()

	-- The default camera looks down at the character, and W flies where the
	-- camera looks. Levelling it at takeoff keeps the first push on W from
	-- diving straight back into the ground. Roblox's camera keeps the new
	-- angle because it rotates from the current camera CFrame each frame.
	local cameraLook = camera.CFrame.LookVector
	local levelLook = Vector3.new(cameraLook.X, 0, cameraLook.Z)
	if levelLook.Magnitude > 0.001 then
		local cameraPosition = camera.CFrame.Position
		camera.CFrame = CFrame.lookAt(cameraPosition, cameraPosition + levelLook)
	end
	travelDirection = camera.CFrame.LookVector
	previousVelocity = root.AssemblyLinearVelocity
	smoothedAccel = Vector3.zero
	previousYaw = headingYaw(cameraHeading(root))
	yawRate = 0

	humanoid.AutoRotate = false
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	-- A body tipped flat for flight looks "fallen over" to the Humanoid state
	-- machine, which then ragdolls the character and fights the flight
	-- velocity. Flight drives the body itself, so those states stay off.
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	setMouseLock(true)

	-- F takeoff: plant, crouch, then leap. The hold keeps the body on the
	-- ground for the crouch and updateFlight launches it and fires the blast.
	if jump then
		jumpCrouchPose = 1
		jumpPose = 0
		jumpExtendPose = 0
		takeoffHoldTime = FlightConfig.TakeoffJumpCrouchDuration
		jumpBoostTime = 0
		root.AssemblyLinearVelocity = Vector3.zero
	elseif fromGround then
		-- A small upward kick so takeoff reads as a launch rather than a float.
		root.AssemblyLinearVelocity = Vector3.zero
	else
		root.AssemblyLinearVelocity = travelDirection * FlightConfig.LaunchForward + Vector3.new(0, FlightConfig.LaunchUp, 0)
	end

	Net.fireServer(Net.Events.FlightRequest, true)
	setHudVisible(true)
end

local function stopFlight(landed: boolean)
	if not flying then
		return
	end

	-- How hard the body comes down, read before the momentum is dropped.
	local impactVelocity = if root then root.AssemblyLinearVelocity else Vector3.zero
	local impactSpeed = math.max(0, -impactVelocity.Y)

	-- A hard landing is reported to the server so it can blow a ground crater.
	-- The server re-checks the speed and proximity before it accepts this.
	if
		landed
		and root
		and impactSpeed >= DestructionConfig.GroundCrashDownSpeed
		and impactVelocity.Magnitude >= DestructionConfig.GroundCrashSpeed
	then
		Net.fireServer(Net.Events.GroundCrashRequest, root.Position, impactVelocity)
	end

	setState("Hover")
	flying = false
	speed = 0
	charge = 0
	lateralVelocity = Vector3.zero
	notchBroken = false
	groundHolding = false
	groundHoldTime = 0
	launchLiftTime = 0
	launchingFromGround = false
	takeoffAssistActive = false
	boomPending = false
	crashGrace = 0
	crashBounceTime = 0
	crashBounceVelocity = Vector3.zero
	crashPose = 0
	jumpPose = 0
	jumpExtendPose = 0
	jumpCrouchPose = 0
	takeoffHoldTime = 0
	jumpBoostTime = 0
	realityActive = false
	realityLive = false
	realityToken += 1
	realityPath = {}
	realitySegment = 1
	realitySegmentTime = 0
	realityGhostTime = 0
	realityLastGhost = nil
	RealityBreak.stop()

	if humanoid then
		humanoid.AutoRotate = true
	end
	setMouseLock(false)

	-- Flying tips the body flat and can end in a fast dive. Stand the body
	-- back up and drop the momentum before the constraints go, or the
	-- character hits the ground and falls over.
	if root then
		local position = root.Position
		-- A fast descent can carry the body below the ground within the last
		-- frame. On touchdown the feet are on the ground, so the body is put
		-- at standing height above the point it landed on.
		local ground = if landed and humanoid then probeGround(root, humanoid) else nil
		local groundPosition = ground and ground.position
		if humanoid and groundPosition then
			local standHeight = humanoid.HipHeight + root.Size.Y / 2
			position = Vector3.new(position.X, groundPosition.Y + standHeight, position.Z)
		end
		root.CFrame = CFrame.lookAt(position, position + cameraHeading(root))
		root.AssemblyAngularVelocity = Vector3.zero
		root.AssemblyLinearVelocity = Vector3.zero
	end
	if humanoid then
		-- Re-enabled once the body is upright, or the state machine reads the
		-- still-tipped body as a fall.
		humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
	end

	-- A landing hands the body over to its own recovery (crouch, then stand)
	-- and throws the landing dust. Any other end of flight releases the body
	-- at once.
	if body then
		if landed then
			body.land(impactSpeed)
			-- The body owns its own recovery; keep the handle so a new flight
			-- can destroy it before attaching another one.
			recoveringBody = body
		else
			body.destroy()
		end
		body = nil
	end
	if vfx and landed then
		vfx.land(impactSpeed)
	end
	landingShake = vfx

	destroyRig()
	Net.fireServer(Net.Events.FlightRequest, false)
	setHudVisible(false)

	if landed and humanoid and root then
		humanoid:ChangeState(Enum.HumanoidStateType.Landed)
	end
end

-- The server owns flight permission: send the request and stay grounded
-- until the FlightState grant arrives.
local function requestFlight(fromGround: boolean?, jump: boolean?)
	if flying or flightPending then
		return
	end
	if not humanoid or not root then
		return
	end
	if humanoid.Health <= 0 then
		return
	end
	flightPending = true
	pendingFromGround = fromGround == true
	pendingJump = jump == true
	pendingSince = os.clock()
	flightRequestSeq += 1
	pendingRequestId = flightRequestSeq
	Net.fireServer(Net.Events.FlightRequest, true, pendingRequestId)
end

-- Drop a pending request and release any server state it may still earn, so
-- a late grant cannot leave WalkSpeed at zero on a grounded client.
local function cancelPendingFlight()
	if not flightPending then
		return
	end
	flightPending = false
	pendingFromGround = false
	pendingJump = false
	Net.fireServer(Net.Events.FlightRequest, false, pendingRequestId)
end

local function toggleFlight()
	if flying then
		stopFlight(false)
	elseif flightPending then
		-- Cancel before the server grants anything.
		cancelPendingFlight()
	else
		requestFlight(nil, true)
	end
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
	-- A replacement may have spawned during the waits above.
	if character ~= (player.Character :: Model) then
		return
	end

	-- A respawn mid-flight leaves the old rig and mouse lock behind.
	stopFlight(false)
	-- A Scriptable orbit camera must not survive the character it followed.
	setShiftLock(false, true)
	if recoveringBody then
		recoveringBody.destroy()
		recoveringBody = nil
	end
	flightPending = false
	pendingFromGround = false
	pendingJump = false
	steerLock = false
	realityActive = false
	realityLive = false
	realityToken += 1
	realityPath = {}
	realitySegment = 1
	realitySegmentTime = 0
	realityGhostTime = 0
	realityLastGhost = nil
	RealityBreak.stop()
	dropRealityBody()

	humanoid = newHumanoid
	root = newRoot
	setHudVisible(false)

	newHumanoid.AutoRotate = true
	newHumanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
	newHumanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)

	newHumanoid.Died:Connect(function()
		if not flying then
			-- A grounded X keeps CFrame-driving the body, and stopFlight
			-- returns early when not flying, so cancel the skill here.
			realityActive = false
			realityLive = false
			realityToken += 1
			realityPath = {}
			realitySegment = 1
			realitySegmentTime = 0
			RealityBreak.stop()
			dropRealityBody()
		end
		stopFlight(false)
		setShiftLock(false, true)
	end)
end

-- Landing probe: if the ground is close and the player is descending, land.
local function shouldLand(): boolean
	if not root then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	params.IgnoreWater = true
	params.RespectCanCollide = true

	local hit = workspace:Raycast(root.Position, Vector3.new(0, -FlightConfig.LandProbeDistance, 0), params)
	if not hit then
		return false
	end
	-- Skimming a building at speed is a crash, not a landing. Slow down to
	-- set down on a roof; the server still shatters the building on impact.
	local velocity = root.AssemblyLinearVelocity
	local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
	if horizontal.Magnitude > FlightConfig.LandSpeed then
		local current: Instance? = hit.Instance
		while current do
			if current:IsA("Model") and current:GetAttribute("Building") == true then
				return false
			end
			current = current.Parent
		end
	end

	return velocity.Y < -FlightConfig.LandDescentSpeed
		or (humanoid ~= nil and humanoid:GetState() == Enum.HumanoidStateType.Landed)
end

-- Releasing the charge key either launches a dash or, for a short tap,
-- cancels the charge.
local function releaseCharge(direction: Vector3, ground: Ground)
	local releasedCharge = charge
	local outcome = FlightMath.chargeOutcome(releasedCharge, speed, boomCooldown <= 0, FlightConfig)
	charge = 0
	if not outcome then
		launchingFromGround = false
		setState("Hover")
		return
	end

	-- A launch from the ground climbs into open sky. The camera is pitched up
	-- once so the dash itself carries upward, and a short lift gives it height.
	if launchingFromGround then
		local level = Vector3.new(direction.X, 0, direction.Z)
		if level.Magnitude > 0.001 then
			local pitch = FlightConfig.GroundLaunchPitch
			direction = level.Unit * math.cos(pitch) + Vector3.new(0, math.sin(pitch), 0)
			local position = camera.CFrame.Position
			camera.CFrame = CFrame.lookAt(position, position + direction)
		end
		launchLiftTime = FlightConfig.GroundLaunchLiftTime
	end
	local grounded = launchingFromGround
	launchingFromGround = false

	-- The speed ramps up from where it is. A boom fires in stepSpeed on the
	-- frame the ramp crosses its sound barrier.
	dashStartSpeed = speed
	dashTargetSpeed = outcome.speed
	dashRampTime = outcome.ramp
	dashElapsed = 0
	boomPending = outcome.boom
	boomStage = if outcome.kind == "boomTwo" then 2 else 1
	travelDirection = direction
	setState("Dash")
	if body then
		body.launch(outcome.speed)
	end
	if vfx then
		vfx.launch(direction, outcome.speed, grounded, releasedCharge, ground)
	end
	-- Keep the direction releaseCharge chose (pitched for a ground launch)
	-- for this frame; camera steering resumes on the next one.
	steerLock = true
end

-- Holding the charge key on the ground charges in place and then launches.
-- The delay matches the shortest charge worth launching, so a quick tap stays
-- a normal jump.
local function updateGroundCharge(dt: number)
	if not groundHolding or flying then
		return
	end
	groundHoldTime += dt
	if groundHoldTime < FlightConfig.ChargeTime * FlightConfig.MinCharge then
		return
	end

	groundHolding = false
	-- The request only goes to the server; the planted charge starts on the
	-- grant, never before permission.
	if flightPending then
		return
	end
	-- Walking off a ledge before the charge commits: drop the hold so
	-- releasing Space cannot trigger the manual jump.
	if not humanoid or humanoid.FloorMaterial == Enum.Material.Air then
		groundHoldTime = 0
		return
	end
	requestFlight(true)
end

-- Per-frame flight -----------------------------------------------------------

-- The movement keys held this frame.
type Keys = { forward: boolean, back: boolean, left: boolean, right: boolean, charge: boolean }

local function readKeys(): Keys
	return {
		forward = UserInputService:IsKeyDown(FlightConfig.ForwardKey),
		back = UserInputService:IsKeyDown(FlightConfig.BackKey),
		left = UserInputService:IsKeyDown(FlightConfig.LeftKey),
		right = UserInputService:IsKeyDown(FlightConfig.RightKey),
		charge = UserInputService:IsKeyDown(FlightConfig.ChargeKey),
	}
end

local function updateState(dt: number, lookDirection: Vector3, keys: Keys, ground: Ground)
	if keys.charge then
		if state ~= "Charge" then
			charge = 0
			notchBroken = false
			setState("Charge")
		end
		charge = math.min(1, charge + dt / FlightConfig.ChargeTime)
		-- Past the notch the charge breaks through it, if there is one: only a
		-- charge that started below 100 mph has a notch.
		if not notchBroken and charge >= FlightConfig.NotchCharge and speed < FlightConfig.FastSpeed then
			notchBroken = true
			if vfx then
				vfx.notchBreak(lookDirection)
			end
		end
	elseif state == "Charge" then
		releaseCharge(lookDirection, ground)
	end

	if state == "Dash" and dashElapsed >= dashRampTime then
		setState(if keys.forward then "Fly" else "Hover")
	elseif state == "Hover" or state == "Fly" then
		setState(if keys.forward then "Fly" else "Hover")
	end
end

local function fireSonicBoom(ground: Ground)
	-- The cooldown is spent only once the dash actually crossed the barrier,
	-- so a dash abandoned before the crossing costs nothing.
	boomCooldown = FlightConfig.SonicBoomCooldown
	boomFovTime = FlightConfig.BoomFovDuration
	boomFovPunch = if boomStage == 2 then FlightConfig.BoomFovPunchTwo else FlightConfig.BoomFovPunch
	boomStreak += 1
	local enhanced = boomStreak > FlightConfig.BoomStreakToEnhance
	if enhanced then
		boomStreak = 0
	end
	if root then
		Net.fireServer(Net.Events.SonicBoom, root.Position, travelDirection, boomStage)
	end
	if vfx then
		vfx.sonicBoom(travelDirection, boomStage, ground, enhanced)
	end
end

local function stepSpeed(dt: number, keys: Keys, ground: Ground)
	if state == "Dash" and dashElapsed < dashRampTime then
		local previous = speed
		dashElapsed += dt
		speed = BodyMath.launchRamp(dashStartSpeed, dashTargetSpeed, dashElapsed, dashRampTime)
		local barrier = dashTargetSpeed * FlightConfig.BoomCrossing
		if boomPending and BodyMath.crossed(previous, speed, barrier) then
			boomPending = false
			fireSonicBoom(ground)
		end
		return
	end

	speed = FlightMath.stepForwardSpeed(speed, {
		forward = keys.forward,
		brake = keys.back,
		charging = state == "Charge",
		planted = launchingFromGround,
	}, FlightConfig, dt)
end

-- Walking sideways and backwards below 100 mph. S only moves the body back
-- once it has nearly stopped (BackwardSpeedLimit). Above that it brakes the
-- forward speed, and from 100 mph A and D do nothing.
local function stepLateral(dt: number, keys: Keys, lookDirection: Vector3)
	local target = Vector3.zero
	local free = state ~= "Charge" and state ~= "Dash" and speed < FlightConfig.FastSpeed
	if free then
		local strafe = (if keys.right then 1 else 0) - (if keys.left then 1 else 0)
		local back = if keys.back and not keys.forward and speed < FlightConfig.BackwardSpeedLimit then 1 else 0
		local direction = camera.CFrame.RightVector * strafe - lookDirection * back
		if direction.Magnitude > 1 then
			direction = direction.Unit
		end
		target = direction * FlightConfig.SideSpeed
	end
	lateralVelocity = lateralVelocity:Lerp(target, FlightMath.smoothing(FlightConfig.Acceleration, dt))
end

-- The view widens with speed, and holding a charge zooms it out.
local function targetFov(): number
	local speedFov: number
	if speed <= FlightConfig.BoomSpeedOne then
		local share = BodyMath.smooth(speed / FlightConfig.BoomSpeedOne)
		speedFov = FlightConfig.GroundFov + (FlightConfig.FovAtBoomOne - FlightConfig.GroundFov) * share
	else
		local share = BodyMath.smooth((speed - FlightConfig.BoomSpeedOne) / (FlightConfig.BoomSpeedTwo - FlightConfig.BoomSpeedOne))
		speedFov = FlightConfig.FovAtBoomOne + (FlightConfig.FovAtBoomTwo - FlightConfig.FovAtBoomOne) * share
	end
	if state == "Charge" then
		return math.max(FlightConfig.ChargeFov, speedFov)
	end
	return speedFov
end

-- Leave the dash and hand control back. The client calls this when the path
-- reaches its last point, and the incoming handler arms a timeout in case the
-- path never finishes. Without a guaranteed exit the active flag would pin
-- updateFlight in the dash branch forever, which is what made flight feel dead
-- after X.
local function endRealityBreak()
	if not realityActive then
		return
	end
	realityToken += 1
	realityActive = false
	realityPath = {}
	realitySegment = 1
	realitySegmentTime = 0
	realityGhostTime = 0
	realityLastGhost = nil
	RealityBreak.stop()

	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	if flying and root then
		-- Go through setState so a dash interrupted by reality break tells the
		-- server to drop its boost flag.
		setState("Hover")
		speed = 0
		charge = 0
		notchBroken = false
		launchingFromGround = false
		boomPending = false
		lateralVelocity = Vector3.zero
		travelDirection = cameraHeading(root)
		if humanoid then
			humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	elseif root and humanoid then
		-- On the ground the dash must not leave the avatar in the air. The
		-- body is set on the ground under it, and the humanoid gets its grounded
		-- state back, so no fall track plays once the dash is over.
		local ground = probeGround(root, humanoid)
		local standHeight = humanoid.HipHeight + root.Size.Y / 2
		local position: Vector3? = nil
		if ground.position then
			position = Vector3.new(root.Position.X, ground.position.Y + standHeight, root.Position.Z)
		elseif realityReturn then
			-- No ground under the dash's end, but a grounded cast started on
			-- solid footing. Put the avatar back there instead of dropping it.
			position = realityReturn
		end
		if position then
			root.CFrame = CFrame.lookAt(position, position + cameraHeading(root))
		end
		-- Hand the default animations back now. The X body, if still posing,
		-- writes the joints after the Animator, so it still wins until it ends.
		restoreRealityHumanoid()
		humanoid:ChangeState(
			if position then Enum.HumanoidStateType.Landed else Enum.HumanoidStateType.Freefall
		)
	end
	updateHud()
end

-- The X skill's body timeline: wind-up, dash and recovery. It runs past the
-- dash, so the recovery plays even after the controls are back. The flight
-- body carries it in flight, and a body attached for the skill carries it on
-- the ground.
local function updateReality(dt: number)
	if not realityLive then
		return
	end
	realityClock += dt
	local windUp = DestructionConfig.RealityBreakWindUp
	local exitTime = DestructionConfig.RealityBreakExit
	local enter, dash, exit = BodyMath.realityStages(
		realityClock,
		windUp,
		realityDashTime,
		exitTime,
		DestructionConfig.RealityBreakFade
	)
	local handle = if flying then body else realityBody
	if handle then
		handle.reality({
			enter = enter,
			dash = dash,
			exit = exit,
			zigzag = if realitySegment % 2 == 1 then -1 else 1,
		})
	end

	if realityClock >= windUp + realityDashTime + exitTime then
		realityLive = false
		if not flying and realityBody then
			-- The grounded body settles back to standing, then releases the
			-- default animations. The reference stays until it is destroyed, so
			-- a flight that starts while it settles can still drop it.
			realityBody.finish()
			restoreRealityHumanoid()
			local finishing = realityBody
			task.delay(BodyPoses.Reaction.RealityReleaseMax + 0.4, function()
				if realityBody ~= finishing then
					return
				end
				-- Hard fallback: a body that never settles must still hand the
				-- joints and the default animations back.
				realityBody.destroy()
				realityBody = nil
				restoreRealityHumanoid()
				if humanoid and not flying then
					humanoid:ChangeState(Enum.HumanoidStateType.Running)
				end
			end)
		end
	end
end

local function updateFlight(dt: number)
	if not root or not humanoid then
		return
	end

	-- Roblox can replace CurrentCamera; never steer through a stale one.
	if workspace.CurrentCamera then
		camera = workspace.CurrentCamera
	end

	-- Reality break drives the body itself: a hard zigzag through the path the
	-- server accepted. It works on the ground too, and normal steering, speed
	-- and landing are skipped until it ends.
	if realityActive then
		-- The flight velocity must not carry the body off the path.
		if velocityConstraint then
			velocityConstraint.VectorVelocity = Vector3.zero
		end
		if realityClock < DestructionConfig.RealityBreakWindUp then
			-- Wind-up: the body coils on the spot before the first leg.
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			updateHud()
			return
		end
		if #realityPath >= 2 and realitySegment < #realityPath then
			local from = realityPath[realitySegment]
			local to = realityPath[realitySegment + 1]
			local delta = to - from
			local length = math.max(delta.Magnitude, 1)
			local duration = FlightMath.realitySegmentDuration(
				length,
				DestructionConfig.RealityBreakSpeed,
				DestructionConfig.RealityBreakEase
			)
			realitySegmentTime += dt
			local raw = if duration > 0 then realitySegmentTime / duration else 1
			local t = FlightMath.realityProgress(raw, DestructionConfig.RealityBreakEase)
			local progress = from:Lerp(to, t)
			-- At t == 1 the remaining direction is zero, and lookAt rejects
			-- that. Keep the leg direction on the arrival frame, and guard
			-- against float rounding that can round the lerp onto `to` early.
			local remaining = to - progress
			local look = if t >= 1 or remaining.Magnitude < 1e-3 then delta else remaining
			root.CFrame = CFrame.lookAt(progress, progress + look)
			-- CFrame drives the position; the reported velocity follows the
			-- eased rate so physics does not push ahead of the interpolation.
			local easedSpeed = DestructionConfig.RealityBreakSpeed
			if duration > 0 and raw < 1 then
				easedSpeed *= math.max(raw, 0) ^ math.max(DestructionConfig.RealityBreakEase - 1, 0)
			end
			root.AssemblyLinearVelocity = delta.Unit * easedSpeed
			-- Leave a spark of light and a short trail behind the body.
			realityGhostTime += dt
			if realityGhostTime >= 0.028 then
				FlightVfx.realitySpark(root.Position, realityLastGhost, FlightConfig.Vfx)
				realityLastGhost = root.Position
				realityGhostTime = 0
			end
			if t >= 1 then
				realitySegment += 1
				-- Carry the overshoot so a frame that crosses the corner does
				-- not add a whole frame of extra travel to every leg.
				realitySegmentTime -= duration
			end
		else
			-- The body reached the end of the path. Do not wait on the final
			-- network hit to release the controls.
			endRealityBreak()
		end
		if realityActive then
			camera.FieldOfView = FlightMath.approach(camera.FieldOfView, targetFov() + 14, 18, dt)
			updateHud()
			return
		end
	end

	if not flying then
		return
	end

	flightTime += dt
	crashGrace = math.max(0, crashGrace - dt)
	crashPose = math.max(0, crashPose - dt / FlightConfig.CrashPoseDuration)
	-- The planted crouch holds until takeoffHoldTime runs out, then the body
	-- leaps: the legs snap straight, the jump boost takes over, and the blast
	-- cluster fires at the moment of launch.
	if takeoffHoldTime > 0 then
		takeoffHoldTime = math.max(0, takeoffHoldTime - dt)
		if takeoffHoldTime <= 0 then
			jumpCrouchPose = 0
			jumpExtendPose = 1
			jumpBoostTime = FlightConfig.TakeoffJumpDuration
			takeoffAssistActive = true
			local behind = Vector3.new(-travelDirection.X, 0, -travelDirection.Z)
			if behind.Magnitude < 0.01 then
				behind = Vector3.new(0, 0, 1)
			end
			Net.fireServer(Net.Events.TakeoffBlastRequest, root.Position, behind.Unit)
		end
	end
	if jumpExtendPose > 0 then
		jumpExtendPose = math.max(0, jumpExtendPose - dt / FlightConfig.TakeoffJumpPoseDuration)
	end

	-- Probe the ground before effects so a launch or boom on this frame uses
	-- the current sample instead of last frame's.
	local ground = probeGround(root, humanoid)

	local lookDirection = camera.CFrame.LookVector
	-- While a text box has focus, flight input is suspended: typing W in chat
	-- must not accelerate the character. A charge in progress is cancelled
	-- without launching.
	local keys: Keys
	if UserInputService:GetFocusedTextBox() ~= nil then
		if state == "Charge" then
			charge = 0
			launchingFromGround = false
			setState("Hover")
		end
		keys = { forward = false, back = false, left = false, right = false, charge = false }
	else
		keys = readKeys()
	end

	updateState(dt, lookDirection, keys, ground)

	-- Resolve steering before the speed step so a boom fired on the
	-- barrier-crossing frame uses this frame's direction. The frame that
	-- released a charge keeps the pitched launch direction instead, and
	-- camera steering resumes on the next one.
	if state ~= "Hover" and not steerLock then
		travelDirection = lookDirection
	end
	steerLock = false

	stepSpeed(dt, keys, ground)
	stepLateral(dt, keys, lookDirection)
	local velocity = travelDirection * speed + lateralVelocity
	-- A crash bounce briefly overrides normal flight so the body separates
	-- from the thing it hit before control resumes.
	if takeoffHoldTime > 0 then
		-- Planted: stay on the spot through the crouch, sinking the hips so the
		-- feet stay on the ground while the knees bend.
		local groundPosition = ground.position
		if groundPosition then
			local standHeight = humanoid.HipHeight + root.Size.Y / 2
			local crouchHeight = standHeight - humanoid.HipHeight * BodyPoses.Reaction.CrouchDepth
			local targetY = groundPosition.Y + crouchHeight
			velocity = Vector3.new(
				0,
				math.clamp(
					(targetY - root.Position.Y) * FlightConfig.CrouchSpringGain,
					-FlightConfig.CrouchSpringMax,
					FlightConfig.CrouchSpringMax
				),
				0
			)
		else
			velocity = Vector3.zero
		end
	elseif crashBounceTime > 0 then
		crashBounceTime = math.max(0, crashBounceTime - dt)
		velocity = crashBounceVelocity
	elseif jumpBoostTime > 0 then
		-- The F takeoff lifts off the spot before normal flight takes over.
		jumpBoostTime = math.max(0, jumpBoostTime - dt)
		local lift = jumpBoostTime / FlightConfig.TakeoffJumpDuration
		velocity = Vector3.new(velocity.X * 0.25, FlightConfig.TakeoffJumpSpeed * lift, velocity.Z * 0.25)
	end
	-- A short assisted climb after takeoff keeps the launch off the ground
	-- before the landing probe is allowed to run.
	if takeoffAssistActive and flightTime < FlightConfig.TakeoffAssist then
		local remaining = 1 - flightTime / FlightConfig.TakeoffAssist
		velocity += Vector3.new(0, FlightConfig.TakeoffLift * remaining, 0)
	end
	if launchLiftTime > 0 then
		launchLiftTime = math.max(0, launchLiftTime - dt)
		local remaining = launchLiftTime / FlightConfig.GroundLaunchLiftTime
		velocity += Vector3.new(0, FlightConfig.GroundLaunchLift * remaining, 0)
	end
	-- Coiling on the ground bends the legs, so the hips sink to keep the feet
	-- planted: the root follows a height spring down to the crouch.
	local groundPosition = ground.position
	if launchingFromGround and state == "Charge" and groundPosition then
		local standHeight = humanoid.HipHeight + root.Size.Y / 2
		local crouchHeight = standHeight - humanoid.HipHeight * BodyPoses.Reaction.CrouchDepth * charge
		local targetY = groundPosition.Y + crouchHeight
		velocity = Vector3.new(
			0,
			math.clamp(
				(targetY - root.Position.Y) * FlightConfig.CrouchSpringGain,
				-FlightConfig.CrouchSpringMax,
				FlightConfig.CrouchSpringMax
			),
			0
		)
	end
	if velocityConstraint then
		velocityConstraint.VectorVelocity = velocity
	end

	-- Measured motion: acceleration and turn rate, smoothed over a few frames.
	local smoothing = FlightMath.smoothing(1 / FlightConfig.SignalSmoothing, dt)
	local measuredVelocity = root.AssemblyLinearVelocity
	local rawAccel = (measuredVelocity - previousVelocity) / math.max(dt, 1 / 240)
	smoothedAccel = smoothedAccel:Lerp(rawAccel, smoothing)
	previousVelocity = measuredVelocity

	local heading = cameraHeading(root)
	local yaw = headingYaw(heading)
	local yawStep = (yaw - previousYaw + math.pi) % (2 * math.pi) - math.pi
	yawRate += (yawStep / math.max(dt, 1 / 240) - yawRate) * smoothing
	previousYaw = yaw

	-- Orientation, never rolled. The body leans into its path: hovering is
	-- upright, the lean grows with speed through the stages, and climbing or
	-- diving scales it so the body points along the path. It also leans into
	-- acceleration and flares back when braking, but never past the path
	-- itself: a hard boost from a slow speed would otherwise tip the head
	-- below the direction of travel, which reads as falling. A charge in the
	-- air keeps at least ChargeAirLean, so the body does not stand up. A
	-- charge on the ground stands upright with a small forward lean.
	local climb = math.deg(math.asin(math.clamp(travelDirection.Y, -1, 1)))
	local levelLean = FlightMath.levelLean(speed, FlightConfig)
	local groundCharge = state == "Charge" and launchingFromGround
	if state == "Charge" and not groundCharge then
		levelLean = math.max(levelLean, FlightConfig.ChargeAirLean)
	end
	local bodyTilt = math.clamp(levelLean * (90 - climb) / 90, 0, 180)
	local tilt
	if groundCharge then
		bodyTilt = 0
		tilt = FlightConfig.ChargeLean
	else
		local forwardAccel = smoothedAccel:Dot(travelDirection)
		local lean = math.clamp(FlightConfig.AccelLean * forwardAccel, -FlightConfig.AccelLeanMax, FlightConfig.AccelLeanMax)
		local pathTilt = math.clamp(90 - climb, 0, 180)
		tilt = math.clamp(bodyTilt + lean, 0, pathTilt)
	end

	if orientationConstraint then
		orientationConstraint.CFrame = CFrame.lookAt(Vector3.zero, heading) * CFrame.Angles(-math.rad(tilt), 0, 0)
	end

	local armsBack, oneForward, bothForward = FlightMath.stageWeights(speed, FlightConfig)
	local signals = {
		state = state,
		speed = speed,
		velocity = measuredVelocity,
		accel = smoothedAccel,
		yawRate = yawRate,
		charge = charge,
		mach = speed / FlightConfig.SonicBoomSpeed,
		tilt = bodyTilt,
		cruiseSpeed = FlightConfig.CruiseSpeed,
		climb = climb,
		crash = crashPose,
		jumpCrouch = jumpCrouchPose,
		jump = jumpPose,
		jumpExtend = jumpExtendPose,
		armsBack = armsBack,
		oneForward = oneForward,
		bothForward = bothForward,
		groundCharge = groundCharge,
		altitude = ground.altitude,
		groundPosition = ground.position,
		groundColor = ground.color,
	}
	if body then
		body.update(signals)
	end
	if vfx then
		vfx.update(signals, dt)
	end

	-- The boom punches the view wide and eases back out of it.
	local fovPunch = 0
	if boomFovTime > 0 then
		boomFovTime = math.max(0, boomFovTime - dt)
		local remaining = boomFovTime / FlightConfig.BoomFovDuration
		fovPunch = boomFovPunch * remaining * remaining
	end

	-- The camera banks into a turn. The body never rolls.
	local rollTarget = math.clamp(yawRate * FlightConfig.CameraRollGain, -FlightConfig.CameraRollMax, FlightConfig.CameraRollMax)
	rollTarget *= BodyMath.smooth(speed / FlightConfig.FastSpeed)
	cameraRoll = FlightMath.approach(cameraRoll, rollTarget, FlightConfig.CameraRollResponse, dt)
	camera.FieldOfView = FlightMath.approach(camera.FieldOfView, targetFov() + fovPunch, FlightConfig.FovResponse, dt)

	updateHud()

	-- A charge planted on the ground should not count as landing, or a ground
	-- charge would cancel itself before it can fill. A charge in the air is
	-- free to land: it meets the normal touchdown conditions like any flight.
	-- A crash grace window also suppresses landing so a building hit does not
	-- end flight.
	local chargingInPlace = state == "Charge" and launchingFromGround
	if
		not chargingInPlace
		and flightTime > FlightConfig.LandGrace
		and crashGrace <= 0
		and shouldLand()
	then
		local impactVelocity = if root then root.AssemblyLinearVelocity else Vector3.zero
		local downSpeed = math.max(0, -impactVelocity.Y)
		if
			root
			and downSpeed >= DestructionConfig.GroundCrashDownSpeed
			and impactVelocity.Magnitude >= DestructionConfig.GroundCrashSpeed
		then
			-- A hard ground impact is a crash: report it and bounce instead of
			-- handing the body back to the ground controller.
			Net.fireServer(Net.Events.GroundCrashRequest, root.Position, impactVelocity)
			crashGrace = FlightConfig.CrashGrace
			-- Mirror a building hit: keep a little forward momentum, then push
			-- backward and up so the avatar glides away from the crater.
			local horizontal = Vector3.new(impactVelocity.X, 0, impactVelocity.Z)
			local heading = horizontal
			if heading.Magnitude < 0.01 then
				heading = Vector3.new(camera.CFrame.LookVector.X, 0, camera.CFrame.LookVector.Z)
			end
			if heading.Magnitude < 0.01 then
				heading = Vector3.new(0, 0, -1)
			end
			heading = heading.Unit
			local bounce = horizontal * FlightConfig.CrashBounceKeep
				- heading * FlightConfig.CrashBounceAway
				+ Vector3.new(0, FlightConfig.CrashBounceUp, 0)
			if bounce.Magnitude > FlightConfig.CrashBounceMax then
				bounce = bounce.Unit * FlightConfig.CrashBounceMax
			end
			crashBounceVelocity = bounce
			crashBounceTime = FlightConfig.CrashBounceDuration
			crashPose = 1
			if humanoid then
				humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
			end
		else
			stopFlight(true)
		end
	end
end

local function restoreCamera(dt: number)
	if flying then
		return
	end
	cameraRoll = FlightMath.approach(cameraRoll, 0, FlightConfig.CameraRollResponse, dt)
	if math.abs(camera.FieldOfView - FlightConfig.GroundFov) > 0.1 then
		camera.FieldOfView = FlightMath.approach(camera.FieldOfView, FlightConfig.GroundFov, FlightConfig.FovResponse, dt)
	end
end

-- Roblox's camera scripts reset the mouse behaviour every frame, so the lock is
-- re-applied right after the camera updates. The sonic boom shake is added
-- here too, for the same reason: it must land after the camera moves.
local function applyCameraEffects()
	if workspace.CurrentCamera then
		camera = workspace.CurrentCamera
	end
	if flying or shiftLock then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	end
	updateShiftCamera()
	if math.abs(cameraRoll) > 0.01 then
		camera.CFrame = camera.CFrame * CFrame.Angles(0, 0, math.rad(cameraRoll))
	end
	local shakeSource = vfx or landingShake
	if shakeSource then
		local shake = shakeSource.getShake()
		if shake.Magnitude > 0.0001 then
			camera.CFrame = camera.CFrame * CFrame.new(shake)
		end
	end
	if crashShake > 0.001 then
		local t = os.clock()
		camera.CFrame = camera.CFrame * CFrame.new(
			math.noise(t * 41) * crashShake,
			math.noise(t * 37 + 11) * crashShake,
			math.noise(t * 33 + 23) * crashShake * 0.5
		)
	end
end

-- A normal jump, done by hand. The default controller keeps writing
-- humanoid.Jump from its own input, which is sunk here, so the jump is applied
-- as velocity instead.
local function jumpInPlace()
	if not humanoid or not root then
		return
	end
	humanoid.Jump = true
	root.AssemblyLinearVelocity = Vector3.new(
		root.AssemblyLinearVelocity.X,
		FlightConfig.JumpPower,
		root.AssemblyLinearVelocity.Z
	)
	humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
end

-- The charge key is bound above the default jump so holding it on the ground
-- can charge instead of jumping. A tap still jumps, because the release
-- happens before the charge has time to start flying.
local function onChargeKey(_, inputState: Enum.UserInputState): Enum.ContextActionResult
	if inputState == Enum.UserInputState.Begin then
		if not flying and humanoid and humanoid.FloorMaterial ~= Enum.Material.Air then
			groundHolding = true
			groundHoldTime = 0
		end
		return Enum.ContextActionResult.Sink
	elseif inputState == Enum.UserInputState.End then
		if groundHolding and not flying then
			groundHolding = false
			-- Pressed on a ledge but released after walking off: no jump.
			if humanoid and humanoid.FloorMaterial ~= Enum.Material.Air then
				jumpInPlace()
			end
		end
		groundHolding = false
		return Enum.ContextActionResult.Sink
	elseif inputState == Enum.UserInputState.Cancel then
		groundHolding = false
		groundHoldTime = 0
	end
	return Enum.ContextActionResult.Pass
end

-- V skill: drop a massive asteroid on whatever the mouse is hovering over.
-- The server owns the fall, the destruction and the cooldown; this only picks
-- a target and asks for the strike.
local function requestAsteroid()
	if asteroidCooldown > 0 or asteroidPending or not root then
		return
	end
	asteroidPending = true
	task.delay(2, function()
		asteroidPending = false
	end)

	-- Ray from the camera through the cursor, not the screen centre, so the
	-- rock lands on the point under the mouse.
	local viewport = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(viewport.X, viewport.Y)
	local origin = ray.Origin
	local direction = ray.Direction
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local filter: { Instance } = {}
	if player.Character then
		table.insert(filter, player.Character)
	end
	params.FilterDescendantsInstances = filter
	local result = workspace:Raycast(origin, direction * DestructionConfig.AsteroidMaxTargetDistance, params)

	local target: Vector3
	if result then
		target = result.Position
	else
		-- Hovering over open sky: drop it into the city along the same aim.
		local flat = Vector3.new(direction.X, 0, direction.Z)
		if flat.Magnitude < 0.01 then
			flat = Vector3.new(0, 0, -1)
		end
		local ahead = root.Position + flat.Unit * 260
		target = Vector3.new(ahead.X, 0, ahead.Z)
	end
	Net.fireServer(Net.Events.AsteroidRequest, target)
end

-- C skill: call a lightning storm down on whatever the mouse is over. The
-- server picks the individual bolts and owns their impacts.
local function requestLightning()
	if lightningCooldown > 0 or lightningPending or not root then
		return
	end
	lightningPending = true
	task.delay(2, function()
		lightningPending = false
	end)

	local viewport = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(viewport.X, viewport.Y)
	local filter: { Instance } = {}
	if player.Character then
		table.insert(filter, player.Character)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = filter
	local result = workspace:Raycast(ray.Origin, ray.Direction * DestructionConfig.LightningMaxTargetDistance, params)

	local target: Vector3
	if result then
		target = result.Position
	else
		local flat = Vector3.new(ray.Direction.X, 0, ray.Direction.Z)
		if flat.Magnitude < 0.001 then
			flat = Vector3.new(0, 0, -1)
		end
		local ahead = root.Position + flat.Unit * 260
		target = Vector3.new(ahead.X, 0, ahead.Z)
	end
	Net.fireServer(Net.Events.LightningRequest, target)
end

-- The ground under a point with the feet on it, for the dash to end on. The
-- probe starts well above the caster, so a roof is landed on, not walked
-- through. Nil when nothing solid is there, so the path keeps its airborne
-- point instead of ending in the void.
local function groundUnder(characterRoot: BasePart, characterHumanoid: Humanoid, x: number, z: number): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	params.IgnoreWater = true
	params.RespectCanCollide = true

	local probe = FlightConfig.RealityLandProbe
	local origin = Vector3.new(x, characterRoot.Position.Y + probe, z)
	local hit = workspace:Raycast(origin, Vector3.new(0, -2 * probe, 0), params)
	if not hit or hit.Normal.Y < 0.5 then
		return nil
	end
	local standHeight = characterHumanoid.HipHeight + characterRoot.Size.Y / 2
	return Vector3.new(x, hit.Position.Y + standHeight, z)
end

-- X skill: pinball across the city. Build a zigzag path from the caster's
-- position, ask the server to run it, and let the server own the damage. The
-- last point is back over where the caster started: on the ground when there is
-- ground below, otherwise in the air at the caster's XZ.
local function requestRealityBreak()
	if realityCooldown > 0 or realityPending or realityActive or not root or not humanoid then
		return
	end
	realityPending = true
	task.delay(2, function()
		realityPending = false
	end)

	local random = Random.new()
	local origin = root.Position
	local points: { Vector3 } = { origin }
	realityReturn = origin
	local count = random:NextInteger(
		DestructionConfig.RealityBreakMinPoints,
		DestructionConfig.RealityBreakMaxPoints
	)
	local look = camera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		flat = Vector3.new(0, 0, -1)
	end
	flat = flat.Unit
	local side = Vector3.new(-flat.Z, 0, flat.X)
	local lateral = if random:NextNumber() < 0.5 then -1 else 1
	local step = DestructionConfig.RealityBreakStep
	local height = math.clamp(root.Position.Y + 40, 70, 240)
	for index = 2, count do
		lateral = -lateral
		local along = flat * (step * (index - 1))
		local across = side * (lateral * step * 0.9)
		local point = root.Position + along + across
		local last = index == count
		local airborne = Vector3.new(
			math.clamp(point.X, -1400, 1400),
			height,
			math.clamp(point.Z, -1400, 1400)
		)
		points[index] = if last
			then groundUnder(root, humanoid, origin.X, origin.Z) or origin
			else airborne
	end
	Net.fireServer(Net.Events.RealityBreakRequest, points)
end

function FlightController.start()
	buildHud()

	-- Subscribe first: bindCharacter yields on WaitForChild, and a respawn
	-- during that wait must not be missed.
	player.CharacterAdded:Connect(bindCharacter)
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == FlightConfig.ToggleKey then
			toggleFlight()
		elseif input.KeyCode == Enum.KeyCode.LeftShift then
			-- Works in flight and on foot. The orbit follows the avatar either
			-- way, so the mode does not silently do nothing on the ground.
			setShiftLock(not shiftLock)
		elseif input.KeyCode == Enum.KeyCode.V then
			requestAsteroid()
		elseif input.KeyCode == Enum.KeyCode.C then
			requestLightning()
		elseif input.KeyCode == Enum.KeyCode.X then
			requestRealityBreak()
		elseif input.KeyCode == Enum.KeyCode.R then
			Net.fireServer(Net.Events.ResetCityRequest)
		end
	end)

	-- Shift-lock look. The camera is positioned by updateShiftCamera; this only
	-- turns the orbit with the mouse.
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if not shiftLock then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		shiftYaw -= input.Delta.X * FlightConfig.ShiftLockSensitivity
		shiftPitch = math.clamp(
			shiftPitch - input.Delta.Y * FlightConfig.ShiftLockSensitivity,
			FlightConfig.ShiftLockPitchMin,
			FlightConfig.ShiftLockPitchMax
		)
	end)

	ContextActionService:BindActionAtPriority(
		"SkylineCharge",
		onChargeKey,
		false,
		Enum.ContextActionPriority.High.Value,
		FlightConfig.ChargeKey
	)

	RunService.RenderStepped:Connect(function(dt)
		boomCooldown = math.max(0, boomCooldown - dt)
		asteroidCooldown = math.max(0, asteroidCooldown - dt)
		lightningCooldown = math.max(0, lightningCooldown - dt)
		realityCooldown = math.max(0, realityCooldown - dt)
		crashShake = math.max(0, crashShake - dt * 2.8)
		updateSkillHud()
		if flightPending and os.clock() - pendingSince > FlightConfig.FlightGrantTimeout then
			cancelPendingFlight()
		end
		updateGroundCharge(dt)
		updateReality(dt)
		updateFlight(dt)
		restoreCamera(dt)
	end)

	RunService:BindToRenderStep("SkylineCamera", Enum.RenderPriority.Camera.Value + 1, applyCameraEffects)

	Net.on(Net.Events.Toast, function(message: string, tone: string)
		if toastLabel and toastLabel.Parent then
			toastLabel.Text = message
			task.delay(3, function()
				if toastLabel and toastLabel.Text == message then
					toastLabel.Text = ""
				end
			end)
		end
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
								stroke.Color = CYAN
							end
						end)
					end
				end
			end
		end
	end)

	Net.on(Net.Events.TakeoffBlast, function(position: Vector3)
		if typeof(position) ~= "Vector3" then
			return
		end
		FlightVfx.explode(position, 1.4, "takeoff", FlightConfig.Vfx)
		if root then
			local distance = (root.Position - position).Magnitude
			if distance < 40 then
				crashShake = math.max(crashShake, 1.2)
			end
		end
	end)

	Net.on(Net.Events.CityCrash, function(position: Vector3, magnitude: number, kind: string?)
		if typeof(magnitude) == "number" then
			crashShake = math.max(crashShake, math.clamp(magnitude, 0, 4))
		end
		if typeof(position) == "Vector3" and kind ~= "bump" then
			FlightVfx.explode(position, magnitude, kind or "building", FlightConfig.Vfx)
		end
		if typeof(position) ~= "Vector3" or not flying or not root then
			return
		end
		if (root.Position - position).Magnitude > FlightConfig.CrashBounceRadius then
			return
		end

		-- Refresh the grace window first. Building clusters can fire several
		-- events, but a ground impact should always get its own recoil.
		local isGround = kind == "ground"
		local recovering = crashGrace > 0
		crashGrace = math.max(crashGrace, FlightConfig.CrashGrace)
		if recovering and not isGround then
			return
		end

		local away = root.Position - position
		away = Vector3.new(away.X, 0, away.Z)
		if isGround then
			-- A ground hit is directly below, so push opposite the travel
			-- direction instead of relying on the offset from the hit point.
			local travel = root.AssemblyLinearVelocity
			local horizontal = Vector3.new(travel.X, 0, travel.Z)
			if horizontal.Magnitude > 1 then
				away = -horizontal.Unit
			end
		end
		if away.Magnitude < 0.01 then
			local look = camera.CFrame.LookVector
			away = Vector3.new(-look.X, 0, -look.Z)
		end
		if away.Magnitude > 0.01 then
			away = away.Unit
		else
			away = Vector3.zero
		end

		-- Keep some of the impact momentum, but push away and up so the body
		-- clears the wreckage instead of staying wedged against it.
		local current = root.AssemblyLinearVelocity
		local horizontal = Vector3.new(current.X, 0, current.Z)
		local bounce = horizontal * FlightConfig.CrashBounceKeep + away * FlightConfig.CrashBounceAway
		bounce += Vector3.new(0, FlightConfig.CrashBounceUp, 0)
		if bounce.Magnitude > FlightConfig.CrashBounceMax then
			bounce = bounce.Unit * FlightConfig.CrashBounceMax
		end
		crashBounceVelocity = bounce
		crashBounceTime = FlightConfig.CrashBounceDuration
		crashPose = 1
		if humanoid then
			humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	end)

	Net.on(Net.Events.SonicBoomEnhanced, function(position: Vector3, _direction: Vector3, _radius: number)
		if typeof(position) ~= "Vector3" then
			return
		end
		crashShake = math.max(crashShake, 4)
		FlightVfx.explode(position, 4, "enhanced", FlightConfig.Vfx)
	end)

	Net.on(Net.Events.AsteroidIncoming, function(position: Vector3, size: number, duration: number, _caster: number)
		if typeof(position) ~= "Vector3" then
			return
		end
		local rockSize = if typeof(size) == "number" then size else 40
		local linger = if typeof(duration) == "number" then duration else 4
		StormSky.asteroid(linger)
		FlightVfx.asteroidCall(rockSize, FlightConfig.Vfx)
		local mark = Vector3.new(position.X, 0, position.Z)
		local sparkPoint = mark + Vector3.new(0, 120, 0)
		if root then
			local horizontal = Vector3.new(mark.X - root.Position.X, 0, mark.Z - root.Position.Z)
			if horizontal.Magnitude > 1 then
				-- Pull the spark a little toward the viewer so it sits in front
				-- of the face the strike is aimed at.
				sparkPoint += horizontal.Unit * 12
			end
		end
		-- The sky darkens first; only then does the spark bloom in it.
		task.delay(0.7, function()
			FlightVfx.asteroidIncoming(sparkPoint, mark, rockSize, FlightConfig.Vfx)
		end)
		crashShake = math.max(crashShake, 0.7)
	end)

	Net.on(Net.Events.AsteroidImpact, function(position: Vector3, radius: number, _size: number)
		if typeof(position) ~= "Vector3" then
			return
		end
		StormSky.impact()
		crashShake = math.max(crashShake, 6)
		FlightVfx.explode(position, 4, "asteroid", FlightConfig.Vfx)

		-- A close hit throws a flying player backward like a crash does.
		if not flying or not root then
			return
		end
		local blastRadius = if typeof(radius) == "number" then radius else 80
		if (root.Position - position).Magnitude > blastRadius + 60 then
			return
		end
		local away = root.Position - position
		away = Vector3.new(away.X, 0, away.Z)
		if away.Magnitude < 0.01 then
			away = Vector3.new(0, 0, 1)
		end
		crashBounceVelocity = away.Unit * FlightConfig.CrashBounceMax
		crashBounceTime = FlightConfig.CrashBounceDuration
		crashPose = 1
		if humanoid then
			humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	end)

	Net.on(Net.Events.AsteroidAccepted, function()
		asteroidPending = false
		asteroidCooldown = DestructionConfig.AsteroidCooldown
		asteroidCasts += 1
	end)

	Net.on(Net.Events.LightningIncoming, function(
		position: Vector3,
		radius: number,
		duration: number,
		_caster: number,
		window: number?
	)
		if typeof(position) ~= "Vector3" then
			return
		end
		local linger = if typeof(duration) == "number" then duration else 6
		StormSky.lightning(linger)
		crashShake = math.max(crashShake, 0.5)
		if typeof(radius) == "number" and radius > 0 then
			-- A faint mark on the ground tells players where the storm is
			-- about to land without drawing the bolts early. It lasts for the
			-- whole strike window, not just the warning.
			local markLife = if typeof(window) == "number" and window > 0
				then window
				else FlightConfig.Vfx.LightningMarkLifetime
			FlightVfx.lightningMark(position, radius, FlightConfig.Vfx, markLife)
		end
	end)

	Net.on(Net.Events.LightningStrike, function(position: Vector3, normal: Vector3, kind: string?)
		if typeof(position) ~= "Vector3" then
			return
		end
		local surface = if typeof(normal) == "Vector3" and normal.Magnitude > 0.01
			then normal.Unit
			else Vector3.yAxis
		StormSky.strike(0.34)
		FlightVfx.lightningStrike(
			position,
			surface,
			if typeof(kind) == "string" then kind else "ground",
			FlightConfig.Vfx
		)
		local distance = if root then (root.Position - position).Magnitude else 999
		local near = FlightConfig.Vfx.LightningShakeNear
		local far = FlightConfig.Vfx.LightningShakeFar
		local falloff = math.clamp(distance / FlightConfig.Vfx.LightningShakeDistance, 0, 1)
		crashShake = math.max(crashShake, near + (far - near) * falloff)
	end)

	Net.on(Net.Events.LightningAccepted, function()
		lightningPending = false
		lightningCooldown = DestructionConfig.LightningCooldown
		lightningCasts += 1
	end)

	Net.on(Net.Events.RealityBreakAccepted, function()
		realityPending = false
		realityCooldown = DestructionConfig.RealityBreakCooldown
		realityCasts += 1
	end)

	Net.on(Net.Events.RealityBreakIncoming, function(path: { Vector3 }, caster: number)
		if typeof(path) ~= "table" or #path < 2 then
			return
		end
		-- Only the caster rides the path. Other clients just get the strike
		-- bursts, so a skill never drags an unrelated player across the city.
		if caster ~= player.UserId then
			return
		end
		realityPath = path
		realitySegment = 1
		realitySegmentTime = 0
		realityGhostTime = 0
		realityLastGhost = nil
		realityActive = true
		realityToken += 1
		local token = realityToken
		realityClock = 0
		realityLive = true
		dropRealityBody()
		if not flying and humanoid and root then
			-- A landing recovery still writes the same joints and owns
			-- HipHeight. End it before the X body captures its base.
			if recoveringBody then
				recoveringBody.destroy()
				recoveringBody = nil
			end
			-- On the ground the skill drives the body itself: default
			-- animations stop, and the body is not thrown over by the state
			-- machine while it is moved.
			humanoid.AutoRotate = false
			humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
			realityBody = FlightBody.attach(root.Parent :: Model, true)
		end
		if root then
			FlightVfx.realityRing(root.Position + camera.CFrame.LookVector * 18)
			FlightVfx.realityBass(root.Position, false, FlightConfig.Vfx)
		end
		local duration = FlightMath.realityPathDuration(
			path,
			DestructionConfig.RealityBreakSpeed,
			DestructionConfig.RealityBreakEase
		)
		realityDashTime = duration
		local windUp = DestructionConfig.RealityBreakWindUp
		RealityBreak.start(windUp + duration + 0.6)
		-- The path ends the dash on the client. This timeout is the safety net
		-- for a path that never finishes, so the controls always come back.
		task.delay(windUp + duration + 1.2, function()
			if token == realityToken and realityActive then
				endRealityBreak()
			end
		end)
		if flying then
			crashShake = math.max(crashShake, 1.2)
		end
	end)

	-- The server's final hit only shows the impact. Ending the dash here would
	-- cut the last leg short, so the path decides when the dash is over.
	Net.on(Net.Events.RealityBreakHit, function(position: Vector3, final: boolean?)
		if typeof(position) ~= "Vector3" then
			return
		end
		local distance = if root then (root.Position - position).Magnitude else 999
		local shake = if final then 8 else math.clamp(2.4 - distance / 220, 0.4, 2.4)
		crashShake = math.max(crashShake, shake)
		if final then
			FlightVfx.lightBurst(position, DestructionConfig.RealityBreakFinalRadius, FlightConfig.Vfx)
			FlightVfx.realityBass(position, true, FlightConfig.Vfx)
		end
	end)

	Net.on(Net.Events.CityReset, function()
		stopFlight(false)
		landingShake = nil
		crashShake = 0
		crashGrace = 0
		crashBounceTime = 0
		crashBounceVelocity = Vector3.zero
		crashPose = 0
		boomStreak = 0
		asteroidCooldown = 0
		asteroidPending = false
		lightningCooldown = 0
		lightningPending = false
		realityCooldown = 0
		realityPending = false
		realityActive = false
		realityLive = false
		realityToken += 1
		realityPath = {}
		realitySegment = 1
		realitySegmentTime = 0
		realityGhostTime = 0
		realityLastGhost = nil
		RealityBreak.stop()
		dropRealityBody()
		StormSky.reset()
	end)

	Net.on(Net.Events.FlightState, function(userId: number, isFlying: boolean, requestId: number?)
		if userId ~= player.UserId then
			return
		end
		-- Untagged grants are the reconciliation copies meant for other
		-- clients; a grant for a different request is stale.
		if typeof(requestId) ~= "number" or requestId ~= pendingRequestId then
			return
		end
		if not isFlying then
			flightPending = false
			pendingFromGround = false
			pendingJump = false
			return
		end
		if flightPending and not flying then
			flightPending = false
			local fromGround = pendingFromGround
			local jump = pendingJump
			pendingFromGround = false
			pendingJump = false
			if fromGround then
				launchingFromGround = true
				startFlight(true)
				charge = FlightConfig.MinCharge
				setState("Charge")
			else
				startFlight(false, jump)
			end
		end
	end)
end

return FlightController
