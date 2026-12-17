--!strict
-- The Saltpine Forest: a dense mixed woodland filling the land outside the
-- settlement districts and up the border-mountain foothills, a discoverable
-- Heartwood Grove shrine, choppable timber trees, and wild material caches.
--
-- Everything is server-authoritative: prompts validate distance, the held
-- Woodcutter's Axe, and per-player cooldowns on the server before any item
-- is granted. Trees and caches hide on use and respawn after a delay guarded
-- by a generation counter, so a stale timer can never resurrect a tree that
-- was chopped again in the meantime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))
local WorldLayout = require(Config:WaitForChild("WorldLayout"))
local TreeModels = require(Shared:WaitForChild("Models"):WaitForChild("TreeModels"))

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local JournalService = require(script.Parent.JournalService)
local AdminService = require(script.Parent.AdminService)
local EquipService = require(script.Parent.EquipService)
local EconomyService = require(script.Parent.EconomyService)
local OnboardingService = require(script.Parent.OnboardingService)
local ToolService = require(script.Parent.ToolService)

local FOREST_FOLDER_NAME = "SaltpineForest"
local ARRIVAL_X = 0
local ARRIVAL_Z = 500
local GROVE_X = 70
local GROVE_Z = 545
local GRID_STEP = 26
local TARGET_TREE_COUNT = 410
local MAX_TREE_ELEVATION = 115
local MIN_TREE_SPACING = 13
local MIN_CACHE_SPACING = 18
local TARGET_CACHE_COUNT = 60
local CHOP_DISTANCE = 16
local CACHE_DISTANCE = 14
local SHRINE_DISTANCE = 18
local INTERACT_COOLDOWN = 0.4
local CHOP_RESET_SECONDS = 6
local HEARTWOOD_ITEM_ID = "rare_heartwood_bloom"

local EXCLUSIONS: { WorldLayout.Rect } = WorldLayout.getExclusions()

type Reward = { Id: string, Amount: number }

type TreeRuntime = {
	Model: Model,
	Prompt: ProximityPrompt?,
	TreeId: string,
	Kind: string,
	Scale: number,
	X: number,
	Y: number,
	Z: number,
	Available: boolean,
	Generation: number,
	RequiredHits: number,
	Hits: number,
	DecayGeneration: number,
	ProgressGui: BillboardGui?,
	ProgressFill: Frame?,
	ProgressLabel: TextLabel?,
}

type CacheRuntime = {
	Model: Model,
	Prompt: ProximityPrompt?,
	CacheId: string,
	BasePos: Vector3,
	Available: boolean,
	Generation: number,
}

type Candidate = {
	X: number,
	Z: number,
	Y: number,
	Kind: TreeModels.TreeKind,
	Scale: number,
}

local KIND_NAMES: { [string]: string } = {
	broadleaf = "Broadleaf",
	tall = "Tallwood",
	wide = "Wideleaf",
	pine = "Pine",
	birch = "Birch",
	cherry = "Cherry",
	maple = "Maple",
}

local KIND_WEIGHTS: { { Kind: TreeModels.TreeKind, Weight: number } } = {
	{ Kind = "broadleaf", Weight = 0.24 },
	{ Kind = "tall", Weight = 0.14 },
	{ Kind = "wide", Weight = 0.12 },
	{ Kind = "pine", Weight = 0.20 },
	{ Kind = "birch", Weight = 0.10 },
	{ Kind = "cherry", Weight = 0.07 },
	{ Kind = "maple", Weight = 0.07 },
	{ Kind = "dead", Weight = 0.02 },
	{ Kind = "bush", Weight = 0.02 },
	{ Kind = "fern", Weight = 0.02 },
}

local CHOPPABLE_KINDS: { [string]: boolean } = {
	broadleaf = true,
	tall = true,
	wide = true,
	pine = true,
	birch = true,
	cherry = true,
	maple = true,
	dead = true,
}

-- Axe tiers: every tree in the forest is choppable once the player has the
-- matching axe tier. Bigger scale and heavier species raise the requirement.
local AXE_TIER_NAMES = { "Woodcutter's Axe", "Ironwood Axe", "Runewood Axe" }

local function requiredAxeTier(kind: string, scale: number): number
	local speciesWeight = if kind == "tall" or kind == "pine" then 1.12 elseif kind == "wide" or kind == "broadleaf" then 1.06 else 1
	local effectiveScale = scale * speciesWeight
	if effectiveScale > 2.12 then
		return 3
	end
	if effectiveScale > 1.72 then
		return 2
	end
	return 1
end

local initialised = false
local forestFolder: Folder? = nil
local treesById: { [string]: TreeRuntime } = {}
local cachesById: { [string]: CacheRuntime } = {}
local placedTreePositions: { Vector3 } = {}
local cachePositions: { Vector3 } = {}
local lastInteractAt: { [Player]: number } = {}
local totalTreeCount = 0
local choppableTreeCount = 0
local shrinePosition = Vector3.new(GROVE_X, 0, GROVE_Z)

local ForestService = {}

local function toast(player: Player, message: string, tone: Types.ToastTone?)
	Net.fireClient(player, Net.Events.Toast, message, tone or "info")
end

local function ensureForestFolder(): Folder
	local existing = Workspace:FindFirstChild(FOREST_FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		forestFolder = existing
		for _, child in existing:GetChildren() do
			child:Destroy()
		end
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOREST_FOLDER_NAME
	folder.Parent = Workspace
	forestFolder = folder
	return folder
end

local function collectIgnore(folder: Folder): { Instance }
	local ignore: { Instance } = { folder }
	for _, name in { "SaltpineScenery", "SaltpineTrails", "ExplorationZones", "ShelterZone", "CoveBike" } do
		local found = Workspace:FindFirstChild(name)
		if found then
			table.insert(ignore, found)
		end
	end
	for _, name in { "SeedShopStand", "SellingStand", "CarpentryStand" } do
		local found = Workspace:FindFirstChild(name)
		if found then
			table.insert(ignore, found)
		end
	end
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			table.insert(ignore, character)
		end
	end
	return ignore
end

local function makeRaycastParams(folder: Folder): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = collectIgnore(folder)
	params.IgnoreWater = true
	return params
end

local function groundYAt(params: RaycastParams, x: number, z: number): number?
	local result = Workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -1000, 0), params)
	if result then
		return result.Position.Y
	end
	return nil
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
	canCollide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = canCollide == true
	part.CanTouch = false
	part.CanQuery = canCollide == true
	part.Material = material
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

