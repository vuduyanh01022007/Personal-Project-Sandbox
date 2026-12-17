--!strict
-- World atmosphere: procedural trees/flowers, the market trails, trail and
-- market torches, and the lamp registry used by AtmosphereService.
--
-- Everything here is cosmetic. No gameplay authority lives in this service.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local EnvironmentConfig = require(Config:WaitForChild("EnvironmentConfig"))
local WorldLayout = require(Config:WaitForChild("WorldLayout"))
local TreeModels = require(Shared:WaitForChild("Models"):WaitForChild("TreeModels"))
local TerrainBuilder = require(script.Parent.TerrainBuilder)

local SCENERY_FOLDER = "SaltpineScenery"
local TRAIL_FOLDER = "SaltpineTrails"
local TERRAIN_FOLDER = "SaltpineTerrain"

-- Layout anchors shared with the market, shelter, and travel systems.
local FARM_EDGE_X = WorldLayout.FarmEdgeX
local SHELTER_TRAIL_END_X = WorldLayout.ShelterTrailEndX
local MARKET_CENTER = WorldLayout.MarketCenter

local BARK = Color3.fromRGB(101, 76, 54)
local BARK_DARK = Color3.fromRGB(74, 55, 39)
local PINE_DARK = Color3.fromRGB(55, 92, 62)
local PINE_MID = Color3.fromRGB(69, 112, 72)
local PINE_LIGHT = Color3.fromRGB(86, 133, 82)
local LEAF_GREEN = Color3.fromRGB(96, 138, 86)
local LEAF_LIGHT = Color3.fromRGB(122, 160, 104)
local PATH = Color3.fromRGB(196, 168, 118)
local STONE = Color3.fromRGB(136, 133, 122)
local WOOD = Color3.fromRGB(122, 91, 62)
local LIGHT_WOOD = Color3.fromRGB(170, 133, 94)
local CREAM = Color3.fromRGB(247, 241, 228)
local CHARCOAL = Color3.fromRGB(58, 56, 50)
local SAGE = Color3.fromRGB(121, 150, 112)

local FLOWER_COLORS = {
	Color3.fromRGB(240, 168, 190),
	Color3.fromRGB(245, 214, 121),
	Color3.fromRGB(196, 168, 232),
	Color3.fromRGB(247, 243, 230),
	Color3.fromRGB(236, 148, 112),
}

-- Regions that must stay clear of scattered scenery. The shared layout keeps
-- these rectangles aligned with the flat farm, market square, and shelter grid.
type Rect = WorldLayout.Rect

local EXCLUSIONS: { Rect } = WorldLayout.getExclusions()

local CURATED_FLOWER_BEDS: { Vector3 } = {
	Vector3.new(-32, 0, 0),
	Vector3.new(0, 0, -32),
	Vector3.new(0, 0, 32),
	Vector3.new(-32, 0, 32),
	Vector3.new(32, 0, 32),
	Vector3.new(32, 0, -32),
}

local nightCores: { BasePart } = {}
local nightLights: { PointLight } = {}
local lampsActive = false
local lampScale = 1
local initialised = false

local EnvironmentService = {}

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
	local part = makePart(parent, name, size, cframe, color, material, nil, canCollide)
	local mesh = Instance.new("SpecialMesh")
	mesh.Name = "StretchSphere"
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

local function insideRect(x: number, z: number, rect: Rect): boolean
	return x >= rect.MinX and x <= rect.MaxX and z >= rect.MinZ and z <= rect.MaxZ
end

local function isBlocked(x: number, z: number): boolean
	for _, rect in EXCLUSIONS do
		if insideRect(x, z, rect) then
			return true
		end
	end
	return false
end

local function ensureFolder(name: string): Folder
	local existing = Workspace:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = Workspace
	return folder
end

local function clearFolder(folder: Folder)
	for _, child in folder:GetChildren() do
		child:Destroy()
	end
end

-- Trails ---------------------------------------------------------------
-- The trail is a raised, collidable sand lane with slate kerbs. It is thick
-- enough to read clearly from the default camera and from a distance.

local TRAIL_WIDTH = 8
local TRAIL_HEIGHT = 0.22
local MARKET_PLAZA_HEIGHT = 0.5

local function groundYAt(x: number, z: number): number
	local ignore: { Instance } = {}
	for _, name in { SCENERY_FOLDER, TRAIL_FOLDER } do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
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

local function buildTrailSegment(
	parent: Instance,
	from: Vector3,
	to: Vector3,
	width: number,
	groundY: number,
	trimStart: number?,
	trimEnd: number?
)
	local delta = to - from
	local length = delta.Magnitude
	if length < 0.5 then
		return
	end
	local mid = from + delta * 0.5
	local centerY = groundY + TRAIL_HEIGHT * 0.5
	local cframe = CFrame.lookAt(
		Vector3.new(mid.X, centerY, mid.Z),
		Vector3.new(to.X, centerY, to.Z)
	)

	makePart(
		parent,
		"Trail",
		Vector3.new(width, TRAIL_HEIGHT, length + 0.8),
		cframe,
		PATH,
		Enum.Material.Sand,
		nil,
		true,
		false
	)

	-- Keep kerbs from running across a junction or under the plaza lip. A kerb
	-- that continues past a fork reads as a dark stripe cutting the path.
	local startTrim = trimStart or 0
	local endTrim = trimEnd or 0
	local kerbLength = math.max(1, length + 0.8 - startTrim - endTrim)
	local kerbLocalZ = (endTrim - startTrim) * 0.5
	for _, side in { -1, 1 } do
		local kerb = cframe * CFrame.new(side * width * 0.5, 0, kerbLocalZ)
		local kerbRotation = kerb - kerb.Position
		local kerbCFrame = CFrame.new(kerb.Position.X, groundY + 0.17, kerb.Position.Z) * kerbRotation
		makePart(
			parent,
			"TrailKerb",
			Vector3.new(0.5, 0.34, kerbLength),
			kerbCFrame,
			STONE,
			Enum.Material.Slate,
			nil,
			true,
			false
		)
	end
end

local function buildTrailLanding(parent: Instance, endPosition: Vector3, groundY: number)
	-- A rounded disc softens the transition from the rectangular lane to grass.
	-- Sit it a hair below the lane so the coplanar tops do not z-fight.
	makePart(
		parent,
		"TrailLanding",
		Vector3.new(TRAIL_HEIGHT, 11, 11),
		CFrame.new(endPosition.X, groundY + TRAIL_HEIGHT * 0.5 - 0.02, endPosition.Z) * CFrame.Angles(0, 0, math.rad(90)),
		PATH,
		Enum.Material.Sand,
		Enum.PartType.Cylinder,
		true,
		false
	)
end

-- A slightly raised pad hides the two kerb runs where the east lane and the
-- market lane meet. Without it a slate kerb cuts a dark line across the sand.
local function buildForkPad(parent: Instance, position: Vector3, groundY: number)
	makePart(
		parent,
		"TrailForkPad",
		Vector3.new(0.4, 14, 14),
		CFrame.new(position.X, groundY + 0.2, position.Z) * CFrame.Angles(0, 0, math.rad(90)),
		PATH,
		Enum.Material.Sand,
		Enum.PartType.Cylinder,
		true,
		false
	)
end

