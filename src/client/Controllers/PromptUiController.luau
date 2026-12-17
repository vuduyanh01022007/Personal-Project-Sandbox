--!strict
-- Replaces Roblox's stock ProximityPrompt UI with Saltpine's custom circular
-- icon buttons. Every server prompt uses Enum.ProximityPromptStyle.Custom; this
-- controller discovers nearby prompts, paints an icon + key badge per prompt,
-- triggers Prompt:InputHoldBegin() on tap/E/X, and shows a brief lock badge +
-- notice when a forest tree needs a stronger axe tier.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UIController = require(script.Parent.UIController)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CREAM = Color3.fromRGB(247, 241, 228)
local CHARCOAL = Color3.fromRGB(58, 56, 50)
local SAGE_DARK = Color3.fromRGB(82, 107, 76)
local SAND = Color3.fromRGB(232, 220, 199)
local GOLD = Color3.fromRGB(232, 190, 96)
local CORAL = Color3.fromRGB(205, 92, 78)

type PromptEntry = {
	Prompt: ProximityPrompt,
	Root: Frame,
	Button: TextButton,
	Icon: Frame,
	Label: TextLabel,
	LockBadge: Frame,
	LockText: TextLabel,
	ScreenX: number,
	ScreenY: number,
	Tracking: boolean,
}

local registered: { [ProximityPrompt]: boolean } = {}
local activeEntries: { PromptEntry } = {}
local activeSignature = ""
local lockNoticeToken = 0
local lockNoticeNeededTier = 0
local lockNoticeHiding = false
local lockNoticeFrame: CanvasGroup? = nil
local lockNoticeStroke: UIStroke? = nil
local lockNoticeTitle: TextLabel? = nil
local lockNoticeSub: TextLabel? = nil
local lockNoticeShownFor: { [ProximityPrompt]: number } = {}
local LOCK_NOTICE_FADE_IN = 0.18
local LOCK_NOTICE_FADE_OUT = 0.16
local panel: Frame? = nil
local started = false

local PromptUiController = {}

local function registerPrompt(instance: Instance)
	if instance:IsA("ProximityPrompt") then
		registered[instance] = true
	end
end

local function characterRoot(): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function promptPosition(prompt: ProximityPrompt): Vector3?
	local parent = prompt.Parent
	if not parent then
		return nil
	end
	if parent:IsA("BasePart") then
		return parent.Position
	elseif parent:IsA("Attachment") then
		return parent.WorldPosition
	end
	local base = parent:FindFirstAncestorWhichIsA("BasePart")
	return if base then base.Position else nil
end

local function treeModelForPrompt(prompt: ProximityPrompt): Model?
	local node: Instance? = prompt.Parent
	while node do
		if node:IsA("Model") then
			if node:GetAttribute("Choppable") == true then
				return node
			end
		end
		node = node.Parent
	end
	return nil
end

local function currentAxeTier(): number
	local ok, tiers = pcall(function()
		return UIController.getToolsTiers()
	end)
	if ok and typeof(tiers) == "table" then
		local tier = (tiers :: { [string]: number }).Axe
		if typeof(tier) == "number" then
			return math.max(1, tier)
		end
	end
	return 1
end

local function lockedTier(prompt: ProximityPrompt): number
	if prompt.Name ~= "ChopTree" then
		return 0
	end
	local model = treeModelForPrompt(prompt)
	if not model then
		return 0
	end
	local required = model:GetAttribute("RequiredAxeTier")
	if typeof(required) == "number" and required > currentAxeTier() then
		return required
	end
	return 0
end

local function actionLabel(prompt: ProximityPrompt, neededTier: number): string
	if neededTier > 0 then
		return `Needs Axe T{neededTier}`
	end
	if prompt.ActionText ~= "" then
		return prompt.ActionText
	end
	return prompt.ObjectText
end

