--!strict
-- Client Build Mode. The server remains authoritative; this controller only
-- previews, validates locally, and sends placement/pickup intents.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local FurnitureConfig = require(Config:WaitForChild("FurnitureConfig"))
local SerenityConfig = require(Config:WaitForChild("SerenityConfig"))
local Utils = Shared:WaitForChild("Utils")
local GridMath = require(Utils:WaitForChild("GridMath"))
local FurnitureModels = require(Shared:WaitForChild("Models"):WaitForChild("FurnitureModels"))

local UIController = require(script.Parent.UIController)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local VALID_TINT = Color3.fromRGB(131, 170, 120)
local INVALID_TINT = Color3.fromRGB(196, 111, 99)
local HIGHLIGHT_FILL = Color3.fromRGB(228, 168, 82)
local MOVE_FILL = Color3.fromRGB(126, 186, 235)
local MOVE_OUTLINE = Color3.fromRGB(196, 224, 246)

type Placement = {
	GridX: number,
	GridZ: number,
	Rotation: number,
}

local active = false
local pickupMode = false
local moveMode = false
local movingUid: string? = nil
local movingItemId: string? = nil
local movingModel: Model? = nil
local hiddenTransparency: { [BasePart]: number } = {}
local rotationSteps = 0
local ghost: Model? = nil
local ghostItemId: string? = nil
local ghostFolder: Folder? = nil
local gridFolder: Folder? = nil
local highlight: Highlight? = nil
local highlightedUid: string? = nil
local renderConnection: RBXScriptConnection? = nil
local currentZone: Model? = nil
local currentPad: BasePart? = nil
local currentInteriorFloor: BasePart? = nil
local interiorSignature = ""
local gridCellsX = 0
local gridCellsZ = 0
local ghostValid: boolean? = nil
local canPlace = false
local lastPlacement: Placement? = nil
local lastActionAt = 0
local started = false
local lastComfortPreview: string? = nil

local BuildController = {}

local function toast(message: string, tone: Types.ToastTone?)
	UIController.toast(message, tone)
end

local function ensureFolder(name: string): Folder
	local existing = Workspace:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = Workspace
	return folder
end

local function clearFolder(folder: Folder?)
	if not folder then
		return
	end
	for _, child in folder:GetChildren() do
		child:Destroy()
	end
end

local function findLocalZone(): Model?
	for _, instance in CollectionService:GetTagged("ShelterZone") do
		if instance:IsA("Model") and instance:GetAttribute("OwnerUserId") == player.UserId then
			return instance
		end
	end

	local folder = Workspace:FindFirstChild("ShelterZone")
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("Model") and child:GetAttribute("OwnerUserId") == player.UserId then
				return child
			end
		end
	end
	return nil
end

local function getPad(zone: Model): BasePart?
	local primary = zone.PrimaryPart
	if primary then
		return primary
	end
	local pad = zone:FindFirstChild("Pad")
	if pad and pad:IsA("BasePart") then
		return pad
	end
	return nil
end

local function padOrigin(pad: BasePart): CFrame
	return pad.CFrame * CFrame.new(0, pad.Size.Y / 2 + 0.02, 0)
end

-- Interior placement shares the pad's XZ lattice but sits at the house floor
-- height. The bounds are inclusive-min / exclusive-max cell indices and are
-- replicated in ShelterState once the server has built the interior.
type InteriorBounds = {
	MinX: number,
	MaxX: number,
	MinZ: number,
	MaxZ: number,
	FloorY: number,
	Enabled: boolean,
}

local function readInterior(state: Types.ShelterState): InteriorBounds
	return {
		MinX = state.InteriorMinX,
		MaxX = state.InteriorMaxX,
		MinZ = state.InteriorMinZ,
		MaxZ = state.InteriorMaxZ,
		FloorY = state.InteriorFloorY,
		Enabled = state.HasInterior,
	}
end

local function hasInterior(bounds: InteriorBounds): boolean
	return bounds.Enabled and bounds.MaxX > bounds.MinX and bounds.MaxZ > bounds.MinZ
end