local function buildTrails(folder: Folder, groundY: number)
	-- Market square: a wide raised sand plaza with a slate rim. The extra width
	-- gives the three stalls breathing room and leaves the centre open for a
	-- proper paved gathering space.
	makePart(
		folder,
		"MarketPlaza",
		Vector3.new(WorldLayout.MarketWidth, MARKET_PLAZA_HEIGHT, WorldLayout.MarketDepth),
		CFrame.new(MARKET_CENTER.X, groundY + MARKET_PLAZA_HEIGHT * 0.5, MARKET_CENTER.Z),
		PATH,
		Enum.Material.Sand,
		nil,
		true,
		true
	)
	-- North and side kerbs only; the south edge stays open for the avenue.
	makePart(
		folder,
		"MarketKerb",
		Vector3.new(WorldLayout.MarketWidth + 0.6, 0.6, 0.7),
		CFrame.new(MARKET_CENTER + Vector3.new(0, groundY + 0.3, WorldLayout.MarketDepth * 0.5)),
		STONE,
		Enum.Material.Slate,
		nil,
		true,
		false
	)
	for _, x in { -WorldLayout.MarketWidth * 0.5, WorldLayout.MarketWidth * 0.5 } do
		makePart(
			folder,
			"MarketKerb",
			Vector3.new(0.7, 0.6, WorldLayout.MarketDepth),
			CFrame.new(MARKET_CENTER + Vector3.new(x, groundY + 0.3, 0)),
			STONE,
			Enum.Material.Slate,
			nil,
			true,
			false
		)
	end

	-- Add a stone apron at the south entrance so the avenue flows into the
	-- plaza without a lip, and a lattice of paving strips inside the square.
	makePart(
		folder,
		"MarketApron",
		Vector3.new(18, MARKET_PLAZA_HEIGHT, 14),
		CFrame.new(MARKET_CENTER.X, groundY + MARKET_PLAZA_HEIGHT * 0.5, MARKET_CENTER.Z - WorldLayout.MarketDepth * 0.5 - 7),
		PATH,
		Enum.Material.Sand,
		nil,
		true,
		false
	)
	for _, offset in { Vector3.new(0, 0, -8), Vector3.new(0, 0, 8) } do
		makePart(
			folder,
			"MarketPaving",
			Vector3.new(WorldLayout.MarketWidth - 6, 0.06, 4),
			CFrame.new(MARKET_CENTER + Vector3.new(0, groundY + MARKET_PLAZA_HEIGHT + 0.03, offset.Z)),
			Color3.fromRGB(214, 196, 160),
			Enum.Material.Cobblestone,
			nil,
			false,
			false
		)
	end

	-- Farm -> shelter (straight east lane).
	buildTrailSegment(folder, Vector3.new(FARM_EDGE_X, 0, 0), Vector3.new(SHELTER_TRAIL_END_X, 0, 0), TRAIL_WIDTH, groundY, 0.6)
	-- Farm -> market is a straight, tree-lined avenue north from the farm gate.
	buildTrailSegment(
		folder,
		Vector3.new(0, 0, 24),
		Vector3.new(0, 0, MARKET_CENTER.Z - WorldLayout.MarketDepth * 0.5 - 10),
		TRAIL_WIDTH,
		groundY,
		0.6
	)

	-- Round caps at the junctions. Angled rectangular segments leave a wedge of
	-- grass on the outside of a turn; these discs fill it.
	-- The last leg crosses the flat shelter district to the first lane.
	buildTrailSegment(
		folder,
		Vector3.new(SHELTER_TRAIL_END_X, 0, 0),
		Vector3.new(WorldLayout.ShelterBaseX, 0, 0),
		TRAIL_WIDTH,
		groundY
	)

	buildTrailLanding(folder, Vector3.new(SHELTER_TRAIL_END_X, 0, 0), groundY)
	buildForkPad(folder, Vector3.new(0, 0, 24), groundY)
	buildForkPad(folder, Vector3.new(FARM_EDGE_X, 0, 0), groundY)
end

-- Hanging lamps --------------------------------------------------------

local function buildHangingLamp(
	parent: Instance,
	position: Vector3,
	facing: Vector3,
	groundY: number
)
	local flatFacing = Vector3.new(facing.X, 0, facing.Z)
	if flatFacing.Magnitude < 0.01 then
		flatFacing = Vector3.new(0, 0, 1)
	end
	local base = CFrame.lookAt(
		Vector3.new(position.X, groundY + position.Y, position.Z),
		Vector3.new(position.X + flatFacing.X, groundY + position.Y, position.Z + flatFacing.Z)
	)

	local model = Instance.new("Model")
	model.Name = "HangingLamp"
	model:SetAttribute("NightLamp", true)

	makePart(model, "LampBase", Vector3.new(1.8, 0.3, 1.8), base * CFrame.new(0, 0.15, 0), STONE, Enum.Material.Slate, nil, true)
	makePart(model, "LampPost", Vector3.new(0.38, 7.6, 0.38), base * CFrame.new(0, 3.9, 0), WOOD, Enum.Material.WoodPlanks, nil, true)
	makePart(model, "LampArm", Vector3.new(0.22, 0.22, 2.6), base * CFrame.new(0, 7.45, -1.2), BARK_DARK, Enum.Material.Wood)
	makePart(
		model,
		"LampBrace",
		Vector3.new(0.16, 0.16, 2.1),
		base * CFrame.new(0, 6.95, -1.0) * CFrame.Angles(math.rad(-38), 0, 0),
		BARK_DARK,
		Enum.Material.Wood
	)
	makePart(model, "LampChain", Vector3.new(0.07, 1.1, 0.07), base * CFrame.new(0, 6.8, -2.1), Color3.fromRGB(96, 86, 70), Enum.Material.Metal)
	makePart(model, "LampRoof", Vector3.new(1.6, 0.22, 1.6), base * CFrame.new(0, 6.15, -2.1), Color3.fromRGB(72, 68, 60), Enum.Material.Metal)
	makePart(model, "LampBottom", Vector3.new(1.25, 0.16, 1.25), base * CFrame.new(0, 5.05, -2.1), Color3.fromRGB(72, 68, 60), Enum.Material.Metal)

	local glass = makePart(
		model,
		"LampGlass",
		Vector3.new(1.0, 1.0, 1.0),
		base * CFrame.new(0, 5.6, -2.1),
		EnvironmentConfig.LampOffColor,
		Enum.Material.SmoothPlastic
	)
	glass.Transparency = 0.12
	glass.CastShadow = false

	for _, offset in { Vector3.new(-0.55, 0, -2.1), Vector3.new(0.55, 0, -2.1), Vector3.new(0, 0, -2.65), Vector3.new(0, 0, -1.55) } do
		makePart(
			model,
			"LampCage",
			Vector3.new(0.07, 1.0, 0.07),
			base * CFrame.new(offset.X, 5.6, offset.Z),
			Color3.fromRGB(72, 68, 60),
			Enum.Material.Metal
		)
	end

	local light = Instance.new("PointLight")
	light.Name = "LampGlow"
	light.Enabled = false
	light.Color = EnvironmentConfig.LampLightColor
	light.Brightness = EnvironmentConfig.LampBrightness
	light.Range = EnvironmentConfig.LampRange
	light.Shadows = false
	light:SetAttribute("BaseBrightness", EnvironmentConfig.LampBrightness)
	light:SetAttribute("BaseRange", EnvironmentConfig.LampRange)
	light.Parent = glass

	table.insert(nightCores, glass)
	table.insert(nightLights, light)

	model.PrimaryPart = glass
	model.Parent = parent
end

-- Places single lamps along one side of a trail, alternating sides.
local function buildLampRow(
	parent: Instance,
	from: Vector3,
	to: Vector3,
	tValues: { number },
	offset: number,
	groundY: number
)
	local delta = to - from
	local direction = delta.Unit
	local perpendicular = Vector3.new(-direction.Z, 0, direction.X)
	for index, t in tValues do
		local side = if index % 2 == 0 then -1 else 1
		local post = from + delta * t + perpendicular * (offset * side)
		local facing = perpendicular * (-side)
		buildHangingLamp(parent, post, facing, groundY)
	end