local function paintIcon(icon: Frame, prompt: ProximityPrompt)
	local kind = "spark"
	local name = prompt.Name
	if name == "ChopTree" then
		kind = "axe"
	elseif name == "RideBike" then
		kind = "bike"
	elseif name == "UpgradeTools" then
		kind = "upgrade"
	elseif name == "TendPlot" then
		kind = "sprout"
	elseif name == "ForagePrompt" then
		kind = "leaf"
	elseif name == "GatherSupplies" then
		kind = "basket"
	elseif name == "TradeWithFerryman" or name == "OpenShop" or name == "OpenSellingStand" then
		kind = "coin"
	elseif name == "ClaimLand" then
		kind = "sign"
	elseif name == "GuestbookPrompt" then
		kind = "book"
	elseif name == "FurniturePrompt" then
		kind = "lamp"
	elseif name == "CarpentryPrompt" then
		kind = "hammer"
	elseif name == "OpenBoatDock" then
		kind = "sign"
	elseif name == "OpenFloatingCrate" then
		kind = "basket"
	elseif name == "ReadMessageBottle" then
		kind = "book"
	end

	local function bar(px: number, py: number, w: number, h: number, rot: number?, shade: number?): Frame
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(w, h)
		f.Position = UDim2.fromScale(px, py)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		-- The medallion face is cream, so glyphs use dark sage/charcoal ink.
		f.BackgroundColor3 = if shade then SAGE_DARK:Lerp(CHARCOAL, shade) else SAGE_DARK
		f.BorderSizePixel = 0
		f.Rotation = rot or 0
		f.Parent = icon
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = f
		return f
	end

	local function ring(px: number, py: number, diameter: number, thickness: number)
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(diameter, diameter)
		f.Position = UDim2.fromScale(px, py)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.Parent = icon
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = f
		local stroke = Instance.new("UIStroke")
		stroke.Color = SAGE_DARK
		stroke.Thickness = thickness
		stroke.Parent = f
	end

	if kind == "axe" then
		bar(0.36, 0.56, 0.12, 0.76, 24, 0.18)
		bar(0.64, 0.27, 0.34, 0.3, -18, 0)
		bar(0.8, 0.24, 0.12, 0.38, -18, 0.28)
	elseif kind == "bike" then
		ring(0.27, 0.68, 0.34, 3)
		ring(0.73, 0.68, 0.34, 3)
		bar(0.5, 0.58, 0.5, 0.1, -18, 0.1)
		bar(0.5, 0.68, 0.48, 0.09, 16, 0.1)
		bar(0.57, 0.4, 0.38, 0.09, 0, 0)
		bar(0.4, 0.36, 0.24, 0.1, 0, 0.2)
	elseif kind == "upgrade" then
		bar(0.5, 0.56, 0.12, 0.62, 0, 0.1)
		bar(0.5, 0.25, 0.12, 0.3, 0, 0)
		bar(0.36, 0.4, 0.32, 0.12, 55, 0)
		bar(0.64, 0.4, 0.32, 0.12, -55, 0)
		bar(0.5, 0.86, 0.56, 0.12, 0, 0.25)
	elseif kind == "sprout" then
		bar(0.5, 0.6, 0.1, 0.58, 0, 0.1)
		bar(0.34, 0.4, 0.32, 0.2, -35, 0)
		bar(0.66, 0.34, 0.32, 0.2, 35, 0.12)
		bar(0.5, 0.88, 0.5, 0.1, 0, 0.25)
	elseif kind == "leaf" then
		local leaf = Instance.new("Frame")
		leaf.Size = UDim2.fromScale(0.56, 0.78)
		leaf.Position = UDim2.fromScale(0.5, 0.5)
		leaf.AnchorPoint = Vector2.new(0.5, 0.5)
		leaf.Rotation = 38
		leaf.BackgroundColor3 = SAGE_DARK
		leaf.BorderSizePixel = 0
		leaf.Parent = icon
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = leaf
		bar(0.5, 0.52, 0.08, 0.72, 38, 0.3)
	elseif kind == "basket" then
		bar(0.5, 0.64, 0.64, 0.46, 0, 0.05)
		ring(0.5, 0.42, 0.5, 3)
		bar(0.5, 0.68, 0.56, 0.07, 0, 0.3)
	elseif kind == "coin" then
		ring(0.5, 0.5, 0.72, 3)
		bar(0.5, 0.5, 0.2, 0.2, 45, 0.1)
	elseif kind == "sign" then
		bar(0.5, 0.68, 0.12, 0.56, 0, 0.15)
		bar(0.5, 0.34, 0.7, 0.32, 0, 0)
		bar(0.5, 0.34, 0.42, 0.08, 0, 0.3)
	elseif kind == "book" then
		bar(0.5, 0.5, 0.6, 0.68, 0, 0)
		bar(0.34, 0.5, 0.1, 0.68, 0, 0.3)
		bar(0.56, 0.4, 0.32, 0.08, 0, 0.3)
	elseif kind == "lamp" then
		bar(0.5, 0.52, 0.36, 0.46, 45, 0)
		bar(0.5, 0.82, 0.5, 0.14, 0, 0.25)
		bar(0.5, 0.3, 0.22, 0.22, 45, 0.15)
	elseif kind == "hammer" then
		bar(0.46, 0.56, 0.12, 0.68, 28, 0.18)
		bar(0.64, 0.3, 0.42, 0.24, -22, 0)
	else
		bar(0.5, 0.5, 0.14, 0.7, 0, 0)
		bar(0.5, 0.5, 0.7, 0.14, 0, 0)
	end
