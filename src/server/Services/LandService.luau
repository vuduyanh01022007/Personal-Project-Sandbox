--!strict
-- Phase 4 land expansion. Two scenic zones are gated behind Coins + Phase 3
-- materials. The server owns ownership, barriers, and plot registration so a
-- client can never farm a zone it has not claimed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local LandConfig = require(Config:WaitForChild("LandConfig"))
local EconomyConfig = require(Config:WaitForChild("EconomyConfig"))
local EnvironmentConfig = require(Config:WaitForChild("EnvironmentConfig"))

local Utils = Shared:WaitForChild("Utils")
local Proximity = require(Utils:WaitForChild("Proximity"))

local EnvironmentService = require(script.Parent.EnvironmentService)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local FarmingService = require(script.Parent.FarmingService)

local LandService = {}

local ZONE_FOLDER_NAME = "ExpansionZones"
local zoneModels: { [string]: Model } = {}
local plotsSpawned: { [string]: boolean } = {}
local initialised = false

local WOOD = Color3.fromRGB(132, 99, 67)
local WOOD_DARK = Color3.fromRGB(96, 71, 48)
local ROPE = Color3.fromRGB(198, 174, 133)
local STONE = Color3.fromRGB(124, 124, 118)
local GRASS = Color3.fromRGB(92, 132, 76)

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = canCollide ~= false
	part.CanTouch = false
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function makeLabelBoard(parent: Instance, cframe: CFrame, title: string, subtitle: string)
	local board = makePart(parent, "DeedBoard", Vector3.new(6.2, 2.6, 0.35), cframe, Color3.fromRGB(236, 226, 204), Enum.Material.WoodPlanks)
	-- Text on both faces: Front (-Z rotated by the deed yaw) faces the farm
	-- approach, and the Back face repeats it for players leaving the plot.
	for _, faceInfo in {
		{ Face = Enum.NormalId.Front, Name = "DeedText" },
		{ Face = Enum.NormalId.Back, Name = "DeedTextBack" },
	} do
		local gui = Instance.new("SurfaceGui")
		gui.Name = faceInfo.Name
		gui.Face = faceInfo.Face
		gui.CanvasSize = Vector2.new(570, 240)
		-- Keep the deed readable in terrace shade and at night.
		gui.LightInfluence = 0
		gui.Parent = board

		local titleLabel = Instance.new("TextLabel")
		titleLabel.Size = UDim2.new(1, -24, 0, 132)
		titleLabel.Position = UDim2.fromOffset(12, 18)
		titleLabel.BackgroundTransparency = 1
		titleLabel.Font = Enum.Font.GothamBold
		titleLabel.TextScaled = true
		titleLabel.TextWrapped = true
		titleLabel.TextColor3 = Color3.fromRGB(58, 56, 50)
		titleLabel.Text = title
		titleLabel.Parent = gui

		local subtitleLabel = Instance.new("TextLabel")
		subtitleLabel.Size = UDim2.new(1, -24, 0, 62)
		subtitleLabel.Position = UDim2.fromOffset(12, 154)
		subtitleLabel.BackgroundTransparency = 1
		subtitleLabel.Font = Enum.Font.GothamMedium
		subtitleLabel.TextScaled = true
		subtitleLabel.TextWrapped = true
		subtitleLabel.TextColor3 = Color3.fromRGB(84, 94, 74)
		subtitleLabel.Text = subtitle
		subtitleLabel.Parent = gui
	end
	return board
end

local function plotPositions(zone: Types.LandZoneDef): { Vector3 }
	return LandConfig.plotPositions(zone)
end

local function spawnPlots(zone: Types.LandZoneDef)
	if plotsSpawned[zone.Id] then
		return
	end
	plotsSpawned[zone.Id] = true
	for index, position in plotPositions(zone) do
		FarmingService.registerExpansionPlot(position, zone.Id, index)
	end
end

