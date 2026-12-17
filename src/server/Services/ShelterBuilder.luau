--!strict
-- Server-side procedural shelter visuals: tier buildings, the buildable pad,
-- and the Carpentry & Shelter stand.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local GridMath = require(Shared:WaitForChild("Utils"):WaitForChild("GridMath"))
local Config = Shared:WaitForChild("Config")
local EnvironmentConfig = require(Config:WaitForChild("EnvironmentConfig"))
-- No cycle: EnvironmentService does not require ShelterBuilder (or
-- ShelterService), and its init() runs before ShelterService.init().
local EnvironmentService = require(script.Parent.EnvironmentService)

local ShelterBuilder = {}

-- Interior build region inside the shelter building, expressed as cell
-- indices on the pad lattice (min inclusive, max exclusive) plus the world Y
-- of the interior floor top. Returned by buildZone so ShelterService can
-- validate and place furniture inside the house as well as in the yard.
export type InteriorInfo = {
	Floor: BasePart?,
	MinX: number,
	MaxX: number,
	MinZ: number,
	MaxZ: number,
	FloorY: number,
	HasInterior: boolean,
}

local CANVAS = Color3.fromRGB(214, 193, 156)
local CANVAS_DARK = Color3.fromRGB(167, 145, 112)
local WOOD = Color3.fromRGB(132, 96, 63)
local DARK_WOOD = Color3.fromRGB(87, 61, 40)
local LIGHT_WOOD = Color3.fromRGB(180, 144, 103)
local WHITEWASH = Color3.fromRGB(225, 215, 194)
local SLATE = Color3.fromRGB(74, 78, 80)
local STONE = Color3.fromRGB(125, 119, 105)
local WINDOW = Color3.fromRGB(82, 112, 121)
local CREAM = Color3.fromRGB(247, 241, 228)
local CHARCOAL = Color3.fromRGB(58, 56, 50)
local SAGE = Color3.fromRGB(121, 150, 112)

-- The shelter visuals were authored around a small avatar. They are scaled up
-- as a whole so an average Roblox avatar can walk through the doors and stand
-- inside the cabin/cottage. The build pads and grids are enlarged separately in
-- ShelterConfig, so furniture still has room around the bigger buildings.
local SHELTER_VISUAL_SCALE = 2.05

-- Extra grass between the build pad and the front of the building. This keeps
-- porches/decks from eating into the furniture grid.
local SHELTER_GAP = 10

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = canCollide ~= false
	part.CanTouch = false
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

local function groundYAt(x: number, z: number): number
	local ignore: { Instance } = {}
	local shelter = Workspace:FindFirstChild("ShelterZone")
	if shelter then
		table.insert(ignore, shelter)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local result = Workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), params)
	if result then
		return result.Position.Y
	end
	return 0
end

-- A warm hanging lantern for the shelter interiors, switched at night by
-- EnvironmentService (like the yard lantern below). Authored in the same
-- pre-ScaleTo coordinates as the buildings, so buildShelterModel scales it
-- with the walls and roof; callers keep the glass well inside the walls,
-- below its ridge/beam, and clear of the doorway path. Every part is
-- non-collidable decor. hangFromY is the underside of the ridge pole or
-- ceiling beam the rod attaches to, in the same local coordinates.
local function addInteriorLantern(
	model: Model,
	base: CFrame,
	position: Vector3,
	hangFromY: number,
	lightRange: number
)
	local glass = makePart(
		model,
		"InteriorLanternGlass",
		Vector3.new(0.48, 0.48, 0.48),
		base * CFrame.new(position.X, position.Y, position.Z),
		EnvironmentConfig.LampOffColor,
		Enum.Material.SmoothPlastic,
		false
	)
	glass.Transparency = 0.1
	glass.CastShadow = false

	makePart(
		model,
		"InteriorLanternCap",
		Vector3.new(0.62, 0.12, 0.62),
		base * CFrame.new(position.X, position.Y + 0.3, position.Z),
		DARK_WOOD,
		Enum.Material.Wood,
		false
	)
	makePart(
		model,
		"InteriorLanternBase",
		Vector3.new(0.6, 0.1, 0.6),
		base * CFrame.new(position.X, position.Y - 0.29, position.Z),
		DARK_WOOD,
		Enum.Material.Wood,
		false
	)
	for _, x in { -0.28, 0.28 } do
		for _, z in { -0.28, 0.28 } do
			makePart(
				model,
				"InteriorLanternCage",
				Vector3.new(0.05, 0.58, 0.05),
				base * CFrame.new(position.X + x, position.Y, position.Z + z),
				DARK_WOOD,
				Enum.Material.Wood,
				false
			)
		end
	end

	-- Short rod from the lantern cap up to the ridge pole / ceiling beam.
	local capTopY = position.Y + 0.36
	local rodHeight = hangFromY - capTopY
	if rodHeight > 0.05 then
		makePart(
			model,
			"InteriorLanternRod",
			Vector3.new(0.08, rodHeight, 0.08),
			base * CFrame.new(position.X, capTopY + rodHeight * 0.5, position.Z),
			CHARCOAL,
			Enum.Material.Metal,
			false
		)
	end

	local light = Instance.new("PointLight")
	light.Name = "LampGlow"
	light.Color = EnvironmentConfig.LampLightColor
	light.Brightness = 2.8
	light.Range = lightRange
	light.Shadows = false
	light.Enabled = false
	light.Parent = glass
	EnvironmentService.registerLamp(glass, light)
