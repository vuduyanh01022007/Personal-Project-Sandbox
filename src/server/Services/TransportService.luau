--!strict
-- Cove Bike: one rideable bicycle parked by the farm. Mounting welds the
-- bike to the rider's root with a faster walk speed; pressing the prompt
-- again parks it. The bike is purely server-managed (no persistence): death
-- parks it where the rider fell, and leaving the server sends it home.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))

local HOME_X = 32
local HOME_Z = 26
local HOME_YAW = math.rad(-32)
local MOUNT_ARM_DELAY = 1.5
local RIDE_WALK_SPEED = 26
local RIDE_JUMP_HEIGHT = 8.6
local RIDE_JUMP_POWER = 58
-- Scaled-up bicycle geometry. All authored bike coordinates are multiplied by
-- this factor in makePart, while seat/mount offsets use the same constants so
-- the rider sits over the saddle instead of floating above the basket.
local BIKE_SCALE = 1.35
local BIKE_PIVOT_HEIGHT = 1.05 * BIKE_SCALE
local BIKE_SEAT_Z = 1.0 * BIKE_SCALE
local BIKE_SEAT_Y = 2.7 * BIKE_SCALE
-- Seat the rider's hips on the saddle: the bike pivot sits below the root by
-- the scaled seat height (plus a small cushion overlap).
local MOUNT_OFFSET_Y = -BIKE_SEAT_Y + 0.12
local PARK_KEY_GRACE = 0.35

type RideState = {
	Player: Player,
	Character: Model,
	Humanoid: Humanoid,
	WalkSpeed: number,
	JumpPower: number,
	JumpHeight: number,
	MountedAt: number,
	Weld: WeldConstraint?,
	DiedConn: RBXScriptConnection?,
}

local initialised = false
local hookedPlayers: { [Player]: boolean } = {}
local bikeModel: Model? = nil
local bikeRoot: BasePart? = nil
local bikePrompt: ProximityPrompt? = nil
local bikeParts: { BasePart } = {}
local homePivot = CFrame.new(HOME_X, 0, HOME_Z)
local rideState: RideState? = nil

local TransportService = {}

local function toast(player: Player, message: string, tone: Types.ToastTone?)
	Net.fireClient(player, Net.Events.Toast, message, tone or "info")
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
	canCollide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size * BIKE_SCALE
	part.CFrame = CFrame.new(cframe.Position * BIKE_SCALE) * (cframe - cframe.Position)
	part.Anchored = true
	-- The Cove Bike is always non-colliding (parked and ridden) so its frame
	-- never snags the rider or blocks walking up to it.
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = false
	part.Material = material
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	table.insert(bikeParts, part)
	return part
end

local function tubeBetween(
	parent: Instance,
	name: string,
	from: Vector3,
	to: Vector3,
	thickness: number,
	color: Color3,
	material: Enum.Material
): Part
	local delta = to - from
	local mid = from + delta * 0.5
	local cframe = CFrame.lookAt(mid, to) * CFrame.Angles(0, math.rad(90), 0)
	return makePart(parent, name, Vector3.new(delta.Magnitude, thickness, thickness), cframe, color, material, Enum.PartType.Cylinder, true)
end

local function raycastGroundY(x: number, z: number): number?
	local ignore: { Instance } = {}
	if bikeModel then
		table.insert(ignore, bikeModel)
	end
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			table.insert(ignore, character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local result = Workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -1000, 0), params)
	if result then
		return result.Position.Y
	end
	return nil
end

local function setNetworkOwner(part: BasePart, player: Player?)
	pcall(function()
		part:SetNetworkOwner(player)
	end)
end

local function yawFromCFrame(cframe: CFrame): number
	local look = cframe.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		return 0
	end
	return math.atan2(-flat.X, -flat.Z)
end

-- Pivot CFrame for the bike model: the PrimaryPart (Root) sits
-- BIKE_PIVOT_HEIGHT above the ground origin (1.05 authored studs * scale).
local function pivotAt(x: number, groundY: number, z: number, yaw: number): CFrame
	return CFrame.new(x, groundY + BIKE_PIVOT_HEIGHT, z) * CFrame.Angles(0, yaw, 0)
end

