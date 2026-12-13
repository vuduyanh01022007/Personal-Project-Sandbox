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
local TreeModels = require(Shared:WaitForChild("Models"):WaitForChild("TreeModels"))
local TerrainBuilder = require(script.Parent.TerrainBuilder)

local SCENERY_FOLDER = "SaltpineScenery"
local TRAIL_FOLDER = "SaltpineTrails"
local TERRAIN_FOLDER = "SaltpineTerrain"

-- Layout anchors. Keep these in sync with EconomyService/ShelterService.
local FARM_EDGE_X = 24
local SHELTER_TRAIL_END_X = 92
local MARKET_CENTER = Vector3.new(36, 0, 96)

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

-- Regions that must stay clear of scattered scenery.
type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }

local EXCLUSIONS: { Rect } = {
	{ MinX = -36, MaxX = 36, MinZ = -36, MaxZ = 36 }, -- farm + spawn
	{ MinX = 0, MaxX = 72, MinZ = 72, MaxZ = 120 }, -- market plaza + vendors
	{ MinX = 66, MaxX = 380, MinZ = -80, MaxZ = 395 }, -- shelter lanes/buildings (3-wide grid)
	{ MinX = 14, MaxX = 96, MinZ = -10, MaxZ = 10 }, -- farm -> shelter trail
	{ MinX = 12, MaxX = 48, MinZ = -10, MaxZ = 90 }, -- farm -> market trail
	{ MinX = 50, MaxX = 98, MinZ = -10, MaxZ = 90 }, -- shelter -> market trail
	{ MinX = -256, MaxX = -34, MinZ = -158, MaxZ = 160 }, -- Phase 3 mountain range
	{ MinX = -500, MaxX = 500, MinZ = -400, MaxZ = -95 }, -- Phase 3 coast + open sea
	{ MinX = 28, MaxX = 76, MinZ = -100, MaxZ = -56 }, -- Cliffside Terrace farm
	{ MinX = -84, MaxX = -28, MinZ = -108, MaxZ = -64 }, -- Coastal Orchard farm
}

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
	-- Market plaza: a raised sand plaza with a slate rim.
	makePart(
		folder,
		"MarketPlaza",
		Vector3.new(64, MARKET_PLAZA_HEIGHT, 34),
		CFrame.new(MARKET_CENTER.X, groundY + MARKET_PLAZA_HEIGHT * 0.5, MARKET_CENTER.Z),
		PATH,
		Enum.Material.Sand,
		nil,
		true,
		true
	)
	-- North and side kerbs only; the south edge stays open for the trails.
	makePart(
		folder,
		"MarketKerb",
		Vector3.new(64.6, 0.6, 0.7),
		CFrame.new(MARKET_CENTER + Vector3.new(0, groundY + 0.3, 17)),
		STONE,
		Enum.Material.Slate,
		nil,
		true,
		false
	)
	for _, offset in { Vector3.new(-32, groundY + 0.3, 0), Vector3.new(32, groundY + 0.3, 0) } do
		makePart(
			folder,
			"MarketKerb",
			Vector3.new(0.7, 0.6, 34),
			CFrame.new(MARKET_CENTER + offset),
			STONE,
			Enum.Material.Slate,
			nil,
			true,
			false
		)
	end

	-- Farm -> shelter (straight east lane).
	buildTrailSegment(folder, Vector3.new(FARM_EDGE_X, 0, 0), Vector3.new(SHELTER_TRAIL_END_X, 0, 0), TRAIL_WIDTH, groundY, 0.6)
	-- Farm -> market branches from a fork east of the farm plots. Starting at
	-- the farm edge would run the lane through the south-east planter frame.
	buildTrailSegment(folder, Vector3.new(24, 0, 0), Vector3.new(36.8, 0, 84), TRAIL_WIDTH, groundY, 0.6)
	-- Shelter -> market is one straight run. A bent join left a long wedge of
	-- grass on the outside of the turn, which read as a broken path.
	buildTrailSegment(folder, Vector3.new(SHELTER_TRAIL_END_X, 0, 0), Vector3.new(57.2, 0, 84), TRAIL_WIDTH, groundY)

	-- Round caps at the fork and pad edge. Angled rectangular segments leave a
	-- wedge of grass on the outside of a turn; these discs fill it.
	buildTrailLanding(folder, Vector3.new(SHELTER_TRAIL_END_X, 0, 0), groundY)
	buildForkPad(folder, Vector3.new(24, 0, 0), groundY)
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
	makePart(model, "LampChain", Vector3.new(0.07, 0.7, 0.07), base * CFrame.new(0, 6.6, -2.1), Color3.fromRGB(96, 86, 70), Enum.Material.Metal)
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
		applyLampLight(light, isOn, lampScale)
		local core = nightCores[index]
		if core then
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

-- Scenery --------------------------------------------------------------