end

local function buildTent(model: Model, base: CFrame)
	local floor = makePart(
		model,
		"TentFloor",
		Vector3.new(8.2, 0.16, 8.2),
		base * CFrame.new(0, 0.1, 4),
		CANVAS_DARK,
		Enum.Material.Fabric
	)

	makePart(
		model,
		"CanvasLeft",
		Vector3.new(5.3, 0.2, 8.5),
		base * CFrame.new(-2.05, 2.45, 4) * CFrame.Angles(0, 0, math.rad(35.5)),
		CANVAS,
		Enum.Material.Fabric
	)
	makePart(
		model,
		"CanvasRight",
		Vector3.new(5.3, 0.2, 8.5),
		base * CFrame.new(2.05, 2.45, 4) * CFrame.Angles(0, 0, math.rad(-35.5)),
		CANVAS,
		Enum.Material.Fabric
	)
	makePart(
		model,
		"RidgePole",
		Vector3.new(0.18, 0.18, 8.9),
		base * CFrame.new(0, 4.15, 4),
		DARK_WOOD,
		Enum.Material.Wood
	)
	-- Lantern hanging from the ridge pole at mid-tent (underside 4.06 = pole
	-- centre 4.15 minus its half thickness), clear of the open front doorway.
	addInteriorLantern(model, base, Vector3.new(0, 3.2, 4.0), 4.06, 22)
	-- Leave the front open as the entrance. The old back panel covered only the
	-- middle, so fill the whole back triangle in canvas courses.
	local ridgeY = 4.15
	local eaveY = 0.91
	local backZ = 7.75
	local backHalf = 4.2
	local backSteps = 9
	local backStepHeight = ridgeY / backSteps
	for index = 0, backSteps - 1 do
		local y0 = index * backStepHeight
		local y1 = y0 + backStepHeight
		local midY = (y0 + y1) * 0.5
		-- Below the canvas eave the tent is a vertical skirt; above it the
		-- width narrows to the ridge.
		local half = if midY <= eaveY
			then backHalf
			else backHalf * math.max(0, 1 - (midY - eaveY) / (ridgeY - eaveY))
		if half > 0.1 then
			makePart(
				model,
				"TentBackFill",
				Vector3.new(half * 2, backStepHeight + 0.02, 0.12),
				base * CFrame.new(0, midY, backZ),
				CANVAS_DARK,
				Enum.Material.Fabric
			)
		end
	end
	-- The sloped canvas stops about a stud above the floor; skirts close that
	-- gap along both sides.
	for _, side in { -1, 1 } do
		makePart(
			model,
			"CanvasSkirt",
			Vector3.new(0.18, 1.0, 8.5),
			base * CFrame.new(side * 4.2, 0.5, 4),
			CANVAS,
			Enum.Material.Fabric
		)
	end
	-- Narrower and higher than before: the old 5.3-wide roll poked through both
	-- canvas slopes.
	makePart(
		model,
		"TentRolledFlap",
		Vector3.new(3.2, 0.3, 0.42),
		base * CFrame.new(0, 2.95, 0.18),
		CANVAS_DARK,
		Enum.Material.Fabric
	)

	for _, x in { -4.0, 4.0 } do
		for _, z in { 0.25, 7.75 } do
			makePart(
				model,
				"Stake",
				Vector3.new(0.16, 1.1, 0.16),
				base * CFrame.new(x, 0.55, z),
				DARK_WOOD,
				Enum.Material.Wood
			)
		end
	end

	model.PrimaryPart = floor
end

local function addCabinWindow(model: Model, base: CFrame, x: number, y: number, z: number)
	makePart(model, "WindowFrame", Vector3.new(2.5, 1.7, 0.12), base * CFrame.new(x, y, z), DARK_WOOD, Enum.Material.Wood)
	makePart(model, "WindowGlass", Vector3.new(2.1, 1.35, 0.14), base * CFrame.new(x, y, z - 0.03), WINDOW, Enum.Material.Glass)
end

-- The roof is a pair of slabs over the Z axis, so its open ends are the left
-- and right triangles above the side walls. WedgeParts are right triangles, so
-- fill in thin horizontal courses instead; each course is inset to stay under
-- the roof line.
local function addGableFill(
	model: Model,
	base: CFrame,
	sideX: number,
	wallTopY: number,
	apexY: number,
	ridgeZ: number,
	halfSpanZ: number,
	thickness: number,
	color: Color3,
	material: Enum.Material
)
	local rise = apexY - wallTopY
	if rise <= 0 or halfSpanZ <= 0 then
		return
	end
	local steps = 8
	local stepHeight = rise / steps
	for index = 0, steps - 1 do
		local y0 = wallTopY + index * stepHeight
		local y1 = y0 + stepHeight
		local midY = (y0 + y1) * 0.5
		local span = halfSpanZ * 2 * math.max(0, 1 - (midY - wallTopY) / rise)
		if span > 0.08 then
			makePart(
				model,
				"GableFill",
				Vector3.new(thickness, stepHeight + 0.02, span),
				base * CFrame.new(sideX, midY, ridgeZ),
				color,
				material
			)
		end
	end
end