local function tubeBetween(
	parent: Instance,
	name: string,
	from: Vector3,
	to: Vector3,
	thickness: number,
	color: Color3,
	material: Enum.Material
): Part
	local delta = to - from
	local length = delta.Magnitude
	local mid = from + delta * 0.5
	local cframe = CFrame.lookAt(mid, to) * CFrame.Angles(0, math.rad(90), 0)
	return makePart(parent, name, Vector3.new(length, thickness, thickness), cframe, color, material, Enum.PartType.Cylinder, true)
end

local function insideExclusion(x: number, z: number, margin: number): boolean
	for _, rect in EXCLUSIONS do
		if x >= rect.MinX - margin and x <= rect.MaxX + margin and z >= rect.MinZ - margin and z <= rect.MaxZ + margin then
			return true
		end
	end
	return false
end

local function distance2D(x1: number, z1: number, x2: number, z2: number): number
	local dx = x1 - x2
	local dz = z1 - z2
	return math.sqrt(dx * dx + dz * dz)
end

-- Distance from a point to the arrival-to-grove path segment, so grid
-- trees keep off the sandy trail between the clearings.
local function distanceToGrovePath(x: number, z: number): number
	local ax, az = ARRIVAL_X, ARRIVAL_Z
	local bx, bz = GROVE_X, GROVE_Z
	local abx, abz = bx - ax, bz - az
	local lengthSq = abx * abx + abz * abz
	local t = if lengthSq > 0 then math.clamp(((x - ax) * abx + (z - az) * abz) / lengthSq, 0, 1) else 0
	local closestX = ax + abx * t
	local closestZ = az + abz * t
	return distance2D(x, z, closestX, closestZ)
end

local function insideClearing(x: number, z: number): boolean
	if distance2D(x, z, ARRIVAL_X, ARRIVAL_Z) < 24 then
		return true
	end
	if distance2D(x, z, GROVE_X, GROVE_Z) < 26 then
		return true
	end
	return false
end

local function slopeIsReasonable(params: RaycastParams, x: number, z: number, y: number): boolean
	local east = groundYAt(params, x + 7, z)
	local north = groundYAt(params, x, z + 7)
	if east and math.abs(east - y) > 32 then
		return false
	end
	if north and math.abs(north - y) > 32 then
		return false
	end
	return true
end

local function newPrompt(name: string, actionText: string, objectText: string, distance: number): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = distance
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	-- The client PromptUiController replaces every default prompt with a custom
	-- on-screen icon button; Style.Custom hides Roblox's stock UI.
	prompt.Style = Enum.ProximityPromptStyle.Custom
	return prompt
end

local function playerRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function beginInteract(player: Player): boolean
	local now = os.clock()
	local last = lastInteractAt[player]
	if last and now - last < INTERACT_COOLDOWN then
		return false
	end
	lastInteractAt[player] = now
	return true
end

-- Grants a reward list in one inventory sync. Admins receive x10 of every
-- amount (the AdminService top-up then keeps their materials topped up).
local function grantRewards(player: Player, rewards: { Reward }): string
	local multiplier = if AdminService.isAdmin(player) then 10 else 1
	local labels: { string } = {}
	local grantedAny = false
	for _, reward in rewards do
		local amount = reward.Amount * multiplier
		if InventoryService.add(player, reward.Id, amount, false) then
			grantedAny = true
			local item = ItemsConfig.get(reward.Id)
			local displayName = if item then item.DisplayName else reward.Id
			table.insert(labels, `+{amount} {displayName}`)
		end
	end
	if grantedAny then
		InventoryService.sync(player)
	end
	return table.concat(labels, ", ")
end

-- Chopping -----------------------------------------------------------------

local function rollTreeRewards(kind: string, scale: number, rng: Random, tier: number, chopBonus: number): { Reward }
	local rewards: { Reward } = {}
	local wood = rng:NextInteger(2, 4) + math.max(0, chopBonus)
	if scale >= 2.2 then
		wood += 2
	elseif scale >= 1.7 then
		wood += 1
	end
	table.insert(rewards, { Id = "mat_wood", Amount = wood })

	-- Dense old-growth trees yield Ironwood Cores, the material that reforges
	-- the axe into its next tier.
	if tier >= 2 or scale >= 1.9 then
		local coreAmount = if tier >= 3 then rng:NextInteger(2, 3) else rng:NextInteger(1, 2)
		table.insert(rewards, { Id = "mat_ironwood", Amount = coreAmount })
	end

	local hardwoodChance = if kind == "birch" or kind == "maple" then 0.35 else 0.22
	if rng:NextNumber() < hardwoodChance then
		table.insert(rewards, { Id = "mat_hardwood", Amount = rng:NextInteger(1, 2) })
	end
	if rng:NextNumber() < 0.25 then
		table.insert(rewards, { Id = "mat_fiber", Amount = 1 })
	end
	local resinChance = if kind == "pine" then 0.25 else 0.15
	if rng:NextNumber() < resinChance then
		table.insert(rewards, { Id = "mat_resin", Amount = 1 })
	end
	if rng:NextNumber() < 0.06 then
		table.insert(rewards, { Id = "mat_stone", Amount = 1 })
	end
	return rewards
end

local function setTreeProgress(runtime: TreeRuntime)
	local gui = runtime.ProgressGui
	if not gui then
		return
	end
	if runtime.Hits <= 0 then
		gui.Enabled = false
		return
	end
	gui.Enabled = true
	local fraction = math.clamp(runtime.Hits / runtime.RequiredHits, 0, 1)
	if runtime.ProgressFill then
		runtime.ProgressFill.Size = UDim2.new(fraction, 0, 1, 0)
	end
	if runtime.ProgressLabel then
		local speciesName = KIND_NAMES[runtime.Kind] or "Tree"
		runtime.ProgressLabel.Text = `{speciesName}  {runtime.Hits}/{runtime.RequiredHits}`
	end
end

local function resetTreeProgress(runtime: TreeRuntime)
	runtime.Hits = 0
	runtime.DecayGeneration += 1
	setTreeProgress(runtime)
end

local function requiredHitsForTree(kind: string, scale: number, chopPower: number): number
	-- Bigger species and larger scaled trees take more swings; light orchard
	-- trees are quicker while tall pines and old broadleaves need a long run.
	-- A stronger axe tier divides the work (Ironwood x1.5, Runewood x2).
	local base = if kind == "tall" or kind == "pine"
		then 6
		elseif kind == "broadleaf" or kind == "wide"
			then 5
			elseif kind == "dead"
				then 4
				else 4
	local sizeBonus = math.ceil(math.max(0.25, scale) * 2)
	local raw = math.clamp(base + sizeBonus, 5, 14)
	return math.max(1, math.ceil(raw / math.max(1, chopPower)))
