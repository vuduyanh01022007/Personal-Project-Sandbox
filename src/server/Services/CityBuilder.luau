--!strict
-- Procedural skyline. The world is built at runtime from a fixed seed so every
-- server is identical and the place file stays small.
--
-- Towers are built as a podium, a stack of setback segments, a crown, and a
-- spire, rather than as one extruded box. That gives every building a readable
-- silhouette from the air: a wider base, a tapering shaft, and a lit top.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TreeModels = require(Shared:WaitForChild("Models"):WaitForChild("TreeModels"))

local CityBuilder = {}

local CityConfig = require(Shared:WaitForChild("Config"):WaitForChild("CityConfig"))

local BLOCK = CityConfig.BlockSize
local CELL = BLOCK + CityConfig.StreetWidth
local CORE = CityConfig.GridExtent -- downtown cells from the centre in each direction
local EXTENT = CityConfig.NeighborhoodExtent -- whole city, including neighbourhoods
local SEED = CityConfig.Seed

-- Facade sets: body glass, structural trim, lit window band, and metal crown.
type Facade = {
	Body: Color3,
	BodyMaterial: Enum.Material,
	Trim: Color3,
	TrimMaterial: Enum.Material,
	Glow: Color3,
	Metal: Color3,
}

local FACADES: { Facade } = {
	{
		Body = Color3.fromRGB(58, 78, 98),
		BodyMaterial = Enum.Material.Glass,
		Trim = Color3.fromRGB(206, 208, 204),
		TrimMaterial = Enum.Material.Concrete,
		Glow = Color3.fromRGB(216, 224, 228),
		Metal = Color3.fromRGB(126, 132, 140),
	},
	{
		Body = Color3.fromRGB(74, 92, 112),
		BodyMaterial = Enum.Material.SmoothPlastic,
		Trim = Color3.fromRGB(228, 224, 214),
		TrimMaterial = Enum.Material.Concrete,
		Glow = Color3.fromRGB(232, 226, 214),
		Metal = Color3.fromRGB(150, 146, 138),
	},
	{
		Body = Color3.fromRGB(46, 66, 74),
		BodyMaterial = Enum.Material.Glass,
		Trim = Color3.fromRGB(178, 186, 190),
		TrimMaterial = Enum.Material.Slate,
		Glow = Color3.fromRGB(206, 216, 220),
		Metal = Color3.fromRGB(110, 118, 126),
	},
	{
		Body = Color3.fromRGB(96, 84, 74),
		BodyMaterial = Enum.Material.SmoothPlastic,
		Trim = Color3.fromRGB(222, 210, 190),
		TrimMaterial = Enum.Material.Concrete,
		Glow = Color3.fromRGB(228, 218, 204),
		Metal = Color3.fromRGB(140, 126, 112),
	},
	{
		Body = Color3.fromRGB(64, 68, 84),
		BodyMaterial = Enum.Material.Glass,
		Trim = Color3.fromRGB(198, 202, 210),
		TrimMaterial = Enum.Material.Concrete,
		Glow = Color3.fromRGB(214, 220, 230),
		Metal = Color3.fromRGB(120, 126, 138),
	},
}

