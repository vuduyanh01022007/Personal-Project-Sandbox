--!strict
-- Server-authoritative shelter system: per-player build zones, furniture
-- placement/removal, tier upgrades, lighting interactions, and persistence.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local Models = Shared:WaitForChild("Models")
local ShelterConfig = require(Config:WaitForChild("ShelterConfig"))
local WorldLayout = require(Config:WaitForChild("WorldLayout"))
local VendorModels = require(Models:WaitForChild("VendorModels"))
local FurnitureConfig = require(Config:WaitForChild("FurnitureConfig"))
local Utils = Shared:WaitForChild("Utils")
local GridMath = require(Utils:WaitForChild("GridMath"))
local FurnitureModels = require(Shared:WaitForChild("Models"):WaitForChild("FurnitureModels"))

local Proximity = require(Utils:WaitForChild("Proximity"))

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local EconomyService = require(script.Parent.EconomyService)
local OnboardingService = require(script.Parent.OnboardingService)
local ShelterBuilder = require(script.Parent.ShelterBuilder)

type ZoneRuntime = {
	Player: Player,
	Model: Model,
	Pad: BasePart,
	Furniture: Folder,
	Occupancy: { [string]: string },
	Items: { [string]: Model },
	InteriorFloor: BasePart?,
	InteriorMinX: number,
	InteriorMaxX: number,
	InteriorMinZ: number,
	InteriorMaxZ: number,
	InteriorFloorY: number,
	HasInterior: boolean,
}

local MAX_SHELTER_LANES = WorldLayout.maxShelterLanes()
local CARPENTRY_POSITION = Vector3.new(WorldLayout.MarketStallX[3], 0, WorldLayout.MarketStallZ)
local CARPENTRY_VENDOR_USER_ID = 156
local CARPENTRY_VENDOR_ROLE = "Carpenter"
local CARPENTRY_VENDOR_POSITION = Vector3.new(
	WorldLayout.MarketStallX[3],
	0,
	WorldLayout.MarketStallZ + 3.8
)

local zonesByUserId: { [number]: ZoneRuntime } = {}
local laneByUserId: { [number]: number } = {}
local nextLane = 0
local connectedPrompts: { [ProximityPrompt]: boolean } = {}
local initialised = false

local ShelterService = {}

local function toast(player: Player, message: string, tone: Types.ToastTone?)
	Net.fireClient(player, Net.Events.Toast, message, tone or "info")
end

local function isVisiting(player: Player): boolean
	return player:GetAttribute("VisitingUserId") ~= nil
end

local function playerRootPosition(player: Player): Vector3?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function getTierDef(tier: number): Types.ShelterTierDef
	return ShelterConfig.get(tier) or ShelterConfig.Tiers[1]
end

local function countPlaced(data: Types.PlayerData): number
	local count = 0
	for _ in data.Shelter.PlacedItems do
		count += 1
	end
	return count
end

local function computeComfort(data: Types.PlayerData): number
	local comfort = 0
	for _, placed in data.Shelter.PlacedItems do
		local def = FurnitureConfig.get(placed.ItemId)
		if def then
			comfort += def.ComfortScore
		end
	end
	return comfort
end

local function copyPlacedItems(items: { [string]: Types.PlacedItemData }): { [string]: Types.PlacedItemData }
	local copy: { [string]: Types.PlacedItemData } = {}
	for uid, item in items do
		local state: Types.PlacedItemState = {}
		if item.State.IsLit ~= nil then
			state.IsLit = item.State.IsLit
		end
		copy[uid] = {
			Uid = item.Uid,
			ItemId = item.ItemId,
			GridX = item.GridX,
			GridZ = item.GridZ,
			Rotation = item.Rotation,
			State = state,
		}
	end
	return copy
end

local function defaultState(): Types.ShelterState
	local def = ShelterConfig.Tiers[1]
	return {
		Tier = 1,
		TierName = def.Name,
		MaxTier = ShelterConfig.MaxTier,
		GridCellsX = def.GridCellsX,
		GridCellsZ = def.GridCellsZ,
		MaxFurniture = def.MaxFurniture,
		PlacedCount = 0,
		ComfortScore = 0,
		PlacedItems = {},
		InteriorMinX = 0,
		InteriorMaxX = 0,
		InteriorMinZ = 0,
		InteriorMaxZ = 0,
		InteriorFloorY = 0,
		HasInterior = false,
	}
end

