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
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))

local InventoryService = require(script.Parent.InventoryService)
local ToolService = require(script.Parent.ToolService)
local JournalService = require(script.Parent.JournalService)
local OnboardingService = require(script.Parent.OnboardingService)
local MountainBuilder = require(script.Parent.MountainBuilder)
local OceanBuilder = require(script.Parent.OceanBuilder)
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
	local oceanBaseY = groundYAt(0, -150, true)
	local oceanInfo = OceanBuilder.build(coastFolder, oceanBaseY)

	buildSignpost(folder, -35, 9.0, "MOUNTAIN CLIFF", -90)
	buildSignpost(folder, 0, -34, "COAST & PIER", 180)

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
	createNode(nodeFolder, "coast_5", "Coast", 0, -168)

	Net.on(Net.Events.ForageRequest, function(player: Player, nodeId: any)
		handleForageRequest(player, nodeId)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		lastForageAt[player] = nil
	end)

	print(
		`[SaltpineCove][Exploration] zones ready with {#nodeFolder:GetChildren()} forage nodes; {oceanInfo.LampCount} ocean lamps`
	)
end

return ExplorationService
