--!strict
-- Ocean builder: tiled region-tinted sea, stepped seabed, beach dressing,
-- pier + boat dock, buoy line, landmarks, reef, kelp, ambient life props,
-- shoreline signage, and night-registered lamps. Purely cosmetic/static;
-- gameplay authority lives in BoatService and FishingService.

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local OceanConfig = require(Config:WaitForChild("OceanConfig"))
local BoatConfig = require(Config:WaitForChild("BoatConfig"))
local EnvironmentConfig = require(Config:WaitForChild("EnvironmentConfig"))
local TreeModels = require(Shared:WaitForChild("Models"):WaitForChild("TreeModels"))
local EnvironmentService = require(script.Parent.EnvironmentService)

export type OceanBuildInfo = {
	BaseY: number,
	WaterY: number,
	PartCount: number,
	RegionCount: number,
	LandmarkCount: number,
	LampCount: number,
	Summary: string,
}

type PartOpts = {
	Shape: Enum.PartType?,
	CanCollide: boolean?,
	CanQuery: boolean?,
	CanTouch: boolean?,
	Transparency: number?,
	CastShadow: boolean?,
	Reflectance: number?,
	Tag: string?,
	Group: string?,
	ColorOverride: boolean?,
}

type PointSpec = { X: number, Z: number }

local CREAM = Color3.fromRGB(247, 241, 228)
local SAND = Color3.fromRGB(226, 208, 172)
local WET_SAND = Color3.fromRGB(198, 178, 140)
local WOOD = Color3.fromRGB(156, 119, 84)
local WOOD_DARK = Color3.fromRGB(122, 91, 62)
local WOOD_TRIM = Color3.fromRGB(176, 139, 98)
local STONE = Color3.fromRGB(136, 133, 122)
local METAL = Color3.fromRGB(72, 68, 60)
local FOAM = Color3.fromRGB(235, 246, 244)
local CORAL_COLORS = {
	Color3.fromRGB(232, 138, 128),
	Color3.fromRGB(240, 176, 120),
	Color3.fromRGB(172, 140, 218),
	Color3.fromRGB(112, 190, 184),
	Color3.fromRGB(238, 222, 186),
	Color3.fromRGB(214, 112, 142),
}

local partCount = 0
local lampCount = 0
local baseY = 0
local waterY = OceanConfig.WaterTopOffset
local palmRng = Random.new(20261206)

local OceanBuilder = {}

local function makeWaterColor(x: number, z: number): Color3
	local depthT = math.clamp((-OceanConfig.WaterlineZ - z) / 480, 0, 1)
	local shallow = Color3.fromRGB(96, 190, 192)
	local mid = Color3.fromRGB(54, 142, 168)
	local deep = Color3.fromRGB(26, 74, 118)
	local color: Color3
	if depthT < 0.45 then
		color = shallow:Lerp(mid, depthT / 0.45)
	else
		color = mid:Lerp(deep, (depthT - 0.45) / 0.55)
	end
	if OceanConfig.isInReef(x, z) then
		color = color:Lerp(Color3.fromRGB(84, 186, 174), 0.25)
	elseif z <= OceanConfig.TrenchZ then
		color = deep:Lerp(Color3.fromRGB(16, 44, 84), math.clamp((-430 - z) / 200, 0, 1))
	end
	return color
end

local function addPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	opts: PartOpts?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	local o: PartOpts = opts or {}
	p.CanCollide = o.CanCollide == true
	p.CanTouch = o.CanTouch == true
	p.CanQuery = o.CanQuery == true
	p.Material = material
	p.Color = color
	p.Transparency = if o.Transparency ~= nil then o.Transparency :: number else 0
	p.Reflectance = if o.Reflectance ~= nil then o.Reflectance :: number else 0
	p.CastShadow = o.CastShadow == true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if o.Shape ~= nil then
		p.Shape = o.Shape :: Enum.PartType
	end
	if o.Tag ~= nil then
		CollectionService:AddTag(p, o.Tag :: string)
	end
	if o.Group ~= nil then
		p.CollisionGroup = o.Group :: string
	elseif o.CanCollide == true then
		-- Solid ocean props (pier, dock, islands, rocks, wreck, lamps) live in
		-- BoatWorld: characters still collide with them, and boats collide with
		-- them, but boats never collide with Default-group characters.
		p.CollisionGroup = "BoatWorld"
	end
	p.Parent = parent
	partCount += 1
	return p
end

local function addWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	opts: PartOpts?
): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	local o: PartOpts = opts or {}
	p.CanCollide = o.CanCollide == true
	p.CanTouch = o.CanTouch == true
	p.CanQuery = o.CanQuery == true
	p.Material = material
	p.Color = color
	p.Transparency = if o.Transparency ~= nil then o.Transparency :: number else 0
	p.CastShadow = o.CastShadow == true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if o.Tag ~= nil then
		CollectionService:AddTag(p, o.Tag :: string)
	end
	if o.Group ~= nil then
		p.CollisionGroup = o.Group :: string
	elseif o.CanCollide == true then
		p.CollisionGroup = "BoatWorld"
	end
	p.Parent = parent
	partCount += 1
	return p
end

function OceanBuilder.setupCollisionGroups()
	pcall(function()
		for _, name in { "Boat", "BoatBarrier", "BoatWorld" } do
			if not PhysicsService:IsCollisionGroupRegistered(name) then
				PhysicsService:RegisterCollisionGroup(name)
			end
		end
		-- Boats collide with solid ocean geometry, the boat-only shore barrier,
		-- and other boats, but never with Default (characters walk through
		-- boats and wade freely). BoatBarrier never touches characters.
		PhysicsService:CollisionGroupSetCollidable("Boat", "BoatWorld", true)
		PhysicsService:CollisionGroupSetCollidable("Boat", "BoatBarrier", true)
		PhysicsService:CollisionGroupSetCollidable("Boat", "Boat", true)
		PhysicsService:CollisionGroupSetCollidable("Boat", "Default", false)
		PhysicsService:CollisionGroupSetCollidable("BoatWorld", "Default", true)
		PhysicsService:CollisionGroupSetCollidable("BoatWorld", "BoatBarrier", false)
		PhysicsService:CollisionGroupSetCollidable("BoatBarrier", "Default", false)
		PhysicsService:CollisionGroupSetCollidable("BoatBarrier", "BoatBarrier", false)
	end)
end

local function ensureFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function rockRngAngle(x: number, z: number): number
	return math.abs(math.sin(x * 12.9898 + z * 78.233)) * math.pi * 2
end

-- Ground helpers -----------------------------------------------------------

local function beachTopAt(x: number, z: number): number
	if x >= -150 and x <= 230 and z >= -163 and z <= -95 then
		return baseY + 0.6
	end
	if x >= -230 and x <= -150 and z >= -163 and z <= -130 then
		return baseY + 0.6
	end
	if x >= -22 and x <= -14 and z >= -246 and z <= -226 then
		return waterY + 0.35
	end
	if x >= -6 and x <= 6 and z >= -252 and z <= -154 then
		return baseY + OceanConfig.PierDeckTopOffset
	end
	if x >= -16 and x <= 16 and z >= -260 and z <= -250 then
		return baseY + OceanConfig.PierDeckTopOffset
	end
	return baseY
end

-- Signs --------------------------------------------------------------------

local function buildSignBoard(
	parent: Instance,
	name: string,
	x: number,
	z: number,
	bottomY: number,
	boardCenterY: number,
	yawDeg: number,
	width: number,
	boardHeight: number,
	title: string,
	subtitle: string?,
	lineSize: number?,
	glyphBoat: boolean?
): Part
	local boardTop = boardCenterY + boardHeight * 0.5
	local postTop = boardTop + 0.55
	local postHeight = math.max(1, postTop - bottomY)
	addPart(
		parent,
		name .. "_Post",
		Vector3.new(0.42, postHeight, 0.42),
		CFrame.new(x, bottomY + postHeight * 0.5, z),
		WOOD_DARK,
		Enum.Material.Wood,
		{ CanCollide = false, CanQuery = false }
	)
	local board = addPart(
		parent,
		name .. "_Board",
		Vector3.new(width, boardHeight, 0.3),
		CFrame.new(x, boardCenterY, z) * CFrame.Angles(0, math.rad(yawDeg), 0),
		WOOD,
		Enum.Material.WoodPlanks,
		{ CanCollide = false, CanQuery = false }
	)

	local function addFace(offsetZ: number, face: Enum.NormalId, panelName: string, guiName: string)
		local panel = addPart(
			parent,
			panelName,
			Vector3.new(width - 0.35, boardHeight - 0.22, 0.08),
			CFrame.new(x, boardCenterY, z)
				* CFrame.Angles(0, math.rad(yawDeg), 0)
				* CFrame.new(0, 0, offsetZ),
			CREAM,
			Enum.Material.SmoothPlastic,
			{ CanCollide = false, CanQuery = false }
		)
		local canvasW = math.max(420, math.floor((width - 0.35) * 120))
		local canvasH = math.max(150, math.floor((boardHeight - 0.22) * 120))
		local surface = Instance.new("SurfaceGui")
		surface.Name = guiName
		surface.Adornee = panel
		surface.Face = face
		surface.LightInfluence = 0
		surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		surface.CanvasSize = Vector2.new(canvasW, canvasH)
		surface.Parent = panel

		local textLeft = if glyphBoat then math.floor(canvasW * 0.34) else 0
		local titleLabel = Instance.new("TextLabel")
		titleLabel.BackgroundTransparency = 1
		titleLabel.Font = Enum.Font.GothamBold
		titleLabel.Text = title
		titleLabel.TextColor3 = Color3.fromRGB(58, 56, 50)
		titleLabel.TextWrapped = true
		titleLabel.TextScaled = true
		titleLabel.Position = UDim2.fromOffset(textLeft + 16, 10)
		titleLabel.Size = UDim2.new(1, -(textLeft + 32), if subtitle then 0.58 else 0.86, if subtitle then -14 else -20)
		titleLabel.TextXAlignment = Enum.TextXAlignment.Center
		titleLabel.TextYAlignment = Enum.TextYAlignment.Center
		titleLabel.Parent = surface

		if subtitle then
			local sub = Instance.new("TextLabel")
			sub.BackgroundTransparency = 1
			sub.Font = Enum.Font.GothamMedium
			sub.Text = subtitle
			sub.TextColor3 = Color3.fromRGB(110, 100, 84)
			sub.TextScaled = true
			sub.TextWrapped = true
			sub.Position = UDim2.new(0, textLeft + 16, 1, -math.floor(canvasH * 0.32))
			sub.Size = UDim2.new(1, -(textLeft + 32), 0, math.floor(canvasH * 0.24))
			sub.TextXAlignment = Enum.TextXAlignment.Center
			sub.TextYAlignment = Enum.TextYAlignment.Center
			sub.Parent = surface
		end

		if glyphBoat then
			local icon = Instance.new("Frame")
			icon.BackgroundTransparency = 1
			icon.Position = UDim2.fromOffset(18, 16)
			icon.Size = UDim2.fromOffset(textLeft - 36, canvasH - 32)
			icon.Parent = surface
			local hull = Instance.new("Frame")
			hull.BackgroundColor3 = Color3.fromRGB(58, 56, 50)
			hull.BorderSizePixel = 0
			hull.AnchorPoint = Vector2.new(0.5, 0.5)
			hull.Position = UDim2.fromScale(0.5, 0.68)
			hull.Size = UDim2.fromScale(0.82, 0.17)
			hull.Parent = icon
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.4, 0)
			corner.Parent = hull
			local mast = Instance.new("Frame")
			mast.BackgroundColor3 = Color3.fromRGB(58, 56, 50)
			mast.BorderSizePixel = 0
			mast.AnchorPoint = Vector2.new(0.5, 1)
			mast.Position = UDim2.fromScale(0.5, 0.6)
			mast.Size = UDim2.fromScale(0.05, 0.46)
			mast.Parent = icon
			local sail = Instance.new("Frame")
			sail.BackgroundColor3 = Color3.fromRGB(195, 158, 72)
			sail.BorderSizePixel = 0
			sail.AnchorPoint = Vector2.new(0, 1)
			sail.Position = UDim2.fromScale(0.52, 0.58)
			sail.Size = UDim2.fromScale(0.3, 0.34)
			sail.Parent = icon
			local sailCorner = Instance.new("UICorner")
			sailCorner.CornerRadius = UDim.new(0, 4)
			sailCorner.Parent = sail
		end
	end
	local frontZ = -(0.3 * 0.5 + 0.05)
	local backZ = 0.3 * 0.5 + 0.05
	addFace(frontZ, Enum.NormalId.Front, name .. "_Panel", name .. "_Text")
	addFace(backZ, Enum.NormalId.Back, name .. "_PanelBack", name .. "_TextBack")
	return board