function ShelterService.getState(player: Player): Types.ShelterState
	local data = DataService.getData(player)
	if not data then
		return defaultState()
	end

	local tierDef = getTierDef(data.Shelter.Tier)
	-- Interior bounds come from the live zone (measured from the built
	-- floor); until the zone is ready they report empty, matching defaultState.
	local runtime = zonesByUserId[player.UserId]
	return {
		Tier = tierDef.Tier,
		TierName = tierDef.Name,
		MaxTier = ShelterConfig.MaxTier,
		GridCellsX = tierDef.GridCellsX,
		GridCellsZ = tierDef.GridCellsZ,
		MaxFurniture = tierDef.MaxFurniture,
		PlacedCount = countPlaced(data),
		ComfortScore = computeComfort(data),
		PlacedItems = copyPlacedItems(data.Shelter.PlacedItems),
		InteriorMinX = if runtime then runtime.InteriorMinX else 0,
		InteriorMaxX = if runtime then runtime.InteriorMaxX else 0,
		InteriorMinZ = if runtime then runtime.InteriorMinZ else 0,
		InteriorMaxZ = if runtime then runtime.InteriorMaxZ else 0,
		InteriorFloorY = if runtime then runtime.InteriorFloorY else 0,
		HasInterior = if runtime then runtime.HasInterior else false,
	}
end

-- Phase 5 hooks used by SerenityService and SocialService. These read the live
-- runtime zone rather than trusting any client-reported position.
function ShelterService.getComfortScore(player: Player): number
	local data = DataService.getData(player)
	return if data then computeComfort(data) else 0
end

function ShelterService.getRestPosition(player: Player): Vector3?
	local runtime = zonesByUserId[player.UserId]
	return if runtime then runtime.Pad.Position else nil
end

-- Rest area covers the whole pad plus a small apron, so tier-2/3 players can
-- sit at an edge or corner and still charge serenity.
function ShelterService.getRestBounds(player: Player): (Vector3?, number, number)
	local runtime = zonesByUserId[player.UserId]
	if not runtime then
		return nil, 0, 0
	end
	local pad = runtime.Pad
	return pad.Position, pad.Size.X * 0.5 + 6, pad.Size.Z * 0.5 + 6
end

-- Homestead arrival: just outside the gate on the entry path, never inside
-- the build pad or its furniture grid. The gate sits 5.2 studs south of the
-- pad's front edge and the centred entry stones step south from there
-- (centres 6.5 / 9.6 / 12.7 studs out, the last spanning to 13.85), so
-- landing 16 studs out puts the player on open ground a couple of studs
-- south of the last stone, facing through the gate at the yard and shelter.
-- This offset is clear of the gate posts, stones, bench, flower box,
-- mailbox, and yard lantern, all of which sit off the centreline or closer
-- to the pad than this.
local HOMESTEAD_ARRIVAL_OUTSIDE_FRONT = 16

-- Fast-travel arrival for a player's own homestead. The Y is the pad's
-- underside, which is the ground level the pad was built on: the landing
-- spot is off-pad grass at that height, not the raised pad top.
function ShelterService.getTravelPoint(player: Player): Vector3?
	local runtime = zonesByUserId[player.UserId]
	if not runtime then
		return nil
	end
	local pad = runtime.Pad
	return Vector3.new(
		pad.Position.X,
		pad.Position.Y - pad.Size.Y * 0.5,
		pad.Position.Z - pad.Size.Z * 0.5 - HOMESTEAD_ARRIVAL_OUTSIDE_FRONT
	)
end

-- Same arrival spot for a visiting guest, dropped in 3.2 studs above the
-- off-pad ground and turned to face through the gate at the yard/shelter.
function ShelterService.getVisitCFrame(player: Player): CFrame?
	local runtime = zonesByUserId[player.UserId]
	if not runtime then
		return nil
	end
	local pad = runtime.Pad
	local offset = CFrame.new(0, 3.2 - pad.Size.Y * 0.5, -pad.Size.Z * 0.5 - HOMESTEAD_ARRIVAL_OUTSIDE_FRONT)
		* CFrame.Angles(0, math.rad(180), 0)
	return pad.CFrame * offset
end

local function syncState(player: Player)
	Net.fireClient(player, Net.Events.ShelterStateSync, ShelterService.getState(player))
end

local function ensureShelterFolder(): Folder
	local existing = Workspace:FindFirstChild("ShelterZone")
	if existing and existing:IsA("Folder") then
		return existing
	end
	if existing then
		warn("[ShelterService] Workspace.ShelterZone was not a Folder; replacing it.")
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "ShelterZone"
	folder.Parent = Workspace
	return folder
end

local function placementOrigin(runtime: ZoneRuntime): CFrame
	return runtime.Pad.CFrame * CFrame.new(0, runtime.Pad.Size.Y / 2 + 0.02, 0)
end

-- Interior origin shares the pad's XZ lattice but sits on the house floor
-- top, so GridToWorld lands interior furniture on the floorboards.
local function interiorOrigin(runtime: ZoneRuntime): CFrame
	return runtime.Pad.CFrame * CFrame.new(0, runtime.InteriorFloorY - runtime.Pad.Position.Y, 0)
end

