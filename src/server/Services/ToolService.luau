--!strict
-- Phase 4 tool progression. Tools are stored as tier numbers on the player
-- profile; this service owns upgrade validation and exposes pure stat getters
-- used by farming, fishing, and foraging. Nothing here mutates state on a
-- getter call, so Phase 5 multipliers can safely stack on top.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local EconomyConfig = require(Config:WaitForChild("EconomyConfig"))
local ToolsConfig = require(Config:WaitForChild("ToolsConfig"))
local WorldLayout = require(Config:WaitForChild("WorldLayout"))
local Utils = Shared:WaitForChild("Utils")
local Proximity = require(Utils:WaitForChild("Proximity"))

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)

local ToolService = {}

-- On the north apron of the market square, behind the stalls, so the bench and
-- its prompt never sit inside a counter or a planter.
local WORKSHOP_POSITION = WorldLayout.WorkshopPosition
local workshopSpawned = false

type Stats = {
	WaterSpeedMultiplier: number,
	WaterRadius: number,
	LuckMultiplier: number,
	SweetSpotBonus: number,
	DoubleDropChance: number,
	ChopPower: number,
	MaxTreeScale: number,
	ChopBonus: number,
}

local function tierFor(player: Player, line: string): number
	local data = DataService.getData(player)
	if not data then
		return 1
	end
	local raw = data.Tools[line]
	if typeof(raw) ~= "number" then
		return 1
	end
	return math.clamp(math.floor(raw), 1, ToolsConfig.maxTier())
end

local function statsFor(player: Player, line: string): Stats
	local def = ToolsConfig.getTier(line :: any, tierFor(player, line))
	return {
		WaterSpeedMultiplier = def and def.WaterSpeedMultiplier or 1,
		WaterRadius = def and def.WaterRadius or 0,
		LuckMultiplier = def and def.LuckMultiplier or 1,
		SweetSpotBonus = def and def.SweetSpotBonus or 0,
		DoubleDropChance = def and def.DoubleDropChance or 0,
		ChopPower = def and def.ChopPower or 1,
		MaxTreeScale = def and def.MaxTreeScale or 1.75,
		ChopBonus = def and def.ChopBonus or 0,
	}
end

function ToolService.GetWateringStats(player: Player): Stats
	return statsFor(player, "WateringCan")
end

function ToolService.GetFishingStats(player: Player): Stats
	return statsFor(player, "FishingRod")
end

function ToolService.GetForageStats(player: Player): Stats
	return statsFor(player, "ForageBasket")
end

function ToolService.GetChopStats(player: Player): Stats
	return statsFor(player, "Axe")
end

function ToolService.getTier(player: Player, line: string): number
	return tierFor(player, line)
end

local function buildSyncPayload(player: Player)
	local tiers: { [string]: number } = {}
	local stats: { [string]: Stats } = {}
	for _, line in ToolsConfig.lines() do
		local typed = line :: ToolsConfig.ToolLine
		tiers[line] = tierFor(player, typed)
		stats[line] = statsFor(player, typed)
	end
	return { Tiers = tiers, Stats = stats }
end

function ToolService.sync(player: Player)
	Net.fireClient(player, Net.Events.ToolsSync, buildSyncPayload(player))
end

local function countMaterials(player: Player, materials: { [string]: number }): boolean
	for itemId, needed in materials do
		if InventoryService.count(player, itemId) < needed then
			return false
		end
	end
	return true
end

local function tierItem(player: Player, line: string, tier: number)
	for _, otherLine in ToolsConfig.LineOrder do
		if otherLine ~= line then
			continue
		end
		local def = ToolsConfig.getTier(line :: any, tier)
		if def then
			InventoryService.add(player, def.ItemId, 1, false)
		end
	end
end

local function handleUpgrade(player: Player, rawLine: any)
	local line = typeof(rawLine) == "string" and rawLine or ""
	if not table.find(ToolsConfig.LineOrder :: { any }, line) then
		return
	end
	local toolLine = line :: ToolsConfig.ToolLine
	if not Proximity.isNear(player, WORKSHOP_POSITION, 22) then
		Net.fireClient(player, Net.Events.Toast, "Visit the Workshop Bench to upgrade tools.", "info")
		return
	end
	local current = tierFor(player, toolLine :: ToolsConfig.ToolLine)
	local nextDef = ToolsConfig.nextTier(toolLine :: any, current)
	if not nextDef then
		Net.fireClient(player, Net.Events.Toast, "That tool is already fully upgraded.", "info")
		return
	end

	local data = DataService.getData(player)
	if not data then
		return
	end

	if data.Coins < nextDef.Cost then
		Net.fireClient(player, Net.Events.Toast, `You need {nextDef.Cost - data.Coins} more Coins for the {nextDef.Name}.`, "error")
		return
	end
	if data.Coins - nextDef.Cost < EconomyConfig.MinimumCoins then
		Net.fireClient(
			player,
			Net.Events.Toast,
			`You must keep at least {EconomyConfig.MinimumCoins} Coins in reserve. Grow and sell a crop first.`,
			"info"
		)
		return
	end
	if not countMaterials(player, nextDef.Materials) then
		Net.fireClient(player, Net.Events.Toast, "You are missing the materials for that upgrade.", "error")
		return
	end

	-- Remove materials first; if any step fails, put back what was taken so the
	-- player never loses materials on a partially applied upgrade.
	local removed: { [string]: number } = {}
	for itemId, needed in nextDef.Materials do
		if not InventoryService.remove(player, itemId, needed, false) then
			for removedId, removedCount in removed do
				InventoryService.add(player, removedId, removedCount, false)
			end
			InventoryService.sync(player)
			Net.fireClient(player, Net.Events.Toast, "The upgrade could not be completed.", "error")
			return
		end
		removed[itemId] = needed
	end
	data.Coins -= nextDef.Cost

	;(data.Tools :: any)[toolLine] = nextDef.Tier
	local oldDef = ToolsConfig.getTier(toolLine :: any, current)
	if oldDef and oldDef.ItemId ~= nextDef.ItemId then
		InventoryService.remove(player, oldDef.ItemId, 1, false)
	end
	tierItem(player, toolLine, nextDef.Tier)

	Net.fireClient(player, Net.Events.CoinsChanged, data.Coins)
	InventoryService.sync(player)
	ToolService.sync(player)
	Net.fireClient(player, Net.Events.Toast, `Upgraded to {nextDef.Name}!`, "success")
