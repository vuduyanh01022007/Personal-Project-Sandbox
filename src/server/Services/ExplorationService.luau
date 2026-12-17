--!strict
-- Phase 3 exploration: auto-generated mountain and coast test biomes, forage
-- spawn points, weighted loot rolls, server-validated collection, and respawns.
--
-- All collection is server-authoritative. The client only sends a node id.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ExplorationConfig = require(Config:WaitForChild("ExplorationConfig"))
local EnvironmentConfig = require(Config:WaitForChild("EnvironmentConfig"))
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))
local TreeModels = require(Shared:WaitForChild("Models"):WaitForChild("TreeModels"))

local InventoryService = require(script.Parent.InventoryService)
local ToolService = require(script.Parent.ToolService)
local JournalService = require(script.Parent.JournalService)
local EnvironmentService = require(script.Parent.EnvironmentService)
local OnboardingService = require(script.Parent.OnboardingService)
local ZONE_FOLDER = "ExplorationZones"
local ZONE_VERSION = 2
local FORAGE_DISTANCE = 16

type NodeRuntime = {
	NodeId: string,
	Biome: Types.Biome,
	Model: Model,
	Anchor: BasePart,
	Prompt: ProximityPrompt,
	ItemId: string,
	Available: boolean,
	Generation: number,
	Visual: Model?,
}

local nodesById: { [string]: NodeRuntime } = {}
local lastForageAt: { [Player]: number } = {}
local initialised = false

local ExplorationService = {}

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
	canCollide: boolean?,
	canQuery: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = canCollide == true
	part.CanTouch = false
	part.CanQuery = canQuery == true
	part.Material = material
	part.Color = color
	if shape then
		part.Shape = shape
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function addSphere(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local part = makePart(parent, name, size, cframe, color, material, nil, canCollide, false)
	local mesh = Instance.new("SpecialMesh")
	mesh.Name = "StretchSphere"
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

local function groundYAt(x: number, z: number, excludeZones: boolean): number
	local params = RaycastParams.new()
	if excludeZones then
		local folder = Workspace:FindFirstChild(ZONE_FOLDER)
		if folder then
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { folder }
		end
	end
	-- The coastline now runs out past the baseplate. Never raycast the open sea
	-- or the result snaps to FallenPartsDestroyHeight.
	local result = Workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -1000, 0), params)
	if result then
		return result.Position.Y
	end
	return 0
end

local function buildOceanFloor(folder: Folder, baseY: number)
	-- A stepped shelf that keeps falling toward the horizon, so the sea never
	-- shows an edge or a flat "table" in the distance.
	local near = makePart(
		folder,
		"SeaBed",
		Vector3.new(220, 0.1, 90),
		CFrame.new(0, baseY - 0.7, -200),
		Color3.fromRGB(34, 70, 80),
		Enum.Material.SmoothPlastic,
		nil,
		false,
		false
	)
	near.CastShadow = false

	-- The sea floor starts at the waterline and steps down. At this scale the
	-- surface is opaque enough that a floor floating above the seabed reads as
	-- a pale band, so every shelf is deeper than the pier pilings.
	makePart(
		folder,
		"CoastSeaBed",
		Vector3.new(2800, 0.1, 100),
		CFrame.new(0, baseY - 1.0, -295),
		Color3.fromRGB(37, 78, 86),
		Enum.Material.SmoothPlastic,
		nil,
		false,
		false
	).CastShadow = false

	-- Deep water starts at the old pier end and runs out to the horizon.
	makePart(
		folder,
		"DeepSeaBed",
		Vector3.new(3600, 0.1, 1800),
		CFrame.new(0, baseY - 3.4, -1145),
		Color3.fromRGB(21, 47, 58),
		Enum.Material.SmoothPlastic,
		nil,
		false,
		false
	).CastShadow = false

	-- Side shelves widen the visible water beyond the beach's 200-stud span.
	for _, side in { -1, 1 } do
		makePart(
			folder,
			"SeaBedShelf",
			Vector3.new(900, 0.1, 90),
			CFrame.new(side * 560, baseY - 1.0, -200),
			Color3.fromRGB(30, 62, 72),
			Enum.Material.SmoothPlastic,
			nil,
			false,
			false
		).CastShadow = false
	end
end

-- The ocean surface is a stack of wide planes so it can continue far past the
-- 768-stud baseplate without a visible seam. The client animates gentle swells
-- on these named parts.
local function buildSea(folder: Folder, baseY: number)
	local waterColor = Color3.fromRGB(64, 140, 160)
	local shelves = {
		{ Name = "SeaWater", Size = Vector3.new(220, 0.3, 90), Center = Vector3.new(0, baseY + 0.3, -200) },
		{ Name = "SeaWaterShelfWest", Size = Vector3.new(900, 0.3, 90), Center = Vector3.new(-560, baseY + 0.3, -200) },
		{ Name = "SeaWaterShelfEast", Size = Vector3.new(900, 0.3, 90), Center = Vector3.new(560, baseY + 0.3, -200) },
		-- The deep sheet starts right where the 768-stud plate ends, then runs
		-- far past it, so there is no visible strip of void at the map edge.
		-- Sheets abut edge-to-edge (near/side shelves end at z=-245 where the
		-- shoulder begins; the deep sheet begins where the shoulder ends) so
		-- the enlarged ocean stays seam-free without z-fighting overlaps.
		{ Name = "SeaWaterShoulder", Size = Vector3.new(3400, 0.3, 1200), Center = Vector3.new(0, baseY + 0.3, -845) },
		{ Name = "SeaWaterDeep", Size = Vector3.new(3600, 0.3, 1800), Center = Vector3.new(0, baseY + 0.3, -2345) },
	}
	for _, shelf in shelves do
		local water = makePart(
			folder,
			shelf.Name,
			shelf.Size,
			CFrame.new(shelf.Center),
			waterColor,
			Enum.Material.SmoothPlastic,
			nil,
			false,
			true
		)
		water.Transparency = 0.3
		water.Reflectance = 0.03
		water.CastShadow = false
		CollectionService:AddTag(water, "FishingZone")
	end
end

-- Invisible safety walls keep players on the beach, the pier, and the land:
-- a shoreline barrier at the waterline (with a gap aligned to the pier deck
-- so the pier stays usable), pier end/side closures so nobody can leap from
-- the deck into deep water, and a perimeter box around the ocean shelf.
-- All walls are 16 studs tall (baseY-2 .. baseY+14), far above a jump, and
-- CanQuery=false so ground/forage raycasts pass straight through them.
local function buildOceanBarriers(folder: Folder, baseY: number)
	local barrierFolder = Instance.new("Folder")
	barrierFolder.Name = "OceanBarriers"
	barrierFolder.Parent = folder

	local wallY = baseY + 6
	local walls: { { Center: Vector3, Size: Vector3 } } = {
		-- Shoreline at z=-166, split around the pier gap (deck x -6.4..6.4).
		{ Center = Vector3.new(-348.2, wallY, -166), Size = Vector3.new(683.6, 16, 1) },
		{ Center = Vector3.new(348.2, wallY, -166), Size = Vector3.new(683.6, 16, 1) },
		-- Pier pocket: end wall just past the deck end (z=-206) and side
		-- walls just outside the deck edges, so the pier stays walkable.
		{ Center = Vector3.new(0, wallY, -212), Size = Vector3.new(14, 16, 1) },
		{ Center = Vector3.new(-7, wallY, -189), Size = Vector3.new(1, 16, 46) },
		{ Center = Vector3.new(7, wallY, -189), Size = Vector3.new(1, 16, 46) },
		-- Outer ocean perimeter: south wall and side walls at x=+/-690.
		{ Center = Vector3.new(0, wallY, -1100), Size = Vector3.new(1380, 16, 1) },
		{ Center = Vector3.new(-690, wallY, -633), Size = Vector3.new(1, 16, 934) },
		{ Center = Vector3.new(690, wallY, -633), Size = Vector3.new(1, 16, 934) },
	}
	for _, wall in walls do
		local part = makePart(
			barrierFolder,
			"OceanBarrier",
			wall.Size,
			CFrame.new(wall.Center),
			Color3.fromRGB(255, 255, 255),
			Enum.Material.SmoothPlastic,
			nil,
			true,
			false
		)
		part.Transparency = 1
		part.CastShadow = false
	end
end

local function _buildPine(parent: Instance, x: number, z: number, height: number, radius: number)
	local gy = groundYAt(x, z, false)
	local model = Instance.new("Model")
	model.Name = "MountainPine"

	makePart(
		model,
		"Trunk",
		Vector3.new(height * 0.75, 1.0, 1.0),
		CFrame.new(x, gy + height * 0.38, z) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(101, 76, 54),
		Enum.Material.Wood,
		Enum.PartType.Cylinder,
		true,
		false
	)
	for tier = 1, 3 do
		local tierY = gy + height * (0.3 + tier * 0.15)
		local tierRadius = radius * (1.2 - tier * 0.22)
		makePart(
			model,
			"PineTier",
			Vector3.new(2.0, tierRadius * 2, tierRadius * 2),
			CFrame.new(x, tierY, z) * CFrame.Angles(0, 0, math.rad(90)),
			if tier % 2 == 0 then Color3.fromRGB(69, 112, 72) else Color3.fromRGB(55, 92, 62),
			Enum.Material.Grass,
			Enum.PartType.Cylinder,
			false,
			false
		)
	end
	model.Parent = parent
end

local function _buildRock(parent: Instance, x: number, z: number, size: number)
	local gy = groundYAt(x, z, false)
	addSphere(
		parent,
		"MountainRock",
		Vector3.new(size, size * 0.7, size * 0.9),
		CFrame.new(x, gy + size * 0.3, z) * CFrame.Angles(0, math.rad(math.random(0, 360)), 0),
		Color3.fromRGB(118, 118, 108),
		Enum.Material.Slate,
		true
	)
end

local function _buildBroadleaf(parent: Instance, position: Vector3, rng: Random)
	local gy = groundYAt(position.X, position.Z, false)
	local model = Instance.new("Model")
	model.Name = "MountainBroadleaf"
	local height = rng:NextNumber(10, 15)

	makePart(
		model,
		"Trunk",
		Vector3.new(height, 1.2, 1.2),
		CFrame.new(position.X, gy + height * 0.5, position.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(101, 76, 54),
		Enum.Material.Wood,
		Enum.PartType.Cylinder,
		true,
		false
	)

	for index = 1, 6 do
		local angle = (index / 6) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local radius = rng:NextNumber(1.2, 2.6)
		local size = rng:NextNumber(5.2, 8.2)
		addSphere(
			model,
			"Canopy",
			Vector3.new(size, size * 0.82, size),
			CFrame.new(
				position.X + math.cos(angle) * radius,
				gy + height * 0.82 + rng:NextNumber(-0.8, 1.4),
				position.Z + math.sin(angle) * radius
			),
			if index % 2 == 0 then Color3.fromRGB(96, 138, 86) else Color3.fromRGB(122, 160, 104),
			Enum.Material.Grass
		)
	end

	model.Parent = parent
end

local function buildSignpost(parent: Instance, x: number, z: number, title: string, yaw: number)
	local gy = groundYAt(x, z, false)
	local base = CFrame.new(x, gy, z) * CFrame.Angles(0, math.rad(yaw), 0)

	-- Tall post so the board (centre 7.9, bottom 7.05 over the ground)
	-- clears a player's head instead of hanging at forehead height.
	makePart(
		parent,
		"SignPost",
		Vector3.new(0.4, 9.4, 0.4),
		base * CFrame.new(0, 4.7, 0),
		Color3.fromRGB(122, 91, 62),
		Enum.Material.Wood,
		nil,
		true,
		false
	)
	makePart(
		parent,
		"SignBoard",
		Vector3.new(5.2, 1.7, 0.3),
		base * CFrame.new(0, 7.9, 0),
		Color3.fromRGB(156, 119, 84),
		Enum.Material.WoodPlanks,
		nil,
		true,
		false
	)

	-- Cream lettering panels on both board faces. The board's Front face is
	-- local -Z (the yaw direction, toward the approach), so the primary
	-- panel sits just proud of that side; the back panel carries the same
	-- text for the walk back out of the pass.
	local function addSignFace(offsetZ: number, face: Enum.NormalId, panelName: string, guiName: string)
		local panel = makePart(
			parent,
			panelName,
			Vector3.new(4.8, 1.35, 0.08),
			base * CFrame.new(0, 7.9, offsetZ),
			Color3.fromRGB(247, 241, 228),
			Enum.Material.SmoothPlastic,
			nil,
			false,
			false
		)

		local surface = Instance.new("SurfaceGui")
		surface.Name = guiName
		surface.Adornee = panel
		surface.Face = face
		surface.LightInfluence = 0
		surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		surface.CanvasSize = Vector2.new(840, 240)
		surface.Parent = panel

		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, -64, 1, -28)
		label.Position = UDim2.fromOffset(32, 14)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.Text = title
		label.TextColor3 = Color3.fromRGB(58, 56, 50)
		label.TextSize = 92
		label.TextScaled = false
		label.TextWrapped = false
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.Parent = surface
	end
	addSignFace(-0.20, Enum.NormalId.Front, "SignPanel", "SignText")
	addSignFace(0.20, Enum.NormalId.Back, "SignPanelBack", "SignTextBack")
end

local _ROCK_FORMATIONS = {
	{ X = -150, Z = 20, Width = 100, Depth = 80, Height = 50, Levels = 3, Seed = 11 },
	{ X = -215, Z = 95, Width = 60, Depth = 50, Height = 30, Levels = 2, Seed = 12 },
	{ X = -205, Z = -55, Width = 55, Depth = 45, Height = 26, Levels = 2, Seed = 13 },
}
local ROCK_COLORS = {
	Color3.fromRGB(126, 124, 116),
	Color3.fromRGB(108, 106, 100),
	Color3.fromRGB(90, 89, 84),
	Color3.fromRGB(74, 74, 70),
}
local ROCK_MOSS = Color3.fromRGB(78, 104, 60)
local ROCK_STAIR = Color3.fromRGB(112, 108, 100)
local MOUNTAIN_PATH = Color3.fromRGB(183, 157, 117)
local MOUNTAIN_PATH_EDGE = Color3.fromRGB(136, 131, 118)

local function rockStyle(rng: Random): (Color3, Enum.Material)
	local roll = rng:NextNumber()
	if roll < 0.16 then
		return ROCK_MOSS, Enum.Material.Grass
	elseif roll < 0.42 then
		return ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)], Enum.Material.Concrete
	elseif roll < 0.6 then
		return ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)], Enum.Material.Cobblestone
	end
	return ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)], Enum.Material.Slate
end

local function buildRockPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?,
	canQuery: boolean?
): Part
	return makePart(parent, name, size, cframe, color, material, nil, canCollide ~= false, canQuery ~= false)
end