end

-- Lamps --------------------------------------------------------------------

local function addNightLamp(parent: Instance, x: number, groundY: number, z: number, name: string?): BasePart
	local model = Instance.new("Model")
	model.Name = name or "OceanLamp"
	addPart(model, "LampBase", Vector3.new(1.15, 0.24, 1.15), CFrame.new(x, groundY + 0.12, z), STONE, Enum.Material.Slate, { CanCollide = true, CanQuery = false })
	addPart(model, "LampPost", Vector3.new(0.28, 3.3, 0.28), CFrame.new(x, groundY + 1.9, z), WOOD_DARK, Enum.Material.WoodPlanks, { CanCollide = true, CanQuery = false })
	addPart(model, "LampTray", Vector3.new(0.74, 0.1, 0.74), CFrame.new(x, groundY + 3.2, z), METAL, Enum.Material.Metal, {})
	addPart(model, "LampCap", Vector3.new(0.9, 0.12, 0.9), CFrame.new(x, groundY + 3.76, z), METAL, Enum.Material.Metal, {})
	local glass = addPart(
		model,
		"LampGlass",
		Vector3.new(0.62, 0.62, 0.62),
		CFrame.new(x, groundY + 3.51, z),
		EnvironmentConfig.LampOffColor,
		Enum.Material.SmoothPlastic,
		{}
	)
	for _, offset in { Vector3.new(-0.39, 0, 0), Vector3.new(0.39, 0, 0), Vector3.new(0, 0, -0.39), Vector3.new(0, 0, 0.39) } do
		addPart(
			model,
			"LampCage",
			Vector3.new(0.05, 0.74, 0.05),
			CFrame.new(x + offset.X, groundY + 3.51, z + offset.Z),
			METAL,
			Enum.Material.Metal,
			{}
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
	EnvironmentService.registerNightLamp(glass, light)
	lampCount += 1
	model.PrimaryPart = glass
	model.Parent = parent
	return glass
end

-- Water + seabed -----------------------------------------------------------

local function buildWater(parent: Folder)
	local waterFolder = ensureFolder(parent, "Water")
	local cols = 20
	local rows = 10
	local cellX = (OceanConfig.SeaBounds.MaxX - OceanConfig.SeaBounds.MinX) / cols
	local cellZ = (OceanConfig.SeaBounds.MaxZ - OceanConfig.SeaBounds.MinZ) / rows
	for col = 0, cols - 1 do
		local cx = OceanConfig.SeaBounds.MinX + (col + 0.5) * cellX
		for row = 0, rows - 1 do
			local cz = OceanConfig.SeaBounds.MinZ + (row + 0.5) * cellZ
			local region = OceanConfig.getRegion(cx, cz + 0.01)
			local part = addPart(
				waterFolder,
				`SeaWater_{col}_{row}`,
				Vector3.new(cellX, 0.3, cellZ),
				CFrame.new(cx, baseY + 0.3, cz),
				makeWaterColor(cx, cz),
				Enum.Material.SmoothPlastic,
				{
					Transparency = 0.3,
					Reflectance = 0.03,
					CanQuery = true,
					CastShadow = false,
				}
			)
			part:SetAttribute("FishingRegion", region)
			CollectionService:AddTag(part, "FishingZone")
		end
	end
	waterFolder:SetAttribute("TileCount", cols * rows)

	-- Horizon sheets sit just under the playable slabs so the sea continues
	-- visually to the fog without creating extra fishable water.
	local horizonColor = Color3.fromRGB(28, 78, 112)
	addPart(
		waterFolder,
		"SeaHorizon",
		Vector3.new(3200, 0.2, 1400),
		CFrame.new(0, baseY + 0.35, -2061),
		horizonColor,
		Enum.Material.SmoothPlastic,
		{ Transparency = 0.32, CanQuery = false, CastShadow = false }
	)
	for _, side in { -1, 1 } do
		addPart(
			waterFolder,
			"SeaHorizonSide",
			Vector3.new(1000, 0.2, 498),
			CFrame.new(side * 1100, baseY + 0.35, -412),
			horizonColor,
			Enum.Material.SmoothPlastic,
			{ Transparency = 0.32, CanQuery = false, CastShadow = false }
		)
	end
end

local function buildSeabed(parent: Folder)
	local seabed = ensureFolder(parent, "Seabed")
	-- Stepped shelves sit just above the baseplate top so the tinted water
	-- reveals them: pale sand shallows, mid teal, reef shelf, deep blue, dark
	-- trench. All non-collidable; characters stand on the flat baseplate.
	addPart(seabed, "ShallowSandShelf", Vector3.new(1420, 0.12, 64), CFrame.new(0, baseY + 0.15, -195), Color3.fromRGB(188, 182, 144), Enum.Material.SmoothPlastic, {})
	addPart(seabed, "MidShelf", Vector3.new(1420, 0.12, 206), CFrame.new(0, baseY + 0.1, -327), Color3.fromRGB(58, 118, 136), Enum.Material.SmoothPlastic, {})
	addPart(seabed, "ReefTerrace", Vector3.new(104, 0.12, 104), CFrame.new(OceanConfig.ReefCenter.X, baseY + 0.2, OceanConfig.ReefCenter.Z), Color3.fromRGB(142, 156, 142), Enum.Material.SmoothPlastic, {})
	-- Deep shelf runs from the trench lip to the far edge of the playable sea;
	-- the darker trench shelf starts at z = -520 and continues under the horizon.
	addPart(seabed, "DeepShelf", Vector3.new(1420, 0.12, 112), CFrame.new(0, baseY + 0.07, -484), Color3.fromRGB(22, 58, 82), Enum.Material.SmoothPlastic, {})
	addPart(seabed, "TrenchShelf", Vector3.new(1420, 0.12, 190), CFrame.new(0, baseY + 0.03, -625), Color3.fromRGB(14, 38, 58), Enum.Material.SmoothPlastic, {})
	addPart(seabed, "HorizonSeabed", Vector3.new(3200, 0.1, 1400), CFrame.new(0, baseY + 0.015, -2061), Color3.fromRGB(16, 44, 68), Enum.Material.SmoothPlastic, {})
	-- Keep the side horizon sheets bedded, but never extend the seabed inland
	-- over the meadow or beneath the dry beach (the old slab reached z = -90).
	for _, side in { -1, 1 } do
		addPart(
			seabed,
			"HorizonSeabedSide",
			Vector3.new(1000, 0.1, 498),
			CFrame.new(side * 1100, baseY + 0.015, -412),
			Color3.fromRGB(16, 44, 68),
			Enum.Material.SmoothPlastic,
			{}
		)
	end
	for _, island in OceanConfig.Islands do
		addPart(
			seabed,
			"IslandShoal",
			Vector3.new(island.Radius * 2.6, 0.14, island.Radius * 2.6),
			CFrame.new(island.X, baseY + 0.2, island.Z) * CFrame.Angles(0, math.rad(island.X * 0.3), 0),
			Color3.fromRGB(196, 186, 144),
			Enum.Material.SmoothPlastic,
			{}
		)
	end
	addPart(
		seabed,
		"LighthouseShoal",
		Vector3.new(66, 0.14, 66),
		CFrame.new(OceanConfig.Lighthouse.X, baseY + 0.2, OceanConfig.Lighthouse.Z),
		Color3.fromRGB(104, 116, 118),
		Enum.Material.Slate,
		{}
	)
end

-- Shoreline, beach, dressing ------------------------------------------------

local function buildBeachDressing(parent: Folder)
	local coastRng = Random.new(20261206)
	local function shell(x: number, z: number)
		local gy = beachTopAt(x, z)
		addPart(
			parent,
			"BeachShell",
			Vector3.new(coastRng:NextNumber(0.6, 1.1), 0.3, coastRng:NextNumber(0.5, 0.9)),
			CFrame.new(x, gy + 0.15, z) * CFrame.Angles(0, coastRng:NextNumber(0, math.pi * 2), 0),
			if coastRng:NextNumber() < 0.5 then Color3.fromRGB(238, 224, 202) else Color3.fromRGB(246, 238, 222),
			Enum.Material.SmoothPlastic,
			{}
		)
	end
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
		{ x = -16, z = -158 },
		{ x = 24, z = -158 },
	} do
		shell(point.x, point.z)
	end

	local function driftwood(x: number, z: number, yaw: number, length: number)
		local gy = beachTopAt(x, z)
		local base = CFrame.new(x, gy + 0.36, z) * CFrame.Angles(0, math.rad(yaw), math.rad(3))
		addPart(parent, "DriftwoodLog", Vector3.new(length, 0.7, 0.7), base, Color3.fromRGB(172, 148, 116), Enum.Material.Wood, {})
		addPart(
			parent,
			"DriftwoodStub",
			Vector3.new(0.26, 0.26, 1.5),
			base * CFrame.new(length * 0.18, 0.18, 0.45) * CFrame.Angles(math.rad(-16), math.rad(38), 0),
			Color3.fromRGB(150, 126, 96),
			Enum.Material.Wood,
			{}
		)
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
		driftwood(point.x, point.z, point.yaw, point.length)
	end

	local function boulder(x: number, z: number, size: number)
		local gy = beachTopAt(x, z)
		addPart(
			parent,
			"BeachBoulder",
			Vector3.new(size, size * 0.62, size * 0.88),
			CFrame.new(x, gy + size * 0.28, z) * CFrame.Angles(0, coastRng:NextNumber(0, math.pi * 2), coastRng:NextNumber(-0.08, 0.08)),
			Color3.fromRGB(132, 130, 120),
			Enum.Material.Slate,
			{ CanCollide = true, CanQuery = false }
		)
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
		boulder(point.x, point.z, point.size)
	end

	local function beachMat(x: number, z: number, yaw: number)
		local gy = beachTopAt(x, z)
		local base = CFrame.new(x, gy + 0.05, z) * CFrame.Angles(0, math.rad(yaw), 0)
		addPart(parent, "BeachMat", Vector3.new(7, 0.08, 4.2), base, Color3.fromRGB(238, 228, 205), Enum.Material.Fabric, {})
		addPart(parent, "BeachMatTrim", Vector3.new(7.2, 0.05, 4.4), base * CFrame.new(0, -0.02, 0), Color3.fromRGB(196, 150, 110), Enum.Material.Fabric, {})
		addPart(parent, "UmbrellaPole", Vector3.new(0.18, 6, 0.18), base * CFrame.new(2.1, 3, 0), WOOD_DARK, Enum.Material.Wood, {})
		local canopy = base * CFrame.new(2.1, 5.9, 0) * CFrame.Angles(0, 0, math.rad(90))
		addPart(parent, "UmbrellaCanopy", Vector3.new(0.16, 6.4, 6.4), canopy, Color3.fromRGB(238, 228, 205), Enum.Material.Fabric, { Shape = Enum.PartType.Cylinder })
		addPart(parent, "UmbrellaCap", Vector3.new(0.16, 3.2, 3.2), canopy * CFrame.new(0.14, 0, 0), Color3.fromRGB(226, 208, 172), Enum.Material.Fabric, { Shape = Enum.PartType.Cylinder })
	end
	beachMat(-132, -150, 12)
	beachMat(128, -150, -18)

	for _, point in {
		{ x = -124, z = -152 },
		{ x = 136, z = -152 },
		{ x = -200, z = -148 },
		{ x = 200, z = -148 },
	} do
		addNightLamp(parent, point.x, beachTopAt(point.x, point.z), point.z, "BeachLantern")
	end

	-- Palms and scrub in the same friendly arrangement as the old coast.
	local palmPoints: { PointSpec } = {
		{ X = -100, Z = -120 },
		{ X = -128, Z = -108 },
		{ X = -142, Z = -128 },
		{ X = -176, Z = -134 },
		{ X = -204, Z = -136 },
		{ X = -220, Z = -148 },
		{ X = -120, Z = -142 },
		{ X = -148, Z = -146 },
		{ X = -72, Z = -140 },
		{ X = -44, Z = -146 },
		{ X = -28, Z = -136 },
		{ X = 36, Z = -120 },
		{ X = 66, Z = -128 },
		{ X = 100, Z = -120 },
		{ X = 120, Z = -120 },
		{ X = 150, Z = -120 },
		{ X = 174, Z = -120 },
		{ X = 198, Z = -118 },
		{ X = 220, Z = -122 },
		{ X = 48, Z = -146 },
		{ X = 92, Z = -140 },
		{ X = 140, Z = -146 },
		{ X = 188, Z = -142 },
		{ X = 212, Z = -148 },
	}
	for _, point in palmPoints do
		TreeModels.spawn(parent, Vector3.new(point.X, beachTopAt(point.X, point.Z), point.Z), palmRng, "palm")
	end

	local scrub: { { X: number, Z: number, Kind: TreeModels.TreeKind } } = {
		{ X = -88, Z = -108, Kind = "bush" },
		{ X = -92, Z = -128, Kind = "fern" },
		{ X = -112, Z = -132, Kind = "bush" },
		{ X = -136, Z = -126, Kind = "fern" },
		{ X = -164, Z = -142, Kind = "bush" },
		{ X = -188, Z = -150, Kind = "fern" },
		{ X = -216, Z = -152, Kind = "bush" },
		{ X = -72, Z = -126, Kind = "fern" },
		{ X = -36, Z = -128, Kind = "bush" },
		{ X = -16, Z = -152, Kind = "fern" },
		{ X = 12, Z = -146, Kind = "bush" },
		{ X = 36, Z = -132, Kind = "fern" },
		{ X = 72, Z = -134, Kind = "bush" },
		{ X = 96, Z = -126, Kind = "fern" },
		{ X = 120, Z = -136, Kind = "bush" },
		{ X = 144, Z = -128, Kind = "fern" },
		{ X = 168, Z = -136, Kind = "bush" },
		{ X = 192, Z = -128, Kind = "fern" },
		{ X = 216, Z = -132, Kind = "bush" },
		{ X = -108, Z = -152, Kind = "fern" },
		{ X = -52, Z = -154, Kind = "bush" },
		{ X = 60, Z = -154, Kind = "fern" },
		{ X = 108, Z = -150, Kind = "bush" },
		{ X = 156, Z = -154, Kind = "fern" },
		{ X = 204, Z = -154, Kind = "bush" },
	}
	for _, point in scrub do
		TreeModels.spawn(parent, Vector3.new(point.X, beachTopAt(point.X, point.Z), point.Z), palmRng, point.Kind)
	end