end

local function makeEntry(prompt: ProximityPrompt): PromptEntry
	local root = Instance.new("Frame")
	root.Name = "PromptItem"
	root.Size = UDim2.fromOffset(160, 132)
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Visible = false
	root.Parent = panel

	-- Soft halo behind the medallion so the icon reads clearly against bright
	-- sky, cream HUD cards, and dark tree trunks alike.
	local halo = Instance.new("Frame")
	halo.Name = "Halo"
	halo.Size = UDim2.fromOffset(88, 88)
	halo.Position = UDim2.new(0.5, 0, 0, 42)
	halo.AnchorPoint = Vector2.new(0.5, 0.5)
	halo.BackgroundColor3 = GOLD
	halo.BackgroundTransparency = 0.72
	halo.BorderSizePixel = 0
	halo.Parent = root
	local haloCorner = Instance.new("UICorner")
	haloCorner.CornerRadius = UDim.new(0.5, 0)
	haloCorner.Parent = halo
	local shadow = Instance.new("Frame")
	shadow.Name = "Shadow"
	shadow.Size = UDim2.fromOffset(68, 68)
	shadow.Position = UDim2.new(0.5, 2, 0, 46)
	shadow.AnchorPoint = Vector2.new(0.5, 0.5)
	shadow.BackgroundColor3 = CHARCOAL
	shadow.BackgroundTransparency = 0.45
	shadow.BorderSizePixel = 0
	shadow.Parent = root
	local shadowCorner = Instance.new("UICorner")
	shadowCorner.CornerRadius = UDim.new(0.5, 0)
	shadowCorner.Parent = shadow

	local button = Instance.new("TextButton")
	button.Name = "PromptButton"
	button.Size = UDim2.fromOffset(66, 66)
	button.Position = UDim2.new(0.5, 0, 0, 42)
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.BackgroundColor3 = CREAM
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Text = ""
	button.Parent = root
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Ring"
	stroke.Color = SAGE_DARK
	stroke.Thickness = 4
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button
	local innerRing = Instance.new("UIStroke")
	innerRing.Name = "InnerRing"
	innerRing.Color = CREAM
	innerRing.Thickness = 1.5
	innerRing.Transparency = 0.45
	innerRing.Parent = button

	local icon = Instance.new("Frame")
	icon.Name = "Icon"
	icon.Size = UDim2.fromOffset(38, 38)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.Parent = button
	paintIcon(icon, prompt)

	local key = Instance.new("TextLabel")
	key.Name = "KeyBadge"
	key.Size = UDim2.fromOffset(26, 26)
	key.Position = UDim2.new(1, 4, 1, 4)
	key.AnchorPoint = Vector2.new(1, 1)
	key.BackgroundColor3 = SAGE_DARK
	key.BorderSizePixel = 0
	key.Text = if prompt.KeyboardKeyCode == Enum.KeyCode.E then "E" else string.upper(prompt.KeyboardKeyCode.Name)
	key.TextColor3 = CREAM
	key.Font = Enum.Font.GothamBold
	key.TextSize = 14
	key.Parent = button
	local keyCorner = Instance.new("UICorner")
	keyCorner.CornerRadius = UDim.new(0.5, 0)
	keyCorner.Parent = key
	local keyStroke = Instance.new("UIStroke")
	keyStroke.Color = CREAM
	keyStroke.Thickness = 2
	keyStroke.Parent = key

	local label = Instance.new("TextLabel")
	label.Name = "ActionLabel"
	label.Size = UDim2.new(0, 148, 0, 26)
	label.Position = UDim2.new(0.5, 0, 0, 80)
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.BackgroundColor3 = CHARCOAL
	label.BackgroundTransparency = 0.08
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.TextColor3 = CREAM
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = actionLabel(prompt, 0)
	label.Parent = root
	local labelCorner = Instance.new("UICorner")
	labelCorner.CornerRadius = UDim.new(0, 10)
	labelCorner.Parent = label
	local labelPad = Instance.new("UIPadding")
	labelPad.PaddingLeft = UDim.new(0, 8)
	labelPad.PaddingRight = UDim.new(0, 8)
	labelPad.Parent = label

	local lockBadge = Instance.new("Frame")
	lockBadge.Name = "LockBadge"
	lockBadge.Size = UDim2.fromOffset(22, 22)
	lockBadge.Position = UDim2.new(1, -2, 0, 2)
	lockBadge.AnchorPoint = Vector2.new(0.5, 0.5)
	lockBadge.BackgroundColor3 = CORAL
	lockBadge.BorderSizePixel = 0
	lockBadge.Visible = false
	lockBadge.Parent = button
	local lockCorner = Instance.new("UICorner")
	lockCorner.CornerRadius = UDim.new(0.5, 0)
	lockCorner.Parent = lockBadge
	local lockGlyph = Instance.new("TextLabel")
	lockGlyph.Size = UDim2.fromScale(1, 1)
	lockGlyph.BackgroundTransparency = 1
	lockGlyph.Font = Enum.Font.GothamBold
	lockGlyph.Text = "!"
	lockGlyph.TextColor3 = CREAM
	lockGlyph.TextSize = 12
	lockGlyph.Parent = lockBadge

	local entry: PromptEntry = {
		Prompt = prompt,
		Root = root,
		Button = button,
		Icon = icon,
		Label = label,
		LockBadge = lockBadge,
		LockText = key,
		ScreenX = 0,
		ScreenY = 0,
		Tracking = false,
	}

	button.Activated:Connect(function()
		if not prompt.Parent or not prompt.Enabled then
			return
		end
		if UIController.isModalOpen() or player:GetAttribute("OceanPanelOpen") == true then
			return
		end
		pcall(function()
			prompt:InputHoldBegin()
		end)
		local hold = math.max(0, prompt.HoldDuration)
		task.delay(if hold > 0 then hold else 0.08, function()
			if prompt.Parent then
				pcall(function()
					prompt:InputHoldEnd()
				end)
			end
		end)
	end)
	return entry
