--!strict
-- Phase 3 fishing client: cast prompt, local bobber/line, and the cozy timing
-- bar. The server owns the bite roll and reward.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ExplorationConfig = require(Config:WaitForChild("ExplorationConfig"))
local FishingConfig = require(Config:WaitForChild("FishingConfig"))
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))

local UIController = require(script.Parent.UIController)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CREAM = Color3.fromRGB(247, 241, 228)
local PANEL = Color3.fromRGB(255, 252, 245)
local SAND = Color3.fromRGB(232, 220, 199)
local SAGE = Color3.fromRGB(121, 150, 112)
local CHARCOAL = Color3.fromRGB(58, 56, 50)
local MUTED = Color3.fromRGB(132, 124, 110)
local GOLD = Color3.fromRGB(195, 158, 72)

local CAST_DISTANCE = FishingConfig.CastDistance
local CANCEL_DISTANCE = FishingConfig.CancelDistance

local active = false
local biting = false
local markerT = 0
local markerSpeed = 0.6
local markerStartedAt = 0
local sweetSpotCenter = 0.5
local sweetSpotSize = 0.25
local lastCastAt = 0
local started = false

local shownPrompts: { [ProximityPrompt]: boolean } = {}

local promptButton: TextButton? = nil
local minigamePanel: Frame? = nil
local sweetSpotFrame: Frame? = nil
local markerFrame: Frame? = nil
local minigameTitle: TextLabel? = nil

local bobber: BasePart? = nil
local bobberBand: BasePart? = nil
local ripple: BasePart? = nil
local handAttachment: Attachment? = nil
local bobberAttachment: Attachment? = nil
local fishingFolder: Folder? = nil
local markerConnection: RBXScriptConnection? = nil

local FishingController = {}

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
end