local function _buildBush(parent: Instance, x: number, z: number, size: number)
	local gy = groundYAt(x, z, false)
	for index = 1, 3 do
		local angle = index * 2.1
		addSphere(
			parent,
			"Bush",
			Vector3.new(size, size * 0.7, size),
			CFrame.new(
				x + math.cos(angle) * size * 0.35,
				gy + size * 0.35 + index * 0.3,
				z + math.sin(angle) * size * 0.35
			),
			if index % 2 == 0 then Color3.fromRGB(74, 112, 66) else Color3.fromRGB(92, 130, 78),
			Enum.Material.Grass,
			false
		)
	end
end

local function _buildRockFormation(
	parent: Instance,
	formation: any,
	baseY: number,
	rng: Random
): { any }
	local levelHeight = formation.Height / formation.Levels
	local tiers = {}
	local laneZ = formation.Z

	for level = 1, formation.Levels do
		local width = formation.Width * (1 - 0.3 * (level - 1))
		local depth = formation.Depth * (1 - 0.3 * (level - 1))
		local centerX = formation.X + rng:NextNumber(-0.04, 0.04) * formation.Width
		local centerZ = formation.Z + rng:NextNumber(-0.04, 0.04) * formation.Depth
		local bottom = baseY + (level - 1) * levelHeight
		local top = baseY + level * levelHeight
		local color = ROCK_COLORS[math.min(level + 1, #ROCK_COLORS)]

		buildRockPart(
			parent,
			`RockTier_{formation.Seed}_{level}`,
			Vector3.new(width, levelHeight, depth),
			CFrame.new(centerX, bottom + levelHeight * 0.5, centerZ),
			color,
			Enum.Material.Slate
		)

		-- A grassy ledge inset from the stone rim, like the reference cliffs.
		buildRockPart(
			parent,
			`RockGrassCap_{formation.Seed}_{level}`,
			Vector3.new(width - 3.5, 0.28, depth - 3.5),
			CFrame.new(centerX, top + 0.14, centerZ),
			Color3.fromRGB(82, 116, 66),
			Enum.Material.Grass
		)

		-- Chunky rock shelves and buttresses on the tier top, kept clear of the
		-- central stair lane so they do not block the climb.
		local chunkCount = 3 + level
		for chunk = 1, chunkCount do
			local side = rng:NextInteger(1, 4)
			local chunkWidth = rng:NextNumber(width * 0.18, width * 0.34)
			local chunkDepth = rng:NextNumber(depth * 0.16, depth * 0.3)
			local chunkHeight = rng:NextNumber(5, 11)
			local cx = centerX
			local cz = centerZ
			if side == 1 then
				cx = centerX - width * 0.5 + chunkWidth * 0.5 + rng:NextNumber(-1, 3)
			elseif side == 2 then
				cx = centerX + width * 0.5 - chunkWidth * 0.5 + rng:NextNumber(-3, 1)
			elseif side == 3 then
				cz = centerZ - depth * 0.5 + chunkDepth * 0.5 + rng:NextNumber(-1, 3)
			else
				cz = centerZ + depth * 0.5 - chunkDepth * 0.5 + rng:NextNumber(-3, 1)
			end
			if math.abs(cz - laneZ) < 6 and cx > centerX + width * 0.12 then
				cz = cz + (if cz >= laneZ then 9 else -9)
			end
			local chunkColor, chunkMaterial = rockStyle(rng)
			buildRockPart(
				parent,
				`RockShelf_{formation.Seed}_{level}_{chunk}`,
				Vector3.new(chunkWidth, chunkHeight, chunkDepth),
				CFrame.new(cx, bottom + levelHeight - 0.4 + chunkHeight * 0.5, cz),
				chunkColor,
				chunkMaterial
			)
		end

		-- Stone stair for this level.
		local stepCount = 10
		local stepHeight = levelHeight / stepCount
		if level == 1 then
			local stepDepth = 1.5
			for step = 1, stepCount do
				local x = centerX + width * 0.5 + (stepCount - step + 0.5) * stepDepth
				local h = step * stepHeight
				buildRockPart(
					parent,
					`RockStair_{formation.Seed}_1_{step}`,
					Vector3.new(stepDepth, h, 8),
					CFrame.new(x, baseY + h * 0.5, laneZ),
					ROCK_STAIR,
					Enum.Material.Cobblestone
				)
			end
		else
			local previous = tiers[level - 1]
			local stepDepth = (previous.Front - (centerX + width * 0.5)) / stepCount
			stepDepth = math.max(stepDepth, 0.9)
			for step = 1, stepCount do
				local x = previous.Front - (step - 0.5) * stepDepth
				local h = step * stepHeight
				buildRockPart(
					parent,
					`RockStair_{formation.Seed}_{level}_{step}`,
					Vector3.new(stepDepth, h, 8),
					CFrame.new(x, bottom + h * 0.5, laneZ),
					ROCK_STAIR,
					Enum.Material.Cobblestone
				)
			end
		end

		-- Big face slabs break up the tier walls and add cliff ledges.
		for panel = 1, 4 do
			local panelWidth = rng:NextNumber(8, 16)
			local panelHeight = rng:NextNumber(levelHeight * 0.3, levelHeight * 0.75)
			local panelColor, panelMaterial = rockStyle(rng)
			local side = rng:NextInteger(1, 3)
			if side == 1 then
				local z = centerZ + rng:NextNumber(-depth * 0.4, depth * 0.4)
				if math.abs(z - laneZ) > 7 then
					buildRockPart(
						parent,
						`RockFace_{formation.Seed}_{level}_{panel}`,
						Vector3.new(1.8, panelHeight, panelWidth),
						CFrame.new(centerX + width * 0.5 + 0.5, bottom + panelHeight * 0.5, z),
						panelColor,
						panelMaterial
					)
				end
			elseif side == 2 then
				buildRockPart(
					parent,
					`RockFace_{formation.Seed}_{level}_{panel}`,
					Vector3.new(panelWidth, panelHeight, 1.8),
					CFrame.new(centerX + rng:NextNumber(-width * 0.4, width * 0.4), bottom + panelHeight * 0.5, centerZ + depth * 0.5 + 0.5),
					panelColor,
					panelMaterial
				)
			else
				buildRockPart(
					parent,
					`RockFace_{formation.Seed}_{level}_{panel}`,
					Vector3.new(panelWidth, panelHeight, 1.8),
					CFrame.new(centerX + rng:NextNumber(-width * 0.4, width * 0.4), bottom + panelHeight * 0.5, centerZ - depth * 0.5 - 0.5),
					panelColor,
					panelMaterial
				)
			end
		end

		-- Mossy vines and grass tufts on the ledge edges.
		for vine = 1, 3 do
			local vz = centerZ + rng:NextNumber(-depth * 0.45, depth * 0.45)
			if math.abs(vz - laneZ) > 7 then
				local vh = rng:NextNumber(3, levelHeight * 0.7)
				buildRockPart(
					parent,
					`MossVine_{formation.Seed}_{level}_{vine}`,
					Vector3.new(0.6, vh, 2.6),
					CFrame.new(centerX + width * 0.5 + 1.1, bottom + vh * 0.5, vz),
					ROCK_MOSS,
					Enum.Material.Grass,
					false
				)
			end
		end
		for rim = 1, 4 do
			local angle = (rim / 4) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
			local rx = centerX + math.cos(angle) * width * 0.45
			local rz = centerZ + math.sin(angle) * depth * 0.45
			if math.abs(rz - laneZ) > 6 or rx < centerX - width * 0.15 then
				local size = rng:NextNumber(2.5, 6)
				addSphere(
					parent,
					"RimBoulder",
					Vector3.new(size, size * 0.7, size * 0.9),
					CFrame.new(rx, top + size * 0.3, rz),
					ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)],
					Enum.Material.Slate,
					true
				)
			end
		end
		for tuft = 1, 3 do
			local tx = centerX + rng:NextNumber(-width * 0.4, width * 0.4)
			local tz = centerZ + rng:NextNumber(-depth * 0.4, depth * 0.4)
			if math.abs(tz - laneZ) > 6 then
				addSphere(
					parent,
					"LedgeGrass",
					Vector3.new(2.2, 1.0, 2.0),
					CFrame.new(tx, top + 0.5, tz),
					Color3.fromRGB(74, 106, 58),
					Enum.Material.Grass,
					false
				)
			end
		end

		tiers[level] = {
			Width = width,
			Depth = depth,
			CenterX = centerX,
			CenterZ = centerZ,
			Bottom = bottom,
			Top = top,
			Front = centerX + width * 0.5,
		}
	end

	-- Base boulders.
	for boulder = 1, 6 do
		local angle = (boulder / 6) * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		local size = rng:NextNumber(4, 9)
		local x = formation.X + math.cos(angle) * formation.Width * 0.56
		local z = formation.Z + math.sin(angle) * formation.Depth * 0.56
		if math.abs(z - laneZ) > 7 or x < formation.X - formation.Width * 0.2 then
			addSphere(
				parent,
				"BaseBoulder",
				Vector3.new(size, size * 0.75, size * 0.9),
				CFrame.new(x, baseY + size * 0.32, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
				ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)],
				Enum.Material.Slate,
				true
			)
		end
	end

	-- Summit rock spires.
	local summit = tiers[#tiers]
	if summit then
		for spire = 1, 2 do
			local size = rng:NextNumber(6, 10)
			local height = rng:NextNumber(8, 14)
			local px = summit.CenterX + rng:NextNumber(-summit.Width * 0.25, summit.Width * 0.25)
			local pz = summit.CenterZ + rng:NextNumber(-summit.Depth * 0.25, summit.Depth * 0.25)
			if math.abs(pz - laneZ) < 6 then
				pz = pz + 9
			end
			buildRockPart(
				parent,
				"SummitSpire",
				Vector3.new(size, height, size * 0.9),
				CFrame.new(px, summit.Top + height * 0.5, pz),
				ROCK_COLORS[(spire % #ROCK_COLORS) + 1],
				Enum.Material.Slate
			)
		end
	end

	return tiers
end

local function _buildDirtApproach(parent: Instance, baseY: number)
	local points = {
		Vector3.new(-35, 0, 17),
		Vector3.new(-52, 0, 19),
		Vector3.new(-68, 0, 20),
		Vector3.new(-82, 0, 20),
	}
	for index = 1, #points - 1 do
		local from = points[index]
		local to = points[index + 1]
		local delta = to - from
		local mid = from + delta * 0.5
		local cframe = CFrame.lookAt(
			Vector3.new(mid.X, baseY + 0.06, mid.Z),
			Vector3.new(to.X, baseY + 0.06, to.Z)
		)
		makePart(
			parent,
			"MountainPath",
			Vector3.new(5, 0.12, delta.Magnitude + 1.2),
			cframe,
			Color3.fromRGB(156, 130, 94),
			Enum.Material.SmoothPlastic,
			nil,
			false,
			false
		)
	end
end

local function _buildWaterfall(parent: Instance, baseY: number)
	local fallHeight = 17
	local fallX = -98.4
	local fallZ = 45
	local water = makePart(
		parent,
		"Waterfall",
		Vector3.new(0.6, fallHeight, 3),
		CFrame.new(fallX, baseY + fallHeight * 0.5, fallZ),
		Color3.fromRGB(132, 202, 220),
		Enum.Material.SmoothPlastic,
		nil,
		false,
		false
	)
	water.Transparency = 0.3

	local pond = addSphere(
		parent,
		"WaterfallPond",
		Vector3.new(16, 0.5, 11),
		CFrame.new(fallX + 7, baseY + 0.2, fallZ),
		Color3.fromRGB(92, 168, 186),
		Enum.Material.SmoothPlastic,
		false
	)
	pond.Transparency = 0.25

	addSphere(
		parent,
		"PondRock",
		Vector3.new(3.2, 1.4, 2.6),
		CFrame.new(fallX + 2, baseY + 0.5, fallZ - 4),
		ROCK_COLORS[2],
		Enum.Material.Slate,
		true
	)
	addSphere(
		parent,
		"PondRock",
		Vector3.new(2.4, 1.1, 2.0),
		CFrame.new(fallX + 11, baseY + 0.4, fallZ + 4),
		ROCK_COLORS[3],
		Enum.Material.Slate,
		true
	)
end

-- Reference cliff ------------------------------------------------------
-- A compact terraced landmark modelled after the rocky cliff reference:
-- chunky grey tiers with pale stone rims, mossy grass tops, a three-step
-- waterfall into a pond, boulders, and oversized round trees.

type TierSpec = {
	X: number,
	Z: number,
	Width: number,
	Depth: number,
	Height: number,
}

type TierInfo = {
	Spec: TierSpec,
	CenterX: number,
	CenterZ: number,
	Bottom: number,
	Top: number,
	EastX: number,
	WestX: number,
	NorthZ: number,
	SouthZ: number,
}

-- The reference cliff grew outward and upward without changing its shape:
-- a 124x96-stud base instead of 82x68, and 81 studs of stacked stone instead
-- of 49. The east face stays near x=-109 so the existing approach, pond, and
-- waterfall keep their place while the terraces and ledges gain room.
local _CLIFF_SPECS: { TierSpec } = {
	{ X = -171, Z = 18, Width = 124, Depth = 96, Height = 15 },
	{ X = -175, Z = 15, Width = 106, Depth = 82, Height = 14 },
	{ X = -179, Z = 22, Width = 90, Depth = 68, Height = 14 },
	{ X = -182, Z = 18, Width = 74, Depth = 56, Height = 13 },
	{ X = -185, Z = 24, Width = 60, Depth = 44, Height = 13 },
	{ X = -188, Z = 21, Width = 46, Depth = 34, Height = 12 },
}

local CLIFF_STONE = {
	Color3.fromRGB(142, 140, 132),
	Color3.fromRGB(127, 125, 118),
	Color3.fromRGB(111, 110, 104),
	Color3.fromRGB(158, 155, 147),
	Color3.fromRGB(169, 165, 155),
}
local CLIFF_RIM = Color3.fromRGB(193, 188, 177)
local CLIFF_RIM_DARK = Color3.fromRGB(154, 150, 141)
local CLIFF_GRASS = {
	Color3.fromRGB(79, 118, 60),
	Color3.fromRGB(89, 129, 66),
	Color3.fromRGB(70, 107, 55),
}
local CLIFF_MOSS = {
	Color3.fromRGB(68, 100, 53),
	Color3.fromRGB(80, 114, 60),
	Color3.fromRGB(58, 89, 48),
}
local CLIFF_STAIR = Color3.fromRGB(168, 163, 151)
local CLIFF_WATER = Color3.fromRGB(154, 191, 199)
local CLIFF_FOAM = Color3.fromRGB(233, 244, 241)

local function cliffStoneStyle(rng: Random): (Color3, Enum.Material)
	local color = CLIFF_STONE[rng:NextInteger(1, #CLIFF_STONE)]
	local roll = rng:NextNumber()
	if roll < 0.3 then
		return color, Enum.Material.Cobblestone
	elseif roll < 0.58 then
		return color, Enum.Material.Concrete
	end
	return color, Enum.Material.Slate
end

local function addLedgeTuft(parent: Instance, position: Vector3, size: number, rng: Random)
	addSphere(
		parent,
		"LedgeTuft",
		Vector3.new(size, size * rng:NextNumber(0.32, 0.5), size * rng:NextNumber(0.8, 1.15)),
		CFrame.new(position) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
		CLIFF_GRASS[rng:NextInteger(1, #CLIFF_GRASS)],
		Enum.Material.Grass,
		false
	)
end

local function addCliffPanels(parent: Instance, tier: TierInfo, rng: Random)
	local spec = tier.Spec
	local stairLane = tier.CenterZ - spec.Depth * 0.34
	for side = 1, 4 do
		local span = if side <= 2 then spec.Width else spec.Depth
		-- Keep the chunky face-block size from the original cliff as the walls
		-- grow taller and wider, instead of stretching a fixed 2x5 grid.
		local rows = math.max(2, math.round(spec.Height / 4.4))
		local columns = math.clamp(math.round(span / 14), 4, 10)
		local cellWidth = span / columns
		local cellHeight = spec.Height / rows
		for row = 1, rows do
			for column = 1, columns do
				local along = (column - 0.5) * cellWidth - span * 0.5
				along += rng:NextNumber(-cellWidth * 0.16, cellWidth * 0.16)
				local blockWidth = cellWidth * rng:NextNumber(0.72, 0.98)
				local blockHeight = cellHeight * rng:NextNumber(0.68, 0.95)
				local y = tier.Bottom + (row - 0.5) * cellHeight + rng:NextNumber(-0.35, 0.35)
				local color, material = cliffStoneStyle(rng)
				local depth = rng:NextNumber(0.8, 1.6)
				local onStairFace = side == 3 and math.abs(tier.CenterZ + along - stairLane) < 4.6
				if not onStairFace then
					if side == 1 then
						buildRockPart(
							parent,
							"CliffFaceBlock",
							Vector3.new(blockWidth, blockHeight, depth),
							CFrame.new(tier.CenterX + along, y, tier.SouthZ + depth * 0.5),
							color,
							material
						)
					elseif side == 2 then
						buildRockPart(
							parent,
							"CliffFaceBlock",
							Vector3.new(blockWidth, blockHeight, depth),
							CFrame.new(tier.CenterX + along, y, tier.NorthZ - depth * 0.5),
							color,
							material
						)
					elseif side == 3 then
						buildRockPart(
							parent,
							"CliffFaceBlock",
							Vector3.new(depth, blockHeight, blockWidth),
							CFrame.new(tier.EastX + depth * 0.5, y, tier.CenterZ + along),
							color,
							material
						)
					else
						buildRockPart(
							parent,
							"CliffFaceBlock",
							Vector3.new(depth, blockHeight, blockWidth),
							CFrame.new(tier.WestX - depth * 0.5, y, tier.CenterZ + along),
							color,
							material
						)
					end
				end
			end
		end
	end
end

-- A few big rocks pushed out of the wall so the tiers are not flat boxes.
local function addFaceBoulders(parent: Instance, tier: TierInfo, rng: Random)
	local spec = tier.Spec
	local stairLane = tier.CenterZ - spec.Depth * 0.34
	-- Keep boulder density roughly constant as the walls grow longer.
	local boulderCount = math.max(7, math.round((spec.Width + spec.Depth) / 20))
	for boulder = 1, boulderCount do
		local side = rng:NextInteger(1, 4)
		local size = rng:NextNumber(2.0, 4.8)
		local along = rng:NextNumber(-0.42, 0.42)
		local y = tier.Bottom + rng:NextNumber(size * 0.4, math.max(size * 0.5, spec.Height - size * 0.5))
		local color = CLIFF_STONE[rng:NextInteger(1, #CLIFF_STONE)]
		if side == 1 then
			addSphere(
				parent,
				"CliffFaceBoulder",
				Vector3.new(size, size * 0.8, size * 0.7),
				CFrame.new(tier.CenterX + along * spec.Width, y, tier.SouthZ + 0.4),
				color,
				Enum.Material.Cobblestone,
				true
			)
		elseif side == 2 then
			addSphere(
				parent,
				"CliffFaceBoulder",
				Vector3.new(size, size * 0.8, size * 0.7),
				CFrame.new(tier.CenterX + along * spec.Width, y, tier.NorthZ - 0.4),
				color,
				Enum.Material.Cobblestone,
				true
			)
		elseif side == 3 then
			local z = tier.CenterZ + along * spec.Depth
			if math.abs(z - stairLane) > 5 then
				addSphere(
					parent,
					"CliffFaceBoulder",
					Vector3.new(size * 0.7, size * 0.8, size),
					CFrame.new(tier.EastX + 0.4, y, z),
					color,
					Enum.Material.Cobblestone,
					true
				)
			end
		else
			addSphere(
				parent,
				"CliffFaceBoulder",
				Vector3.new(size * 0.7, size * 0.8, size),
				CFrame.new(tier.WestX - 0.4, y, tier.CenterZ + along * spec.Depth),
				color,
				Enum.Material.Cobblestone,
				true
			)
		end
	end
end

-- Moss spilling over the grass lip, so the terraces read green from below.
local function addMossDrape(parent: Instance, tier: TierInfo, rng: Random)
	local spec = tier.Spec
	local bandY = tier.Top - 0.2
	local drapeCount = math.max(6, math.round((spec.Width + spec.Depth) / 28))
	for drape = 1, drapeCount do
		local side = rng:NextInteger(1, 4)
		local span = if side <= 2 then spec.Width else spec.Depth
		local along = rng:NextNumber(-span * 0.42, span * 0.42)
		local width = rng:NextNumber(2.2, 5.8)
		local height = rng:NextNumber(1.2, 3.6)
		local color = CLIFF_MOSS[rng:NextInteger(1, #CLIFF_MOSS)]
		local part: Part?
		if side == 1 then
			part = makePart(parent, "CliffMossDrape", Vector3.new(width, height, 0.45), CFrame.new(tier.CenterX + along, bandY - height * 0.5, tier.SouthZ + 0.35), color, Enum.Material.Grass, nil, false, false)
		elseif side == 2 then
			part = makePart(parent, "CliffMossDrape", Vector3.new(width, height, 0.45), CFrame.new(tier.CenterX + along, bandY - height * 0.5, tier.NorthZ - 0.35), color, Enum.Material.Grass, nil, false, false)
		elseif side == 3 then
			part = makePart(parent, "CliffMossDrape", Vector3.new(0.45, height, width), CFrame.new(tier.EastX + 0.35, bandY - height * 0.5, tier.CenterZ + along), color, Enum.Material.Grass, nil, false, false)
		else
			part = makePart(parent, "CliffMossDrape", Vector3.new(0.45, height, width), CFrame.new(tier.WestX - 0.35, bandY - height * 0.5, tier.CenterZ + along), color, Enum.Material.Grass, nil, false, false)
		end
		if part then
			part.CastShadow = false
		end
	end
end

local function addMossPatches(parent: Instance, tier: TierInfo, rng: Random)
	local spec = tier.Spec
	local patchCount = math.max(7, math.round((spec.Width + spec.Depth) / 24))
	for patch = 1, patchCount do
		local side = rng:NextInteger(1, 4)
		local span = if side <= 2 then spec.Width else spec.Depth
		local along = rng:NextNumber(-span * 0.4, span * 0.4)
		local mossWidth = rng:NextNumber(2.4, 6.5)
		local mossHeight = rng:NextNumber(1.4, 4.2)
		local y = tier.Top - rng:NextNumber(0.5, math.min(5, spec.Height * 0.72)) - mossHeight * 0.3
		local color = CLIFF_MOSS[rng:NextInteger(1, #CLIFF_MOSS)]
		if side == 1 then
			makePart(parent, "CliffMoss", Vector3.new(mossWidth, mossHeight, 0.35), CFrame.new(tier.CenterX + along, y, tier.SouthZ + 0.2), color, Enum.Material.Grass, nil, false, false)
		elseif side == 2 then
			makePart(parent, "CliffMoss", Vector3.new(mossWidth, mossHeight, 0.35), CFrame.new(tier.CenterX + along, y, tier.NorthZ - 0.2), color, Enum.Material.Grass, nil, false, false)
		elseif side == 3 then
			makePart(parent, "CliffMoss", Vector3.new(0.35, mossHeight, mossWidth), CFrame.new(tier.EastX + 0.2, y, tier.CenterZ + along), color, Enum.Material.Grass, nil, false, false)
		else
			makePart(parent, "CliffMoss", Vector3.new(0.35, mossHeight, mossWidth), CFrame.new(tier.WestX - 0.2, y, tier.CenterZ + along), color, Enum.Material.Grass, nil, false, false)
		end
	end
end

local function addRimBoulders(parent: Instance, tier: TierInfo, rng: Random)
	local spec = tier.Spec
	local stairLane = tier.CenterZ - spec.Depth * 0.34
	local rimCount = math.max(3, math.round((spec.Width + spec.Depth) / 44))
	for boulder = 1, rimCount do
		local angle = rng:NextNumber(0, math.pi * 2)
		local x = tier.CenterX + math.cos(angle) * spec.Width * 0.42
		local z = tier.CenterZ + math.sin(angle) * spec.Depth * 0.4
		if math.abs(z - stairLane) > 5 or x < tier.CenterX - spec.Width * 0.1 then
			local size = rng:NextNumber(2.2, 5.4)
			addSphere(
				parent,
				"LedgeBoulder",
				Vector3.new(size, size * 0.68, size * 0.9),
				CFrame.new(x, tier.Top + size * 0.27, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
				CLIFF_STONE[rng:NextInteger(1, #CLIFF_STONE)],
				Enum.Material.Slate,
				true
			)
		end
	end
end

local function buildCliffTier(parent: Instance, spec: TierSpec, bottom: number, rng: Random): TierInfo
	local top = bottom + spec.Height
	local centerX = spec.X
	local centerZ = spec.Z
	local eastX = centerX + spec.Width * 0.5
	local westX = centerX - spec.Width * 0.5
	local northZ = centerZ - spec.Depth * 0.5
	local southZ = centerZ + spec.Depth * 0.5

	local tier: TierInfo = {
		Spec = spec,
		CenterX = centerX,
		CenterZ = centerZ,
		Bottom = bottom,
		Top = top,
		EastX = eastX,
		WestX = westX,
		NorthZ = northZ,
		SouthZ = southZ,
	}

	local stone = CLIFF_STONE[rng:NextInteger(1, #CLIFF_STONE)]
	buildRockPart(
		parent,
		"CliffCore",
		Vector3.new(spec.Width, spec.Height, spec.Depth),
		CFrame.new(centerX, bottom + spec.Height * 0.5, centerZ),
		stone,
		Enum.Material.Cobblestone
	)

	-- Two stone strata bands give the wall the layered look of the reference.
	for band = 1, 2 do
		local bandColor = if band == 1 then CLIFF_RIM_DARK else CLIFF_STONE[rng:NextInteger(1, #CLIFF_STONE)]
		local bandY = bottom + spec.Height * (0.34 + band * 0.24)
		buildRockPart(
			parent,
			"CliffBand",
			Vector3.new(spec.Width + 0.9, 0.75, spec.Depth + 0.9),
			CFrame.new(centerX, bandY, centerZ),
			bandColor,
			Enum.Material.Cobblestone
		)
	end

	-- Grass caps overhang the stone by a stud, so every tier shows a green lip
	-- from the ground the way the reference cliff does.
	makePart(
		parent,
		"CliffLip",
		Vector3.new(spec.Width + 2.6, 0.35, spec.Depth + 2.6),
		CFrame.new(centerX, top + 0.12, centerZ),
		CLIFF_RIM,
		Enum.Material.Cobblestone,
		nil,
		true,
		true
	)

	makePart(
		parent,
		"CliffGrassTop",
		Vector3.new(spec.Width + 1.4, 0.7, spec.Depth + 1.4),
		CFrame.new(centerX, top + 0.42, centerZ),
		CLIFF_GRASS[rng:NextInteger(1, #CLIFF_GRASS)],
		Enum.Material.Grass,
		nil,
		true,
		true
	)

	-- Darker green skirt directly under the lip for a soft, mossy edge.
	for skirt = 1, 3 do
		local skirtColor = CLIFF_MOSS[rng:NextInteger(1, #CLIFF_MOSS)]
		makePart(
			parent,
			"CliffGrassSkirt",
			Vector3.new(spec.Width + 1.1 - skirt * 1.4, 0.55, spec.Depth + 1.1 - skirt * 1.4),
			CFrame.new(centerX, top - 0.18 - skirt * 0.12, centerZ),
			skirtColor,
			Enum.Material.Grass,
			nil,
			false,
			false
		)
	end

	-- A chunky green band on each face reads as a deep grass layer from below.
	local bandY = top - 0.72
	local bandColor = CLIFF_MOSS[rng:NextInteger(1, #CLIFF_MOSS)]
	makePart(parent, "CliffGrassBandSouth", Vector3.new(spec.Width + 1.2, 1.5, 0.55), CFrame.new(centerX, bandY, southZ + 0.28), bandColor, Enum.Material.Grass, nil, false, false)
	makePart(parent, "CliffGrassBandNorth", Vector3.new(spec.Width + 1.2, 1.5, 0.55), CFrame.new(centerX, bandY, northZ - 0.28), bandColor, Enum.Material.Grass, nil, false, false)
	makePart(parent, "CliffGrassBandEast", Vector3.new(0.55, 1.5, spec.Depth + 1.2), CFrame.new(eastX + 0.28, bandY, centerZ), bandColor, Enum.Material.Grass, nil, false, false)
	makePart(parent, "CliffGrassBandWest", Vector3.new(0.55, 1.5, spec.Depth + 1.2), CFrame.new(westX - 0.28, bandY, centerZ), bandColor, Enum.Material.Grass, nil, false, false)

	addCliffPanels(parent, tier, rng)
	addFaceBoulders(parent, tier, rng)
	addMossPatches(parent, tier, rng)
	addMossDrape(parent, tier, rng)
	addRimBoulders(parent, tier, rng)

	local tuftCount = math.max(4, math.round((spec.Width + spec.Depth) / 50))
	for tuft = 1, tuftCount do
		local tx = centerX + rng:NextNumber(-spec.Width * 0.4, spec.Width * 0.4)
		local tz = centerZ + rng:NextNumber(-spec.Depth * 0.4, spec.Depth * 0.4)
		if math.abs(tz - (centerZ - spec.Depth * 0.34)) > 5 or tx < centerX - spec.Width * 0.1 then
			addLedgeTuft(parent, Vector3.new(tx, top + 0.5, tz), rng:NextNumber(1.6, 3.2), rng)
		end
	end

	return tier
end

local function buildCliffStairs(parent: Instance, tier: TierInfo, lowerTop: number, lowerEastX: number)
	-- Taller tiers keep the same gentle rise per step instead of eight huge
	-- strides. The horizontal run comes from the tier setback, so the steps
	-- still fit between the two east faces.
	local stepCount = math.clamp(math.round((tier.Top - lowerTop) / 1.25), 8, 14)
	local stepHeight = (tier.Top - lowerTop) / stepCount
	local run = math.max(lowerEastX - tier.EastX + 1.2, 6)
	local stepDepth = run / stepCount
	local laneZ = tier.CenterZ - tier.Spec.Depth * 0.34

	for step = 1, stepCount do
		local x = tier.EastX + (stepCount - step + 0.5) * stepDepth
		local stepHeightNow = step * stepHeight
		buildRockPart(
			parent,
			"CliffStep",
			Vector3.new(stepDepth + 0.2, stepHeightNow, 6.4),
			CFrame.new(x, lowerTop + stepHeightNow * 0.5, laneZ),
			CLIFF_STAIR,
			Enum.Material.Cobblestone
		)
		if step % 2 == 0 then
			makePart(
				parent,
				"CliffStepEdge",
				Vector3.new(stepDepth + 0.24, 0.16, 6.5),
				CFrame.new(x, lowerTop + stepHeightNow + 0.08, laneZ),
				CLIFF_RIM_DARK,
				Enum.Material.Cobblestone,
				nil,
				false,
				false
			)
		end
	end

	-- Final landing flush with the overhanging grass cap, so the last step up
	-- is smooth instead of a knee-high lip.
	buildRockPart(
		parent,
		"CliffStairLanding",
		Vector3.new(stepDepth + 0.2, 0.82, 6.4),
		CFrame.new(tier.EastX + stepDepth * 0.5, tier.Top + 0.4, laneZ),
		CLIFF_STAIR,
		Enum.Material.Cobblestone
	)
end

local function _buildCliffCascade(parent: Instance, tiers: { TierInfo }, baseY: number)
	local t1 = tiers[1]
	local t2 = tiers[2]
	local t3 = tiers[3]
	if not t1 or not t2 or not t3 then
		return
	end

	local z = t1.CenterZ - t1.Spec.Depth * 0.085
	local function addWater(name: string, size: Vector3, cframe: CFrame, brightness: number): Part
		local part = makePart(parent, name, size, cframe, CLIFF_WATER, Enum.Material.SmoothPlastic, nil, false, false)
		part.Transparency = brightness
		part.Reflectance = 0.03
		part.CastShadow = false
		return part
	end
	local function addFoam(name: string, size: Vector3, cframe: CFrame, transparency: number?)
		local part = makePart(parent, name, size, cframe, CLIFF_FOAM, Enum.Material.SmoothPlastic, nil, false, false)
		part.Transparency = transparency or 0.45
		part.CastShadow = false
		return part
	end

	-- Spring at the top of the third tier.
	addWater("CliffSpring", Vector3.new(14, 0.3, 9), CFrame.new(t3.EastX - 6.5, t3.Top + 0.92, z), 0.18)
	addFoam("CliffSpringFoam", Vector3.new(8, 0.06, 4.5), CFrame.new(t3.EastX - 6, t3.Top + 1.08, z), 0.4)

	-- A dark, wet groove behind every drop so the water reads as a channel.
	local function addWetStreak(faceX: number, lowerTop: number, height: number)
		makePart(
			parent,
			"CliffWetRock",
			Vector3.new(1.1, height + 0.5, 6.6),
			CFrame.new(faceX + 0.2, lowerTop + height * 0.5, z),
			Color3.fromRGB(89, 92, 92),
			Enum.Material.Slate,
			nil,
			false,
			false
		)
		makePart(
			parent,
			"CliffWetRockEdgeA",
			Vector3.new(1.8, height + 0.6, 1.2),
			CFrame.new(faceX + 0.4, lowerTop + height * 0.5, z - 3.2),
			CLIFF_STONE[3],
			Enum.Material.Cobblestone,
			nil,
			true,
			true
		)
		makePart(
			parent,
			"CliffWetRockEdgeB",
			Vector3.new(1.8, height + 0.6, 1.2),
			CFrame.new(faceX + 0.4, lowerTop + height * 0.5, z + 3.2),
			CLIFF_STONE[3],
			Enum.Material.Cobblestone,
			nil,
			true,
			true
		)
	end

	-- Third tier down to the second-tier shelf.
	local fall3Height = t3.Top - t2.Top + 0.8
	addWetStreak(t3.EastX, t2.Top, fall3Height)
	addWater("CliffFall3", Vector3.new(1.15, fall3Height, 5.8), CFrame.new(t3.EastX + 0.7, t2.Top + fall3Height * 0.5 + 0.1, z), 0.16)
	addWater("CliffFall3Glow", Vector3.new(0.5, fall3Height * 0.9, 2.6), CFrame.new(t3.EastX + 1.1, t2.Top + fall3Height * 0.5 + 0.1, z), 0.42)
	addFoam("CliffShelfFoam2", Vector3.new(9, 0.08, 4.6), CFrame.new(t2.EastX - 4.2, t2.Top + 0.92, z), 0.38)
	addWater("CliffShelfPool2", Vector3.new(12, 0.24, 7), CFrame.new(t2.EastX - 5, t2.Top + 0.8, z), 0.2)
	addWater("CliffStream2", Vector3.new(t2.EastX - t3.EastX + 1.4, 0.18, 3.6), CFrame.new((t2.EastX + t3.EastX) * 0.5, t2.Top + 0.84, z), 0.22)

	-- Second tier down to the first-tier shelf.
	local fall2Height = t2.Top - t1.Top + 0.8
	addWetStreak(t2.EastX, t1.Top, fall2Height)
	addWater("CliffFall2", Vector3.new(1.15, fall2Height, 6), CFrame.new(t2.EastX + 0.7, t1.Top + fall2Height * 0.5 + 0.1, z), 0.16)
	addWater("CliffFall2Glow", Vector3.new(0.5, fall2Height * 0.9, 2.7), CFrame.new(t2.EastX + 1.1, t1.Top + fall2Height * 0.5 + 0.1, z), 0.42)
	addFoam("CliffShelfFoam1", Vector3.new(10, 0.08, 4.8), CFrame.new(t1.EastX + 1.8, t1.Top + 0.92, z), 0.38)
	addWater("CliffShelfPool1", Vector3.new(13, 0.24, 7.4), CFrame.new(t1.EastX + 1.5, t1.Top + 0.8, z), 0.2)
	addWater("CliffStream1", Vector3.new(t1.EastX - t2.EastX + 1.6, 0.18, 3.8), CFrame.new((t1.EastX + t2.EastX) * 0.5, t1.Top + 0.84, z), 0.22)

	-- Main drop into the pond.
	local mainHeight = t1.Top - baseY + 1.0
	addWetStreak(t1.EastX, baseY, mainHeight)
	addWater("CliffFallMain", Vector3.new(1.2, mainHeight, 6.2), CFrame.new(t1.EastX + 0.72, baseY + mainHeight * 0.5 + 0.2, z), 0.16)
	addWater("CliffFallMainGlow", Vector3.new(0.55, mainHeight * 0.9, 2.8), CFrame.new(t1.EastX + 1.15, baseY + mainHeight * 0.5 + 0.2, z), 0.4)
	addFoam("CliffFallMainFoam", Vector3.new(11, 0.4, 5.2), CFrame.new(t1.EastX + 1.7, baseY + 0.55, z), 0.32)

	local pondX = t1.EastX + 9
	addSphere(
		parent,
		"CliffPondBasin",
		Vector3.new(24, 1.4, 17),
		CFrame.new(pondX, baseY + 0.05, z),
		Color3.fromRGB(103, 106, 100),
		Enum.Material.Slate,
		false
	)
	local pond = addSphere(
		parent,
		"CliffPond",
		Vector3.new(22, 1.1, 15),
		CFrame.new(pondX, baseY + 0.45, z),
		CLIFF_WATER,
		Enum.Material.SmoothPlastic,
		false
	)
	pond.Transparency = 0.16
	pond.Reflectance = 0.04
	local pondRim = addSphere(
		parent,
		"CliffPondRim",
		Vector3.new(23.4, 0.75, 16.3),
		CFrame.new(pondX, baseY + 0.32, z),
		CLIFF_FOAM,
		Enum.Material.SmoothPlastic,
		false
	)
	pondRim.Transparency = 0.48
	addFoam("CliffPondFoam", Vector3.new(13, 0.08, 8.5), CFrame.new(t1.EastX + 4.5, baseY + 0.8, z), 0.42)

	-- Bright splash lips where each sheet lands on the shelf below.
	addFoam("CliffSplash3", Vector3.new(1.4, 0.1, 6.6), CFrame.new(t3.EastX + 0.9, t2.Top + 0.5, z), 0.34)
	addFoam("CliffSplash2", Vector3.new(1.4, 0.1, 6.6), CFrame.new(t2.EastX + 0.9, t1.Top + 0.5, z), 0.34)
	addFoam("CliffSplashMain", Vector3.new(1.8, 0.1, 7), CFrame.new(t1.EastX + 1.0, baseY + 0.7, z), 0.34)

	-- Boulders around the pond.
	for index, offset in { Vector3.new(-2, 0, -8), Vector3.new(8, 0, -7), Vector3.new(12, 0, 7), Vector3.new(4, 0, 9) } do
		local size = 2.4 + index * 0.7
		addSphere(
			parent,
			"PondBoulder",
			Vector3.new(size, size * 0.7, size * 0.9),
			CFrame.new(t1.EastX + 6.5 + offset.X, baseY + size * 0.3, z + offset.Z) * CFrame.Angles(0, index * 0.9, 0),
			CLIFF_STONE[(index % #CLIFF_STONE) + 1],
			Enum.Material.Slate,
			true
		)
	end
end

local function buildSmallCliff(parent: Instance, specs: { TierSpec }, baseY: number, rng: Random): { TierInfo }
	local tiers: { TierInfo } = {}
	local bottom = baseY
	for index, spec in specs do
		local tier = buildCliffTier(parent, spec, bottom, rng)
		tiers[index] = tier
		bottom = tier.Top
	end
	return tiers
end

-- A smaller, fully climbable peak: stacked tiers with stairs cut into the east
-- face. These fill out the mountain basin around the main cliff.
local function _buildSatellitePeak(parent: Instance, specs: { TierSpec }, baseY: number, rng: Random): { TierInfo }
	local tiers = buildSmallCliff(parent, specs, baseY, rng)
	local first = tiers[1]
	if first then
		buildCliffStairs(parent, first, baseY, first.EastX + 11)
	end
	for index = 2, #tiers do
		local tier = tiers[index]
		local lower = tiers[index - 1]
		if tier and lower then
			buildCliffStairs(parent, tier, lower.Top, lower.EastX)
		end
	end
	return tiers
end

-- Walkable mountain trail. Segments sit on the flat basin floor between peaks.
local function buildMountainPath(parent: Instance, points: { Vector2 }, baseY: number, width: number)
	for index = 1, #points - 1 do
		local from = points[index]
		local to = points[index + 1]
		local delta = to - from
		local length = delta.Magnitude
		if length > 0.5 then
			local mid = (from + to) * 0.5
			local cframe = CFrame.lookAt(
				Vector3.new(mid.X, baseY + 0.06, mid.Y),
				Vector3.new(to.X, baseY + 0.06, to.Y)
			)
			makePart(
				parent,
				"MountainPath",
				Vector3.new(width, 0.12, length + 1.1),
				cframe,
				MOUNTAIN_PATH,
				Enum.Material.Sand,
				nil,
				false,
				false
			)
			for _, side in { -1, 1 } do
				makePart(
					parent,
					"MountainPathEdge",
					Vector3.new(0.35, 0.08, length + 1.1),
					cframe * CFrame.new(side * (width * 0.5 + 0.25), 0.04, 0),
					MOUNTAIN_PATH_EDGE,
					Enum.Material.Slate,
					nil,
					false,
					false
				)
			end
		end
	end
end

local function _decoratePeak(parent: Instance, tiers: { TierInfo }, rng: Random)
	for index, tier in tiers do
		local spec = tier.Spec
		local inset = if index < #tiers then 4.5 else 0
		for side = -1, 1, 2 do
			-- Keep the trunk on the exposed outer ring; an inward offset would
			-- bury it inside the next tier up.
			local x = tier.CenterX + side * math.max(spec.Width * 0.5 - 2, 3)
			local z = tier.CenterZ + rng:NextNumber(-spec.Depth * 0.3, spec.Depth * 0.3)
			if math.abs(z - (tier.CenterZ - spec.Depth * 0.34)) > 5 then
				TreeModels.spawnScaled(
					parent,
					Vector3.new(x, tier.Top + 0.3, z),
					rng,
					if index == #tiers then "pine" else "broadleaf",
					rng:NextNumber(0.75, 1.15)
				)
			end
			addLedgeTuft(
				parent,
				Vector3.new(
					tier.CenterX - side * math.max(spec.Width * 0.5 - 1.2, 2),
					tier.Top + 0.6,
					tier.CenterZ + rng:NextNumber(-spec.Depth * 0.36, spec.Depth * 0.36 - inset)
				),
				rng:NextNumber(1.4, 2.6),
				rng
			)
		end
	end
end

local function buildBaseScatter(parent: Instance, baseY: number, rng: Random)
	local points = {
		Vector3.new(-94, 0, 42),
		Vector3.new(-110, 0, -20),
		Vector3.new(-78, 0, 6),
		Vector3.new(-72, 0, -3),
		Vector3.new(-122, 0, 108),
		Vector3.new(-122, 0, -52),
		Vector3.new(-246, 0, -22),
		Vector3.new(-248, 0, 24),
		Vector3.new(-190, 0, 74),
		Vector3.new(-122, 0, -42),
		Vector3.new(-238, 0, -2),
		Vector3.new(-64, 0, 40),
		-- South and north skirts for the wider base.
		Vector3.new(-160, 0, 74),
		Vector3.new(-210, 0, 74),
		Vector3.new(-160, 0, -40),
		Vector3.new(-210, 0, -40),
		-- Satellite-peak skirts and basin rocks.
		Vector3.new(-160, 0, 150),
		Vector3.new(-245, 0, 140),
		Vector3.new(-250, 0, 110),
		Vector3.new(-145, 0, 80),
		Vector3.new(-125, 0, 65),
		Vector3.new(-100, 0, 120),
		Vector3.new(-20, 0, 130),
		Vector3.new(-25, 0, 72),
		Vector3.new(-10, 0, 55),
		Vector3.new(-150, 0, -140),
		Vector3.new(-240, 0, -135),
		Vector3.new(-245, 0, -75),
		Vector3.new(-150, 0, -80),
		Vector3.new(-130, 0, -115),
		Vector3.new(-85, 0, -120),
		Vector3.new(-70, 0, -50),
		Vector3.new(-60, 0, -70),
	}
	local function segmentDistance(px: number, pz: number, ax: number, az: number, bx: number, bz: number): number
		local abx, abz = bx - ax, bz - az
		local lengthSq = abx * abx + abz * abz
		local t = if lengthSq > 0.0001 then math.clamp(((px - ax) * abx + (pz - az) * abz) / lengthSq, 0, 1) else 0
		local cx, cz = ax + abx * t, az + abz * t
		return math.sqrt((px - cx) ^ 2 + (pz - cz) ^ 2)
	end

	for index, point in points do
		local x, z = point.X, point.Z
		-- Keep boulders off the wrapped hiking trail ring and its entry path,
		-- and away from the waterfall pool basin.
		local fromCenter = math.sqrt((x + 171) ^ 2 + (z - 18) ^ 2)
		local onTrailRing = fromCenter > 76 and fromCenter < 98
		local nearEntry = math.min(
			segmentDistance(x, z, -34, 15, -52, 16),
			segmentDistance(x, z, -52, 16, -72, 16),
			segmentDistance(x, z, -72, 16, -85, 18),
			segmentDistance(x, z, -257, 18, -264, 52)
		) < 9
		local nearPool = math.sqrt((x + 114) ^ 2 + (z - 29.5) ^ 2) < 20
		if onTrailRing or nearEntry or nearPool then
			continue
		end
		local size = rng:NextNumber(2.5, 6.5)
		addSphere(
			parent,
			"BaseBoulder",
			Vector3.new(size, size * 0.66, size * 0.92),
			CFrame.new(point.X, baseY + size * 0.26, point.Z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
			CLIFF_STONE[rng:NextInteger(1, #CLIFF_STONE)],
			Enum.Material.Slate,
			true
		)
		if index % 3 == 0 then
			addLedgeTuft(parent, Vector3.new(point.X + 1.4, baseY + 0.6, point.Z + 0.8), rng:NextNumber(1.8, 2.8), rng)
		end
	end
end

local function _plantReferenceTrees(parent: Instance, tiers: { TierInfo }, baseY: number, rng: Random)
	local function ground(x: number, z: number, kind: TreeModels.TreeKind, scale: number)
		local y = groundYAt(x, z, false)
		TreeModels.spawnScaled(parent, Vector3.new(x, y, z), rng, kind, scale)
	end
	local function ledge(tierIndex: number, x: number, z: number, kind: TreeModels.TreeKind, scale: number)
		local tier = tiers[tierIndex]
		if tier then
			TreeModels.spawnScaled(parent, Vector3.new(x, tier.Top + 0.32, z), rng, kind, scale)
		end
	end

	-- Ground-level frame: oversized round broadleaf trees, palms, and pines.
	-- Points that used to sit on the old, smaller base moved out to the wider
	-- skirt so the taller first tier does not swallow them.
	ground(-248, 50, "broadleaf", 2.0)
	ground(-248, -30, "broadleaf", 1.8)
	ground(-120, 82, "broadleaf", 1.6)
	ground(-86, 84, "broadleaf", 1.35)
	ground(-250, 8, "broadleaf", 1.7)
	ground(-100, -42, "broadleaf", 1.45)
	ground(-250, 36, "broadleaf", 1.7)
	ground(-98, 24, "broadleaf", 1.35)
	ground(-118, 76, "broadleaf", 1.5)
	ground(-86, 58, "palm", 1.15)
	ground(-78, -34, "palm", 1.0)
	ground(-204, 76, "palm", 1.05)
	ground(-238, 46, "palm", 1.0)
	ground(-118, -48, "palm", 0.95)
	ground(-82, 36, "palm", 1.0)
	ground(-150, 72, "palm", 1.0)
	ground(-246, 72, "pine", 1.35)
	ground(-96, 88, "pine", 1.1)
	ground(-246, 22, "palm", 0.9)

	-- Basin groves around the satellite peaks keep the flanks from reading as
	-- empty lawn between the stone.
	ground(-155, 150, "pine", 1.25)
	ground(-235, 155, "broadleaf", 1.4)
	ground(-250, 120, "pine", 1.2)
	ground(-120, 145, "pine", 1.05)
	ground(-95, 125, "broadleaf", 1.2)
	ground(-65, 110, "pine", 1.0)
	ground(-28, 120, "broadleaf", 1.1)
	ground(-20, 92, "palm", 0.95)
	ground(-22, 68, "pine", 1.0)
	ground(-35, 45, "broadleaf", 1.1)
	ground(-150, -140, "pine", 1.3)
	ground(-240, -140, "broadleaf", 1.45)
	ground(-250, -95, "pine", 1.15)
	ground(-155, -85, "broadleaf", 1.2)
	ground(-135, -120, "pine", 1.05)
	ground(-90, -125, "pine", 1.0)
	ground(-145, -25, "broadleaf", 1.15)
	ground(-80, -45, "pine", 1.0)
	ground(-245, 0, "pine", 1.1)
	ground(-245, 50, "broadleaf", 1.2)
	ground(-110, 60, "pine", 1.0)
	ground(-90, 40, "broadleaf", 1.1)
	ground(-125, -20, "pine", 0.95)

	-- Ledge trees on the exposed rings of each tier. Each point sits on its
	-- own tier and outside the next tier up, so nothing is buried by the
	-- enlarged terraces.
	ledge(1, -114, 58, "broadleaf", 1.55)
	ledge(1, -124, 58, "pine", 1.05)
	ledge(2, -130, 45, "pine", 1.0)
	ledge(2, -210, -20, "broadleaf", 1.2)
	ledge(3, -160, 52, "broadleaf", 1.15)
	ledge(3, -222, 20, "pine", 0.95)
	ledge(4, -150, -6, "pine", 0.9)
	ledge(4, -210, -6, "broadleaf", 1.0)
	ledge(5, -158, 10, "pine", 0.85)
	ledge(5, -208, 42, "pine", 0.8)
	ledge(6, -175, 30, "broadleaf", 1.0)
	ledge(6, -200, 10, "pine", 0.7)

	-- Ferns and berry bushes tucked into ledge corners and around the base.
	ledge(1, -112, 50, "fern", 1.3)
	ledge(2, -128, 36, "fern", 1.0)
	ledge(3, -140, 44, "fern", 0.9)
	ledge(4, -150, -8, "fern", 0.85)
	ledge(5, -160, 40, "fern", 0.8)
	ledge(6, -190, 8, "fern", 0.7)
	ground(-98, 70, "bush", 1.1)
	ground(-200, 70, "bush", 1.2)
	ground(-248, -10, "bush", 1.0)
	ground(-70, 54, "bush", 1.0)
	ground(-240, 62, "bush", 1.1)
	ground(-84, -34, "bush", 0.9)
	ground(-110, 90, "fern", 1.3)
	ground(-250, -30, "fern", 1.2)
	ground(-62, 30, "fern", 1.1)
end

-- Natural mountain peaks: layered block strata that echo the smooth rocky
-- cones of the border range at a smaller scale, instead of the old ceremonial
-- terraces, staircases, and waterfall.
local COLORS_GRASS = {
	Color3.fromRGB(92, 126, 74),
	Color3.fromRGB(84, 116, 68),
	Color3.fromRGB(108, 140, 86),
}
local COLORS_FLOCK = {
	Color3.fromRGB(125, 127, 114),
	Color3.fromRGB(112, 115, 100),
	Color3.fromRGB(138, 138, 124),
}

-- Blocky chunk mountain: overlapping cubes and near-cubes of varied sizes are
-- stacked in jittered rings up a short, wide cone. Kept squat (less height and
-- only slight tilt) so it reads as a pile of cubic rock chunks rather than
-- towers or terraces.
local function buildNaturalPeak(
	parent: Instance,
	cx: number,
	cz: number,
	baseRadius: number,
	height: number,
	baseY: number,
	rng: Random
)
	local levels = math.max(4, math.ceil(height / 3.4))
	local layerHeight = height / levels

	local function addChunk(x: number, y: number, z: number, size: number, heightFraction: number)
		local sx = size * rng:NextNumber(0.86, 1.14)
		local sy = size * rng:NextNumber(0.8, 1.12)
		local sz = size * rng:NextNumber(0.86, 1.14)
		-- Only the lowest skirt is grassy; most chunks read as cool gray mossy
		-- rock like a mountain block pile.
		local isGreen = heightFraction < 0.2 or (heightFraction < 0.32 and rng:NextNumber() < 0.07)
		local color: Color3
		local material: Enum.Material
		if isGreen then
			color = COLORS_GRASS[rng:NextInteger(1, #COLORS_GRASS)]:Lerp(COLORS_FLOCK[rng:NextInteger(1, #COLORS_FLOCK)], rng:NextNumber(0.05, 0.4))
			material = Enum.Material.Grass
		elseif heightFraction > 0.58 then
			color = ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)]:Lerp(COLORS_FLOCK[rng:NextInteger(1, #COLORS_FLOCK)], rng:NextNumber(0, 0.3))
			material = if rng:NextNumber() < 0.4 then Enum.Material.Rock else Enum.Material.Slate
		else
			color = COLORS_FLOCK[rng:NextInteger(1, #COLORS_FLOCK)]:Lerp(ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)], rng:NextNumber(0.1, 0.45))
			local roll = rng:NextNumber()
			material = if roll < 0.4 then Enum.Material.Slate elseif roll < 0.72 then Enum.Material.Concrete else Enum.Material.Rock
		end
		-- Slight tilt only: yaw stays varied, pitch/roll within about a degree.
		local cf = CFrame.new(x, y, z)
			* CFrame.Angles(
				math.rad(rng:NextNumber(-1, 1)),
				rng:NextNumber(0, math.pi * 2),
				math.rad(rng:NextNumber(-1, 1))
			)
		local part = buildRockPart(parent, "MountainChunk", Vector3.new(sx, sy, sz), cf, color, material)
		part.CastShadow = true
	end

	for level = 1, levels do
		local f = (level - 0.5) / levels
		local radius = baseRadius * math.max(0.1, 1.04 - f) ^ 0.86
		local bandY = baseY + f * height
		local block = math.clamp(radius * 0.56, 3.4, 24)
		local wobbleX = math.noise(cx * 0.06, level * 0.19, 1.3) * baseRadius * 0.065
		local wobbleZ = math.noise(cz * 0.06, level * 0.17, 4.7) * baseRadius * 0.065
		local ox = cx + wobbleX
		local oz = cz + wobbleZ

		-- Core chunk anchors the centre of the heap.
		addChunk(ox, bandY + rng:NextNumber(-0.3, 0.3) * layerHeight, oz, block * 1.2, f)

		-- Inner ring, outer ring, and a broken rim of smaller cubes.
		local ringSpecs = {
			{ Dist = 0.48, Size = 0.95, Spacing = 0.84, Jitter = 0.55 },
			{ Dist = 0.8, Size = 0.78, Spacing = 0.94, Jitter = 0.6 },
			{ Dist = 1.0, Size = 0.58, Spacing = 1.16, Jitter = 0.7 },
		}
		for ringIndex, spec in ringSpecs do
			local ringRadius = radius * spec.Dist
			local chunkSize = block * spec.Size
			local circumference = math.pi * 2 * math.max(ringRadius, 1)
			local count = math.max(if ringIndex == 1 then 3 else 5, math.floor(circumference / (chunkSize * spec.Spacing)))
			local baseAngle = level * 1.37 + ringIndex * 2.1
			for index = 0, count - 1 do
				if ringIndex == 3 and rng:NextNumber() < 0.2 then
					continue
				end
				local angle = baseAngle + (index / count) * math.pi * 2 + rng:NextNumber(-spec.Jitter, spec.Jitter) * 0.55
				local dist = ringRadius * rng:NextNumber(0.88, 1.12)
				local size = chunkSize * rng:NextNumber(0.82, 1.2)
				local y = bandY + rng:NextNumber(-0.34, 0.34) * layerHeight
				addChunk(
					ox + math.cos(angle) * dist,
					y,
					oz + math.sin(angle) * dist,
					size,
					f + rng:NextNumber(-0.04, 0.04)
				)
			end
		end
	end

	-- A couple of loose top blocks for an uneven block-pile summit.
	for index = 1, 2 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(0, baseRadius * 0.08)
		addChunk(
			cx + math.cos(angle) * dist,
			baseY + height + (index - 1) * (baseRadius * 0.06),
			cz + math.sin(angle) * dist,
			math.clamp(baseRadius * (0.17 - index * 0.025), 3, 7),
			0.9
		)
	end

	-- Ground-hugging boulders scatter around the base.
	for _ = 1, math.max(4, math.floor(baseRadius / 9)) do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = baseRadius * rng:NextNumber(0.98, 1.16)
		local size = rng:NextNumber(2.2, 4.4)
		addChunk(
			cx + math.cos(angle) * dist,
			baseY + size * 0.3,
			cz + math.sin(angle) * dist,
			size,
			0.12
		)
	end
end

-- Low-elevation hiking trail wrapping around a peak: narrow, level dirt slabs
-- (no pitch/roll tilt) with gentle overlapping rise and low stone shoulder
-- blocks, like a path cut along a grassy mountain flank.
local function buildWrappedMountainTrail(
	parent: Instance,
	cx: number,
	cz: number,
	radiusX: number,
	radiusZ: number,
	baseY: number,
	width: number,
	maxLift: number,
	steps: number,
	startAngle: number,
	endAngle: number
)
	local function pointAt(angle: number): Vector2
		return Vector2.new(
			cx + math.cos(angle) * radiusX * (1 + math.sin(angle * 3 + 0.6) * 0.012),
			cz + math.sin(angle) * radiusZ * (1 + math.cos(angle * 2 + 0.3) * 0.014)
		)
	end
	local function colorAt(index: number): Color3
		local wave = math.sin(index * 1.9)
		local r = 196 + math.round(wave * 3)
		local g = 171 + math.round(wave * 3)
		local b = 132 + math.round(wave * 2)
		return Color3.fromRGB(r, g, b)
	end
	for index = 0, steps - 1 do
		local t = index / (steps - 1)
		local angle = startAngle + (endAngle - startAngle) * t
		local nextAngle = startAngle + (endAngle - startAngle) * math.min(1, t + 1 / (steps - 1))
		local pos = pointAt(angle)
		local ahead = pointAt(nextAngle)
		local direction = ahead - pos
		if direction.Magnitude < 0.05 then
			direction = Vector2.new(-math.sin(angle), math.cos(angle))
		end
		local stepLength = math.max(1.8, direction.Magnitude * 1.32)
		local lift = maxLift * math.sin(t * math.pi) ^ 1.5
		local topY = baseY + lift + 0.09
		local bottomY = baseY - 0.35
		local blockHeight = topY - bottomY
		local centerY = (topY + bottomY) * 0.5
		-- Yaw-only orientation: entirely horizontal top surface.
		local cframe = CFrame.lookAt(
			Vector3.new(pos.X, centerY, pos.Y),
			Vector3.new(pos.X + direction.X, centerY, pos.Y + direction.Y),
			Vector3.new(0, 1, 0)
		)
		local part = buildRockPart(
			parent,
			"MountainTrailStep",
			Vector3.new(width, blockHeight, stepLength),
			cframe,
			colorAt(index),
			Enum.Material.Ground
		)
		part.CastShadow = false
		-- Thin dirt tread on top keeps the walking surface smooth and readable.
		local tread = buildRockPart(
			parent,
			"MountainTrailTread",
			Vector3.new(width - 0.9, 0.16, stepLength * 0.94),
			cframe * CFrame.new(0, blockHeight * 0.5 + 0.04, 0),
			colorAt(index):Lerp(Color3.fromRGB(232, 210, 170), 0.35),
			Enum.Material.Sand
		)
		tread.CastShadow = false
		-- Low stone shoulder blocks instead of tall rails.
		for _, side in { -1, 1 } do
			local shoulder = buildRockPart(
				parent,
				"MountainTrailShoulder",
				Vector3.new(0.55, 0.32, stepLength * 0.9),
				cframe * CFrame.new(side * (width * 0.5 + 0.12), blockHeight * 0.5 - 0.04, 0),
				Color3.fromRGB(146, 140, 126),
				Enum.Material.Slate
			)
			shoulder.CastShadow = false
		end
	end
end

-- Waterfall cascade on the main peak's east face. Three short stepped drops
-- flow over wet stone slabs into a small basin just inside the trail ring.
local function buildPeakWaterfall(
	parent: Instance,
	cx: number,
	cz: number,
	angle: number,
	baseY: number,
	height: number
)
	local outDir = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
	local function radialPoint(radius: number, y: number): Vector3
		return Vector3.new(cx, y, cz) + outDir * radius
	end
	local function yawCFrame(radius: number, y: number)
		return CFrame.lookAt(radialPoint(radius, y), radialPoint(radius, y) + outDir, Vector3.new(0, 1, 0))
	end
	local function water(name: string, size: Vector3, cf: CFrame, transparency: number, color: Color3?)
		local part = makePart(parent, name, size, cf, color or Color3.fromRGB(126, 194, 214), Enum.Material.SmoothPlastic, nil, false, false)
		part.Transparency = transparency
		part.Reflectance = 0.05
		part.CastShadow = false
		return part
	end
	local function foam(name: string, size: Vector3, cf: CFrame, transparency: number)
		local part = makePart(parent, name, size, cf, Color3.fromRGB(233, 244, 241), Enum.Material.SmoothPlastic, nil, false, false)
		part.Transparency = transparency
		part.CastShadow = false
		return part
	end
	local function wetRock(name: string, size: Vector3, radius: number, y: number)
		local cf = yawCFrame(radius, y)
		buildRockPart(parent, name, size, cf, Color3.fromRGB(82, 92, 98), Enum.Material.Slate)
	end

	local topY = baseY + height * 0.62
	local midY = baseY + height * 0.28
	local rTop = 30
	local rMid = 42
	local rBase = 58
	local width = 3.8

	-- Spring lip and wet stone backing slabs behind each drop.
	wetRock("WaterfallUpperRock", Vector3.new(3.2, 3.4, 5.2), rTop + 1.2, topY - 0.4)
	water("WaterfallSpring", Vector3.new(6.2, 0.28, 5), yawCFrame(rTop - 1.4, topY), 0.2, Color3.fromRGB(116, 186, 206))
	foam("WaterfallSpringFoam", Vector3.new(4.6, 0.1, 3.2), yawCFrame(rTop - 0.2, topY + 0.18), 0.4)

	local upperHeight = topY - (midY + 0.6)
	wetRock("WaterfallUpperWall", Vector3.new(3.4, upperHeight + 1.2, width + 2.4), (rTop + rMid) * 0.5, (topY + midY) * 0.5)
	water("WaterfallUpper", Vector3.new(1.1, upperHeight, width), yawCFrame((rTop + rMid) * 0.5 + 1.7, (topY + midY) * 0.5 + 0.3), 0.2)
	water("WaterfallUpperGlow", Vector3.new(0.5, upperHeight * 0.92, width * 0.48), yawCFrame((rTop + rMid) * 0.5 + 2.3, (topY + midY) * 0.5 + 0.3), 0.42, Color3.fromRGB(205, 236, 244))
	foam("WaterfallUpperSplash", Vector3.new(3.2, 0.14, width + 0.9), yawCFrame(rMid + 0.8, midY + 1.0), 0.36)

	local lowerTop = midY + 0.6
	local lowerDrop = lowerTop - (baseY + 0.7)
	wetRock("WaterfallLowerWall", Vector3.new(4.2, lowerDrop + 1.4, width + 2.8), (rMid + rBase) * 0.5 + 2, (lowerTop + baseY) * 0.5)
	water("WaterfallLower", Vector3.new(1.3, lowerDrop, width + 0.4), yawCFrame((rMid + rBase) * 0.5 + 3.4, (lowerTop + baseY) * 0.5 + 0.3), 0.18)
	water("WaterfallLowerGlow", Vector3.new(0.55, lowerDrop * 0.94, (width + 0.4) * 0.48), yawCFrame((rMid + rBase) * 0.5 + 4.0, (lowerTop + baseY) * 0.5 + 0.3), 0.42, Color3.fromRGB(205, 236, 244))

	-- Pool basin tucked between the cliff foot and the trail.
	local basinPos = radialPoint(rBase, baseY + 0.12)
	local basin = addSphere(
		parent,
		"WaterfallBasin",
		Vector3.new(17, 0.8, 12),
		CFrame.new(basinPos) * CFrame.Angles(0, -angle, 0),
		Color3.fromRGB(98, 102, 98),
		Enum.Material.Slate,
		false
	)
	basin.Transparency = 0.05
	local pool = addSphere(
		parent,
		"WaterfallPool",
		Vector3.new(15, 0.72, 10.2),
		CFrame.new(radialPoint(rBase + 0.5, baseY + 0.36)) * CFrame.Angles(0, -angle, 0),
		Color3.fromRGB(92, 168, 190),
		Enum.Material.SmoothPlastic,
		false
	)
	pool.Transparency = 0.16
	pool.Reflectance = 0.06
	pool.CastShadow = false
	foam("WaterfallPoolFoam", Vector3.new(9, 0.1, 3.8), yawCFrame(rBase - 1.5, baseY + 0.78), 0.38)
	foam("WaterfallPoolRim", Vector3.new(15.6, 0.06, 10.8), CFrame.new(radialPoint(rBase + 0.5, baseY + 0.5)) * CFrame.Angles(0, -angle, 0), 0.72)

	-- A few chunks ring the pool so it feels nestled in the rocky foot.
	for index = 1, 5 do
		local side = if index % 2 == 0 then 1 else -1
		local along = (math.floor(index / 2) * 3.4 - 3)
		local pos = radialPoint(rBase + 7.5, baseY + 0.8) + tangent * (side * (6.4 + along * 0.3))
		local size = 3.2 + (index % 3) * 0.7
		local rock = makePart(
			parent,
			"WaterfallBoulder",
			Vector3.new(size, size * 0.72, size * 0.9),
			CFrame.new(pos) * CFrame.Angles(0, index * 0.8, 0),
			ROCK_COLORS[(index % #ROCK_COLORS) + 1],
			Enum.Material.Slate,
			nil,
			true
		)
		rock.CastShadow = true
	end
end

local function buildReferenceCliff(folder: Folder)
	local baseY = groundYAt(-150, 20, true)
	local rng = Random.new(20261217)

	-- Shorter than the first pass (main ~52 studs, satellites 14-32) so the
	-- block piles feel like low chunk mountains under the taller border range.
	buildNaturalPeak(folder, -171, 18, 64, 52, baseY, rng)
	buildNaturalPeak(folder, -190, 118, 44, 32, baseY, rng)
	buildNaturalPeak(folder, -222, -116, 38, 26, baseY, rng)
	buildNaturalPeak(folder, -73, 100, 30, 20, baseY, rng)
	buildNaturalPeak(folder, -86, -78, 24, 16, baseY, rng)
	buildNaturalPeak(folder, -238, -142, 23, 18, baseY, rng)
	buildNaturalPeak(folder, -135, 140, 21, 17, baseY, rng)
	buildNaturalPeak(folder, -58, 142, 22, 17, baseY, rng)
	buildNaturalPeak(folder, -240, 150, 19, 16, baseY, rng)
	buildNaturalPeak(folder, -80, -128, 16, 13, baseY, rng)
	buildNaturalPeak(folder, -122, 118, 18, 15, baseY, rng)

	-- Stepped waterfall on the main peak's east flank, pooled just inside the
	-- hiking trail ring.
	buildPeakWaterfall(folder, -171, 18, 0.2, baseY, 52)

	-- Flat approach from the mountain entrance to the hiking trail.
	buildMountainPath(folder, {
		Vector2.new(-34, 15),
		Vector2.new(-52, 16),
		Vector2.new(-72, 16),
		Vector2.new(-85, 18),
	}, baseY, 5.6)

	-- Wrapping hiking trail: east flank -> south flank -> west flank, a gentle
	-- ~4.5-stud rise mid-way and back down, horizontal slabs with low shoulders.
	buildWrappedMountainTrail(
		folder,
		-171,
		18,
		86,
		82,
		baseY,
		5.8,
		4.5,
		84,
		0,
		-math.pi
	)

	-- Sparse connector trails that stay outside the block piles.
	buildMountainPath(folder, {
		Vector2.new(-257, 18),
		Vector2.new(-262, 34),
		Vector2.new(-264, 52),
	}, baseY, 5)

	-- Sign sits beside the trail entry, not on the path or travel arrival.
	buildSignpost(folder, -47, 9.2, "MOUNTAIN PASS", 150)
	buildSignpost(folder, -263, 26, "WEST CRAG", 165)

	buildBaseScatter(folder, baseY, rng)

	-- Light pine dressing on the clear outer skirts away from the trail ring.
	local otherPeaks = {
		{ -190, 118, 44 }, { -222, -116, 38 }, { -73, 100, 30 }, { -86, -78, 24 },
		{ -238, -142, 23 }, { -135, 140, 21 }, { -58, 142, 22 }, { -240, 150, 19 },
		{ -80, -128, 16 }, { -122, 118, 18 },
	}
	for index = 1, 22 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(100, 122)
		local x = -171 + math.cos(angle) * dist
		local z = 18 + math.sin(angle) * dist
		local clear = true
		for _, peak in otherPeaks do
			local dx = x - peak[1]
			local dz = z - peak[2]
			if math.sqrt(dx * dx + dz * dz) < peak[3] + 10 then
				clear = false
				break
			end
		end
		if clear then
			local y = groundYAt(x, z, false)
			if y then
				TreeModels.spawnScaled(folder, Vector3.new(x, y, z), rng, if index % 3 == 0 then "broadleaf" else "pine", rng:NextNumber(0.9, 1.3))
			end
		end
	end

	print("[SaltpineCove][Exploration] low blocky mountain range with hiking trail and waterfall ready (11 peaks)")
end

local function buildMountain(folder: Folder)
	buildReferenceCliff(folder)
end

-- Beach dressing -------------------------------------------------------

local function buildDriftwood(parent: Instance, x: number, z: number, yaw: number, length: number)
	local gy = groundYAt(x, z, false)
	local base = CFrame.new(x, gy + 0.36, z) * CFrame.Angles(0, math.rad(yaw), math.rad(3))
	makePart(
		parent,
		"DriftwoodLog",
		Vector3.new(length, 0.7, 0.7),
		base,
		Color3.fromRGB(172, 148, 116),
		Enum.Material.Wood,
		Enum.PartType.Cylinder,
		false,
		false
	)
	makePart(
		parent,
		"DriftwoodStub",
		Vector3.new(0.26, 0.26, 1.5),
		base * CFrame.new(length * 0.18, 0.18, 0.45) * CFrame.Angles(math.rad(-16), math.rad(38), 0),
		Color3.fromRGB(150, 126, 96),
		Enum.Material.Wood,
		nil,
		false,
		false
	)
end

local function buildBeachBoulder(parent: Instance, x: number, z: number, size: number, rng: Random)
	local gy = groundYAt(x, z, false)
	addSphere(
		parent,
		"BeachBoulder",
		Vector3.new(size, size * 0.62, size * 0.88),
		CFrame.new(x, gy + size * 0.28, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), rng:NextNumber(-0.08, 0.08)),
		Color3.fromRGB(132, 130, 120),
		Enum.Material.Slate
	)
end

local function buildBeachShell(parent: Instance, x: number, z: number, rng: Random)
	local gy = groundYAt(x, z, false)
	addSphere(
		parent,
		"BeachShell",
		Vector3.new(rng:NextNumber(0.6, 1.1), 0.3, rng:NextNumber(0.5, 0.9)),
		CFrame.new(x, gy + 0.15, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
		if rng:NextNumber() < 0.5 then Color3.fromRGB(238, 224, 202) else Color3.fromRGB(246, 238, 222),
		Enum.Material.SmoothPlastic
	)
end

local function buildBeachMat(parent: Instance, x: number, z: number, yaw: number)
	local gy = groundYAt(x, z, false)
	local base = CFrame.new(x, gy + 0.05, z) * CFrame.Angles(0, math.rad(yaw), 0)
	makePart(parent, "BeachMat", Vector3.new(7, 0.08, 4.2), base, Color3.fromRGB(238, 228, 205), Enum.Material.Fabric, nil, false, false)
	makePart(
		parent,
		"BeachMatTrim",
		Vector3.new(7.2, 0.05, 4.4),
		base * CFrame.new(0, -0.02, 0),
		Color3.fromRGB(196, 150, 110),
		Enum.Material.Fabric,
		nil,
		false,
		false
	)
	makePart(
		parent,
		"UmbrellaPole",
		Vector3.new(0.18, 6, 0.18),
		base * CFrame.new(2.1, 3, 0),
		Color3.fromRGB(122, 91, 62),
		Enum.Material.Wood,
		nil,
		false,
		false
	)
	-- Thin stacked discs read as a low-poly parasol without a mesh asset.
	local canopy = base * CFrame.new(2.1, 5.9, 0) * CFrame.Angles(0, 0, math.rad(90))
	makePart(
		parent,
		"UmbrellaCanopy",
		Vector3.new(0.16, 6.4, 6.4),
		canopy,
		Color3.fromRGB(238, 228, 205),
		Enum.Material.Fabric,
		Enum.PartType.Cylinder,
		false,
		false
	)
	makePart(
		parent,
		"UmbrellaCap",
		Vector3.new(0.16, 3.2, 3.2),
		canopy * CFrame.new(0.3, 0, 0),
		Color3.fromRGB(226, 208, 172),
		Enum.Material.Fabric,
		Enum.PartType.Cylinder,
		false,
		false
	)
end

local function buildBeachLantern(parent: Instance, x: number, z: number)
	local gy = groundYAt(x, z, false)
	makePart(
		parent,
		"BeachLanternBase",
		Vector3.new(0.95, 0.22, 0.95),
		CFrame.new(x, gy + 0.11, z),
		Color3.fromRGB(136, 133, 122),
		Enum.Material.Slate,
		nil,
		true,
		false
	)
	makePart(
		parent,
		"BeachLanternPost",
		Vector3.new(0.26, 2.9, 0.26),
		CFrame.new(x, gy + 1.62, z),
		Color3.fromRGB(122, 91, 62),
		Enum.Material.WoodPlanks,
		nil,
		true,
		false
	)
	makePart(parent, "BeachLanternTray", Vector3.new(0.7, 0.1, 0.7), CFrame.new(x, gy + 3.02, z), Color3.fromRGB(72, 68, 60), Enum.Material.Metal)
	makePart(
		parent,
		"BeachLanternGlass",
		Vector3.new(0.54, 0.58, 0.54),
		CFrame.new(x, gy + 3.34, z),
		EnvironmentConfig.LampOffColor,
		Enum.Material.SmoothPlastic,
		nil,
		false,
		false
	)
	makePart(parent, "BeachLanternCap", Vector3.new(0.78, 0.12, 0.78), CFrame.new(x, gy + 3.68, z), Color3.fromRGB(72, 68, 60), Enum.Material.Metal)
end

local function buildCoast(folder: Folder)
	local baseY = groundYAt(0, -150, true)

	-- The sand runs 460 studs along the shore, but the west end steps seaward
	-- around the South Crag so it does not bury the crag's stairs and pass
	-- trail. The sea edge (z=-163) stays fixed so wet sand, foam, pier, sea
	-- shelves, and the ferry landing keep their alignment.
	makePart(
		folder,
		"Beach",
		Vector3.new(380, 0.6, 68),
		CFrame.new(40, baseY + 0.3, -129),
		Color3.fromRGB(226, 208, 172),
		Enum.Material.SmoothPlastic,
		nil,
		true,
		true
	)
	makePart(
		folder,
		"BeachWest",
		Vector3.new(80, 0.6, 33),
		CFrame.new(-190, baseY + 0.3, -146.5),
		Color3.fromRGB(226, 208, 172),
		Enum.Material.SmoothPlastic,
		nil,
		true,
		true
	)
	makePart(
		folder,
		"WetSand",
		Vector3.new(460, 0.03, 8),
		CFrame.new(0, baseY + 0.615, -158.5),
		Color3.fromRGB(198, 178, 140),
		Enum.Material.SmoothPlastic,
		nil,
		false,
		false
	)
	buildOceanFloor(folder, baseY)
	buildSea(folder, baseY)
	buildOceanBarriers(folder, baseY)

	-- The swash line is a named anchor so the client can animate the foam
	-- rolling up the sand and retreating again.
	local foam = makePart(
		folder,
		"ShoreFoam",
		Vector3.new(460, 0.025, 2.2),
		CFrame.new(0, baseY + 0.46, -163.0),
		Color3.fromRGB(235, 246, 244),
		Enum.Material.SmoothPlastic,
		nil,
		false,
		false
	)
	foam.Transparency = 0.55
	foam:SetAttribute("WaveBaseZ", foam.Position.Z)
	foam:SetAttribute("WaveBaseY", foam.Position.Y)
	foam:SetAttribute("WaveBaseTransparency", foam.Transparency)

	makePart(
		folder,
		"ShoreFoamInset",
		Vector3.new(460, 0.03, 1.0),
		CFrame.new(0, baseY + 0.5, -164.6),
		Color3.fromRGB(245, 251, 248),
		Enum.Material.SmoothPlastic,
		nil,
		false,
		false
	).Transparency = 0.76

	-- Breakers that run in toward the swash line, in two staggered rows so the
	-- widened shore keeps its rhythm. The client drives their motion; these are
	-- the spawn anchors.
	local waveRng = Random.new(20261216)
	local waveIndex = 0
	for row = 0, 1 do
		for x = -216, 216, 12 do
			waveIndex += 1
			local breaker = makePart(
				folder,
				"ShoreWave",
				Vector3.new(11.5, 0.22, 0.9),
				CFrame.new(
					x + waveRng:NextNumber(-1.2, 1.2),
					baseY + 0.43,
					-171 - row * 8 - waveRng:NextNumber(0, 4)
				),
				Color3.fromRGB(224, 242, 246),
				Enum.Material.SmoothPlastic,
				nil,
				false,
				false
			)
			breaker.Transparency = 0.76
			breaker.CastShadow = false
			breaker:SetAttribute("WavePhase", (waveIndex % 7) / 7 + row * 0.11)
			breaker:SetAttribute("WaveSpeed", waveRng:NextNumber(0.85, 1.2))
			breaker:SetAttribute("WaveTravel", waveRng:NextNumber(5, 9))
		end
	end

	-- Distant whitecaps so the open water reads as moving sea instead of a
	-- painted sheet. The client drifts and fades these.
	local rippleIndex = 0
	for pass = 1, 4 do
		for x = -216, 216, 24 do
			rippleIndex += 1
			local ripple = makePart(
				folder,
				"SeaRipple",
				Vector3.new(13.5, 0.04, 0.55),
				CFrame.new(
					x + waveRng:NextNumber(-4, 4),
					baseY + 0.42,
					-188 - pass * 26 - waveRng:NextNumber(0, 8)
				),
				Color3.fromRGB(198, 229, 234),
				Enum.Material.SmoothPlastic,
				nil,
				false,
				false
			)
			ripple.Transparency = 0.82
			ripple.CastShadow = false
			ripple:SetAttribute("RipplePhase", (rippleIndex % 11) / 11)
			ripple:SetAttribute("RippleSpeed", waveRng:NextNumber(0.7, 1.15))
			ripple:SetAttribute("RippleTravel", waveRng:NextNumber(10, 20))
		end
	end

	makePart(
		folder,
		"PierDeck",
		Vector3.new(12, 0.4, 52),
		CFrame.new(0, baseY + 1.1, -180),
		Color3.fromRGB(156, 119, 84),
		Enum.Material.WoodPlanks,
		nil,
		true,
		true
	)
	for _, z in { -158, -172, -186, -200 } do
		for _, x in { -5.2, 5.2 } do
			makePart(
				folder,
				"PierPost",
				Vector3.new(0.6, 4.2, 0.6),
				CFrame.new(x, baseY + 0.1, z),
				Color3.fromRGB(122, 91, 62),
				Enum.Material.Wood,
				nil,
				false,
				false
			)
		end
	end
	for _, x in { -6.1, 6.1 } do
		makePart(
			folder,
			"PierRail",
			Vector3.new(0.22, 0.8, 52),
			CFrame.new(x, baseY + 1.6, -180),
			Color3.fromRGB(176, 139, 98),
			Enum.Material.Wood,
			nil,
			true,
			false
		)
	end

	-- The wider sand carries shells, driftwood, boulders, tucked mats, and
	-- lanterns. Everything stays off the central pier walkway and clear of
	-- the expansion farm fronts.
	local coastRng = Random.new(20261206)
	for _, point in {
		{ x = -82, z = -118 },
		{ x = -66, z = -136 },
		{ x = -50, z = -120 },
		{ x = -34, z = -148 },
		{ x = -104, z = -142 },
		{ x = -128, z = -120 },
		{ x = -152, z = -132 },
		{ x = -176, z = -146 },
		{ x = -200, z = -134 },
		{ x = -218, z = -150 },
		{ x = 38, z = -118 },
		{ x = 54, z = -138 },
		{ x = 70, z = -126 },
		{ x = 86, z = -148 },
		{ x = 110, z = -132 },
		{ x = 134, z = -122 },
		{ x = 158, z = -144 },
		{ x = 182, z = -130 },
		{ x = 206, z = -146 },
		{ x = 222, z = -126 },
		{ x = -18, z = -118 },
		{ x = 18, z = -124 },
		{ x = -16, z = -160 },
		{ x = 24, z = -158 },
	} do
		buildBeachShell(folder, point.x, point.z, coastRng)
	end

	for _, point in {
		{ x = -140, z = -152, yaw = 18, length = 5.0 },
		{ x = -84, z = -150, yaw = -12, length = 4.2 },
		{ x = -30, z = -122, yaw = 62, length = 3.6 },
		{ x = 48, z = -152, yaw = 8, length = 4.4 },
		{ x = 118, z = -150, yaw = -24, length = 5.0 },
		{ x = 172, z = -152, yaw = 32, length = 4.0 },
		{ x = 210, z = -138, yaw = -8, length = 3.6 },
		{ x = -206, z = -158, yaw = 14, length = 4.2 },
		{ x = -228, z = -136, yaw = -30, length = 3.8 },
	} do
		buildDriftwood(folder, point.x, point.z, point.yaw, point.length)
	end

	for _, point in {
		{ x = -116, z = -150, size = 2.4 },
		{ x = -68, z = -132, size = 1.8 },
		{ x = -24, z = -156, size = 2.8 },
		{ x = 64, z = -130, size = 2.1 },
		{ x = 102, z = -152, size = 2.6 },
		{ x = 150, z = -136, size = 1.7 },
		{ x = 196, z = -150, size = 2.3 },
		{ x = -186, z = -136, size = 2.0 },
		{ x = 228, z = -152, size = 2.0 },
	} do
		buildBeachBoulder(folder, point.x, point.z, point.size, coastRng)
	end

	buildBeachMat(folder, -132, -150, 12)
	buildBeachMat(folder, 128, -150, -18)
	for _, point in {
		{ x = -124, z = -152 },
		{ x = 136, z = -152 },
		{ x = -200, z = -148 },
		{ x = 200, z = -148 },
	} do
		buildBeachLantern(folder, point.x, point.z)
	end

	-- Coastal palms in two loose rows. The west end steps seaward around the
	-- south crag, and a clear lane is left in front of each expansion farm.
	local palmPoints: { { x: number, z: number } } = {
		{ x = -100, z = -120 },
		{ x = -128, z = -108 },
		{ x = -142, z = -128 },
		{ x = -176, z = -134 },
		{ x = -204, z = -136 },
		{ x = -220, z = -148 },
		{ x = -120, z = -142 },
		{ x = -148, z = -146 },
		{ x = -72, z = -140 },
		{ x = -44, z = -146 },
		{ x = -28, z = -136 },
		{ x = 36, z = -120 },
		{ x = 66, z = -128 },
		{ x = 100, z = -120 },
		{ x = 120, z = -120 },
		{ x = 150, z = -120 },
		{ x = 174, z = -120 },
		{ x = 198, z = -118 },
		{ x = 220, z = -122 },
		{ x = 48, z = -146 },
		{ x = 92, z = -140 },
		{ x = 140, z = -146 },
		{ x = 188, z = -142 },
		{ x = 212, z = -148 },
	}
	for _, point in palmPoints do
		local gy = groundYAt(point.x, point.z, false)
		TreeModels.spawn(folder, Vector3.new(point.x, gy, point.z), coastRng, "palm")
	end

	local scrubPoints: { { x: number, z: number, kind: TreeModels.TreeKind } } = {
		{ x = -88, z = -108, kind = "bush" },
		{ x = -92, z = -128, kind = "fern" },
		{ x = -112, z = -132, kind = "bush" },
		{ x = -136, z = -126, kind = "fern" },
		{ x = -164, z = -142, kind = "bush" },
		{ x = -188, z = -150, kind = "fern" },
		{ x = -216, z = -152, kind = "bush" },
		{ x = -72, z = -126, kind = "fern" },
		{ x = -36, z = -128, kind = "bush" },
		{ x = -16, z = -152, kind = "fern" },
		{ x = 12, z = -146, kind = "bush" },
		{ x = 36, z = -132, kind = "fern" },
		{ x = 72, z = -134, kind = "bush" },
		{ x = 96, z = -126, kind = "fern" },
		{ x = 120, z = -136, kind = "bush" },
		{ x = 144, z = -128, kind = "fern" },
		{ x = 168, z = -136, kind = "bush" },
		{ x = 192, z = -128, kind = "fern" },
		{ x = 216, z = -132, kind = "bush" },
		{ x = -108, z = -152, kind = "fern" },
		{ x = -52, z = -154, kind = "bush" },
		{ x = 60, z = -154, kind = "fern" },
		{ x = 108, z = -150, kind = "bush" },
		{ x = 156, z = -154, kind = "fern" },
		{ x = 204, z = -154, kind = "bush" },
	}
	for _, point in scrubPoints do
		local gy = groundYAt(point.x, point.z, false)
		TreeModels.spawn(folder, Vector3.new(point.x, gy, point.z), coastRng, point.kind)
	end
end

-- Trail lamps -----------------------------------------------------------

local LAMP_STONE = Color3.fromRGB(136, 133, 122)
local LAMP_WOOD = Color3.fromRGB(122, 91, 62)
local LAMP_METAL = Color3.fromRGB(72, 68, 60)

local function buildTrailLamp(parent: Instance, x: number, z: number)
	local gy = groundYAt(x, z, false)
	local model = Instance.new("Model")
	model.Name = "TrailLamp"

	makePart(
		model,
		"LampBase",
		Vector3.new(1.15, 0.24, 1.15),
		CFrame.new(x, gy + 0.12, z),
		LAMP_STONE,
		Enum.Material.Slate,
		nil,
		true,
		false
	)
	makePart(
		model,
		"LampPost",
		Vector3.new(0.28, 3.3, 0.28),
		CFrame.new(x, gy + 1.9, z),
		LAMP_WOOD,
		Enum.Material.WoodPlanks,
		nil,
		true,
		false
	)
	makePart(model, "LampCap", Vector3.new(0.9, 0.12, 0.9), CFrame.new(x, gy + 3.76, z), LAMP_METAL, Enum.Material.Metal)
	makePart(model, "LampTray", Vector3.new(0.74, 0.1, 0.74), CFrame.new(x, gy + 3.2, z), LAMP_METAL, Enum.Material.Metal)

	local glass = makePart(
		model,
		"LampGlass",
		Vector3.new(0.62, 0.62, 0.62),
		CFrame.new(x, gy + 3.51, z),
		EnvironmentConfig.LampOffColor,
		Enum.Material.SmoothPlastic,
		nil,
		false,
		false
	)
	glass.CastShadow = false

	for _, offset in { Vector3.new(-0.39, 0, 0), Vector3.new(0.39, 0, 0), Vector3.new(0, 0, -0.39), Vector3.new(0, 0, 0.39) } do
		makePart(
			model,
			"LampCage",
			Vector3.new(0.05, 0.74, 0.05),
			CFrame.new(x + offset.X, gy + 3.51, z + offset.Z),
			LAMP_METAL,
			Enum.Material.Metal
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

	model.PrimaryPart = glass
	model.Parent = parent
end

local function buildTrailLamps(folder: Folder)
	-- A tidy promenade row along the top of the beach. The west end steps
	-- seaward so the lanterns stay off the south crag, and the middle is left
	-- open for the pier approach.
	for x = -120, -24, 24 do
		buildTrailLamp(folder, x, -112)
	end
	for x = 24, 144, 24 do
		buildTrailLamp(folder, x, -112)
	end
	for _, point in {
		{ x = -144, z = -116 },
		{ x = -168, z = -132 },
		{ x = -192, z = -136 },
		{ x = -216, z = -140 },
		{ x = 168, z = -112 },
		{ x = 192, z = -112 },
		{ x = 216, z = -112 },
	} do
		buildTrailLamp(folder, point.x, point.z)
	end

	-- Paired lanterns down the pier.
	for _, z in { -162, -182, -202 } do
		buildTrailLamp(folder, -5.2, z)
		buildTrailLamp(folder, 5.2, z)
	end

	-- Mountain pass lamps, spaced to mark each branch without lighting the
	-- whole basin like a plaza.
	for _, point in {
		{ x = -52, z = 10 },
		{ x = -88, z = -2 },
		{ x = -108, z = -35 },
		{ x = -155, z = -60 },
		{ x = -235, z = 40 },
		{ x = -210, z = 88 },
		{ x = -137, z = 94 },
		{ x = -36, z = 80 },
		{ x = -160, z = -100 },
	} do
		buildTrailLamp(folder, point.x, point.z)
	end
end

-- Node visuals ---------------------------------------------------------

local function clearVisual(runtime: NodeRuntime)
	if runtime.Visual then
		runtime.Visual:Destroy()
		runtime.Visual = nil
	end
end

local function addRarityGlow(visual: Model, root: CFrame, item: Types.ItemDef)
	if item.Rarity ~= "Rare" and item.Rarity ~= "Mythic" then
		return
	end
	local color = ExplorationConfig.getRarityColor(item.Rarity)
	local glow = makePart(
		visual,
		"NodeGlow",
		Vector3.new(0.2, 0.2, 0.2),
		root * CFrame.new(0, 1.0, 0),
		color,
		Enum.Material.Neon,
		nil,
		false,
		false
	)
	glow.Transparency = 1
	local light = Instance.new("PointLight")
	light.Name = "NodeLight"
	light.Color = color
	light.Brightness = 0.9
	light.Range = 7
	light.Shadows = false
	light.Parent = glow
end

local function buildVisual(runtime: NodeRuntime, item: Types.ItemDef)
	clearVisual(runtime)
	local visual = Instance.new("Model")
	visual.Name = "Visual"
	local root = runtime.Anchor.CFrame
	local accent = item.AccentColor

	if item.Id == "forage_pine_cone" then
		addSphere(visual, "Cone", Vector3.new(1.2, 1.7, 1.2), root * CFrame.new(0, 0.9, 0), accent, Enum.Material.Wood)
		for index = 1, 4 do
			local angle = index * math.pi / 2
			addSphere(
				visual,
				"ConeScale",
				Vector3.new(0.45, 0.35, 0.45),
				root * CFrame.new(math.cos(angle) * 0.45, 0.55 + index * 0.2, math.sin(angle) * 0.45),
				Color3.fromRGB(112, 80, 52),
				Enum.Material.Wood
			)
		end
	elseif item.Id == "forage_chanterelle" then
		makePart(
			visual,
			"Stem",
			Vector3.new(0.9, 0.35, 0.35),
			root * CFrame.new(0, 0.35, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(238, 224, 198),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder,
			false,
			false
		)
		addSphere(visual, "Cap", Vector3.new(2.1, 0.55, 2.1), root * CFrame.new(0, 0.75, 0), accent, Enum.Material.SmoothPlastic)
	elseif item.Id == "forage_ginseng" then
		addSphere(visual, "Root", Vector3.new(0.9, 0.7, 0.9), root * CFrame.new(0, 0.35, 0), Color3.fromRGB(150, 112, 74), Enum.Material.Ground)
		for index = 1, 5 do
			local angle = (index / 5) * math.pi * 2
			addSphere(
				visual,
				"Leaf",
				Vector3.new(0.9, 0.18, 0.45),
				root * CFrame.new(math.cos(angle) * 0.45, 0.9 + (index % 2) * 0.2, math.sin(angle) * 0.45)
					* CFrame.Angles(0, -angle, math.rad(18)),
				Color3.fromRGB(96, 150, 92),
				Enum.Material.Grass
			)
		end
	elseif item.Id == "rare_quartz_crystal" then
		for index = 1, 3 do
			local angle = index * 1.9
			makePart(
				visual,
				"Crystal",
				Vector3.new(0.45, 2.3 - index * 0.25, 0.45),
				root
					* CFrame.new(math.cos(angle) * 0.45, 1.0 - index * 0.12, math.sin(angle) * 0.45)
					* CFrame.Angles(math.rad(8), angle, math.rad(10)),
				accent,
				Enum.Material.Neon,
				nil,
				false,
				false
			)
		end
	elseif item.Id == "forage_driftwood" then
		makePart(
			visual,
			"Driftwood",
			Vector3.new(3.8, 0.75, 0.75),
			root * CFrame.new(0, 0.38, 0) * CFrame.Angles(0, math.rad(18), 0),
			accent,
			Enum.Material.Wood,
			Enum.PartType.Cylinder,
			false,
			false
		)
		makePart(
			visual,
			"Branch",
			Vector3.new(1.6, 0.3, 0.3),
			root * CFrame.new(0.7, 0.75, 0.2) * CFrame.Angles(0, math.rad(48), math.rad(18)),
			Color3.fromRGB(150, 126, 94),
			Enum.Material.Wood,
			Enum.PartType.Cylinder,
			false,
			false
		)
	elseif item.Id == "forage_sea_glass" then
		local colors = {
			Color3.fromRGB(122, 190, 178),
			Color3.fromRGB(156, 200, 150),
			Color3.fromRGB(232, 220, 199),
		}
		for index = 1, 3 do
			local shard = makePart(
				visual,
				"SeaGlass",
				Vector3.new(0.75, 0.12, 0.55),
				root
					* CFrame.new((index - 2) * 0.55, 0.12 + index * 0.03, (index % 2) * 0.45)
					* CFrame.Angles(math.rad(8), index * 1.2, math.rad(6)),
				colors[index],
				Enum.Material.Glass,
				nil,
				false,
				false
			)
			shard.Transparency = 0.18
		end
	elseif item.Id == "forage_moon_shell" then
		for index = 1, 6 do
			local angle = index * 0.95
			local radius = 0.12 + index * 0.1
			local size = 0.65 - index * 0.055
			addSphere(
				visual,
				"ShellWhorl",
				Vector3.new(size, size * 0.55, size),
				root * CFrame.new(math.cos(angle) * radius, 0.25 + index * 0.13, math.sin(angle) * radius),
				accent,
				Enum.Material.SmoothPlastic
			)
		end
	elseif item.Id == "rare_amber_pearl" then
		addSphere(visual, "ShellBase", Vector3.new(1.8, 0.5, 1.4), root * CFrame.new(0, 0.25, 0), Color3.fromRGB(230, 216, 194), Enum.Material.SmoothPlastic)
		local pearl = addSphere(visual, "AmberPearl", Vector3.new(1.1, 1.1, 1.1), root * CFrame.new(0, 0.95, 0), accent, Enum.Material.Neon)
		pearl.Transparency = 0.08
	else
		addSphere(visual, "Find", Vector3.new(1.0, 1.0, 1.0), root * CFrame.new(0, 0.6, 0), accent, Enum.Material.SmoothPlastic)
	end

	addRarityGlow(visual, root, item)
	visual.Parent = runtime.Model
	runtime.Visual = visual
end

local function rollNode(runtime: NodeRuntime)
	local item = ExplorationConfig.rollForage(runtime.Biome, 1.0)
	runtime.ItemId = item.Id
	runtime.Available = true
	runtime.Model:SetAttribute("ItemId", item.Id)
	runtime.Model:SetAttribute("Available", true)
	runtime.Prompt.Enabled = true
	buildVisual(runtime, item)
end

local function createNode(parent: Instance, nodeId: string, biome: Types.Biome, x: number, z: number)
	local surfaceY = groundYAt(x, z, false)
	local anchor = makePart(
		parent,
		"NodeAnchor",
		Vector3.new(0.3, 0.3, 0.3),
		CFrame.new(x, surfaceY + 0.05, z),
		Color3.fromRGB(255, 255, 255),
		Enum.Material.SmoothPlastic,
		nil,
		false,
		false
	)
	anchor.Transparency = 1

	local model = Instance.new("Model")
	model.Name = `ForageNode_{nodeId}`
	model.PrimaryPart = anchor
	anchor.Parent = model
	model:SetAttribute("NodeId", nodeId)
	model:SetAttribute("Biome", biome)
	model:SetAttribute("Available", true)
	model.Parent = parent
	CollectionService:AddTag(model, "ForageNode")

	local prompt = Instance.new("ProximityPrompt")


	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Name = "ForagePrompt"
	prompt.ActionText = "Forage"
	prompt.ObjectText = if biome == "Mountain" then "Mountain Forage" else "Coastal Forage"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Parent = anchor

	local runtime: NodeRuntime = {
		NodeId = nodeId,
		Biome = biome,
		Model = model,
		Anchor = anchor,
		Prompt = prompt,
		ItemId = "",
		Available = true,
		Generation = 0,
		Visual = nil,
	}
	nodesById[nodeId] = runtime
	rollNode(runtime)
end

-- Public handlers ------------------------------------------------------

local function handleForageRequest(player: Player, nodeId: any)
	if typeof(nodeId) ~= "string" then
		return
	end
	local runtime = nodesById[nodeId]
	if not runtime or not runtime.Available then
		return
	end

	local now = os.clock()
	local last = lastForageAt[player]
	if last and now - last < 0.25 then
		return
	end
	lastForageAt[player] = now

	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return
	end
	if (root.Position - runtime.Anchor.Position).Magnitude > FORAGE_DISTANCE then
		Net.fireClient(player, Net.Events.Toast, "Move closer to forage.", "info")
		return
	end

	local item = ItemsConfig.get(runtime.ItemId)
	if not item then
		return
	end

	runtime.Available = false
	runtime.Generation += 1
	runtime.Model:SetAttribute("Available", false)
	runtime.Prompt.Enabled = false

	if not InventoryService.add(player, item.Id, 1, false) then
		runtime.Available = true
		runtime.Model:SetAttribute("Available", true)
		runtime.Prompt.Enabled = true
		return
	end

	local basket = ToolService.GetForageStats(player)
	local serenityLuck = player:GetAttribute("ForageLuckMultiplier")
	local serenityDouble = player:GetAttribute("ForageDoubleDropBonus")
	local luck = basket.LuckMultiplier
		* (if typeof(serenityLuck) == "number" and serenityLuck > 0 then serenityLuck else 1)
	local doubleChance = basket.DoubleDropChance
		+ (if typeof(serenityDouble) == "number" and serenityDouble > 0 then serenityDouble else 0)
	doubleChance = math.clamp(doubleChance, 0, 0.75)

	local rng = Random.new(os.clock() * 1000 + player.UserId)
	-- Double-drop applies to the base find; a luck roll awards its own item
	-- (and gets its own journal entry) instead of overwriting the base drop.
	if doubleChance > 0 and rng:NextNumber() < doubleChance then
		InventoryService.add(player, item.Id, 1, false)
	end
	if luck > 1 and rng:NextNumber() < math.min(0.35, (luck - 1) * 0.5) then
		local luckyItem = ExplorationConfig.rollForage(runtime.Biome, luck)
		if luckyItem then
			InventoryService.add(player, luckyItem.Id, 1, false)
			JournalService.RecordDiscovery(player, luckyItem.Id)
		end
	end
	InventoryService.sync(player)

	local isFirst = JournalService.RecordDiscovery(player, item.Id)
	if not isFirst then
		local rarity = if item.Rarity then ` ({item.Rarity})` else ""
		Net.fireClient(player, Net.Events.Toast, `Found {item.DisplayName}{rarity}.`, "success")
	end

	local accentHex = if item.Rarity == "Mythic"
		then "#c989ea"
		elseif item.Rarity == "Rare" then "#f2c75c"
		else "#a8d08d"
	Net.fireClient(
		player,
		Net.Events.WorldFeedback,
		runtime.Anchor.Position + Vector3.new(0, 2.5, 0),
		"ForagePick",
		`+{item.DisplayName}`,
		accentHex
	)
	OnboardingService.markStep(player, "explore_the_cove")

	clearVisual(runtime)

	local generation = runtime.Generation
	local respawnSeconds = ExplorationConfig.RespawnSeconds[runtime.Biome] or 40
	task.delay(respawnSeconds + math.random() * 8, function()
		if runtime.Generation ~= generation then
			return
		end
		rollNode(runtime)
	end)
end

function ExplorationService.init()
	if initialised then
		return
	end
	initialised = true

	local existing = Workspace:FindFirstChild(ZONE_FOLDER)
	if existing and not existing:IsA("Folder") then
		existing:Destroy()
		existing = nil
	end
	local folder: Folder
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = ZONE_FOLDER
		folder.Parent = Workspace
	end
	for _, child in folder:GetChildren() do
		child:Destroy()
	end
	folder:SetAttribute("ZoneVersion", ZONE_VERSION)

	local mountainFolder = Instance.new("Folder")
	mountainFolder.Name = "MountainTrail"
	mountainFolder.Parent = folder
	buildMountain(mountainFolder)

	local coastFolder = Instance.new("Folder")
	coastFolder.Name = "CoastalShore"
	coastFolder.Parent = folder
	buildCoast(coastFolder)
	local seaWater = coastFolder:FindFirstChild("SeaWater")
	if seaWater then
		seaWater.Parent = folder
	end

	buildSignpost(folder, -35, 9.0, "MOUNTAIN CLIFF", -90)
	buildSignpost(folder, 0, -34, "COAST & PIER", 180)

	local lampFolder = Instance.new("Folder")
	lampFolder.Name = "TrailLamps"
	lampFolder.Parent = folder
	buildTrailLamps(lampFolder)

	local nodeFolder = Instance.new("Folder")
	nodeFolder.Name = "ForageNodes"
	nodeFolder.Parent = folder

	createNode(nodeFolder, "mountain_1", "Mountain", -116, 48)
	createNode(nodeFolder, "mountain_2", "Mountain", -200, -22)
	createNode(nodeFolder, "mountain_3", "Mountain", -150, 52)
	createNode(nodeFolder, "mountain_4", "Mountain", -180, 42)
	createNode(nodeFolder, "mountain_5", "Mountain", -190, 20)
	createNode(nodeFolder, "mountain_6", "Mountain", -168, 136)
	createNode(nodeFolder, "mountain_7", "Mountain", -180, -84)
	createNode(nodeFolder, "mountain_8", "Mountain", -58, 112)

	createNode(nodeFolder, "coast_1", "Coast", -60, -125)
	createNode(nodeFolder, "coast_2", "Coast", 55, -120)
	createNode(nodeFolder, "coast_3", "Coast", -20, -140)
	createNode(nodeFolder, "coast_4", "Coast", 22, -150)
	createNode(nodeFolder, "coast_5", "Coast", 0, -185)

	Net.on(Net.Events.ForageRequest, function(player: Player, nodeId: any)
		handleForageRequest(player, nodeId)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		lastForageAt[player] = nil
	end)

	print(
		`[SaltpineCove][Exploration] zones ready with {#nodeFolder:GetChildren()} forage nodes and {#lampFolder:GetChildren()} trail lamps`
	)
end

return ExplorationService