end

local function buildShoreline(parent: Folder)
	addPart(parent, "Beach", Vector3.new(380, 0.6, 68), CFrame.new(40, baseY + 0.3, -129), SAND, Enum.Material.SmoothPlastic, { CanCollide = true, CanQuery = true, CastShadow = true, Tag = "OceanWalkable" })
	addPart(parent, "BeachWest", Vector3.new(80, 0.6, 33), CFrame.new(-190, baseY + 0.3, -146.5), SAND, Enum.Material.SmoothPlastic, { CanCollide = true, CanQuery = true, Tag = "OceanWalkable" })
	addPart(parent, "WetSand", Vector3.new(460, 0.03, 9), CFrame.new(0, baseY + 0.615, -158.5), WET_SAND, Enum.Material.SmoothPlastic, { Tag = "OceanWalkable" })

	-- Foam + breaker anchors (direct children of CoastalShore so the wave
	-- controller still finds them by name).
	local foam = addPart(parent, "ShoreFoam", Vector3.new(460, 0.025, 2.2), CFrame.new(0, waterY + 0.21, OceanConfig.WaterlineZ - 2.4), FOAM, Enum.Material.SmoothPlastic, { Transparency = 0.55 })
	foam:SetAttribute("WaveBaseX", foam.Position.X)
	foam:SetAttribute("WaveBaseZ", foam.Position.Z)
	foam:SetAttribute("WaveBaseY", foam.Position.Y)
	foam:SetAttribute("WaveBaseTransparency", foam.Transparency)
	local foamInset = addPart(parent, "ShoreFoamInset", Vector3.new(460, 0.03, 1.0), CFrame.new(0, waterY + 0.22, OceanConfig.WaterlineZ - 1.0), Color3.fromRGB(245, 251, 248), Enum.Material.SmoothPlastic, { Transparency = 0.76 })
	foamInset:SetAttribute("WaveBaseX", foamInset.Position.X)
	foamInset:SetAttribute("WaveBaseY", foamInset.Position.Y)
	foamInset:SetAttribute("WaveBaseZ", foamInset.Position.Z)

	local waveRng = Random.new(20261216)
	local waveIndex = 0
	for row = 0, 1 do
		for x = -216, 216, 12 do
			waveIndex += 1
			local breaker = addPart(
				parent,
				"ShoreWave",
				Vector3.new(8.5, 0.08, 0.55),
				CFrame.new(x + waveRng:NextNumber(-1.2, 1.2), waterY - 0.01, OceanConfig.WaterlineZ - 8 - row * 8 - waveRng:NextNumber(0, 4)),
				Color3.fromRGB(224, 242, 246),
				Enum.Material.SmoothPlastic,
				{ Transparency = 0.84 }
			)
			breaker:SetAttribute("WavePhase", (waveIndex % 7) / 7 + row * 0.11)
			breaker:SetAttribute("WaveSpeed", waveRng:NextNumber(0.85, 1.2))
			breaker:SetAttribute("WaveTravel", waveRng:NextNumber(5, 9))
			breaker:SetAttribute("WaveBaseX", breaker.Position.X)
			breaker:SetAttribute("WaveBaseY", breaker.Position.Y)
			breaker:SetAttribute("WaveBaseZ", breaker.Position.Z)
		end
	end

	local rippleIndex = 0
	for pass = 1, 4 do
		for x = -210, 210, 30 do
			rippleIndex += 1
			local rippleYaw = waveRng:NextNumber(-0.18, 0.18)
			local rippleCFrame = CFrame.new(
				x + waveRng:NextNumber(-5, 5),
				waterY - 0.015,
				OceanConfig.WaterlineZ - 28 - pass * 25 - waveRng:NextNumber(0, 8)
			) * CFrame.Angles(0, rippleYaw, 0)
			local ripple = addPart(
				parent,
				"SeaRipple",
				Vector3.new(5.5, 0.015, 0.22),
				rippleCFrame,
				Color3.fromRGB(198, 229, 234),
				Enum.Material.SmoothPlastic,
				{ Transparency = 0.9 }
			)
			ripple:SetAttribute("RipplePhase", (rippleIndex % 11) / 11)
			ripple:SetAttribute("RippleSpeed", waveRng:NextNumber(0.7, 1.15))
			ripple:SetAttribute("RippleTravel", waveRng:NextNumber(8, 16))
			ripple:SetAttribute("RippleBaseX", rippleCFrame.Position.X)
			ripple:SetAttribute("RippleBaseY", rippleCFrame.Position.Y)
			ripple:SetAttribute("RippleBaseZ", rippleCFrame.Position.Z)
			ripple:SetAttribute("RippleYaw", rippleYaw)
		end
	end

	local shoreDeco = ensureFolder(parent, "ShorelineDetail")
	-- Two low sandbars in the shallows.
	addPart(shoreDeco, "SandbarWest", Vector3.new(46, 0.5, 10), CFrame.new(-70, baseY + 0.32, -202) * CFrame.Angles(0, math.rad(8), 0), Color3.fromRGB(214, 198, 156), Enum.Material.SmoothPlastic, {})
	addPart(shoreDeco, "SandbarEast", Vector3.new(38, 0.5, 9), CFrame.new(95, baseY + 0.32, -212) * CFrame.Angles(0, math.rad(-12), 0), Color3.fromRGB(214, 198, 156), Enum.Material.SmoothPlastic, {})

	-- Tide pools with little rock rings on the dry sand.
	for _, pool in {
		{ X = -140, Z = -110 },
		{ X = -54, Z = -146 },
		{ X = 84, Z = -122 },
		{ X = 214, Z = -128 },
	} do
		local gy = beachTopAt(pool.X, pool.Z)
		addPart(shoreDeco, "TidePoolWater", Vector3.new(3.4, 0.08, 2.6), CFrame.new(pool.X, gy + 0.05, pool.Z), Color3.fromRGB(116, 184, 190), Enum.Material.SmoothPlastic, { Transparency = 0.25, Tag = "TidePool" })
		for _, rockOffset in { Vector3.new(-1.9, 0, 0.2), Vector3.new(1.8, 0, -0.4), Vector3.new(0.3, 0, 1.5), Vector3.new(-0.6, 0, -1.4) } do
			addPart(
				shoreDeco,
				"TidePoolRock",
				Vector3.new(1.0, 0.55, 0.8),
				CFrame.new(pool.X + rockOffset.X, gy + 0.24, pool.Z + rockOffset.Z) * CFrame.Angles(0, rockRngAngle(pool.X + rockOffset.X, pool.Z + rockOffset.Z), 0),
				Color3.fromRGB(128, 124, 114),
				Enum.Material.Slate,
				{}
			)
		end
	end

	buildBeachDressing(parent)