local FRAME_TEAL = Color3.fromRGB(52, 110, 108)
local WOOD_LIGHT = Color3.fromRGB(176, 139, 98)
local WOOD_DARK = Color3.fromRGB(110, 82, 56)
local TIRE_DARK = Color3.fromRGB(42, 42, 46)
local STEEL = Color3.fromRGB(150, 154, 158)

type SpinGroup = {
	JointName: string,
	Hub: BasePart,
	Parts: { BasePart },
}

local function buildWheel(model: Model, name: string, centreZ: number): SpinGroup
	local centre = Vector3.new(0, 1.05, centreZ)
	local hub = makePart(model, `{name}Hub`, Vector3.new(0.44, 0.5, 0.5), CFrame.new(centre), STEEL, Enum.Material.Metal, Enum.PartType.Cylinder, false)
	local parts: { BasePart } = {}

	local tire = makePart(model, name, Vector3.new(0.34, 2.1, 2.1), CFrame.new(centre), TIRE_DARK, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder, true)
	table.insert(parts, tire)

	for index = 1, 3 do
		local spoke = makePart(
			model,
			`{name}Spoke`,
			Vector3.new(0.38, 1.95, 0.13),
			CFrame.new(centre) * CFrame.Angles(math.rad((index - 1) * 60), 0, 0),
			STEEL,
			Enum.Material.Metal,
			nil,
			false
		)
		table.insert(parts, spoke)
	end

	-- Mudguard segments hug the top of the tire and stay welded to the frame.
	for _, da in { -0.7, 0, 0.7 } do
		local offset = Vector3.new(0, math.cos(da) * 1.18, math.sin(da) * 1.18)
		makePart(
			model,
			`${name}Mudguard`,
			Vector3.new(0.5, 0.1, 0.95),
			CFrame.new(centre + offset) * CFrame.Angles(da, 0, 0),
			FRAME_TEAL,
			Enum.Material.Metal,
			nil,
			false
		)
	end

	return { JointName = `{name}Joint`, Hub = hub, Parts = parts }
end

local function buildCrank(model: Model, bottomBracket: Vector3): SpinGroup
	local hub = makePart(model, "CrankAxle", Vector3.new(0.85, 0.16, 0.16), CFrame.new(bottomBracket), STEEL, Enum.Material.Metal, Enum.PartType.Cylinder, false)
	local parts: { BasePart } = {}

	for _, side in { -1, 1 } do
		local armY = bottomBracket.Y + side * 0.26
		local pedalY = bottomBracket.Y + side * 0.52
		local arm = makePart(
			model,
			`CrankArm`,
			Vector3.new(0.1, 0.52, 0.12),
			CFrame.new(side * 0.36, armY, bottomBracket.Z),
			STEEL,
			Enum.Material.Metal,
			nil,
			false
		)
		table.insert(parts, arm)
		local pedal = makePart(
			model,
			if side == 1 then "PedalRight" else "PedalLeft",
			Vector3.new(0.36, 0.09, 0.34),
			CFrame.new(side * 0.58, pedalY, bottomBracket.Z),
			TIRE_DARK,
			Enum.Material.Metal,
			nil,
			false
		)
		table.insert(parts, pedal)
	end

	return { JointName = "CrankJoint", Hub = hub, Parts = parts }
end