local function interiorOrigin(pad: BasePart, bounds: InteriorBounds): CFrame
	local origin = padOrigin(pad)
	return origin * CFrame.new(0, bounds.FloorY - origin.Position.Y, 0)
end

local INTERIOR_FLOOR_NAMES = { "TentFloor", "CabinFloor", "CottageFloor" }

local function findInteriorFloor(zone: Model): BasePart?
	for _, descendant in zone:GetDescendants() do
		if descendant:IsA("BasePart") and descendant:GetAttribute("BuildInteriorFloor") == true then
			return descendant
		end
	end
	for _, name in INTERIOR_FLOOR_NAMES do
		local found = zone:FindFirstChild(name, true)
		if found and found:IsA("BasePart") then
			return found
		end
	end
	return nil
end

-- Mouse locations are viewport coordinates; TouchTap positions are screen
-- coordinates (including the GuiInset), so touches need ScreenPointToRay.
local function getMouseRay(pointer: Vector2?, isScreenPoint: boolean?): Ray?
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end
	if pointer and isScreenPoint then
		return camera:ScreenPointToRay(pointer.X, pointer.Y)
	end
	local position = pointer or UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(position.X, position.Y)
end

local function findFurnitureByUid(uid: string): Model?
	local zone = currentZone or findLocalZone()
	if not zone then
		return nil
	end
	for _, descendant in zone:GetDescendants() do
		if descendant:IsA("Model") and descendant:GetAttribute("Uid") == uid then
			return descendant
		end
	end
	return nil
end

local function hideModel(model: Model?)
	if not model then
		return
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			hiddenTransparency[descendant] = descendant.LocalTransparencyModifier
			descendant.LocalTransparencyModifier = 1
		end
	end
end

local function restoreHiddenModels()
	for part, modifier in hiddenTransparency do
		if part.Parent then
			part.LocalTransparencyModifier = modifier
		end
	end
	table.clear(hiddenTransparency)
end

local function clearMoveState(restore: boolean)
	if restore then
		restoreHiddenModels()
	end
	movingUid = nil
	movingItemId = nil
	movingModel = nil
end

local function buildOccupancy(state: Types.ShelterState, ignoreUid: string?): { [string]: string }
	local occupied: { [string]: string } = {}
	for uid, placed in state.PlacedItems do
		local def = FurnitureConfig.get(placed.ItemId)
		if def and uid ~= ignoreUid then
			for _, cell in GridMath.GetOccupiedCells(placed.GridX, placed.GridZ, def.Footprint, placed.Rotation) do
				occupied[cell] = uid
			end
		end
	end
	return occupied
end

local function clearHighlight()
	if highlight then
		highlight:Destroy()
		highlight = nil
	end
	highlightedUid = nil
end

local function destroyGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	ghostItemId = nil
	ghostValid = nil
	canPlace = false
	lastPlacement = nil
end

local function applyGhostStyle(valid: boolean)
	if not ghost then
		return
	end
	local tint = if valid then (if moveMode then MOVE_FILL else VALID_TINT) else INVALID_TINT
	for _, descendant in ghost:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			if descendant.Name ~= "Root" then
				descendant.Color = tint
				descendant.Material = Enum.Material.SmoothPlastic
				descendant.Transparency = 0.55
			end
		elseif descendant:IsA("PointLight") then
			descendant.Enabled = false
		elseif descendant:IsA("Fire") then
			descendant.Enabled = false
		end
	end
	ghostValid = valid
end

local function ensureGhost(itemId: string): boolean
	if ghost and ghostItemId == itemId then
		return true
	end
	destroyGhost()

	local model = FurnitureModels.build(itemId)
	if not model then
		return false
	end
	model.Name = "FurnitureGhost"
	ghostFolder = ensureFolder("SaltpineBuildGhost")
	model.Parent = ghostFolder
	ghost = model
	ghostItemId = itemId
	ghostValid = nil
	return true
end