end

local function applyLampLight(light: PointLight, isOn: boolean, scale: number)
	local baseBrightness = light:GetAttribute("BaseBrightness")
	local baseRange = light:GetAttribute("BaseRange")
	local brightness = if typeof(baseBrightness) == "number" then baseBrightness else light.Brightness
	local range = if typeof(baseRange) == "number" then baseRange else light.Range
	light.Enabled = isOn
	light.Brightness = brightness * (if isOn then scale else 1)
	light.Range = range * (if isOn then 0.7 + scale * 0.3 else 1)
end

local function setNightLights(isOn: boolean)
	for index, light in nightLights do
		if light.Parent then
			applyLampLight(light, isOn, lampScale)
		end
		local core = nightCores[index]
		if core and core.Parent then
			core.Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
			core.Color = if isOn then EnvironmentConfig.LampLightColor else EnvironmentConfig.LampOffColor
		end
	end
end

-- Other services (exploration lamps, for example) can register a glass core and
-- PointLight after init; they will then follow the shared night/rain transition.
function EnvironmentService.registerLamp(core: BasePart, light: PointLight)
	table.insert(nightCores, core)
	table.insert(nightLights, light)
	if light:GetAttribute("BaseBrightness") == nil then
		light:SetAttribute("BaseBrightness", light.Brightness)
	end
	if light:GetAttribute("BaseRange") == nil then
		light:SetAttribute("BaseRange", light.Range)
	end
	applyLampLight(light, lampsActive, lampScale)
	core.Material = if lampsActive then Enum.Material.Neon else Enum.Material.SmoothPlastic
	core.Color = if lampsActive then EnvironmentConfig.LampLightColor else EnvironmentConfig.LampOffColor
end

-- Alias matching the ocean docs' wording; new ocean/boat lamps use this name.
function EnvironmentService.registerNightLamp(core: BasePart, light: PointLight)
	EnvironmentService.registerLamp(core, light)
end

-- Dynamic lamps (boat lanterns) are unregistered when their model is removed
-- so the night-cycle loop never touches destroyed instances.
function EnvironmentService.unregisterLamp(core: BasePart)
	for index = #nightCores, 1, -1 do
		if nightCores[index] == core then
			table.remove(nightCores, index)
			if nightLights[index] then
				table.remove(nightLights, index)
			end
		end
	end
end

-- Scenery --------------------------------------------------------------