-- The baseplate top is not guaranteed to be Y=0: the project file places it at
-- 0 while Studio can report 1. Every platform Y is measured instead of assumed,
-- because zone.Center only says where the plots go, not where the ground is.
local function groundYAt(x: number, z: number): number
	local ignore: { Instance } = {}
	for _, name in { ZONE_FOLDER_NAME, "SaltpineScenery", "SaltpineTrails" } do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local result = Workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -1000, 0), params)
	if result then
		return result.Position.Y
	end
	return 0
end

-- Lowest ground under a footprint, so a solid slab can never leave a floating
-- corner over uneven terrain.
local function groundYUnder(x: number, z: number, halfX: number, halfZ: number): number
	local lowest = groundYAt(x, z)
	for _, offset in {
		Vector3.new(-halfX, 0, -halfZ),
		Vector3.new(halfX, 0, -halfZ),
		Vector3.new(-halfX, 0, halfZ),
		Vector3.new(halfX, 0, halfZ),
	} do
		lowest = math.min(lowest, groundYAt(x + offset.X, z + offset.Z))
	end
	return lowest
end

-- Keeps a piece's designed top while carrying its bottom down to real ground.
local function makeGroundedPart(
	parent: Instance,
	name: string,
	width: number,
	depth: number,
	topY: number,
	x: number,
	z: number,
	color: Color3,
	material: Enum.Material,
	yaw: number?
)
	local groundY = groundYAt(x, z)
	local bottomY = math.min(groundY, topY - 0.1)
	local cframe = CFrame.new(x, (topY + bottomY) * 0.5, z)
	if yaw then
		cframe *= CFrame.Angles(0, yaw, 0)
	end
	makePart(parent, name, Vector3.new(width, topY - bottomY, depth), cframe, color, material)
end

local function buildCliffsidePlatform(model: Model, zone: Types.LandZoneDef)
	local centerX, centerZ = zone.Center.X, zone.Center.Z
	local groundY = groundYUnder(centerX, centerZ, 19, 16)
	-- The walking surface stays where the expansion plots expect it (plot
	-- centres come from zone.Center), but it never sinks below the ground.
	local topY = math.max(zone.Center.Y - 0.5, groundY + 0.5)
	local baseBottom = math.min(groundY, topY - 0.4)
	makePart(
		model,
		"TerraceBase",
		Vector3.new(38, topY - baseBottom, 32),
		CFrame.new(centerX, (topY + baseBottom) * 0.5, centerZ),
		STONE,
		Enum.Material.Cobblestone
	)
	makePart(
		model,
		"TerraceGrass",
		Vector3.new(38.4, 0.6, 32.4),
		CFrame.new(centerX, topY - 0.3, centerZ),
		GRASS,
		Enum.Material.Grass
	)
	for _, offset in {
		Vector3.new(-15.9, 0, -12.9),
		Vector3.new(15.9, 0, -12.9),
		Vector3.new(-15.9, 0, 12.9),
		Vector3.new(15.9, 0, 12.9),
	} do
		-- Corner boulders keep their visible tops but are carried to ground so
		-- no corner hangs in the air.
		makeGroundedPart(
			model,
			"RimStone",
			4.2,
			4.2,
			topY + 1.6,
			centerX + offset.X,
			centerZ + offset.Z,
			Color3.fromRGB(112, 112, 106),
			Enum.Material.Rock,
			math.rad(offset.X + offset.Z)
		)
	end

	-- Four broad stone steps so the terrace can be walked up comfortably. Each
	-- step is a solid block from the ground, not a slab in the air.
	for step = 1, 4 do
		local stepTop = groundY + (topY - groundY) * (step / 4)
		makeGroundedPart(
			model,
			"TerraceStep",
			6.5,
			2.6,
			stepTop,
			centerX - 21.5,
			centerZ - 6 + step * 2.6,
			STONE,
			Enum.Material.Cobblestone
		)
	end
	return topY
end