local function rebuildGrid(state: Types.ShelterState)
	gridFolder = ensureFolder("SaltpineBuildGrid")
	clearFolder(gridFolder)
	if not currentPad then
		return
	end

	local origin = padOrigin(currentPad)
	local worldX = state.GridCellsX * GridMath.GRID_SIZE
	local worldZ = state.GridCellsZ * GridMath.GRID_SIZE
	local halfX = worldX / 2
	local halfZ = worldZ / 2

	for index = 0, state.GridCellsX do
		local x = -halfX + index * GridMath.GRID_SIZE
		local line = Instance.new("Part")
		line.Name = "GridLine"
		line.Size = Vector3.new(0.045, 0.02, worldZ + 0.08)
		line.CFrame = origin * CFrame.new(x, 0.01, 0)
		line.Anchored = true
		line.CanCollide = false
		line.CanTouch = false
		line.CanQuery = false
		line.Material = Enum.Material.Neon
		line.Color = VALID_TINT
		line.Transparency = 0.72
		line.Parent = gridFolder
	end

	for index = 0, state.GridCellsZ do
		local z = -halfZ + index * GridMath.GRID_SIZE
		local line = Instance.new("Part")
		line.Name = "GridLine"
		line.Size = Vector3.new(worldX + 0.08, 0.02, 0.045)
		line.CFrame = origin * CFrame.new(0, 0.01, z)
		line.Anchored = true
		line.CanCollide = false
		line.CanTouch = false
		line.CanQuery = false
		line.Material = Enum.Material.Neon
		line.Color = VALID_TINT
		line.Transparency = 0.72
		line.Parent = gridFolder
	end

	-- Interior overlay: warm gold lines just above the house floor, drawn only
	-- when the server has replicated a non-empty interior region.
	local bounds = readInterior(state)
	if not hasInterior(bounds) then
		return
	end
	local interior = interiorOrigin(currentPad, bounds)
	local interiorX = (bounds.MaxX - bounds.MinX) * GridMath.GRID_SIZE
	local interiorZ = (bounds.MaxZ - bounds.MinZ) * GridMath.GRID_SIZE
	local centerX = (bounds.MinX + bounds.MaxX) / 2 * GridMath.GRID_SIZE
	local centerZ = (bounds.MinZ + bounds.MaxZ) / 2 * GridMath.GRID_SIZE
	local interiorTint = Color3.fromRGB(214, 184, 120)

	for index = bounds.MinX, bounds.MaxX do
		local line = Instance.new("Part")
		line.Name = "InteriorGridLine"
		line.Size = Vector3.new(0.045, 0.02, interiorZ + 0.08)
		line.CFrame = interior * CFrame.new(index * GridMath.GRID_SIZE, 0.015, centerZ)
		line.Anchored = true
		line.CanCollide = false
		line.CanTouch = false
		line.CanQuery = false
		line.Material = Enum.Material.Neon
		line.Color = interiorTint
		line.Transparency = 0.72
		line.Parent = gridFolder
	end

	for index = bounds.MinZ, bounds.MaxZ do
		local line = Instance.new("Part")
		line.Name = "InteriorGridLine"
		line.Size = Vector3.new(interiorX + 0.08, 0.02, 0.045)
		line.CFrame = interior * CFrame.new(centerX, 0.015, index * GridMath.GRID_SIZE)
		line.Anchored = true
		line.CanCollide = false
		line.CanTouch = false
		line.CanQuery = false
		line.Material = Enum.Material.Neon
		line.Color = interiorTint
		line.Transparency = 0.72
		line.Parent = gridFolder
	end
end

