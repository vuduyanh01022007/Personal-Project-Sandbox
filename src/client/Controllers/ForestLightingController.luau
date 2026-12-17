--!strict
-- Heartwood Forest lantern HUD + lost-rescue overlay. The server owns
-- whether the forest is hazardous and whether the lantern is lit; this
-- controller renders the 60-second warning countdown, the L/tap toggle, a
-- local warm lantern glow, and the dark-gray "lost and rescued" screen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CREAM = Color3.fromRGB(247, 241, 228)
local CHARCOAL = Color3.fromRGB(58, 56, 50)
local SAGE_DARK = Color3.fromRGB(82, 107, 76)
local GOLD = Color3.fromRGB(232, 190, 96)
local CORAL = Color3.fromRGB(205, 92, 78)

type ForestPayload = {
	Inside: boolean?,
	Hazard: boolean?,
	Lit: boolean?,
	NeedsLight: boolean?,
	GraceRemaining: number?,
	Deep: boolean?,
	WarningActive: boolean?,
}

local started = false
local inside = false
local hazard = false
local lit = false
local needsLight = false
local graceRemaining = 0
local graceDeadline = 0

local hudFrame: Frame? = nil
local statusLabel: TextLabel? = nil
local detailLabel: TextLabel? = nil
local actionButton: TextButton? = nil
local overlay: Frame? = nil
local overlayToken = 0

local ForestLightingController = {}

local function sendToggle()
	Net.fireServer(Net.Events.ToggleLantern)
end

local function ensureLight(): PointLight?
	local character = player.Character
	if not character then
		return nil
	end
	local host: BasePart? = character:FindFirstChild("RightHand") :: BasePart?
	if not host then
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			host = root
		end
	end
	if not host then
		return nil
	end
	local existing = host:FindFirstChild("StormLanternGlow")
	if existing and existing:IsA("PointLight") then
		return existing
	end
	local light = Instance.new("PointLight")
	light.Name = "StormLanternGlow"
	light.Color = Color3.fromRGB(255, 206, 124)
	light.Range = 34
	light.Brightness = 2.6
	light.Shadows = false
	light.Enabled = false
	light.Parent = host
	return light
end

local function refreshGlow()
	local character = player.Character
	if not character then
		return
	end
	local light = ensureLight()
	if light then
		light.Enabled = lit
	end
end