local function buildBike(): (Model, BasePart, BasePart, ProximityPrompt)
	local model = Instance.new("Model")
	model.Name = "CoveBike"

	local root = makePart(model, "Root", Vector3.new(1, 1, 1), CFrame.new(0, 1.05, 0), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, nil, false)
	root.Transparency = 1
	root.CanQuery = false
	root.CastShadow = false
	root.Massless = true
	model.PrimaryPart = root

	local frontGroup = buildWheel(model, "FrontWheel", -1.55)
	local rearGroup = buildWheel(model, "RearWheel", 1.45)

	local rearAxle = Vector3.new(0, 1.05, 1.45)
	local seatTop = Vector3.new(0, 2.5, 0.95)
	local headTube = Vector3.new(0, 2.4, -1.28)
	local bottomBracket = Vector3.new(0, 1.4, 0.1)
	local stemTop = Vector3.new(0, 2.95, -1.18)

	tubeBetween(model, "FrameDownTube", bottomBracket, headTube, 0.17, FRAME_TEAL, Enum.Material.Metal)
	tubeBetween(model, "FrameSeatTube", bottomBracket, seatTop, 0.17, FRAME_TEAL, Enum.Material.Metal)
	tubeBetween(model, "FrameTopTube", seatTop, headTube, 0.17, FRAME_TEAL, Enum.Material.Metal)
	tubeBetween(model, "FrameChainStay", rearAxle, bottomBracket, 0.13, FRAME_TEAL, Enum.Material.Metal)
	tubeBetween(model, "FrameStem", headTube, stemTop, 0.14, STEEL, Enum.Material.Metal)
	for _, side in { -1, 1 } do
		tubeBetween(
			model,
			"FrontFork",
			Vector3.new(side * 0.14, 2.4, -1.28),
			Vector3.new(side * 0.14, 1.05, -1.55),
			0.11,
			FRAME_TEAL,
			Enum.Material.Metal
		)
		tubeBetween(
			model,
			"SeatStay",
			Vector3.new(side * 0.14, 2.45, 0.95),
			Vector3.new(side * 0.14, 1.05, 1.45),
			0.1,
			FRAME_TEAL,
			Enum.Material.Metal
		)
	end

	-- Handlebar across the stem top, with rubber grips.
	makePart(model, "Handlebar", Vector3.new(1.7, 0.13, 0.13), CFrame.new(stemTop), STEEL, Enum.Material.Metal, Enum.PartType.Cylinder, true)
	for _, side in { -1, 1 } do
		makePart(model, "Grip", Vector3.new(0.45, 0.2, 0.2), CFrame.new(side * 0.78, 2.95, -1.18), TIRE_DARK, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder, false)
		makePart(model, "BrakeLever", Vector3.new(0.08, 0.08, 0.55), CFrame.new(side * 0.62, 2.82, -1.42) * CFrame.Angles(math.rad(18), 0, 0), STEEL, Enum.Material.Metal, nil, false)
	end

	-- Headlamp.
	local lamp = makePart(model, "Headlamp", Vector3.new(0.4, 0.36, 0.36), CFrame.new(0, 2.32, -1.52) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(250, 232, 170), Enum.Material.Neon, Enum.PartType.Cylinder, false)
	lamp.CanQuery = false

	-- Seat and post.
	tubeBetween(model, "SeatPost", seatTop, Vector3.new(0, 2.62, 0.98), 0.12, STEEL, Enum.Material.Metal)
	local seat = makePart(model, "BikeSeat", Vector3.new(0.85, 0.18, 1.15), CFrame.new(0, 2.66, 1.0) * CFrame.Angles(math.rad(-6), 0, 0), Color3.fromRGB(122, 86, 58), Enum.Material.Fabric, nil, true)

	-- Rotating cranks, pedals, and a fixed chain guard.
	local crankGroup = buildCrank(model, bottomBracket)
	makePart(model, "ChainGuard", Vector3.new(0.08, 0.5, 1.5), CFrame.new(-0.22, 1.28, 0.78) * CFrame.Angles(math.rad(6), 0, 0), FRAME_TEAL, Enum.Material.Metal, nil, false)

	-- Front basket with a sage cloth and a few apples.
	for _, side in { -1, 1 } do
		tubeBetween(model, "BasketStrut", Vector3.new(side * 0.12, 2.3, -1.35), Vector3.new(side * 0.45, 2.05, -1.8), 0.08, STEEL, Enum.Material.Metal)
	end
	makePart(model, "Basket", Vector3.new(1.35, 0.95, 0.95), CFrame.new(0, 2.5, -1.95), WOOD_LIGHT, Enum.Material.WoodPlanks, nil, true)
	makePart(model, "BasketRim", Vector3.new(1.48, 0.16, 1.08), CFrame.new(0, 3.0, -1.95), WOOD_DARK, Enum.Material.Wood, nil, false)
	makePart(model, "BasketCloth", Vector3.new(1.2, 0.26, 0.85), CFrame.new(0, 3.08, -1.95), Color3.fromRGB(137, 158, 116), Enum.Material.Fabric, nil, false)
	for index, applePos in { Vector3.new(-0.3, 3.28, -2.05), Vector3.new(0.28, 3.28, -1.85), Vector3.new(0, 3.36, -2.0) } do
		makePart(
			model,
			"BasketApple",
			Vector3.new(0.32, 0.32, 0.32),
			CFrame.new(applePos),
			if index == 2 then Color3.fromRGB(140, 180, 96) else Color3.fromRGB(220, 96, 84),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball,
			false
		)
	end

	-- Kickstand resting toward the ground when parked.
	tubeBetween(model, "Kickstand", Vector3.new(-0.22, 1.3, 0.35), Vector3.new(-0.66, 0.06, 0.58), 0.09, STEEL, Enum.Material.Metal)

	-- Remember each part's parked collision setting for parkRide, then build
	-- two joint kinds:
	--   * Motor6D spin joints on the wheels and crank so the client can animate
	--     them locally while ridden.
	--   * rigid WeldConstraints for every static frame part (and wheel spokes
	--     to their hubs) so the parked assembly never comes apart on respawn.
	for _, part in bikeParts do
		part:SetAttribute("ParkedCollide", part.CanCollide)
	end

	local grouped: { [BasePart]: boolean } = {}
	local spinGroups = { frontGroup, rearGroup, crankGroup }
	for _, group in spinGroups do
		grouped[group.Hub] = true
		local motor = Instance.new("Motor6D")
		motor.Name = group.JointName
		motor.Part0 = root
		motor.Part1 = group.Hub
		motor.C0 = root.CFrame:Inverse() * group.Hub.CFrame
		motor.C1 = CFrame.new()
		motor.Parent = group.Hub
		for _, child in group.Parts do
			grouped[child] = true
			local spinWeld = Instance.new("WeldConstraint")
			spinWeld.Name = "BikeSpinWeld"
			spinWeld.Part0 = group.Hub
			spinWeld.Part1 = child
			spinWeld.Parent = child
		end
	end

	for _, part in bikeParts do
		if part ~= root and not grouped[part] then
			local weld = Instance.new("WeldConstraint")
			weld.Name = "BikeFrameWeld"
			weld.Part0 = root
			weld.Part1 = part
			weld.Parent = part
		end
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RideBike"
	prompt.ActionText = "Ride Bike"
	prompt.ObjectText = "Cove Bike"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Parent = seat

	return model, root, seat, prompt