local function buildCabin(model: Model, base: CFrame)
	local floor = makePart(
		model,
		"CabinFloor",
		Vector3.new(12.2, 0.4, 10.2),
		base * CFrame.new(0, 0.2, 5),
		WOOD,
		Enum.Material.WoodPlanks,
		true
	)

	makePart(model, "BackWall", Vector3.new(12, 3.6, 0.35), base * CFrame.new(0, 2.0, 10), LIGHT_WOOD, Enum.Material.WoodPlanks)
	makePart(model, "LeftWall", Vector3.new(0.35, 3.6, 10), base * CFrame.new(-6, 2.0, 5), LIGHT_WOOD, Enum.Material.WoodPlanks)
	makePart(model, "RightWall", Vector3.new(0.35, 3.6, 10), base * CFrame.new(6, 2.0, 5), LIGHT_WOOD, Enum.Material.WoodPlanks)
	makePart(model, "FrontLeft", Vector3.new(4.2, 3.6, 0.35), base * CFrame.new(-3.9, 2.0, 0.2), LIGHT_WOOD, Enum.Material.WoodPlanks)
	makePart(model, "FrontRight", Vector3.new(4.2, 3.6, 0.35), base * CFrame.new(3.9, 2.0, 0.2), LIGHT_WOOD, Enum.Material.WoodPlanks)
	makePart(model, "FrontHeader", Vector3.new(3.6, 0.7, 0.35), base * CFrame.new(0, 3.45, 0.2), LIGHT_WOOD, Enum.Material.WoodPlanks)
	-- The doorway is left open so an avatar can visibly walk in and out.

	addCabinWindow(model, base, -4.0, 2.15, 0.02)
	addCabinWindow(model, base, 4.0, 2.15, 0.02)

	makePart(model, "Porch", Vector3.new(12.2, 0.28, 3.2), base * CFrame.new(0, 0.14, -1.5), WOOD, Enum.Material.WoodPlanks)
	for _, x in { -5.2, 5.2 } do
		makePart(model, "PorchPost", Vector3.new(0.18, 3.3, 0.18), base * CFrame.new(x, 1.64, -2.7), DARK_WOOD, Enum.Material.Wood)
	end
	makePart(model, "PorchRoof", Vector3.new(12.6, 0.3, 3.8), base * CFrame.new(0, 3.45, -1.5), SLATE, Enum.Material.Slate)

	makePart(
		model,
		"RoofSouth",
		Vector3.new(13.2, 0.28, 6.1),
		base * CFrame.new(0, 4.55, 2.5) * CFrame.Angles(math.rad(-16), 0, 0),
		SLATE,
		Enum.Material.Slate
	)
	makePart(
		model,
		"RoofNorth",
		Vector3.new(13.2, 0.28, 6.1),
		base * CFrame.new(0, 4.55, 7.5) * CFrame.Angles(math.rad(16), 0, 0),
		SLATE,
		Enum.Material.Slate
	)
	makePart(model, "Chimney", Vector3.new(1.2, 3.0, 1.2), base * CFrame.new(4.1, 5.0, 7.6), STONE, Enum.Material.Slate)
	-- Collar beam across the gable fills at mid-room, with the interior lantern
	-- hanging below it on a short rod (beam underside 4.16 = 4.3 - 0.14).
	makePart(model, "CeilingBeam", Vector3.new(12, 0.28, 0.28), base * CFrame.new(0, 4.3, 5), DARK_WOOD, Enum.Material.Wood, false)
	addInteriorLantern(model, base, Vector3.new(0, 3.4, 5.0), 4.16, 24)
	-- Close the triangular attic openings above the side walls.
	addGableFill(model, base, -6, 3.8, 5.13, 5, 4.65, 0.35, LIGHT_WOOD, Enum.Material.WoodPlanks)
	addGableFill(model, base, 6, 3.8, 5.13, 5, 4.65, 0.35, LIGHT_WOOD, Enum.Material.WoodPlanks)

	model.PrimaryPart = floor
end