local function buildHud()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SaltpineForestHud"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 46
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local frame = Instance.new("Frame")
	frame.Name = "ForestLanternHud"
	frame.Size = UDim2.fromOffset(420, 64)
	frame.Position = UDim2.new(0.5, 0, 0, 16)
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.BackgroundColor3 = Color3.fromRGB(46, 42, 36)
	frame.BackgroundTransparency = 0.1
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = screenGui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 18)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Outline"
	stroke.Color = SAGE_DARK
	stroke.Thickness = 2
	stroke.Parent = frame

	-- Small procedural lantern icon: handle ring, glass body, warm flame.
	local icon = Instance.new("Frame")
	icon.Size = UDim2.fromOffset(42, 42)
	icon.Position = UDim2.new(0, 16, 0.5, 0)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.BackgroundTransparency = 1
	icon.Parent = frame
	local handle = Instance.new("Frame")
	handle.Size = UDim2.fromOffset(18, 16)
	handle.Position = UDim2.fromOffset(12, 2)
	handle.BackgroundTransparency = 1
	handle.Parent = icon
	local handleCorner = Instance.new("UICorner")
	handleCorner.CornerRadius = UDim.new(0.5, 0)
	handleCorner.Parent = handle
	local handleStroke = Instance.new("UIStroke")
	handleStroke.Color = CREAM
	handleStroke.Thickness = 2.5
	handleStroke.Parent = handle
	local glass = Instance.new("Frame")
	glass.Name = "Glass"
	glass.Size = UDim2.fromOffset(24, 26)
	glass.Position = UDim2.fromOffset(9, 13)
	glass.BackgroundColor3 = Color3.fromRGB(244, 220, 154)
	glass.BorderSizePixel = 0
	glass.Parent = icon
	local glassCorner = Instance.new("UICorner")
	glassCorner.CornerRadius = UDim.new(0, 7)
	glassCorner.Parent = glass
	local flame = Instance.new("Frame")
	flame.Name = "Flame"
	flame.Size = UDim2.fromOffset(10, 12)
	flame.Position = UDim2.new(0.5, 0, 0.5, 0)
	flame.AnchorPoint = Vector2.new(0.5, 0.5)
	flame.BackgroundColor3 = Color3.fromRGB(255, 170, 74)
	flame.BorderSizePixel = 0
	flame.Parent = glass
	local flameCorner = Instance.new("UICorner")
	flameCorner.CornerRadius = UDim.new(0.5, 0)
	flameCorner.Parent = flame

	local status = Instance.new("TextLabel")
	status.Name = "Status"
	status.Size = UDim2.new(1, -160, 0, 22)
	status.Position = UDim2.fromOffset(72, 10)
	status.BackgroundTransparency = 1
	status.Font = Enum.Font.GothamBold
	status.TextSize = 14
	status.TextColor3 = CREAM
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextTruncate = Enum.TextTruncate.AtEnd
	status.Parent = frame

	local detail = Instance.new("TextLabel")
	detail.Name = "Detail"
	detail.Size = UDim2.new(1, -160, 0, 20)
	detail.Position = UDim2.fromOffset(72, 33)
	detail.BackgroundTransparency = 1
	detail.Font = Enum.Font.Gotham
	detail.TextSize = 11
	detail.TextColor3 = Color3.fromRGB(223, 213, 192)
	detail.TextXAlignment = Enum.TextXAlignment.Left
	detail.TextTruncate = Enum.TextTruncate.AtEnd
	detail.Parent = frame

	local button = Instance.new("TextButton")
	button.Name = "LanternToggle"
	button.Size = UDim2.fromOffset(100, 38)
	button.Position = UDim2.new(1, -14, 0.5, 0)
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.BackgroundColor3 = GOLD
	button.BorderSizePixel = 0
	button.Text = "LIGHT  [L]"
	button.Font = Enum.Font.GothamBold
	button.TextSize = 12
	button.TextColor3 = CHARCOAL
	button.AutoButtonColor = false
	button.Parent = frame
	local buttonCorner = Instance.new("UICorner")
	buttonCorner.CornerRadius = UDim.new(0, 14)
	buttonCorner.Parent = button
	button.Activated:Connect(sendToggle)

	hudFrame = frame
	statusLabel = status
	detailLabel = detail
	actionButton = button
end

local function refreshHud()
	local frame = hudFrame
	if not frame then
		return
	end
	frame.Visible = inside
	if not inside then
		return
	end
	local status = statusLabel
	local detail = detailLabel
	local button = actionButton
	if not status or not detail or not button then
		return
	end
	local stroke = frame:FindFirstChild("Outline")
	if needsLight then
		status.Text = "Heartwood Forest is dark"
		if math.floor(graceRemaining) > 0 then
			detail.Text = `Turn on your Storm Lantern — {math.ceil(graceRemaining)}s before you risk getting lost`
		else
			detail.Text = "Turn on your lantern now or you will be lost in the deep forest"
		end
		if stroke and stroke:IsA("UIStroke") then
			stroke.Color = CORAL
		end
		button.BackgroundColor3 = GOLD
		button.TextColor3 = CHARCOAL
		button.Text = "LIGHT  [L]"
		button.Visible = true
	elseif lit then
		status.Text = "Storm Lantern lit"
		detail.Text = "The deep forest is safe while your glow is on"
		if stroke and stroke:IsA("UIStroke") then
			stroke.Color = GOLD
		end
		button.BackgroundColor3 = Color3.fromRGB(104, 96, 84)
		button.TextColor3 = CREAM
		button.Text = "SNUFF  [L]"
		button.Visible = true
	elseif hazard then
		status.Text = "Heartwood Forest"
		detail.Text = "Dark weather ahead — keep your lantern ready"
		if stroke and stroke:IsA("UIStroke") then
			stroke.Color = SAGE_DARK
		end
		button.BackgroundColor3 = GOLD
		button.TextColor3 = CHARCOAL
		button.Text = "LIGHT  [L]"
		button.Visible = true
	else
		status.Text = "Heartwood Forest"
		detail.Text = "Clear daylight — lantern not needed yet"
		if stroke and stroke:IsA("UIStroke") then
			stroke.Color = SAGE_DARK
		end
		button.BackgroundColor3 = Color3.fromRGB(104, 96, 84)
		button.TextColor3 = CREAM
		button.Text = "OFF  [L]"
		button.Visible = true
	end
end