local function buildCoastalPatch(model: Model, zone: Types.LandZoneDef)
	local width = 44
	local depth = 28
	local centerX, centerZ = zone.Center.X, zone.Center.Z
	local topY = zone.Center.Y - 0.5
	local groundY = groundYUnder(centerX, centerZ, width * 0.5, depth * 0.5)
	local soilBottom = math.min(groundY, topY - 0.1)
	makePart(
		model,
		"OrchardSoil",
		Vector3.new(width, topY - soilBottom, depth),
		CFrame.new(centerX, (topY + soilBottom) * 0.5, centerZ),
		Color3.fromRGB(105, 128, 74),
		Enum.Material.Grass
	)
	-- Low slate curb. After the zone is claimed the rope fence is removed, and
	-- without this the grass bed reads as part of the baseplate.
	for _, z in { -depth / 2, depth / 2 } do
		makeGroundedPart(model, "OrchardRim", width + 0.6, 0.6, topY + 0.35, centerX, centerZ + z, STONE, Enum.Material.Slate)
	end
	for _, x in { -width / 2, width / 2 } do
		makeGroundedPart(model, "OrchardRim", 0.6, depth, topY + 0.35, centerX + x, centerZ, STONE, Enum.Material.Slate)
	end
	for index = 1, 4 do
		local x = centerX - 16.5 + (index - 1) * 11
		makeGroundedPart(
			model,
			"OrchardStone",
			2.2,
			2.2,
			topY + 0.75,
			x,
			centerZ - 12,
			Color3.fromRGB(146, 142, 132),
			Enum.Material.Rock
		)
	end
	return topY
end

