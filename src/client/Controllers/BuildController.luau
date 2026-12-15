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
local Utils = Shared:WaitForChild("Utils")
local GridMath = require(Utils:WaitForChild("GridMath"))
local FurnitureModels = require(Shared:WaitForChild("Models"):WaitForChild("FurnitureModels"))

local UIController = require(script.Parent.UIController)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local VALID_TINT = Color3.fromRGB(131, 170, 120)
local INVALID_TINT = Color3.fromRGB(196, 111, 99)
local HIGHLIGHT_FILL = Color3.fromRGB(228, 168, 82)

type Placement = {
	GridX: number,
	GridZ: number,
	Rotation: number,
}

local active = false
local pickupMode = false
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
local gridCellsX = 0
local gridCellsZ = 0
local ghostValid: boolean? = nil
local canPlace = false
local lastPlacement: Placement? = nil
local lastActionAt = 0
local started = false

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

local function buildOccupancy(state: Types.ShelterState): { [string]: string }
	local occupied: { [string]: string } = {}
	for uid, placed in state.PlacedItems do
		local def = FurnitureConfig.get(placed.ItemId)
		if def then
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
	local tint = if valid then VALID_TINT else INVALID_TINT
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
end

local function refreshZone(): boolean
	local state = UIController.getShelterState()
	local zone = findLocalZone()
	local pad = if zone then getPad(zone) else nil
	if not zone or not pad then
		currentZone = nil
		currentPad = nil
		gridCellsX = 0
		gridCellsZ = 0
		clearHighlight()
		clearFolder(gridFolder)
		destroyGhost()
		return false
	end

	local changed = currentZone ~= zone or currentPad ~= pad
	local resized = gridCellsX ~= state.GridCellsX or gridCellsZ ~= state.GridCellsZ
	currentZone = zone
	currentPad = pad

	if changed or resized then
		gridCellsX = state.GridCellsX
		gridCellsZ = state.GridCellsZ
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

local function updatePlacementGhost(pointer: Vector2?, isScreenPoint: boolean?)
	if not active or pickupMode then
		hideGhost()
		return
	end

	local itemId = UIController.getBuildSelectedItemId()
	if not itemId then
		destroyGhost()
		return
	end
	if not ensureGhost(itemId) then
		return
	end
	if not ghost or not currentPad then
		hideGhost()
		return
	end

	local def = FurnitureConfig.get(itemId)
	if not def then
		hideGhost()
		return
	end

	local ray = getMouseRay(pointer, isScreenPoint)
	if not ray then
		hideGhost()
		return
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { currentPad }
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	if not result then
		hideGhost()
		return
	end

	local state = UIController.getShelterState()
	local origin = padOrigin(currentPad)
	local gridX, gridZ = GridMath.WorldToGrid(origin, result.Position)
	local cells = GridMath.GetOccupiedCells(gridX, gridZ, def.Footprint, rotationSteps)
	local occupied = buildOccupancy(state)
	local inBounds = GridMath.IsWithinBounds(cells, state.GridCellsX / 2, state.GridCellsZ / 2)
	local overlaps = GridMath.HasOverlap(cells, occupied)
	local hasCapacity = state.PlacedCount < state.MaxFurniture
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
end

local function updateHighlight(pointer: Vector2?, isScreenPoint: boolean?)
	if not active or not pickupMode then
		clearHighlight()
		return
	end
	hideGhost()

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
	marker.FillColor = HIGHLIGHT_FILL
	marker.OutlineColor = Color3.fromRGB(255, 246, 210)
	marker.FillTransparency = 0.7
	marker.OutlineTransparency = 0.05
	marker.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	marker.Parent = furniture
	highlight = marker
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
	pickupMode = not pickupMode
	clearHighlight()
	UIController.setBuildPickupActive(pickupMode)
	if pickupMode then
		hideGhost()
		toast("Pickup mode — click furniture to return it.", "info")
	else
		toast("Placement mode.", "info")
		updatePlacementGhost(nil)
	end
end

local function rotateGhost()
	if not active or pickupMode then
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

function BuildController.setPickupMode(enabled: boolean)
	if active and pickupMode ~= enabled then
		togglePickupMode()
	end
end

local function onRenderStep()
	if not active then
		return
	end
	if not refreshZone() then
		return
	end
	if pickupMode then
		updateHighlight()
	else
		updatePlacementGhost()
	end
end

local function exitBuildMode()
	if not active then
		return
	end
	active = false
	pickupMode = false
	canPlace = false
	lastPlacement = nil
	if renderConnection then
		renderConnection:Disconnect()
		renderConnection = nil
	end
	clearHighlight()
	destroyGhost()
	clearFolder(gridFolder)
	currentZone = nil
	currentPad = nil
	gridCellsX = 0
	gridCellsZ = 0
	UIController.setBuildPickupActive(false)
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
	rotationSteps = 0
	canPlace = false
	lastPlacement = nil
	UIController.setBuildMode(true)
	UIController.setBuildRotation(rotationSteps)
	UIController.setBuildPickupActive(pickupMode)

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
		toast("Build Mode — aim at your clearing to place furniture.", "info")
	end
end

local function toggleBuildMode()
	if active then
		exitBuildMode()
	else
		enterBuildMode()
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
		toggleBuildMode()
		return
	end

	if not active or UIController.isModalOpen() then
		return
	end

	if input.KeyCode == Enum.KeyCode.R then
		rotateGhost()
	elseif input.KeyCode == Enum.KeyCode.X then
		togglePickupMode()
	elseif input.KeyCode == Enum.KeyCode.Escape then
		exitBuildMode()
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
	if pickupMode then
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
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.TouchTap:Connect(onTouchTap)
end

return BuildController