local function buildCottage(model: Model, base: CFrame)
	local floor = makePart(
		model,
		"CottageFloor",
		Vector3.new(14.2, 0.4, 12.2),
		base * CFrame.new(0, 0.2, 6),
		WHITEWASH,
		Enum.Material.WoodPlanks,
		true
	)

	makePart(model, "BackWall", Vector3.new(14, 3.8, 0.35), base * CFrame.new(0, 2.1, 12), WHITEWASH, Enum.Material.WoodPlanks)
	makePart(model, "LeftWall", Vector3.new(0.35, 3.8, 12), base * CFrame.new(-7, 2.1, 6), WHITEWASH, Enum.Material.WoodPlanks)
	makePart(model, "RightWall", Vector3.new(0.35, 3.8, 12), base * CFrame.new(7, 2.1, 6), WHITEWASH, Enum.Material.WoodPlanks)
	-- Front wall: a clear 4-stud doorway on the left, window wall on the right.
	makePart(model, "FrontLeft", Vector3.new(1.0, 3.8, 0.35), base * CFrame.new(-6.5, 2.1, 0.2), WHITEWASH, Enum.Material.WoodPlanks)
	makePart(model, "FrontMiddle", Vector3.new(2.6, 3.8, 0.35), base * CFrame.new(-0.7, 2.1, 0.2), WHITEWASH, Enum.Material.WoodPlanks)
	makePart(model, "FrontRight", Vector3.new(6.4, 3.8, 0.35), base * CFrame.new(3.8, 2.1, 0.2), WHITEWASH, Enum.Material.WoodPlanks)
	makePart(model, "DoorHeader", Vector3.new(4.0, 0.8, 0.35), base * CFrame.new(-4.0, 3.5, 0.2), WHITEWASH, Enum.Material.WoodPlanks)

	makePart(model, "WindowFrame", Vector3.new(5.0, 2.5, 0.13), base * CFrame.new(3.6, 2.2, 0.03), DARK_WOOD, Enum.Material.Wood)
	makePart(model, "PanoramaGlass", Vector3.new(4.6, 2.15, 0.15), base * CFrame.new(3.6, 2.2, -0.05), WINDOW, Enum.Material.Glass)

	makePart(model, "FrontDeck", Vector3.new(16, 0.3, 4), base * CFrame.new(0, 0.15, -2), LIGHT_WOOD, Enum.Material.WoodPlanks)
	makePart(model, "LeftDeck", Vector3.new(2, 0.3, 12), base * CFrame.new(-8, 0.15, 6), LIGHT_WOOD, Enum.Material.WoodPlanks)
	makePart(model, "RightDeck", Vector3.new(2, 0.3, 12), base * CFrame.new(8, 0.15, 6), LIGHT_WOOD, Enum.Material.WoodPlanks)

	-- The old deck posts stood inside the room (rear pair) or held nothing up
	-- (front pair); the deck is low enough to walk onto without them.

	makePart(
		model,
		"RoofSouth",
		Vector3.new(16.5, 0.3, 7.2),
		base * CFrame.new(0, 4.8, 2.8) * CFrame.Angles(math.rad(-14), 0, 0),
		SLATE,
		Enum.Material.Slate
	)
	makePart(
		model,
		"RoofNorth",
		Vector3.new(16.5, 0.3, 7.2),
		base * CFrame.new(0, 4.8, 9.2) * CFrame.Angles(math.rad(14), 0, 0),
		SLATE,
		Enum.Material.Slate
	)
	makePart(model, "Chimney", Vector3.new(1.4, 3.4, 1.4), base * CFrame.new(5.1, 5.3, 9.5), STONE, Enum.Material.Slate)
	addGableFill(model, base, -7, 4.0, 5.45, 6, 5.83, 0.35, WHITEWASH, Enum.Material.WoodPlanks)
	-- Collar beam across the gable fills at mid-room, with the interior lantern
	-- hanging below it on a short rod (beam underside 4.36 = 4.5 - 0.14).
	makePart(model, "CeilingBeam", Vector3.new(14, 0.28, 0.28), base * CFrame.new(0, 4.5, 6), DARK_WOOD, Enum.Material.Wood, false)
	addInteriorLantern(model, base, Vector3.new(-1.0, 3.45, 6.0), 4.36, 24)
	addGableFill(model, base, 7, 4.0, 5.45, 6, 5.83, 0.35, WHITEWASH, Enum.Material.WoodPlanks)

	model.PrimaryPart = floor
end

local function buildShelterModel(tierDef: Types.ShelterTierDef, base: CFrame): Model
	local model = Instance.new("Model")
	model.Name = `ShelterTier_{tierDef.Tier}`

	if tierDef.Tier == 1 then
		buildTent(model, base)
	elseif tierDef.Tier == 2 then
		buildCabin(model, base)
	else
		buildCottage(model, base)
	end

	-- Enlarge the authored building so its doorways clear a standard avatar.
	model:ScaleTo(SHELTER_VISUAL_SCALE)
	model.Parent = Workspace
	return model
end

local function addYardBush(model: Model, x: number, z: number, groundY: number, scale: number)
	makePart(
		model,
		"YardBush",
		Vector3.new(2.5 * scale, 1.8 * scale, 2.3 * scale),
		CFrame.new(x, groundY + 0.9 * scale, z),
		Color3.fromRGB(88, 124, 78),
		Enum.Material.Grass,
		false,
		Enum.PartType.Ball
	)
	makePart(
		model,
		"YardBush",
		Vector3.new(1.7 * scale, 1.3 * scale, 1.6 * scale),
		CFrame.new(x + 1.5 * scale, groundY + 0.65 * scale, z + 0.6 * scale),
		Color3.fromRGB(101, 138, 86),
		Enum.Material.Grass,
		false,
		Enum.PartType.Ball
	)
end