end

local function makePart(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = true
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function connectWorkshopPrompt(prompt: ProximityPrompt)
	prompt.Triggered:Connect(function(player: Player)
		if player.Parent then
			ToolService.sync(player)
			Net.fireClient(player, Net.Events.OpenPanel, "Workshop")
		end
	end)
end

local function ensureWorkshopBench()
	if workshopSpawned then
		return
	end
	workshopSpawned = true
	local existing = Workspace:FindFirstChild("WorkshopBench")
	if existing then
		-- A saved bench from an older market layout would keep its old spot and
		-- still overlap the Selling Stand. Rebuild it when it has moved.
		local workbench = existing:FindFirstChild("Workbench", true)
		local moved = false
		if workbench and workbench:IsA("BasePart") then
			local flat = Vector3.new(workbench.Position.X, 0, workbench.Position.Z)
			moved = (flat - WORKSHOP_POSITION).Magnitude > 2
		end
		if moved then
			existing:Destroy()
		else
			-- A saved bench already exists: connect its prompt instead of
			-- silently leaving the bench inert.
			local prompt = existing:FindFirstChild("UpgradeTools", true)
			if prompt and prompt:IsA("ProximityPrompt") then
				connectWorkshopPrompt(prompt)
			else
				warn("[SaltpineCove][Tool] Existing WorkshopBench has no UpgradeTools prompt.")
			end
			return
		end
	end

	local groundY = 1
	local probe = Workspace:Raycast(Vector3.new(WORKSHOP_POSITION.X, 100, WORKSHOP_POSITION.Z), Vector3.new(0, -200, 0))
	if probe then
		groundY = probe.Position.Y
	end

	local folder = Instance.new("Folder")
	folder.Name = "WorkshopBench"
	folder.Parent = Workspace

	local base = makePart(folder, "Workbench", Vector3.new(10, 1, 5), CFrame.new(WORKSHOP_POSITION.X, groundY + 2.5, WORKSHOP_POSITION.Z), Color3.fromRGB(126, 92, 62), Enum.Material.WoodPlanks)
	makePart(folder, "BenchTop", Vector3.new(10.8, 0.6, 5.4), base.CFrame * CFrame.new(0, 0.7, 0), Color3.fromRGB(165, 132, 92), Enum.Material.Wood)
	for _, x in { -4.2, 4.2 } do
		makePart(folder, "BenchLeg", Vector3.new(0.8, 3.2, 4.2), CFrame.new(WORKSHOP_POSITION.X + x, groundY + 1.4, WORKSHOP_POSITION.Z), Color3.fromRGB(104, 76, 50), Enum.Material.Wood)
	end
	makePart(folder, "Vise", Vector3.new(1.4, 1.2, 1.2), CFrame.new(WORKSHOP_POSITION.X - 2.8, groundY + 3.3, WORKSHOP_POSITION.Z), Color3.fromRGB(88, 92, 98), Enum.Material.Metal)
	-- Rack bottom rests on the bench top (bench top is groundY + 3.0).
	makePart(folder, "ToolRack", Vector3.new(8, 2.6, 0.4), CFrame.new(WORKSHOP_POSITION.X, groundY + 4.3, WORKSHOP_POSITION.Z - 2.4), Color3.fromRGB(150, 116, 80), Enum.Material.Wood)
	makePart(folder, "BenchLantern", Vector3.new(0.8, 1.4, 0.8), CFrame.new(WORKSHOP_POSITION.X + 3.6, groundY + 4.3, WORKSHOP_POSITION.Z), Color3.fromRGB(240, 204, 132), Enum.Material.Neon)

	local prompt = Instance.new("ProximityPrompt")


	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Name = "UpgradeTools"
	prompt.ActionText = "Upgrade Tools"
	prompt.ObjectText = "Workshop Bench"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = base
	connectWorkshopPrompt(prompt)

	return base
end

function ToolService.init()
	ensureWorkshopBench()

	Net.on(Net.Events.ToolUpgradeRequest, handleUpgrade)

	DataService.onPlayerDataLoaded(function(player: Player)
		ToolService.sync(player)
	end)
	DataService.forEachLoadedPlayer(function(player: Player)
		ToolService.sync(player)
	end)
	print("[SaltpineCove][Tool] tool upgrade service ready")
end

return ToolService
