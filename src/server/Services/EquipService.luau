--!strict
-- Creates server-owned cosmetic Tools for the selected hotbar item. Seed items
-- become burlap seed pouches, harvested crops become held plant bundles, and
-- the watering can becomes a copper can model.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)

local BURLAP = Color3.fromRGB(205, 177, 132)
local BURLAP_DARK = Color3.fromRGB(159, 131, 92)
local TWINE = Color3.fromRGB(118, 91, 58)
local COPPER = Color3.fromRGB(210, 132, 82)
local COPPER_DARK = Color3.fromRGB(146, 85, 52)
local STEM_GREEN = Color3.fromRGB(102, 145, 94)
local LEAF_GREEN = Color3.fromRGB(117, 158, 104)
local LEAF_SAGE = Color3.fromRGB(135, 158, 122)
local MINT_BLOOM = Color3.fromRGB(226, 237, 208)
local MUTATION_GLOW = Color3.fromRGB(201, 137, 234)

local selectedItems: { [Player]: string? } = {}
local heldTools: { [Player]: Tool? } = {}
local heldCosmetics: { [Player]: Model } = {}
local hookedPlayers: { [Player]: boolean } = {}
local initialised = false

local EquipService = {}

local function stretchSphere(part: Part)
	local mesh = Instance.new("SpecialMesh")
	mesh.Name = "StretchSphere"
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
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