end

local function handleChop(runtime: TreeRuntime, player: Player)
	if not runtime.Available then
		return
	end
	local root = playerRoot(player)
	if not root then
		return
	end
	local target = Vector3.new(runtime.X, runtime.Y + 3, runtime.Z)
	if (root.Position - target).Magnitude > CHOP_DISTANCE then
		toast(player, "Move closer to the tree to chop it.", "info")
		return
	end

	local selectedId = EquipService.getSelectedItemId(player)
	local selectedItem = if selectedId then ItemsConfig.get(selectedId) else nil
	if not selectedItem or selectedItem.ToolKind ~= "Axe" then
		toast(player, "Equip your Axe to chop trees.", "info")
		return
	end

	if not beginInteract(player) then
		return
	end
	local chopStats = ToolService.GetChopStats(player)
	local neededTier = requiredAxeTier(runtime.Kind, runtime.Scale)
	local playerTier = ToolService.getTier(player, "Axe")
	if playerTier < neededTier then
		local neededName = AXE_TIER_NAMES[neededTier] or "stronger Axe"
		local message = `This {KIND_NAMES[runtime.Kind] or "Forest"} tree is too big for your axe. Reforge the {neededName} at the Workshop Bench.`
		toast(player, message, "error")
		Net.fireClient(player, Net.Events.TreeLocked, {
			RequiredTier = neededTier,
			NeededName = neededName,
			Message = message,
		})
		return
	end

	-- Each successful swing builds progress. When no further swing arrives
	-- within CHOP_RESET_SECONDS the decay timer below restores the bar to full
	-- so a single stray chop never finishes a tree later.
	runtime.RequiredHits = requiredHitsForTree(runtime.Kind, runtime.Scale, chopStats.ChopPower)
	runtime.Hits += 1
	runtime.DecayGeneration += 1
	setTreeProgress(runtime)

	if runtime.Hits < runtime.RequiredHits then
		local decayToken = runtime.DecayGeneration
		task.delay(CHOP_RESET_SECONDS, function()
			if not runtime.Available then
				return
			end
			if runtime.DecayGeneration ~= decayToken then
				return
			end
			if runtime.Hits > 0 then
				resetTreeProgress(runtime)
			end
		end)
		return
	end

	-- Final swing: fell the tree and pay out the material bundle.
	runtime.Available = false
	runtime.Generation += 1
	runtime.Hits = 0
	runtime.DecayGeneration += 1
	setTreeProgress(runtime)
	local generation = runtime.Generation
	if runtime.Prompt then
		runtime.Prompt.Enabled = false
	end
	runtime.Model.Parent = nil

	local rng = Random.new(math.floor(os.clock() * 1000000) % 2147483647 + player.UserId)
	local rewards = rollTreeRewards(runtime.Kind, runtime.Scale, rng, playerTier, chopStats.ChopBonus)
	local label = grantRewards(player, rewards)
	local speciesName = KIND_NAMES[runtime.Kind] or "Forest"
	toast(player, `Chopped the {speciesName} tree: {label}.`, "success")

	local woodAmount = rewards[1].Amount
	if AdminService.isAdmin(player) then
		woodAmount *= 10
	end
	EconomyService.fireWorldFeedback(player, target, "HarvestPop", `+{woodAmount} Cedar Timber`, "#d6a86a")
	OnboardingService.markStep(player, "explore_the_cove")

	local model = runtime.Model
	local prompt = runtime.Prompt
	local folder = forestFolder
	task.delay(rng:NextNumber(28, 50), function()
		if runtime.Generation ~= generation then
			return
		end
		runtime.Available = true
		runtime.Hits = 0
		runtime.DecayGeneration += 1
		setTreeProgress(runtime)
		model.Parent = folder
		if prompt then
			prompt.Enabled = true
		end
	end)
	treesById[runtime.TreeId] = runtime
end

local visualRng = Random.new(777001)

local function spawnTree(
	folder: Folder,
	x: number,
	z: number,
	y: number,
	kind: TreeModels.TreeKind,
	scale: number,
	choppable: boolean
): TreeRuntime?
	local model = TreeModels.spawnScaled(folder, Vector3.new(x, y, z), visualRng, kind, scale)
	table.insert(placedTreePositions, Vector3.new(x, y, z))
	totalTreeCount += 1

	if not choppable then
		return nil
	end

	choppableTreeCount += 1
	local treeId = `tree_{choppableTreeCount}`
	local requiredTier = requiredAxeTier(kind, scale)
	model:SetAttribute("Choppable", true)
	model:SetAttribute("TreeId", treeId)
	model:SetAttribute("RequiredAxeTier", requiredTier)
	model:SetAttribute("TreeScale", scale)

	local anchor: BasePart? = nil
	local trunk = model:FindFirstChild("Trunk", true)
	if trunk and trunk:IsA("BasePart") then
		anchor = trunk
	end
	if not anchor then
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") then
				anchor = descendant
				break
			end
		end
	end
	if not anchor then
		return nil
	end

	local speciesName = KIND_NAMES[kind] or "Forest"
	local prompt = newPrompt("ChopTree", "Chop Tree", `{speciesName} Tree`, 11)
	prompt:SetAttribute("RequiredAxeTier", requiredTier)
	prompt.Parent = anchor

	-- Floating chop-progress bar: hidden until the first swing, shown to the
	-- chopping player (local-only BillboardGui visibility), and reset by the
	-- server after CHOP_RESET_SECONDS of inactivity.
	local progressGui = Instance.new("BillboardGui")
	progressGui.Name = "ChopProgress"
	progressGui.Size = UDim2.fromOffset(170, 42)
	progressGui.StudsOffsetWorldSpace = Vector3.new(0, 4.5 * scale, 0)
	progressGui.AlwaysOnTop = true
	progressGui.LightInfluence = 0
	progressGui.MaxDistance = 150
	progressGui.Active = false
	progressGui.Enabled = false
	progressGui.Parent = anchor

	local progressLabel = Instance.new("TextLabel")
	progressLabel.Name = "Label"
	progressLabel.Size = UDim2.new(1, 0, 0, 22)
	progressLabel.BackgroundTransparency = 1
	progressLabel.BorderSizePixel = 0
	progressLabel.Font = Enum.Font.GothamBold
	progressLabel.Text = `${speciesName}`
	progressLabel.TextColor3 = Color3.fromRGB(247, 241, 228)
	progressLabel.TextStrokeColor3 = Color3.fromRGB(38, 36, 32)
	progressLabel.TextStrokeTransparency = 0
	progressLabel.TextSize = 14
	progressLabel.TextXAlignment = Enum.TextXAlignment.Center
	progressLabel.TextYAlignment = Enum.TextYAlignment.Center
	progressLabel.Parent = progressGui

	local progressBack = Instance.new("Frame")
	progressBack.Name = "Back"
	progressBack.Position = UDim2.fromOffset(4, 24)
	progressBack.Size = UDim2.new(1, -8, 0, 14)
	progressBack.BackgroundColor3 = Color3.fromRGB(46, 42, 36)
	progressBack.BackgroundTransparency = 0.08
	progressBack.BorderSizePixel = 0
	progressBack.Parent = progressGui
	local backCorner = Instance.new("UICorner")
	backCorner.CornerRadius = UDim.new(0, 7)
	backCorner.Parent = progressBack
	local backStroke = Instance.new("UIStroke")
	backStroke.Color = Color3.fromRGB(247, 241, 228)
	backStroke.Thickness = 1.2
	backStroke.Transparency = 0.25
	backStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	backStroke.Parent = progressBack

	local progressFill = Instance.new("Frame")
	progressFill.Name = "Fill"
	progressFill.Size = UDim2.fromScale(0, 1)
	progressFill.BackgroundColor3 = Color3.fromRGB(151, 184, 122)
	progressFill.BorderSizePixel = 0
	progressFill.Parent = progressBack
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 6)
	fillCorner.Parent = progressFill

	local runtime: TreeRuntime = {
		Model = model,
		Prompt = prompt,
		TreeId = treeId,
		Kind = kind,
		Scale = scale,
		X = x,
		Y = y,
		Z = z,
		Available = true,
		Generation = 0,
		RequiredHits = requiredHitsForTree(kind, scale, 1),
		Hits = 0,
		DecayGeneration = 0,
		ProgressGui = progressGui,
		ProgressFill = progressFill,
		ProgressLabel = progressLabel,
	}
	treesById[treeId] = runtime
	prompt.Triggered:Connect(function(player: Player)
		handleChop(runtime, player)
	end)
	return runtime