end

local function clearEntries()
	for _, entry in activeEntries do
		entry.Root:Destroy()
	end
	table.clear(activeEntries)
	activeSignature = ""
end

local function ensureLockNotice(): (CanvasGroup, TextLabel, TextLabel)
	local existing = lockNoticeFrame
	if existing then
		return existing, lockNoticeTitle :: TextLabel, lockNoticeSub :: TextLabel
	end
	local parent: Instance = if panel then panel else playerGui
	-- CanvasGroup fades the panel, icon badge, and labels together so hiding
	-- the notice never leaves a stray padlock floating over the scene.
	local frame = Instance.new("CanvasGroup")
	frame.Name = "LockedTreeNotice"
	frame.Size = UDim2.fromOffset(416, 68)
	frame.Position = UDim2.new(0.5, 0, 0, 88)
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.BackgroundColor3 = Color3.fromRGB(46, 42, 36)
	frame.BackgroundTransparency = 0.06
	frame.BorderSizePixel = 0
	frame.GroupTransparency = 1
	frame.Visible = false
	frame.ZIndex = 30
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = CORAL
	stroke.Thickness = 2
	stroke.Parent = frame
	lockNoticeStroke = stroke

	local badge = Instance.new("Frame")
	badge.Size = UDim2.fromOffset(44, 44)
	badge.Position = UDim2.new(0, 14, 0.5, 0)
	badge.AnchorPoint = Vector2.new(0, 0.5)
	badge.BackgroundColor3 = CORAL
	badge.BorderSizePixel = 0
	badge.Parent = frame
	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.5, 0)
	badgeCorner.Parent = badge
	-- Padlock: shackle ring + solid body.
	local shackle = Instance.new("Frame")
	shackle.Size = UDim2.fromOffset(18, 20)
	shackle.Position = UDim2.fromOffset(22, 8)
	shackle.BackgroundTransparency = 1
	shackle.Parent = badge
	local shackleCorner = Instance.new("UICorner")
	shackleCorner.CornerRadius = UDim.new(0.5, 0)
	shackleCorner.Parent = shackle
	local shackleStroke = Instance.new("UIStroke")
	shackleStroke.Color = CREAM
	shackleStroke.Thickness = 3
	shackleStroke.Parent = shackle
	local body = Instance.new("Frame")
	body.Size = UDim2.fromOffset(26, 20)
	body.Position = UDim2.fromOffset(9, 19)
	body.BackgroundColor3 = CREAM
	body.BorderSizePixel = 0
	body.Parent = badge
	local bodyCorner = Instance.new("UICorner")
	bodyCorner.CornerRadius = UDim.new(0, 5)
	bodyCorner.Parent = body

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -78, 0, 24)
	title.Position = UDim2.fromOffset(68, 9)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 14
	title.TextColor3 = CREAM
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "Too big for your axe"
	title.Parent = frame
	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.new(1, -78, 0, 22)
	sub.Position = UDim2.fromOffset(68, 34)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.Gotham
	sub.TextSize = 11
	sub.TextColor3 = SAND
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	sub.Text = "Reforge a stronger axe at the Workshop Bench."
	sub.Parent = frame

	lockNoticeFrame = frame
	lockNoticeTitle = title
	lockNoticeSub = sub
	return frame, title, sub