local function buildPine(parent: Instance, position: Vector3, rng: Random)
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

local function buildBroadleaf(parent: Instance, position: Vector3, rng: Random)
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

local function buildBush(parent: Instance, position: Vector3, rng: Random)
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
			true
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
	while treesPlaced < EnvironmentConfig.TreeCount and attempt < EnvironmentConfig.TreeCount * 40 do
		attempt += 1
		local x = rng:NextNumber(-360, 360)
		local z = rng:NextNumber(-360, 360)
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
	while bushesPlaced < EnvironmentConfig.BushCount and attempt < EnvironmentConfig.BushCount * 40 do
		attempt += 1
		local x = rng:NextNumber(-355, 355)
		local z = rng:NextNumber(-355, 355)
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
	while flowersPlaced < EnvironmentConfig.FlowerCount and attempt < EnvironmentConfig.FlowerCount * 40 do
		attempt += 1
		local x = rng:NextNumber(-340, 340)
		local z = rng:NextNumber(-340, 340)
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

	local board = makePart(
		model,
		"FarmSignBoard",
		Vector3.new(5.8, 2.2, 0.35),
		CFrame.lookAt(
			Vector3.new(position.X, groundY + 3.4, position.Z),
			Vector3.new(0, groundY + 3.4, position.Z)
		),
		WOOD,
		Enum.Material.WoodPlanks,
		nil,
		true,
		true
	)

	local panel = makePart(
		model,
		"FarmSignPanel",
		Vector3.new(5.3, 1.8, 0.08),
		board.CFrame * CFrame.new(0, 0, -0.22),
		CREAM,
		Enum.Material.SmoothPlastic,
		nil,
		false,
		false
	)

	local surface = Instance.new("SurfaceGui")
	surface.Name = "FarmSignText"
	surface.Adornee = panel
	surface.Face = Enum.NormalId.Front
	surface.LightInfluence = 0
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(760, 290)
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
	subtitle.Position = UDim2.fromOffset(22, 178)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.GothamMedium
	subtitle.Text = "SIX STARTER BEDS"
	subtitle.TextColor3 = Color3.fromRGB(84, 96, 74)
	subtitle.TextSize = 42
	subtitle.TextXAlignment = Enum.TextXAlignment.Center
	subtitle.TextYAlignment = Enum.TextYAlignment.Center
	subtitle.Parent = surface

	for _, x in { -2.5, 2.5 } do
		makePart(
			model,
			"FarmSignPost",
			Vector3.new(0.4, 5.2, 0.4),
			board.CFrame * CFrame.new(x, -1.6, 0.28),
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

-- Lamps ----------------------------------------------------------------
-- AtmosphereService owns the clock and weather. EnvironmentService exposes one
-- switch so every registered lamp (scenery, exploration, and future services)
-- turns on for night and rain together.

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
	local plaza = trailFolder:FindFirstChild("MarketPlaza")
	if plaza and plaza:IsA("BasePart") then
		print(
			`[SaltpineCove][Env] trailParts={#trailFolder:GetChildren()} plazaTop={plaza.Position.Y + plaza.Size.Y * 0.5}`
		)
	else
		warn(`[SaltpineCove][Env] trail folder has {#trailFolder:GetChildren()} parts but no MarketPlaza.`)
	end

	-- A few bright hanging lamps instead of dense torch posts.
	buildHangingLamp(scenery, Vector3.new(FARM_EDGE_X, 0, -7), Vector3.new(0, 0, 1), groundY)
	buildLampRow(
		scenery,
		Vector3.new(FARM_EDGE_X, 0, 0),
		Vector3.new(SHELTER_TRAIL_END_X, 0, 0),
		{ 0.45, 0.8 },
		6,
		groundY
	)
	buildLampRow(
		scenery,
		Vector3.new(24, 0, 0),
		Vector3.new(36.8, 0, 84),
		{ 0.14, 0.48, 0.8 },
		7,
		groundY
	)
	buildLampRow(
		scenery,
		Vector3.new(SHELTER_TRAIL_END_X, 0, 0),
		Vector3.new(57.2, 0, 84),
		{ 0.24, 0.58, 0.84 },
		6,
		groundY
	)

	-- Market plaza: three tall lamps aimed inward at the stalls.
	buildHangingLamp(scenery, Vector3.new(12, 0.5, 82), Vector3.new(24, 0, 14), groundY)
	buildHangingLamp(scenery, Vector3.new(60, 0.5, 82), Vector3.new(-24, 0, 14), groundY)
	buildHangingLamp(scenery, Vector3.new(36, 0.5, 110), Vector3.new(0, 0, -14), groundY)

	local terrain = ensureFolder(TERRAIN_FOLDER)
	clearFolder(terrain)
	local _, surfaceAt = TerrainBuilder.build(terrain, groundY, EXCLUSIONS)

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