end

local function pickKind(rng: Random): TreeModels.TreeKind
	local roll = rng:NextNumber()
	local cumulative = 0
	for _, entry in KIND_WEIGHTS do
		cumulative += entry.Weight
		if roll < cumulative then
			return entry.Kind
		end
	end
	return "broadleaf"
end

local function rollScale(kind: TreeModels.TreeKind, rng: Random): number
	if kind == "bush" or kind == "fern" then
		return rng:NextNumber(0.9, 1.7)
	end
	if kind == "dead" then
		return rng:NextNumber(0.8, 1.5)
	end
	if rng:NextNumber() < 0.15 then
		return rng:NextNumber(1.7, 2.6)
	end
	return rng:NextNumber(0.8, 1.7)
end

-- Wild material caches ------------------------------------------------------

local function rollCacheRewards(rng: Random): { Reward }
	local roll = rng:NextNumber()
	local materialId = "mat_wood"
	if roll < 0.40 then
		materialId = "mat_wood"
	elseif roll < 0.64 then
		materialId = "mat_fiber"
	elseif roll < 0.80 then
		materialId = "mat_stone"
	elseif roll < 0.92 then
		materialId = "mat_resin"
	else
		materialId = "mat_hardwood"
	end
	local rewards: { Reward } = { { Id = materialId, Amount = rng:NextInteger(1, 2) } }
	if rng:NextNumber() < 0.35 then
		local secondId = if rng:NextNumber() < 0.6 then "mat_wood" else "mat_fiber"
		table.insert(rewards, { Id = secondId, Amount = 1 })
	end
	return rewards
end

local function handleCache(runtime: CacheRuntime, player: Player)
	if not runtime.Available then
		return
	end
	if not beginInteract(player) then
		return
	end
	local root = playerRoot(player)
	if not root then
		return
	end
	local target = runtime.BasePos + Vector3.new(0, 1, 0)
	if (root.Position - target).Magnitude > CACHE_DISTANCE then
		toast(player, "Move closer to gather those supplies.", "info")
		return
	end

	runtime.Available = false
	runtime.Generation += 1
	local generation = runtime.Generation
	if runtime.Prompt then
		runtime.Prompt.Enabled = false
	end
	runtime.Model.Parent = nil

	local rng = Random.new(math.floor(os.clock() * 1000000 + 12345) % 2147483647 + player.UserId)
	local rewards = rollCacheRewards(rng)
	local label = grantRewards(player, rewards)
	toast(player, `Gathered {label} from a wild material cache.`, "success")

	local firstItem = ItemsConfig.get(rewards[1].Id)
	local firstName = if firstItem then firstItem.DisplayName else rewards[1].Id
	local firstAmount = rewards[1].Amount
	if AdminService.isAdmin(player) then
		firstAmount *= 10
	end
	EconomyService.fireWorldFeedback(player, target + Vector3.new(0, 1.5, 0), "ForagePick", `+{firstAmount} {firstName}`, "#d6a86a")

	local model = runtime.Model
	local prompt = runtime.Prompt
	local folder = forestFolder
	task.delay(rng:NextNumber(26, 45), function()
		if runtime.Generation ~= generation then
			return
		end
		runtime.Available = true
		model.Parent = folder
		if prompt then
			prompt.Enabled = true
		end
	end)
end

local CACHE_WOOD = Color3.fromRGB(170, 133, 94)
local CACHE_DARK = Color3.fromRGB(110, 82, 56)
local CACHE_GEM = Color3.fromRGB(255, 205, 100)
local CACHE_LEAF = Color3.fromRGB(96, 138, 86)

