--!strict
-- Ocean / boat client controller. Renders the Boat & Sea Chart UI, the boat
-- dock prompt panel, on-foot shallows hint, pushback toast + blue vignette,
-- first-time "Sail the Cove" banner with a dock arrow/beam, outer fog warning
-- + edge fog factor, and the first-boarding tutorial card. It never decides
-- ownership, costs, regions, or rewards; those come from BoatStateSync or the
-- server's validated BoatRequest responses.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local OceanConfig = require(Config:WaitForChild("OceanConfig"))
local BoatConfig = require(Config:WaitForChild("BoatConfig"))
local FishingConfig = require(Config:WaitForChild("FishingConfig"))
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))

local AtmosphereController = require(script.Parent.AtmosphereController)
local UIController = require(script.Parent.UIController)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CREAM = Color3.fromRGB(247, 241, 228)
local PANEL = Color3.fromRGB(255, 252, 245)
local SAND = Color3.fromRGB(232, 220, 199)
local SAGE = Color3.fromRGB(121, 150, 112)
local SAGE_DARK = Color3.fromRGB(82, 107, 76)
local CHARCOAL = Color3.fromRGB(58, 56, 50)
local MUTED = Color3.fromRGB(132, 124, 110)
local GOLD = Color3.fromRGB(195, 158, 72)
local SKY = Color3.fromRGB(64, 140, 160)
local BLUE_VIGNETTE = Color3.fromRGB(128, 178, 214)

type UiRefs = {
	screenGui: ScreenGui,
	hintPill: TextButton,
	hintLine1: TextLabel,
	hintLine2: TextLabel,
	hintClose: TextLabel,
	toastFrame: Frame,
	toastLabel: TextLabel,
	vignetteTop: Frame,
	vignetteBottom: Frame,
	vignetteLeft: Frame,
	vignetteRight: Frame,
	ideaBanner: Frame,
	ideaArrow: Frame,
	ideaTitle: TextLabel,
	ideaBody: TextLabel,
	fogWarning: Frame,
	fogLabel: TextLabel,
	tutorialCard: Frame,
	panel: Frame,
	panelTabs: Frame,
	boatTab: TextButton,
	chartTab: TextButton,
	panelTitle: TextLabel,
	panelSubtitle: TextLabel,
	boatTabContent: ScrollingFrame,
	chartTabContent: ScrollingFrame,
	closeButton: TextButton,
	statusLabel: TextLabel,
	actionButton: TextButton,
	boatButton: TextButton,
	backdrop: TextButton,
	panelScale: UIScale,
}

local state: Types.BoatState = {
	HasBoat = false,
	Seated = false,
	Tier = 1,
	TierName = "Driftwood Rowboat",
	MaxSpeed = 23,
	BoatPosition = nil,
	BoatYaw = 0,
	NearLimit = false,
	PushSerial = 0,
	IdeaSeen = false,
	IdeaSerial = 0,
}
local journal: Types.JournalData = {}
local BoatController = {}
local refs: UiRefs? = nil
local started = false
local panelOpen = false
local panelTab: "Boat" | "Chart" = "Boat"

local lastPushSerial = 0
local lastPushToastAt = 0
local lastIdeaSerial = 0
local lastNearLimit = false
local hintSuppressedUntil = 0
local hintVisible = false
local hintTween: Tween? = nil
local toastUntil = 0
local tutorialShown = false
local tutorialDismissed = false
local tutorialHideAt = 0
local ideaArrowUntil = 0
local ideaToken = 0
local ideaBeam: BasePart? = nil
local ideaBeamFolder: Folder? = nil
local fogFactor = 0
local previousSeated = false
local panelSyncKey = ""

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