local function cellsInInterior(runtime: ZoneRuntime, cells: { string }): boolean
	if not runtime.HasInterior then
		return false
	end
	return GridMath.IsWithinRegion(
		cells,
		runtime.InteriorMinX,
		runtime.InteriorMaxX,
		runtime.InteriorMinZ,
		runtime.InteriorMaxZ
	)
end

-- A placement is valid when every cell lies in the yard grid OR every cell
-- lies inside the house interior. The two regions are disjoint on the
-- lattice (the gap between pad edge and house), so occupancy keys can never
-- collide across regions and pieces can move freely between them.
local function cellsAreBuildable(
	runtime: ZoneRuntime,
	cells: { string },
	tierDef: Types.ShelterTierDef
): boolean
	if GridMath.IsWithinBounds(cells, tierDef.GridCellsX / 2, tierDef.GridCellsZ / 2) then
		return true
	end
	return cellsInInterior(runtime, cells)
end

local function originForCells(runtime: ZoneRuntime, cells: { string }): CFrame
	if cellsInInterior(runtime, cells) then
		return interiorOrigin(runtime)
	end
	return placementOrigin(runtime)
end

local function makeDecorPart(
	parent: Instance,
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
	part.CanQuery = false
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Every shelter gets a small guestbook stand. The prompt only opens the social
-- panel; the server still validates whether the player may sign the book.
local function addGuestbookStand(runtime: ZoneRuntime)
	local existing = runtime.Model:FindFirstChild("GuestbookStand")
	if existing then
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = "GuestbookStand"
	model:SetAttribute("GuestbookOwnerUserId", runtime.Player.UserId)

	local pad = runtime.Pad
	local origin = pad.CFrame
		* CFrame.new(pad.Size.X * 0.5 - 5, pad.Size.Y * 0.5 - 0.4, -pad.Size.Z * 0.5 - 1.5)

	makeDecorPart(model, "BookBase", Vector3.new(2.2, 0.3, 1.7), origin * CFrame.new(0, 0.15, 0), Color3.fromRGB(126, 92, 62), Enum.Material.WoodPlanks)
	makeDecorPart(model, "BookPost", Vector3.new(0.4, 2.6, 0.4), origin * CFrame.new(0, 1.45, 0), Color3.fromRGB(101, 76, 54), Enum.Material.Wood)
	local book = makeDecorPart(
		model,
		"Guestbook",
		Vector3.new(2.1, 0.28, 1.5),
		origin * CFrame.new(0, 2.85, 0) * CFrame.Angles(math.rad(-14), 0, 0),
		Color3.fromRGB(247, 241, 228),
		Enum.Material.SmoothPlastic
	)
	makeDecorPart(model, "BookSpine", Vector3.new(2.16, 0.12, 0.18), book.CFrame * CFrame.new(0, 0.12, -0.62), Color3.fromRGB(121, 150, 112), Enum.Material.Fabric)
	makeDecorPart(model, "BookRibbon", Vector3.new(0.16, 0.08, 0.8), book.CFrame * CFrame.new(0.55, 0.16, 0), Color3.fromRGB(195, 158, 72), Enum.Material.Fabric)

	local prompt = Instance.new("ProximityPrompt")


	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Name = "GuestbookPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = `{runtime.Player.DisplayName}'s Guestbook`
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt:SetAttribute("GuestbookOwnerUserId", runtime.Player.UserId)
	book:SetAttribute("GuestbookOwnerUserId", runtime.Player.UserId)
	prompt.Parent = book
	prompt.Triggered:Connect(function(player: Player)
		if player.Parent then
			-- Walking up to a neighbour's stand should open that book, not the
			-- guest's own. The social service reads this while no visit is active.
			local targetId = runtime.Player.UserId
			player:SetAttribute("GuestbookTargetUserId", targetId)
			task.delay(30, function()
				if player.Parent and player:GetAttribute("GuestbookTargetUserId") == targetId then
					player:SetAttribute("GuestbookTargetUserId", nil)
				end
			end)
			Net.fireClient(player, Net.Events.OpenPanel, "Social")
		end
	end)

	model.Parent = runtime.Model
end

local function applyLitState(model: Model, def: Types.FurnitureDef, isLit: boolean)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("PointLight") and descendant.Name == "Glow" then
			descendant.Enabled = isLit
		elseif descendant:IsA("Fire") and descendant.Name == "Flame" then
			descendant.Enabled = isLit
		elseif descendant:IsA("BasePart") and descendant.Name == "FireCore" then
			descendant.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			descendant.Transparency = if isLit then 0 else 0.35
		elseif descendant:IsA("BasePart") and descendant.Name == "LanternGlass" then
			descendant.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			descendant.Color = def.AccentColor
		end
	end
end

local function findPromptAnchor(model: Model): BasePart?
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name ~= "Root" then
			return descendant
		end
	end
	return nil
end

local function toggleFurniture(runtime: ZoneRuntime, uid: string, player: Player)
	if isVisiting(player) then
		toast(player, "Finish your visit before rearranging your own shelter.", "info")
		return
	end
	if player.UserId ~= runtime.Player.UserId or runtime.Player ~= player then
		toast(player, "That furniture belongs to another homesteader.", "error")
		return
	end

	local data = DataService.getData(player)
	if not data then
		return
	end
	local placed = data.Shelter.PlacedItems[uid]
	if not placed then
		return
	end
	local def = FurnitureConfig.get(placed.ItemId)
	if not def or def.Interaction ~= "ToggleLight" then
		return
	end

	local current = if placed.State.IsLit ~= nil then placed.State.IsLit else def.DefaultIsLit == true
	local nextLit = not current
	placed.State.IsLit = nextLit
	local model = runtime.Items[uid]
	if model then
		applyLitState(model, def, nextLit)
		local prompt = model:FindFirstChild("FurniturePrompt", true)
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.ActionText = if nextLit then "Snuff" else "Light"
		end
	end
	syncState(player)
	toast(player, if nextLit then `{def.DisplayName} lit.` else `{def.DisplayName} snuffed.`, "info")
end

local function addFurniturePrompt(runtime: ZoneRuntime, uid: string, model: Model, def: Types.FurnitureDef, isLit: boolean)
	local anchor = findPromptAnchor(model)
	if not anchor then
		return
	end

	local prompt = Instance.new("ProximityPrompt")


	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Name = "FurniturePrompt"
	prompt.ActionText = if isLit then "Snuff" else "Light"
	prompt.ObjectText = def.DisplayName
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Parent = anchor

	prompt.Triggered:Connect(function(player: Player)
		toggleFurniture(runtime, uid, player)
	end)
end

local function spawnFurniture(
	runtime: ZoneRuntime,
	uid: string,
	placed: Types.PlacedItemData,
	tierDef: Types.ShelterTierDef
): Model?
	local def = FurnitureConfig.get(placed.ItemId)
	if not def then
		return nil
	end

	local cells = GridMath.GetOccupiedCells(placed.GridX, placed.GridZ, def.Footprint, placed.Rotation)
	if not cellsAreBuildable(runtime, cells, tierDef) then
		return nil
	end
	if GridMath.HasOverlap(cells, runtime.Occupancy) then
		return nil
	end

	local model = FurnitureModels.build(placed.ItemId)
	if not model then
		return nil
	end

	local placement = GridMath.GridToWorld(
		originForCells(runtime, cells),
		placed.GridX,
		placed.GridZ,
		def.Footprint,
		placed.Rotation
	)
	model:PivotTo(placement)
	model:SetAttribute("Uid", uid)
	model:SetAttribute("OwnerUserId", runtime.Player.UserId)
	model.Parent = runtime.Furniture
	runtime.Items[uid] = model

	for _, cell in cells do
		runtime.Occupancy[cell] = uid
	end

	if def.Interaction == "ToggleLight" then
		local isLit = if placed.State.IsLit ~= nil then placed.State.IsLit else def.DefaultIsLit == true
		placed.State.IsLit = isLit
		applyLitState(model, def, isLit)
		addFurniturePrompt(runtime, uid, model, def, isLit)
	end

	return model
end

local function removeOccupancy(runtime: ZoneRuntime, placed: Types.PlacedItemData)
	local def = FurnitureConfig.get(placed.ItemId)
	if not def then
		return
	end
	local cells = GridMath.GetOccupiedCells(placed.GridX, placed.GridZ, def.Footprint, placed.Rotation)
	for _, cell in cells do
		if runtime.Occupancy[cell] == placed.Uid then
			runtime.Occupancy[cell] = nil
		end
	end
end

local function allocateLane(userId: number): number?
	local existing = laneByUserId[userId]
	if existing ~= nil then
		return existing
	end
	local used: { [number]: boolean } = {}
	for _, lane in laneByUserId do
		used[lane] = true
	end
	for lane = 0, MAX_SHELTER_LANES - 1 do
		if not used[lane] then
			laneByUserId[userId] = lane
			if lane >= nextLane then
				nextLane = lane + 1
			end
			return lane
		end
	end
	return nil
end

local function rebuildZone(player: Player, data: Types.PlayerData)
	local existing = zonesByUserId[player.UserId]
	if existing and existing.Model.Parent then
		existing.Model:Destroy()
	end
	zonesByUserId[player.UserId] = nil

	local folder = ensureShelterFolder()
	local stale = folder:FindFirstChild(`Shelter_{player.UserId}`)
	if stale then
		stale:Destroy()
	end

	local lane = allocateLane(player.UserId)
	if not lane then
		warn(`[SaltpineCove][Shelter] No free lots for {player.Name}; shelter not built.`)
		toast(player, "This cove's shelter lots are full. Your yard will be ready on another server.", "info")
		return
	end
	local tierDef = getTierDef(data.Shelter.Tier)
	-- Lanes wrap into a 3-wide neighbourhood of nine flat lots. The shared
	-- layout keeps this grid, the terrain exclusion, and the trail in sync.
	local position = WorldLayout.shelterLanePosition(lane)
	local zoneModel, pad, furnitureFolder, interior = ShelterBuilder.buildZone(tierDef, position, player.UserId)
	zoneModel.Parent = folder

	local runtime: ZoneRuntime = {
		Player = player,
		Model = zoneModel,
		Pad = pad,
		Furniture = furnitureFolder,
		Occupancy = {},
		Items = {},
		InteriorFloor = interior.Floor,
		InteriorMinX = interior.MinX,
		InteriorMaxX = interior.MaxX,
		InteriorMinZ = interior.MinZ,
		InteriorMaxZ = interior.MaxZ,
		InteriorFloorY = interior.FloorY,
		HasInterior = interior.HasInterior,
	}
	zonesByUserId[player.UserId] = runtime

	addGuestbookStand(runtime)

	local returned = 0
	for uid, placed in data.Shelter.PlacedItems do
		local model = spawnFurniture(runtime, uid, placed, tierDef)
		if not model then
			-- Never destroy purchased furniture because a rebuild failed: give
			-- it back to the satchel so the player can place it again.
			warn(`[ShelterService] Could not restore {uid} for {player.Name}; returning it to the inventory.`)
			data.Shelter.PlacedItems[uid] = nil
			if InventoryService.add(player, placed.ItemId, 1, false) then
				returned += 1
			end
		end
	end
	if returned > 0 then
		InventoryService.sync(player)
		toast(player, `{returned} piece(s) of furniture were returned to your satchel.`, "info")
	end

	syncState(player)
end

-- Destroy a leaving player's runtime zone and release their lane for reuse.
local function releaseZone(player: Player)
	local runtime = zonesByUserId[player.UserId]
	if runtime then
		runtime.Model:Destroy()
		zonesByUserId[player.UserId] = nil
	end
	laneByUserId[player.UserId] = nil
end

local function readInteger(value: any): number?
	if typeof(value) ~= "number" then
		return nil
	end
	if value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	local integer = math.floor(value)
	if integer < -1000 or integer > 1000 then
		return nil
	end
	return integer
end

local function placeFurniture(player: Player, itemId: any, gridX: any, gridZ: any, rotation: any)
	if typeof(itemId) ~= "string" then
		return
	end
	local x = readInteger(gridX)
	local z = readInteger(gridZ)
	if not x or not z then
		return
	end
	local rotationSteps = GridMath.normalizeRotation(readInteger(rotation) or 0)

	local def = FurnitureConfig.get(itemId)
	if not def then
		toast(player, "That item cannot be placed.", "error")
		return
	end

	local data = DataService.getData(player)
	if not data then
		toast(player, "Your shelter is still being prepared.", "info")
		return
	end
	if isVisiting(player) then
		toast(player, "Finish your visit before rearranging your own shelter.", "info")
		return
	end

	local runtime = zonesByUserId[player.UserId]
	if not runtime or runtime.Player ~= player then
		toast(player, "Your shelter zone is not ready yet.", "info")
		return
	end

	local tierDef = getTierDef(data.Shelter.Tier)
	if countPlaced(data) >= tierDef.MaxFurniture then
		toast(player, "Your shelter is at its furniture limit.", "error")
		return
	end

	local cells = GridMath.GetOccupiedCells(x, z, def.Footprint, rotationSteps)
	if not cellsAreBuildable(runtime, cells, tierDef) then
		toast(player, "That spot is outside your buildable yard or house.", "error")
		return
	end
	if GridMath.HasOverlap(cells, runtime.Occupancy) then
		toast(player, "Something is already occupying that spot.", "error")
		return
	end
	if not InventoryService.has(player, itemId, 1) then
		toast(player, "You do not own that furniture.", "error")
		return
	end

	if not InventoryService.remove(player, itemId, 1, false) then
		toast(player, "Could not place that furniture.", "error")
		return
	end

	local uid = HttpService:GenerateGUID(false)
	while data.Shelter.PlacedItems[uid] do
		uid = HttpService:GenerateGUID(false)
	end

	local state: Types.PlacedItemState = {}
	if def.Interaction == "ToggleLight" then
		state.IsLit = def.DefaultIsLit == true
	end
	local placed: Types.PlacedItemData = {
		Uid = uid,
		ItemId = itemId,
		GridX = x,
		GridZ = z,
		Rotation = rotationSteps,
		State = state,
	}
	data.Shelter.PlacedItems[uid] = placed

	local model = spawnFurniture(runtime, uid, placed, tierDef)
	if not model then
		data.Shelter.PlacedItems[uid] = nil
		InventoryService.add(player, itemId, 1, false)
		InventoryService.sync(player)
		toast(player, "Could not build that furniture there.", "error")
		return
	end

	InventoryService.sync(player)
	syncState(player)
	toast(player, `Placed {def.DisplayName}.`, "success")
	local placedPos = model:GetPivot().Position
	EconomyService.fireWorldFeedback(player, placedPos + Vector3.new(0, 3, 0), "FurniturePlace", `+{def.ComfortScore} Comfort`, "#f2c75c")
	OnboardingService.markStep(player, "make_it_home")
end

local function removeFurniture(player: Player, uid: any)
	if typeof(uid) ~= "string" then
		return
	end

	local data = DataService.getData(player)
	if not data then
		return
	end
	if isVisiting(player) then
		toast(player, "Finish your visit before rearranging your own shelter.", "info")
		return
	end
	local placed = data.Shelter.PlacedItems[uid]
	if not placed then
		toast(player, "That furniture is not in your shelter.", "error")
		return
	end

	local runtime = zonesByUserId[player.UserId]
	if runtime and runtime.Player ~= player then
		toast(player, "That furniture belongs to another homesteader.", "error")
		return
	end
	local def = FurnitureConfig.get(placed.ItemId)
	local removedPos: Vector3? = nil
	if runtime then
		removeOccupancy(runtime, placed)
		local model = runtime.Items[uid]
		if model then
			removedPos = model:GetPivot().Position
			model:Destroy()
		end
		runtime.Items[uid] = nil
	end

	data.Shelter.PlacedItems[uid] = nil
	InventoryService.add(player, placed.ItemId, 1, false)
	InventoryService.sync(player)
	syncState(player)
	toast(player, if def then `Returned {def.DisplayName} to your inventory.` else "Furniture returned.", "info")
	if def then
		local rootPos = playerRootPosition(player)
		local feedbackPos = if removedPos then removedPos + Vector3.new(0, 3, 0) elseif rootPos then rootPos + Vector3.new(0, 3, 0) else nil
		if feedbackPos then
			EconomyService.fireWorldFeedback(player, feedbackPos, "FurniturePickup", def.DisplayName, "#9fd0ff")
		end
	end
end

local function moveFurniture(player: Player, uid: any, gridX: any, gridZ: any, rotation: any)
	if typeof(uid) ~= "string" or uid == "" then
		return
	end
	local x = readInteger(gridX)
	local z = readInteger(gridZ)
	if not x or not z then
		return
	end
	local rotationSteps = GridMath.normalizeRotation(readInteger(rotation) or 0)

	if isVisiting(player) then
		toast(player, "Finish your visit before rearranging your own shelter.", "info")
		return
	end

	local data = DataService.getData(player)
	if not data then
		toast(player, "Your shelter is still being prepared.", "info")
		return
	end
	local placed = data.Shelter.PlacedItems[uid]
	if not placed then
		toast(player, "That furniture is not in your shelter.", "error")
		return
	end
	local def = FurnitureConfig.get(placed.ItemId)
	if not def then
		toast(player, "That furniture cannot be moved.", "error")
		return
	end

	local runtime = zonesByUserId[player.UserId]
	if not runtime or runtime.Player ~= player then
		toast(player, "Your shelter zone is not ready yet.", "info")
		return
	end

	local tierDef = getTierDef(data.Shelter.Tier)
	local cells = GridMath.GetOccupiedCells(x, z, def.Footprint, rotationSteps)
	if not cellsAreBuildable(runtime, cells, tierDef) then
		toast(player, "That spot is outside your buildable yard or house.", "error")
		return
	end
	for _, cell in cells do
		local occupant = runtime.Occupancy[cell]
		if occupant ~= nil and occupant ~= uid then
			toast(player, "Something is already occupying that spot.", "error")
			return
		end
	end

	-- Atomic move: release the old cells, update the saved placement (Uid and
	-- State.IsLit are preserved by only touching grid/rotation), claim the new
	-- cells, and pivot the world model. Persistence flows from data on save.
	removeOccupancy(runtime, placed)
	placed.GridX = x
	placed.GridZ = z
	placed.Rotation = rotationSteps
	for _, cell in cells do
		runtime.Occupancy[cell] = uid
	end

	local model = runtime.Items[uid]
	if not model then
		for _, child in runtime.Furniture:GetChildren() do
			if child:IsA("Model") and (child:GetAttribute("Uid") == uid or child.Name == `Furniture_{uid}`) then
				model = child
				runtime.Items[uid] = child
				break
			end
		end
	end

	local origin = originForCells(runtime, cells)
	local worldCFrame = GridMath.GridToWorld(origin, x, z, def.Footprint, rotationSteps)
	if model then
		model:PivotTo(worldCFrame)
	end

	syncState(player)
	EconomyService.fireWorldFeedback(
		player,
		worldCFrame.Position + Vector3.new(0, 3, 0),
		"FurniturePlace",
		`Moved {def.DisplayName}`,
		"#9fd0ff"
	)
end

local function upgradeShelter(player: Player)
	local data = DataService.getData(player)
	if not data then
		toast(player, "Your shelter is still being prepared.", "info")
		return
	end

	if isVisiting(player) then
		toast(player, "Finish your visit before upgrading your own shelter.", "info")
		return
	end
	if not Proximity.isNear(player, CARPENTRY_POSITION, 22) then
		toast(player, "Visit the carpentry stand to upgrade your shelter.", "info")
		return
	end

	local current = getTierDef(data.Shelter.Tier)
	local nextTier = ShelterConfig.getNext(current.Tier)
	if not nextTier then
		toast(player, "Your shelter is already at the highest tier.", "info")
		return
	end

	local recipe = nextTier.UpgradeCost
	if not recipe then
		toast(player, "This upgrade is not available yet.", "error")
		return
	end

	if EconomyService.getCoins(player) < recipe.Coins then
		toast(player, `You need {recipe.Coins} Coins to upgrade your shelter.`, "error")
		return
	end
	if EconomyService.getCoins(player) - recipe.Coins < EconomyService.getMinimumCoins() then
		toast(
			player,
			`You must keep at least {EconomyService.getMinimumCoins()} Coins in reserve. Sell a harvest first.`,
			"info"
		)
		return
	end

	for itemId, quantity in recipe.Items do
		if not InventoryService.has(player, itemId, quantity) then
			toast(player, "You are missing materials for this upgrade.", "error")
			return
		end
	end

	if not EconomyService.spendCoins(player, recipe.Coins) then
		toast(player, "Could not complete the shelter upgrade.", "error")
		return
	end

	for itemId, quantity in recipe.Items do
		InventoryService.remove(player, itemId, quantity, false)
	end
	InventoryService.sync(player)

	data.Shelter.Tier = nextTier.Tier
	rebuildZone(player, data)
	toast(player, `Upgraded to {nextTier.Name}!`, "success")
	local rootPos = playerRootPosition(player)
	local feedbackPos = if rootPos then rootPos + Vector3.new(0, 3, 0) else CARPENTRY_POSITION + Vector3.new(0, 4, 0)
	EconomyService.fireWorldFeedback(player, feedbackPos, "ShelterUpgrade", nextTier.Name, "#f2c75c")
end

local function groundYAt(x: number, z: number): number
	local params = RaycastParams.new()
	local result = Workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), params)
	if result then
		return result.Position.Y
	end
	return 0
