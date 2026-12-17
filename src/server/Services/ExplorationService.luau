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
local MountainBuilder = require(script.Parent.MountainBuilder)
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

	-- Mountain trail lamps are placed by MountainBuilder along the new trail
	-- network so they sit on branch landings instead of inside rock chunks.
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
	local mountainInfo = MountainBuilder.build(mountainFolder)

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

	for index, spot in mountainInfo.ForageSpots do
		createNode(nodeFolder, `mountain_{index}`, "Mountain", spot.X, spot.Z)
	end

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