-- A small lantern by the gate so every yard has a warm pool of light at
-- night. Registered with EnvironmentService so it follows the shared
-- night/rain lamp state, like the trail lamps in ExplorationService.
local function addYardLantern(model: Model, x: number, z: number, groundY: number)
	makePart(model, "YardLanternBase", Vector3.new(1.0, 0.24, 1.0), CFrame.new(x, groundY + 0.12, z), STONE, Enum.Material.Slate, true)
	makePart(model, "YardLanternPost", Vector3.new(0.26, 3.6, 0.26), CFrame.new(x, groundY + 1.95, z), WOOD, Enum.Material.WoodPlanks, true)
	makePart(model, "YardLanternTray", Vector3.new(0.78, 0.1, 0.78), CFrame.new(x, groundY + 3.45, z), DARK_WOOD, Enum.Material.Wood, false)

	local glass = makePart(
		model,
		"YardLanternGlass",
		Vector3.new(0.62, 0.62, 0.62),
		CFrame.new(x, groundY + 3.82, z),
		EnvironmentConfig.LampOffColor,
		Enum.Material.SmoothPlastic,
		false
	)
	glass.Transparency = 0.12
	glass.CastShadow = false
	makePart(model, "YardLanternCap", Vector3.new(0.9, 0.12, 0.9), CFrame.new(x, groundY + 4.22, z), DARK_WOOD, Enum.Material.Wood, false)
	for _, offset in { Vector3.new(-0.39, 0, 0), Vector3.new(0.39, 0, 0), Vector3.new(0, 0, -0.39), Vector3.new(0, 0, 0.39) } do
		makePart(
			model,
			"YardLanternCage",
			Vector3.new(0.05, 0.74, 0.05),
			CFrame.new(x + offset.X, groundY + 3.82, z + offset.Z),
			DARK_WOOD,
			Enum.Material.Wood,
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

-- Landscaping lives outside the build pad so the furniture grid stays clear.
local function addYardDecor(model: Model, position: Vector3, groundY: number, halfX: number, halfZ: number)
	local frontZ = position.Z - halfZ
	local entryZ = frontZ - 1.4

	makePart(
		model,
		"YardApron",
		Vector3.new(math.min(22, halfX * 2 - 10), 0.08, 2.6),
		CFrame.new(position.X, groundY + 0.04, entryZ - 1.2),
		STONE,
		Enum.Material.Slate,
		false
	)

	for step = 1, 3 do
		makePart(
			model,
			"EntryStone",
			Vector3.new(4.4, 0.12, 2.3),
			CFrame.new(position.X, groundY + 0.06, frontZ - 3.4 - step * 3.1),
			Color3.fromRGB(156, 148, 132),
			Enum.Material.Slate,
			false
		)
	end

	-- Gate held high so the board (centre 7.55, bottom 6.8 over the ground)
	-- clears a tall avatar passing underneath, with the Front face (-Z)
	-- toward the southern arrival approach; the Back face repeats the text
	-- for leaving the yard, since players pass through both ways. The beam
	-- (bottom 8.46) clears the board's top (8.3) instead of crossing it.
	local gateZ = frontZ - 5.2
	for _, x in { -3.6, 3.6 } do
		makePart(
			model,
			"GatePost",
			Vector3.new(0.4, 9.0, 0.4),
			CFrame.new(position.X + x, groundY + 4.5, gateZ),
			WOOD,
			Enum.Material.WoodPlanks,
			true
		)
	end
	makePart(model, "GateBeam", Vector3.new(8.0, 0.38, 0.38), CFrame.new(position.X, groundY + 8.65, gateZ), DARK_WOOD, Enum.Material.WoodPlanks, true)

	local board = makePart(
		model,
		"HomesteadBoard",
		Vector3.new(6.8, 1.5, 0.22),
		CFrame.new(position.X, groundY + 7.55, gateZ - 0.1),
		CREAM,
		Enum.Material.SmoothPlastic,
		false
	)
	for _, faceInfo in {
		{ Face = Enum.NormalId.Front, Name = "HomesteadText" },
		{ Face = Enum.NormalId.Back, Name = "HomesteadTextBack" },
	} do
		local surface = Instance.new("SurfaceGui")
		surface.Name = faceInfo.Name
		surface.Adornee = board
		surface.Face = faceInfo.Face
		surface.LightInfluence = 0
		surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		surface.CanvasSize = Vector2.new(680, 150)
		surface.Parent = board

		local title = Instance.new("TextLabel")
		title.Size = UDim2.fromScale(1, 1)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.Text = "HOMESTEAD"
		title.TextColor3 = CHARCOAL
		title.TextSize = 52
		title.TextXAlignment = Enum.TextXAlignment.Center
		title.TextYAlignment = Enum.TextYAlignment.Center
		title.Parent = surface
	end

	addYardBush(model, position.X - halfX - 3.0, position.Z - halfZ - 3.0, groundY, 1.0)
	addYardBush(model, position.X + halfX + 3.0, position.Z - halfZ - 3.0, groundY, 0.9)
	addYardBush(model, position.X - halfX - 3.0, position.Z + halfZ + 3.0, groundY, 0.9)
	addYardBush(model, position.X + halfX + 3.0, position.Z + halfZ + 3.0, groundY, 1.05)

	-- Mailbox at the front-right, clear of the guestbook stand on the pad's
	-- right side.
	local mailboxX = position.X + 8.4
	local mailboxZ = frontZ - 2.8
	makePart(model, "MailboxPost", Vector3.new(0.26, 2.4, 0.26), CFrame.new(mailboxX, groundY + 1.2, mailboxZ), WOOD, Enum.Material.Wood, true)
	makePart(model, "Mailbox", Vector3.new(1.35, 0.8, 0.9), CFrame.new(mailboxX, groundY + 2.6, mailboxZ), DARK_WOOD, Enum.Material.WoodPlanks, true)
	makePart(model, "MailboxFlag", Vector3.new(0.08, 0.55, 0.5), CFrame.new(mailboxX + 0.72, groundY + 2.95, mailboxZ), SAGE, Enum.Material.SmoothPlastic, false)

	-- Lantern just west of the gate: clear of the gate post at x = +/-3.6,
	-- the flower box by the bench, the entry stones, and the yard apron.
	-- It sits south of the pad edge, so it never touches the furniture grid.
	addYardLantern(model, position.X - 5.2, frontZ - 4.7, groundY)

	-- A split-log bench and flower box make the entry feel lived in. Anchor
	-- them to the gate, not the pad edge, so larger tiers do not spread the
	-- yard props far apart.
	local benchX = position.X - 11.5
	local benchZ = frontZ - 1.8
	makePart(model, "YardBenchSeat", Vector3.new(4.0, 0.28, 1.1), CFrame.new(benchX, groundY + 1.15, benchZ), LIGHT_WOOD, Enum.Material.WoodPlanks, true)
	for _, x in { -1.5, 1.5 } do
		makePart(model, "YardBenchLeg", Vector3.new(0.28, 1.15, 0.85), CFrame.new(benchX + x, groundY + 0.56, benchZ), WOOD, Enum.Material.Wood, true)
	end
	local flowerBoxX = position.X - 6.2
	makePart(model, "FlowerBox", Vector3.new(2.8, 0.6, 0.9), CFrame.new(flowerBoxX, groundY + 0.3, benchZ - 0.8), WOOD, Enum.Material.WoodPlanks, true)
	for index = -1, 1 do
		makePart(
			model,
			"FlowerStem",
			Vector3.new(0.1, 0.75, 0.1),
			CFrame.new(flowerBoxX + index * 0.7, groundY + 1.0, benchZ - 0.8),
			Color3.fromRGB(94, 138, 82),
			Enum.Material.Grass,
			false
		)
		local color = if index == -1
			then Color3.fromRGB(240, 168, 190)
			elseif index == 0 then Color3.fromRGB(245, 214, 121)
			else Color3.fromRGB(196, 168, 232)
		makePart(
			model,
			"FlowerBloom",
			Vector3.new(0.5, 0.5, 0.5),
			CFrame.new(flowerBoxX + index * 0.7, groundY + 1.42, benchZ - 0.8),
			color,
			Enum.Material.SmoothPlastic,
			false,
			Enum.PartType.Ball
		)
	end
end

-- Derive the interior rectangle from the building's floor part: inset the
-- floor by a wall-clearance margin, then snap outward to whole grid cells
-- relative to the pad origin (the pad has no yaw, so the lattice is the
-- world XZ offset from the pad centre in GRID_SIZE steps). The fallbacks
-- shrink the margin if a tier would not fit at least a 2x3 bed footprint.
local function computeInteriorInfo(shelterModel: Model, pad: BasePart, tier: number): InteriorInfo
	local floorName = if tier == 1 then "TentFloor" elseif tier == 2 then "CabinFloor" else "CottageFloor"
	local found = shelterModel:FindFirstChild(floorName, true)
	if not found or not found:IsA("BasePart") then
		return { Floor = nil, MinX = 0, MaxX = 0, MinZ = 0, MaxZ = 0, FloorY = 0, HasInterior = false }
	end
	local floor: BasePart = found
	floor:SetAttribute("BuildInteriorFloor", true)

	local padOrigin = pad.CFrame * CFrame.new(0, pad.Size.Y * 0.5 + 0.02, 0)
	local baseMargin = if tier == 1 then 1.2 else 0.75
	local result: InteriorInfo = { Floor = floor, MinX = 0, MaxX = 0, MinZ = 0, MaxZ = 0, FloorY = 0, HasInterior = false }
	for _, margin in { baseMargin, baseMargin * 0.55, 0.3 } do
		local halfX = floor.Size.X * 0.5 - margin
		local halfZ = floor.Size.Z * 0.5 - margin
		local minLocal = padOrigin:PointToObjectSpace(
			Vector3.new(floor.Position.X - halfX, floor.Position.Y, floor.Position.Z - halfZ)
		)
		local maxLocal = padOrigin:PointToObjectSpace(
			Vector3.new(floor.Position.X + halfX, floor.Position.Y, floor.Position.Z + halfZ)
		)
		local minX = math.ceil(minLocal.X / GridMath.GRID_SIZE)
		local maxX = math.floor(maxLocal.X / GridMath.GRID_SIZE)
		local minZ = math.ceil(minLocal.Z / GridMath.GRID_SIZE)
		local maxZ = math.floor(maxLocal.Z / GridMath.GRID_SIZE)
		result = {
			Floor = floor,
			MinX = minX,
			MaxX = maxX,
			MinZ = minZ,
			MaxZ = maxZ,
			FloorY = floor.Position.Y + floor.Size.Y * 0.5,
			HasInterior = maxX > minX and maxZ > minZ,
		}
		if maxX - minX >= 2 and maxZ - minZ >= 3 then
			break
		end
	end
	return result
end

function ShelterBuilder.buildZone(
	tierDef: Types.ShelterTierDef,
	position: Vector3,
	userId: number
): (Model, BasePart, Folder, InteriorInfo)
	local groundY = groundYAt(position.X, position.Z)
	local worldX = tierDef.GridCellsX * GridMath.GRID_SIZE
	local worldZ = tierDef.GridCellsZ * GridMath.GRID_SIZE
	local halfX = worldX * 0.5
	local halfZ = worldZ * 0.5

	local model = Instance.new("Model")
	model.Name = `Shelter_{userId}`
	model:SetAttribute("OwnerUserId", userId)
	model:SetAttribute("Tier", tierDef.Tier)

	-- Plain grass yard with a stone rim for every tier.
	local pad = makePart(
		model,
		"Pad",
		Vector3.new(worldX, 0.4, worldZ),
		CFrame.new(position.X, groundY + 0.2, position.Z),
		Color3.fromRGB(107, 140, 87),
		Enum.Material.Grass,
		true
	)
	model.PrimaryPart = pad

	local borderColor = STONE
	local borderMaterial = Enum.Material.Slate
	for _, z in { -halfZ, halfZ } do
		makePart(
			model,
			"PadBorder",
			Vector3.new(worldX + 0.35, 0.18, 0.32),
			CFrame.new(position.X, groundY + 0.45, position.Z + z),
			borderColor,
			borderMaterial
		)
	end
	for _, x in { -halfX, halfX } do
		makePart(
			model,
			"PadBorder",
			Vector3.new(0.32, 0.18, worldZ),
			CFrame.new(position.X + x, groundY + 0.45, position.Z),
			borderColor,
			borderMaterial
		)
	end

	-- Build the shelter at the map origin, then shift it so its frontmost deck
	-- sits a clear gap behind the build pad. This keeps the furniture grid free.
	local shelterModel = buildShelterModel(tierDef, CFrame.new(position.X, groundY, 0))
	local boundingBox, boundingSize = shelterModel:GetBoundingBox()
	local frontEdge = boundingBox.Position.Z - boundingSize.Z * 0.5
	local desiredFront = position.Z + halfZ + SHELTER_GAP
	local deltaZ = desiredFront - frontEdge
	local deltaX = position.X - boundingBox.Position.X
	local pivot = shelterModel:GetPivot()
	shelterModel:PivotTo(pivot + Vector3.new(deltaX, 0, deltaZ))
	shelterModel.Parent = model
	local interior = computeInteriorInfo(shelterModel, pad, tierDef.Tier)

	local furniture = Instance.new("Folder")
	furniture.Name = "Furniture"
	furniture.Parent = model

	addYardDecor(model, position, groundY, halfX, halfZ)

	model.Parent = Workspace
	CollectionService:AddTag(model, "ShelterZone")

	return model, pad, furniture, interior
end

local function addCarpentryDecor(model: Model, base: Vector3)
	-- The market plaza is a raised slab; lift the stock and mat onto its top.
	base += Vector3.new(0, 0.52, 0)
	makePart(model, "StallMat", Vector3.new(7.4, 0.08, 2.8), CFrame.new(base + Vector3.new(0, 0.06, -2.5)), CREAM, Enum.Material.Fabric)
	makePart(model, "StallMatInset", Vector3.new(6.8, 0.03, 2.2), CFrame.new(base + Vector3.new(0, 0.12, -2.5)), SAGE, Enum.Material.Fabric)

	for index = -1, 1 do
		makePart(
			model,
			"AwningValance",
			Vector3.new(2.85, 0.55, 0.14),
			CFrame.new(base + Vector3.new(index * 2.85, 5.38, -1.48)),
			if index % 2 == 0 then SAGE else CREAM,
			Enum.Material.Fabric,
			false
		)
	end

	-- Lumber stack and a crate: carpentry stock rather than another food stall.
	for row = 0, 2 do
		for index = -1, 1, 2 do
			makePart(
				model,
				"Lumber",
				Vector3.new(0.55, 0.55, 3.4),
				CFrame.new(base + Vector3.new(-5.2 + index * 0.18, 0.29 + row * 0.52, 1.2)),
				LIGHT_WOOD,
				Enum.Material.Wood,
				true
			)
		end
	end
	makePart(model, "LumberCrate", Vector3.new(2.3, 1.7, 2.0), CFrame.new(base + Vector3.new(4.9, 0.85, 1.1)), WOOD, Enum.Material.WoodPlanks, true)
	makePart(model, "LumberCrateBand", Vector3.new(2.36, 0.12, 2.06), CFrame.new(base + Vector3.new(4.9, 1.42, 1.1)), DARK_WOOD, Enum.Material.Wood, false)

	-- Pegboard with a saw and a mallet behind the counter.
	makePart(model, "ToolPegboard", Vector3.new(4.2, 2.2, 0.18), CFrame.new(base + Vector3.new(0, 4.5, 1.55)), DARK_WOOD, Enum.Material.WoodPlanks, false)
	for _, x in { -1.45, 1.45 } do
		makePart(model, "ToolHandle", Vector3.new(0.16, 1.35, 0.16), CFrame.new(base + Vector3.new(x, 3.95, 1.42)), LIGHT_WOOD, Enum.Material.Wood, false)
	end
	makePart(model, "SawBlade", Vector3.new(1.5, 0.8, 0.06), CFrame.new(base + Vector3.new(-1.45, 3.55, 1.4)), Color3.fromRGB(176, 180, 178), Enum.Material.Metal, false)
	makePart(model, "MalletHead", Vector3.new(0.9, 0.42, 0.42), CFrame.new(base + Vector3.new(1.45, 3.6, 1.4)), DARK_WOOD, Enum.Material.Wood, false)

	-- Chalkboard on the left, matching the market stalls.
	local board = makePart(model, "CarpentryBoard", Vector3.new(2.4, 1.6, 0.18), CFrame.new(base + Vector3.new(-5.6, 2.1, -2.2)), Color3.fromRGB(64, 72, 62), Enum.Material.SmoothPlastic, false)
	for _, x in { -0.8, 0.8 } do
		makePart(model, "CarpentryBoardLeg", Vector3.new(0.16, 2.1, 0.16), CFrame.new(base + Vector3.new(-5.6 + x, 1.05, -2.12)), LIGHT_WOOD, Enum.Material.Wood, true)
	end

	local surface = Instance.new("SurfaceGui")
	surface.Name = "CarpentryBoardText"
	surface.Adornee = board
	surface.Face = Enum.NormalId.Front
	surface.LightInfluence = 0
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(300, 200)
	surface.Parent = board

	local top = Instance.new("TextLabel")
	top.Size = UDim2.new(1, -20, 0, 58)
	top.Position = UDim2.fromOffset(10, 24)
	top.BackgroundTransparency = 1
	top.Font = Enum.Font.GothamBold
	top.Text = "BUILD"
	top.TextColor3 = CREAM
	top.TextSize = 46
	top.TextXAlignment = Enum.TextXAlignment.Center
	top.Parent = surface

	local bottom = Instance.new("TextLabel")
	bottom.Size = UDim2.new(1, -20, 0, 38)
	bottom.Position = UDim2.fromOffset(10, 88)
	bottom.BackgroundTransparency = 1
	bottom.Font = Enum.Font.GothamMedium
	bottom.Text = "& UPGRADE"
	bottom.TextColor3 = SAGE
	bottom.TextSize = 26
	bottom.TextXAlignment = Enum.TextXAlignment.Center
	bottom.Parent = surface
end

function ShelterBuilder.buildCarpentryStand(position: Vector3): Model
	local groundY = groundYAt(position.X, position.Z)
	local base = Vector3.new(position.X, groundY, position.Z)

	local model = Instance.new("Model")
	model.Name = "CarpentryStand"

	local counter = makePart(
		model,
		"Counter",
		Vector3.new(8, 3, 3),
		CFrame.new(base + Vector3.new(0, 1.5, 0)),
		WOOD,
		Enum.Material.WoodPlanks,
		true
	)
	makePart(
		model,
		"CounterTop",
		Vector3.new(8.5, 0.3, 3.5),
		CFrame.new(base + Vector3.new(0, 3.15, 0)),
		LIGHT_WOOD,
		Enum.Material.Wood
	)
	for _, x in { -3.8, 3.8 } do
		makePart(
			model,
			"Post",
			Vector3.new(0.35, 9.4, 0.35),
			CFrame.new(base + Vector3.new(x, 4.7, 1.1)),
			LIGHT_WOOD,
			Enum.Material.Wood
		)
	end
	for index = -1, 1 do
		makePart(
			model,
			"Awning",
			Vector3.new(3, 0.25, 4),
			CFrame.new(base + Vector3.new(index * 3, 5.75, 0.55)),
			if index % 2 == 0 then SAGE else CREAM,
			Enum.Material.Fabric
		)
	end

	-- Sign board meets both posts and sits high (centre 8.4, bottom 7.45)
	-- above the awning and heads, Front (-Z) toward the market/farm
	-- approach, with a back panel repeating the text behind the stall.
	makePart(
		model,
		"SignBoard",
		Vector3.new(8.4, 1.9, 0.4),
		CFrame.new(base + Vector3.new(0, 8.4, 1.1)),
		DARK_WOOD,
		Enum.Material.WoodPlanks
	)

	local function addCarpentryFace(offsetZ: number, face: Enum.NormalId, panelName: string, guiName: string)
		local panel = makePart(
			model,
			panelName,
			Vector3.new(7.8, 1.45, 0.08),
			CFrame.new(base + Vector3.new(0, 8.4, offsetZ)),
			CREAM,
			Enum.Material.SmoothPlastic
		)

		local surface = Instance.new("SurfaceGui")
		surface.Name = guiName
		surface.Adornee = panel
		surface.Face = face
		surface.LightInfluence = 0
		surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		surface.CanvasSize = Vector2.new(860, 160)
		surface.Parent = panel

		local trim = Instance.new("Frame")
		trim.Size = UDim2.new(1, 0, 0, 8)
		trim.BackgroundColor3 = SAGE
		trim.BorderSizePixel = 0
		trim.Parent = surface

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, -40, 0, 68)
		title.Position = UDim2.fromOffset(20, 18)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.Text = "CARPENTRY"
		title.TextColor3 = CHARCOAL
		title.TextSize = 62
		title.TextXAlignment = Enum.TextXAlignment.Center
		title.TextYAlignment = Enum.TextYAlignment.Center
		title.Parent = surface

		local subtitle = Instance.new("TextLabel")
		subtitle.Size = UDim2.new(1, -40, 0, 32)
		subtitle.Position = UDim2.fromOffset(20, 116)
		subtitle.BackgroundTransparency = 1
		subtitle.Font = Enum.Font.GothamMedium
		subtitle.Text = "Bram · Carpenter"
		subtitle.TextColor3 = SAGE
		subtitle.TextSize = 25
		subtitle.TextXAlignment = Enum.TextXAlignment.Center
		subtitle.TextYAlignment = Enum.TextYAlignment.Center
		subtitle.Parent = surface
	end
	addCarpentryFace(0.85, Enum.NormalId.Front, "SignPanel", "SignText")
	addCarpentryFace(1.35, Enum.NormalId.Back, "SignPanelBack", "SignTextBack")

	addCarpentryDecor(model, base)

	local prompt = Instance.new("ProximityPrompt")


	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Name = "CarpentryPrompt"
	prompt.ActionText = "Browse"
	prompt.ObjectText = "Carpentry & Shelter"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Parent = counter

	model.PrimaryPart = counter
	model:SetAttribute("CarpentryVersion", 6)
	-- The stand is built facing -Z, toward the farm/trails and the market
	-- approach. Do not rotate it: the market is south of the carpentry stall.
	model.Parent = Workspace
	return model
end

return ShelterBuilder