end

local function loadCarpentryAvatar(): Model?
	for attempt = 1, 3 do
		local ok, result = pcall(function()
			return Players:CreateHumanoidModelFromUserIdAsync(CARPENTRY_VENDOR_USER_ID)
		end)
		if ok and result then
			return result
		end
		warn(
			`[ShelterService] Carpentry avatar load attempt {attempt} failed: {tostring(result)}`
		)
		task.wait(attempt * 1.5)
	end
	return nil
end

local function ensureCarpentryVendor()
	local existing = Workspace:FindFirstChild("CarpentryVendor")
	if existing then
		if existing:IsA("Model") and existing:GetAttribute("VendorVersion") == 4 then
			-- Older saved vendors may still have the stock Roblox nameplate on
			-- top of our custom board. Keep the custom board as the only name.
			local humanoid = existing:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			end
			local staleNameplate = existing:FindFirstChild("VendorNameplate", true)
			if staleNameplate then
				staleNameplate:Destroy()
			end
			return
		end
		existing:Destroy()
	end

	task.spawn(function()
		local avatar = loadCarpentryAvatar()
		local model: Model
		if avatar then
			model = avatar
		else
			warn("[ShelterService] Could not load the carpentry vendor avatar; using the procedural fallback.")
			model = VendorModels.build(Color3.fromRGB(195, 158, 72))
		end

		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.WalkSpeed = 0
			humanoid.JumpPower = 0
			humanoid.AutoRotate = false
			humanoid.BreakJointsOnDeath = false
			humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end

		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.CanCollide = false
				descendant.CanTouch = false
			end
		end

		local root = model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.Anchored = true
		end

		local boundingBox, boundingSize = model:GetBoundingBox()
		local pivot = model:GetPivot()
		local bottomOffset = (boundingBox.Position.Y - boundingSize.Y / 2) - pivot.Position.Y
		local groundY = groundYAt(CARPENTRY_VENDOR_POSITION.X, CARPENTRY_VENDOR_POSITION.Z)
		local rootY = groundY - bottomOffset
		local target = Vector3.new(
			CARPENTRY_VENDOR_POSITION.X,
			rootY,
			CARPENTRY_VENDOR_POSITION.Z - 1
		)
		model:PivotTo(
			CFrame.lookAt(
				Vector3.new(CARPENTRY_VENDOR_POSITION.X, rootY, CARPENTRY_VENDOR_POSITION.Z),
				target
			)
		)

		model.Name = "CarpentryVendor"
		model:SetAttribute("VendorRole", CARPENTRY_VENDOR_ROLE)
		model:SetAttribute("VendorVersion", 4)
		-- Keep the physical CARPENTRY board as the only vendor label.
		local staleNameplate = model:FindFirstChild("VendorNameplate", true)
		if staleNameplate then
			staleNameplate:Destroy()
		end
		model.Parent = Workspace

		if humanoid then
			local animator = humanoid:FindFirstChildOfClass("Animator")
			if animator and humanoid.RigType == Enum.HumanoidRigType.R15 then
				pcall(function()
					local animation = Instance.new("Animation")
					animation.AnimationId = "rbxassetid://507766666"
					animation.Parent = humanoid.Parent
					local track = animator:LoadAnimation(animation)
					track.Looped = true
					track:Play()
				end)
			end
		end
	end)