local function makeLabel(parent: Instance, properties: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.Gotham
	label.TextColor3 = CHARCOAL
	label.TextSize = 14
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	for key, value in properties do
		(label :: any)[key] = value
	end
	label.Parent = parent
	return label
end

local function buildGui()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SaltpineFishingUI"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = false
	screenGui.DisplayOrder = 18
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local prompt = Instance.new("TextButton")
	prompt.Name = "CastPrompt"
	prompt.AnchorPoint = Vector2.new(0.5, 1)
	prompt.Position = UDim2.new(0.5, 0, 1, -188)
	prompt.Size = UDim2.fromOffset(270, 42)
	prompt.BackgroundColor3 = CREAM
	prompt.BackgroundTransparency = 0.04
	prompt.BorderSizePixel = 0
	prompt.Text = "[E] or Click to Cast"
	prompt.TextColor3 = CHARCOAL
	prompt.Font = Enum.Font.GothamBold
	prompt.TextSize = 13
	prompt.Visible = false
	prompt.ZIndex = 20
	addCorner(prompt, 21)
	addStroke(prompt, GOLD, 1.5)
	prompt.Parent = screenGui
	promptButton = prompt

	local panel = Instance.new("Frame")
	panel.Name = "TimingPanel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -368)
	panel.Size = UDim2.fromOffset(410, 116)
	panel.BackgroundColor3 = PANEL
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.ZIndex = 25
	addCorner(panel, 18)
	addStroke(panel, SAGE, 2)
	panel.Parent = screenGui
	minigamePanel = panel

	local title = makeLabel(panel, {
		Name = "Title",
		Size = UDim2.new(1, -30, 0, 22),
		Position = UDim2.fromOffset(16, 10),
		Text = "Something is biting...",
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = CHARCOAL,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	minigameTitle = title

	local bar = Instance.new("Frame")
	bar.Name = "TimingBar"
	bar.Position = UDim2.fromOffset(20, 44)
	bar.Size = UDim2.fromOffset(370, 22)
	bar.BackgroundColor3 = SAND
	bar.BorderSizePixel = 0
	bar.ZIndex = 26
	addCorner(bar, 11)
	bar.Parent = panel

	local sweetSpot = Instance.new("Frame")
	sweetSpot.Name = "SweetSpot"
	sweetSpot.Position = UDim2.fromScale(0.35, 0)
	sweetSpot.Size = UDim2.fromScale(0.3, 1)
	sweetSpot.BackgroundColor3 = SAGE
	sweetSpot.BackgroundTransparency = 0.15
	sweetSpot.BorderSizePixel = 0
	sweetSpot.ZIndex = 27
	addCorner(sweetSpot, 8)
	sweetSpot.Parent = bar
	sweetSpotFrame = sweetSpot

	local marker = Instance.new("Frame")
	marker.Name = "Marker"
	marker.AnchorPoint = Vector2.new(0.5, 0)
	marker.Position = UDim2.fromScale(0.5, -0.18)
	marker.Size = UDim2.new(0, 4, 1, 8)
	marker.BackgroundColor3 = CHARCOAL
	marker.BorderSizePixel = 0
	marker.ZIndex = 28
	addCorner(marker, 2)
	marker.Parent = bar
	markerFrame = marker

	makeLabel(panel, {
		Size = UDim2.new(1, -30, 0, 16),
		Position = UDim2.fromOffset(16, 72),
		Text = "Press SPACE or click while the marker is in the green",
		TextColor3 = MUTED,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	local reelButton = Instance.new("TextButton")
	reelButton.Name = "ReelButton"
	reelButton.AnchorPoint = Vector2.new(0.5, 0)
	reelButton.Position = UDim2.new(0.5, 0, 0, 90)
	reelButton.Size = UDim2.fromOffset(120, 22)
	reelButton.BackgroundColor3 = SAGE
	reelButton.BorderSizePixel = 0
	reelButton.Text = "REEL"
	reelButton.TextColor3 = CREAM
	reelButton.Font = Enum.Font.GothamBold
	reelButton.TextSize = 11
	reelButton.ZIndex = 29
	addCorner(reelButton, 11)
	reelButton.Parent = panel
	reelButton.Activated:Connect(function()
		FishingController.reel()
	end)

	prompt.Activated:Connect(function()
		FishingController.cast()
	end)
end

local function closestDistanceToPart(part: BasePart, point: Vector3): number
	local localPoint = part.CFrame:PointToObjectSpace(point)
	local half = part.Size * 0.5
	local clamped = Vector3.new(
		math.clamp(localPoint.X, -half.X, half.X),
		math.clamp(localPoint.Y, -half.Y, half.Y),
		math.clamp(localPoint.Z, -half.Z, half.Z)
	)
	local worldPoint = part.CFrame:PointToWorldSpace(clamped)
	return (worldPoint - point).Magnitude
end

local function getRoot(): BasePart?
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

local function distanceToFishingZone(): number?
	local root = getRoot()
	if not root then
		return nil
	end
	local best: number? = nil
	for _, instance in CollectionService:GetTagged("FishingZone") do
		if instance:IsA("BasePart") then
			local distance = closestDistanceToPart(instance, root.Position)
			if not best or distance < best then
				best = distance
			end
		end
	end
	return best
end

-- Any rod tier counts; upgrades replace the tier-1 item, so matching the
-- ToolKind keeps fishing working after a purchase.
local function isRodSelected(): boolean
	local itemId = UIController.getSelectedItemId()
	if not itemId then
		return false
	end
	local item = ItemsConfig.get(itemId)
	return item ~= nil and item.Category == "Tool" and item.ToolKind == "FishingRod"
end

local function ownBoatModel(): Model?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end
	local seat = humanoid.SeatPart
	if not seat then
		return nil
	end
	local model = seat:FindFirstAncestorOfClass("Model")
	if model and model.Name == "SaltpineBoat" then
		return model
	end
	return nil
end

local function boatPlanarSpeed(): number
	local model = ownBoatModel()
	if not model then
		return 0
	end
	local primary = model.PrimaryPart
	if primary and primary:IsA("BasePart") then
		return primary.AssemblyLinearVelocity.Magnitude
	end
	return 0
end

local function boatSpeedBlocked(): boolean
	return boatPlanarSpeed() > FishingConfig.BoatCastSpeed
end

local function oceanPanelOpen(): boolean
	return player:GetAttribute("OceanPanelOpen") == true
end

local function canCast(): boolean
	if active or UIController.isModalOpen() or UIController.isBuildMode() or oceanPanelOpen() then
		return false
	end
	if not isRodSelected() then
		return false
	end
	if boatSpeedBlocked() then
		return false
	end
	local distance = distanceToFishingZone()
	return distance ~= nil and distance <= CAST_DISTANCE
end

-- GetGuiObjectsAtPosition uses Gui coordinates: strip the top inset first.
-- (Rays below keep their own coordinate space: mouse is viewport, touch is
-- screen, and neither strips the inset.)
local function isGuiButtonAt(position: Vector2): boolean
	local inset = GuiService:GetGuiInset()
	for _, object in playerGui:GetGuiObjectsAtPosition(position.X - inset.X, position.Y - inset.Y) do
		if object:IsA("GuiButton") and object.Visible then
			return true
		end
	end
	return false
end

-- E is also the default prompt activation key, so an E cast must not fire
-- while a ProximityPrompt is on screen near the player.
local function hasVisiblePrompt(): boolean
	local found = false
	local stale: { ProximityPrompt } = {}
	for prompt in shownPrompts do
		if prompt.Parent and prompt.Enabled then
			found = true
		else
			table.insert(stale, prompt)
		end
	end
	for _, prompt in stale do
		shownPrompts[prompt] = nil
	end
	return found
end

local function ensureFishingFolder(): Folder
	local existing = Workspace:FindFirstChild("SaltpineFishingLocal")
	if existing and existing:IsA("Folder") then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "SaltpineFishingLocal"
	folder.Parent = Workspace
	return folder
end

-- Pointer casts aim where the player clicked/tapped; with no pointer (E key,
-- cast prompt button) the cast goes through the screen centre crosshair.
-- Mouse positions are viewport coordinates, touch positions are screen
-- coordinates, hence the two ray constructors.
local function findCastPoint(pointer: Vector2?, isScreenPoint: boolean?): Vector3?
	local root = getRoot()
	if not root then
		return nil
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end

	-- Look through the crosshair at the whole world. The first thing the ray
	-- hits must actually be the tagged water surface; hitting sand, the pier,
	-- or a prop means the bobber would land on land and the cast is refused.
	local ignore: { Instance } = {}
	local character = player.Character
	if character then
		table.insert(ignore, character)
	end
	local localFishing = Workspace:FindFirstChild("SaltpineFishingLocal")
	if localFishing then
		table.insert(ignore, localFishing)
	end
	-- Boat and ocean collectible parts never block the cast ray. They also
	-- have CanQuery = false on both server and client; the exclude list is a
	-- belt-and-braces guard for any wedge/child geometry.
	for _, part in CollectionService:GetTagged("BoatPart") do
		table.insert(ignore, part)
	end
	for _, name in { "SaltpineOceanCollectibles", "SaltpineOceanHotspots", "SaltpineBoats" } do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end

	local ray: Ray
	if pointer and isScreenPoint then
		ray = camera:ScreenPointToRay(pointer.X, pointer.Y)
	elseif pointer then
		ray = camera:ViewportPointToRay(pointer.X, pointer.Y)
	else
		ray = camera:ViewportPointToRay(camera.ViewportSize.X * 0.5, camera.ViewportSize.Y * 0.5)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 200, params)
	if not hit or not hit.Instance:IsA("BasePart") then
		return nil
	end
	if not CollectionService:HasTag(hit.Instance, "FishingZone") then
		return nil
	end
	if (hit.Position - root.Position).Magnitude > FishingConfig.MaxCastDistance then
		return nil
	end
	return hit.Position
end

local function cleanupBobber()
	if handAttachment then
		handAttachment:Destroy()
		handAttachment = nil
	end
	if fishingFolder then
		fishingFolder:Destroy()
		fishingFolder = nil
	end
	bobber = nil
	bobberBand = nil
	ripple = nil
	bobberAttachment = nil
end

local function createBobber(point: Vector3)
	cleanupBobber()
	local character = player.Character
	local root = getRoot()
	if not character or not root then
		return false
	end

	fishingFolder = ensureFishingFolder()

	local bob = Instance.new("Part")
	bob.Name = "Bobber"
	bob.Size = Vector3.new(0.45, 0.45, 0.45)
	bob.Shape = Enum.PartType.Ball
	bob.Position = point + Vector3.new(0, 0.12, 0)
	bob.Anchored = true
	bob.CanCollide = false
	bob.CanTouch = false
	bob.CanQuery = false
	bob.Material = Enum.Material.SmoothPlastic
	bob.Color = Color3.fromRGB(150, 108, 70)
	bob.Parent = fishingFolder
	bobber = bob

	local band = Instance.new("Part")
	band.Name = "BobberBand"
	band.Size = Vector3.new(0.5, 0.12, 0.5)
	band.CFrame = bob.CFrame
	band.Anchored = true
	band.CanCollide = false
	band.CanTouch = false
	band.CanQuery = false
	band.Material = Enum.Material.SmoothPlastic
	band.Color = CREAM
	band.Parent = fishingFolder
	bobberBand = band

	local ring = Instance.new("Part")
	ring.Name = "Ripple"
	ring.Size = Vector3.new(0.06, 2.2, 2.2)
	ring.Shape = Enum.PartType.Cylinder
	ring.CFrame = CFrame.new(point.X, point.Y + 0.04, point.Z) * CFrame.Angles(0, 0, math.rad(90))
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanTouch = false
	ring.CanQuery = false
	ring.Material = Enum.Material.SmoothPlastic
	ring.Color = Color3.fromRGB(230, 244, 240)
	ring.Transparency = 0.55
	ring.Parent = fishingFolder
	ripple = ring

	local bobAtt = Instance.new("Attachment")
	bobAtt.Name = "BobberAttachment"
	bobAtt.Position = Vector3.new(0, 0.35, 0)
	bobAtt.Parent = bob
	bobberAttachment = bobAtt

	local lineStart: BasePart? = nil
	local lineOffset = Vector3.zero
	for _, child in character:GetChildren() do
		if child:IsA("Tool") then
			local rodTip = child:FindFirstChild("RodUpper")
			if rodTip and rodTip:IsA("BasePart") then
				lineStart = rodTip
				-- Cylinder long axis is local X; the far tip is half its length.
				lineOffset = Vector3.new(rodTip.Size.X * 0.5, 0, 0)
				break
			end
		end
	end
	if not lineStart then
		lineStart = character:FindFirstChild("RightHand")
			or character:FindFirstChild("Right Arm")
			or character:FindFirstChild("HumanoidRootPart")
		lineOffset = Vector3.new(0, -0.4, -0.2)
	end
	local handAtt: Attachment? = nil
	if lineStart and lineStart:IsA("BasePart") then
		local createdHand: Attachment = Instance.new("Attachment") :: Attachment
		createdHand.Name = "SaltpineLineStart"
		createdHand.Position = lineOffset
		createdHand.Parent = lineStart
		handAtt = createdHand
		handAttachment = createdHand
	end

	if handAtt and bobberAttachment then
		local line = Instance.new("Beam")
		line.Name = "FishingLine"
		line.Attachment0 = handAtt
		line.Attachment1 = bobberAttachment
		line.Width0 = 0.06
		line.Width1 = 0.06
		line.Color = ColorSequence.new(Color3.fromRGB(238, 232, 214))
		line.LightEmission = 0.15
		line.FaceCamera = true
		line.Segments = 2
		line.Parent = fishingFolder
	end

	return true
end

local function stopMinigame()
	if markerConnection then
		markerConnection:Disconnect()
		markerConnection = nil
	end
	ContextActionService:UnbindAction("SaltpineReel")
	local panel = minigamePanel
	if panel then
		panel.Visible = false
	end
	player:SetAttribute("FishingTimingVisible", nil)
	biting = false
end

local function cleanupCast()
	stopMinigame()
	cleanupBobber()
	active = false
end

local function cancelCast(notifyServer: boolean)
	if not active then
		return
	end
	if notifyServer then
		Net.fireServer(Net.Events.FishingCancel)
	end
	cleanupCast()
end

local function finishCast(message: string?, success: boolean)
	cleanupCast()
	if message and message ~= "" then
		UIController.toast(message, if success then "success" else "info")
	end
end

local function updateMarker(_deltaTime: number)
	if not biting or not markerFrame then
		return
	end
	-- Same closed-form triangle wave as the server, so the two markers cannot
	-- drift apart after several bounces.
	local cycle = ((os.clock() - markerStartedAt) * markerSpeed) % 2
	markerT = if cycle <= 1 then cycle else 2 - cycle
	markerFrame.Position = UDim2.fromScale(markerT, -0.18)
end

function FishingController.reel()
	if not biting then
		return
	end
	-- The server recomputes the marker from the bite timestamp; never send a
	-- client-decided success flag.
	stopMinigame()
	Net.fireServer(Net.Events.FishingReelResult)
end

function FishingController.cast(pointer: Vector2?, isScreenPoint: boolean?)
	local now = os.clock()
	if now - lastCastAt < 0.35 then
		return
	end
	if not canCast() then
		return
	end
	local point = findCastPoint(pointer, isScreenPoint)
	if not point then
		UIController.toast("Aim at open water to cast.", "info")
		return
	end
	lastCastAt = now

	active = true
	if promptButton then
		promptButton.Visible = false
	end
	Net.fireServer(Net.Events.FishingCast, point)
	if not createBobber(point) then
		cancelCast(true)
		UIController.toast("Aim at open water to cast.", "info")
	end
end

local function showMinigame(params: { [string]: any })
	sweetSpotSize = if typeof(params.SweetSpotSize) == "number" then math.clamp(params.SweetSpotSize, 0.08, 0.6) else 0.25
	local center = if typeof(params.SweetSpotCenter) == "number" then params.SweetSpotCenter else 0.5
	sweetSpotCenter = math.clamp(center, sweetSpotSize * 0.5, 1 - sweetSpotSize * 0.5)
	markerSpeed = if typeof(params.MarkerSpeed) == "number" then math.clamp(params.MarkerSpeed, 0.2, 2) else 0.6
	markerT = 0
	markerStartedAt = os.clock()

	if sweetSpotFrame then
		sweetSpotFrame.Position = UDim2.fromScale(sweetSpotCenter - sweetSpotSize * 0.5, 0)
		sweetSpotFrame.Size = UDim2.fromScale(sweetSpotSize, 1)
	end
	if markerFrame then
		markerFrame.Position = UDim2.fromScale(0, -0.18)
	end
	if minigameTitle then
		local rarity = if typeof(params.Rarity) == "string" then params.Rarity else "Common"
		minigameTitle.Text = `Something is biting...  ({rarity})`
		minigameTitle.TextColor3 = ExplorationConfig.getRarityColor(rarity :: Types.RarityTier)
	end
	if minigamePanel then
		minigamePanel.Visible = true
	end
	player:SetAttribute("FishingTimingVisible", true)

	ContextActionService:BindAction("SaltpineReel", function(_name: string, inputState: Enum.UserInputState)
		if inputState == Enum.UserInputState.Begin then
			FishingController.reel()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.Space, Enum.UserInputType.MouseButton1)

	if markerConnection then
		markerConnection:Disconnect()
	end
	markerConnection = RunService.RenderStepped:Connect(updateMarker)
end

local function animateBite()
	if not bobber then
		return
	end
	local original = bobber.Position
	local band = bobberBand
	local bandOriginal = if band then band.Position else nil
	local down = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local up = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(bobber, down, { Position = original - Vector3.new(0, 0.38, 0) }):Play()
	if band and bandOriginal then
		TweenService:Create(band, down, { Position = bandOriginal - Vector3.new(0, 0.38, 0) }):Play()
	end
	task.delay(0.2, function()
		if bobber then
			TweenService:Create(bobber, up, { Position = original }):Play()
		end
		if bobberBand and bandOriginal then
			TweenService:Create(bobberBand, up, { Position = bandOriginal }):Play()
		end
	end)

	if ripple then
		local ring = ripple
		TweenService:Create(ring, TweenInfo.new(0.65), {
			Size = Vector3.new(0.06, 5.5, 5.5),
			Transparency = 1,
		}):Play()
	end
end

function FishingController.start()
	if started then
		return
	end
	started = true

	buildGui()

	ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt)
		shownPrompts[prompt] = true
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt: ProximityPrompt)
		shownPrompts[prompt] = nil
	end)

	Net.on(Net.Events.FishingBite, function(params: any)
		if not active or typeof(params) ~= "table" then
			return
		end
		biting = true
		animateBite()
		showMinigame(params :: { [string]: any })
	end)

	Net.on(Net.Events.FishingResult, function(payload: any)
		if typeof(payload) ~= "table" then
			cleanupCast()
			return
		end
		local data = payload :: { [string]: any }
		if data.Success == true then
			local rarity = if typeof(data.Rarity) == "string" then ` ({data.Rarity})` else ""
			finishCast(`Caught {data.DisplayName or "a fish"}{rarity}!`, true)
		else
			finishCast(if typeof(data.Message) == "string" then data.Message else "The fish got away.", false)
		end
	end)

	Net.on(Net.Events.FishingCancelled, function(payload: any)
		local message = if typeof(payload) == "table" and typeof((payload :: any).Message) == "string"
			then (payload :: any).Message
			else nil
		finishCast(message, false)
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or UIController.isModalOpen() or UIController.isBuildMode() or oceanPanelOpen() then
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.E and canCast() and not hasVisiblePrompt() then
			-- E casts through the crosshair; blocked while a prompt is shown
			-- because E activates that prompt (mouse/touch aims stay available).
			FishingController.cast()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 and canCast() then
			local position = UserInputService:GetMouseLocation()
			if isGuiButtonAt(position) then
				return
			end
			FishingController.cast(position, false)
		elseif input.UserInputType == Enum.UserInputType.Touch and canCast() then
			local position = Vector2.new(input.Position.X, input.Position.Y)
			if isGuiButtonAt(position) then
				return
			end
			FishingController.cast(position, true)
		end
	end)

	RunService.RenderStepped:Connect(function()
		if active then
			if not isRodSelected() or UIController.isModalOpen() or UIController.isBuildMode() or oceanPanelOpen() then
				cancelCast(true)
				return
			end
			local distance = distanceToFishingZone()
			if not distance or distance > CANCEL_DISTANCE then
				cancelCast(true)
			end
			-- Boat movement cancels server-side (FishingService monitor/bite/reel)
			-- so the player receives the friendly cancellation message.

		elseif promptButton then
			local can = canCast()
			promptButton.Visible = can
			if can then
				promptButton.Text = if findCastPoint()
					then "[E] or Click to Cast"
					else "Center camera on water, then cast"
			end
		end
	end)

	player.CharacterRemoving:Connect(function()
		cancelCast(true)
	end)

	Players.PlayerRemoving:Connect(function(leaving: Player)
		if leaving == player then
			cancelCast(false)
		end
	end)
end

return FishingController