local function refreshZone(): boolean
	local state = UIController.getShelterState()
	local zone = findLocalZone()
	local pad = if zone then getPad(zone) else nil
	if not zone or not pad then
		currentZone = nil
		currentPad = nil
		currentInteriorFloor = nil
		interiorSignature = ""
		gridCellsX = 0
		gridCellsZ = 0
		clearMoveState(true)
		clearHighlight()
		clearFolder(gridFolder)
		destroyGhost()
		return false
	end

	local interiorFloor = findInteriorFloor(zone)
	local bounds = readInterior(state)
	local signature = string.format(
		"%d:%d:%d:%d:%.3f",
		bounds.MinX,
		bounds.MaxX,
		bounds.MinZ,
		bounds.MaxZ,
		bounds.FloorY
	)
	local changed = currentZone ~= zone or currentPad ~= pad or currentInteriorFloor ~= interiorFloor
	local resized = gridCellsX ~= state.GridCellsX
		or gridCellsZ ~= state.GridCellsZ
		or interiorSignature ~= signature
	currentZone = zone
	currentPad = pad
	currentInteriorFloor = interiorFloor
	interiorSignature = signature

	if changed or resized then
		gridCellsX = state.GridCellsX
		gridCellsZ = state.GridCellsZ
		clearMoveState(true)
		clearHighlight()
		destroyGhost()
		rebuildGrid(state)
	end

	return true
end

local function hideGhost()
	if ghost then
		ghost.Parent = nil
	end
	canPlace = false
	lastPlacement = nil
end

local function setComfortPreview(text: string?)
	if text == lastComfortPreview then
		return
	end
	lastComfortPreview = text
	UIController.setBuildComfortPreview(text)
end

local function updatePlacementGhost(pointer: Vector2?, isScreenPoint: boolean?)
	if not active or pickupMode then
		hideGhost()
		setComfortPreview(nil)
		return
	end
	if moveMode and not movingUid then
		hideGhost()
		setComfortPreview(nil)
		return
	end

	local itemId = if moveMode then movingItemId else UIController.getBuildSelectedItemId()
	if not itemId then
		destroyGhost()
		setComfortPreview(nil)
		return
	end
	if not ensureGhost(itemId) then
		setComfortPreview(nil)
		return
	end
	if not ghost or not currentPad then
		hideGhost()
		setComfortPreview(nil)
		return
	end

	local def = FurnitureConfig.get(itemId)
	if not def then
		hideGhost()
		setComfortPreview(nil)
		return
	end

	local ray = getMouseRay(pointer, isScreenPoint)
	if not ray then
		hideGhost()
		setComfortPreview(nil)
		return
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local includeFilter: { Instance } = { currentPad }
	if currentInteriorFloor then
		table.insert(includeFilter, currentInteriorFloor)
	end
	params.FilterDescendantsInstances = includeFilter
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	if not result then
		hideGhost()
		setComfortPreview(nil)
		return
	end

	local state = UIController.getShelterState()
	local bounds = readInterior(state)
	local aimingInterior = currentInteriorFloor ~= nil
		and result.Instance == currentInteriorFloor
		and hasInterior(bounds)
	local origin = if aimingInterior then interiorOrigin(currentPad, bounds) else padOrigin(currentPad)
	local gridX, gridZ = GridMath.WorldToGrid(origin, result.Position)
	local cells = GridMath.GetOccupiedCells(gridX, gridZ, def.Footprint, rotationSteps)
	local occupied = buildOccupancy(state, movingUid)
	local inBounds = if aimingInterior
		then GridMath.IsWithinRegion(cells, bounds.MinX, bounds.MaxX, bounds.MinZ, bounds.MaxZ)
		else GridMath.IsWithinBounds(cells, state.GridCellsX / 2, state.GridCellsZ / 2)
	local overlaps = GridMath.HasOverlap(cells, occupied)
	local hasCapacity = moveMode or state.PlacedCount < state.MaxFurniture
	local valid = inBounds and not overlaps and hasCapacity

	local snapped = GridMath.GridToWorld(origin, gridX, gridZ, def.Footprint, rotationSteps)
	ghost:PivotTo(snapped)
	ghost.Parent = ensureFolder("SaltpineBuildGhost")

	if ghostValid ~= valid then
		applyGhostStyle(valid)
	end

	canPlace = valid
	lastPlacement = {
		GridX = gridX,
		GridZ = gridZ,
		Rotation = rotationSteps,
	}

	if moveMode or not valid then
		setComfortPreview(nil)
	else
		local comfort = def.ComfortScore or 0
		local currentComfort = state.ComfortScore or 0
		local nextComfort = currentComfort + comfort
		local tier = SerenityConfig.comfortTier(nextComfort)
		local tierText = if tier > 0 then `Serenity Tier {tier}` else "No Serenity yet"
		setComfortPreview(`+{comfort} Comfort  ({currentComfort} → {nextComfort} • {tierText})`)
	end