local function makePart(parent: Instance, props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = parent
	return part
end

local function box(
	parent: Instance,
	name: string,
	size: Vector3,
	position: Vector3,
	material: Enum.Material,
	color: Color3,
	destructible: boolean?
): Part
	local part = makePart(parent, {
		Name = name,
		Size = size,
		Position = position,
		Material = material,
		Color = color,
	})
	part:SetAttribute("Destructible", destructible ~= false)
	return part
end

-- Roblox caps a single part at 2048 studs per axis, so the ground is a grid of
-- tiles. Without this the player flies off the city block within seconds and
-- falls into empty space.
local GROUND_TILE = 2048
local GROUND_TILES = 2

local function buildBaseplate(parent: Instance)
	for tileX = -GROUND_TILES, GROUND_TILES do
		for tileZ = -GROUND_TILES, GROUND_TILES do
			local ground = makePart(parent, {
				Name = "Ground",
				Size = Vector3.new(GROUND_TILE, 2, GROUND_TILE),
				Position = Vector3.new(tileX * GROUND_TILE, -1, tileZ * GROUND_TILE),
				Material = Enum.Material.Asphalt,
				Color = Color3.fromRGB(52, 54, 58),
			})
			ground:SetAttribute("Destructible", false)
			ground:SetAttribute("Ground", true)
		end
	end
end

local function buildSidewalk(parent: Instance, centre: Vector3, width: number, depth: number)
	local pad = makePart(parent, {
		Name = "Sidewalk",
		Size = Vector3.new(width, 1.4, depth),
		Position = centre + Vector3.new(0, 0.7, 0),
		Material = Enum.Material.Concrete,
		Color = Color3.fromRGB(138, 138, 134),
	})
	pad:SetAttribute("Destructible", false)
	pad:SetAttribute("Ground", true)

	-- A darker inset kerb reads as a pavement edge from the air.
	local kerb = makePart(parent, {
		Name = "Kerb",
		Size = Vector3.new(width - 6, 0.2, depth - 6),
		Position = centre + Vector3.new(0, 1.45, 0),
		Material = Enum.Material.Concrete,
		Color = Color3.fromRGB(168, 168, 162),
		CanCollide = false,
	})
	kerb:SetAttribute("Destructible", false)
end

-- Lane markings down the middle of each street. One long thin part per street
-- segment is cheap and makes the grid read as roads from altitude.
local function buildLaneMarkings(parent: Instance)
	local span = (EXTENT * 2 + 1) * CELL
	for line = -EXTENT, EXTENT do
		local offset = line * CELL + CELL * 0.5

		local alongZ = makePart(parent, {
			Name = "LaneMarking",
			Size = Vector3.new(1.6, 0.08, span),
			Position = Vector3.new(offset, 0.06, 0),
			Material = Enum.Material.SmoothPlastic,
			Color = Color3.fromRGB(210, 206, 176),
			CanCollide = false,
			CanQuery = false,
		})
		alongZ:SetAttribute("Destructible", false)

		local alongX = makePart(parent, {
			Name = "LaneMarking",
			Size = Vector3.new(span, 0.08, 1.6),
			Position = Vector3.new(0, 0.06, offset),
			Material = Enum.Material.SmoothPlastic,
			Color = Color3.fromRGB(210, 206, 176),
			CanCollide = false,
			CanQuery = false,
		})
		alongX:SetAttribute("Destructible", false)
	end
end

-- One tower. Podium, tapering segments, lit bands, crown, spire, rooftop units.
local function buildTower(
	parent: Instance,
	centre: Vector3,
	footprint: Vector2,
	height: number,
	rng: Random
)
	local model = Instance.new("Model")
	model.Name = "Tower"

	local facade = FACADES[rng:NextInteger(1, #FACADES)]

	-- Podium: a wider base so towers do not look like bare poles.
	local podiumHeight = math.clamp(height * 0.06, 6, 15)
	local podiumWidth = footprint.X + rng:NextNumber(12, 22)
	local podiumDepth = footprint.Y + rng:NextNumber(12, 22)
	local podium = box(
		model,
		"Podium",
		Vector3.new(podiumWidth, podiumHeight, podiumDepth),
		centre + Vector3.new(0, podiumHeight / 2, 0),
		facade.TrimMaterial,
		facade.Trim
	)
	podium:SetAttribute("StructureKind", "Podium")

	-- Shaft: four tapering segments with a lit band at each step.
	local bodyHeight = height - podiumHeight
	local fractions = { 0.40, 0.29, 0.19, 0.12 }
	local y = podiumHeight
	local width = footprint.X
	local depth = footprint.Y

	for index, fraction in fractions do
		local segmentHeight = bodyHeight * fraction
		local segmentWidth = width
		local segmentDepth = depth

		local body = box(
			model,
			"Shaft",
			Vector3.new(segmentWidth, segmentHeight, segmentDepth),
			centre + Vector3.new(0, y + segmentHeight / 2, 0),
			facade.BodyMaterial,
			facade.Body
		)
		body:SetAttribute("StructureKind", "Shaft")
		if facade.BodyMaterial == Enum.Material.Glass then
			body.Transparency = 0.12
			body.Reflectance = 0.16
		end

		-- Lit band at the top of every segment except the last (the crown caps it).
		if index < #fractions then
			local bandHeight = math.clamp(segmentHeight * 0.06, 1.2, 3.4)
			local band = box(
				model,
				"WindowBand",
				Vector3.new(segmentWidth + 1.6, bandHeight, segmentDepth + 1.6),
				centre + Vector3.new(0, y + segmentHeight - bandHeight / 2, 0),
				Enum.Material.Concrete,
				facade.Glow
			)
			band.Transparency = 0
			band.CanCollide = false
			band:SetAttribute("StructureKind", "WindowBand")
		end

		-- Corner mullions give the facade vertical structure.
		local mullionHeight = segmentHeight * 0.94
		for _, sign in { Vector2.new(1, 1), Vector2.new(-1, 1), Vector2.new(1, -1), Vector2.new(-1, -1) } do
			local mullion = box(
				model,
				"Mullion",
				Vector3.new(1.4, mullionHeight, 1.4),
				centre
					+ Vector3.new(
						sign.X * (segmentWidth / 2 - 0.4),
						y + mullionHeight / 2,
						sign.Y * (segmentDepth / 2 - 0.4)
					),
				Enum.Material.Metal,
				facade.Metal
			)
			mullion.CanCollide = false
			mullion:SetAttribute("StructureKind", "Mullion")
		end

		y += segmentHeight
		width = math.max(segmentWidth * 0.86, footprint.X * 0.52)
		depth = math.max(segmentDepth * 0.86, footprint.Y * 0.52)
	end

	-- Crown.
	local crownHeight = rng:NextNumber(5, 13)
	local crownWidth = width * 0.72
	local crown = box(
		model,
		"Crown",
		Vector3.new(crownWidth, crownHeight, depth * 0.72),
		centre + Vector3.new(0, y + crownHeight / 2, 0),
		Enum.Material.Metal,
		facade.Metal
	)
	crown:SetAttribute("StructureKind", "Crown")
	y += crownHeight

	-- Rooftop units break up the flat top.
	for _ = 1, rng:NextInteger(1, 2) do
		local unitSize = Vector3.new(
			rng:NextNumber(3, 7),
			rng:NextNumber(1.5, 3.5),
			rng:NextNumber(3, 7)
		)
		local unit = box(
			model,
			"RoofUnit",
			unitSize,
			centre
				+ Vector3.new(
					rng:NextNumber(-crownWidth * 0.25, crownWidth * 0.25),
					y + unitSize.Y / 2,
					rng:NextNumber(-crownWidth * 0.25, crownWidth * 0.25)
				),
			Enum.Material.Metal,
			facade.Trim,
			false
		)
		unit.CanCollide = false
	end

	-- Spire on the taller towers.
	if height > 120 then
		local spireHeight = rng:NextNumber(16, 34)
		local spire = box(
			model,
			"Spire",
			Vector3.new(1.6, spireHeight, 1.6),
			centre + Vector3.new(0, y + spireHeight / 2, 0),
			Enum.Material.Metal,
			facade.Metal
		)
		spire:SetAttribute("StructureKind", "Spire")

		local beacon = makePart(model, {
			Name = "Beacon",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(2.2, 2.2, 2.2),
			Position = centre + Vector3.new(0, y + spireHeight + 1.2, 0),
			Material = Enum.Material.SmoothPlastic,
			Color = Color3.fromRGB(196, 74, 68),
			CanCollide = false,
		})
		beacon:SetAttribute("Destructible", false)
	end

	model:SetAttribute("Height", y)
	model:SetAttribute("Building", true)
	model.Parent = parent
	return model
end

local function buildLandmark(parent: Instance)
	local model = Instance.new("Model")
	model.Name = "Landmark"
	model:SetAttribute("Building", true)
	local baseZ = -CELL * 2

	local base = box(
		model,
		"Base",
		Vector3.new(64, 10, 64),
		Vector3.new(0, 5, baseZ),
		Enum.Material.Marble,
		Color3.fromRGB(226, 224, 216)
	)
	base:SetAttribute("StructureKind", "Base")

	-- Tapering shaft: three stacked sections that narrow toward the tip.
	-- The first section runs from the base top (Y 10) up to the second
	-- section's start (Y 140); the rest keep their alignment.
	local sections = {
		{ size = Vector3.new(26, 130, 26), y = 75 },
		{ size = Vector3.new(18, 70, 18), y = 175 },
		{ size = Vector3.new(11, 50, 11), y = 235 },
	}
	for _, section in sections do
		local part = box(
			model,
			"Shaft",
			section.size,
			Vector3.new(0, section.y, baseZ),
			Enum.Material.Marble,
			Color3.fromRGB(238, 236, 228)
		)
		part:SetAttribute("StructureKind", "Shaft")
	end

	-- Collars sit just wider than the shaft section they wrap, so the metal
	-- band reads from the air instead of hiding inside the marble.
	for _, ring in { { y = 142, width = 24 }, { y = 212, width = 17 } } do
		local part = box(
			model,
			"Collar",
			Vector3.new(ring.width, 4, ring.width),
			Vector3.new(0, ring.y, baseZ),
			Enum.Material.Metal,
			Color3.fromRGB(198, 168, 96)
		)
		part.CanCollide = false
		part:SetAttribute("StructureKind", "Collar")
	end

	local spire = box(
		model,
		"Spire",
		Vector3.new(5, 46, 5),
		Vector3.new(0, 283, baseZ),
		Enum.Material.Metal,
		Color3.fromRGB(214, 184, 108)
	)
	spire:SetAttribute("StructureKind", "Spire")

	local halo = Instance.new("PointLight")
	halo.Color = Color3.fromRGB(255, 226, 160)
	halo.Range = 120
	halo.Brightness = 1.6
	halo.Parent = spire

	model.Parent = parent
	return model
end

local HOUSE_COLORS = {
	Color3.fromRGB(196, 178, 148),
	Color3.fromRGB(180, 156, 132),
	Color3.fromRGB(208, 194, 170),
	Color3.fromRGB(166, 176, 180),
	Color3.fromRGB(188, 164, 146),
	Color3.fromRGB(150, 168, 156),
}

local ROOF_COLORS = {
	Color3.fromRGB(96, 72, 58),
	Color3.fromRGB(112, 84, 66),
	Color3.fromRGB(74, 80, 86),
	Color3.fromRGB(88, 96, 92),
}

-- A single house: walls, a lit band of windows, a door and a slanted roof.
-- Kept deliberately simple so a whole neighbourhood stays cheap.
local function buildHouse(
	parent: Instance,
	centre: Vector3,
	footprint: Vector2,
	height: number,
	rng: Random
)
	local model = Instance.new("Model")
	model.Name = "House"

	local wallColor = HOUSE_COLORS[rng:NextInteger(1, #HOUSE_COLORS)]
	local roofColor = ROOF_COLORS[rng:NextInteger(1, #ROOF_COLORS)]

	local walls = box(
		model,
		"Walls",
		Vector3.new(footprint.X, height, footprint.Y),
		centre + Vector3.new(0, height / 2, 0),
		Enum.Material.Concrete,
		wallColor
	)
	walls:SetAttribute("StructureKind", "Walls")

	-- One glowing band reads as a row of windows from the air.
	local band = box(
		model,
		"Windows",
		Vector3.new(footprint.X + 0.8, math.clamp(height * 0.16, 1.4, 3), footprint.Y + 0.8),
		centre + Vector3.new(0, height * 0.58, 0),
		Enum.Material.Neon,
		Color3.fromRGB(238, 224, 172)
	)
	band.CanCollide = false
	band:SetAttribute("StructureKind", "WindowBand")

	local door = box(
		model,
		"Door",
		Vector3.new(math.min(4.5, footprint.X * 0.22), math.min(7, height * 0.45), 0.6),
		centre + Vector3.new(0, math.min(7, height * 0.45) / 2, footprint.Y / 2 + 0.35),
		Enum.Material.Wood,
		Color3.fromRGB(84, 60, 44),
		false
	)
	door.CanCollide = false

	-- Two panels leaning on each other form a gable roof.
	local roofHeight = rng:NextNumber(4, 8)
	local panelWidth = footprint.X * 0.62
	local panelDepth = footprint.Y + 4
	for _, side in { -1, 1 } do
		local panel = makePart(model, {
			Name = "Roof",
			Size = Vector3.new(panelWidth, 1.1, panelDepth),
			CFrame = CFrame.new(
				centre
					+ Vector3.new(
						side * footprint.X * 0.25,
						height + roofHeight * 0.45,
						0
					)
			) * CFrame.Angles(0, 0, math.rad(side * 28)),
			Material = Enum.Material.Slate,
			Color = roofColor,
			CanCollide = false,
		})
		panel:SetAttribute("Destructible", true)
		panel:SetAttribute("StructureKind", "Roof")
	end

	model:SetAttribute("Height", height + roofHeight)
	model:SetAttribute("Building", true)
	model:SetAttribute("BuildingKind", "House")
	model.Parent = parent
	return model
end

-- A low office block: a shaft with a few lit bands and a flat crown. Much
-- cheaper than the downtown towers, so outer blocks can hold many of them.
local function buildOffice(
	parent: Instance,
	centre: Vector3,
	footprint: Vector2,
	height: number,
	rng: Random
)
	local model = Instance.new("Model")
	model.Name = "Office"

	local facade = FACADES[rng:NextInteger(1, #FACADES)]
	local floors = math.max(2, math.floor(height / 18))
	local floorHeight = height / floors
	for floor = 1, floors do
		local y = (floor - 1) * floorHeight
		local body = box(
			model,
			"Shaft",
			Vector3.new(footprint.X, floorHeight, footprint.Y),
			centre + Vector3.new(0, y + floorHeight / 2, 0),
			facade.BodyMaterial,
			facade.Body
		)
		body:SetAttribute("StructureKind", "Shaft")
		if facade.BodyMaterial == Enum.Material.Glass then
			body.Transparency = 0.1
			body.Reflectance = 0.12
		end

		if floor < floors then
			local band = box(
				model,
				"WindowBand",
				Vector3.new(footprint.X + 1.4, 1.8, footprint.Y + 1.4),
				centre + Vector3.new(0, y + floorHeight, 0),
				Enum.Material.Concrete,
				facade.Glow,
				false
			)
			band.CanCollide = false
			band:SetAttribute("StructureKind", "WindowBand")
		end
	end

	local crown = box(
		model,
		"Crown",
		Vector3.new(footprint.X * 0.8, 3.5, footprint.Y * 0.8),
		centre + Vector3.new(0, height + 1.75, 0),
		Enum.Material.Metal,
		facade.Metal
	)
	crown:SetAttribute("StructureKind", "Crown")

	model:SetAttribute("Height", height)
	model:SetAttribute("Building", true)
	model:SetAttribute("BuildingKind", "Office")
	model.Parent = parent
	return model
end

-- Neighbourhoods fill every cell outside the downtown core: offices in the
-- first few rings, then houses in the outer streets.
local function buildNeighborhood(parent: Instance, rng: Random)
	for gx = -EXTENT, EXTENT do
		for gz = -EXTENT, EXTENT do
			if math.abs(gx) <= CORE and math.abs(gz) <= CORE then
				continue
			end
			if rng:NextNumber() > CityConfig.NeighborhoodChance then
				continue
			end

			local ring = math.max(math.abs(gx), math.abs(gz)) - CORE
			local centre = Vector3.new(
				gx * CELL + rng:NextNumber(-BLOCK * 0.08, BLOCK * 0.08),
				0,
				gz * CELL + rng:NextNumber(-BLOCK * 0.08, BLOCK * 0.08)
			)

			if ring <= CityConfig.OfficeRingDepth then
				local width = rng:NextNumber(24, 36)
				local depth = rng:NextNumber(24, 36)
				buildOffice(
					parent,
					centre,
					Vector2.new(width, depth),
					rng:NextNumber(CityConfig.OfficeMinHeight, CityConfig.OfficeMaxHeight),
					rng
				)
				if rng:NextNumber() < CityConfig.CompanionChance then
					buildOffice(
						parent,
						centre + Vector3.new(BLOCK * 0.27, 0, BLOCK * 0.12),
						Vector2.new(rng:NextNumber(16, 24), rng:NextNumber(16, 24)),
						rng:NextNumber(CityConfig.OfficeMinHeight * 0.6, CityConfig.OfficeMaxHeight * 0.7),
						rng
					)
				end
			else
				local houseCount = rng:NextInteger(1, 2)
				for index = 1, houseCount do
					local offset
					if houseCount == 1 then
						offset = Vector3.new(rng:NextNumber(-10, 10), 0, rng:NextNumber(-10, 10))
					else
						offset = if index == 1
							then Vector3.new(-BLOCK * 0.22, 0, rng:NextNumber(-10, 10))
							else Vector3.new(BLOCK * 0.22, 0, rng:NextNumber(-10, 10))
					end
					buildHouse(
						parent,
						centre + offset,
						Vector2.new(rng:NextNumber(16, 26), rng:NextNumber(16, 26)),
						rng:NextNumber(CityConfig.HouseMinHeight, CityConfig.HouseMaxHeight),
						rng
					)
				end
			end
		end
	end
end

-- A dense pine and broadleaf ring beyond the barrier. The forest is scenery:
-- the barrier is what stops the player reaching it.
local function buildForest(parent: Instance, rng: Random)
	local forest = Instance.new("Folder")
	forest.Name = "Forest"
	forest.Parent = parent

	local inner = CityConfig.ForestInnerRadius
	local outer = CityConfig.ForestOuterRadius
	local spacing = CityConfig.ForestSpacing
	local kinds: { TreeModels.TreeKind } = { "pine", "pine", "pine", "broadleaf", "maple", "birch" }

	for x = -outer, outer, spacing do
		for z = -outer, outer, spacing do
			local radius = math.sqrt(x * x + z * z)
			if radius < inner or radius > outer then
				continue
			end
			-- Denser at the city edge, thinning toward open country.
			local edge = (outer - radius) / (outer - inner)
			local chance = CityConfig.ForestChance * (0.55 + edge * 0.75)
			if rng:NextNumber() > chance then
				continue
			end
			local base = Vector3.new(
				x + rng:NextNumber(-spacing * 0.4, spacing * 0.4),
				1.5,
				z + rng:NextNumber(-spacing * 0.4, spacing * 0.4)
			)
			TreeModels.spawn(forest, base, rng, kinds[rng:NextInteger(1, #kinds)])
		end
	end
end

-- The invisible wall around the city. It runs from the ground well into the
-- sky so a flight cannot simply climb over it.
local function buildBarrier(parent: Instance)
	local boundary = Instance.new("Folder")
	boundary.Name = "Boundary"
	boundary.Parent = parent

	local half = CityConfig.BarrierHalfExtent
	local height = CityConfig.BarrierHeight
	local sides = {
		{ size = Vector3.new(half * 2, height, 4), position = Vector3.new(0, height / 2, -half) },
		{ size = Vector3.new(half * 2, height, 4), position = Vector3.new(0, height / 2, half) },
		{ size = Vector3.new(4, height, half * 2), position = Vector3.new(-half, height / 2, 0) },
		{ size = Vector3.new(4, height, half * 2), position = Vector3.new(half, height / 2, 0) },
	}
	for _, side in sides do
		local wall = makePart(boundary, {
			Name = "Barrier",
			Size = side.size,
			Position = side.position,
			Material = Enum.Material.ForceField,
			Color = Color3.fromRGB(120, 200, 255),
			Transparency = 1,
			CanCollide = true,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		})
		wall:SetAttribute("Destructible", false)
	end
end

local function scatterTrees(parent: Instance, rng: Random)
	local treeFolder = Instance.new("Folder")
	treeFolder.Name = "Trees"
	treeFolder.Parent = parent

	for gx = -EXTENT, EXTENT do
		for gz = -EXTENT, EXTENT do
			if (gx == 0 and gz == 0) or (gx == 0 and gz == -2) then
				continue
			end
			-- Street trees on some corners only, so the avenues stay readable.
			if rng:NextNumber() > CityConfig.TreeChance then
				continue
			end
			local offsetX = rng:NextNumber(-BLOCK * 0.4, BLOCK * 0.4)
			local offsetZ = rng:NextNumber(-BLOCK * 0.4, BLOCK * 0.4)
			if math.abs(offsetX) < 14 and math.abs(offsetZ) < 14 then
				continue
			end
			local base = Vector3.new(gx * CELL + offsetX, 1.5, gz * CELL + offsetZ)
			TreeModels.spawn(
				treeFolder,
				base,
				rng,
				if rng:NextNumber() < 0.6 then "broadleaf" else "pine"
			)
		end
	end
end

function CityBuilder.build(parent: Instance)
	local root = Instance.new("Folder")
	root.Name = "Skyline"
	root.Parent = parent

	local rng = Random.new(SEED)
	local cityFolder = Instance.new("Folder")
	cityFolder.Name = "City"
	cityFolder.Parent = root

	buildBaseplate(cityFolder)
	buildLaneMarkings(cityFolder)

	for gx = -CORE, CORE do
		for gz = -CORE, CORE do
			local centre = Vector3.new(gx * CELL, 0, gz * CELL)
			local isPlaza = gx == 0 and gz == 0
			local isLandmarkCell = gx == 0 and gz == -2

			buildSidewalk(cityFolder, centre, BLOCK + 10, BLOCK + 10)

			if isPlaza or isLandmarkCell then
				-- Leave the spawn plaza open so the player can take off cleanly,
				-- and keep the landmark's cell clear around its base.
				continue
			end

			-- Downtown sits at the centre; heights fall off toward the edges.
			local distance = math.sqrt(gx * gx + gz * gz)
			local centrality = math.clamp(1 - distance / (CORE + 1.4), 0, 1)
			local height = 40 + centrality ^ 1.5 * 210 + rng:NextNumber(0, 34)

			-- One main tower, plus a shorter companion on some blocks.
			local mainWidth = math.clamp(34 - centrality * 6, 22, 38)
			local mainDepth = math.clamp(34 - centrality * 6, 22, 38)
			local mainCentre = centre + Vector3.new(
				rng:NextNumber(-BLOCK * 0.08, BLOCK * 0.08),
				0,
				rng:NextNumber(-BLOCK * 0.08, BLOCK * 0.08)
			)
			buildTower(
				cityFolder,
				mainCentre,
				Vector2.new(mainWidth, mainDepth),
				height,
				rng
			)

			if rng:NextNumber() < CityConfig.CompanionChance then
				local side = rng:NextInteger(1, 4)
				local offset = Vector3.zero
				if side == 1 then
					offset = Vector3.new(-BLOCK * 0.28, 0, 0)
				elseif side == 2 then
					offset = Vector3.new(BLOCK * 0.28, 0, 0)
				elseif side == 3 then
					offset = Vector3.new(0, 0, -BLOCK * 0.28)
				else
					offset = Vector3.new(0, 0, BLOCK * 0.28)
				end
				buildTower(
					cityFolder,
					centre + offset,
					Vector2.new(rng:NextNumber(16, 24), rng:NextNumber(16, 24)),
					rng:NextNumber(28, 78),
					rng
				)
			end
		end
	end

	buildLandmark(cityFolder)
	scatterTrees(cityFolder, rng)
	buildNeighborhood(cityFolder, rng)

	buildBarrier(root)
	buildForest(root, rng)

	return root
end

return CityBuilder