local function makeLabel(parent: Instance, props: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.Gotham
	label.TextColor3 = CHARCOAL
	label.TextSize = 14
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	for key, value in props do
		(label :: any)[key] = value
	end
	label.Parent = parent
	return label
end

local function makeButton(parent: Instance, props: { [string]: any }): TextButton
	local button = Instance.new("TextButton")
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.BackgroundColor3 = SAGE
	button.TextColor3 = CREAM
	button.Font = Enum.Font.GothamBold
	button.TextSize = 13
	button.Text = ""
	for key, value in props do
		(button :: any)[key] = value
	end
	button.Parent = parent
	return button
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

local function dockWorldPosition(): Vector3
	return Vector3.new(OceanConfig.DockSignPosition.X, 5.5, OceanConfig.DockSignPosition.Z)
end

local function sendRequest(payload: { [string]: any })
	Net.fireServer(Net.Events.BoatRequest, payload)
end

-- GUI build -----------------------------------------------------------------

local function buildGui(): UiRefs
	-- HUD layer sits below the main UIController layer (DisplayOrder 20), so
	-- open modals dim/cover the boat hints instead of stacking over them.
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SaltpineOceanUI"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = false
	screenGui.DisplayOrder = 19
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	-- The Boat Deck panel keeps its own layer above the main HUD/modals.
	local panelGui = Instance.new("ScreenGui")
	panelGui.Name = "SaltpineOceanPanelUI"
	panelGui.ResetOnSpawn = false
	panelGui.IgnoreGuiInset = false
	panelGui.DisplayOrder = 30
	panelGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	panelGui.Parent = playerGui

	-- Soft blue pushback vignette (four edge strips, total edge opacity 0.15).
	local function edgeStrip(name: string, size: UDim2, position: UDim2, anchor: Vector2): Frame
		local strip = Instance.new("Frame")
		strip.Name = name
		strip.Size = size
		strip.Position = position
		strip.AnchorPoint = anchor
		strip.BackgroundColor3 = BLUE_VIGNETTE
		strip.BackgroundTransparency = 1
		strip.BorderSizePixel = 0
		strip.ZIndex = 5
		strip.Parent = screenGui
		return strip
	end
	local vignetteTop = edgeStrip("VignetteTop", UDim2.new(1, 0, 0, 96), UDim2.fromScale(0, 0), Vector2.new(0, 0))
	local vignetteBottom = edgeStrip("VignetteBottom", UDim2.new(1, 0, 0, 96), UDim2.fromScale(0, 1), Vector2.new(0, 1))
	local vignetteLeft = edgeStrip("VignetteLeft", UDim2.new(0, 96, 1, 0), UDim2.fromScale(0, 0), Vector2.new(0, 0))
	local vignetteRight = edgeStrip("VignetteRight", UDim2.new(0, 96, 1, 0), UDim2.fromScale(1, 0), Vector2.new(1, 0))

	-- On-foot shallows proximity pill (cream pill, sage 1.5 px stroke).
	local hintPill = Instance.new("TextButton")
	hintPill.Name = "ShallowsHintPill"
	hintPill.AnchorPoint = Vector2.new(0.5, 1)
	hintPill.Position = UDim2.new(0.5, 0, 1, -232)
	hintPill.Size = UDim2.fromOffset(420, 64)
	hintPill.BackgroundColor3 = CREAM
	hintPill.BackgroundTransparency = 1
	hintPill.BorderSizePixel = 0
	hintPill.AutoButtonColor = false
	hintPill.Text = ""
	hintPill.Visible = false
	hintPill.ZIndex = 21
	addCorner(hintPill, 18)
	addStroke(hintPill, SAGE, 1.5)
	hintPill.Parent = screenGui
	local hintLine1 = makeLabel(hintPill, {
		Name = "Line1",
		Size = UDim2.new(1, -34, 0, 24),
		Position = UDim2.fromOffset(17, 8),
		Text = "The tide pulls hard past here.",
		TextColor3 = CHARCOAL,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
	})
	local hintLine2 = makeLabel(hintPill, {
		Name = "Line2",
		Size = UDim2.new(1, -34, 0, 20),
		Position = UDim2.fromOffset(17, 32),
		Text = "A boat will take you further. Rent one at the Pier Dock.",
		TextColor3 = MUTED,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
	})
	local hintClose = makeLabel(hintPill, {
		Name = "Dismiss",
		Size = UDim2.fromOffset(44, 18),
		Position = UDim2.new(1, -50, 0, 6),
		Text = "hide",
		TextColor3 = MUTED,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTransparency = 1,
		ZIndex = 2,
	})

	-- Friendly one-shot pushback toast near the bottom (no harsh errors).
	local toastFrame = Instance.new("Frame")
	toastFrame.Name = "OceanToast"
	toastFrame.AnchorPoint = Vector2.new(0.5, 1)
	toastFrame.Position = UDim2.new(0.5, 0, 1, -304)
	toastFrame.Size = UDim2.fromOffset(420, 40)
	toastFrame.BackgroundColor3 = PANEL
	toastFrame.BackgroundTransparency = 1
	toastFrame.BorderSizePixel = 0
	toastFrame.Visible = false
	toastFrame.ZIndex = 22
	addCorner(toastFrame, 20)
	addStroke(toastFrame, Color3.fromRGB(176, 202, 222), 1.5)
	toastFrame.Parent = screenGui
	local toastLabel = makeLabel(toastFrame, {
		Name = "Label",
		Size = UDim2.new(1, -24, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		Text = "",
		TextColor3 = CHARCOAL,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
	})

	-- Gold-edged "New Idea" banner.
	local ideaBanner = Instance.new("Frame")
	ideaBanner.Name = "SailIdeaBanner"
	ideaBanner.AnchorPoint = Vector2.new(0.5, 0)
	ideaBanner.Position = UDim2.new(0.5, 0, 0, 82)
	ideaBanner.Size = UDim2.fromOffset(470, 72)
	ideaBanner.BackgroundColor3 = Color3.fromRGB(248, 238, 214)
	ideaBanner.BackgroundTransparency = 1
	ideaBanner.BorderSizePixel = 0
	ideaBanner.Visible = false
	ideaBanner.ZIndex = 70
	addCorner(ideaBanner, 14)
	addStroke(ideaBanner, GOLD, 2)
	ideaBanner.Parent = screenGui
	local ideaArrow = Instance.new("Frame")
	ideaArrow.Name = "DockArrow"
	ideaArrow.Size = UDim2.fromOffset(44, 6)
	ideaArrow.AnchorPoint = Vector2.new(0.5, 0.5)
	ideaArrow.Position = UDim2.new(0.5, 0, 0, -22)
	ideaArrow.BackgroundColor3 = GOLD
	ideaArrow.BorderSizePixel = 0
	ideaArrow.Visible = false
	ideaArrow.ZIndex = 72
	addCorner(ideaArrow, 3)
	ideaArrow.Parent = screenGui
	local arrowHead = Instance.new("Frame")
	arrowHead.Name = "Head"
	arrowHead.Size = UDim2.fromOffset(14, 14)
	arrowHead.AnchorPoint = Vector2.new(0.5, 0.5)
	arrowHead.Position = UDim2.new(1, -2, 0.5, 0)
	arrowHead.Rotation = 45
	arrowHead.BackgroundColor3 = GOLD
	arrowHead.BorderSizePixel = 0
	arrowHead.Parent = ideaArrow
	local ideaTitle = makeLabel(ideaBanner, {
		Name = "Title",
		Size = UDim2.new(1, -32, 0, 26),
		Position = UDim2.fromOffset(16, 10),
		Text = BoatConfig.IdeaTitle,
		TextColor3 = CHARCOAL,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
	})
	local ideaBody = makeLabel(ideaBanner, {
		Name = "Body",
		Size = UDim2.new(1, -32, 0, 26),
		Position = UDim2.fromOffset(16, 36),
		Text = BoatConfig.IdeaBody,
		TextColor3 = Color3.fromRGB(110, 96, 66),
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
	})

	-- Outer sea fog warning.
	local fogWarning = Instance.new("Frame")
	fogWarning.Name = "OuterFogWarning"
	fogWarning.AnchorPoint = Vector2.new(0.5, 0)
	fogWarning.Position = UDim2.new(0.5, 0, 0, 116)
	fogWarning.Size = UDim2.fromOffset(400, 44)
	fogWarning.BackgroundColor3 = Color3.fromRGB(236, 242, 244)
	fogWarning.BackgroundTransparency = 1
	fogWarning.BorderSizePixel = 0
	fogWarning.Visible = false
	fogWarning.ZIndex = 30
	addCorner(fogWarning, 14)
	addStroke(fogWarning, Color3.fromRGB(128, 160, 176), 1.5)
	fogWarning.Parent = screenGui
	local fogLabel = makeLabel(fogWarning, {
		Name = "Label",
		Size = UDim2.new(1, -24, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		Text = BoatConfig.FogWarning,
		TextColor3 = Color3.fromRGB(64, 80, 92),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
	})

	-- First-boarding tutorial card.
	local tutorialCard = Instance.new("Frame")
	tutorialCard.Name = "BoardingTutorial"
	tutorialCard.AnchorPoint = Vector2.new(0, 0)
	-- Sit below the weather chip and Ferryman pill (both in the top-left HUD
	-- column) so boarding instructions never cover those panels.
	tutorialCard.Position = UDim2.new(0, 22, 0, 190)
	tutorialCard.Size = UDim2.fromOffset(280, 168)
	tutorialCard.BackgroundColor3 = PANEL
	tutorialCard.BackgroundTransparency = 0.04
	tutorialCard.BorderSizePixel = 0
	tutorialCard.Visible = false
	tutorialCard.ZIndex = 35
	addCorner(tutorialCard, 14)
	addStroke(tutorialCard, SAGE, 1.5)
	tutorialCard.Parent = screenGui
	makeLabel(tutorialCard, {
		Name = "Title",
		Size = UDim2.new(1, -28, 0, 24),
		Position = UDim2.fromOffset(14, 10),
		Text = "Steering your boat",
		TextColor3 = CHARCOAL,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
	})
	local tutorialLines = BoatConfig.TutorialLines
	local lineText = table.concat(tutorialLines, "\n")
	makeLabel(tutorialCard, {
		Name = "Lines",
		Size = UDim2.new(1, -28, 0, 92),
		Position = UDim2.fromOffset(14, 36),
		Text = lineText,
		TextColor3 = Color3.fromRGB(92, 88, 78),
		TextSize = 12,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	local tutorialDismiss = makeButton(tutorialCard, {
		Name = "DismissTutorial",
		Size = UDim2.fromOffset(120, 28),
		Position = UDim2.new(1, -134, 1, -36),
		BackgroundColor3 = SAGE,
		Text = "Got it",
		TextColor3 = CREAM,
		TextSize = 12,
		ZIndex = 36,
	})
	addCorner(tutorialDismiss, 10)

	-- HUD Boat pill (also reachable via C and the Phone menu app).
	local boatButton = makeButton(screenGui, {
		Name = "HudBoatButton",
		Size = UDim2.fromOffset(96, 32),
		Position = UDim2.new(0, 16, 1, -18),
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = SKY,
		Text = "BOAT [C]",
		TextColor3 = CREAM,
		TextSize = 11,
		ZIndex = 15,
	})
	addCorner(boatButton, 10)
	addStroke(boatButton, Color3.fromRGB(230, 242, 246), 1)

	-- Full-screen backdrop blocks HUD clicks while the boat panel is open.
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "BoatPanelBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(25, 27, 24)
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Visible = false
	backdrop.ZIndex = 1
	backdrop.Parent = panelGui

	-- Boat Deck / Sea Chart modal panel.
	local panel = Instance.new("Frame")
	panel.Name = "BoatDeckPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(560, 560)
	panel.BackgroundColor3 = PANEL
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.ZIndex = 60
	panel.Parent = panelGui
	addCorner(panel, 18)
	addStroke(panel, SAGE, 2)
	local panelScale = Instance.new("UIScale")
	panelScale.Name = "ResponsiveScale"
	panelScale.Scale = 1
	panelScale.Parent = panel

	local panelTitle = makeLabel(panel, {
		Name = "Title",
		Size = UDim2.fromOffset(280, 30),
		Position = UDim2.fromOffset(24, 18),
		Text = "Boat Dock",
		TextColor3 = CHARCOAL,
		Font = Enum.Font.GothamBold,
		TextSize = 20,
		ZIndex = 61,
	})
	local panelSubtitle = makeLabel(panel, {
		Name = "Subtitle",
		Size = UDim2.new(1, -150, 0, 20),
		Position = UDim2.fromOffset(24, 48),
		Text = "Row out past the shallows and find the cove's quiet corners.",
		TextColor3 = MUTED,
		TextSize = 12,
		ZIndex = 61,
	})
	local closeButton = makeButton(panel, {
		Name = "Close",
		Size = UDim2.fromOffset(36, 36),
		Position = UDim2.new(1, -24, 0, 20),
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = SAND,
		Text = "X",
		TextColor3 = CHARCOAL,
		TextSize = 14,
		ZIndex = 62,
	})
	addCorner(closeButton, 18)

	local panelTabs = Instance.new("Frame")
	panelTabs.Name = "Tabs"
	panelTabs.BackgroundTransparency = 1
	panelTabs.Position = UDim2.fromOffset(24, 78)
	panelTabs.Size = UDim2.fromOffset(320, 34)
	panelTabs.ZIndex = 62
	panelTabs.Parent = panel

	local boatTab = makeButton(panelTabs, {
		Name = "BoatTab",
		Size = UDim2.fromOffset(140, 32),
		Position = UDim2.fromOffset(0, 0),
		BackgroundColor3 = SAGE,
		Text = "Boat Rentals",
		TextColor3 = CREAM,
		TextSize = 12,
		ZIndex = 63,
	})
	addCorner(boatTab, 10)
	local chartTab = makeButton(panelTabs, {
		Name = "ChartTab",
		Size = UDim2.fromOffset(140, 32),
		Position = UDim2.fromOffset(148, 0),
		BackgroundColor3 = SAND,
		Text = "Sea Chart",
		TextColor3 = CHARCOAL,
		TextSize = 12,
		ZIndex = 63,
	})
	addCorner(chartTab, 10)

	local statusLabel = makeLabel(panel, {
		Name = "Status",
		Size = UDim2.new(1, -48, 0, 20),
		Position = UDim2.fromOffset(24, 118),
		Text = "Your boat: Driftwood Rowboat",
		TextColor3 = SAGE_DARK,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		ZIndex = 61,
	})

	local function makeScroll(name: string): ScrollingFrame
		local scroll = Instance.new("ScrollingFrame")
		scroll.Name = name
		scroll.Position = UDim2.fromOffset(24, 144)
		scroll.Size = UDim2.new(1, -48, 0, 356)
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.ScrollBarThickness = 5
		scroll.ScrollBarImageColor3 = SAGE
		scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroll.ScrollingDirection = Enum.ScrollingDirection.Y
		scroll.ZIndex = 61
		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 8)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = scroll
		scroll.Parent = panel
		return scroll
	end
	local boatTabContent = makeScroll("BoatTabContent")
	local chartTabContent = makeScroll("ChartTabContent")
	chartTabContent.Visible = false

	local actionButton = makeButton(panel, {
		Name = "BoatAction",
		Size = UDim2.fromOffset(190, 36),
		Position = UDim2.new(1, -24, 1, -22),
		AnchorPoint = Vector2.new(1, 1),
		BackgroundColor3 = SAGE,
		Text = "Summon boat",
		TextColor3 = CREAM,
		TextSize = 13,
		ZIndex = 62,
	})
	addCorner(actionButton, 12)
	local dockNote = makeLabel(panel, {
		Name = "DockNote",
		Size = UDim2.new(1, -240, 0, 18),
		Position = UDim2.fromOffset(24, 520),
		Text = "Rent or return boats at the Boat Dock at the pier head.",
		TextColor3 = MUTED,
		TextSize = 11,
		ZIndex = 62,
	})
	local _ = dockNote

	return {
		screenGui = screenGui,
		hintPill = hintPill,
		hintLine1 = hintLine1,
		hintLine2 = hintLine2,
		hintClose = hintClose,
		toastFrame = toastFrame,
		toastLabel = toastLabel,
		vignetteTop = vignetteTop,
		vignetteBottom = vignetteBottom,
		vignetteLeft = vignetteLeft,
		vignetteRight = vignetteRight,
		ideaBanner = ideaBanner,
		ideaArrow = ideaArrow,
		ideaTitle = ideaTitle,
		ideaBody = ideaBody,
		fogWarning = fogWarning,
		fogLabel = fogLabel,
		tutorialCard = tutorialCard,
		panel = panel,
		panelTabs = panelTabs,
		boatTab = boatTab,
		chartTab = chartTab,
		panelTitle = panelTitle,
		panelSubtitle = panelSubtitle,
		boatTabContent = boatTabContent,
		chartTabContent = chartTabContent,
		closeButton = closeButton,
		statusLabel = statusLabel,
		actionButton = actionButton,
		boatButton = boatButton,
		backdrop = backdrop,
		panelScale = panelScale,
	}
end

-- Panel rendering -----------------------------------------------------------

local function clearChildren(parent: Instance)
	for _, child in parent:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

local function refreshBoatTab()
	local ui = refs
	if not ui then
		return
	end
	local content = ui.boatTabContent
	clearChildren(content)

	local order = 0
	for _, def in BoatConfig.Tiers do
		order += 1
		local owned = state.Tier >= def.Tier
		local current = state.Tier == def.Tier
		local card = Instance.new("Frame")
		card.Name = `BoatTier_{def.Tier}`
		card.Size = UDim2.new(1, -8, 0, 98)
		card.LayoutOrder = order
		card.BackgroundColor3 = if current then Color3.fromRGB(236, 244, 232) else Color3.fromRGB(250, 247, 240)
		card.BorderSizePixel = 0
		card.ZIndex = 62
		card.Parent = content
		addCorner(card, 12)
		addStroke(card, if current then SAGE else Color3.fromRGB(222, 214, 200), if current then 2 else 1)

		makeLabel(card, {
			Size = UDim2.new(1, -170, 0, 22),
			Position = UDim2.fromOffset(14, 10),
			Text = def.Name,
			TextColor3 = CHARCOAL,
			Font = Enum.Font.GothamBold,
			TextSize = 15,
			ZIndex = 63,
		})
		makeLabel(card, {
			Size = UDim2.new(1, -170, 0, 18),
			Position = UDim2.fromOffset(14, 32),
			Text = `Top speed {def.MaxSpeed} · {if def.StormCapable then "storm-capable" else "calm-water hull"}`,
			TextColor3 = SAGE_DARK,
			TextSize = 11,
			Font = Enum.Font.GothamMedium,
			ZIndex = 63,
		})
		makeLabel(card, {
			Size = UDim2.new(1, -170, 0, 38),
			Position = UDim2.fromOffset(14, 52),
			Text = def.Description,
			TextColor3 = MUTED,
			TextSize = 10,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			ZIndex = 63,
		})

		local costText = if owned then (if current then "Owned · Active" else "Owned") else BoatConfig.describeCost(def.Tier)
		if not owned then
			-- Use readable material names from ItemsConfig.
			local parts = { `{def.Coins}c` }
			for itemId, count in def.Materials do
				local item = ItemsConfig.get(itemId)
				table.insert(parts, `{count}x {if item then item.DisplayName else itemId}`)
			end
			costText = table.concat(parts, " + ")
		end
		local buy = makeButton(card, {
			Name = `BuyTier{def.Tier}`,
			Size = UDim2.fromOffset(140, 34),
			Position = UDim2.new(1, -12, 0, 32),
			AnchorPoint = Vector2.new(1, 0),
			BackgroundColor3 = if owned then SAND else SAGE,
			Text = costText,
			TextColor3 = if owned then MUTED else CREAM,
			TextSize = 10,
			ZIndex = 64,
		})
		addCorner(buy, 10)
		buy.AutoButtonColor = not owned
		buy.Activated:Connect(function()
			if owned then
				return
			end
			sendRequest({ Action = "Buy", Tier = def.Tier })
		end)
	end
end

local function refreshChartTab()
	local ui = refs
	if not ui then
		return
	end
	local content = ui.chartTabContent
	clearChildren(content)
	local order = 0

	local pos = state.BoatPosition
	local posText = if pos then `Boat position: ({math.floor(pos.X)}, {math.floor(pos.Z)})` else "Boat position: docked"
	local posRow = Instance.new("Frame")
	posRow.Name = "BoatPositionCard"
	posRow.Size = UDim2.new(1, -8, 0, 42)
	posRow.LayoutOrder = order
	posRow.BackgroundColor3 = Color3.fromRGB(236, 244, 246)
	posRow.BorderSizePixel = 0
	posRow.ZIndex = 62
	posRow.Parent = content
	addCorner(posRow, 10)
	makeLabel(posRow, {
		Size = UDim2.new(1, -24, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		Text = posText .. " · Sea Chart lists every region and the fish you have found there.",
		TextColor3 = SAGE_DARK,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 63,
	})

	local regionOrder: { Types.OceanRegion } = { "Shallows", "Reef", "OpenSea", "DeepTrench" }
	for _, region in regionOrder do
		order += 1
		local def = (OceanConfig.Regions :: any)[region]
		local fishList = FishingConfig.getRegionFish(region :: Types.OceanRegion)
		local foundCount = 0
		for _, fish in fishList do
			local entry = journal[fish.Id]
			if entry and entry.Count > 0 then
				foundCount += 1
			end
		end
		local card = Instance.new("Frame")
		card.Name = `ChartRegion_{region}`
		card.Size = UDim2.new(1, -8, 0, 122)
		card.LayoutOrder = order
		card.BackgroundColor3 = Color3.fromRGB(250, 247, 240)
		card.BorderSizePixel = 0
		card.ZIndex = 62
		card.Parent = content
		addCorner(card, 12)
		addStroke(card, Color3.fromRGB(222, 214, 200), 1)

		makeLabel(card, {
			Size = UDim2.new(1, -24, 0, 20),
			Position = UDim2.fromOffset(14, 8),
			Text = `{def.Name}  ·  {foundCount}/{#fishList} fish found`,
			TextColor3 = CHARCOAL,
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			ZIndex = 63,
		})
		local subtitle: string = (def :: any).Subtitle or ""
		makeLabel(card, {
			Size = UDim2.new(1, -24, 0, 16),
			Position = UDim2.fromOffset(14, 27),
			Text = subtitle,
			TextColor3 = MUTED,
			TextSize = 10,
			ZIndex = 63,
		})
		local names: { string } = {}
		for _, fish in fishList do
			local entry = journal[fish.Id]
			if entry and entry.Count > 0 then
				table.insert(names, fish.DisplayName)
			else
				table.insert(names, "???")
			end
		end
		makeLabel(card, {
			Size = UDim2.new(1, -28, 0, 70),
			Position = UDim2.fromOffset(14, 46),
			Text = table.concat(names, "  ·  "),
			TextColor3 = Color3.fromRGB(92, 88, 78),
			TextSize = 10,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			ZIndex = 63,
		})
	end
	order += 1
	local tip = makeLabel(content, {
		Size = UDim2.new(1, -8, 0, 30),
		LayoutOrder = order,
		Text = "Deep water holds rarer fish. Moving boats scare the line - hold still to cast.",
		TextColor3 = MUTED,
		TextSize = 10,
		TextWrapped = true,
		ZIndex = 62,
	})
	local _ = tip
end

local function refreshPanelStatus()
	local ui = refs
	if not ui then
		return
	end
	ui.statusLabel.Text = `Your boat: {state.TierName}`
	if panelTab == "Boat" then
		ui.panelTitle.Text = "Boat Dock"
		ui.panelSubtitle.Text = "Row out past the shallows and find the cove's quiet corners."
		ui.boatTab.BackgroundColor3 = SAGE
		ui.boatTab.TextColor3 = CREAM
		ui.chartTab.BackgroundColor3 = SAND
		ui.chartTab.TextColor3 = CHARCOAL
		ui.boatTabContent.Visible = true
		ui.chartTabContent.Visible = false
		ui.actionButton.Visible = true
		ui.actionButton.Active = true
		refreshBoatTab()
		if state.Seated then
			ui.actionButton.Text = `Dock at Pier [{BoatConfig.DockKey}]`
			ui.actionButton.BackgroundColor3 = SKY
		elseif state.HasBoat then
			ui.actionButton.Text = "Return boat to dock"
			ui.actionButton.BackgroundColor3 = SAGE
		else
			ui.actionButton.Text = "Summon boat"
			ui.actionButton.BackgroundColor3 = SAGE
		end
	else
		ui.panelTitle.Text = "Sea Chart"
		ui.panelSubtitle.Text = "Regions, fish you have found, and where your boat is right now."
		ui.chartTab.BackgroundColor3 = SAGE
		ui.chartTab.TextColor3 = CREAM
		ui.boatTab.BackgroundColor3 = SAND
		ui.boatTab.TextColor3 = CHARCOAL
		ui.boatTabContent.Visible = false
		ui.chartTabContent.Visible = true
		ui.actionButton.Visible = false
		refreshChartTab()
	end
end

local function openPanel(tab: "Boat" | "Chart"?)
	panelSyncKey = ""
	local ui = refs
	if not ui then
		return
	end
	if not panelOpen and UIController.isModalOpen() then
		return
	end
	if tab then
		panelTab = tab
	end
	panelOpen = true
	player:SetAttribute("OceanPanelOpen", true)
	ui.backdrop.Visible = true
	ui.backdrop.Active = true
	ui.panel.Visible = true
	refreshPanelStatus()
	sendRequest({ Action = "Sync" })
end

local function closePanel()
	local ui = refs
	if not ui then
		return
	end
	panelOpen = false
	player:SetAttribute("OceanPanelOpen", nil)
	ui.backdrop.Visible = false
	ui.backdrop.Active = false
	ui.panel.Visible = false
end

-- Guidance widgets -----------------------------------------------------------

local function showHint(on: boolean)
	local ui = refs
	if not ui then
		return
	end
	if hintVisible == on then
		return
	end
	hintVisible = on
	if hintTween then
		hintTween:Cancel()
	end
	if on then
		ui.hintPill.Visible = true
		ui.hintPill.BackgroundTransparency = 1
		ui.hintLine1.TextTransparency = 1
		ui.hintLine2.TextTransparency = 1
		ui.hintClose.TextTransparency = 1
		local upTween = TweenService:Create(ui.hintPill, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0.04,
		})
		hintTween = upTween
		upTween:Play()
		TweenService:Create(ui.hintLine1, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
		TweenService:Create(ui.hintLine2, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
		TweenService:Create(ui.hintClose, TweenInfo.new(0.2), { TextTransparency = 0.15 }):Play()
	else
		local fade = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local downTween = TweenService:Create(ui.hintPill, fade, { BackgroundTransparency = 1 })
		hintTween = downTween
		downTween:Play()
		TweenService:Create(ui.hintLine1, fade, { TextTransparency = 1 }):Play()
		TweenService:Create(ui.hintLine2, fade, { TextTransparency = 1 }):Play()
		TweenService:Create(ui.hintClose, fade, { TextTransparency = 1 }):Play()
		local token = os.clock()
		task.delay(0.22, function()
			if refs and not hintVisible and os.clock() - token < 1 then
				refs.hintPill.Visible = false
			end
		end)
	end
end

local function showOceanToast(text: string, duration: number?)
	local ui = refs
	if not ui then
		return
	end
	ui.toastLabel.Text = text
	ui.toastFrame.Visible = true
	toastUntil = os.clock() + (duration or 3.2)
	ui.toastFrame.BackgroundTransparency = 1
	ui.toastLabel.TextTransparency = 1
	TweenService:Create(ui.toastFrame, TweenInfo.new(0.18), { BackgroundTransparency = 0.05 }):Play()
	TweenService:Create(ui.toastLabel, TweenInfo.new(0.18), { TextTransparency = 0 }):Play()
end

local function hideOceanToastIfDue()
	local ui = refs
	if not ui or not ui.toastFrame.Visible then
		return
	end
	if os.clock() < toastUntil then
		return
	end
	toastUntil = 0
	local out = TweenInfo.new(0.25)
	TweenService:Create(ui.toastFrame, out, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(ui.toastLabel, out, { TextTransparency = 1 }):Play()
	task.delay(0.28, function()
		if refs and toastUntil == 0 then
			refs.toastFrame.Visible = false
		end
	end)
end

local function flashVignette()
	local ui = refs
	if not ui then
		return
	end
	local strips = { ui.vignetteTop, ui.vignetteBottom, ui.vignetteLeft, ui.vignetteRight }
	local peak = 0.85 -- 15% opacity, the ceiling for the soft blue edge.
	local up = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local down = TweenInfo.new(0.26, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, strip in strips do
		strip.BackgroundTransparency = 1
		local tween = TweenService:Create(strip, up, { BackgroundTransparency = peak })
		tween.Completed:Once(function()
			if strip.Parent then
				TweenService:Create(strip, down, { BackgroundTransparency = 1 }):Play()
			end
		end)
		tween:Play()
	end
end

local function showIdeaBanner()
	local ui = refs
	if not ui then
		return
	end
	ui.ideaBanner.Visible = true
	ui.ideaBanner.BackgroundTransparency = 1
	ui.ideaTitle.TextTransparency = 1
	ui.ideaBody.TextTransparency = 1
	ui.ideaArrow.Visible = true
	ideaArrowUntil = os.clock() + 10
	ideaToken += 1
	local token = ideaToken
	TweenService:Create(ui.ideaBanner, TweenInfo.new(0.2), { BackgroundTransparency = 0.04 }):Play()
	TweenService:Create(ui.ideaTitle, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
	TweenService:Create(ui.ideaBody, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()

	-- Local-only gold world beam over the Boat Dock.
	local folder = Workspace:FindFirstChild("SaltpineOceanLocal")
	if not folder or not folder:IsA("Folder") then
		if folder then
			folder:Destroy()
		end
		local created = Instance.new("Folder")
		created.Name = "SaltpineOceanLocal"
		created.Parent = Workspace
		folder = created
	end
	ideaBeamFolder = folder :: Folder
	local old = (ideaBeamFolder :: Folder):FindFirstChild("DockGuideBeam")
	if old then
		old:Destroy()
	end
	local beam = Instance.new("Part")
	beam.Name = "DockGuideBeam"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanTouch = false
	beam.CanQuery = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = GOLD
	beam.Transparency = 0.42
	beam.Size = Vector3.new(2.4, 34, 2.4)
	beam.CFrame = CFrame.new(OceanConfig.DockSignPosition.X, 18, OceanConfig.DockSignPosition.Z)
	beam.Parent = ideaBeamFolder
	ideaBeam = beam

	task.delay(10, function()
		if token ~= ideaToken then
			return
		end
		if refs then
			local fade = TweenInfo.new(0.3)
			TweenService:Create(refs.ideaBanner, fade, { BackgroundTransparency = 1 }):Play()
			TweenService:Create(refs.ideaTitle, fade, { TextTransparency = 1 }):Play()
			TweenService:Create(refs.ideaBody, fade, { TextTransparency = 1 }):Play()
			refs.ideaArrow.Visible = false
			task.delay(0.32, function()
				if refs and os.clock() > ideaArrowUntil then
					refs.ideaBanner.Visible = false
				end
			end)
		end
		if ideaBeam and ideaBeam.Parent then
			ideaBeam:Destroy()
		end
		ideaBeam = nil
	end)
end

local function updateIdeaArrow()
	local ui = refs
	if not ui or not ui.ideaArrow.Visible then
		return
	end
	if os.clock() > ideaArrowUntil then
		ui.ideaArrow.Visible = false
		if ideaBeam and ideaBeam.Parent then
			ideaBeam:Destroy()
		end
		ideaBeam = nil
		return
	end
	local camera = Workspace.CurrentCamera
	local root = getRoot()
	if not camera or not root then
		return
	end
	local dockScreen, onScreen = camera:WorldToViewportPoint(dockWorldPosition())
	local from = Vector2.new(camera.ViewportSize.X * 0.5, 180)
	local to = Vector2.new(dockScreen.X, math.max(120, dockScreen.Y))
	local dir = to - from
	if dir.Magnitude < 1 then
		ui.ideaArrow.Rotation = 0
		return
	end
	local angle = math.deg(math.atan2(dir.Y, dir.X))
	ui.ideaArrow.Rotation = angle
	local px = math.clamp(from.X + dir.Unit.X * 122, 70, camera.ViewportSize.X - 70)
	local py = math.clamp(from.Y + dir.Unit.Y * 46, 50, 180)
	ui.ideaBanner.Position = UDim2.new(0.5, 0, 0, 86)
	ui.ideaArrow.Position = UDim2.fromOffset(px, py)
	local _ = onScreen
end

-- State updates --------------------------------------------------------------

local function onBoatState(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local nextState = payload :: Types.BoatState
	if typeof(nextState.HasBoat) ~= "boolean" then
		return
	end
	-- Preserve numeric defaults if a field is omitted.
	state = {
		HasBoat = nextState.HasBoat == true,
		Seated = nextState.Seated == true,
		Tier = if typeof(nextState.Tier) == "number" then nextState.Tier else 1,
		TierName = if typeof(nextState.TierName) == "string" then nextState.TierName else "Driftwood Rowboat",
		MaxSpeed = if typeof(nextState.MaxSpeed) == "number" then nextState.MaxSpeed else 23,
		BoatPosition = if typeof(nextState.BoatPosition) == "Vector3" then nextState.BoatPosition else nil,
		BoatYaw = if typeof(nextState.BoatYaw) == "number" then nextState.BoatYaw else 0,
		NearLimit = nextState.NearLimit == true,
		PushSerial = if typeof(nextState.PushSerial) == "number" then nextState.PushSerial else 0,
		IdeaSeen = nextState.IdeaSeen == true,
		IdeaSerial = if typeof(nextState.IdeaSerial) == "number" then nextState.IdeaSerial else 0,
	}

	-- First-time pushback feedback. Throttled client-side so a stubborn wade
	-- reads as one friendly nudge, not a stream of toasts.
	if state.PushSerial > lastPushSerial then
		lastPushSerial = state.PushSerial
		if os.clock() - lastPushToastAt > 18 then
			lastPushToastAt = os.clock()
			showOceanToast(BoatConfig.PushbackToast, 3.2)
			flashVignette()
		end
	end

	-- First-time "New Idea: Sail the Cove." banner + dock wayfinding.
	if state.IdeaSerial > lastIdeaSerial and state.IdeaSerial > 0 then
		lastIdeaSerial = state.IdeaSerial
		showIdeaBanner()
	elseif state.IdeaSerial > lastIdeaSerial then
		lastIdeaSerial = state.IdeaSerial
	end

	-- First boarding tutorial card.
	if state.Seated and not previousSeated then
		if not tutorialShown then
			tutorialShown = true
			tutorialDismissed = false
			tutorialHideAt = os.clock() + 12
			if refs then
				refs.tutorialCard.Visible = true
			end
		end
	elseif state.Seated and tutorialDismissed then
		if refs then
			refs.tutorialCard.Visible = false
		end
	end
	if not state.Seated and refs then
		refs.tutorialCard.Visible = false
	end
	previousSeated = state.Seated

	-- Outer fog warning state (only for the player actively steering the hull).
	local seatedNear = state.NearLimit and state.Seated
	if seatedNear ~= lastNearLimit then
		lastNearLimit = seatedNear
		local ui = refs
		if ui then
			if seatedNear then
				ui.fogWarning.Visible = true
				ui.fogWarning.BackgroundTransparency = 1
				ui.fogLabel.TextTransparency = 1
				TweenService:Create(ui.fogWarning, TweenInfo.new(0.25), { BackgroundTransparency = 0.08 }):Play()
				TweenService:Create(ui.fogLabel, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
			else
				local out = TweenInfo.new(0.35)
				TweenService:Create(ui.fogWarning, out, { BackgroundTransparency = 1 }):Play()
				TweenService:Create(ui.fogLabel, out, { TextTransparency = 1 }):Play()
				task.delay(0.38, function()
					if refs and not (state.NearLimit and state.Seated) then
						refs.fogWarning.Visible = false
					end
				end)
			end
		end
	end

	-- Update panel status live while open (only when something visible changed).
	if panelOpen then
		local key = `{state.Tier}|{state.Seated}|{state.HasBoat}|{tutorialShown}|{if state.BoatPosition then math.floor(state.BoatPosition.X) else 0},{if state.BoatPosition then math.floor(state.BoatPosition.Z) else 0}`
		if key ~= panelSyncKey then
			panelSyncKey = key
			refreshPanelStatus()
		end
	end
	if refs then
		refs.boatButton.Text = if state.Seated then `DOCK [{BoatConfig.DockKey}]` else if state.HasBoat then "BOAT" else `BOAT [{BoatConfig.DockKey}]`
		refs.boatButton.BackgroundColor3 = if state.Seated then SKY else SAGE_DARK
	end

end

-- Frame loop -----------------------------------------------------------------

local function nearShoreLimit(root: BasePart): boolean
	if root.Position.Z > -100 then
		return false
	end
	if math.abs(root.Position.X) > 260 then
		return false
	end
	if OceanConfig.isWalkableRect(root.Position.X, root.Position.Z) then
		-- On the pier / dock / finger footprint: only nag when actually in the
		-- water beside it, not when standing on a solid or floating deck.
		local walkables: { Instance } = {}
		for _, part in CollectionService:GetTagged("OceanWalkable") do
			if part:IsA("BasePart") then
				table.insert(walkables, part)
			end
		end
		if #walkables > 0 then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = walkables
			params.IgnoreWater = true
			local hit = Workspace:Raycast(root.Position + Vector3.new(0, 2, 0), Vector3.new(0, -30, 0), params)
			if hit and hit.Instance:IsA("BasePart") and CollectionService:HasTag(hit.Instance, "OceanWalkable") then
				return false
			end
		end
	end
	local limitZ = OceanConfig.ShoreWalkLimitZ
	local dz = root.Position.Z - limitZ
	-- On the shore side (dz > 0) within 12 studs of the line, or just inside.
	return dz <= 12 and dz >= -6
end

local function updateHint()
	local ui = refs
	if not ui then
		return
	end
	local root = getRoot()
	local now = os.clock()
	local near = false
	if root and not state.Seated and not panelOpen and not UIController.isModalOpen() and not UIController.isBuildMode() then
		if now >= hintSuppressedUntil then
			near = nearShoreLimit(root)
		end
	end
	showHint(near)
end

local function updateEdgeFog(dt: number)
	local target = 0
	if state.HasBoat and state.BoatPosition and state.Seated then
		local pos = state.BoatPosition :: Vector3
		local rect = OceanConfig.BoatBounds
		-- Only the outer three edges (open sea, west, east) thicken the fog.
		local dist = math.min(pos.X - rect.MinX, rect.MaxX - pos.X, pos.Z - rect.MinZ)
		target = math.clamp(1 - dist / BoatConfig.OuterFogDistance, 0, 1)
	end
	local alpha = 1 - math.exp(-dt * 3)
	fogFactor += (target - fogFactor) * alpha
	if state.NearLimit and state.Seated and fogFactor < 0.35 then
		fogFactor = math.max(fogFactor, 0.35)
	end
	AtmosphereController.setBoatEdgeFog(fogFactor)
end

local function updateTutorialTimer()
	local ui = refs
	if not ui then
		return
	end
	if ui.tutorialCard.Visible and not tutorialDismissed then
		if not state.Seated then
			ui.tutorialCard.Visible = false
		elseif tutorialHideAt > 0 and os.clock() > tutorialHideAt then
			tutorialDismissed = true
			ui.tutorialCard.Visible = false
		end
	end
end

local function wireInput(ui: UiRefs)
	ui.hintPill.Activated:Connect(function()
		hintSuppressedUntil = os.clock() + 20
		showHint(false)
	end)
	ui.boatTab.Activated:Connect(function()
		panelTab = "Boat"
		refreshPanelStatus()
	end)
	ui.chartTab.Activated:Connect(function()
		panelTab = "Chart"
		refreshPanelStatus()
	end)
	ui.closeButton.Activated:Connect(function()
		closePanel()
	end)
	ui.backdrop.Activated:Connect(function()
		closePanel()
	end)
	local function dismissTutorial()
		tutorialDismissed = true
		ui.tutorialCard.Visible = false
	end
	local dismissBtn = ui.tutorialCard:FindFirstChild("DismissTutorial")
	if dismissBtn and dismissBtn:IsA("TextButton") then
		dismissBtn.Activated:Connect(dismissTutorial)
	end
	ui.boatButton.Activated:Connect(function()
		if state.Seated then
			sendRequest({ Action = "Dock" })
		elseif panelOpen then
			closePanel()
		else
			openPanel("Boat")
		end
	end)
	ui.actionButton.Activated:Connect(function()
		if state.Seated then
			sendRequest({ Action = "Dock" })
		elseif state.HasBoat then
			sendRequest({ Action = "Dismiss" })
		else
			sendRequest({ Action = "Summon" })
			task.delay(0.45, function()
				local latest = refs
				if latest and panelOpen and state.Seated then
					closePanel()
				end
			end)
			return
		end
		task.delay(0.25, function()
			if panelOpen then
				refreshPanelStatus()
			end
		end)
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if panelOpen and input.KeyCode == Enum.KeyCode.Escape then
			closePanel()
			return
		end
		if input.KeyCode ~= Enum.KeyCode.C then
			return
		end
		if panelOpen then
			closePanel()
			return
		end
		if state.Seated then
			if not gameProcessed then
				sendRequest({ Action = "Dock" })
			end
			return
		end
		if gameProcessed then
			return
		end
		if not UIController.isModalOpen() and not UIController.isBuildMode() then
			openPanel("Boat")
		end
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, _player: Player)
		if prompt.Name == "OpenBoatDock" then
			if panelOpen and panelTab == "Boat" then
				closePanel()
			elseif not UIController.isModalOpen() and not UIController.isBuildMode() then
				openPanel("Boat")
			end
		end
	end)

	player.CharacterRemoving:Connect(function()
		closePanel()
		showHint(false)
	end)
end

function BoatController.start()
	if started then
		return
	end
	started = true

	local ui = buildGui()
	refs = ui
	wireInput(ui)
	UIController.setBoatPanelHandler(function()
		openPanel("Boat")
	end)
	-- Close the boat panel whenever another main modal opens so the two never
	-- stack on top of each other.
	UIController.onModalChanged(function(open: boolean)
		if open then
			if panelOpen then
				closePanel()
			end
			-- This ScreenGui stacks above the main modal layer so the boat panel
			-- can sit above the HUD, which means its HUD widgets must be hidden
			-- while a UIController modal is open.
			if refs then
				refs.boatButton.Visible = false
			end
		elseif refs then
			refs.boatButton.Visible = true
		end
	end)
	player:SetAttribute("OceanPanelOpen", nil)

	Net.on(Net.Events.BoatStateSync, onBoatState)
	Net.on(Net.Events.JournalSync, function(payload: any)
		if typeof(payload) == "table" then
			journal = payload :: Types.JournalData
			if panelOpen and panelTab == "Chart" then
				refreshChartTab()
			end
		end
	end)

	task.spawn(function()
		local ok, initial = pcall(function()
			return Net.invokeServer(Net.Functions.GetSnapshot)
		end)
		if ok and typeof(initial) == "table" and typeof((initial :: any).Journal) == "table" then
			journal = (initial :: any).Journal :: Types.JournalData
		end
		sendRequest({ Action = "Sync" })
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		local now = os.clock()
		updateEdgeFog(dt)
		updateHint()
		updateTutorialTimer()
		updateIdeaArrow()
		hideOceanToastIfDue()
		-- Subtle pulse on the guide beam while it's on screen.
		if ideaBeam and ideaBeam.Parent and now <= ideaArrowUntil then
			ideaBeam.Transparency = 0.38 + math.sin(now * 4) * 0.1
			ideaBeam.Size = Vector3.new(2.4 + math.sin(now * 3) * 0.4, 34, 2.4 + math.sin(now * 3) * 0.4)
		end
	end)

	-- Keep the HUD dock button visible and clear of the bottom satchel, which
	-- grows to nearly the full viewport width when many items are carried.
	local function fitHud()
		local ui = refs
		if not ui then
			return
		end
		local camera = Workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		local width = viewport.X
		local inset = GuiService:GetGuiInset()
		-- Always sit just above the bottom satchel/build bar so a wide hotbar
		-- can never be covered by the boat pill.
		if width < 560 then
			ui.boatButton.Size = UDim2.fromOffset(82, 30)
			ui.boatButton.Position = UDim2.new(0, 4, 1, -194)
		else
			ui.boatButton.Size = UDim2.fromOffset(96, 32)
			ui.boatButton.Position = UDim2.new(0, 16, 1, -194)
		end
		ui.hintPill.Position = if width < 900 then UDim2.new(0.5, 0, 1, -250) else UDim2.new(0.5, 0, 1, -232)
		ui.toastFrame.Position = if width < 900 then UDim2.new(0.5, 0, 1, -320) else UDim2.new(0.5, 0, 1, -304)
		-- Keep the tutorial card (168 tall, starting at y=190) from colliding
		-- with the right HUD column on narrow screens.
		local tutorialWidth = math.clamp(width - 22 - 210, 190, 280)
		ui.tutorialCard.Size = UDim2.fromOffset(tutorialWidth, 168)
		-- Fit the boat panel inside the safe viewport.
		local panelScaleValue = math.min(1, (viewport.X - 24) / 584, (viewport.Y - inset.Y - 24) / 584)
		ui.panelScale.Scale = math.clamp(panelScaleValue, 0.45, 1)
	end
	fitHud()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(fitHud)
	end

	print("[SaltpineCove][Ocean] client boat UI, hints, and sea chart ready")
end

return BoatController