end

local function parkRide(toHome: boolean)
	local state = rideState
	if not state then
		return
	end
	rideState = nil

	if state.DiedConn then
		state.DiedConn:Disconnect()
	end
	if state.Weld then
		state.Weld:Destroy()
	end

	local model = bikeModel
	local rootPart = bikeRoot
	if not model or not rootPart then
		return
	end
	local mountWeld = rootPart:FindFirstChild("BikeMountWeld")
	if mountWeld then
		mountWeld:Destroy()
	end

	local player = state.Player
	if player.Parent then
		player:SetAttribute("RidingBike", nil)
	end

	-- Restore the rider's own speeds (admins keep at least their bonus).
	local humanoid = state.Humanoid
	if humanoid.Parent and player.Character == state.Character then
		local walkSpeed = state.WalkSpeed
		if player:GetAttribute("AdminMode") == true then
			walkSpeed = math.max(walkSpeed, 18)
		end
		humanoid.WalkSpeed = walkSpeed
		humanoid.JumpHeight = state.JumpHeight
		local humanoidAny: any = humanoid
		humanoidAny.JumpPower = state.JumpPower
	end

	-- Reset any client-only wheel/crank rotation before re-anchoring so the
	-- parked bike has both wheels upright.
	if model and rootPart then
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("Motor6D") then
				descendant.Transform = CFrame.new()
			end
		end
	end

	-- Settle the bike on the ground where it stops (or send it home), with
	-- collisions back on and the server owning physics again.
	local targetPivot: CFrame
	if toHome then
		targetPivot = homePivot
	else
		local current = model:GetPivot()
		local groundY = raycastGroundY(current.Position.X, current.Position.Z)
		if groundY then
			targetPivot = pivotAt(current.Position.X, groundY, current.Position.Z, yawFromCFrame(current))
		else
			targetPivot = current
		end
	end
	for _, part in bikeParts do
		setNetworkOwner(part, nil)
	end
	model:PivotTo(targetPivot)
	for _, part in bikeParts do
		part.Anchored = true
		part.CanCollide = false
		part.Massless = part == rootPart
	end
	if bikePrompt then
		bikePrompt.Enabled = true
	end

	if player.Parent and humanoid.Health > 0 then
		toast(player, "Cove Bike parked.", "success")
	end
end