end

-- CanvasGroup transparency does not reliably fade a UIStroke attached to the
-- group itself, which left a bare red outline on screen after the panel
-- contents had faded. Drive the stroke alongside the group.
local function setLockNoticeFade(value: number)
	local transparency = math.clamp(value, 0, 1)
	local frame = lockNoticeFrame
	if frame then
		frame.GroupTransparency = transparency
	end
	local stroke = lockNoticeStroke
	if stroke then
		stroke.Transparency = transparency
	end
end

local function fadeLockNoticeTo(target: number, duration: number, token: number, hideWhenDone: boolean)
	local frame = lockNoticeFrame
	if not frame then
		return
	end
	local startValue = frame.GroupTransparency
	local startedAt = os.clock()
	task.spawn(function()
		while token == lockNoticeToken do
			local activeFrame = lockNoticeFrame
			if not activeFrame then
				return
			end
			local alpha = if duration <= 0 then 1 else math.clamp((os.clock() - startedAt) / duration, 0, 1)
			setLockNoticeFade(startValue + (target - startValue) * alpha)
			if alpha >= 1 then
				break
			end
			task.wait()
		end
		if token ~= lockNoticeToken then
			return
		end
		local activeFrame = lockNoticeFrame
		if not activeFrame then
			return
		end
		setLockNoticeFade(target)
		if hideWhenDone then
			activeFrame.Visible = false
			lockNoticeHiding = false
		end
	end)