local function buildCacheModel(folder: Folder, pos: Vector3, variant: number, rng: Random): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "WildSupplyCache"
	model.Parent = folder
	local anchor: BasePart

	if variant == 1 then
		-- Woven basket with a leafy top.
		local body = makePart(
			model,
			"CacheBody",
			Vector3.new(1.25, 1.9, 1.9),
			CFrame.new(0, 0.65, 0) * CFrame.Angles(0, 0, math.rad(90)),
			CACHE_WOOD,
			Enum.Material.WoodPlanks,
			Enum.PartType.Cylinder,
			false
		)
		makePart(model, "CacheRim", Vector3.new(0.18, 2.05, 2.05), CFrame.new(0, 1.3, 0) * CFrame.Angles(0, 0, math.rad(90)), CACHE_DARK, Enum.Material.Wood, Enum.PartType.Cylinder, false)
		makePart(model, "CacheLeaf", Vector3.new(1.3, 0.75, 1.3), CFrame.new(0, 1.45, 0), CACHE_LEAF, Enum.Material.Grass, Enum.PartType.Ball, false)
		anchor = body
	elseif variant == 2 then
		-- Travel satchel with flap and strap.
		local body = makePart(model, "CacheBody", Vector3.new(1.7, 1.3, 0.8), CFrame.new(0, 0.8, 0), Color3.fromRGB(158, 122, 82), Enum.Material.Fabric, nil, false)
		makePart(model, "CacheFlap", Vector3.new(1.75, 0.5, 0.85), CFrame.new(0, 1.4, -0.05) * CFrame.Angles(math.rad(10), 0, 0), CACHE_DARK, Enum.Material.Fabric, nil, false)
		makePart(model, "CacheStrap", Vector3.new(0.22, 1.1, 0.1), CFrame.new(0, 0.95, -0.46), CACHE_DARK, Enum.Material.Fabric, nil, false)
		makePart(model, "CachePocket", Vector3.new(0.7, 0.55, 0.25), CFrame.new(-0.45, 0.55, -0.5), CACHE_WOOD, Enum.Material.Fabric, nil, false)
		anchor = body
	elseif variant == 3 then
		-- Bundled logs tied with twine bands.
		local logA = makePart(model, "CacheBody", Vector3.new(2.4, 0.55, 0.55), CFrame.new(-0.3, 0.35, 0) * CFrame.Angles(0, math.rad(90), 0), CACHE_WOOD, Enum.Material.Wood, Enum.PartType.Cylinder, false)
		makePart(model, "CacheLog", Vector3.new(2.4, 0.55, 0.55), CFrame.new(0.3, 0.35, 0) * CFrame.Angles(0, math.rad(90), 0), CACHE_DARK, Enum.Material.Wood, Enum.PartType.Cylinder, false)
		makePart(model, "CacheLogTop", Vector3.new(2.3, 0.5, 0.5), CFrame.new(0, 0.82, 0) * CFrame.Angles(0, math.rad(90), 0), CACHE_WOOD, Enum.Material.Wood, Enum.PartType.Cylinder, false)
		for _, z in { -0.7, 0.7 } do
			makePart(model, "CacheBand", Vector3.new(1.35, 1.2, 0.18), CFrame.new(0, 0.55, z), CACHE_DARK, Enum.Material.Fabric, nil, false)
		end
		anchor = logA
	else
		-- Cairn of river stones with a sprout on top.
		local body = makePart(model, "CacheBody", Vector3.new(1.7, 0.95, 1.45), CFrame.new(0, 0.42, 0), Color3.fromRGB(136, 136, 126), Enum.Material.Slate, Enum.PartType.Ball, false)
		makePart(model, "CacheStoneMid", Vector3.new(1.2, 0.75, 1.05), CFrame.new(0.15, 0.95, 0.1), Color3.fromRGB(152, 150, 140), Enum.Material.Slate, Enum.PartType.Ball, false)
		makePart(model, "CacheStoneTop", Vector3.new(0.75, 0.55, 0.7), CFrame.new(-0.1, 1.4, -0.05), Color3.fromRGB(170, 168, 156), Enum.Material.Slate, Enum.PartType.Ball, false)
		makePart(model, "CacheSprout", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0.4, 1.35, 0.35), CACHE_LEAF, Enum.Material.Grass, Enum.PartType.Ball, false)
		anchor = body
	end

	-- Small golden marker gem so caches read as intentional pickups.
	local gem = makePart(model, "CacheGem", Vector3.new(0.34, 0.34, 0.34), CFrame.new(0, 1.75, 0) * CFrame.Angles(0, math.rad(45), 0), CACHE_GEM, Enum.Material.Neon, nil, false)
	gem.CanQuery = false
	gem.CastShadow = false

	-- Pivot first (the model's origin is the ground point the parts were
	-- authored around), then name the PrimaryPart: setting it beforehand
	-- would pivot around the anchor part and sink the cache by its offset.
	model:PivotTo(CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	model.PrimaryPart = anchor
	return model, anchor
end

-- Heartwood Grove -----------------------------------------------------------
-- A ring of standing stones around an ancient glowing Heartwood tree, with a
-- small shrine pedestal. The first player to inspect the shrine per profile
-- receives the unique Heartwood Bloom discovery; the Journal entry is the
-- persistent record, so the bloom can never be farmed twice.

local function handleShrine(player: Player)
	if not beginInteract(player) then
		return
	end
	local root = playerRoot(player)
	if not root then
		return
	end
	if (root.Position - (shrinePosition + Vector3.new(0, 2, 0))).Magnitude > SHRINE_DISTANCE then
		toast(player, "Step closer to the Whispering Heartwood.", "info")
		return
	end
	local data = DataService.getData(player)
	if not data then
		return
	end
	if data.Journal[HEARTWOOD_ITEM_ID] ~= nil then
		toast(player, "The Heartwood hums a soft, golden note. Your bloom rests safely in your satchel.", "success")
		return
	end

	InventoryService.add(player, HEARTWOOD_ITEM_ID, 1, false)
	InventoryService.add(player, "mat_hardwood", 4, false)
	InventoryService.add(player, "mat_resin", 2, false)
	InventoryService.sync(player)
	JournalService.RecordDiscovery(player, HEARTWOOD_ITEM_ID)
	toast(player, "You found the legendary Heartwood Bloom beneath the ancient tree!", "success")
	EconomyService.fireWorldFeedback(player, shrinePosition + Vector3.new(0, 4, 0), "ForagePick", "+ Heartwood Bloom", "#ffd873")
	OnboardingService.markStep(player, "explore_the_cove")
end

local function addSignFace(parent: Instance, board: BasePart, offsetZ: number, face: Enum.NormalId, panelName: string, guiName: string, text: string)
	local panel = makePart(parent, panelName, Vector3.new(5.6, 1.6, 0.08), board.CFrame * CFrame.new(0, 0, offsetZ), Color3.fromRGB(247, 241, 228), Enum.Material.SmoothPlastic, nil, false)
	local surface = Instance.new("SurfaceGui")
	surface.Name = guiName
	surface.Adornee = panel
	surface.Face = face
	surface.LightInfluence = 0
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(840, 240)
	surface.Parent = panel

	local trim = Instance.new("Frame")
	trim.Size = UDim2.new(1, 0, 0, 10)
	trim.BackgroundColor3 = Color3.fromRGB(121, 150, 112)
	trim.BorderSizePixel = 0
	trim.Parent = surface

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -44, 0, 120)
	title.Position = UDim2.fromOffset(22, 40)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.Text = text
	title.TextColor3 = Color3.fromRGB(58, 56, 50)
	title.TextSize = 64
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextYAlignment = Enum.TextYAlignment.Center
	title.Parent = surface
