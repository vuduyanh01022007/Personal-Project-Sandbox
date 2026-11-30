--!nolint
-- Phase 1 minimal HUD: power bar, Shift Lock reticle, floating feedback, debug.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Phase1HUD = {}
Phase1HUD.__index = Phase1HUD

local ACCENT = Color3.fromRGB(120, 240, 220)
local PANEL = Color3.fromRGB(15, 17, 27)

local function create(className, props)
	local inst = Instance.new(className)
	for k, v in pairs(props or {}) do
		inst[k] = v
	end
	return inst
end

function Phase1HUD.new()
	local self = setmetatable({}, Phase1HUD)
	local player = Players.LocalPlayer

	local gui = Instance.new("ScreenGui")
	gui.Name = "Phase1HUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.Parent = player:WaitForChild("PlayerGui")
	self.gui = gui

	-- Power bar.
	local barBg = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -90),
		Size = UDim2.fromOffset(260, 18),
		BackgroundColor3 = Color3.fromRGB(25, 28, 40),
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = barBg
	self.barBg = barBg

	local fill = create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = ACCENT,
		BorderSizePixel = 0,
		Parent = barBg,
	})
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(0, 6)
	c2.Parent = fill
	self.barFill = fill

	create("TextLabel", {
		Position = UDim2.fromOffset(0, -20),
		Size = UDim2.fromOffset(260, 18),
		BackgroundTransparency = 1,
		Text = "POWER  (0% = SOFT POP)",
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Color3.fromRGB(200, 210, 230),
		Parent = barBg,
	})

	-- Shift Lock reticle.
	local reticle = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(24, 24),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(2, 12),
		BackgroundColor3 = ACCENT,
		BorderSizePixel = 0,
		Parent = reticle,
	})
	create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(12, 2),
		BackgroundColor3 = ACCENT,
		BorderSizePixel = 0,
		Parent = reticle,
	})
	self.reticle = reticle

	-- Floating feedback container.
	self.feedbackContainer = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.42, 0),
		Size = UDim2.fromOffset(400, 200),
		BackgroundTransparency = 1,
		Parent = gui,
	})

	-- Debug overlay.
	self.debugLabel = create("TextLabel", {
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(300, 130),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Text = "",
		Font = Enum.Font.Code,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = Color3.fromRGB(180, 240, 220),
		Visible = false,
		Parent = gui,
	})
	self.debugVisible = false

	return self
end

function Phase1HUD:setPower(value, visible)
	self.barBg.Visible = visible
	if visible then
		self.barFill.Size = UDim2.fromScale(math.clamp(value, 0, 1), 1)
		self.barFill.BackgroundColor3 = Color3.fromRGB(120, 240, 160)
	end
end

function Phase1HUD:setShiftLock(on)
	self.reticle.Visible = on
end

function Phase1HUD:feedback(text)
	local label = create("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, (math.random() - 0.5) * 80, 0.5, 0),
		Size = UDim2.fromOffset(300, 40),
		BackgroundTransparency = 1,
		Text = text,
		Font = Enum.Font.GothamBlack,
		TextSize = 26,
		TextColor3 = ACCENT,
		TextStrokeTransparency = 0.2,
		Parent = self.feedbackContainer,
	})

	TweenService:Create(label, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = label.Position - UDim2.fromOffset(0, 70),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()

	task.delay(1, function()
		if label and label.Parent then
			label:Destroy()
		end
	end)
end

function Phase1HUD:toggleDebug()
	self.debugVisible = not self.debugVisible
	self.debugLabel.Visible = self.debugVisible
	return self.debugVisible
end

function Phase1HUD:setDebugText(text)
	if self.debugVisible then
		self.debugLabel.Text = text
	end
end

return Phase1HUD