end


-- Pier + boat dock ----------------------------------------------------------

local function buildPier(parent: Folder)
	local pier = ensureFolder(parent, "Pier")
	local deckY = baseY + OceanConfig.PierDeckYOffset
	local deckTop = baseY + OceanConfig.PierDeckTopOffset
	addPart(
		pier,
		"PierDeck",
		Vector3.new(12, 0.4, 96),
		CFrame.new(0, deckY, -202),
		WOOD,
		Enum.Material.WoodPlanks,
		{ CanCollide = true, CanQuery = true, CastShadow = true, Tag = "OceanWalkable" }
	)
	addPart(
		pier,
		"PierHeadDeck",
		Vector3.new(32, 0.4, 10),
		CFrame.new(0, deckY, -255),
		WOOD,
		Enum.Material.WoodPlanks,
		{ CanCollide = true, CanQuery = true, CastShadow = true, Tag = "OceanWalkable" }
	)
	-- Floating finger dock beside the boat slip.
	-- Keep the floating finger low in the water (slightly submerged) so it
	-- reads as a floating dock rather than a slab hovering above the swell.
	addPart(
		pier,
		"BoatSlipFinger",
		OceanConfig.SlipFingerSize,
		CFrame.new(OceanConfig.SlipFingerCenter.X, waterY + 0.02, OceanConfig.SlipFingerCenter.Z),
		WOOD_TRIM,
		Enum.Material.WoodPlanks,
		{ CanCollide = true, CanQuery = true, Tag = "OceanWalkable" }
	)
	-- Short gangway linking the pier deck to the floating slip finger.
	addPart(
		pier,
		"BoatSlipGangway",
		Vector3.new(2.6, 0.2, 8.6),
		CFrame.lookAt(Vector3.new(-6.2, deckTop - 0.1, -238), Vector3.new(-14.0, waterY + 0.2, -238)) * CFrame.new(0, -0.1, 0),
		WOOD_TRIM,
		Enum.Material.WoodPlanks,
		{ CanCollide = true, CanQuery = true, Tag = "OceanWalkable" }
	)
	-- Cleats sit on the floating deck top, not floating above it.
	addPart(pier, "BoatSlipFingerCleat", Vector3.new(0.5, 0.6, 0.5), CFrame.new(-15.0, waterY + 0.42, -228), METAL, Enum.Material.Metal, { CanCollide = false })
	addPart(pier, "BoatSlipFingerCleat2", Vector3.new(0.5, 0.6, 0.5), CFrame.new(-15.0, waterY + 0.42, -244), METAL, Enum.Material.Metal, { CanCollide = false })

	-- Pier posts down both sides of the walkway and around the slip.
	for z = -158, -250, -14 do
		for _, x in { -5.95, 5.95 } do
			addPart(
				pier,
				"PierPost",
				Vector3.new(0.6, 4.2, 0.6),
				CFrame.new(x, baseY + 0.1, z),
				WOOD_DARK,
				Enum.Material.Wood,
				{ CanCollide = true, CanQuery = false }
			)
		end
	end
	for _, post in {
		Vector3.new(-16.2, -252),
		Vector3.new(-16.2, -260),
		Vector3.new(16.2, -252),
		Vector3.new(16.2, -260),
		Vector3.new(-22.2, -226),
		Vector3.new(-22.2, -246),
		Vector3.new(-13.8, -226),
		Vector3.new(-13.8, -246),
	} do
		local postHeight = 5.4
		addPart(
			pier,
			"MooringPost",
			Vector3.new(0.65, postHeight, 0.65),
			CFrame.new(post.X, baseY + postHeight * 0.5 - 1.4, post.Y),
			WOOD_DARK,
			Enum.Material.Wood,
			{ CanCollide = true, CanQuery = false }
		)
		addPart(
			pier,
			"MooringCap",
			Vector3.new(0.85, 0.22, 0.85),
			CFrame.new(post.X, baseY + postHeight - 1.4, post.Y),
			CREAM,
			Enum.Material.SmoothPlastic,
			{}
		)
	end
	-- Rope arcs from the slip posts toward the boat berth.
	for _, rope in {
		{ From = Vector3.new(-22.2, waterY + 0.45, -226), To = Vector3.new(-26.0, waterY + 0.42, -233) },
		{ From = Vector3.new(-22.2, waterY + 0.45, -246), To = Vector3.new(-26.0, waterY + 0.42, -239) },
	} do
		local mid = (rope.From + rope.To) * 0.5
		local delta = rope.To - rope.From
		local cf = CFrame.lookAt(mid, rope.To) * CFrame.Angles(0, math.rad(90), 0)
		addPart(pier, "MooringRope", Vector3.new(delta.Magnitude, 0.12, 0.12), cf, Color3.fromRGB(198, 174, 133), Enum.Material.Fabric, { Shape = Enum.PartType.Cylinder })
		-- Small mooring float at the loose end so the line never ends in mid-air.
		local float = addPart(pier, "MooringFloat", Vector3.new(0.9, 0.55, 0.9), CFrame.new(rope.To.X, waterY + 0.16, rope.To.Z), CREAM, Enum.Material.SmoothPlastic, { Tag = "BobbingFloat" })
		float:SetAttribute("BobPhase", rope.To.Z * 0.21)
		float:SetAttribute("BobBaseY", float.Position.Y)
	end

	-- Railings on the main walkway; the west rail splits around the slip
	-- gangway opening (z -239.5..-236.5) so the floating finger is walk-through.
	addPart(pier, "PierRailEast", Vector3.new(0.22, 0.8, 98), CFrame.new(6.1, baseY + 1.65, -203), WOOD_TRIM, Enum.Material.Wood, { CanCollide = true, CanQuery = false })
	addPart(pier, "PierRailWestNorth", Vector3.new(0.22, 0.8, 82.8), CFrame.new(-6.1, baseY + 1.65, -195.4), WOOD_TRIM, Enum.Material.Wood, { CanCollide = true, CanQuery = false })
	addPart(pier, "PierRailWestSouth", Vector3.new(0.22, 0.8, 12.8), CFrame.new(-6.1, baseY + 1.65, -245.6), WOOD_TRIM, Enum.Material.Wood, { CanCollide = true, CanQuery = false })
	-- Low head rails around the T-head corners, leaving the west slip open.
	addPart(pier, "PierHeadRailSouth", Vector3.new(32, 0.8, 0.22), CFrame.new(0, baseY + 1.65, -260.1), WOOD_TRIM, Enum.Material.Wood, { CanCollide = true, CanQuery = false })
	addPart(pier, "PierHeadRailEast", Vector3.new(0.22, 0.8, 10), CFrame.new(16.1, baseY + 1.65, -255), WOOD_TRIM, Enum.Material.Wood, { CanCollide = true, CanQuery = false })
	addPart(pier, "PierHeadRailWestFront", Vector3.new(0.22, 0.8, 6), CFrame.new(-16.1, baseY + 1.65, -257), WOOD_TRIM, Enum.Material.Wood, { CanCollide = true, CanQuery = false })

	-- Decorative plank seams on the head and finger.
	for i = 0, 4 do
		addPart(
			pier,
			"PierHeadSeam",
			Vector3.new(31.4, 0.03, 0.18),
			CFrame.new(0, deckTop + 0.02, -258 + i * 1.8),
			Color3.fromRGB(132, 98, 68),
			Enum.Material.Wood,
			{}
		)
	end

	-- Benches on the pier / head.
	local function bench(x: number, z: number, yawDeg: number)
		local cf = CFrame.new(x, deckTop, z) * CFrame.Angles(0, math.rad(yawDeg), 0)
		addPart(pier, "PierBenchSeat", Vector3.new(4.4, 0.22, 1.3), cf * CFrame.new(0, 1.05, 0), WOOD_TRIM, Enum.Material.WoodPlanks, { CanCollide = true, CanQuery = false })
		addPart(pier, "PierBenchBack", Vector3.new(4.4, 1.15, 0.2), cf * CFrame.new(0, 1.72, 0.55), WOOD_TRIM, Enum.Material.WoodPlanks, { CanCollide = true, CanQuery = false })
		addPart(pier, "PierBenchLegA", Vector3.new(0.28, 1.0, 1.2), cf * CFrame.new(-1.7, 0.5, 0), WOOD_DARK, Enum.Material.Wood, { CanCollide = true, CanQuery = false })
		addPart(pier, "PierBenchLegB", Vector3.new(0.28, 1.0, 1.2), cf * CFrame.new(1.7, 0.5, 0), WOOD_DARK, Enum.Material.Wood, { CanCollide = true, CanQuery = false })
	end
	bench(-10.5, -250.5, 20)
	bench(11.0, -258.6, 180)
	bench(4.6, -212, 90)

	-- Fish-cleaning counter (decorative) on the east side of the head.
	local counter = CFrame.new(9.5, deckTop, -253.6)
	addPart(pier, "CleaningCounterTop", Vector3.new(5.2, 0.22, 1.9), counter * CFrame.new(0, 1.12, 0), Color3.fromRGB(202, 190, 164), Enum.Material.SmoothPlastic, { CanCollide = true, CanQuery = false })
	addPart(pier, "CleaningCounterBody", Vector3.new(4.8, 0.95, 1.6), counter * CFrame.new(0, 0.55, 0), WOOD_DARK, Enum.Material.WoodPlanks, { CanCollide = true, CanQuery = false })
	addPart(pier, "CleaningBoard", Vector3.new(2.2, 0.12, 1.1), counter * CFrame.new(-0.6, 1.28, 0), Color3.fromRGB(232, 220, 196), Enum.Material.SmoothPlastic, {})
	addPart(pier, "CleaningKnife", Vector3.new(1.0, 0.06, 0.16), counter * CFrame.new(1.5, 1.28, 0.2), Color3.fromRGB(188, 190, 194), Enum.Material.Metal, {})
	addPart(pier, "CleaningBucket", Vector3.new(0.9, 0.9, 0.9), CFrame.new(12.8, deckTop + 0.45, -255.4), Color3.fromRGB(126, 150, 162), Enum.Material.SmoothPlastic, {})

	-- Lanterns: promenade row, pier row, and T-head corners.
	for x = -120, -24, 24 do
		addNightLamp(pier, x, beachTopAt(x, -112), -112, "PromenadeLamp")
	end
	for x = 24, 144, 24 do
		addNightLamp(pier, x, beachTopAt(x, -112), -112, "PromenadeLamp")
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
		addNightLamp(pier, point.x, beachTopAt(point.x, point.z), point.z, "PromenadeLamp")
	end
	for _, z in { -166, -188, -210, -232, -249 } do
		addNightLamp(pier, -5.25, deckTop, z, "PierLamp")
		addNightLamp(pier, 5.25, deckTop, z, "PierLamp")
	end
	addNightLamp(pier, -15.0, deckTop, -254.5, "DockLamp")
	addNightLamp(pier, 15.0, deckTop, -258.5, "DockLamp")

	-- Dock sign with boat glyph + prompt anchor.
	local dockBoard = buildSignBoard(
		pier,
		"DockSign",
		OceanConfig.DockSignPosition.X,
		OceanConfig.DockSignPosition.Z,
		deckTop,
		deckTop + 6.6,
		180,
		7.6,
		2.7,
		"BOAT DOCK",
		"RENTALS · ROWBOATS",
		nil,
		true
	)
	CollectionService:AddTag(dockBoard, "BoatDockBoard")
	local promptAnchor = addPart(
		pier,
		"DockPromptAnchor",
		Vector3.new(0.6, 0.6, 0.6),
		CFrame.new(3.8, deckTop + 2.4, -254.6),
		CREAM,
		Enum.Material.SmoothPlastic,
		{ Transparency = 1, CanCollide = false, CanQuery = false }
	)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "OpenBoatDock"
	prompt.ActionText = "Boat Dock"
	prompt.ObjectText = "Boat Rental"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = BoatConfig.DockPromptRadius
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = promptAnchor
	CollectionService:AddTag(prompt, "BoatDockPrompt")