end

local function updateHighlight(pointer: Vector2?, isScreenPoint: boolean?)
	if not active or (not pickupMode and not moveMode) then
		clearHighlight()
		return
	end
	if not moveMode or not movingUid then
		hideGhost()
	end

	if not currentZone then
		clearHighlight()
		return
	end

	local ray = getMouseRay(pointer, isScreenPoint)
	if not ray then
		clearHighlight()
		return
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { currentZone }
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	if not result then
		clearHighlight()
		return
	end

	local instance: Instance? = result.Instance
	local furniture: Model? = nil
	while instance and instance ~= currentZone do
		if instance:IsA("Model") and instance:GetAttribute("Uid") then
			furniture = instance
			break
		end
		instance = instance.Parent
	end

	if not furniture then
		clearHighlight()
		return
	end

	local uid = furniture:GetAttribute("Uid")
	if typeof(uid) ~= "string" then
		clearHighlight()
		return
	end
	if highlightedUid == uid and highlight then
		return
	end

	clearHighlight()
	highlightedUid = uid
	local marker = Instance.new("Highlight")
	marker.Name = "BuildPickupHighlight"
	marker.Adornee = furniture
	marker.FillColor = if moveMode then MOVE_FILL else HIGHLIGHT_FILL
	marker.OutlineColor = if moveMode then MOVE_OUTLINE else Color3.fromRGB(255, 246, 210)
	marker.FillTransparency = 0.7
	marker.OutlineTransparency = 0.05
	marker.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	marker.Parent = furniture
	highlight = marker
end

local function beginMove(uid: string)
	local state = UIController.getShelterState()
	local placed = state.PlacedItems[uid]
	if not placed then
		return
	end
	movingUid = uid
	movingItemId = placed.ItemId
	movingModel = findFurnitureByUid(uid)
	rotationSteps = ((math.floor(placed.Rotation) % 4) + 4) % 4
	UIController.setBuildRotation(rotationSteps)
	if movingModel then
		hideModel(movingModel)
	end
	clearHighlight()
	if not ensureGhost(placed.ItemId) then
		clearMoveState(true)
		return
	end
	ghostValid = nil
	updatePlacementGhost(nil)
end

local function handleClick(pointer: Vector2?)
	if not active or UIController.isModalOpen() then
		return
	end
	if os.clock() - lastActionAt < 0.2 then
		return
	end

	local position = pointer or UserInputService:GetMouseLocation()
	-- GetGuiObjectsAtPosition uses Gui coordinates, so strip the top inset
	-- (rays above intentionally keep viewport/screen coordinates instead).
	local inset = GuiService:GetGuiInset()
	for _, object in playerGui:GetGuiObjectsAtPosition(position.X - inset.X, position.Y - inset.Y) do
		if object:IsA("GuiButton") and object.Visible then
			return
		end
	end

	lastActionAt = os.clock()

	if moveMode then
		if movingUid then
			local placement = lastPlacement
			if canPlace and placement then
				Net.fireServer(Net.Events.MoveFurniture, movingUid, placement.GridX, placement.GridZ, placement.Rotation)
				clearMoveState(true)
				destroyGhost()
				canPlace = false
				lastPlacement = nil
				setComfortPreview(nil)
			end
		elseif highlightedUid then
			beginMove(highlightedUid)
		end
		return
	end

	if pickupMode then
		if highlightedUid then
			Net.fireServer(Net.Events.RemoveFurniture, highlightedUid)
			clearHighlight()
		end
		return
	end

	local itemId = UIController.getBuildSelectedItemId()
	local placement = lastPlacement
	if canPlace and itemId and placement then
		Net.fireServer(Net.Events.PlaceFurniture, itemId, placement.GridX, placement.GridZ, placement.Rotation)
	end
end

