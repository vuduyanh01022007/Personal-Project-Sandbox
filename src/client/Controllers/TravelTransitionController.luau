--!strict
-- Cozy full-screen fade for teleports: fast travel, shelter visits, returns
-- home, and respawns. The server fires TravelTransition "Out" before it
-- pivots the character and "In" right after (the short gap is the server
-- delay that lets this fade cover the jump), and this controller fades a
-- warm pine screen to opaque and back. As a safety net it also watches for
-- a large unexplained character jump or a respawn and, when no server
-- transition fired moments ago, plays a quick fade-in reveal so no arrival
-- ever pops in hard.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local TravelTransitionController = {}

local ScreenGuiName = "SaltpineTravelTransition"
local PINE = Color3.fromRGB(24, 34, 30)
local CREAM = Color3.fromRGB(247, 241, 228)
local SAGE = Color3.fromRGB(121, 150, 112)

local OUT_DURATION = 0.22
local IN_HOLD = 0.12
local IN_DURATION = 0.32
local REVEAL_DURATION = 0.32
local JUMP_DISTANCE = 35
-- A server Out/In pair brackets a pivot by roughly the server's 0.20s delay,
-- so a jump or respawn that close to one is that transition's arrival, not a
-- missed event.
local SERVER_WINDOW = 0.6
local FALLBACK_DEBOUNCE = 0.8

local frame: Frame? = nil
local label: TextLabel? = nil
local dot: Frame? = nil
local ringStroke: UIStroke? = nil

local started = false
local fadeToken = 0
local activeTweens: { Tween } = {}
local lastServerTransitionAt = -1000
local lastFallbackRevealAt = -1000
local lastPosition: Vector3? = nil

local function cancelTweens()
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)
end

local function hide()
	local currentFrame = frame
	if currentFrame then
		currentFrame.Visible = false
		currentFrame.BackgroundTransparency = 1
	end
	local currentLabel = label
	if currentLabel then
		currentLabel.TextTransparency = 1
	end
	local currentDot = dot
	if currentDot then
		currentDot.BackgroundTransparency = 1
	end
	local currentStroke = ringStroke
	if currentStroke then
		currentStroke.Transparency = 1
	end
end

local function playTween(tween: Tween)
	table.insert(activeTweens, tween)
	tween:Play()
end