local function buildFence(zone: Types.LandZoneDef, gate: Model)
	local width = if zone.Id == "zone_cliffside_farm" then 38 else 44
	local depth = if zone.Id == "zone_cliffside_farm" then 32 else 28
	local topY = zone.Center.Y - 0.5
	local corners = {
		Vector3.new(zone.Center.X - width / 2, topY, zone.Center.Z - depth / 2),
		Vector3.new(zone.Center.X + width / 2, topY, zone.Center.Z - depth / 2),
		Vector3.new(zone.Center.X + width / 2, topY, zone.Center.Z + depth / 2),
		Vector3.new(zone.Center.X - width / 2, topY, zone.Center.Z + depth / 2),
	}
	for index, corner in corners do
		-- The fence is decorative: physical blocking is shared between players,
		-- so the server gates the land through planting rules instead.
		makePart(gate, "FencePost", Vector3.new(0.7, 4.4, 0.7), CFrame.new(corner), WOOD_DARK, Enum.Material.Wood, false)
		local nextCorner = corners[(index % #corners) + 1]
		local midpoint = (corner + nextCorner) * 0.5
		local length = (nextCorner - corner).Magnitude
		local angle = math.atan2(nextCorner.Z - corner.Z, nextCorner.X - corner.X)
		makePart(
			gate,
			"FenceRail",
			Vector3.new(length, 0.18, 0.18),
			CFrame.new(midpoint + Vector3.new(0, 2.6, 0)) * CFrame.Angles(0, -angle, 0),
			WOOD,
			Enum.Material.Wood,
			false
		)
		makePart(
			gate,
			"FenceRope",
			Vector3.new(length, 0.1, 0.1),
			CFrame.new(midpoint + Vector3.new(0, 1.8, 0)) * CFrame.Angles(0, -angle, 0),
			ROPE,
			Enum.Material.Fabric,
			false
		)
	end
end

local function buildDeedSign(zone: Types.LandZoneDef, parent: Instance)
	-- The deed stands outside the locked rope, at the front corner of the plot
	-- so it reads as an entrance sign instead of an obstacle inside the farm.
	local base = zone.SignPosition
	local yaw = CFrame.Angles(0, math.rad(zone.SignYaw), 0)
	local facing = yaw.LookVector
	-- Tall post and high board: centre 8.15 with a 2.6-tall board puts its
	-- bottom at 6.85 over the sign base, clear of heads, and the 0.45
	-- facing offset (post half 0.25 + board half 0.175 = 0.425) clears the
	-- post face instead of embedding the board in it. The prompt stays on
	-- the board at its existing 12-stud reach, well within range from the
	-- ground where players read it.
	makePart(
		parent,
		"LandDeedPost",
		Vector3.new(0.5, 9.4, 0.5),
		CFrame.new(base + Vector3.new(0, 4.7, 0)),
		WOOD_DARK,
		Enum.Material.Wood
	)
	local boardCFrame = CFrame.new(base + Vector3.new(0, 8.15, 0) + facing * 0.45) * yaw
	local board = makeLabelBoard(
		parent,
		boardCFrame,
		zone.DisplayName,
		`Expansion Farm · {zone.PlotCount} plots`
	)

	local prompt = Instance.new("ProximityPrompt")


	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Name = "ClaimLand"
	prompt.ActionText = "Inspect Land"
	prompt.ObjectText = zone.DisplayName
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = board
	return prompt
end

-- A lantern post on the platform top near the deed corner, registered
-- with EnvironmentService so it follows the shared night/rain lamp state.
-- The spot is 2 studs inside the front edge and clear of the plot frames
-- (nearest plot centre is still about 8 studs away) and of the rim/curb.
local function buildExpansionLantern(model: Model, zone: Types.LandZoneDef, topY: number)
	local offset = if zone.Id == "zone_cliffside_farm" then Vector3.new(-8, 0, 14) else Vector3.new(-10, 0, 12)
	local x = zone.Center.X + offset.X
	local z = zone.Center.Z + offset.Z

	makePart(model, "ExpansionLanternBase", Vector3.new(1.0, 0.24, 1.0), CFrame.new(x, topY + 0.12, z), STONE, Enum.Material.Slate)
	makePart(model, "ExpansionLanternPost", Vector3.new(0.26, 3.6, 0.26), CFrame.new(x, topY + 1.95, z), WOOD_DARK, Enum.Material.Wood)
	makePart(model, "ExpansionLanternTray", Vector3.new(0.78, 0.1, 0.78), CFrame.new(x, topY + 3.45, z), WOOD_DARK, Enum.Material.Wood, false)

	local glass = makePart(
		model,
		"ExpansionLanternGlass",
		Vector3.new(0.62, 0.62, 0.62),
		CFrame.new(x, topY + 3.82, z),
		EnvironmentConfig.LampOffColor,
		Enum.Material.SmoothPlastic,
		false
	)
	glass.Transparency = 0.12
	glass.CastShadow = false
	makePart(model, "ExpansionLanternCap", Vector3.new(0.9, 0.12, 0.9), CFrame.new(x, topY + 4.22, z), WOOD_DARK, Enum.Material.Wood, false)
	for _, cageOffset in { Vector3.new(-0.39, 0, 0), Vector3.new(0.39, 0, 0), Vector3.new(0, 0, -0.39), Vector3.new(0, 0, 0.39) } do
		makePart(
			model,
			"ExpansionLanternCage",
			Vector3.new(0.05, 0.74, 0.05),
			CFrame.new(x + cageOffset.X, topY + 3.82, z + cageOffset.Z),
			Color3.fromRGB(72, 68, 60),
			Enum.Material.Metal,
			false
		)
	end

	local light = Instance.new("PointLight")
	light.Name = "LampGlow"
	light.Color = EnvironmentConfig.LampLightColor
	light.Brightness = 2.8
	light.Range = 20
	light.Shadows = false
	light.Enabled = false
	light.Parent = glass
	EnvironmentService.registerLamp(glass, light)
end

local function buildZone(zone: Types.LandZoneDef)
	local existing = Workspace:FindFirstChild(ZONE_FOLDER_NAME)
	local root: Folder
	if existing and existing:IsA("Folder") then
		root = existing
	else
		root = Instance.new("Folder")
		root.Name = ZONE_FOLDER_NAME
		root.Parent = Workspace
	end

	local model = Instance.new("Model")
	model.Name = zone.Id
	model:SetAttribute("ZoneId", zone.Id)
	model.Parent = root
	zoneModels[zone.Id] = model

	local topY = if zone.Id == "zone_cliffside_farm"
		then buildCliffsidePlatform(model, zone)
		else buildCoastalPatch(model, zone)

	local gate = Instance.new("Model")
	gate.Name = "LockedBarrier"
	gate.Parent = model
	buildFence(zone, gate)

	local prompt = buildDeedSign(zone, model)
	buildExpansionLantern(model, zone, topY)
	prompt.Triggered:Connect(function(player: Player)
		if player.Parent then
			Net.fireClient(player, Net.Events.OpenPanel, "Land")
		end
	end)
end

local function syncZones(player: Player)
	local data = DataService.getData(player)
	if data then
		for zoneId, owned in data.UnlockedZones do
			if owned then
				local zone = LandConfig.getZone(zoneId)
				if zone then
					spawnPlots(zone)
				end
			end
		end
	end
	-- Expansion plots are registered after FarmingService restored this player,
	-- so re-run the restore now that the plots exist on this server.
	FarmingService.refreshPlotForOwner(player)

	Net.fireClient(player, Net.Events.ZonesSync, {
		Unlocked = if data then data.UnlockedZones else {},
	})
end

local function hasMaterials(player: Player, materials: { [string]: number }): boolean
	for itemId, needed in materials do
		if InventoryService.count(player, itemId) < needed then
			return false
		end
	end
	return true
end

local function unlock(player: Player, rawZoneId: any)
	if typeof(rawZoneId) ~= "string" then
		return
	end
	local zone = LandConfig.getZone(rawZoneId)
	if not zone then
		return
	end
	local data = DataService.getData(player)
	if not data then
		Net.fireClient(player, Net.Events.Toast, "Your deed book is still being unpacked.", "info")
		return
	end
	if data.UnlockedZones[zone.Id] then
		Net.fireClient(player, Net.Events.Toast, "You already own this land.", "info")
		return
	end
	if not Proximity.isNear(player, zone.SignPosition, 16) then
		Net.fireClient(player, Net.Events.Toast, "Walk up to the deed sign to claim this land.", "info")
		return
	end
	if data.Coins - zone.Cost < EconomyConfig.MinimumCoins then
		Net.fireClient(
			player,
			Net.Events.Toast,
			`You need {zone.Cost + EconomyConfig.MinimumCoins - data.Coins} more Coins to claim {zone.DisplayName} (and keep {EconomyConfig.MinimumCoins} in reserve).`,
			"error"
		)
		return
	end
	if not hasMaterials(player, zone.Materials) then
		Net.fireClient(player, Net.Events.Toast, "You are missing the deed materials for this land.", "error")
		return
	end

	local removed: { [string]: number } = {}
	for itemId, needed in zone.Materials do
		if not InventoryService.remove(player, itemId, needed, false) then
			for removedId, removedCount in removed do
				InventoryService.add(player, removedId, removedCount, false)
			end
			InventoryService.sync(player)
			Net.fireClient(player, Net.Events.Toast, "The claim could not be completed.", "error")
			return
		end
		removed[itemId] = needed
	end
	data.Coins -= zone.Cost
	data.UnlockedZones[zone.Id] = true

	spawnPlots(zone)
	FarmingService.refreshPlotForOwner(player)

	Net.fireClient(player, Net.Events.CoinsChanged, data.Coins)
	InventoryService.sync(player)
	syncZones(player)
	Net.fireClient(player, Net.Events.Toast, `Claimed {zone.DisplayName}! {zone.PlotCount} new plots are ready.`, "success")
end

function LandService.init()
	if initialised then
		return
	end
	initialised = true

	-- A place saved during Play can contain duplicate fences, signs, and
	-- prompts. Rebuild the whole folder once on server start.
	local stale = Workspace:FindFirstChild(ZONE_FOLDER_NAME)
	if stale then
		stale:Destroy()
	end

	for _, zone in LandConfig.Zones do
		buildZone(zone)
	end

	Net.on(Net.Events.LandUnlockRequest, unlock)
	DataService.onPlayerDataLoaded(function(player: Player)
		syncZones(player)
	end)
	DataService.forEachLoadedPlayer(function(player: Player)
		syncZones(player)
	end)
	print("[SaltpineCove][Land] expansion zones ready")
end

return LandService