end

local function ensureCarpentryStand()
	local existing = Workspace:FindFirstChild("CarpentryStand")
	local model: Model? = nil
	if existing and existing:IsA("Model") and existing:GetAttribute("CarpentryVersion") == 6 then
		local counter = existing:FindFirstChild("Counter")
		if counter and counter:IsA("BasePart") then
			local flatPos = Vector3.new(counter.Position.X, 0, counter.Position.Z)
			if (flatPos - CARPENTRY_POSITION).Magnitude <= 2 then
				model = existing
			end
		end
	end
	if not model then
		if existing then
			existing:Destroy()
		end
		model = ShelterBuilder.buildCarpentryStand(CARPENTRY_POSITION)
	end

	local resolved = model :: Model
	local mainPart: BasePart? = resolved.PrimaryPart
	if not mainPart then
		for _, descendant in resolved:GetDescendants() do
			if descendant:IsA("BasePart") then
				mainPart = descendant
				break
			end
		end
	end
	if not mainPart then
		warn("[ShelterService] CarpentryStand has no BasePart.")
		return
	end

	local prompt: ProximityPrompt? = nil
	for _, child in mainPart:GetChildren() do
		if child:IsA("ProximityPrompt") then
			prompt = child
			break
		end
	end
	if not prompt then
		local created = Instance.new("ProximityPrompt")

		created.Style = Enum.ProximityPromptStyle.Custom
		created.Name = "CarpentryPrompt"
		created.ActionText = "Browse"
		created.ObjectText = "Carpentry & Shelter"
		created.HoldDuration = 0
		created.MaxActivationDistance = 12
		created.RequiresLineOfSight = false
		created.KeyboardKeyCode = Enum.KeyCode.E
		created.GamepadKeyCode = Enum.KeyCode.ButtonX
		created.Parent = mainPart
		prompt = created
	end

	local activePrompt = prompt :: ProximityPrompt
	if connectedPrompts[activePrompt] then
		return
	end
	connectedPrompts[activePrompt] = true

	activePrompt.Triggered:Connect(function(player: Player)
		Net.fireClient(player, Net.Events.OpenPanel, "Shelter")
	end)