end

-- Buoy line, shoreline signs, buoys, channel markers -------------------------

local function buildBuoyLine(parent: Folder)
	local buoys = ensureFolder(parent, "Buoys")
	local z = OceanConfig.BuoyLineZ
	local xs: { number } = {}
	for x = -220, 220, 20 do
		table.insert(xs, x)
	end
	local signX = { -180, -80, 40, 140 }
	for i, x in xs do
		if not table.find(signX, x) then
			-- Short post rising from the shallow shelf.
			addPart(
				buoys,
				"BuoyLinePost",
				Vector3.new(0.5, 3.4, 0.5),
				CFrame.new(x, baseY + 0.6, z),
				WOOD_DARK,
				Enum.Material.Wood,
				{ CanCollide = false, CanQuery = false }
			)
			addPart(
				buoys,
				"BuoyLinePostCap",
				Vector3.new(0.8, 0.24, 0.8),
				CFrame.new(x, baseY + 2.4, z),
				CREAM,
				Enum.Material.SmoothPlastic,
				{}
			)
		end
		if i < #xs then
			local nextX = xs[i + 1]
			local midX = (x + nextX) * 0.5
			-- Shorter rope segments between two floats.
			for _, frac in { 0.28, 0.72 } do
				local fx = x + (nextX - x) * frac
				local float = addPart(
					buoys,
					"BuoyLineFloat",
					Vector3.new(1.5, 0.8, 1.5),
					CFrame.new(fx, waterY + 0.25, z) * CFrame.Angles(0, math.rad(45), 0),
					if frac < 0.5 then Color3.fromRGB(232, 150, 120) else CREAM,
					Enum.Material.SmoothPlastic,
					{ Tag = "BobbingFloat" }
				)
				float:SetAttribute("BobPhase", (fx * 0.12) % (math.pi * 2))
				float:SetAttribute("BobBaseY", float.Position.Y)
			end
			addPart(
				buoys,
				"BuoyLineRope",
				Vector3.new(20.0, 0.1, 0.1),
				CFrame.new(midX, waterY + 0.12, z),
				Color3.fromRGB(188, 168, 126),
				Enum.Material.Fabric,
				{ CastShadow = false }
			)
		end
	end

	-- Timber shoreline boards read from the beach and from the water.
	for _, sx in signX do
		buildSignBoard(
			buoys,
			"ShallowsEndSign",
			sx,
			z - 0.8,
			baseY - 1.2,
			baseY + 3.7,
			180,
			8.6,
			2.5,
			"SHALLOWS END HERE · BOATS ONLY BEYOND",
			"Rent a boat at the Pier Dock",
			0.95,
			false
		)
	end

	-- Outer floating buoys (bob gently, purely visual).
	local outerBuoys = {
		{ X = -160, Z = -292, C = Color3.fromRGB(232, 150, 120) },
		{ X = 212, Z = -318, C = Color3.fromRGB(232, 150, 120) },
		{ X = -66, Z = -486, C = Color3.fromRGB(232, 190, 96) },
		{ X = 394, Z = -452, C = Color3.fromRGB(232, 190, 96) },
		{ X = -498, Z = -520, C = Color3.fromRGB(232, 150, 120) },
		{ X = 34, Z = -592, C = Color3.fromRGB(232, 190, 96) },
		{ X = 472, Z = -576, C = Color3.fromRGB(150, 196, 190) },
		{ X = -350, Z = -592, C = Color3.fromRGB(150, 196, 190) },
	}
	for index, spec in outerBuoys do
		local model = Instance.new("Model")
		model.Name = "FloatingBuoy"
		local body = addPart(
			model,
			"BuoyBody",
			Vector3.new(1.5, 1.1, 1.5),
			CFrame.new(spec.X, waterY + 0.32, spec.Z),
			spec.C,
			Enum.Material.SmoothPlastic,
			{}
		)
		model:SetAttribute("BobPhase", index * 0.8)
		model:SetAttribute("BobAmp", 0.14)
		CollectionService:AddTag(model, "BobbingBuoy")
		addPart(model, "BuoyPole", Vector3.new(0.22, 1.9, 0.22), CFrame.new(spec.X, waterY + 1.7, spec.Z), WOOD_DARK, Enum.Material.Wood, {})
		addPart(model, "BuoyLamp", Vector3.new(0.36, 0.36, 0.36), CFrame.new(spec.X, waterY + 2.72, spec.Z), Color3.fromRGB(255, 228, 164), Enum.Material.Neon, { Transparency = 0.15 })
		model.PrimaryPart = body
		model.Parent = buoys
	end

	-- Channel markers guide boats clear of rocks around the lighthouse, reef,
	-- and wreck. Red on the left, green-sage on the right.
	local function channelMarker(x: number, z: number, color: Color3, yaw: number)
		local model = Instance.new("Model")
		model.Name = "ChannelMarker"
		addPart(model, "MarkerBase", Vector3.new(1.6, 0.5, 1.6), CFrame.new(x, waterY + 0.05, z), STONE, Enum.Material.Slate, {})
		addPart(model, "MarkerPole", Vector3.new(0.3, 4.4, 0.3), CFrame.new(x, waterY + 2.1, z), WOOD_DARK, Enum.Material.Wood, {})
		addPart(model, "MarkerFlag", Vector3.new(1.5, 1.1, 0.16), CFrame.new(x + math.cos(yaw) * 0.72, waterY + 4.0, z - math.sin(yaw) * 0.72) * CFrame.Angles(0, yaw, 0), color, Enum.Material.Fabric, {})
		model.PrimaryPart = model:FindFirstChild("MarkerPole") :: BasePart
		model.Parent = buoys
	end
	local function ringMarkers(cx: number, cz: number, radius: number, count: number)
		for i = 0, count - 1 do
			local angle = (i / count) * math.pi * 2 + 0.4
			local x = cx + math.cos(angle) * radius
			local z = cz + math.sin(angle) * radius
			channelMarker(x, z, if i % 2 == 0 then Color3.fromRGB(208, 106, 92) else Color3.fromRGB(116, 168, 132), angle + math.pi * 0.5)
		end
	end
	ringMarkers(OceanConfig.Lighthouse.X, OceanConfig.Lighthouse.Z, 32, 4)
	ringMarkers(OceanConfig.ReefCenter.X, OceanConfig.ReefCenter.Z, OceanConfig.ReefRadius + 12, 4)
	ringMarkers(OceanConfig.Shipwreck.X, OceanConfig.Shipwreck.Z, 26, 2)
	ringMarkers(OceanConfig.Islands[1].X, OceanConfig.Islands[1].Z, OceanConfig.Islands[1].Radius + 11, 2)
	ringMarkers(OceanConfig.Islands[2].X, OceanConfig.Islands[2].Z, OceanConfig.Islands[2].Radius + 10, 2)
end

-- Landmarks ----------------------------------------------------------------