local function _buildPine(parent: Instance, position: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Pine"
	local height = rng:NextNumber(10, 16)
	local baseRadius = rng:NextNumber(3.6, 5.2)

	makePart(
		model,
		"Trunk",
		Vector3.new(height * 0.8, 1.5, 1.5),
		CFrame.new(position + Vector3.new(0, height * 0.4, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		BARK,
		Enum.Material.Wood,
		Enum.PartType.Cylinder,
		true
	)

	for tier = 1, 4 do
		local tierHeight = height * (0.2 + tier * 0.17)
		local radius = baseRadius * (1.18 - tier * 0.2)
		local color = if tier % 2 == 0 then PINE_MID else PINE_DARK
		makePart(
			model,
			"PineTier",
			Vector3.new(2.6, radius * 2, radius * 2),
			CFrame.new(position + Vector3.new(0, tierHeight, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			color,
			Enum.Material.Grass,
			Enum.PartType.Cylinder
		)
	end

	makePart(
		model,
		"PineTip",
		Vector3.new(1.9, 1.3, 1.3),
		CFrame.new(position + Vector3.new(0, height * 0.93, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		PINE_LIGHT,
		Enum.Material.Grass,
		Enum.PartType.Cylinder
	)

	model.Parent = parent
end

local function _buildBroadleaf(parent: Instance, position: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Broadleaf"
	local height = rng:NextNumber(8, 13)

	makePart(
		model,
		"Trunk",
		Vector3.new(height, 1.2, 1.2),
		CFrame.new(position + Vector3.new(0, height * 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		BARK,
		Enum.Material.Wood,
		Enum.PartType.Cylinder,
		true
	)

	for index = 1, 5 do
		local angle = (index / 5) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local radius = rng:NextNumber(1.1, 2.3)
		local size = rng:NextNumber(4.2, 6.4)
		addSphere(
			model,
			"Canopy",
			Vector3.new(size, size * 0.82, size),
			CFrame.new(
				position
					+ Vector3.new(
						math.cos(angle) * radius,
						height * 0.82 + rng:NextNumber(-0.8, 1.4),
						math.sin(angle) * radius
					)
			),
			if index % 2 == 0 then LEAF_GREEN else LEAF_LIGHT,
			Enum.Material.Grass
		)
	end

	model.Parent = parent
end

local function _buildBush(parent: Instance, position: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Bush"
	for index = 1, 3 do
		local size = rng:NextNumber(2.0, 3.4)
		addSphere(
			model,
			"BushLeaf",
			Vector3.new(size, size * 0.8, size),
			CFrame.new(position + Vector3.new(rng:NextNumber(-0.9, 0.9), size * 0.32, rng:NextNumber(-0.9, 0.9))),
			LEAF_GREEN:Lerp(LEAF_LIGHT, rng:NextNumber(0, 0.6)),
			Enum.Material.Grass,
			false
		)
	end
	model.Parent = parent
end

local function buildFlowerCluster(parent: Instance, position: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Flowers"
	local count = rng:NextInteger(3, 6)
	for index = 1, count do
		local angle = (index / count) * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
		local radius = rng:NextNumber(0, 1.5)
		local stemHeight = rng:NextNumber(1.2, 2.3)
		local bloomSize = rng:NextNumber(0.55, 0.95)
		local flowerPos = position + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		local color = FLOWER_COLORS[rng:NextInteger(1, #FLOWER_COLORS)]

		makePart(
			model,
			"FlowerStem",
			Vector3.new(stemHeight, 0.13, 0.13),
			CFrame.new(flowerPos + Vector3.new(0, stemHeight * 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(94, 138, 82),
			Enum.Material.Grass,
			Enum.PartType.Cylinder
		)
		makePart(
			model,
			"FlowerBloom",
			Vector3.new(bloomSize, bloomSize, bloomSize),
			CFrame.new(flowerPos + Vector3.new(0, stemHeight + bloomSize * 0.25, 0)),
			color,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
		makePart(
			model,
			"FlowerHeart",
			Vector3.new(bloomSize * 0.42, bloomSize * 0.42, bloomSize * 0.42),
			CFrame.new(flowerPos + Vector3.new(0, stemHeight + bloomSize * 0.28, 0)),
			Color3.fromRGB(246, 206, 108),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
	end
	model.Parent = parent
end

local function scatterScenery(folder: Folder, groundY: number, surfaceAt: (x: number, z: number) -> number)
	local rng = Random.new(20261130)
	local treePositions: { Vector3 } = {}

	local attempt = 0
	local treesPlaced = 0
	local extent = WorldLayout.TerrainExtent - 20
	while treesPlaced < EnvironmentConfig.TreeCount and attempt < EnvironmentConfig.TreeCount * 50 do
		attempt += 1
		local x = rng:NextNumber(-extent, extent)
		local z = rng:NextNumber(-extent, extent)
		if not isBlocked(x, z) then
			local y = surfaceAt(x, z)
			-- Keep tall trees off the steep highland rocks; bushes and boulders
			-- carry those silhouettes instead.
			if y - groundY <= 22 then
				local position = Vector3.new(x, y, z)
				local tooClose = false
				for _, other in treePositions do
					local dx = other.X - x
					local dz = other.Z - z
					if dx * dx + dz * dz < 90 then
						tooClose = true
						break
					end
				end
				if not tooClose then
					table.insert(treePositions, position)
					treesPlaced += 1
					TreeModels.spawnMixed(folder, position, rng, "meadow")
				end
			end
		end
	end

	attempt = 0
	local bushesPlaced = 0
	while bushesPlaced < EnvironmentConfig.BushCount and attempt < EnvironmentConfig.BushCount * 50 do
		attempt += 1
		local x = rng:NextNumber(-extent, extent)
		local z = rng:NextNumber(-extent, extent)
		if not isBlocked(x, z) then
			local y = surfaceAt(x, z)
			if y - groundY <= 30 then
				bushesPlaced += 1
				TreeModels.spawn(folder, Vector3.new(x, y, z), rng, "bush")
			end
		end
	end

	attempt = 0
	local flowersPlaced = 0
	while flowersPlaced < EnvironmentConfig.FlowerCount and attempt < EnvironmentConfig.FlowerCount * 50 do
		attempt += 1
		local x = rng:NextNumber(-extent, extent)
		local z = rng:NextNumber(-extent, extent)
		if not isBlocked(x, z) then
			local y = surfaceAt(x, z)
			if y - groundY <= 18 then
				flowersPlaced += 1
				buildFlowerCluster(folder, Vector3.new(x, y, z), rng)
			end
		end
	end

	for _, position in CURATED_FLOWER_BEDS do
		buildFlowerCluster(folder, Vector3.new(position.X, groundY, position.Z), rng)
		buildFlowerCluster(folder, Vector3.new(position.X + 1.4, groundY, position.Z + 1.1), rng)
	end
end

-- Farmyard ---------------------------------------------------------------
-- The six starter beds read as a working farm, not loose planters on a lawn:
-- a gravel cross-path, a stone landing around spawn, a hand-painted sign, and
-- a few practical props that use the same timber/stone palette as the market.

local function buildFarmSign(parent: Instance, position: Vector3, groundY: number)
	local model = Instance.new("Model")
	model.Name = "FarmSign"

	-- Board held high so its bottom (centre 8.05 minus half of 2.4 = 6.85
	-- studs up) clears even a tall avatar's head and accessories, and faces
	-- west toward spawn/farmyard (the lookAt target), where players arrive.
	local board = makePart(
		model,
		"FarmSignBoard",
		Vector3.new(6.4, 2.4, 0.35),
		CFrame.lookAt(
			Vector3.new(position.X, groundY + 8.05, position.Z),
			Vector3.new(0, groundY + 8.05, position.Z)
		),
		WOOD,
		Enum.Material.WoodPlanks,
		nil,
		true,
		true
	)

	-- Cream panel on the board's Front (-Z, toward the farmyard approach)
	-- plus a matching back panel so the sign also reads on the way back.
	local function addFarmSignFace(offsetZ: number, face: Enum.NormalId, panelName: string, guiName: string)
		local panel = makePart(
			model,
			panelName,
			Vector3.new(5.9, 2.0, 0.08),
			board.CFrame * CFrame.new(0, 0, offsetZ),
			CREAM,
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
		surface.CanvasSize = Vector2.new(880, 300)
		surface.Parent = panel

		local trim = Instance.new("Frame")
		trim.Size = UDim2.new(1, 0, 0, 10)
		trim.BackgroundColor3 = SAGE
		trim.BorderSizePixel = 0
		trim.Parent = surface

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, -44, 0, 150)
		title.Position = UDim2.fromOffset(22, 30)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.Text = "SALT PINE FARM"
		title.TextColor3 = CHARCOAL
		title.TextSize = 66
		title.TextXAlignment = Enum.TextXAlignment.Center
		title.TextYAlignment = Enum.TextYAlignment.Center
		title.Parent = surface

		local subtitle = Instance.new("TextLabel")
		subtitle.Size = UDim2.new(1, -44, 0, 64)
		subtitle.Position = UDim2.fromOffset(22, 188)
		subtitle.BackgroundTransparency = 1
		subtitle.Font = Enum.Font.GothamMedium
		subtitle.Text = "SIX STARTER BEDS"
		subtitle.TextColor3 = Color3.fromRGB(84, 96, 74)
		subtitle.TextSize = 42
		subtitle.TextXAlignment = Enum.TextXAlignment.Center
		subtitle.TextYAlignment = Enum.TextYAlignment.Center
		subtitle.Parent = surface
	end
	addFarmSignFace(-0.22, Enum.NormalId.Front, "FarmSignPanel", "FarmSignText")
	addFarmSignFace(0.22, Enum.NormalId.Back, "FarmSignPanelBack", "FarmSignTextBack")

	for _, x in { -2.5, 2.5 } do
		makePart(
			model,
			"FarmSignPost",
			Vector3.new(0.4, 9.6, 0.4),
			board.CFrame * CFrame.new(x, -3.25, 0.28),
			BARK,
			Enum.Material.Wood,
			nil,
			true,
			true
		)
	end

	local bench = CFrame.lookAt(
		Vector3.new(position.X - 3.6, groundY, position.Z + 3.6),
		Vector3.new(0, groundY, position.Z + 3.6)
	)
	makePart(model, "SeedBench", Vector3.new(3.2, 0.25, 1.2), bench * CFrame.new(0, 1.15, 0), LIGHT_WOOD, Enum.Material.WoodPlanks, nil, true, true)
	for _, x in { -1.3, 1.3 } do
		makePart(model, "SeedBenchLeg", Vector3.new(0.25, 1.15, 0.9), bench * CFrame.new(x, 0.56, 0), WOOD, Enum.Material.Wood, nil, true, true)
	end
	for index = -1, 1 do
		local pot = makePart(
			model,
			"SeedPot",
			Vector3.new(0.7, 0.55, 0.7),
			bench * CFrame.new(index * 0.9, 1.55, 0),
			Color3.fromRGB(176, 118, 84),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		pot.CFrame = pot.CFrame * CFrame.Angles(0, 0, math.rad(90))
		makePart(
			model,
			"SeedSprout",
			Vector3.new(0.6, 0.35, 0.6),
			bench * CFrame.new(index * 0.9, 1.95, 0),
			LEAF_GREEN,
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
	end

	model.Parent = parent
end

local function buildScarecrow(parent: Instance, position: Vector3, groundY: number)
	local model = Instance.new("Model")
	model.Name = "Scarecrow"
	local base = CFrame.lookAt(Vector3.new(position.X, groundY, position.Z), Vector3.new(0, groundY, 0))

	makePart(model, "ScarecrowPost", Vector3.new(0.38, 5.6, 0.38), base * CFrame.new(0, 2.8, 0), BARK, Enum.Material.Wood, nil, true, true)
	makePart(model, "ScarecrowArms", Vector3.new(4.2, 0.32, 0.32), base * CFrame.new(0, 4.1, 0), BARK_DARK, Enum.Material.Wood)
	makePart(model, "ScarecrowBody", Vector3.new(2.2, 2.6, 0.9), base * CFrame.new(0, 3.2, 0), Color3.fromRGB(190, 162, 114), Enum.Material.Fabric)
	makePart(model, "ScarecrowHead", Vector3.new(1.45, 1.45, 1.45), base * CFrame.new(0, 5.05, 0), Color3.fromRGB(208, 180, 132), Enum.Material.Fabric, Enum.PartType.Ball)
	for _, x in { -0.33, 0.33 } do
		makePart(model, "ScarecrowEye", Vector3.new(0.14, 0.18, 0.1), base * CFrame.new(x, 5.2, -0.7), CHARCOAL, Enum.Material.SmoothPlastic)
	end
	makePart(model, "ScarecrowHatBrim", Vector3.new(0.18, 2.9, 2.9), base * CFrame.new(0, 5.72, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(186, 148, 88), Enum.Material.Fabric)
	makePart(model, "ScarecrowHatTop", Vector3.new(0.75, 1.5, 1.5), base * CFrame.new(0, 6.1, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(174, 136, 80), Enum.Material.Fabric)
	for _, x in { -1.7, 1.7 } do
		makePart(model, "ScarecrowSleeve", Vector3.new(1.5, 0.55, 0.6), base * CFrame.new(x, 4.1, 0), Color3.fromRGB(178, 150, 104), Enum.Material.Fabric)
		makePart(model, "ScarecrowHand", Vector3.new(0.55, 0.55, 0.55), base * CFrame.new(x * 1.25, 4.1, 0), Color3.fromRGB(208, 180, 132), Enum.Material.Fabric, Enum.PartType.Ball)
	end

	model.Parent = parent
end

local function buildFarmCrate(parent: Instance, position: Vector3, groundY: number, size: number, yaw: number)
	local base = CFrame.new(position.X, groundY, position.Z) * CFrame.Angles(0, yaw, 0)
	makePart(parent, "FarmCrate", Vector3.new(size, size * 0.82, size), base * CFrame.new(0, size * 0.41, 0), LIGHT_WOOD, Enum.Material.WoodPlanks, nil, true, true)
	for index = -1, 1, 2 do
		makePart(parent, "FarmCrateBand", Vector3.new(size + 0.06, 0.12, size + 0.06), base * CFrame.new(0, size * 0.41 + index * size * 0.27, 0), WOOD, Enum.Material.Wood, nil, false, false)
	end
end

local function buildFarmBarrel(parent: Instance, position: Vector3, groundY: number)
	local barrel = makePart(
		parent,
		"WaterBarrel",
		Vector3.new(2.2, 1.5, 1.5),
		CFrame.new(position.X, groundY + 1.1, position.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(132, 96, 63),
		Enum.Material.WoodPlanks,
		Enum.PartType.Cylinder,
		true,
		true
	)
	for _, y in { -0.6, 0.6 } do
		makePart(
			parent,
			"BarrelBand",
			Vector3.new(0.16, 1.62, 1.62),
			barrel.CFrame * CFrame.new(y, 0, 0),
			Color3.fromRGB(92, 88, 80),
			Enum.Material.Metal,
			Enum.PartType.Cylinder,
			false,
			false
		)
	end
	makePart(parent, "BarrelWater", Vector3.new(0.08, 1.3, 1.3), barrel.CFrame * CFrame.new(1.08, 0, 0), Color3.fromRGB(92, 140, 146), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder, false, false)
end

local function buildCompostBin(parent: Instance, position: Vector3, groundY: number)
	local base = CFrame.new(position.X, groundY, position.Z)
	makePart(parent, "CompostBase", Vector3.new(4.6, 0.3, 3.8), base * CFrame.new(0, 0.15, 0), WOOD, Enum.Material.WoodPlanks, nil, true, true)
	makePart(parent, "CompostBack", Vector3.new(4.6, 1.5, 0.28), base * CFrame.new(0, 0.9, 1.8), BARK, Enum.Material.Wood)
	makePart(parent, "CompostLeft", Vector3.new(0.28, 1.5, 3.6), base * CFrame.new(-2.16, 0.9, 0), BARK, Enum.Material.Wood)
	makePart(parent, "CompostRight", Vector3.new(0.28, 1.5, 3.6), base * CFrame.new(2.16, 0.9, 0), BARK, Enum.Material.Wood)
	makePart(parent, "CompostHeap", Vector3.new(3.8, 0.7, 3.0), base * CFrame.new(0, 0.75, 0), Color3.fromRGB(78, 60, 44), Enum.Material.Ground)
	for index = 1, 3 do
		buildFlowerCluster(parent, Vector3.new(position.X - 1.2 + index * 0.9, groundY, position.Z + 1.4), Random.new(4100 + index))
	end
end

local function buildFarmyard(parent: Instance, groundY: number)
	local pathColor = Color3.fromRGB(204, 181, 140)
	local landingColor = Color3.fromRGB(168, 160, 142)

	makePart(parent, "FarmPath", Vector3.new(4, 0.08, 42), CFrame.new(0, groundY + 0.05, 0), pathColor, Enum.Material.Sand, nil, false, false)
	for _, z in { -6, 6 } do
		for _, x in { -11.6, 11.6 } do
			makePart(parent, "FarmPath", Vector3.new(18.8, 0.08, 3), CFrame.new(x, groundY + 0.05, z), pathColor, Enum.Material.Sand, nil, false, false)
		end
	end
	makePart(parent, "FarmLanding", Vector3.new(13, 0.1, 13), CFrame.new(0, groundY + 0.04, 0), landingColor, Enum.Material.Cobblestone, nil, false, false)
	for _, offset in { Vector3.new(-15, 0, -15), Vector3.new(15, 0, -15), Vector3.new(-15, 0, 15), Vector3.new(15, 0, 15) } do
		makePart(parent, "FarmPathEdge", Vector3.new(3, 0.1, 3), CFrame.new(offset.X, groundY + 0.05, offset.Z), landingColor, Enum.Material.Cobblestone, nil, false, false)
	end

	buildFarmSign(parent, Vector3.new(21.4, 0, 7.4), groundY)
	buildScarecrow(parent, Vector3.new(-19.2, 0, 17.2), groundY)
	buildFarmCrate(parent, Vector3.new(19.6, 0, -15.8), groundY, 2.2, 0.35)
	buildFarmCrate(parent, Vector3.new(20.2, 0, -13.5), groundY, 1.5, -0.2)
	buildFarmBarrel(parent, Vector3.new(-19.4, 0, -16.2), groundY)
	buildCompostBin(parent, Vector3.new(18.8, 0, 16.6), groundY)

	local flowerRng = Random.new(20261215)
	for _, position in {
		Vector3.new(-20.2, 0, -19),
		Vector3.new(20.2, 0, -19),
		Vector3.new(-20.2, 0, 19.6),
		Vector3.new(20.2, 0, 19.6),
	} do
		buildFlowerCluster(parent, Vector3.new(position.X, groundY, position.Z), flowerRng)
	end
end

-- Settlement polish ---------------------------------------------------
-- The flat gameplay areas carry the same timber, stone, and planting language
-- as the procedural meadow, so the valley reads as one designed place.

local function buildGateSign(
	parent: Instance,
	position: Vector3,
	yaw: number,
	width: number,
	height: number,
	title: string,
	subtitle: string,
	groundY: number
)
	local base = CFrame.new(position.X, groundY, position.Z) * CFrame.Angles(0, yaw, 0)
	for _, x in { -width * 0.5, width * 0.5 } do
		makePart(
			parent,
			"GatePost",
			Vector3.new(0.7, height, 0.7),
			base * CFrame.new(x, height * 0.5, 0),
			BARK,
			Enum.Material.Wood,
			nil,
			true,
			true
		)
		makePart(
			parent,
			"GatePostCap",
			Vector3.new(1.1, 0.28, 1.1),
			base * CFrame.new(x, height + 0.1, 0),
			BARK_DARK,
			Enum.Material.Wood
		)
	end

	makePart(
		parent,
		"GateBeam",
		Vector3.new(width + 1.2, 0.55, 0.7),
		base * CFrame.new(0, height - 0.4, 0),
		BARK,
		Enum.Material.WoodPlanks,
		nil,
		true,
		true
	)
	-- Board hangs high under the beam: with the taller posts passed in, its
	-- bottom (centre height-2.2 minus half of 2.7) sits around 7 studs over
	-- the path, well clear of a player's head. Panels sit on both faces of
	-- the board (Front on local -Z toward the entrance approach at this
	-- yaw, Back mirrored by SurfaceGui itself) so the gate also reads from
	-- inside/leaving, since players pass through both ways.
	local boardHeight = 2.7
	local boardCenterY = height - 2.2
	makePart(
		parent,
		"GateBoard",
		Vector3.new(width - 1.4, boardHeight, 0.35),
		base * CFrame.new(0, boardCenterY, 0),
		WOOD,
		Enum.Material.WoodPlanks,
		nil,
		true,
		true
	)

	local panelWidth = width - 2.0
	local panelHeight = 2.3
	-- Canvas aspect follows the panel aspect so lettering is not stretched
	-- sideways on these wide boards; label sizes stay in canvas pixels.
	local canvasWidth = math.max(900, math.floor(panelWidth / panelHeight * 230 + 0.5))
	local function addGateFace(offsetZ: number, face: Enum.NormalId, panelName: string, guiName: string)
		local panel = makePart(
			parent,
			panelName,
			Vector3.new(panelWidth, panelHeight, 0.08),
			base * CFrame.new(0, boardCenterY, offsetZ),
			CREAM,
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
		surface.CanvasSize = Vector2.new(canvasWidth, 230)
		surface.Parent = panel

		local trim = Instance.new("Frame")
		trim.Size = UDim2.new(1, 0, 0, 10)
		trim.BackgroundColor3 = SAGE
		trim.BorderSizePixel = 0
		trim.Parent = surface

		local titleLabel = Instance.new("TextLabel")
		titleLabel.Size = UDim2.new(1, -44, 0, 120)
		titleLabel.Position = UDim2.fromOffset(22, 22)
		titleLabel.BackgroundTransparency = 1
		titleLabel.Font = Enum.Font.GothamBold
		titleLabel.Text = title
		titleLabel.TextColor3 = CHARCOAL
		titleLabel.TextSize = 72
		titleLabel.TextXAlignment = Enum.TextXAlignment.Center
		titleLabel.TextYAlignment = Enum.TextYAlignment.Center
		titleLabel.Parent = surface

		local subtitleLabel = Instance.new("TextLabel")
		subtitleLabel.Size = UDim2.new(1, -44, 0, 54)
		subtitleLabel.Position = UDim2.fromOffset(22, 152)
		subtitleLabel.BackgroundTransparency = 1
		subtitleLabel.Font = Enum.Font.GothamMedium
		subtitleLabel.Text = subtitle
		subtitleLabel.TextColor3 = Color3.fromRGB(84, 96, 74)
		subtitleLabel.TextSize = 34
		subtitleLabel.TextXAlignment = Enum.TextXAlignment.Center
		subtitleLabel.TextYAlignment = Enum.TextYAlignment.Center
		subtitleLabel.Parent = surface
	end
	addGateFace(-0.22, Enum.NormalId.Front, "GatePanel", "GateText")
	addGateFace(0.22, Enum.NormalId.Back, "GatePanelBack", "GateTextBack")
end

local function buildFarmFence(parent: Instance, groundY: number, rng: Random)
	local half = 52
	local step = 7
	local placedPosts: { [string]: boolean } = {}
	local function addPost(point: Vector3)
		local key = `{math.round(point.X)},{math.round(point.Z)}`
		if placedPosts[key] then
			return
		end
		placedPosts[key] = true
		makePart(
			parent,
			"FarmFencePost",
			Vector3.new(0.3, 2.2, 0.3),
			CFrame.new(point.X, groundY + 1.1, point.Z),
			BARK,
			Enum.Material.Wood,
			nil,
			true,
			false
		)
	end
	local function rail(from: Vector3, to: Vector3)
		local delta = to - from
		local length = delta.Magnitude
		if length < 0.5 then
			return
		end
		local mid = from + delta * 0.5
		local cframe = CFrame.lookAt(
			Vector3.new(mid.X, groundY + 1.2, mid.Z),
			Vector3.new(to.X, groundY + 1.2, to.Z)
		)
		for _, y in { 0, 0.85 } do
			makePart(
				parent,
				"FarmFenceRail",
				Vector3.new(0.18, 0.16, length),
				cframe * CFrame.new(0, y, 0),
				LIGHT_WOOD,
				Enum.Material.WoodPlanks,
				nil,
				true,
				false
			)
		end
		local posts = math.max(2, math.floor(length / step) + 1)
		for index = 0, posts do
			addPost(from:Lerp(to, index / posts))
		end
	end

	-- North and south run wide enough for the avenue gate at x = 0.
	rail(Vector3.new(-half, 0, -half), Vector3.new(-5, 0, -half))
	rail(Vector3.new(5, 0, -half), Vector3.new(half, 0, -half))
	rail(Vector3.new(-half, 0, half), Vector3.new(-5, 0, half))
	rail(Vector3.new(5, 0, half), Vector3.new(half, 0, half))
	-- East and west sides. West gets a gate where the mountain trail crosses at
	-- z ~ 16, east keeps its shelter lane gate around z = 0.
	rail(Vector3.new(-half, 0, -half), Vector3.new(-half, 0, 11))
	rail(Vector3.new(-half, 0, 22), Vector3.new(-half, 0, half))
	rail(Vector3.new(half, 0, -half), Vector3.new(half, 0, -5))
	rail(Vector3.new(half, 0, 5), Vector3.new(half, 0, half))

	for _, corner in {
		Vector3.new(-half, 0, -half),
		Vector3.new(half, 0, -half),
		Vector3.new(-half, 0, half),
		Vector3.new(half, 0, half),
	} do
		buildFlowerCluster(parent, Vector3.new(corner.X, groundY, corner.Z), rng)
	end
end

local function buildBench(parent: Instance, position: Vector3, yaw: number)
	local base = CFrame.new(position.X, position.Y, position.Z) * CFrame.Angles(0, yaw, 0)
	makePart(parent, "BenchSeat", Vector3.new(5.2, 0.25, 1.3), base * CFrame.new(0, 1.0, 0), LIGHT_WOOD, Enum.Material.WoodPlanks, nil, true, true)
	makePart(parent, "BenchBack", Vector3.new(5.2, 1.3, 0.22), base * CFrame.new(0, 1.75, 0.55), WOOD, Enum.Material.WoodPlanks, nil, true, false)
	for _, x in { -2.1, 2.1 } do
		makePart(parent, "BenchLeg", Vector3.new(0.28, 1.0, 1.1), base * CFrame.new(x, 0.5, 0), BARK, Enum.Material.Wood, nil, true, false)
	end
end

local function buildPlanter(parent: Instance, position: Vector3, rng: Random)
	local base = CFrame.new(position.X, position.Y, position.Z)
	makePart(parent, "PlanterBox", Vector3.new(5.2, 1.5, 5.2), base * CFrame.new(0, 0.75, 0), LIGHT_WOOD, Enum.Material.WoodPlanks, nil, true, true)
	makePart(parent, "PlanterRim", Vector3.new(5.6, 0.22, 5.6), base * CFrame.new(0, 1.55, 0), WOOD, Enum.Material.Wood, nil, true, false)
	makePart(parent, "PlanterSoil", Vector3.new(4.6, 0.1, 4.6), base * CFrame.new(0, 1.52, 0), Color3.fromRGB(86, 66, 48), Enum.Material.Ground, nil, false, false)
	for index = 1, 3 do
		buildFlowerCluster(parent, Vector3.new(position.X + (index - 2) * 1.2, position.Y + 1.5, position.Z + (index % 2) * 1.1), rng)
	end
end

local function buildMarketSquare(parent: Instance, groundY: number, rng: Random)
	local center = MARKET_CENTER
	for _, x in { -42, 42 } do
		for _, z in { -18, 18 } do
			buildPlanter(parent, Vector3.new(center.X + x, groundY + MARKET_PLAZA_HEIGHT, center.Z + z), rng)
		end
	end
	-- Benches frame the south approach instead of standing in front of a stall.
	buildBench(parent, Vector3.new(center.X - 30, groundY + MARKET_PLAZA_HEIGHT, center.Z + 17), 0)
	buildBench(parent, Vector3.new(center.X + 30, groundY + MARKET_PLAZA_HEIGHT, center.Z + 17), 0)
end

local function buildOrchard(
	parent: Instance,
	groundY: number,
	surfaceAt: (x: number, z: number) -> number,
	rng: Random
)
	-- A working orchard east of the farm fills the near meadow with blossom
	-- and shade, and gives the flat farm a natural visual edge.
	for row, z in { 44, 64, 84 } do
		for column, x in { 88, 110, 132, 154 } do
			local y = surfaceAt(x, z)
			local slot = (row + column) % 4
			local kind: TreeModels.TreeKind = if slot == 0
				then "cherry"
				elseif slot == 1 then "wide"
				elseif slot == 2 then "birch"
				else "cherry"
			TreeModels.spawn(parent, Vector3.new(x, y, z), rng, kind)
			if (row + column) % 2 == 0 then
				buildFlowerCluster(parent, Vector3.new(x + 6, y, z + 6), rng)
			end
		end
	end
	buildBench(parent, Vector3.new(100, surfaceAt(100, 104), 104), 0)
	buildBench(parent, Vector3.new(120, surfaceAt(120, 104), 104), 0)
end

local function buildAvenue(parent: Instance, groundY: number, rng: Random)
	-- Low hedges and flower pockets line the farm-to-market avenue without
	-- crowding the eight-stud walking lane.
	for z = 34, 138, 16 do
		for _, side in { -1, 1 } do
			TreeModels.spawn(parent, Vector3.new(side * 12, groundY, z), rng, "bush")
			if (z / 16) % 2 < 1 then
				buildFlowerCluster(parent, Vector3.new(side * 16.5, groundY, z + 5), rng)
			end
		end
	end
end

local function buildShelterEntry(parent: Instance, groundY: number, rng: Random)
	local x = WorldLayout.ShelterTrailEndX + 4
	buildGateSign(
		parent,
		Vector3.new(x, 0, 0),
		math.rad(90),
		20,
		10.5,
		"SHELTER LANE",
		"YOUR COZY YARD",
		groundY
	)
	for _, z in { -13, 13 } do
		buildPlanter(parent, Vector3.new(x + 2, groundY, z), rng)
	end
end

local function buildShelterLanes(parent: Instance, groundY: number)
	-- A quiet grid of sand walks joins all twelve flat lots, using the gaps
	-- between pads so nobody's yard is crossed.
	local layout = WorldLayout
	local left = layout.ShelterBaseX - 12
	local right = layout.ShelterBaseX
		+ (layout.ShelterColumns - 1) * layout.ShelterSpacing
		+ 12
	for row = 0, layout.ShelterRows - 1 do
		local z = layout.ShelterStartZ + (row + 0.5) * layout.ShelterSpacing
		if row < layout.ShelterRows - 1 then
			makePart(
				parent,
				"ShelterLane",
				Vector3.new(right - left, 0.1, 5),
				CFrame.new((left + right) * 0.5, groundY + 0.06, z),
				PATH,
				Enum.Material.Sand,
				nil,
				false,
				false
			)
		end
	end
	local top = layout.ShelterStartZ - layout.ShelterSpacing * 0.5
	local bottom = layout.ShelterStartZ + (layout.ShelterRows - 1) * layout.ShelterSpacing
	for column = 0, layout.ShelterColumns - 2 do
		local x = layout.ShelterBaseX + (column + 0.5) * layout.ShelterSpacing
		makePart(
			parent,
			"ShelterLane",
			Vector3.new(5, 0.1, bottom - top),
			CFrame.new(x, groundY + 0.06, (top + bottom) * 0.5),
			PATH,
			Enum.Material.Sand,
			nil,
			false,
			false
		)
	end
end

local function buildShelterGroves(parent: Instance, groundY: number, rng: Random)
	-- The neighbourhood stays flat and open, but it is not bare lawn. Mixed
	-- groves sit at lot corners and along the outer edge, clear of yards.
	local layout = WorldLayout
	local placed: { [string]: boolean } = {}
	local cornerOffsets = { -70, 70 }
	local outerX = {
		layout.ShelterBaseX - layout.ShelterSpacing * 0.5,
		layout.ShelterBaseX
			+ (layout.ShelterColumns - 1) * layout.ShelterSpacing
			+ layout.ShelterSpacing * 0.5,
	}
	for row = 0, layout.ShelterRows - 1 do
		local rowZ = layout.ShelterStartZ + row * layout.ShelterSpacing
		for column = 0, layout.ShelterColumns - 1 do
			local columnX = layout.ShelterBaseX + column * layout.ShelterSpacing
			for _, dx in cornerOffsets do
				for _, dz in cornerOffsets do
					local x = columnX + dx
					local z = rowZ + dz
					local key = `{math.round(x / 6)},{math.round(z / 6)}`
					if not placed[key] and not (x < 212 and math.abs(z) < 22) then
						placed[key] = true
						TreeModels.spawnMixed(parent, Vector3.new(x, groundY, z), rng, "meadow")
						if rng:NextNumber() < 0.45 then
							buildFlowerCluster(parent, Vector3.new(x + 4, groundY, z - 4), rng)
						end
					end
				end
			end
		end
	end

	for _, x in outerX do
		for z = layout.ShelterStartZ - 60, layout.ShelterStartZ + (layout.ShelterRows - 1) * layout.ShelterSpacing + 60, 26 do
			local key = `{math.round(x / 6)},{math.round(z / 6)}`
			if not placed[key] then
				placed[key] = true
				TreeModels.spawn(parent, Vector3.new(x, groundY, z), rng, "pine")
			end
		end
	end
end

local function buildShelterGardens(parent: Instance, groundY: number, rng: Random)
	-- Flower pockets fill the gaps between the build pads so the district
	-- reads as a garden neighbourhood rather than a grid of empty lawns.
	local layout = WorldLayout
	for _, x in {
		layout.ShelterBaseX + layout.ShelterSpacing * 0.5,
		layout.ShelterBaseX + layout.ShelterSpacing * 1.5,
	} do
		for row = 0, layout.ShelterRows - 1 do
			local z = layout.ShelterStartZ + row * layout.ShelterSpacing
			buildFlowerCluster(parent, Vector3.new(x, groundY, z - 24), rng)
			buildFlowerCluster(parent, Vector3.new(x, groundY, z + 24), rng)
		end
	end
	for row = 0, layout.ShelterRows - 2 do
		local z = layout.ShelterStartZ + (row + 0.5) * layout.ShelterSpacing
		for column = 0, layout.ShelterColumns - 1 do
			local x = layout.ShelterBaseX + column * layout.ShelterSpacing
			buildFlowerCluster(parent, Vector3.new(x - 24, groundY, z), rng)
			buildFlowerCluster(parent, Vector3.new(x + 24, groundY, z), rng)
		end
	end
end

function EnvironmentService.setLampsActive(isOn: boolean, intensity: number?)
	local scale = math.clamp(intensity or 1, 0, 1)
	if lampsActive == isOn and lampScale == scale then
		return
	end
	lampsActive = isOn
	lampScale = scale
	setNightLights(isOn)
end

function EnvironmentService.lampsAreActive(): boolean
	return lampsActive
end

function EnvironmentService.init()
	if initialised then
		return
	end
	initialised = true

	local scenery = ensureFolder(SCENERY_FOLDER)
	clearFolder(scenery)
	local trailFolder = ensureFolder(TRAIL_FOLDER)
	clearFolder(trailFolder)
	nightCores = {}
	nightLights = {}

	-- The baseplate top is not guaranteed to be Y=0 (Studio can report Y=1),
	-- so measure the actual surface and build every cosmetic relative to it.
	local groundY = groundYAt(50, 0)
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		print(
			`[SaltpineCove][Env] groundY={groundY} baseplatePos={baseplate.Position} baseplateSize={baseplate.Size}`
		)
	end

	buildTrails(trailFolder, groundY)
	buildFarmyard(scenery, groundY)
	local decorRng = Random.new(20261224)
	buildFarmFence(scenery, groundY, decorRng)
	buildMarketSquare(scenery, groundY, decorRng)
	buildGateSign(
		scenery,
		Vector3.new(MARKET_CENTER.X, 0, MARKET_CENTER.Z - WorldLayout.MarketDepth * 0.5 - 10),
		0,
		26,
		11,
		"SALT PINE MARKET",
		"SEED SHOP / SELLING STAND / CARPENTRY",
		groundY
	)
	buildAvenue(scenery, groundY, decorRng)
	buildShelterEntry(scenery, groundY, decorRng)
	buildShelterLanes(scenery, groundY)
	buildShelterGroves(scenery, groundY, decorRng)
	buildShelterGardens(scenery, groundY, decorRng)
	local plaza = trailFolder:FindFirstChild("MarketPlaza")
	if plaza and plaza:IsA("BasePart") then
		print(
			`[SaltpineCove][Env] trailParts={#trailFolder:GetChildren()} plazaTop={plaza.Position.Y + plaza.Size.Y * 0.5}`
		)
	else
		warn(`[SaltpineCove][Env] trail folder has {#trailFolder:GetChildren()} parts but no MarketPlaza.`)
	end

	-- Bright hanging lamps instead of dense torch posts. Rows alternate
	-- sides and hang their glass over the trail edge, so each lane reads
	-- as overlapping pools of light rather than one lamp per junction.
	buildHangingLamp(scenery, Vector3.new(FARM_EDGE_X, 0, -7), Vector3.new(0, 0, 1), groundY)

	-- Farm perimeter: two lamps flank the spawn landing and starter beds
	-- (beds sit at x = +/-12, so x = +/-20 is clear of their frames), and
	-- two light the south yard corners by the barrel and crates. The
	-- north gate is already covered by the first avenue lamp below.
	buildHangingLamp(scenery, Vector3.new(-20, 0, 0), Vector3.new(1, 0, 0), groundY)
	buildHangingLamp(scenery, Vector3.new(20, 0, 0), Vector3.new(-1, 0, 0), groundY)
	buildHangingLamp(scenery, Vector3.new(-32, 0, -32), Vector3.new(1, 0, 1), groundY)
	buildHangingLamp(scenery, Vector3.new(32, 0, -32), Vector3.new(-1, 0, 1), groundY)

	-- Farm -> shelter lane, about every 27 studs, alternating sides.
	buildLampRow(
		scenery,
		Vector3.new(FARM_EDGE_X, 0, 0),
		Vector3.new(SHELTER_TRAIL_END_X, 0, 0),
		{ 0.16, 0.33, 0.5, 0.67, 0.84, 0.97 },
		6,
		groundY
	)
	-- Final stretch of the east lane, stopping west of the first shelter
	-- pad (its west edge is x = 208 even for the largest tier).
	buildHangingLamp(scenery, Vector3.new(204, 0, -6), Vector3.new(0, 0, 1), groundY)

	-- Farm -> market avenue (z = 24 to 147), about every 23 studs at
	-- offset 7: clear of the road centre, the kerbs, and the hedges at
	-- x = +/-12. The first lamp also lights the farm's north gate.
	buildLampRow(
		scenery,
		Vector3.new(0, 0, 24),
		Vector3.new(0, 0, MARKET_CENTER.Z - WorldLayout.MarketDepth * 0.5 - 10),
		{ 0.13, 0.32, 0.51, 0.7, 0.89 },
		7,
		groundY
	)

	-- Shelter district lanes. Posts sit 4 studs east of the north-south
	-- lanes (x = 321 / 463), facing west onto them, 12 studs from each
	-- east-west lane crossing. That keeps them outside every pad (pads
	-- reach x = 292..350 between columns) and clear of the grove trees
	-- planted at lot corners, which sit near (320, -72) and similar
	-- crossings -- the nearest trunk is still about 12 studs away, and
	-- the lane flower pockets are 24+ studs clear.
	for _, lampZ in { -59, 59, 201 } do
		buildHangingLamp(scenery, Vector3.new(325, 0, lampZ), Vector3.new(-1, 0, 0), groundY)
		buildHangingLamp(scenery, Vector3.new(467, 0, lampZ), Vector3.new(-1, 0, 0), groundY)
	end
	-- Midpoints of the east-west lanes between the columns, just south
	-- of each lane and facing north onto it.
	buildHangingLamp(scenery, Vector3.new(392, 0, -75), Vector3.new(0, 0, 1), groundY)
	buildHangingLamp(scenery, Vector3.new(392, 0, 67), Vector3.new(0, 0, 1), groundY)
	buildHangingLamp(scenery, Vector3.new(392, 0, 209), Vector3.new(0, 0, 1), groundY)

	-- Market square: tall lamps aimed inward at the stalls.
	buildHangingLamp(scenery, Vector3.new(-34, 0.5, 160), Vector3.new(18, 0, 10), groundY)
	buildHangingLamp(scenery, Vector3.new(34, 0.5, 160), Vector3.new(-18, 0, 10), groundY)
	buildHangingLamp(scenery, Vector3.new(0, 0, 200), Vector3.new(0, 0, -18), groundY)
	-- South entrance, flanking the apron: clear of the gate posts at
	-- (+/-13, 147) and the corner planters at (+/-42, 162).
	buildHangingLamp(scenery, Vector3.new(-18, 0, 152), Vector3.new(1, 0, 1), groundY)
	buildHangingLamp(scenery, Vector3.new(18, 0, 152), Vector3.new(-1, 0, 1), groundY)

	local terrain = ensureFolder(TERRAIN_FOLDER)
	clearFolder(terrain)
	local _, surfaceAt = TerrainBuilder.build(terrain, groundY, EXCLUSIONS)

	buildOrchard(scenery, groundY, surfaceAt, decorRng)
	-- Orchard lamps use the measured terrain height like its trees and
	-- benches, not the flat mainland groundY. Spots sit between the tree
	-- rows (x = 88..154, z = 44..84) and between the benches at z = 104.
	buildHangingLamp(scenery, Vector3.new(80, 0, 36), Vector3.new(1, 0, 1), surfaceAt(80, 36))
	buildHangingLamp(scenery, Vector3.new(121, 0, 36), Vector3.new(0, 0, 1), surfaceAt(121, 36))
	buildHangingLamp(scenery, Vector3.new(110, 0, 100), Vector3.new(0, 0, 1), surfaceAt(110, 100))
	scatterScenery(scenery, groundY, surfaceAt)

	local solidScenery = 0
	for _, descendant in scenery:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.CanCollide then
			solidScenery += 1
		end
	end
	print(
		`[SaltpineCove][Env] sceneryModels={#scenery:GetChildren()} lamps={#nightLights} solidParts={solidScenery}`
	)

	setNightLights(false)
	print("[SaltpineCove][Env] ambient=day/night cycle with client jazz playlist")
end

return EnvironmentService