local function weldTo(handle: BasePart, part: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Name = "HeldWeld"
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end

local function addWelded(
	container: Instance,
	handle: BasePart,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = makePart(container, name, size, cframe, color, material, shape)
	weldTo(handle, part)
	return part
end

local function newTool(item: Types.ItemDef): Tool
	local tool = Instance.new("Tool")
	tool.Name = `Held_{item.Id}`
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.ManualActivationOnly = true
	tool.ToolTip = item.DisplayName
	tool.Grip = CFrame.new()
	return tool
end

local function buildSeedBag(item: Types.ItemDef): Tool
	local tool = newTool(item)
	local handle = makePart(
		tool,
		"Handle",
		Vector3.new(0.44, 0.28, 0.44),
		CFrame.new(),
		BURLAP_DARK,
		Enum.Material.Fabric
	)

	local body = addWelded(
		tool,
		handle,
		"BagBody",
		Vector3.new(0.86, 0.98, 0.86),
		CFrame.new(0, -0.64, -0.08),
		BURLAP,
		Enum.Material.Fabric
	)
	stretchSphere(body)

	local bottom = addWelded(
		tool,
		handle,
		"BagBottom",
		Vector3.new(0.62, 0.16, 0.62),
		CFrame.new(0, -1.06, -0.08),
		BURLAP_DARK,
		Enum.Material.Fabric
	)
	stretchSphere(bottom)

	local gathered = addWelded(
		tool,
		handle,
		"GatheredTop",
		Vector3.new(0.56, 0.3, 0.56),
		CFrame.new(0, -0.22, -0.06),
		BURLAP_DARK,
		Enum.Material.Fabric
	)
	stretchSphere(gathered)

	addWelded(
		tool,
		handle,
		"TieBand",
		Vector3.new(0.6, 0.1, 0.6),
		CFrame.new(0, -0.24, -0.06),
		TWINE,
		Enum.Material.Fabric
	)

	for side = -1, 1, 2 do
		addWelded(
			tool,
			handle,
			"TieEnd",
			Vector3.new(0.05, 0.24, 0.05),
			CFrame.new(side * 0.12, -0.36, -0.18) * CFrame.Angles(math.rad(10), 0, math.rad(side * 10)),
			TWINE,
			Enum.Material.Fabric
		)
	end

	addWelded(
		tool,
		handle,
		"TagString",
		Vector3.new(0.025, 0.2, 0.025),
		CFrame.new(0, -0.44, -0.49),
		TWINE,
		Enum.Material.Fabric
	)

	addWelded(
		tool,
		handle,
		"SeedTag",
		Vector3.new(0.34, 0.4, 0.04),
		CFrame.new(0, -0.66, -0.51),
		item.AccentColor,
		Enum.Material.SmoothPlastic
	)

	if item.Id == "seed_moon_orchid" then
		for index = -1, 1 do
			addWelded(
				tool,
				handle,
				"OrchidBloom",
				Vector3.new(0.28, 0.16, 0.28),
				CFrame.new(index * 0.2, 0.16 + math.abs(index) * 0.04, -0.06),
				Color3.fromRGB(196, 148, 232),
				Enum.Material.SmoothPlastic
			)
		end
		addWelded(
			tool,
			handle,
			"OrchidHeart",
			Vector3.new(0.12, 0.1, 0.12),
			CFrame.new(0, 0.22, -0.06),
			Color3.fromRGB(246, 220, 255),
			Enum.Material.Neon
		)
	end

	tool.Grip = CFrame.new()
	return tool
end

local function addHeldStem(
	container: Instance,
	handle: BasePart,
	base: CFrame,
	x: number,
	z: number,
	height: number,
	radius: number,
	color: Color3
): CFrame
	addWelded(
		container,
		handle,
		"Stem",
		Vector3.new(height, radius * 2, radius * 2),
		base * CFrame.new(x, height / 2 + 0.2, z) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		Enum.Material.Grass,
		Enum.PartType.Cylinder
	)
	return base * CFrame.new(x, height + 0.2, z)
end

local function addHeldLeaf(
	container: Instance,
	handle: BasePart,
	origin: CFrame,
	angle: number,
	radius: number,
	height: number,
	length: number,
	width: number,
	color: Color3,
	tilt: number
)
	local center = origin * CFrame.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
	local leaf = addWelded(
		container,
		handle,
		"Leaf",
		Vector3.new(length, 0.07, width),
		center * CFrame.Angles(0, -angle, math.rad(tilt)),
		color,
		Enum.Material.Grass
	)
	stretchSphere(leaf)
end

local function addHeldBloom(
	container: Instance,
	handle: BasePart,
	cframe: CFrame,
	size: number,
	color: Color3
)
	addWelded(
		container,
		handle,
		"Bloom",
		Vector3.new(size, size, size),
		cframe,
		color,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
end

local function buildHarvestCosmetic(item: Types.ItemDef, crop: Types.CropDef?): Model
	local model = Instance.new("Model")
	model.Name = `HeldHarvest_{item.Id}`
	model:SetAttribute("ItemId", item.Id)
	model:SetAttribute("IsMutated", item.IsMutated == true)
	local root = makePart(model, "Root", Vector3.new(0.18, 0.72, 0.18), CFrame.new(), STEM_GREEN, Enum.Material.Grass)
	root.Massless = true
	model.PrimaryPart = root
	CollectionService:AddTag(model, "HeldHarvestCosmetic")

	addWelded(
		model,
		root,
		"HandleWrap",
		Vector3.new(0.27, 0.1, 0.27),
		CFrame.new(0, 0.02, 0),
		TWINE,
		Enum.Material.Fabric
	)

	-- The bunch hangs below/in front of the hip root, clear of the head.
	local base = CFrame.new(0, -0.82, -0.62)
	addWelded(
		model,
		root,
		"BundleConnector",
		Vector3.new(0.14, 0.14, 0.5),
		CFrame.new(0, -0.34, -0.31),
		STEM_GREEN,
		Enum.Material.Grass
	)
	addWelded(
		model,
		root,
		"BundleHanger",
		Vector3.new(0.13, 0.45, 0.13),
		CFrame.new(0, -0.6, -0.58),
		STEM_GREEN,
		Enum.Material.Grass
	)
	addWelded(
		model,
		root,
		"BundleTie",
		Vector3.new(0.4, 0.12, 0.4),
		base * CFrame.new(0, -0.02, 0),
		TWINE,
		Enum.Material.Fabric
	)

	if crop and crop.CropId == "crop_turnip" then
		for index = 1, 8 do
			local angle = (index / 8) * math.pi * 2
			addHeldLeaf(
				model,
				root,
				base,
				angle,
				0.11 + (index % 2) * 0.04,
				0.18 + (index % 3) * 0.09,
				0.5 + (index % 3) * 0.06,
				0.44,
				LEAF_GREEN:Lerp(Color3.fromRGB(148, 179, 116), index / 9),
				22 + index
			)
		end
	elseif crop and crop.CropId == "crop_mint" then
		for index = 1, 3 do
			local angle = (index / 3) * math.pi * 2
			local top = addHeldStem(
				model,
				root,
				base,
				math.cos(angle) * 0.16,
				math.sin(angle) * 0.16,
				0.42 + index * 0.08,
				0.028,
				STEM_GREEN
			)
			for leaf = 1, 2 do
				addHeldLeaf(model, root, base, angle + leaf * 1.4, 0.07, 0.24 + leaf * 0.12, 0.34, 0.22, LEAF_GREEN, 16)
				addHeldLeaf(model, root, base, angle + leaf * 1.4 + math.pi, 0.07, 0.27 + leaf * 0.12, 0.34, 0.22, LEAF_GREEN, -10)
			end
			for bud = 1, 3 do
				addHeldBloom(
					model,
					root,
					top * CFrame.new((bud - 2) * 0.07, 0.05 * bud, (bud % 2) * 0.05),
					0.12,
					MINT_BLOOM
				)
			end
		end
	elseif crop and crop.CropId == "crop_lavender" then
		for index = 1, 3 do
			local angle = (index / 3) * math.pi * 2
			local top = addHeldStem(
				model,
				root,
				base,
				math.cos(angle) * 0.16,
				math.sin(angle) * 0.16,
				0.62 + index * 0.07,
				0.022,
				STEM_GREEN
			)
			addHeldLeaf(model, root, base, angle, 0.1, 0.22, 0.4, 0.15, LEAF_SAGE, 14)
			addHeldLeaf(model, root, base, angle + 2.4, 0.1, 0.32, 0.4, 0.15, LEAF_SAGE, 10)
			for bloom = 1, 4 do
				addHeldBloom(
					model,
					root,
					top * CFrame.new(0, (bloom - 1) * 0.11, 0),
					0.18 - bloom * 0.013,
					crop.AccentColor:Lerp(Color3.fromRGB(196, 184, 230), bloom / 6)
				)
			end
		end
	elseif crop and crop.CropId == "crop_tea" then
		for index = 1, 5 do
			local angle = (index / 5) * math.pi * 2
			addHeldLeaf(
				model,
				root,
				base,
				angle,
				0.11,
				0.22 + index * 0.05,
				0.48,
				0.36,
				if index % 2 == 0 then Color3.fromRGB(169, 164, 92) else LEAF_GREEN,
				18 + index
			)
		end
		for index = 1, 3 do
			local angle = (index / 3) * math.pi * 2
			addHeldBloom(
				model,
				root,
				base * CFrame.new(math.cos(angle) * 0.22, 0.62 + index * 0.04, math.sin(angle) * 0.22),
				0.18,
				crop.AccentColor
			)
		end
	else
		for index = 1, 6 do
			local angle = (index / 6) * math.pi * 2
			addHeldLeaf(model, root, base, angle, 0.11, 0.26 + index * 0.04, 0.46, 0.28, LEAF_GREEN, 18)
		end
	end

	if item.IsMutated then
		for index = 1, 4 do
			local angle = (index / 4) * math.pi * 2
			addHeldBloom(
				model,
				root,
				base * CFrame.new(math.cos(angle) * 0.16, 0.45 + index * 0.05, math.sin(angle) * 0.16),
				0.14,
				MUTATION_GLOW
			)
		end
		local light = Instance.new("PointLight")
		light.Name = "MutationGlow"
		light.Color = MUTATION_GLOW
		light.Brightness = 0.7
		light.Range = 5
		light.Shadows = false
		light.Parent = root
	end

	return model
end

-- Harvest selection still equips a Tool (hotbar/hand state, accessories and
-- animations behave as before), but it is invisible: the visible bundle is
-- the hip-welded cosmetic model, never geometry on the raised hand.
local function buildInvisibleHeldTool(item: Types.ItemDef): Tool
	local tool = newTool(item)
	local handle = makePart(
		tool,
		"Handle",
		Vector3.new(0.2, 0.2, 0.2),
		CFrame.new(),
		STEM_GREEN,
		Enum.Material.Grass
	)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanTouch = false
	handle.CanQuery = false
	handle.CastShadow = false
	handle.Massless = true
	tool.Grip = CFrame.new()
	return tool
end

local function findHipAnchor(character: Model): BasePart?
	for _, name in { "LowerTorso", "HumanoidRootPart", "Torso" } do
		local found = character:FindFirstChild(name)
		if found and found:IsA("BasePart") then
			return found
		end
	end
	return nil
end

local function attachHeldCosmetic(player: Player, item: Types.ItemDef, model: Model): boolean
	local character = player.Character
	if not character then
		return false
	end
	local anchor = findHipAnchor(character)
	if not anchor then
		return false
	end
	local root = model.PrimaryPart or model:FindFirstChild("Root")
	if not root or not root:IsA("BasePart") then
		return false
	end

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.Massless = true
			descendant.Anchored = false
		end
	end
	root.Massless = true

	model:SetAttribute("ItemId", item.Id)
	model:SetAttribute("OwnerUserId", player.UserId)
	model.Parent = character

	root.CFrame = anchor.CFrame
		* CFrame.new(0.85, -0.05, -0.1)
		* CFrame.Angles(math.rad(-10), math.rad(-15), math.rad(-22))

	local weld = Instance.new("WeldConstraint")
	weld.Name = "HeldHarvestAnchorWeld"
	weld.Part0 = anchor
	weld.Part1 = root
	weld.Parent = root

	heldCosmetics[player] = model
	return true
end

local function buildWateringCan(item: Types.ItemDef): Tool
	local tool = newTool(item)
	local bodyZ = -0.18
	local handle = makePart(
		tool,
		"Handle",
		Vector3.new(0.95, 0.16, 0.2),
		CFrame.new(),
		COPPER,
		Enum.Material.Metal
	)
	handle.Reflectance = 0.12

	for _, x in { -0.36, 0.36 } do
		local arch = addWelded(
			tool,
			handle,
			"HandleArch",
			Vector3.new(0.13, 0.65, 0.13),
			CFrame.new(x, -0.32, bodyZ),
			COPPER_DARK,
			Enum.Material.Metal
		)
		arch.Reflectance = 0.12
	end

	local body = addWelded(
		tool,
		handle,
		"CanBody",
		Vector3.new(1.08, 1.24, 1.24),
		CFrame.new(0, -1.0, bodyZ) * CFrame.Angles(0, 0, math.rad(90)),
		COPPER,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	body.Reflectance = 0.14

	local rim = addWelded(
		tool,
		handle,
		"CanRim",
		Vector3.new(0.14, 1.34, 1.34),
		CFrame.new(0, -0.45, bodyZ) * CFrame.Angles(0, 0, math.rad(90)),
		COPPER_DARK,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	rim.Reflectance = 0.1

	addWelded(
		tool,
		handle,
		"CanBand",
		Vector3.new(0.07, 1.32, 1.32),
		CFrame.new(0, -1.0, bodyZ) * CFrame.Angles(0, 0, math.rad(90)),
		COPPER_DARK,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)

	addWelded(
		tool,
		handle,
		"CanBase",
		Vector3.new(0.12, 1.28, 1.28),
		CFrame.new(0, -1.55, bodyZ) * CFrame.Angles(0, 0, math.rad(90)),
		COPPER_DARK,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)

	addWelded(
		tool,
		handle,
		"LidKnob",
		Vector3.new(0.2, 0.16, 0.2),
		CFrame.new(0, -0.34, bodyZ),
		COPPER_DARK,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)

	local spoutStart = Vector3.new(0.42, -0.58, bodyZ - 0.32)
	local spoutEnd = Vector3.new(1.16, -0.2, bodyZ - 1.08)
	local spoutDelta = spoutEnd - spoutStart
	local spoutMid = spoutStart + spoutDelta * 0.5
	local spoutLength = spoutDelta.Magnitude + 0.12
	local spoutCFrame = CFrame.lookAt(spoutMid, spoutEnd) * CFrame.Angles(0, math.rad(90), 0)
	local spout = addWelded(
		tool,
		handle,
		"Spout",
		Vector3.new(spoutLength, 0.26, 0.26),
		spoutCFrame,
		COPPER,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	spout.Reflectance = 0.12

	local roseCFrame = CFrame.lookAt(spoutEnd, spoutEnd + spoutDelta.Unit) * CFrame.Angles(0, math.rad(90), 0)
	addWelded(
		tool,
		handle,
		"Rose",
		Vector3.new(0.12, 0.56, 0.56),
		roseCFrame,
		COPPER_DARK,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)

	tool.Grip = CFrame.new()
	return tool
end

local BAMBOO = Color3.fromRGB(196, 164, 96)
local BAMBOO_DARK = Color3.fromRGB(150, 120, 64)

local function buildFishingRod(item: Types.ItemDef): Tool
	local tool = newTool(item)
	local handle = makePart(
		tool,
		"Handle",
		Vector3.new(0.24, 0.5, 0.24),
		CFrame.new(),
		BAMBOO_DARK,
		Enum.Material.Wood
	)

	addWelded(
		tool,
		handle,
		"GripWrap",
		Vector3.new(0.3, 0.22, 0.3),
		CFrame.new(0, -0.04, 0),
		TWINE,
		Enum.Material.Fabric
	)

	local lower = addWelded(
		tool,
		handle,
		"RodLower",
		Vector3.new(2.2, 0.12, 0.12),
		CFrame.new(0, 1.15, 0) * CFrame.Angles(0, 0, math.rad(90)),
		BAMBOO,
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	lower.CanCollide = false

	local upper = addWelded(
		tool,
		handle,
		"RodUpper",
		Vector3.new(2.0, 0.085, 0.085),
		CFrame.new(0, 3.05, 0) * CFrame.Angles(0, 0, math.rad(90)),
		BAMBOO,
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	upper.CanCollide = false

	addWelded(
		tool,
		handle,
		"Reel",
		Vector3.new(0.14, 0.4, 0.4),
		CFrame.new(0.17, 0.55, 0.08) * CFrame.Angles(0, 0, math.rad(90)),
		COPPER_DARK,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)

	-- Hold the rod out in front instead of straight up through the camera.
	tool.Grip = CFrame.Angles(math.rad(-48), 0, math.rad(-10))
	return tool
end

local function buildForageBasket(item: Types.ItemDef): Tool
	local tool = newTool(item)
	local handle = makePart(tool, "Handle", Vector3.new(0.2, 0.45, 0.2), CFrame.new(), TWINE, Enum.Material.Fabric)

	local body = addWelded(
		tool,
		handle,
		"BasketBody",
		Vector3.new(0.9, 0.5, 0.7),
		CFrame.new(0, -0.45, 0),
		BURLAP,
		Enum.Material.Fabric
	)
	body:SetAttribute("Basket", true)

	addWelded(
		tool,
		handle,
		"BasketRim",
		Vector3.new(0.98, 0.09, 0.78),
		CFrame.new(0, -0.2, 0),
		BURLAP_DARK,
		Enum.Material.Fabric
	)
	addWelded(
		tool,
		handle,
		"BasketHandle",
		Vector3.new(0.08, 0.5, 0.08),
		CFrame.new(0.36, 0, 0),
		TWINE,
		Enum.Material.Fabric
	)
	addWelded(
		tool,
		handle,
		"BasketHandle",
		Vector3.new(0.08, 0.5, 0.08),
		CFrame.new(-0.36, 0, 0),
		TWINE,
		Enum.Material.Fabric
	)

	-- Grip is applied inversely: positive Y keeps the basket at hip height
	-- rather than up by the shoulder.
	tool.Grip = CFrame.new(0, 0.3, 0)
	return tool
end

local function buildAxe(item: Types.ItemDef): Tool
	local tool = newTool(item)
	local isIronwood = item.Id == "tool_axe_ironwood"
	local isRunewood = item.Id == "tool_axe_runewood"
	local haftColor = if isRunewood then Color3.fromRGB(78, 64, 104) elseif isIronwood then Color3.fromRGB(92, 74, 62) else Color3.fromRGB(139, 103, 70)
	local steelDark = if isRunewood then Color3.fromRGB(92, 84, 132) elseif isIronwood then Color3.fromRGB(68, 82, 96) else Color3.fromRGB(104, 108, 112)
	local steelMid = if isRunewood then Color3.fromRGB(126, 114, 170) elseif isIronwood then Color3.fromRGB(104, 122, 138) else Color3.fromRGB(128, 132, 136)
	local steelLight = if isRunewood then Color3.fromRGB(226, 204, 255) elseif isIronwood then Color3.fromRGB(196, 214, 228) else Color3.fromRGB(160, 164, 168)
	local edgeColor = if isRunewood then Color3.fromRGB(244, 226, 255) elseif isIronwood then Color3.fromRGB(226, 240, 250) else Color3.fromRGB(216, 220, 224)
	local gripColor = if isRunewood then Color3.fromRGB(64, 48, 82) elseif isIronwood then Color3.fromRGB(58, 54, 58) else Color3.fromRGB(100, 72, 48)

	-- Hand-held woodcutter's axe. The haft is held near its middle (tool
	-- origin), with the forged head sitting just above the fist and a modest
	-- bit that clears the hand instead of clipping through the head.
	local handle = makePart(
		tool,
		"Handle",
		Vector3.new(0.17, 1.5, 0.17),
		CFrame.new(0, 0.17, 0),
		haftColor,
		Enum.Material.Wood
	)

	-- Leather grip wrap centred on the hand position.
	addWelded(
		tool,
		handle,
		"GripWrap",
		Vector3.new(0.23, 0.54, 0.23),
		CFrame.new(0, 0.02, 0),
		gripColor,
		Enum.Material.Fabric
	)
	for _, y in { -0.24, 0.28 } do
		addWelded(
			tool,
			handle,
			"GripBand",
			Vector3.new(0.26, 0.07, 0.26),
			CFrame.new(0, y, 0),
			Color3.fromRGB(72, 54, 38),
			Enum.Material.Fabric
		)
	end
	-- Rounded butt cap at the bottom of the haft.
	addWelded(
		tool,
		handle,
		"AxeButt",
		Vector3.new(0.24, 0.18, 0.24),
		CFrame.new(0, -0.64, 0),
		Color3.fromRGB(96, 74, 52),
		Enum.Material.Wood
	)

	-- Forged eye wraps the top of the haft.
	addWelded(
		tool,
		handle,
		"AxeEye",
		Vector3.new(0.25, 0.42, 0.36),
		CFrame.new(0, 0.78, 0),
		steelDark,
		Enum.Material.Metal
	)
	-- Poll (back cheek) and a compact bearded blade (front, -Z).
	addWelded(
		tool,
		handle,
		"AxePoll",
		Vector3.new(0.22, 0.32, 0.22),
		CFrame.new(0, 0.78, 0.27),
		steelDark,
		Enum.Material.Metal
	)
	addWelded(
		tool,
		handle,
		"AxeCheek",
		Vector3.new(0.13, 0.52, 0.34),
		CFrame.new(0, 0.78, -0.33),
		steelMid,
		Enum.Material.Metal
	)
	addWelded(
		tool,
		handle,
		"AxeBit",
		Vector3.new(0.1, 0.66, 0.26),
		CFrame.new(0, 0.78, -0.61),
		steelLight,
		Enum.Material.Metal
	)
	-- Bright cutting edge at the leading edge of the bit.
	addWelded(
		tool,
		handle,
		"AxeEdge",
		Vector3.new(0.07, 0.7, 0.09),
		CFrame.new(0, 0.78, -0.78),
		edgeColor,
		Enum.Material.Metal
	)
	if isRunewood then
		addWelded(
			tool,
			handle,
			"AxeRunestone",
			Vector3.new(0.13, 0.17, 0.1),
			CFrame.new(0, 0.78, -0.48),
			Color3.fromRGB(196, 142, 255),
			Enum.Material.Neon
		)
	end

	-- Held slightly pitched forward so the bit points away from the avatar.
	tool.Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-26), 0, math.rad(-10))
	return tool
end

local function buildLantern(item: Types.ItemDef): Tool
	local tool = newTool(item)
	local handle = makePart(tool, "Handle", Vector3.new(0.16, 0.52, 0.16), CFrame.new(0, 0.18, 0), Color3.fromRGB(110, 82, 50), Enum.Material.Wood)
	addWelded(tool, handle, "LanternFrame", Vector3.new(0.38, 0.52, 0.38), CFrame.new(0, -0.32, 0), Color3.fromRGB(72, 64, 56), Enum.Material.Metal)
	addWelded(tool, handle, "LanternGlass", Vector3.new(0.3, 0.4, 0.3), CFrame.new(0, -0.32, 0), Color3.fromRGB(255, 202, 112), Enum.Material.Neon)
	addWelded(tool, handle, "LanternCap", Vector3.new(0.44, 0.1, 0.44), CFrame.new(0, -0.02, 0), Color3.fromRGB(82, 72, 60), Enum.Material.Metal)
	addWelded(tool, handle, "LanternBase", Vector3.new(0.42, 0.1, 0.42), CFrame.new(0, -0.62, 0), Color3.fromRGB(82, 72, 60), Enum.Material.Metal)
	local glow = Instance.new("PointLight")
	glow.Name = "LanternGlow"
	glow.Color = Color3.fromRGB(255, 178, 96)
	glow.Brightness = 2.4
	glow.Range = 26
	glow.Shadows = false
	glow.Parent = handle
	tool.Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-24), 0, math.rad(-12))
	return tool
end

local function buildTool(item: Types.ItemDef): Tool?
	if item.Category == "Seed" then
		return buildSeedBag(item)
	elseif item.Category == "Crop" then
		-- Harvests are handled specially in equipSelected (invisible Tool plus
		-- hip-welded cosmetic); they never build a hand-held geometry Tool.
		return nil
	elseif item.Category == "Tool" and item.ToolKind == "WateringCan" then
		return buildWateringCan(item)
	elseif item.Category == "Tool" and item.ToolKind == "FishingRod" then
		return buildFishingRod(item)
	elseif item.Category == "Tool" and item.ToolKind == "ForageBasket" then
		return buildForageBasket(item)
	elseif item.Category == "Tool" and item.ToolKind == "Axe" then
		return buildAxe(item)
	elseif item.Category == "Tool" and item.ToolKind == "Lantern" then
		return buildLantern(item)
	end
	return nil
end

local function isStillOwned(player: Player, itemId: string): boolean
	local data = DataService.getData(player)
	if not data then
		return false
	end
	return (data.Inventory[itemId] or 0) > 0 and ItemsConfig.get(itemId) ~= nil
end

local function destroyHeldTool(player: Player)
	local cosmetic = heldCosmetics[player]
	if cosmetic then
		cosmetic:Destroy()
		heldCosmetics[player] = nil
	end
	local tool = heldTools[player]
	if tool then
		tool:Destroy()
		heldTools[player] = nil
	end
end

local function equipSelected(player: Player)
	destroyHeldTool(player)

	local itemId = selectedItems[player]
	if not itemId or not isStillOwned(player, itemId) then
		selectedItems[player] = nil
		return
	end

	local item = ItemsConfig.get(itemId)
	if not item then
		return
	end

	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end

	if item.Category == "Crop" then
		local crop = if item.SeedId then ItemsConfig.getCropBySeed(item.SeedId) else nil
		local cosmetic = buildHarvestCosmetic(item, crop)
		local tool = buildInvisibleHeldTool(item)
		tool.Parent = backpack
		heldTools[player] = tool
		humanoid:EquipTool(tool)
		if not attachHeldCosmetic(player, item, cosmetic) then
			cosmetic:Destroy()
		end
		return
	end

	local tool = buildTool(item)
	if not tool then
		return
	end

	tool.Parent = backpack
	heldTools[player] = tool
	humanoid:EquipTool(tool)
end

local function setSelected(player: Player, itemId: any)
	if itemId ~= nil and typeof(itemId) ~= "string" then
		return
	end

	if typeof(itemId) == "string" and not isStillOwned(player, itemId) then
		selectedItems[player] = nil
		equipSelected(player)
		return
	end

	selectedItems[player] = itemId
	equipSelected(player)
end

local function hookPlayer(player: Player)
	if hookedPlayers[player] then
		return
	end
	hookedPlayers[player] = true

	player.CharacterAdded:Connect(function(character)
		destroyHeldTool(player)
		task.spawn(function()
			local humanoid = character:WaitForChild("Humanoid", 10)
			if humanoid and humanoid:IsA("Humanoid") then
				humanoid.Died:Connect(function()
					destroyHeldTool(player)
				end)
			end
			player:WaitForChild("Backpack", 10)
			task.wait(0.15)
			equipSelected(player)
		end)
	end)

	player.CharacterRemoving:Connect(function()
		destroyHeldTool(player)
	end)
end

-- Server gameplay checks (e.g. tree chopping) read the currently selected
-- item through here instead of trusting any client-supplied id.
function EquipService.getSelectedItemId(player: Player): string?
	local itemId = selectedItems[player]
	if not itemId then
		return nil
	end
	if not isStillOwned(player, itemId) then
		return nil
	end
	return itemId
end

function EquipService.init()
	if initialised then
		return
	end
	initialised = true

	Net.on(Net.Events.EquipItem, function(player: Player, itemId: any)
		setSelected(player, itemId)
	end)

	-- Planting the last seed or selling the last crop should not leave a stale
	-- tool in the hand.
	InventoryService.onChanged(function(player: Player)
		local itemId = selectedItems[player]
		if itemId and not isStillOwned(player, itemId) then
			selectedItems[player] = nil
			destroyHeldTool(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		destroyHeldTool(player)
		heldCosmetics[player] = nil
		selectedItems[player] = nil
		hookedPlayers[player] = nil
	end)

	for _, player in Players:GetPlayers() do
		hookPlayer(player)
	end
	Players.PlayerAdded:Connect(hookPlayer)
end

return EquipService