end

function ShelterService.init()
	if initialised then
		return
	end
	initialised = true

	local folder = ensureShelterFolder()
	-- Generated zones are rebuilt from saved data when each player loads. Remove
	-- stale runtime zones if this place was saved during a Play session.
	for _, child in folder:GetChildren() do
		if child:IsA("Model") then
			child:Destroy()
		end
	end
	ensureCarpentryStand()
	ensureCarpentryVendor()

	DataService.onPlayerDataLoaded(function(player: Player)
		local data = DataService.getData(player)
		if data then
			rebuildZone(player, data)
		end
	end)
	DataService.forEachLoadedPlayer(function(player: Player)
		local data = DataService.getData(player)
		if data then
			rebuildZone(player, data)
		end
	end)

	Net.on(Net.Events.PlaceFurniture, function(player: Player, itemId: any, gridX: any, gridZ: any, rotation: any)
		placeFurniture(player, itemId, gridX, gridZ, rotation)
	end)

	Net.on(Net.Events.RemoveFurniture, function(player: Player, uid: any)
		removeFurniture(player, uid)
	end)

	Net.on(Net.Events.MoveFurniture, function(player: Player, uid: any, gridX: any, gridZ: any, rotation: any)
		moveFurniture(player, uid, gridX, gridZ, rotation)
	end)

	Net.on(Net.Events.UpgradeShelter, function(player: Player)
		upgradeShelter(player)
	end)

	Players.PlayerRemoving:Connect(releaseZone)
end

return ShelterService
