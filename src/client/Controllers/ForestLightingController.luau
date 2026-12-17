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
local SAND = Color3.fromRGB(232, 220, 199)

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
local lit = false
local needsLight = false
local graceRemaining = 0
local graceDeadline = 0

local hudFrame: TextButton? = nil
local statusLabel: TextLabel? = nil
local detailLabel: TextLabel? = nil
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
	-- Safe-area layout: y=132 sits 8px below the Ferryman pill (safe y 90..124).
	screenGui.IgnoreGuiInset = false
	-- HUD card sits below the main modal layer (DisplayOrder 20) so open
	-- Phone/Shop/Ferryman modals cover it instead of overlapping.
	screenGui.DisplayOrder = 19
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	-- Styled like the top-left clock/weather timer card, tucked directly under
	-- the Ferryman countdown pill (FerryPill lives at y=90..124).
	local card = Instance.new("TextButton")
	card.Name = "ForestLanternCard"
	card.Position = UDim2.fromOffset(22, 132)
	card.Size = UDim2.fromOffset(248, 58)
	card.BackgroundColor3 = CREAM
	card.BackgroundTransparency = 0.02
	card.BorderSizePixel = 0
	card.AutoButtonColor = false
	card.Text = ""
	card.Visible = false
	card.Parent = screenGui
	local cardCorner = Instance.new("UICorner")
	cardCorner.CornerRadius = UDim.new(0, 18)
	cardCorner.Parent = card
	local cardStroke = Instance.new("UIStroke")
	cardStroke.Name = "Outline"
	cardStroke.Color = SAND
	cardStroke.Thickness = 1
	cardStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	cardStroke.Parent = card

	-- Timer-style gold roundel with a lantern L, mirroring the clock's "S".
	local dot = Instance.new("Frame")
	dot.Name = "Roundel"
	dot.Size = UDim2.fromOffset(26, 26)
	dot.Position = UDim2.fromOffset(10, 16)
	dot.BackgroundColor3 = GOLD
	dot.BorderSizePixel = 0
	dot.Parent = card
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(0.5, 0)
	dotCorner.Parent = dot
	local dotLabel = Instance.new("TextLabel")
	dotLabel.Size = UDim2.fromScale(1, 1)
	dotLabel.BackgroundTransparency = 1
	dotLabel.Text = "L"
	dotLabel.TextColor3 = CREAM
	dotLabel.Font = Enum.Font.GothamBold
	dotLabel.TextSize = 13
	dotLabel.Parent = dot

	local status = Instance.new("TextLabel")
	status.Name = "Status"
	status.Size = UDim2.new(1, -130, 0, 22)
	status.Position = UDim2.fromOffset(44, 6)
	status.BackgroundTransparency = 1
	status.Font = Enum.Font.GothamBold
	status.TextSize = 16
	status.TextColor3 = CHARCOAL
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.Text = "Storm Lantern"
	status.Parent = card

	local detail = Instance.new("TextLabel")
	detail.Name = "Detail"
	detail.Size = UDim2.new(1, -124, 0, 18)
	detail.Position = UDim2.fromOffset(44, 29)
	detail.BackgroundTransparency = 1
	detail.Font = Enum.Font.GothamMedium
	detail.TextSize = 11
	detail.TextColor3 = Color3.fromRGB(132, 124, 110)
	detail.TextXAlignment = Enum.TextXAlignment.Left
	detail.TextTruncate = Enum.TextTruncate.AtEnd
	detail.Text = "Clear daylight ? not needed yet"
	detail.Parent = card

	local pill = Instance.new("TextLabel")
	pill.Name = "StatePill"
	pill.Size = UDim2.fromOffset(68, 26)
	pill.Position = UDim2.new(1, -10, 0.5, 0)
	pill.AnchorPoint = Vector2.new(1, 0.5)
	pill.BackgroundColor3 = Color3.fromRGB(104, 96, 84)
	pill.BorderSizePixel = 0
	pill.Font = Enum.Font.GothamBold
	pill.TextSize = 11
	pill.TextColor3 = CREAM
	pill.Text = "OFF [L]"
	pill.Parent = card
	local pillCorner = Instance.new("UICorner")
	pillCorner.CornerRadius = UDim.new(0, 13)
	pillCorner.Parent = pill

	card.Activated:Connect(sendToggle)

	hudFrame = card
	statusLabel = status
	detailLabel = detail
end

local function refreshHud()
	local frame = hudFrame
	if not frame then
		return
	end
	-- Keep the card clear of the right HUD column on narrow viewports.
	local camera = workspace.CurrentCamera
	local viewportWidth = if camera then camera.ViewportSize.X else 1280
	local cardWidth = math.clamp(viewportWidth - 22 - 210, 190, 270)
	frame.Size = UDim2.fromOffset(cardWidth, 58)
	frame.Visible = inside
	if not inside then
		return
	end
	local status = statusLabel
	local detail = detailLabel
	if not status or not detail then
		return
	end
	local pill = frame:FindFirstChild("StatePill")
	local stroke = frame:FindFirstChild("Outline")
	local pillLabel = if pill and pill:IsA("TextLabel") then pill else nil
	local outline = if stroke and stroke:IsA("UIStroke") then stroke else nil
	if needsLight then
		status.Text = "Storm Lantern"
		if math.ceil(graceRemaining) > 0 then
			detail.Text = `Dark out ? {math.ceil(graceRemaining)}s to light`
		else
			detail.Text = "Too dark ? light up now"
		end
		if outline then
			outline.Color = CORAL
			outline.Thickness = 2
		end
		if pillLabel then
			pillLabel.Text = "LIGHT [L]"
			pillLabel.BackgroundColor3 = GOLD
			pillLabel.TextColor3 = CHARCOAL
		end
	elseif lit then
		status.Text = "Storm Lantern"
		detail.Text = "Lit ? safe in the dark forest"
		if outline then
			outline.Color = GOLD
			outline.Thickness = 2
		end
		if pillLabel then
			pillLabel.Text = "ON [L]"
			pillLabel.BackgroundColor3 = SAGE_DARK
			pillLabel.TextColor3 = CREAM
		end
	else
		status.Text = "Storm Lantern"
		detail.Text = "Clear daylight ? not needed yet"
		if outline then
			outline.Color = SAND
			outline.Thickness = 1
		end
		if pillLabel then
			pillLabel.Text = "OFF [L]"
			pillLabel.BackgroundColor3 = Color3.fromRGB(104, 96, 84)
			pillLabel.TextColor3 = CREAM
		end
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