local function buildLighthouse(parent: Folder)
	local landmarks = ensureFolder(parent, "Landmarks")
	local lh = OceanConfig.Lighthouse
	local model = Instance.new("Model")
	model.Name = "LighthouseIslet"
	local rockRng = Random.new(10101)
	local isletBaseY = baseY + 1.5
	-- Angular low-poly rocky islet.
	for i = 0, 7 do
		local angle = i * math.pi * 0.25 + 0.2
		local radius = if i % 2 == 0 then 12 else 16
		local sx = rockRng:NextNumber(9, 13)
		local sy = rockRng:NextNumber(7, 11)
		local sz = rockRng:NextNumber(8, 12)
		addPart(
			model,
			"LighthouseRock",
			Vector3.new(sx, sy, sz),
			CFrame.new(lh.X + math.cos(angle) * radius * 0.55, isletBaseY - sy * 0.5 + 0.2, lh.Z + math.sin(angle) * radius * 0.55)
				* CFrame.Angles(rockRng:NextNumber(-0.08, 0.08), rockRng:NextNumber(0, math.pi * 2), rockRng:NextNumber(-0.08, 0.08)),
			Color3.fromRGB(118, 118, 118),
			Enum.Material.Slate,
			{ CanCollide = true, CanQuery = false }
		)
	end
	-- Flat walkable top pad (a small landing if a boat pulls alongside).
	addPart(model, "LighthousePad", Vector3.new(15, 1.0, 15), CFrame.new(lh.X, isletBaseY + 0.1, lh.Z) * CFrame.Angles(0, math.rad(16), 0), Color3.fromRGB(156, 152, 140), Enum.Material.Slate, { CanCollide = true, CanQuery = true, Tag = "OceanWalkable" })

	-- Tapered blocky tower, alternating slight yaw for a rounded read.
	local towerBaseY = isletBaseY + 0.6
	local sectionH = 4.0
	local sizes = { 7.4, 6.8, 6.2, 5.7, 5.2, 4.8 }
	for i, width in sizes do
		local y = towerBaseY + (i - 0.5) * sectionH
		local band = if i % 2 == 0 then Color3.fromRGB(238, 230, 212) else Color3.fromRGB(196, 94, 78)
		addPart(
			model,
			"LighthouseTower",
			Vector3.new(width, sectionH, width),
			CFrame.new(lh.X, y, lh.Z) * CFrame.Angles(0, math.rad(i * 10), 0),
			band,
			Enum.Material.SmoothPlastic,
			{ CanCollide = true, CanQuery = true }
		)
	end
	local topY = towerBaseY + #sizes * sectionH
	addPart(model, "LighthouseGallery", Vector3.new(6.6, 0.5, 6.6), CFrame.new(lh.X, topY + 0.2, lh.Z), Color3.fromRGB(72, 68, 60), Enum.Material.Metal, { CanCollide = true, CanQuery = false })
	addPart(model, "LighthouseDoor", Vector3.new(1.8, 3.0, 0.35), CFrame.new(lh.X, towerBaseY + 1.5, lh.Z + 3.72), Color3.fromRGB(84, 58, 40), Enum.Material.Wood, {})

	local glass = addPart(
		model,
		"LighthouseLampGlass",
		Vector3.new(3.2, 3.0, 3.2),
		CFrame.new(lh.X, topY + 1.95, lh.Z),
		EnvironmentConfig.LampOffColor,
		Enum.Material.SmoothPlastic,
		{}
	)
	addPart(model, "LighthouseLampCap", Vector3.new(4.2, 0.5, 4.2), CFrame.new(lh.X, topY + 3.72, lh.Z), Color3.fromRGB(72, 68, 60), Enum.Material.Metal, {})
	addWedge(model, "LighthouseRoof", Vector3.new(4.8, 2.2, 4.8), CFrame.new(lh.X, topY + 4.8, lh.Z), Color3.fromRGB(176, 84, 70), Enum.Material.SmoothPlastic, {})
	-- Sweeping beam part parented at the lamp height; rotated by the client at night.
	local beam = addPart(
		model,
		"LighthouseBeam",
		Vector3.new(54, 0.7, 2.2),
		CFrame.new(lh.X + 25, topY + 1.95, lh.Z),
		Color3.fromRGB(255, 232, 168),
		Enum.Material.Neon,
		{ Transparency = 0.88, Tag = "RotatingBeam" }
	)
	beam:SetAttribute("PivotX", lh.X)
	beam:SetAttribute("PivotY", topY + 1.95)
	beam:SetAttribute("PivotZ", lh.Z)
	beam:SetAttribute("BeamLength", 54)

	local light = Instance.new("PointLight")
	light.Name = "LighthouseGlow"
	light.Color = Color3.fromRGB(255, 224, 160)
	light.Brightness = 4.2
	light.Range = 46
	light.Shadows = false
	light.Enabled = false
	light.Parent = glass
	EnvironmentService.registerNightLamp(glass, light)
	lampCount += 1
	model.PrimaryPart = glass
	model.Parent = landmarks
end

local function buildIsland(parent: Folder, index: number, spec: { Name: string, X: number, Z: number, Radius: number, Height: number })
	local landmarks = parent:FindFirstChild("Landmarks")
	if not landmarks or not landmarks:IsA("Folder") then
		return
	end
	local model = Instance.new("Model")
	model.Name = "FishingIsland_" .. spec.Name
	local rng = Random.new(20000 + index * 97)
	local topY = baseY + spec.Height
	for i = 0, 6 do
		local angle = i * math.pi * 2 / 7 + 0.3
		local dist = spec.Radius * (if i % 2 == 0 then 0.48 else 0.62)
		local sx = rng:NextNumber(spec.Radius * 0.55, spec.Radius * 0.8)
		local sy = rng:NextNumber(5, 8)
		local sz = rng:NextNumber(spec.Radius * 0.5, spec.Radius * 0.78)
		addPart(
			model,
			"IslandRock",
			Vector3.new(sx, sy, sz),
			CFrame.new(spec.X + math.cos(angle) * dist, topY - sy * 0.5 + 0.1, spec.Z + math.sin(angle) * dist)
				* CFrame.Angles(rng:NextNumber(-0.06, 0.06), rng:NextNumber(0, math.pi * 2), rng:NextNumber(-0.06, 0.06)),
			Color3.fromRGB(126, 122, 110),
			Enum.Material.Slate,
			{ CanCollide = true, CanQuery = false }
		)
	end
	local padSize = spec.Radius * 1.15
	addPart(
		model,
		"IslandTop",
		Vector3.new(padSize, 0.6, padSize),
		CFrame.new(spec.X, topY + 0.08, spec.Z) * CFrame.Angles(0, math.rad(12 * index), 0),
		Color3.fromRGB(206, 190, 150),
		Enum.Material.SmoothPlastic,
		{ CanCollide = true, CanQuery = true, Tag = "OceanWalkable" }
	)

	-- Palms around the island top.
	local palmCount = if index == 1 then 3 else 2
	for p = 0, palmCount - 1 do
		local angle = p * math.pi * 2 / palmCount + index
		local px = spec.X + math.cos(angle) * (spec.Radius * 0.52)
		local pz = spec.Z + math.sin(angle) * (spec.Radius * 0.52)
		TreeModels.spawn(model, Vector3.new(px, topY + 0.35, pz), palmRng, "palm")
	end

	-- Small open-sided thatch hut.
	local hutX = spec.X - spec.Radius * 0.28
	local hutZ = spec.Z + spec.Radius * 0.22
	local hutYaw = math.rad(24 + index * 38)
	local hutBase = CFrame.new(hutX, topY + 0.35, hutZ) * CFrame.Angles(0, hutYaw, 0)
	addPart(model, "HutFloor", Vector3.new(6.2, 0.35, 5.2), hutBase * CFrame.new(0, 0.18, 0), WOOD_TRIM, Enum.Material.WoodPlanks, { CanCollide = true, CanQuery = true, Tag = "OceanWalkable" })
	for _, corner in { Vector3.new(-2.8, 0, -2.3), Vector3.new(2.8, 0, -2.3), Vector3.new(-2.8, 0, 2.3), Vector3.new(2.8, 0, 2.3) } do
		addPart(model, "HutPost", Vector3.new(0.32, 3.2, 0.32), hutBase * CFrame.new(corner.X, 1.9, corner.Z), WOOD_DARK, Enum.Material.Wood, { CanCollide = true, CanQuery = false })
	end
	addPart(model, "HutBackWall", Vector3.new(5.8, 2.7, 0.25), hutBase * CFrame.new(0, 1.7, -2.25), Color3.fromRGB(176, 150, 110), Enum.Material.WoodPlanks, { CanCollide = true, CanQuery = false })
	addPart(model, "HutSideWall", Vector3.new(0.25, 2.7, 4.6), hutBase * CFrame.new(-2.78, 1.7, 0), Color3.fromRGB(166, 140, 102), Enum.Material.WoodPlanks, { CanCollide = true, CanQuery = false })
	addPart(model, "HutRoof", Vector3.new(7.2, 0.5, 6.4), hutBase * CFrame.new(0, 3.65, 0) * CFrame.Angles(0, 0, math.rad(4)), Color3.fromRGB(196, 170, 112), Enum.Material.Fabric, { CanCollide = true, CanQuery = false })
	addWedge(model, "HutRoofRidge", Vector3.new(7.2, 1.5, 6.4), hutBase * CFrame.new(0, 4.55, 0), Color3.fromRGB(176, 150, 98), Enum.Material.Fabric, {})
	addPart(model, "HutCrate", Vector3.new(1.4, 1.3, 1.4), hutBase * CFrame.new(1.8, 1.05, -1.4), WOOD, Enum.Material.Wood, {})
	addPart(model, "HutLantern", Vector3.new(0.5, 0.65, 0.5), hutBase * CFrame.new(0, 3.1, 0), Color3.fromRGB(255, 224, 160), Enum.Material.Neon, { Transparency = 0.1 })
	model.PrimaryPart = model:FindFirstChild("IslandTop") :: BasePart
	model.Parent = landmarks
end