local function togglePickupMode()
	if moveMode then
		moveMode = false
		clearMoveState(true)
		UIController.setBuildMoveActive(false)
	end
	pickupMode = not pickupMode
	clearHighlight()
	UIController.setBuildPickupActive(pickupMode)
	if pickupMode then
		hideGhost()
		setComfortPreview(nil)
		toast("Pickup mode — click furniture to return it.", "info")
	else
		toast("Placement mode.", "info")
		updatePlacementGhost(nil)
	end
end

local function cancelMove()
	if not movingUid then
		return
	end
	clearMoveState(true)
	destroyGhost()
	canPlace = false
	lastPlacement = nil
	setComfortPreview(nil)
end

local function toggleMoveMode()
	if not active then
		return
	end
	if moveMode then
		cancelMove()
		moveMode = false
		destroyGhost()
		clearHighlight()
		UIController.setBuildMoveActive(false)
		setComfortPreview(nil)
		toast("Move mode closed.", "info")
		updatePlacementGhost(nil)
		return
	end
	if pickupMode then
		pickupMode = false
		UIController.setBuildPickupActive(false)
	end
	moveMode = true
	clearMoveState(true)
	clearHighlight()
	destroyGhost()
	UIController.setBuildMoveActive(true)
	setComfortPreview(nil)
	toast("Move mode — click placed furniture to move it.", "info")
end

local function rotateGhost()
	if not active or pickupMode then
		return
	end
	if moveMode and not movingUid then
		return
	end
	rotationSteps = (rotationSteps + 1) % 4
	UIController.setBuildRotation(rotationSteps)
	updatePlacementGhost(nil)
end

-- Clean actions for the Build bar buttons and gamepad bindings. Keyboard
-- R/X route through these same functions.
function BuildController.rotate()
	rotateGhost()
end

function BuildController.togglePickup()
	if active then
		togglePickupMode()
	end
end

function BuildController.pickup()
	BuildController.togglePickup()
end

function BuildController.move()
	toggleMoveMode()
end

function BuildController.toggleMoveMode()
	toggleMoveMode()
end

function BuildController.cancel()
	if movingUid then
		cancelMove()
	elseif moveMode then
		moveMode = false
		destroyGhost()
		UIController.setBuildMoveActive(false)
		updatePlacementGhost(nil)
	end
end

function BuildController.setPickupMode(enabled: boolean)
	if active and pickupMode ~= enabled then
		togglePickupMode()
	end
end

local exitBuildMode: () -> ()

local function onRenderStep()
	if not active then
		return
	end
	if player:GetAttribute("VisitingUserId") then
		exitBuildMode()
		return
	end
	if not refreshZone() then
		exitBuildMode()
		return
	end
	if movingUid then
		updatePlacementGhost()
	elseif pickupMode or moveMode then
		updateHighlight()
	else
		updatePlacementGhost()
	end
end

exitBuildMode = function()
	if not active then
		return
	end
	active = false
	pickupMode = false
	moveMode = false
	canPlace = false
	lastPlacement = nil
	clearMoveState(true)
	restoreHiddenModels()
	if renderConnection then
		renderConnection:Disconnect()
		renderConnection = nil
	end
	clearHighlight()
	destroyGhost()
	setComfortPreview(nil)
	clearFolder(gridFolder)
	currentZone = nil
	currentPad = nil
	currentInteriorFloor = nil
	interiorSignature = ""
	gridCellsX = 0
	gridCellsZ = 0
	UIController.setBuildPickupActive(false)
	UIController.setBuildMoveActive(false)
	UIController.setBuildMode(false)
	toast("Build Mode closed.", "info")
end

