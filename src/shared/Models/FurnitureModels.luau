--!strict
-- Shared procedural furniture builder. The same model is used by the server
-- (placed furniture) and the client (translucent ghost preview).

local Types = require(script.Parent.Parent.Types)
local FurnitureConfig = require(script.Parent.Parent.Config.FurnitureConfig)

local WOOD = Color3.fromRGB(139, 103, 70)
local DARK_WOOD = Color3.fromRGB(91, 65, 43)
local LIGHT_WOOD = Color3.fromRGB(176, 139, 98)
local STONE = Color3.fromRGB(120, 118, 108)
local CHARCOAL = Color3.fromRGB(62, 58, 52)
local CREAM = Color3.fromRGB(239, 227, 205)
local SAGE = Color3.fromRGB(137, 158, 116)
local HERB = Color3.fromRGB(101, 139, 88)
local EMBER = Color3.fromRGB(244, 141, 64)
local GLASS = Color3.fromRGB(231, 190, 120)

-- Furniture is scaled up with the larger shelter grids (GRID_SIZE is 3) so
-- pieces read correctly in the roomier cabins and pads.
local FURNITURE_VISUAL_SCALE = 1.35

local FurnitureModels = {}

local function makePart(
	model: Model,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true
	part.Massless = true
	part.Material = material
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	return part
end

local function makeRoot(model: Model, base: CFrame)
	local root = makePart(model, "Root", Vector3.new(0.2, 0.2, 0.2), base, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	root.Transparency = 1
	root.CanQuery = false
	root.CastShadow = false
	model.PrimaryPart = root
end

local function buildCampfire(model: Model, base: CFrame, _def: Types.FurnitureDef)
	makeRoot(model, base)

	for index = 1, 8 do
		local angle = (index / 8) * math.pi * 2
		makePart(
			model,
			"Stone",
			Vector3.new(0.55, 0.32, 0.42),
			base * CFrame.new(math.cos(angle) * 1.4, 0.16, math.sin(angle) * 1.4) * CFrame.Angles(0, -angle, 0),
			STONE,
			Enum.Material.Slate
		)
	end

	for index = 1, 3 do
		local angle = (index - 1) * math.pi / 3
		makePart(
			model,
			"Log",
			Vector3.new(1.9, 0.28, 0.28),
			base * CFrame.new(0, 0.28 + index * 0.05, 0) * CFrame.Angles(0, angle, 0),
			index % 2 == 0 and DARK_WOOD or WOOD,
			Enum.Material.Wood
		)
	end

	local fireCore = makePart(
		model,
		"FireCore",
		Vector3.new(0.7, 0.55, 0.7),
		base * CFrame.new(0, 0.55, 0),
		EMBER,
		Enum.Material.Neon
	)
	fireCore.CanQuery = false

	local fire = Instance.new("Fire")
	fire.Name = "Flame"
	fire.Enabled = false
	fire.Size = 5.2
	fire.Heat = 11
	fire.Color = Color3.fromRGB(255, 146, 63)
	fire.Parent = fireCore

	-- Bought campfires should throw a real warm pool of light over the pad
	-- at night (comparable to the built-in yard lamps), toggled by lit state.
	local light = Instance.new("PointLight")
	light.Name = "Glow"
	light.Enabled = false
	light.Brightness = 5.0
	light.Range = 24
	light.Color = Color3.fromRGB(255, 155, 76)
	light.Shadows = false
	light.Parent = fireCore
end

local function buildLantern(model: Model, base: CFrame, def: Types.FurnitureDef)
	makeRoot(model, base)

	makePart(
		model,
		"Base",
		Vector3.new(1.15, 0.18, 1.15),
		base * CFrame.new(0, 0.09, 0),
		DARK_WOOD,
		Enum.Material.Wood
	)
	makePart(
		model,
		"Post",
		Vector3.new(0.16, 2.35, 0.16),
		base * CFrame.new(0, 1.25, 0),
		WOOD,
		Enum.Material.Wood
	)
	makePart(
		model,
		"LanternBottom",
		Vector3.new(0.78, 0.14, 0.78),
		base * CFrame.new(0, 2.2, 0),
		CHARCOAL,
		Enum.Material.Metal
	)

	local glass = makePart(
		model,
		"LanternGlass",
		Vector3.new(0.64, 0.78, 0.64),
		base * CFrame.new(0, 2.64, 0),
		def.AccentColor,
		Enum.Material.SmoothPlastic
	)
	glass.Transparency = 0.12
	glass.CastShadow = false

	makePart(
		model,
		"LanternTop",
		Vector3.new(0.9, 0.16, 0.9),
		base * CFrame.new(0, 3.11, 0),
		CHARCOAL,
		Enum.Material.Metal
	)

	for _, x in { -0.39, 0.39 } do
		for _, z in { -0.39, 0.39 } do
			makePart(
				model,
				"CageBar",
				Vector3.new(0.06, 0.86, 0.06),
				base * CFrame.new(x, 2.64, z),
				CHARCOAL,
				Enum.Material.Metal
			)
		end
	end

	-- Paper lanterns cast a clear warm pool at night when lit, matching the
	-- yard lamps' reach rather than a faint token glow.
	local light = Instance.new("PointLight")
	light.Name = "Glow"
	light.Enabled = false
	light.Brightness = 3.6
	light.Range = 18
	light.Color = GLASS
	light.Shadows = false
	light.Parent = glass
end

local function buildChair(model: Model, base: CFrame, _def: Types.FurnitureDef)
	makeRoot(model, base)

	local seat = Instance.new("Seat")
	seat.Name = "Seat"
	seat.Size = Vector3.new(1.65, 0.24, 1.65)
	seat.CFrame = base * CFrame.new(0, 1.0, 0)
	seat.Anchored = true
	seat.CanCollide = true
	seat.CanTouch = true
	seat.CanQuery = true
	seat.Material = Enum.Material.Fabric
	seat.Color = SAGE
	seat.Parent = model

	makePart(
		model,
		"Back",
		Vector3.new(1.65, 1.25, 0.2),
		base * CFrame.new(0, 1.72, 0.72),
		WOOD,
		Enum.Material.Wood
	)
	makePart(
		model,
		"BackCushion",
		Vector3.new(1.45, 0.85, 0.12),
		base * CFrame.new(0, 1.68, 0.58),
		SAGE,
		Enum.Material.Fabric
	)

	for _, x in { -0.6, 0.6 } do
		for _, z in { -0.6, 0.6 } do
			makePart(
				model,
				"Leg",
				Vector3.new(0.16, 0.9, 0.16),
				base * CFrame.new(x, 0.45, z),
				DARK_WOOD,
				Enum.Material.Wood
			)
		end
	end

	for _, x in { -0.83, 0.83 } do
		makePart(
			model,
			"Arm",
			Vector3.new(0.14, 0.2, 1.0),
			base * CFrame.new(x, 1.35, 0),
			WOOD,
			Enum.Material.Wood
		)
	end
end

local function buildTeaTable(model: Model, base: CFrame, _def: Types.FurnitureDef)
	makeRoot(model, base)

	makePart(
		model,
		"TableTop",
		Vector3.new(3.35, 0.22, 2.0),
		base * CFrame.new(0, 1.2, 0),
		LIGHT_WOOD,
		Enum.Material.WoodPlanks
	)
	for _, x in { -1.4, 1.4 } do
		for _, z in { -0.75, 0.75 } do
			makePart(
				model,
				"Leg",
				Vector3.new(0.16, 1.15, 0.16),
				base * CFrame.new(x, 0.58, z),
				WOOD,
				Enum.Material.Wood
			)
		end
	end

	makePart(
		model,
		"Teapot",
		Vector3.new(0.62, 0.5, 0.62),
		base * CFrame.new(-0.55, 1.55, 0),
		CREAM,
		Enum.Material.SmoothPlastic
	)
	makePart(
		model,
		"TeapotLid",
		Vector3.new(0.24, 0.12, 0.24),
		base * CFrame.new(-0.55, 1.86, 0),
		SAGE,
		Enum.Material.SmoothPlastic
	)
	makePart(
		model,
		"TeapotSpout",
		Vector3.new(0.34, 0.12, 0.12),
		base * CFrame.new(-0.2, 1.62, 0) * CFrame.Angles(0, 0, math.rad(-24)),
		CREAM,
		Enum.Material.SmoothPlastic
	)

	for index, x in { 0.55, 1.05 } do
		makePart(
			model,
			"Cup",
			Vector3.new(0.26, 0.2, 0.26),
			base * CFrame.new(x, 1.43, index == 1 and -0.25 or 0.3),
			CREAM,
			Enum.Material.SmoothPlastic
		)
	end
end

local function buildRug(model: Model, base: CFrame, _def: Types.FurnitureDef)
	makeRoot(model, base)

	local rug = makePart(
		model,
		"Rug",
		Vector3.new(3.7, 0.06, 3.5),
		base * CFrame.new(0, 0.04, 0),
		CREAM,
		Enum.Material.Fabric
	)
	rug.CastShadow = false

	for _, z in { -1.66, 1.66 } do
		local border = makePart(
			model,
			"RugBorder",
			Vector3.new(3.55, 0.075, 0.18),
			base * CFrame.new(0, 0.075, z),
			SAGE,
			Enum.Material.Fabric
		)
		border.CastShadow = false
	end

	for _, x in { -1.05, 0, 1.05 } do
		local stripe = makePart(
			model,
			"RugStripe",
			Vector3.new(0.16, 0.075, 3.1),
			base * CFrame.new(x, 0.075, 0),
			Color3.fromRGB(214, 185, 141),
			Enum.Material.Fabric
		)
		stripe.CastShadow = false
	end
end

local function buildHerbRack(model: Model, base: CFrame, _def: Types.FurnitureDef)
	makeRoot(model, base)

	for _, x in { -1.35, 1.35 } do
		makePart(
			model,
			"Post",
			Vector3.new(0.16, 2.15, 0.16),
			base * CFrame.new(x, 1.08, 0),
			WOOD,
			Enum.Material.Wood
		)
		makePart(
			model,
			"Foot",
			Vector3.new(0.16, 0.14, 1.25),
			base * CFrame.new(x, 0.07, 0),
			DARK_WOOD,
			Enum.Material.Wood
		)
	end

	makePart(
		model,
		"Crossbar",
		Vector3.new(2.95, 0.14, 0.14),
		base * CFrame.new(0, 2.0, 0),
		WOOD,
		Enum.Material.Wood
	)

	for index = -1, 1 do
		local x = index * 0.82
		makePart(
			model,
			"HerbString",
			Vector3.new(0.035, 0.34, 0.035),
			base * CFrame.new(x, 1.82, 0),
			DARK_WOOD,
			Enum.Material.Fabric
		)
		makePart(
			model,
			"HerbBundle",
			Vector3.new(0.38, 0.58, 0.3),
			base * CFrame.new(x, 1.34, 0),
			HERB,
			Enum.Material.Grass
		)
		makePart(
			model,
			"HerbTie",
			Vector3.new(0.42, 0.08, 0.34),
			base * CFrame.new(x, 1.61, 0),
			Color3.fromRGB(170, 142, 94),
			Enum.Material.Fabric
		)
	end
end

local function buildWindChime(model: Model, base: CFrame, _def: Types.FurnitureDef)
	makeRoot(model, base)
	makePart(model, "ChimePost", Vector3.new(0.25, 5.6, 0.25), base * CFrame.new(0, 2.8, 0), Color3.fromRGB(126, 98, 66), Enum.Material.Wood)
	makePart(model, "ChimeArm", Vector3.new(2.8, 0.22, 0.22), base * CFrame.new(0.9, 5.4, 0), Color3.fromRGB(126, 98, 66), Enum.Material.Wood)
	for index = 1, 4 do
		local offset = (index - 2.5) * 0.55
		local length = 1.5 + (index % 3) * 0.5
		makePart(
			model,
			"BambooTube",
			Vector3.new(0.22, length, 0.22),
			base * CFrame.new(0.55 + offset, 5.2 - length * 0.5, 0),
			Color3.fromRGB(176, 186, 142),
			Enum.Material.Wood
		)
	end
	makePart(model, "ChimeSail", Vector3.new(0.7, 0.9, 0.08), base * CFrame.new(1.9, 4.3, 0), Color3.fromRGB(238, 228, 205), Enum.Material.Fabric)
	makePart(model, "ChimeBase", Vector3.new(1.6, 0.35, 1.6), base * CFrame.new(0, 0.18, 0), Color3.fromRGB(142, 136, 124), Enum.Material.Rock)
end

local function buildKoiPond(model: Model, base: CFrame, _def: Types.FurnitureDef)
	makeRoot(model, base)
	-- Sized to fit a 2x2 cell footprint after the shared 1.35 visual scale.
	makePart(model, "PondRim", Vector3.new(6.0, 0.9, 6.0), base * CFrame.new(0, 0.45, 0), Color3.fromRGB(138, 134, 124), Enum.Material.Rock)
	local water = makePart(model, "PondWater", Vector3.new(5.2, 0.4, 5.2), base * CFrame.new(0, 0.8, 0), Color3.fromRGB(88, 152, 158), Enum.Material.Glass)
	water.Transparency = 0.25
	for index = 1, 3 do
		local angle = (index / 3) * math.pi * 2
		makePart(
			model,
			"LilyPad",
			Vector3.new(1.4, 0.08, 1.4),
			base * CFrame.new(math.cos(angle) * 1.45, 1.02, math.sin(angle) * 1.45),
			Color3.fromRGB(96, 142, 90),
			Enum.Material.LeafyGrass
		)
	end
	makePart(model, "KoiOrange", Vector3.new(0.9, 0.18, 0.32), base * CFrame.new(0.8, 1.0, 0.6) * CFrame.Angles(0, math.rad(25), 0), Color3.fromRGB(236, 140, 82), Enum.Material.SmoothPlastic)
	makePart(model, "KoiWhite", Vector3.new(0.8, 0.16, 0.3), base * CFrame.new(-1.0, 1.0, -0.8) * CFrame.Angles(0, math.rad(-40), 0), Color3.fromRGB(244, 240, 228), Enum.Material.SmoothPlastic)
end

local function buildBed(model: Model, base: CFrame, def: Types.FurnitureDef)
	makeRoot(model, base)

	-- Frame sized to fit a 2x3 footprint (6x9 studs) after the 1.35 scale.
	makePart(model, "BedFrame", Vector3.new(3.3, 0.55, 5.6), base * CFrame.new(0, 0.55, 0), WOOD, Enum.Material.WoodPlanks)
	makePart(model, "Headboard", Vector3.new(3.3, 2.0, 0.3), base * CFrame.new(0, 1.35, 2.75), DARK_WOOD, Enum.Material.Wood)
	makePart(model, "Footboard", Vector3.new(3.3, 1.0, 0.28), base * CFrame.new(0, 0.95, -2.75), DARK_WOOD, Enum.Material.Wood)
	makePart(model, "Mattress", Vector3.new(3.0, 0.5, 5.2), base * CFrame.new(0, 1.05, 0), CREAM, Enum.Material.Fabric)
	makePart(model, "Blanket", Vector3.new(3.15, 0.22, 3.4), base * CFrame.new(0, 1.32, -0.8), def.AccentColor, Enum.Material.Fabric)
	makePart(model, "BlanketFold", Vector3.new(3.15, 0.2, 0.7), base * CFrame.new(0, 1.38, 0.75), CREAM, Enum.Material.Fabric)
	for _, x in { -0.85, 0.85 } do
		makePart(model, "Pillow", Vector3.new(1.35, 0.35, 0.95), base * CFrame.new(x, 1.45, 2.05), Color3.fromRGB(250, 246, 238), Enum.Material.Fabric)
	end
	for _, x in { -1.45, 1.45 } do
		for _, z in { -2.5, 2.5 } do
			makePart(model, "BedLeg", Vector3.new(0.24, 0.35, 0.24), base * CFrame.new(x, 0.18, z), DARK_WOOD, Enum.Material.Wood)
		end
	end
end

local function buildCupboard(model: Model, base: CFrame, def: Types.FurnitureDef)
	makeRoot(model, base)

	-- Pantry cupboard for a 2x1 footprint: a tall body with twin front doors.
	makePart(model, "CupboardBody", Vector3.new(3.9, 3.3, 1.5), base * CFrame.new(0, 1.95, 0), def.AccentColor, Enum.Material.WoodPlanks)
	makePart(model, "CupboardTop", Vector3.new(4.2, 0.28, 1.75), base * CFrame.new(0, 3.72, 0), DARK_WOOD, Enum.Material.Wood)
	makePart(model, "CupboardPlinth", Vector3.new(4.1, 0.35, 1.65), base * CFrame.new(0, 0.2, 0), DARK_WOOD, Enum.Material.Wood)
	for _, x in { -0.98, 0.98 } do
		makePart(model, "CupboardDoor", Vector3.new(1.8, 2.7, 0.12), base * CFrame.new(x, 1.95, -0.82), LIGHT_WOOD, Enum.Material.Wood)
		makePart(model, "CupboardDoorPanel", Vector3.new(1.35, 1.9, 0.08), base * CFrame.new(x, 2.15, -0.9), WOOD, Enum.Material.WoodPlanks)
	end
	for _, x in { -0.18, 0.18 } do
		makePart(model, "CupboardKnob", Vector3.new(0.18, 0.18, 0.18), base * CFrame.new(x, 1.95, -1.0), CHARCOAL, Enum.Material.Metal)
	end
	-- A row of jars peeking on an open top shelf band.
	makePart(model, "CupboardShelfBand", Vector3.new(3.9, 0.14, 1.55), base * CFrame.new(0, 3.35, 0), DARK_WOOD, Enum.Material.Wood)
	for index, x in { -1.35, -0.45, 0.45, 1.35 } do
		makePart(
			model,
			"CupboardJar",
			Vector3.new(0.42, 0.5, 0.42),
			base * CFrame.new(x, 3.62, 0),
			if index % 2 == 0 then SAGE else CREAM,
			Enum.Material.SmoothPlastic
		)
	end
end

local function buildPainting(model: Model, base: CFrame, def: Types.FurnitureDef)
	makeRoot(model, base)

	-- Easel legs: two front legs splayed, one rear leg kicked back.
	for _, x in { -0.85, 0.85 } do
		makePart(model, "EaselLeg", Vector3.new(0.16, 3.1, 0.16), base * CFrame.new(x, 1.55, 0.15) * CFrame.Angles(math.rad(8), 0, 0), DARK_WOOD, Enum.Material.Wood)
	end
	makePart(model, "EaselBackLeg", Vector3.new(0.16, 2.9, 0.16), base * CFrame.new(0, 1.45, 0.85) * CFrame.Angles(math.rad(-32), 0, 0), DARK_WOOD, Enum.Material.Wood)
	makePart(model, "EaselTray", Vector3.new(2.2, 0.16, 0.5), base * CFrame.new(0, 0.95, -0.15), WOOD, Enum.Material.Wood)
	makePart(model, "EaselCrossbar", Vector3.new(1.9, 0.14, 0.14), base * CFrame.new(0, 2.6, 0.35), WOOD, Enum.Material.Wood)

	-- Framed canvas, tilted slightly back on the easel, facing -Z.
	local canvasCFrame = base * CFrame.new(0, 2.15, -0.1) * CFrame.Angles(math.rad(-8), 0, 0)
	makePart(model, "PaintingFrame", Vector3.new(2.3, 1.8, 0.14), canvasCFrame, def.AccentColor, Enum.Material.Wood)
	makePart(model, "PaintingCanvas", Vector3.new(2.0, 1.5, 0.1), canvasCFrame * CFrame.new(0, 0, -0.05), CREAM, Enum.Material.SmoothPlastic)
	-- A simple cove landscape painted on the canvas front.
	makePart(model, "PaintingSky", Vector3.new(1.9, 0.55, 0.06), canvasCFrame * CFrame.new(0, 0.45, -0.13), Color3.fromRGB(168, 198, 214), Enum.Material.SmoothPlastic)
	makePart(model, "PaintingSun", Vector3.new(0.34, 0.34, 0.07), canvasCFrame * CFrame.new(-0.6, 0.45, -0.17) * CFrame.Angles(0, 0, math.rad(45)), Color3.fromRGB(244, 196, 96), Enum.Material.SmoothPlastic)
	makePart(model, "PaintingMountain", Vector3.new(0.95, 0.95, 0.06), canvasCFrame * CFrame.new(0.35, 0.05, -0.15) * CFrame.Angles(0, 0, math.rad(45)), Color3.fromRGB(122, 128, 118), Enum.Material.SmoothPlastic)
	makePart(model, "PaintingSea", Vector3.new(1.9, 0.4, 0.06), canvasCFrame * CFrame.new(0, -0.5, -0.13), Color3.fromRGB(96, 150, 158), Enum.Material.SmoothPlastic)
	makePart(model, "PaintingHill", Vector3.new(1.1, 0.35, 0.06), canvasCFrame * CFrame.new(-0.4, -0.25, -0.16), HERB, Enum.Material.SmoothPlastic)
end

local function buildDiningTable(model: Model, base: CFrame, def: Types.FurnitureDef)
	makeRoot(model, base)

	-- Sized for a 3x2 footprint (9x6 studs) after the 1.35 scale.
	makePart(model, "DiningTop", Vector3.new(5.6, 0.28, 3.4), base * CFrame.new(0, 1.55, 0), def.AccentColor, Enum.Material.WoodPlanks)
	makePart(model, "DiningApron", Vector3.new(4.9, 0.35, 2.7), base * CFrame.new(0, 1.25, 0), WOOD, Enum.Material.Wood)
	for _, x in { -2.45, 2.45 } do
		for _, z in { -1.35, 1.35 } do
			makePart(model, "DiningLeg", Vector3.new(0.3, 1.45, 0.3), base * CFrame.new(x, 0.72, z), DARK_WOOD, Enum.Material.Wood)
		end
	end
	-- Place settings: plates and mugs at four seats.
	for _, x in { -1.7, 1.7 } do
		for _, z in { -1.05, 1.05 } do
			local side = if z < 0 then -1 else 1
			makePart(model, "Plate", Vector3.new(0.85, 0.08, 0.85), base * CFrame.new(x, 1.73, z) * CFrame.Angles(0, math.rad(45), 0), CREAM, Enum.Material.SmoothPlastic)
			makePart(model, "Mug", Vector3.new(0.3, 0.32, 0.3), base * CFrame.new(x + 0.65, 1.85, z + side * 0.25), SAGE, Enum.Material.SmoothPlastic)
		end
	end
	-- Centrepiece bowl with fruit.
	makePart(model, "FruitBowl", Vector3.new(1.15, 0.3, 1.15), base * CFrame.new(0, 1.82, 0) * CFrame.Angles(0, math.rad(45), 0), DARK_WOOD, Enum.Material.Wood)
	for index, offset in { Vector3.new(-0.25, 2.02, -0.15), Vector3.new(0.22, 2.02, 0.18), Vector3.new(0, 2.12, 0) } do
		makePart(
			model,
			"Fruit",
			Vector3.new(0.34, 0.34, 0.34),
			base * CFrame.new(offset.X, offset.Y, offset.Z) * CFrame.Angles(0, math.rad(45), 0),
			if index == 2 then HERB else EMBER,
			Enum.Material.SmoothPlastic
		)
	end
end

function FurnitureModels.build(itemId: string): Model?
	local def = FurnitureConfig.get(itemId)
	if not def then
		return nil
	end

	local model = Instance.new("Model")
	model.Name = `Furniture_{itemId}`
	model:SetAttribute("ItemId", itemId)

	if itemId == "furn_campfire" then
		buildCampfire(model, CFrame.new(), def)
	elseif itemId == "furn_lantern" then
		buildLantern(model, CFrame.new(), def)
	elseif itemId == "furn_chair" then
		buildChair(model, CFrame.new(), def)
	elseif itemId == "furn_tea_table" then
		buildTeaTable(model, CFrame.new(), def)
	elseif itemId == "furn_rug" then
		buildRug(model, CFrame.new(), def)
	elseif itemId == "furn_herb_rack" then
		buildHerbRack(model, CFrame.new(), def)
	elseif itemId == "furn_wind_chime" then
		buildWindChime(model, CFrame.new(), def)
	elseif itemId == "furn_koi_pond" then
		buildKoiPond(model, CFrame.new(), def)
	elseif itemId == "furn_bed" then
		buildBed(model, CFrame.new(), def)
	elseif itemId == "furn_cupboard" then
		buildCupboard(model, CFrame.new(), def)
	elseif itemId == "furn_painting" then
		buildPainting(model, CFrame.new(), def)
	elseif itemId == "furn_dining_table" then
		buildDiningTable(model, CFrame.new(), def)
	else
		model:Destroy()
		return nil
	end

	model:ScaleTo(FURNITURE_VISUAL_SCALE)
	return model
end

return FurnitureModels
