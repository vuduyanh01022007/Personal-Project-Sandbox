--!strict
-- Server-side procedural shelter visuals: tier buildings, the buildable pad,
-- and the Carpentry & Shelter stand.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local GridMath = require(Shared:WaitForChild("Utils"):WaitForChild("GridMath"))

local ShelterBuilder = {}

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
	canCollide: boolean?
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
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function groundYAt(x: number, z: number): number
	local params = RaycastParams.new()
	local result = Workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), params)
	if result then
		return result.Position.Y
	end
	return 0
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
	-- Leave the front open. A dark back wall gives the tent depth without
	-- blocking the entrance with a black panel.
	makePart(
		model,
		"TentBackWall",
		Vector3.new(4.8, 2.6, 0.12),
		base * CFrame.new(0, 1.4, 7.6),
		Color3.fromRGB(88, 74, 57),
		Enum.Material.Fabric
	)
	makePart(
		model,
		"TentRolledFlap",
		Vector3.new(5.3, 0.3, 0.42),
		base * CFrame.new(0, 2.85, 0.18),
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

	for _, x in { -6.0, 6.0 } do
		for _, z in { -3.3, 5.5 } do
			makePart(model, "DeckPost", Vector3.new(0.18, 3.2, 0.18), base * CFrame.new(x, 1.6, z), DARK_WOOD, Enum.Material.Wood)
		end
	end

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

function ShelterBuilder.buildZone(tierDef: Types.ShelterTierDef, position: Vector3, userId: number): (Model, BasePart, Folder)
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

	local furniture = Instance.new("Folder")
	furniture.Name = "Furniture"
	furniture.Parent = model

	model.Parent = Workspace
	CollectionService:AddTag(model, "ShelterZone")

	return model, pad, furniture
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
			Vector3.new(0.35, 5.6, 0.35),
			CFrame.new(base + Vector3.new(x, 2.8, 1.1)),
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

	makePart(
		model,
		"SignBoard",
		Vector3.new(6.7, 1.55, 0.4),
		CFrame.new(base + Vector3.new(0, 6.8, 1.1)),
		DARK_WOOD,
		Enum.Material.WoodPlanks
	)
	local panel = makePart(
		model,
		"SignPanel",
		Vector3.new(6.15, 1.1, 0.08),
		CFrame.new(base + Vector3.new(0, 6.8, 0.86)),
		CREAM,
		Enum.Material.SmoothPlastic
	)

	local surface = Instance.new("SurfaceGui")
	surface.Name = "SignText"
	surface.Adornee = panel
	surface.Face = Enum.NormalId.Front
	surface.LightInfluence = 0
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(800, 143)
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
	subtitle.Position = UDim2.fromOffset(20, 94)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.GothamMedium
	subtitle.Text = "Shelter & Furniture"
	subtitle.TextColor3 = SAGE
	subtitle.TextSize = 25
	subtitle.TextXAlignment = Enum.TextXAlignment.Center
	subtitle.TextYAlignment = Enum.TextYAlignment.Center
	subtitle.Parent = surface

	local prompt = Instance.new("ProximityPrompt")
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
	model:SetAttribute("CarpentryVersion", 3)
	-- The stand is built facing -Z, toward the farm/trails and the market
	-- approach. Do not rotate it: the market is south of the carpentry stall.
	model.Parent = Workspace
	return model
end

return ShelterBuilder