local function ensureOverlay(): Frame
	local existing = overlay
	if existing then
		return existing
	end
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SaltpineForestOverlay"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 110
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local frame = Instance.new("Frame")
	frame.Name = "LostScreen"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(72, 74, 72)
	frame.BackgroundTransparency = 0.04
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = screenGui

	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.47)
	card.Size = UDim2.fromOffset(440, 210)
	card.BackgroundTransparency = 1
	card.BorderSizePixel = 0
	card.Parent = frame

	local badge = Instance.new("Frame")
	badge.AnchorPoint = Vector2.new(0.5, 0)
	badge.Position = UDim2.new(0.5, 0, 0, 0)
	badge.Size = UDim2.fromOffset(64, 64)
	badge.BackgroundColor3 = Color3.fromRGB(46, 48, 46)
	badge.BorderSizePixel = 0
	badge.Parent = card
	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.5, 0)
	badgeCorner.Parent = badge
	local badgeLabel = Instance.new("TextLabel")
	badgeLabel.Size = UDim2.fromScale(1, 1)
	badgeLabel.BackgroundTransparency = 1
	badgeLabel.Text = "?"
	badgeLabel.Font = Enum.Font.GothamBold
	badgeLabel.TextSize = 34
	badgeLabel.TextColor3 = Color3.fromRGB(205, 198, 180)
	badgeLabel.Parent = badge

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0, 40)
	title.Position = UDim2.fromOffset(0, 82)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 26
	title.TextColor3 = Color3.fromRGB(235, 230, 215)
	title.Text = "Lost in Heartwood Forest"
	title.Parent = card

	local body = Instance.new("TextLabel")
	body.Name = "Body"
	body.Size = UDim2.new(1, -40, 0, 60)
	body.Position = UDim2.fromOffset(20, 126)
	body.BackgroundTransparency = 1
	body.Font = Enum.Font.Gotham
	body.TextSize = 14
	body.TextWrapped = true
	body.TextColor3 = Color3.fromRGB(214, 208, 192)
	body.Text = "The trees closed in without a light. A forest warden found you and led you back to the trailhead — rescued."
	body.Parent = card

	overlay = frame
	return frame
end

local function showRescue(payload: any)
	local frame = ensureOverlay()
	overlayToken += 1
	local token = overlayToken
	frame.Visible = true
	frame.BackgroundTransparency = 1
	if typeof(payload) == "table" then
		local title = frame:FindFirstChild("Title", true)
		local body = frame:FindFirstChild("Body", true)
		if title and title:IsA("TextLabel") and typeof(payload.Title) == "string" then
			title.Text = payload.Title
		end
		if body and body:IsA("TextLabel") and typeof(payload.Body) == "string" then
			body.Text = payload.Body
		end
	end
	TweenService:Create(frame, TweenInfo.new(0.25), { BackgroundTransparency = 0.04 }):Play()
	task.delay(2.8, function()
		if token ~= overlayToken or not frame.Parent then
			return
		end
		local tween = TweenService:Create(frame, TweenInfo.new(0.6), { BackgroundTransparency = 1 })
		tween:Play()
		tween.Completed:Once(function()
			if token == overlayToken then
				frame.Visible = false
			end
		end)
	end)
end

function ForestLightingController.start()
	if started then
		return
	end
	started = true
	buildHud()

	Net.on(Net.Events.ForestState, function(payload: ForestPayload)
		if typeof(payload) ~= "table" then
			return
		end
		local wasInside = inside
		inside = payload.Inside == true
		hazard = payload.Hazard == true
		lit = payload.Lit == true
		needsLight = payload.NeedsLight == true
		local incoming = if typeof(payload.GraceRemaining) == "number" then payload.GraceRemaining else 0
		if incoming > 0 then
			graceDeadline = os.clock() + incoming
			graceRemaining = incoming
		else
			graceRemaining = 0
		end
		refreshHud()
		refreshGlow()
		if wasInside ~= inside then
			-- no extra transition sound needed; HUD appears with the forest.
		end
	end)

	Net.on(Net.Events.ForestRescue, function(payload: any)
		showRescue(payload)
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.L then
			sendToggle()
		end
	end)

	player.CharacterAdded:Connect(function()
		task.delay(0.25, function()
			refreshGlow()
		end)
	end)

	task.spawn(function()
		while started do
			if graceDeadline > 0 then
				graceRemaining = math.max(0, graceDeadline - os.clock())
				if graceRemaining <= 0 then
					graceDeadline = 0
				end
				refreshHud()
			end
			task.wait(0.2)
		end
	end)
end

return ForestLightingController
