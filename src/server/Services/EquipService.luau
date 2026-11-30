--!strict
-- Creates server-owned cosmetic Tools for the selected hotbar item. Seed items
-- become burlap seed pouches, harvested crops become held plant bundles, and
-- the watering can becomes a copper can model.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))

local DataService = require(script.Parent.DataService)

local BURLAP = Color3.fromRGB(191, 163, 118)
local BURLAP_DARK = Color3.fromRGB(148, 121, 81)
local TWINE = Color3.fromRGB(118, 91, 58)
local COPPER = Color3.fromRGB(187, 112, 70)
local COPPER_DARK = Color3.fromRGB(134, 77, 48)
local STEM_GREEN = Color3.fromRGB(102, 145, 94)
local LEAF_GREEN = Color3.fromRGB(117, 158, 104)
local LEAF_SAGE = Color3.fromRGB(135, 158, 122)
local MINT_BLOOM = Color3.fromRGB(226, 237, 208)

local selectedItems: { [Player]: string? } = {}
local heldTools: { [Player]: Tool? } = {}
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
	tool: Tool,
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
	part.Parent = tool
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
	tool: Tool,
	handle: BasePart,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = makePart(tool, name, size, cframe, color, material, shape)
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
		Vector3.new(0.5, 0.35, 0.5),
		CFrame.new(),
		TWINE,
		Enum.Material.Fabric
	)

	local body = addWelded(
		tool,
		handle,
		"BagBody",
		Vector3.new(1.1, 1.3, 1.1),
		CFrame.new(0, -0.75, 0),
		BURLAP,
		Enum.Material.Fabric
	)
	stretchSphere(body)

	addWelded(
		tool,
		handle,
		"TieBand",
		Vector3.new(0.64, 0.13, 0.64),
		CFrame.new(0, -0.25, 0),
		BURLAP_DARK,
		Enum.Material.Fabric
	)

	for _, z in { -0.55, 0.55 } do
		addWelded(
			tool,
			handle,
			"SeedPatch",
			Vector3.new(0.55, 0.55, 0.06),
			CFrame.new(0, -0.72, z),
			item.AccentColor,
			Enum.Material.SmoothPlastic
		)
	end

	for index = -1, 1 do
		addWelded(
			tool,
			handle,
			"Seed",
			Vector3.new(0.1, 0.14, 0.1),
			CFrame.new(index * 0.14, -0.7, -0.59),
			Color3.fromRGB(94, 68, 42),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
	end

	tool.Grip = CFrame.new()
	return tool
end

local function addHeldStem(
	tool: Tool,
	handle: BasePart,
	base: CFrame,
	x: number,
	z: number,
	height: number,
	radius: number,
	color: Color3
): CFrame
	addWelded(
		tool,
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
	tool: Tool,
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
		tool,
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
	tool: Tool,
	handle: BasePart,
	cframe: CFrame,
	size: number,
	color: Color3
)
	addWelded(
		tool,
		handle,
		"Bloom",
		Vector3.new(size, size, size),
		cframe,
		color,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
end

local function buildHarvestBundle(item: Types.ItemDef, crop: Types.CropDef?): Tool
	local tool = newTool(item)
	local handle = makePart(tool, "Handle", Vector3.new(0.22, 0.9, 0.22), CFrame.new(), STEM_GREEN, Enum.Material.Grass)
	handle.Transparency = 1

	local base = CFrame.new()
	addWelded(
		tool,
		handle,
		"BundleTie",
		Vector3.new(0.44, 0.13, 0.44),
		base * CFrame.new(0, 0.22, 0),
		TWINE,
		Enum.Material.Fabric
	)

	if crop and crop.CropId == "crop_turnip" then
		for index = 1, 7 do
			local angle = (index / 7) * math.pi * 2
			addHeldLeaf(
				tool,
				handle,
				base,
				angle,
				0.1 + (index % 3) * 0.04,
				0.35 + (index % 4) * 0.12,
				0.65 + (index % 3) * 0.08,
				0.32,
				LEAF_GREEN:Lerp(Color3.fromRGB(148, 179, 116), index / 8),
				14 + index
			)
		end
	elseif crop and crop.CropId == "crop_mint" then
		for index = 1, 3 do
			local angle = (index / 3) * math.pi * 2
			local top = addHeldStem(
				tool,
				handle,
				base,
				math.cos(angle) * 0.18,
				math.sin(angle) * 0.18,
				0.65 + index * 0.12,
				0.035,
				STEM_GREEN
			)
			for leaf = 1, 2 do
				addHeldLeaf(tool, handle, base, angle + leaf * 1.4, 0.08, 0.45 + leaf * 0.2, 0.42, 0.24, LEAF_GREEN, 8)
				addHeldLeaf(tool, handle, base, angle + leaf * 1.4 + math.pi, 0.08, 0.48 + leaf * 0.2, 0.42, 0.24, LEAF_GREEN, -6)
			end
			for bud = 1, 3 do
				addHeldBloom(
					tool,
					handle,
					top * CFrame.new((bud - 2) * 0.08, 0.05 * bud, (bud % 2) * 0.06),
					0.16,
					MINT_BLOOM
				)
			end
		end
	elseif crop and crop.CropId == "crop_lavender" then
		for index = 1, 3 do
			local angle = (index / 3) * math.pi * 2
			local top = addHeldStem(
				tool,
				handle,
				base,
				math.cos(angle) * 0.2,
				math.sin(angle) * 0.2,
				1.05 + index * 0.12,
				0.026,
				STEM_GREEN
			)
			addHeldLeaf(tool, handle, base, angle, 0.12, 0.35, 0.55, 0.18, LEAF_SAGE, 9)
			addHeldLeaf(tool, handle, base, angle + 2.4, 0.12, 0.5, 0.55, 0.18, LEAF_SAGE, 7)
			for bloom = 1, 4 do
				addHeldBloom(
					tool,
					handle,
					top * CFrame.new(0, (bloom - 1) * 0.15, 0),
					0.22 - bloom * 0.018,
					crop.AccentColor:Lerp(Color3.fromRGB(196, 184, 230), bloom / 6)
				)
			end
		end
	elseif crop and crop.CropId == "crop_tea" then
		for index = 1, 4 do
			local angle = (index / 4) * math.pi * 2
			addHeldLeaf(
				tool,
				handle,
				base,
				angle,
				0.12,
				0.35 + index * 0.09,
				0.65,
				0.4,
				if index % 2 == 0 then Color3.fromRGB(169, 164, 92) else LEAF_GREEN,
				12 + index
			)
		end
		for index = 1, 3 do
			local angle = (index / 3) * math.pi * 2
			addHeldBloom(
				tool,
				handle,
				base * CFrame.new(math.cos(angle) * 0.3, 1.0 + index * 0.06, math.sin(angle) * 0.3),
				0.24,
				crop.AccentColor
			)
		end
	else
		for index = 1, 6 do
			local angle = (index / 6) * math.pi * 2
			addHeldLeaf(tool, handle, base, angle, 0.12, 0.4 + index * 0.06, 0.6, 0.28, LEAF_GREEN, 12)
		end
	end

	tool.Grip = CFrame.new()
	return tool
end

local function buildWateringCan(item: Types.ItemDef): Tool
	local tool = newTool(item)
	local handle = makePart(
		tool,
		"Handle",
		Vector3.new(0.95, 0.16, 0.2),
		CFrame.new(),
		COPPER,
		Enum.Material.Metal
	)

	for _, x in { -0.4, 0.4 } do
		addWelded(
			tool,
			handle,
			"HandleArch",
			Vector3.new(0.14, 0.7, 0.14),
			CFrame.new(x, -0.35, 0),
			COPPER_DARK,
			Enum.Material.Metal
		)
	end

	addWelded(
		tool,
		handle,
		"CanBody",
		Vector3.new(1.25, 1.45, 1.45),
		CFrame.new(0, -1.0, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COPPER,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)

	addWelded(
		tool,
		handle,
		"CanRim",
		Vector3.new(0.16, 1.58, 1.58),
		CFrame.new(0, -0.42, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COPPER_DARK,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)

	addWelded(
		tool,
		handle,
		"Spout",
		Vector3.new(0.26, 0.26, 1.2),
		CFrame.new(0.68, -0.62, -0.85) * CFrame.Angles(math.rad(-20), 0, 0),
		COPPER,
		Enum.Material.Metal
	)

	addWelded(
		tool,
		handle,
		"Rose",
		Vector3.new(0.12, 0.52, 0.52),
		CFrame.new(0.68, -0.42, -1.4) * CFrame.Angles(0, math.rad(90), 0),
		COPPER_DARK,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)

	tool.Grip = CFrame.new()
	return tool
end

local function buildTool(item: Types.ItemDef): Tool?
	if item.Category == "Seed" then
		return buildSeedBag(item)
	elseif item.Category == "Crop" then
		local crop = if item.SeedId then ItemsConfig.getCropBySeed(item.SeedId) else nil
		return buildHarvestBundle(item, crop)
	elseif item.Category == "Tool" and item.ToolKind == "WateringCan" then
		return buildWateringCan(item)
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
			character:WaitForChild("Humanoid", 10)
			player:WaitForChild("Backpack", 10)
			task.wait(0.15)
			equipSelected(player)
		end)
	end)

	player.CharacterRemoving:Connect(function()
		destroyHeldTool(player)
	end)
end

function EquipService.init()
	if initialised then
		return
	end
	initialised = true

	Net.on(Net.Events.EquipItem, function(player: Player, itemId: any)
		setSelected(player, itemId)
	end)

	Players.PlayerRemoving:Connect(function(player)
		destroyHeldTool(player)
		selectedItems[player] = nil
		hookedPlayers[player] = nil
	end)

	for _, player in Players:GetPlayers() do
		hookPlayer(player)
	end
	Players.PlayerAdded:Connect(hookPlayer)
end

return EquipService