local function buildShipwreck(parent: Folder)
	local landmarks = ensureFolder(parent, "Landmarks")
	local wreck = OceanConfig.Shipwreck
	local model = Instance.new("Model")
	model.Name = "Shipwreck"
	local base = CFrame.new(wreck.X, baseY - 0.4, wreck.Z) * CFrame.Angles(0, math.rad(28), math.rad(-11))
	local hullColor = Color3.fromRGB(96, 74, 54)
	-- Broken hull ribs and planks.
	for i = 0, 5 do
		local z = -8 + i * 3.2
		local segLen = 3.25
		local width = 7.0 - math.abs(i - 2.5) * 0.55
		addPart(model, "WreckKeel", Vector3.new(width, 0.9, segLen), base * CFrame.new(0, 0.5, z), hullColor, Enum.Material.WoodPlanks, { CanCollide = true, CanQuery = false })
		addPart(model, "WreckRib", Vector3.new(0.55, 4.4 - i * 0.3, 0.7), base * CFrame.new(-width * 0.46, 2.1, z) * CFrame.Angles(0, 0, math.rad(16)), hullColor, Enum.Material.Wood, { CanCollide = true, CanQuery = false })
		if i ~= 4 then
			addPart(model, "WreckRibB", Vector3.new(0.55, 4.0 - i * 0.3, 0.7), base * CFrame.new(width * 0.46, 1.9, z) * CFrame.Angles(0, 0, math.rad(-16)), hullColor, Enum.Material.Wood, { CanCollide = true, CanQuery = false })
		end
	end
	addPart(model, "WreckBow", Vector3.new(8.4, 3.8, 3.2), base * CFrame.new(0, 1.8, -10.2) * CFrame.Angles(math.rad(18), 0, 0), Color3.fromRGB(108, 84, 62), Enum.Material.WoodPlanks, { CanCollide = true, CanQuery = false })
	addWedge(model, "WreckBowTip", Vector3.new(8.4, 3.6, 5.0), base * CFrame.new(0, 2.2, -13.2) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(96, 76, 56), Enum.Material.WoodPlanks, {})
	addPart(model, "WreckMast", Vector3.new(0.7, 17, 0.7), base * CFrame.new(0.2, 6.5, 1.2) * CFrame.Angles(0, 0, math.rad(12)), WOOD_DARK, Enum.Material.Wood, { CanCollide = true, CanQuery = false })
	addPart(model, "WreckMastBroken", Vector3.new(0.5, 2.6, 0.5), base * CFrame.new(-4.6, 1.6, -4.2) * CFrame.Angles(math.rad(70), 0, math.rad(12)), WOOD_DARK, Enum.Material.Wood, {})
	addPart(model, "WreckSail", Vector3.new(0.15, 5.2, 6.4), base * CFrame.new(1.1, 6.3, 1.3) * CFrame.Angles(0, 0, math.rad(12)), Color3.fromRGB(206, 196, 172), Enum.Material.Fabric, { Transparency = 0.25 })
	addPart(model, "WreckSpar", Vector3.new(0.3, 0.3, 7.2), base * CFrame.new(1.5, 9.1, 1.3) * CFrame.Angles(0, math.rad(14), math.rad(12)), WOOD_DARK, Enum.Material.Wood, {})
	for i = 0, 4 do
		local angle = i * 1.3 + 0.4
		addPart(
			model,
			"WreckDebris",
			Vector3.new(1.8, 0.4, 0.7),
			CFrame.new(wreck.X + math.cos(angle) * (12 + i), waterY + 0.16, wreck.Z + math.sin(angle) * (10 + i * 0.6)) * CFrame.Angles(0, angle * 1.7, math.rad(4)),
			Color3.fromRGB(116, 90, 64),
			Enum.Material.Wood,
			{}
		)
	end
	model.PrimaryPart = model:FindFirstChild("WreckBow") :: BasePart
	model.Parent = landmarks
end