-- Fade the screen fully opaque. destinationName comes from the server (or a
-- local caller) and is only ever shown as text.
local function playOut(destinationName: string?)
	local currentFrame = frame
	local currentLabel = label
	local currentDot = dot
	local currentStroke = ringStroke
	if not currentFrame or not currentLabel then
		return
	end
	fadeToken += 1
	cancelTweens()
	lastServerTransitionAt = os.clock()

	local nameText = if typeof(destinationName) == "string" and destinationName ~= ""
		then string.sub(destinationName, 1, 40)
		else nil
	currentLabel.Text = if nameText then `Traveling to {nameText}...` else "Traveling..."
	currentLabel.TextTransparency = 1
	currentFrame.Visible = true

	local info = TweenInfo.new(OUT_DURATION, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	playTween(TweenService:Create(currentFrame, info, { BackgroundTransparency = 0 }))
	playTween(TweenService:Create(currentLabel, info, { TextTransparency = 0 }))
	if currentDot then
		playTween(TweenService:Create(currentDot, info, { BackgroundTransparency = 0 }))
	end
	if currentStroke then
		playTween(TweenService:Create(currentStroke, info, { Transparency = 0.25 }))
	end
end

-- Fade back to transparent after a tiny hold, then hide. The token guards the
-- delayed hold and the tween completion alike: a newer fade owns the screen
-- and an older completion must not hide it.
local function playIn()
	local currentFrame = frame
	if not currentFrame then
		return
	end
	fadeToken += 1
	local token = fadeToken
	cancelTweens()
	lastServerTransitionAt = os.clock()
	if not currentFrame.Visible then
		hide()
		return
	end

	task.delay(IN_HOLD, function()
		if token ~= fadeToken then
			return
		end
		local heldFrame = frame
		if not heldFrame then
			return
		end
		local info = TweenInfo.new(IN_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local backgroundTween = TweenService:Create(heldFrame, info, { BackgroundTransparency = 1 })
		playTween(backgroundTween)
		local currentLabel = label
		if currentLabel then
			playTween(TweenService:Create(currentLabel, info, { TextTransparency = 1 }))
		end
		local currentDot = dot
		if currentDot then
			playTween(TweenService:Create(currentDot, info, { BackgroundTransparency = 1 }))
		end
		local currentStroke = ringStroke
		if currentStroke then
			playTween(TweenService:Create(currentStroke, info, { Transparency = 1 }))
		end
		backgroundTween.Completed:Connect(function()
			if token == fadeToken then
				hide()
			end
		end)
	end)
end

-- Missed-event safety net: snap the screen near-opaque and fade it out over
-- the new arrival, with no label. Debounced by the callers and by token.
local function playReveal()
	local currentFrame = frame
	if not currentFrame then
		return
	end
	fadeToken += 1
	local token = fadeToken
	cancelTweens()
	lastFallbackRevealAt = os.clock()

	currentFrame.Visible = true
	currentFrame.BackgroundTransparency = 0.08
	local currentLabel = label
	if currentLabel then
		currentLabel.Text = ""
		currentLabel.TextTransparency = 1
	end
	local currentDot = dot
	if currentDot then
		currentDot.BackgroundTransparency = 1
	end
	local currentStroke = ringStroke
	if currentStroke then
		currentStroke.Transparency = 1
	end

	local info = TweenInfo.new(REVEAL_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local backgroundTween = TweenService:Create(currentFrame, info, { BackgroundTransparency = 1 })
	playTween(backgroundTween)
	backgroundTween.Completed:Connect(function()
		if token == fadeToken then
			hide()
		end
	end)
end

local function shouldPlayFallbackReveal(): boolean
	local now = os.clock()
	return now - lastServerTransitionAt > SERVER_WINDOW and now - lastFallbackRevealAt >= FALLBACK_DEBOUNCE
end

function TravelTransitionController.playOut(destinationName: string?)
	playOut(destinationName)
end

function TravelTransitionController.playIn()
	playIn()
end

function TravelTransitionController.start()
	if started then
		return
	end
	started = true

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(ScreenGuiName)
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = ScreenGuiName
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 120
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local fade = Instance.new("Frame")
	fade.Name = "Fade"
	fade.Size = UDim2.fromScale(1, 1)
	fade.BackgroundColor3 = PINE
	fade.BackgroundTransparency = 1
	fade.BorderSizePixel = 0
	fade.Active = false
	fade.Visible = false
	frame = fade

	-- Small sage ring with a dot at its centre: a quiet anchor mark above
	-- the destination line.
	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromOffset(30, 30)
	ring.BackgroundTransparency = 1
	ring.BorderSizePixel = 0
	ring.Active = false
	local ringCorner = Instance.new("UICorner")
	ringCorner.CornerRadius = UDim.new(1, 0)
	ringCorner.Parent = ring
	local stroke = Instance.new("UIStroke")
	stroke.Color = SAGE
	stroke.Thickness = 2
	stroke.Transparency = 1
	stroke.Parent = ring
	ringStroke = stroke
	ring.Parent = fade

	local anchorDot = Instance.new("Frame")
	anchorDot.Name = "AnchorDot"
	anchorDot.AnchorPoint = Vector2.new(0.5, 0.5)
	anchorDot.Position = UDim2.fromScale(0.5, 0.5)
	anchorDot.Size = UDim2.fromOffset(10, 10)
	anchorDot.BackgroundColor3 = SAGE
	anchorDot.BackgroundTransparency = 1
	anchorDot.BorderSizePixel = 0
	anchorDot.Active = false
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = anchorDot
	dot = anchorDot
	anchorDot.Parent = fade

	local text = Instance.new("TextLabel")
	text.Name = "Label"
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = UDim2.new(0.5, 0, 0.5, 38)
	text.Size = UDim2.new(0.8, 0, 0, 36)
	text.BackgroundTransparency = 1
	text.BorderSizePixel = 0
	text.Text = "Traveling..."
	text.TextColor3 = CREAM
	text.TextTransparency = 1
	text.Font = Enum.Font.GothamMedium
	text.TextSize = 22
	text.Active = false
	label = text
	text.Parent = fade

	fade.Parent = gui
	gui.Parent = playerGui

	Net.on(Net.Events.TravelTransition, function(phase: any, destinationName: any)
		if phase == "Out" then
			playOut(if typeof(destinationName) == "string" then destinationName else nil)
		elseif phase == "In" then
			playIn()
		end
	end)

	-- Respawn (and the spawn already present when this starts): fade in over
	-- the new character unless a server transition is already covering it.
	player.CharacterAdded:Connect(function()
		if shouldPlayFallbackReveal() then
			playReveal()
		end
	end)

	-- Unexplained jump detector, mirroring TravelCameraController: ordinary
	-- walking moves a fraction of a stud per frame, so a >35-stud single
	-- frame move is a teleport whose transition event never arrived.
	RunService.RenderStepped:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			lastPosition = nil
			return
		end
		local position = root.Position
		if lastPosition ~= nil and (position - lastPosition).Magnitude > JUMP_DISTANCE then
			if shouldPlayFallbackReveal() then
				playReveal()
			end
		end
		lastPosition = position
	end)

	if player.Character then
		playReveal()
	end
end

return TravelTransitionController