end

local function buildHeartwoodGrove(folder: Folder, params: RaycastParams, baseY: number)
	local rng = Random.new(424242)
	local centreY = groundYAt(params, GROVE_X, GROVE_Z) or baseY
	local centre = Vector3.new(GROVE_X, centreY, GROVE_Z)

	local grove = Instance.new("Model")
	grove.Name = "HeartwoodGrove"
	grove.Parent = folder

	-- Sandy path from the forest travel arrival to the clearing, in short
	-- level segments so it follows the foothill slope in steps.
	local arrivalY = groundYAt(params, ARRIVAL_X, ARRIVAL_Z) or baseY
	local arrival = Vector3.new(ARRIVAL_X, arrivalY, ARRIVAL_Z)
	local segments = 7
	for index = 0, segments - 1 do
		local t0 = index / segments
		local t1 = (index + 1) / segments
		local from = arrival:Lerp(centre, t0)
		local to = arrival:Lerp(centre, t1)
		local midY = groundYAt(params, (from.X + to.X) * 0.5, (from.Z + to.Z) * 0.5) or baseY
		local mid = Vector3.new((from.X + to.X) * 0.5, midY + 0.07, (from.Z + to.Z) * 0.5)
		local length = math.sqrt((to.X - from.X) * (to.X - from.X) + (to.Z - from.Z) * (to.Z - from.Z))
		makePart(
			grove,
			"GrovePath",
			Vector3.new(5, 0.14, length + 1.2),
			CFrame.lookAt(mid, Vector3.new(to.X, midY + 0.07, to.Z)),
			Color3.fromRGB(204, 181, 140),
			Enum.Material.Sand,
			nil,
			false
		)
	end

	-- Clearing patches under the stones, each seated on its own ground ray
	-- so the apron follows the foothill slope instead of floating as one disc.
	for ix = -2, 2 do
		for iz = -2, 2 do
			local px = GROVE_X + ix * 5.4
			local pz = GROVE_Z + iz * 5.4
			local py = groundYAt(params, px, pz) or centreY
			local patch = makePart(grove, "GroveClearing", Vector3.new(5.5, 0.12, 5.5), CFrame.new(px, py + 0.06, pz), Color3.fromRGB(198, 176, 138), Enum.Material.Sand, nil, false)
			patch.CastShadow = false
		end
	end

	-- Ring of standing stones.
	for index = 1, 7 do
		local angle = (index / 7) * math.pi * 2 + 0.35
		local sx = GROVE_X + math.cos(angle) * 11
		local sz = GROVE_Z + math.sin(angle) * 11
		local sy = groundYAt(params, sx, sz) or centreY
		local height = rng:NextNumber(5, 8)
		local stone = makePart(
			grove,
			"StandingStone",
			Vector3.new(2.1, height, 1.4),
			CFrame.new(sx, sy + height * 0.5 - 0.5, sz) * CFrame.Angles(0, -angle + math.pi / 2, rng:NextNumber(-0.06, 0.06)),
			Color3.fromRGB(124, 122, 112),
			Enum.Material.Slate,
			nil,
			true
		)
		stone.CanQuery = true
	end

	-- The ancient Heartwood tree: massive trunk, buttress roots, branches,
	-- a golden-teal canopy, glowing rune insets, and hanging light orbs.
	local bark = Color3.fromRGB(110, 84, 58)
	local trunk = makePart(grove, "HeartwoodTrunk", Vector3.new(17, 5.6, 5.6), CFrame.new(centre + Vector3.new(0, 8.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), bark, Enum.Material.Wood, Enum.PartType.Cylinder, true)
	local glow = Instance.new("PointLight")
	glow.Name = "HeartwoodGlow"
	glow.Color = Color3.fromRGB(255, 190, 100)
	glow.Brightness = 3
	glow.Range = 34
	glow.Shadows = false
	glow.Parent = trunk

	for index = 1, 5 do
		local angle = (index / 5) * math.pi * 2 + 0.6
		local rx = GROVE_X + math.cos(angle) * 3.1
		local rz = GROVE_Z + math.sin(angle) * 3.1
		makePart(
			grove,
			"HeartwoodRoot",
			Vector3.new(1.5, 3.2, 3.4),
			CFrame.new(rx, centreY + 1.2, rz) * CFrame.Angles(0, -angle, 0),
			bark,
			Enum.Material.Wood,
			nil,
			true
		)
	end

	local canopyColors = {
		Color3.fromRGB(96, 150, 110),
		Color3.fromRGB(84, 168, 150),
		Color3.fromRGB(150, 178, 96),
		Color3.fromRGB(190, 170, 90),
	}
	for index = 1, 8 do
		local angle = (index / 8) * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		local radius = rng:NextNumber(3, 8)
		local cx = GROVE_X + math.cos(angle) * radius
		local cz = GROVE_Z + math.sin(angle) * radius
		local cy = centreY + rng:NextNumber(17, 24)
		local size = rng:NextNumber(7.5, 11.5)
		local canopy = makePart(
			grove,
			"HeartwoodCanopy",
			Vector3.new(size, size * 0.75, size),
			CFrame.new(cx, cy, cz),
			canopyColors[(index % #canopyColors) + 1],
			Enum.Material.Grass,
			Enum.PartType.Ball,
			false
		)
		canopy.CanQuery = false
		tubeBetween(
			grove,
			"HeartwoodBranch",
			Vector3.new(GROVE_X, centreY + 13, GROVE_Z),
			Vector3.new(cx, cy - size * 0.2, cz),
			1.1,
			bark,
			Enum.Material.Wood
		)
		if index <= 5 then
			local orb = makePart(
				grove,
				"HeartwoodOrb",
				Vector3.new(0.55, 0.55, 0.55),
				CFrame.new(GROVE_X + math.cos(angle) * (radius + 2.5), centreY + rng:NextNumber(13, 16), GROVE_Z + math.sin(angle) * (radius + 2.5)),
				Color3.fromRGB(255, 214, 130),
				Enum.Material.Neon,
				Enum.PartType.Ball,
				false
			)
			orb.CanQuery = false
			orb.CastShadow = false
		end
	end

	-- Spiralling neon runes up the trunk.
	for index = 1, 10 do
		local angle = index * 0.9
		local heightY = centreY + 2 + index * 1.15
		local rx = GROVE_X + math.cos(angle) * 2.95
		local rz = GROVE_Z + math.sin(angle) * 2.95
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local rune = makePart(
			grove,
			"HeartwoodRune",
			Vector3.new(0.3, 1.15, 0.12),
			CFrame.lookAt(Vector3.new(rx, heightY, rz), Vector3.new(rx, heightY, rz) + outward),
			if index % 2 == 0 then Color3.fromRGB(90, 230, 200) else Color3.fromRGB(255, 200, 96),
			Enum.Material.Neon,
			nil,
			false
		)
		rune.CanQuery = false
		rune.CastShadow = false
	end

	-- Shrine pedestal with the glowing bloom, on the arrival side of the tree.
	local toArrival = (arrival - centre)
	toArrival = Vector3.new(toArrival.X, 0, toArrival.Z)
	local towardArrival = if toArrival.Magnitude > 0.01 then toArrival.Unit else Vector3.new(0, 0, -1)
	local shrineXZ = Vector3.new(GROVE_X, 0, GROVE_Z) + towardArrival * 6.5
	local shrineY = groundYAt(params, shrineXZ.X, shrineXZ.Z) or centreY
	shrinePosition = Vector3.new(shrineXZ.X, shrineY, shrineXZ.Z)
	local shrineFace = CFrame.lookAt(
		Vector3.new(shrineXZ.X, shrineY, shrineXZ.Z),
		Vector3.new(arrival.X, shrineY, arrival.Z)
	)
	local pedestal = makePart(grove, "ShrinePedestal", Vector3.new(2.4, 1.1, 1.6), shrineFace * CFrame.new(0, 0.55, 0), Color3.fromRGB(124, 122, 112), Enum.Material.Slate, nil, true)
	makePart(grove, "ShrineSlab", Vector3.new(2.8, 0.25, 2.0), shrineFace * CFrame.new(0, 1.2, 0), Color3.fromRGB(140, 138, 128), Enum.Material.Slate, nil, true)
	makePart(grove, "ShrineStem", Vector3.new(0.14, 1.0, 0.14), shrineFace * CFrame.new(0, 1.8, 0) * CFrame.Angles(math.rad(12), 0, 0), Color3.fromRGB(96, 138, 86), Enum.Material.Grass, Enum.PartType.Cylinder, false)
	local bloomCore = makePart(grove, "ShrineBloom", Vector3.new(0.5, 0.5, 0.5), shrineFace * CFrame.new(0, 2.4, -0.1), Color3.fromRGB(255, 205, 110), Enum.Material.Neon, Enum.PartType.Ball, false)
	bloomCore.CanQuery = false
	bloomCore.CastShadow = false
	for index = 1, 5 do
		local petalAngle = (index / 5) * math.pi * 2
		local petal = makePart(
			grove,
			"ShrinePetal",
			Vector3.new(0.42, 0.14, 0.7),
			shrineFace * CFrame.new(math.cos(petalAngle) * 0.55, 2.3, -0.1 + math.sin(petalAngle) * 0.55) * CFrame.Angles(0, -petalAngle, 0),
			Color3.fromRGB(240, 170, 190),
			Enum.Material.Neon,
			nil,
			false
		)
		petal.CanQuery = false
		petal.CastShadow = false
	end

	local shrinePrompt = newPrompt("InspectHeartwoodShrine", "Inspect Heartwood Shrine", "Whispering Heartwood", 11)
	shrinePrompt.Parent = pedestal
	shrinePrompt.Triggered:Connect(function(player: Player)
		handleShrine(player)
	end)

	-- Raised double-sided signpost where the path meets the clearing.
	local signXZ = arrival:Lerp(centre, 0.82)
	local signY = groundYAt(params, signXZ.X, signXZ.Z) or baseY
	local signBase = CFrame.lookAt(Vector3.new(signXZ.X, signY, signXZ.Z), Vector3.new(arrival.X, signY, arrival.Z))
	makePart(grove, "GroveSignPost", Vector3.new(0.45, 7, 0.45), signBase * CFrame.new(0, 3.5, 0.2), bark, Enum.Material.Wood, nil, true)
	local board = makePart(grove, "GroveSignBoard", Vector3.new(6.2, 1.9, 0.3), signBase * CFrame.new(0, 5.7, 0), Color3.fromRGB(122, 91, 62), Enum.Material.WoodPlanks, nil, true)
	addSignFace(grove, board, -0.2, Enum.NormalId.Front, "GroveSignPanel", "GroveSignText", "HEARTWOOD GROVE")
	addSignFace(grove, board, 0.2, Enum.NormalId.Back, "GroveSignPanelBack", "GroveSignTextBack", "HEARTWOOD GROVE")
end

-- Scatter -------------------------------------------------------------------

local HAND_TREES: { { X: number, Z: number, Kind: TreeModels.TreeKind, Scale: number } } = {
	-- Just outside the farm fence so chopping is tryable within a short walk.
	{ X = -68, Z = 10, Kind = "pine", Scale = 1.3 },
	{ X = 68, Z = -18, Kind = "broadleaf", Scale = 1.2 },
	{ X = -62, Z = -38, Kind = "birch", Scale = 1.1 },
	{ X = 64, Z = 42, Kind = "maple", Scale = 1.25 },
	-- Market outskirts.
	{ X = -62, Z = 180, Kind = "cherry", Scale = 1.15 },
	{ X = 62, Z = 165, Kind = "pine", Scale = 1.35 },
	{ X = -58, Z = 225, Kind = "wide", Scale = 1.3 },
	{ X = 58, Z = 222, Kind = "tall", Scale = 1.2 },
	-- Shelter meadow edges (west, north, and south of the district).
	{ X = 145, Z = -60, Kind = "pine", Scale = 1.25 },
	{ X = 148, Z = 80, Kind = "broadleaf", Scale = 1.2 },
	{ X = 148, Z = 220, Kind = "birch", Scale = 1.15 },
	{ X = 300, Z = 390, Kind = "pine", Scale = 1.3 },
	{ X = 450, Z = 392, Kind = "maple", Scale = 1.2 },
	{ X = 300, Z = -250, Kind = "cherry", Scale = 1.1 },
	{ X = 420, Z = -252, Kind = "wide", Scale = 1.25 },
	-- Dense ring around the forest travel arrival.
	{ X = 28, Z = 512, Kind = "pine", Scale = 1.5 },
	{ X = -30, Z = 508, Kind = "broadleaf", Scale = 1.4 },
	{ X = 38, Z = 488, Kind = "birch", Scale = 1.3 },
	{ X = -40, Z = 485, Kind = "maple", Scale = 1.35 },
	{ X = 18, Z = 535, Kind = "tall", Scale = 1.5 },
	{ X = -22, Z = 538, Kind = "pine", Scale = 1.45 },
	{ X = 48, Z = 520, Kind = "cherry", Scale = 1.3 },
	{ X = -52, Z = 530, Kind = "wide", Scale = 1.4 },
}

local HAND_CACHES: { Vector3 } = {
	Vector3.new(-70, 0, 20),
	Vector3.new(72, 0, -30),
	Vector3.new(-68, 0, -48),
	Vector3.new(-32, 0, 90),
	Vector3.new(32, 0, 120),
	Vector3.new(-64, 0, 190),
	Vector3.new(66, 0, 205),
	Vector3.new(145, 0, -20),
	Vector3.new(145, 0, 140),
	Vector3.new(-20, 0, 5),
	Vector3.new(20, 0, 470),
	Vector3.new(-25, 0, 455),
	Vector3.new(14, 0, 486),
	Vector3.new(300, 0, -248),
}

local function tooCloseToPlaced(x: number, z: number, minDistance: number): boolean
	for _, other in placedTreePositions do
		if distance2D(x, z, other.X, other.Z) < minDistance then
			return true
		end
	end
	return false
end

local function tryScatterCache(
	folder: Folder,
	positions: { Vector3 },
	params: RaycastParams,
	baseY: number,
	x: number,
	z: number,
	rng: Random
): boolean
	if z < -88 then
		return false
	end
	if insideExclusion(x, z, 12) then
		return false
	end
	if distance2D(x, z, GROVE_X, GROVE_Z) < 9 then
		return false
	end
	for _, other in positions do
		if distance2D(x, z, other.X, other.Z) < MIN_CACHE_SPACING then
			return false
		end
	end
	local y = groundYAt(params, x, z)
	if not y then
		return false
	end
	if y - baseY > 60 then
		return false
	end
	table.insert(positions, Vector3.new(x, y, z))
	local cacheId = `cache_{#positions}`
	local model, anchor = buildCacheModel(folder, Vector3.new(x, y, z), rng:NextInteger(1, 4), rng)
	local prompt = newPrompt("GatherSupplies", "Gather Materials", "Wild Material Cache", 10)
	prompt.Parent = anchor
	local runtime: CacheRuntime = {
		Model = model,
		Prompt = prompt,
		CacheId = cacheId,
		BasePos = Vector3.new(x, y, z),
		Available = true,
		Generation = 0,
	}
	cachesById[cacheId] = runtime
	prompt.Triggered:Connect(function(player: Player)
		handleCache(runtime, player)
	end)
	return true
end

function ForestService.init()
	if initialised then
		return
	end
	initialised = true

	local folder = ensureForestFolder()
	local params = makeRaycastParams(folder)
	local baseY = groundYAt(params, 0, 0) or 0

	buildHeartwoodGrove(folder, params, baseY)

	-- Caches scatter first so tree placement can keep clear of them.
	local cacheRng = Random.new(987654)
	local cacheSpotList: { Vector3 } = {}
	for _, point in HAND_CACHES do
		tryScatterCache(folder, cacheSpotList, params, baseY, point.X, point.Z, cacheRng)
	end
	local cacheAttempts = 0
	while #cacheSpotList < TARGET_CACHE_COUNT and cacheAttempts < 5000 do
		cacheAttempts += 1
		local x = cacheRng:NextNumber(-620, 620)
		local z = cacheRng:NextNumber(-80, 620)
		tryScatterCache(folder, cacheSpotList, params, baseY, x, z, cacheRng)
	end
	cachePositions = cacheSpotList

	-- Hand-placed choppable trees near the districts and the forest arrival.
	for _, hand in HAND_TREES do
		if hand.Z >= -88 and not insideExclusion(hand.X, hand.Z, 5) and not insideClearing(hand.X, hand.Z) then
			local y = groundYAt(params, hand.X, hand.Z)
			if y and y - baseY <= MAX_TREE_ELEVATION then
				spawnTree(folder, hand.X, hand.Z, y, hand.Kind, hand.Scale, true)
			end
		end
	end

	-- Grid candidates across the whole landmass, shuffled so the density
	-- cap fills uniformly instead of favouring one corner.
	local rng = Random.new(20261217)
	local candidates: { Candidate } = {}
	for gx = -640, 640, GRID_STEP do
		for gz = -80, 640, GRID_STEP do
			local x = gx + rng:NextNumber(-7, 7)
			local z = gz + rng:NextNumber(-7, 7)
			if z < -88 then
				continue
			end
			if insideExclusion(x, z, 10) then
				continue
			end
			if insideClearing(x, z) then
				continue
			end
			if distanceToGrovePath(x, z) < 6 then
				continue
			end
			local ringFactor = math.max(math.abs(x), math.abs(z)) > 520
			local density = if ringFactor then 0.78 else 0.58
			if rng:NextNumber() > density then
				continue
			end
			local y = groundYAt(params, x, z)
			if not y then
				continue
			end
			if y - baseY > MAX_TREE_ELEVATION then
				continue
			end
			if not slopeIsReasonable(params, x, z, y) then
				continue
			end
			local kind: TreeModels.TreeKind = pickKind(rng)
			table.insert(candidates, { X = x, Z = z, Y = y, Kind = kind, Scale = rollScale(kind, rng) })
		end
	end
	for index = #candidates, 2, -1 do
		local swapWith = rng:NextInteger(1, index)
		local held = candidates[index]
		candidates[index] = candidates[swapWith]
		candidates[swapWith] = held
	end

	for _, candidate in candidates do
		if totalTreeCount >= TARGET_TREE_COUNT then
			break
		end
		if tooCloseToPlaced(candidate.X, candidate.Z, MIN_TREE_SPACING) then
			continue
		end
		local nearCache = false
		for _, cachePos in cachePositions do
			if distance2D(candidate.X, candidate.Z, cachePos.X, cachePos.Z) < 7 then
				nearCache = true
				break
			end
		end
		if nearCache then
			continue
		end
		-- Every actual tree is choppable; only bushes and ferns stay scenery.
		local choppable = CHOPPABLE_KINDS[candidate.Kind] == true
		spawnTree(folder, candidate.X, candidate.Z, candidate.Y, candidate.Kind, candidate.Scale, choppable)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		lastInteractAt[player] = nil
	end)

	print(
		`[SaltpineCove][Forest] trees={totalTreeCount} choppable={choppableTreeCount} caches={#cacheSpotList} grove=({GROVE_X},{GROVE_Z})`
	)
end

return ForestService