local function buildReef(parent: Folder)
	local reef = ensureFolder(parent, "Reef")
	local rng = Random.new(30303)
	local center = OceanConfig.ReefCenter
	-- Rock base pieces.
	for i = 0, 7 do
		local angle = i * math.pi * 2 / 8 + 0.3
		local dist = 18 + (i % 3) * 10
		addPart(
			reef,
			"ReefRock",
			Vector3.new(rng:NextNumber(5, 9), rng:NextNumber(2.4, 4.2), rng:NextNumber(4.5, 8)),
			CFrame.new(center.X + math.cos(angle) * dist, baseY - 0.2, center.Z + math.sin(angle) * dist)
				* CFrame.Angles(rng:NextNumber(-0.1, 0.1), rng:NextNumber(0, math.pi * 2), rng:NextNumber(-0.1, 0.1)),
			Color3.fromRGB(112, 122, 118),
			Enum.Material.Slate,
			{ CanCollide = true, CanQuery = false }
		)
	end
	-- Coral clusters: stacked coloured blocks and branch fingers.
	local clusters = 12
	for cluster = 1, clusters do
		local angle = (cluster / clusters) * math.pi * 2 + rng:NextNumber(-0.18, 0.18)
		local dist = rng:NextNumber(10, 44)
		local cx = center.X + math.cos(angle) * dist
		local cz = center.Z + math.sin(angle) * dist
		local baseColor = CORAL_COLORS[rng:NextInteger(1, #CORAL_COLORS)]
		local floorY = baseY - 0.15
		local pieces = rng:NextInteger(4, 6)
		local topY = floorY
		local topX, topZ = cx, cz
		for piece = 1, pieces do
			local width = rng:NextNumber(1.0, 2.2)
			local height = rng:NextNumber(0.6, 1.7) * (if piece == 1 then 1.1 else 0.75)
			local ox = if piece == 1 then 0 else rng:NextNumber(-2.4, 2.4)
			local oz = if piece == 1 then 0 else rng:NextNumber(-2.4, 2.4)
			local color = baseColor:Lerp(CORAL_COLORS[rng:NextInteger(1, #CORAL_COLORS)], rng:NextNumber(0.05, 0.4))
			addPart(
				reef,
				"CoralBranch",
				Vector3.new(width, height, width),
				CFrame.new(cx + ox, floorY + height * 0.5, cz + oz)
					* CFrame.Angles(rng:NextNumber(-0.22, 0.22), rng:NextNumber(0, math.pi * 2), rng:NextNumber(-0.22, 0.22)),
				color,
				Enum.Material.SmoothPlastic,
				{ Tag = "ReefCoral", CastShadow = false }
			)
			if floorY + height > topY then
				topY = floorY + height
				topX = cx + ox
				topZ = cz + oz
			end
		end
		if cluster % 3 == 0 then
			addPart(
				reef,
				"CoralGlowTip",
				Vector3.new(0.7, 0.7, 0.7),
				CFrame.new(topX, topY + 0.3, topZ),
				Color3.fromRGB(150, 236, 224),
				Enum.Material.Neon,
				{ Transparency = 0.15, Tag = "PlanktonSpeck" }
			)
		end
	end
	-- A few starfish / shells on the reef shelf.
	for i = 1, 6 do
		local angle = i * 1.1
		local dist = 8 + i * 5
		addPart(
			reef,
			"ReefStar",
			Vector3.new(0.9, 0.14, 0.9),
			CFrame.new(center.X + math.cos(angle) * dist, baseY + 0.3, center.Z + math.sin(angle) * dist) * CFrame.Angles(0, angle, 0),
			CORAL_COLORS[(i % #CORAL_COLORS) + 1],
			Enum.Material.SmoothPlastic,
			{}
		)
	end
end

local function buildKelp(parent: Folder)
	local kelp = ensureFolder(parent, "Kelp")
	local rng = Random.new(40404)
	local center = OceanConfig.KelpForest
	for i = 1, 14 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(4, center.Radius)
		local x = center.X + math.cos(angle) * dist
		local z = center.Z + math.sin(angle) * dist
		local segments = 3
		local segH = rng:NextNumber(0.5, 0.68)
		local startY = baseY - 1.05
		for s = 0, segments - 1 do
			local w = 0.55 - s * 0.06
			local part = addPart(
				kelp,
				"KelpSegment",
				Vector3.new(w, segH, w),
				CFrame.new(x + math.sin(s * 0.8) * 0.2, startY + segH * 0.5 + s * segH, z)
					* CFrame.Angles(0, rng:NextNumber(0, math.pi), math.rad(math.sin(s * 1.1) * 7)),
				if s % 2 == 0 then Color3.fromRGB(84, 128, 92) else Color3.fromRGB(106, 146, 98),
				Enum.Material.Grass,
				{ Tag = "KelpStrand" }
			)
			part:SetAttribute("SwayPhase", i * 0.7)
		end
		-- Broad top leaf.
		local leaf = addPart(
			kelp,
			"KelpLeaf",
			Vector3.new(1.5, 0.16, 0.7),
			CFrame.new(x, startY + segments * segH + 0.08, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), math.rad(rng:NextNumber(-16, 16))),
			Color3.fromRGB(112, 156, 98),
			Enum.Material.Grass,
			{ Tag = "KelpStrand" }
		)
		leaf:SetAttribute("SwayPhase", i * 0.7)
	end
end

-- Ambient life props ---------------------------------------------------------

local function buildAmbient(parent: Folder)
	local ambient = ensureFolder(parent, "Ambient")

	-- Seagull flocks (three small groups of two).
	local gullSpots = {
		Vector3.new(-120, baseY + 23, -130),
		Vector3.new(-70, baseY + 26, -152),
		Vector3.new(-20, baseY + 21, -185),
		Vector3.new(30, baseY + 27, -150),
		Vector3.new(90, baseY + 24, -200),
		Vector3.new(150, baseY + 22, -250),
	}
	for index, pos in gullSpots do
		local model = Instance.new("Model")
		model.Name = "Seagull"
		local body = addPart(model, "GullBody", Vector3.new(1.7, 0.34, 0.55), CFrame.new(pos), Color3.fromRGB(246, 244, 236), Enum.Material.SmoothPlastic, { Tag = "Seagull" })
		addWedge(model, "GullWingL", Vector3.new(0.55, 0.18, 2.1), CFrame.new(pos + Vector3.new(0, 0.15, -1.05)) * CFrame.Angles(0, 0, math.rad(10)), Color3.fromRGB(228, 232, 232), Enum.Material.SmoothPlastic, { Tag = "SeagullWing" })
		addWedge(model, "GullWingR", Vector3.new(0.55, 0.18, 2.1), CFrame.new(pos + Vector3.new(0, 0.15, 1.05)) * CFrame.Angles(math.pi, 0, math.rad(10)), Color3.fromRGB(228, 232, 232), Enum.Material.SmoothPlastic, { Tag = "SeagullWing" })
		body:SetAttribute("GullPhase", index * 1.37)
		body:SetAttribute("GullRadius", 14 + (index % 3) * 6)
		model.PrimaryPart = body
		model.Parent = ambient
	end

	-- Leaping dolphins (hidden until their leap schedule).
	local dolphinSpots = {
		Vector3.new(46, waterY + 1.5, -300),
		Vector3.new(176, waterY + 1.5, -390),
		Vector3.new(-90, waterY + 1.5, -245),
	}
	for index, pos in dolphinSpots do
		local model = Instance.new("Model")
		model.Name = "Dolphin"
		local body = addPart(model, "DolphinBody", Vector3.new(1.1, 1.0, 2.7), CFrame.new(pos), Color3.fromRGB(92, 134, 156), Enum.Material.SmoothPlastic, { Tag = "Dolphin" })
		addPart(model, "DolphinBelly", Vector3.new(0.8, 0.42, 2.2), CFrame.new(pos + Vector3.new(0, -0.26, 0)), Color3.fromRGB(196, 214, 220), Enum.Material.SmoothPlastic, { Tag = "DolphinPart" })
		addPart(model, "DolphinFin", Vector3.new(0.2, 0.8, 0.8), CFrame.new(pos + Vector3.new(0, 0.72, 0.1)) * CFrame.Angles(math.rad(-18), 0, 0), Color3.fromRGB(84, 124, 146), Enum.Material.SmoothPlastic, { Tag = "DolphinPart" })
		addPart(model, "DolphinTail", Vector3.new(1.3, 0.24, 0.8), CFrame.new(pos + Vector3.new(0, 0.1, 1.75)), Color3.fromRGB(84, 124, 146), Enum.Material.SmoothPlastic, { Tag = "DolphinPart" })
		body:SetAttribute("LeapPhase", index * 0.34)
		model.PrimaryPart = body
		model.Parent = ambient
	end

	-- Distant whale spout.
	local whalePos = OceanConfig.WhaleSpout
	local whaleModel = Instance.new("Model")
	whaleModel.Name = "WhaleSpout"
	local back = addPart(whaleModel, "WhaleBack", Vector3.new(18, 3.2, 7), CFrame.new(whalePos.X, baseY - 0.3, whalePos.Z), Color3.fromRGB(58, 84, 108), Enum.Material.SmoothPlastic, { CanQuery = false, Tag = "Whale" })
	addPart(whaleModel, "WhaleTail", Vector3.new(4, 2.4, 9), CFrame.new(whalePos.X + 8.5, baseY - 0.5, whalePos.Z + 2) * CFrame.Angles(0, 0, math.rad(22)), Color3.fromRGB(52, 76, 98), Enum.Material.SmoothPlastic, {})
	for i = 0, 2 do
		local spout = addPart(
			whaleModel,
			"WhalePlume",
			Vector3.new(0.8 + i * 0.4, 3.2 + i * 1.6, 0.8 + i * 0.4),
			CFrame.new(whalePos.X - 2 + i * 2, baseY + 2.4 + i * 0.8, whalePos.Z),
			Color3.fromRGB(232, 244, 246),
			Enum.Material.SmoothPlastic,
			{ Transparency = 0.45, Tag = "WhalePlume" }
		)
		spout:SetAttribute("PlumeIndex", i)
	end
	back:SetAttribute("WhaleX", whalePos.X)
	back:SetAttribute("WhaleZ", whalePos.Z)
	whaleModel.PrimaryPart = back
	whaleModel.Parent = ambient

	-- Turtles near the reef.
	local turtleRng = Random.new(50505)
	for i = 1, 2 do
		local orbitRadius = 26 + i * 8
		local model = Instance.new("Model")
		model.Name = "SeaTurtle"
		local base = CFrame.new(OceanConfig.ReefCenter.X + orbitRadius, waterY - 0.15, OceanConfig.ReefCenter.Z + i * 6)
		local shell = addPart(model, "TurtleShell", Vector3.new(1.7, 0.45, 1.4), base, Color3.fromRGB(86, 128, 96), Enum.Material.SmoothPlastic, { Tag = "SeaTurtle" })
		addPart(model, "TurtleShellRidge", Vector3.new(1.2, 0.16, 0.9), base * CFrame.new(0, 0.24, 0), Color3.fromRGB(116, 154, 108), Enum.Material.SmoothPlastic, { Tag = "SeaTurtlePart" })
		addPart(model, "TurtleHead", Vector3.new(0.5, 0.4, 0.55), base * CFrame.new(0, 0.06, -1.0), Color3.fromRGB(132, 164, 122), Enum.Material.SmoothPlastic, { Tag = "SeaTurtlePart" })
		for _, side in { -1, 1 } do
			addPart(model, "TurtleFlipperF", Vector3.new(0.65, 0.14, 0.36), base * CFrame.new(side * 1.05, -0.02, -0.5) * CFrame.Angles(0, math.rad(side * 24), 0), Color3.fromRGB(112, 148, 112), Enum.Material.SmoothPlastic, { Tag = "SeaTurtlePart" })
			addPart(model, "TurtleFlipperB", Vector3.new(0.5, 0.14, 0.32), base * CFrame.new(side * 0.95, -0.02, 0.55) * CFrame.Angles(0, math.rad(-side * 26), 0), Color3.fromRGB(112, 148, 112), Enum.Material.SmoothPlastic, { Tag = "SeaTurtlePart" })
		end
		shell:SetAttribute("OrbitRadius", orbitRadius)
		shell:SetAttribute("OrbitPhase", turtleRng:NextNumber(0, math.pi * 2))
		shell:SetAttribute("OrbitSpeed", 0.12 + i * 0.025)
		shell:SetAttribute("OrbitCenterX", OceanConfig.ReefCenter.X)
		shell:SetAttribute("OrbitCenterZ", OceanConfig.ReefCenter.Z)
		model.PrimaryPart = shell
		model.Parent = ambient
	end

	-- Glowing plankton specks (client fades them in at night).
	local planktonRng = Random.new(60606)
	local planktonRegions = {
		{ X = OceanConfig.ReefCenter.X, Z = OceanConfig.ReefCenter.Z, SpreadX = 64, SpreadZ = 54 },
		{ X = OceanConfig.KelpForest.X, Z = OceanConfig.KelpForest.Z, SpreadX = 54, SpreadZ = 48 },
		{ X = 20, Z = -280, SpreadX = 140, SpreadZ = 50 },
		{ X = -260, Z = -430, SpreadX = 80, SpreadZ = 60 },
	}
	for i = 1, 30 do
		local zone = planktonRegions[(i % #planktonRegions) + 1]
		local x = zone.X + planktonRng:NextNumber(-zone.SpreadX, zone.SpreadX)
		local z = zone.Z + planktonRng:NextNumber(-zone.SpreadZ, zone.SpreadZ)
		local color = if i % 3 == 0 then Color3.fromRGB(132, 224, 228) elseif i % 3 == 1 then Color3.fromRGB(170, 224, 178) else Color3.fromRGB(206, 176, 240)
		local speck = addPart(
			ambient,
			"PlanktonSpeck",
			Vector3.new(0.32, 0.12, 0.32),
			CFrame.new(x, waterY + 0.12, z) * CFrame.Angles(0, planktonRng:NextNumber(0, math.pi * 2), 0),
			color,
			Enum.Material.Neon,
			{ Transparency = 1, Tag = "PlanktonSpeck" }
		)
		speck:SetAttribute("PlanktonPhase", planktonRng:NextNumber(0, math.pi * 2))
		speck:SetAttribute("PlanktonBaseX", x)
		speck:SetAttribute("PlanktonBaseZ", z)
		speck:SetAttribute("PlanktonBaseY", waterY + 0.12)
	end
end

-- Hotspot visuals (used by BoatService) -------------------------------------

function OceanBuilder.buildHotspotVisual(parent: Instance, center: Vector3, radius: number, index: number): Model
	local model = Instance.new("Model")
	model.Name = `FishHotspot_{index}`
	model:SetAttribute("HotspotRadius", radius)
	model:SetAttribute("HotspotIndex", index)
	local waterSurfaceY = center.Y
	-- Outer + inner ripple rings made of flat strips (no mesh/cylinders).
	for ring = 0, 1 do
		local r = if ring == 0 then radius else radius * 0.55
		local count = if ring == 0 then 10 else 6
		for i = 0, count - 1 do
			local angle = (i / count) * math.pi * 2
			local strip = addPart(
				model,
				"HotspotRipple",
				Vector3.new((2 * math.pi * r / count) * 0.9, 0.06, 0.55),
				CFrame.new(center.X + math.cos(angle) * r, waterSurfaceY + 0.06, center.Z + math.sin(angle) * r)
					* CFrame.Angles(0, -angle + math.pi * 0.5, 0),
				Color3.fromRGB(224, 246, 246),
				Enum.Material.SmoothPlastic,
				{ Transparency = 0.55, Tag = "HotspotRipple" }
			)
			strip:SetAttribute("RippleRing", ring)
			strip:SetAttribute("RipplePhase", i * 0.3 + ring * 1.1)
		end
	end
	for i = 1, 6 do
		local angle = i * 1.05 + index
		local dist = radius * (0.2 + (i % 3) * 0.22)
		local bubble = addPart(
			model,
			"HotspotBubble",
			Vector3.new(0.36 + (i % 2) * 0.14, 0.3 + (i % 2) * 0.14, 0.36 + (i % 2) * 0.14),
			CFrame.new(center.X + math.cos(angle) * dist, waterSurfaceY + 0.18, center.Z + math.sin(angle) * dist),
			Color3.fromRGB(238, 250, 250),
			Enum.Material.SmoothPlastic,
			{ Transparency = 0.35, Tag = "HotspotBubble" }
		)
		bubble:SetAttribute("BubblePhase", i * 0.9 + index)
		bubble:SetAttribute("BubbleBaseY", waterSurfaceY + 0.18)
	end
	local primary = model:FindFirstChildOfClass("Part")
	if primary then
		model.PrimaryPart = primary
	end
	model.Parent = parent
	return model
end

-- Main entry ----------------------------------------------------------------

function OceanBuilder.build(parent: Folder, groundY: number): OceanBuildInfo
	partCount = 0
	lampCount = 0
	baseY = groundY
	waterY = baseY + OceanConfig.WaterTopOffset

	OceanBuilder.setupCollisionGroups()
	for _, child in parent:GetChildren() do
		child:Destroy()
	end

	buildWater(parent)
	buildSeabed(parent)
	buildShoreline(parent)
	buildPier(parent)
	buildBuoyLine(parent)
	buildLighthouse(parent)
	for index, island in OceanConfig.Islands do
		buildIsland(parent, index, island)
	end
	buildShipwreck(parent)
	buildReef(parent)
	buildKelp(parent)
	buildAmbient(parent)

	-- Invisible, boat-only shoreline barrier (BoatBarrier group never collides
	-- with characters or ground raycasts). This replaces the old all-colliding
	-- OceanBarriers that sealed off the beach.
	local barrierFolder = ensureFolder(parent, "BoatBarrier")
	local barrier = addPart(
		barrierFolder,
		"BoatShoreBarrier",
		Vector3.new(1340, 12, 1),
		CFrame.new(0, baseY + 4, -181.5),
		Color3.fromRGB(255, 255, 255),
		Enum.Material.SmoothPlastic,
		{ Transparency = 1, CanCollide = true, CanQuery = false, Group = "BoatBarrier", Tag = "BoatBarrier" }
	)
	barrier:SetAttribute("BarrierZ", -182)

	local regions = #OceanConfig.RegionOrder
	local landmarks = 1 + #OceanConfig.Islands + 1 + 1 + 1 -- lighthouse, islands, wreck, reef, kelp
	local summary = `[SaltpineCove][Ocean] sea ready: {regions} regions, {partCount} parts, {landmarks} landmarks, boat dock online`
	print(summary)
	return {
		BaseY = baseY,
		WaterY = waterY,
		PartCount = partCount,
		RegionCount = regions,
		LandmarkCount = landmarks,
		LampCount = lampCount,
		Summary = summary,
	}
end

return OceanBuilder