local function enterBuildMode()
	if player:GetAttribute("VisitingUserId") then
		toast("Finish your visit before building at home.", "info")
		return
	end
	local zone = findLocalZone()
	if not zone or not getPad(zone) then
		toast("Your shelter clearing is still being prepared.", "info")
		return
	end

	active = true
	pickupMode = false
	moveMode = false
	clearMoveState(true)
	rotationSteps = 0
	canPlace = false
	lastPlacement = nil
	UIController.setBuildMode(true)
	UIController.setBuildRotation(rotationSteps)
	UIController.setBuildPickupActive(pickupMode)
	UIController.setBuildMoveActive(moveMode)

	if not refreshZone() then
		active = false
		UIController.setBuildMode(false)
		toast("Could not find your shelter pad.", "error")
		return
	end

	local pad = currentPad
	if not pad then
		active = false
		UIController.setBuildMode(false)
		return
	end

	if renderConnection then
		renderConnection:Disconnect()
	end
	renderConnection = RunService.RenderStepped:Connect(onRenderStep)
	updatePlacementGhost(nil)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") and (pad.Position - root.Position).Magnitude > 34 then
		toast("Build Mode — your clearing is east of the farm. Walk over and aim at the pad.", "info")
	else
		toast("Build Mode — aim at your clearing or house floor to place furniture.", "info")
	end
end

local function toggleBuildMode()
	if active then
		exitBuildMode()
	else
		enterBuildMode()
	end
end

function BuildController.exit()
	if active then
		exitBuildMode()
	end
end

local function onInputBegan(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if UserInputService:GetFocusedTextBox() then
		return
	end

	if input.KeyCode == Enum.KeyCode.B then
		if UIController.isModalOpen() then
			return
		end
		if active and moveMode and movingUid then
			cancelMove()
		else
			toggleBuildMode()
		end
		return
	end

	if not active or UIController.isModalOpen() then
		return
	end

	if input.KeyCode == Enum.KeyCode.R then
		rotateGhost()
	elseif input.KeyCode == Enum.KeyCode.G then
		toggleMoveMode()
	elseif input.KeyCode == Enum.KeyCode.X then
		if moveMode then
			cancelMove()
		else
			togglePickupMode()
		end
	elseif input.KeyCode == Enum.KeyCode.Escape then
		if moveMode and movingUid then
			cancelMove()
		else
			exitBuildMode()
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		if moveMode and movingUid then
			cancelMove()
		elseif moveMode then
			toggleMoveMode()
		else
			exitBuildMode()
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		handleClick(nil)
	end
end

local function onTouchTap(positions: { Vector2 })
	if not active or UIController.isModalOpen() then
		return
	end
	local pointer = positions[1]
	if not pointer then
		return
	end
	-- TouchTap positions are screen coordinates: ScreenPointToRay, not the
	-- viewport-coordinate ray used for the mouse.
	if movingUid then
		updatePlacementGhost(pointer, true)
	elseif pickupMode or moveMode then
		updateHighlight(pointer, true)
	else
		updatePlacementGhost(pointer, true)
	end
	handleClick(pointer)
end

function BuildController.start()
	if started then
		return
	end
	started = true

	clearFolder(ensureFolder("SaltpineBuildGhost"))
	clearFolder(ensureFolder("SaltpineBuildGrid"))
	UIController.setBuildToggleHandler(toggleBuildMode)
	UIController.setBuildRotateHandler(function()
		BuildController.rotate()
	end)
	UIController.setBuildPickupHandler(function()
		BuildController.togglePickup()
	end)
	UIController.setBuildMoveHandler(function()
		BuildController.move()
	end)
	ContextActionService:BindAction("SaltpineBuildRotate", function(_name: string, inputState: Enum.UserInputState)
		if inputState ~= Enum.UserInputState.Begin or not active or UIController.isModalOpen() then
			return Enum.ContextActionResult.Pass
		end
		rotateGhost()
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonR1)
	ContextActionService:BindAction("SaltpineBuildPickup", function(_name: string, inputState: Enum.UserInputState)
		if inputState ~= Enum.UserInputState.Begin or not active or UIController.isModalOpen() then
			return Enum.ContextActionResult.Pass
		end
		togglePickupMode()
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonY)
	ContextActionService:BindAction("SaltpineBuildMove", function(_name: string, inputState: Enum.UserInputState)
		if inputState ~= Enum.UserInputState.Begin or not active or UIController.isModalOpen() then
			return Enum.ContextActionResult.Pass
		end
		toggleMoveMode()
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonL1)
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.TouchTap:Connect(onTouchTap)
end

return BuildController