local function mountBike(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not rootPart or not rootPart:IsA("BasePart") then
		return
	end
	local model = bikeModel
	local bikeRootPart = bikeRoot
	if not model or not bikeRootPart then
		return
	end
	if (rootPart.Position - model:GetPivot().Position).Magnitude > 14 then
		toast(player, "Move closer to the Cove Bike to ride it.", "info")
		return
	end

	local state: RideState = {
		Player = player,
		Character = character,
		Humanoid = humanoid,
		WalkSpeed = humanoid.WalkSpeed,
		JumpPower = humanoid.JumpPower,
		JumpHeight = humanoid.JumpHeight,
		MountedAt = os.clock(),
		Weld = nil,
		DiedConn = nil,
	}

	-- Place the bike under the rider, then weld the assembly to the root so
	-- it follows every step. Parts stop colliding so slopes never snag the
	-- wheels, and the rider's client simulates the assembly.
	local flatRoot = CFrame.new(rootPart.Position) * CFrame.Angles(0, yawFromCFrame(rootPart.CFrame), 0)
	-- The saddle sits BIKE_SEAT_Z behind the model pivot, so push the bike that
	-- far forward and keep the wheels level with the character's feet.
	model:PivotTo(flatRoot * CFrame.new(0, MOUNT_OFFSET_Y, -BIKE_SEAT_Z))
	for _, part in bikeParts do
		part.Anchored = false
		part.CanCollide = false
		part.Massless = true
		setNetworkOwner(part, player)
	end
	local weld = Instance.new("WeldConstraint")
	weld.Name = "BikeMountWeld"
	weld.Part0 = rootPart
	weld.Part1 = bikeRootPart
	weld.Parent = bikeRootPart
	state.Weld = weld
	state.DiedConn = humanoid.Died:Connect(function()
		parkRide(false)
	end)
	rideState = state

	humanoid.WalkSpeed = RIDE_WALK_SPEED
	humanoid.JumpHeight = RIDE_JUMP_HEIGHT
	local humanoidAny: any = humanoid
	humanoidAny.JumpPower = RIDE_JUMP_POWER
	if bikePrompt then
		bikePrompt.Enabled = false
	end
	player:SetAttribute("RidingBike", true)
	toast(player, "Cove Bike mounted! Ride the trails. Press E to park.", "success")
end

local function onRidePrompt(player: Player)
	local state = rideState
	if state then
		if state.Player ~= player then
			toast(player, "Someone is already riding the Cove Bike.", "info")
			return
		end
		if os.clock() - state.MountedAt < MOUNT_ARM_DELAY then
			return
		end
		parkRide(false)
		return
	end
	mountBike(player)
end

local function onParkRequest(player: Player)
	local state = rideState
	if not state or state.Player ~= player then
		return
	end
	if os.clock() - state.MountedAt < PARK_KEY_GRACE then
		return
	end
	parkRide(false)
end

local function hookPlayer(player: Player)
	if hookedPlayers[player] then
		return
	end
	hookedPlayers[player] = true
	player.CharacterRemoving:Connect(function()
		-- Death is handled immediately by the Died connection; this deferred
		-- sweep catches any other character removal (reset, leave races).
		task.delay(0.25, function()
			local state = rideState
			if state and state.Player == player then
				parkRide(false)
			end
		end)
	end)
end

function TransportService.init()
	if initialised then
		return
	end
	initialised = true

	local existing = Workspace:FindFirstChild("CoveBike")
	if existing then
		existing:Destroy()
	end
	bikeParts = {}

	local homeGroundY = raycastGroundY(HOME_X, HOME_Z) or (raycastGroundY(0, 0) or 0)
	homePivot = pivotAt(HOME_X, homeGroundY, HOME_Z, HOME_YAW)

	local model, rootPart, _, prompt = buildBike()
	bikeModel = model
	bikeRoot = rootPart
	bikePrompt = prompt
	model:PivotTo(homePivot)
	model.Parent = Workspace
	prompt.Triggered:Connect(onRidePrompt)
	Net.on(Net.Events.ParkBike, onParkRequest)

	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in Players:GetPlayers() do
		hookPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		hookedPlayers[player] = nil
		local state = rideState
		if state and state.Player == player then
			parkRide(true)
		end
	end)

	print("[SaltpineCove][Transport] Cove Bike ready by the farm")
end

return TransportService