end

local function showLockNotice(neededTier: number)
	lockNoticeToken += 1
	lockNoticeHiding = false
	local frame, title, sub = ensureLockNotice()
	lockNoticeNeededTier = neededTier
	title.Text = `Upgrade your axe — this tree needs Axe Tier {neededTier}`
	sub.Text = "Open MENU > Workshop and reforge a stronger axe at the bench."
	if not frame.Visible then
		frame.Visible = true
		setLockNoticeFade(1)
	end
	local token = lockNoticeToken
	fadeLockNoticeTo(0, LOCK_NOTICE_FADE_IN, token, false)
end

local function hideLockNotice(immediate: boolean?)
	local frame = lockNoticeFrame
	if not frame or not frame.Visible then
		lockNoticeHiding = false
		return
	end
	if immediate then
		lockNoticeToken += 1
		setLockNoticeFade(1)
		frame.Visible = false
		lockNoticeHiding = false
		return
	end
	if lockNoticeHiding then
		return
	end
	lockNoticeHiding = true
	lockNoticeToken += 1
	local token = lockNoticeToken
	fadeLockNoticeTo(1, LOCK_NOTICE_FADE_OUT, token, true)
end

local function promptsSuppressed(): boolean
	return UIController.isModalOpen() or player:GetAttribute("OceanPanelOpen") == true
end

-- Immediate hide used by modal-change notifications and every frame, so an
-- open modal can never have a medallion or lock notice floating on top of it.
local function hidePromptLayer()
	if #activeEntries > 0 then
		clearEntries()
	end
	if panel then
		panel.Visible = false
	end
	table.clear(lockNoticeShownFor)
	hideLockNotice(true)
end

local function refreshPromptUi()
	local root = characterRoot()
	local camera = Workspace.CurrentCamera
	if not root or not panel or not camera or promptsSuppressed() then
		hidePromptLayer()
		return
	end

	local viewport = camera.ViewportSize
	local nearby: { { Prompt: ProximityPrompt, Distance: number, Screen: Vector2 } } = {}
	for prompt in registered do
		if not prompt.Parent or not prompt.Enabled then
			continue
		end
		local position = promptPosition(prompt)
		if not position then
			continue
		end
		local distance = (root.Position - position).Magnitude
		-- Match the default ProximityPrompt radius: only appear while standing
		-- close enough to actually interact.
		if distance > prompt.MaxActivationDistance then
			continue
		end
		local screenPos = camera:WorldToViewportPoint(position)
		if screenPos.Z <= 0 then
			continue
		end
		-- Keep a small margin so prompts half-visible at the screen edge still
		-- read like the default floating prompt instead of popping out early.
		if screenPos.X < -110 or screenPos.X > viewport.X + 110 or screenPos.Y < -110 or screenPos.Y > viewport.Y + 110 then
			continue
		end
		table.insert(nearby, {
			Prompt = prompt,
			Distance = distance,
			Screen = Vector2.new(screenPos.X, screenPos.Y),
		})
	end
	table.sort(nearby, function(a, b)
		return a.Distance < b.Distance
	end)
	local limit = math.min(#nearby, 3)
	local signatureParts: { string } = {}
	for index = 1, limit do
		table.insert(signatureParts, tostring(nearby[index].Prompt))
	end
	local signature = table.concat(signatureParts, "|")
	if signature ~= activeSignature then
		clearEntries()
		activeSignature = signature
		for index = 1, limit do
			local entry = makeEntry(nearby[index].Prompt)
			entry.Root.ZIndex = 16 - index
			table.insert(activeEntries, entry)
			local scale = Instance.new("UIScale")
			scale.Scale = 0.7
			scale.Parent = entry.Root
			TweenService:Create(
				scale,
				TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			):Play()
		end
		panel.Visible = limit > 0
	end

	-- Positions are projected and eased every frame in RenderStepped below so
	-- icons glide smoothly with the camera instead of stepping at 10 Hz.
	for index, entry in activeEntries do
		local info = nearby[index]
		if not info then
			entry.Root.Visible = false
			entry.Tracking = false
			continue
		end

		local needed = lockedTier(entry.Prompt)
		entry.LockBadge.Visible = needed > 0
		entry.Label.Text = actionLabel(entry.Prompt, needed)
		local halo = entry.Root:FindFirstChild("Halo")
		if halo and halo:IsA("Frame") then
			halo.BackgroundColor3 = if needed > 0 then CORAL else GOLD
		end
		if needed > 0 then
			entry.Button.BackgroundColor3 = Color3.fromRGB(236, 220, 205)
			entry.Button.BackgroundTransparency = 0.18
			local ringStroke = entry.Button:FindFirstChild("Ring")
			if ringStroke and ringStroke:IsA("UIStroke") then
				ringStroke.Color = CORAL
			end
		else
			entry.Button.BackgroundColor3 = CREAM
			entry.Button.BackgroundTransparency = 0
			local ringStroke = entry.Button:FindFirstChild("Ring")
			if ringStroke and ringStroke:IsA("UIStroke") then
				ringStroke.Color = SAGE_DARK
			end
		end
	end

	-- Persistent "Upgrade your axe" guidance while standing near any tree above
	-- the player's current axe tier, plus a one-shot notice on first encounter.
	local lockedPrompt: ProximityPrompt? = nil
	local lockedNeeded = 0
	for _, entry in activeEntries do
		local needed = lockedTier(entry.Prompt)
		if needed > 0 then
			lockedPrompt = entry.Prompt
			lockedNeeded = needed
			break
		end
	end
	if lockNoticeFrame then
		lockNoticeFrame.Size = UDim2.fromOffset(math.clamp(camera.ViewportSize.X - 24, 280, 416), 68)
	end
	if lockedPrompt then
		if
			not lockNoticeFrame
			or not lockNoticeFrame.Visible
			or lockNoticeHiding
			or lockNoticeNeededTier ~= lockedNeeded
		then
			lockNoticeShownFor[lockedPrompt] = os.clock()
			showLockNotice(lockedNeeded)
		end
	else
		table.clear(lockNoticeShownFor)
		hideLockNotice()
	end
end

-- Per-frame anchor + smoothing: project the 3D prompt into screen space and
-- ease the medallion toward it so walking, turning, and camera bustle feel
-- like one continuous gliding icon instead of 10 Hz position snaps.
local function updatePromptPositions(dt: number)
	if promptsSuppressed() then
		if #activeEntries > 0 or (panel and panel.Visible) or (lockNoticeFrame and lockNoticeFrame.Visible) then
			hidePromptLayer()
		end
		return
	end
	if #activeEntries == 0 then
		return
	end
	local camera = Workspace.CurrentCamera
	local root = characterRoot()
	if not camera or not root then
		for _, entry in activeEntries do
			entry.Root.Visible = false
			entry.Tracking = false
		end
		return
	end
	local viewport = camera.ViewportSize
	local alpha = 1 - math.exp(-24 * dt)
	for _, entry in activeEntries do
		local prompt = entry.Prompt
		local position = prompt.Parent and promptPosition(prompt)
		if not position or not prompt.Enabled then
			entry.Root.Visible = false
			entry.Tracking = false
			continue
		end
		local distance = (root.Position - position).Magnitude
		if distance > prompt.MaxActivationDistance then
			entry.Root.Visible = false
			entry.Tracking = false
			continue
		end
		local screenPos = camera:WorldToViewportPoint(position)
		if screenPos.Z <= 0
			or screenPos.X < -110
			or screenPos.X > viewport.X + 110
			or screenPos.Y < -110
			or screenPos.Y > viewport.Y + 110
		then
			entry.Root.Visible = false
			entry.Tracking = false
			continue
		end
		local offset = prompt.UIOffset
		-- Keep the medallion and its action pill inside the playfield: clear of
		-- the top-right HUD, the satchel/hotbar along the bottom, and the
		-- screen edges, so prompts near the camera never sit on top of HUD.
		local bottomReserve = math.clamp(viewport.Y * 0.3, 220, 340)
		local minX = math.min(88, viewport.X * 0.5)
		local maxX = math.max(minX, viewport.X - 88)
		local minY = math.min(96, viewport.Y * 0.5)
		local maxY = math.max(minY, viewport.Y - bottomReserve)
		local tx = math.clamp(screenPos.X + offset.X, minX, maxX)
		local ty = math.clamp(screenPos.Y + offset.Y - 6, minY, maxY)
		if entry.Tracking then
			entry.ScreenX += (tx - entry.ScreenX) * alpha
			entry.ScreenY += (ty - entry.ScreenY) * alpha
		else
			entry.ScreenX = tx
			entry.ScreenY = ty
			entry.Tracking = true
		end
		entry.Root.Position = UDim2.fromOffset(entry.ScreenX, entry.ScreenY)
		entry.Root.Visible = true
	end
end

function PromptUiController.start()
	if started then
		return
	end
	started = true

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SaltpinePromptUi"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 75
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local container = Instance.new("Frame")
	container.Name = "PromptLayer"
	container.Size = UDim2.fromScale(1, 1)
	container.Position = UDim2.fromScale(0, 0)
	container.AnchorPoint = Vector2.new(0, 0)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Visible = false
	container.Parent = screenGui
	panel = container

	for _, descendant in Workspace:GetDescendants() do
		registerPrompt(descendant)
	end
	Workspace.DescendantAdded:Connect(registerPrompt)
	Workspace.DescendantRemoving:Connect(function(instance: Instance)
		if instance:IsA("ProximityPrompt") then
			registered[instance] = nil
			lockNoticeShownFor[instance] = nil
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt: ProximityPrompt)
		if prompt then
			lockNoticeShownFor[prompt] = nil
		end
	end)

	-- Hide instantly whenever any main modal opens, and re-poll when it closes.
	UIController.onModalChanged(function(open: boolean)
		if open then
			hidePromptLayer()
		end
	end)
	player:GetAttributeChangedSignal("OceanPanelOpen"):Connect(function()
		if player:GetAttribute("OceanPanelOpen") == true then
			hidePromptLayer()
		end
	end)

	-- E / gamepad X triggers the nearest prompt represented by our custom UI.
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or promptsSuppressed() then
			return
		end
		if player:GetAttribute("RidingBike") == true then
			return
		end
		local isTrigger = input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX
		if not isTrigger then
			return
		end
		local nearest = activeEntries[1]
		if not nearest then
			return
		end
		local prompt = nearest.Prompt
		if not prompt.Parent or not prompt.Enabled then
			return
		end
		pcall(function()
			prompt:InputHoldBegin()
		end)
		local hold = math.max(0, prompt.HoldDuration)
		task.delay(if hold > 0 then hold else 0.08, function()
			if prompt.Parent then
				pcall(function()
					prompt:InputHoldEnd()
				end)
			end
		end)
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		if started then
			updatePromptPositions(dt)
		end
	end)

	task.spawn(function()
		while started do
			local ok = pcall(refreshPromptUi)
			if not ok then
				hidePromptLayer()
			end
			task.wait(0.1)
		end
	end)
	pcall(refreshPromptUi)
end

function PromptUiController.promptForButton(): ProximityPrompt?
	local nearest = activeEntries[1]
	return if nearest then nearest.Prompt else nil
end

return PromptUiController
