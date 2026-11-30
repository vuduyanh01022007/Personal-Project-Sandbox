--!strict
-- Cozy minimalist interface, built entirely from Luau (no rbxm required).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))
local FurnitureConfig = require(Config:WaitForChild("FurnitureConfig"))
local ShelterConfig = require(Config:WaitForChild("ShelterConfig"))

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
local BRICK = Color3.fromRGB(147, 82, 71)
local DEEP_SAGE = Color3.fromRGB(74, 102, 71)

type UiRefs = {
	screenGui: ScreenGui,
	coinsValue: TextLabel,
	displayedCoins: NumberValue,
	comfortValue: TextLabel,
	buildButton: TextButton,
	satchelPanel: Frame,
	slots: Frame,
	selectedLabel: TextLabel,
	buildBar: Frame,
	buildSlots: Frame,
	buildCapacityLabel: TextLabel,
	modal: Frame,
	shopPanel: Frame,
	sellPanel: Frame,
	shelterPanel: Frame,
	shopList: ScrollingFrame,
	sellList: ScrollingFrame,
	shelterList: ScrollingFrame,
	shelterFurnitureTab: TextButton,
	shelterUpgradeTab: TextButton,
	sellAllButton: TextButton,
	toasts: Frame,
}

local HOTBAR_KEYS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
	[Enum.KeyCode.KeypadOne] = 1,
	[Enum.KeyCode.KeypadTwo] = 2,
	[Enum.KeyCode.KeypadThree] = 3,
	[Enum.KeyCode.KeypadFour] = 4,
	[Enum.KeyCode.KeypadFive] = 5,
	[Enum.KeyCode.KeypadSix] = 6,
	[Enum.KeyCode.KeypadSeven] = 7,
	[Enum.KeyCode.KeypadEight] = 8,
	[Enum.KeyCode.KeypadNine] = 9,
}

local function defaultShelterState(): Types.ShelterState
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
	}
end

local snapshot: Types.ClientSnapshot = {
	Coins = 0,
	Inventory = {},
	Plots = {},
	Shelter = defaultShelterState(),
}

local refs: UiRefs? = nil
local selectedItemId: string? = nil
local hotbarItems: { Types.ItemDef } = {}
local sellQuantities: { [string]: number } = {}
local lastEquippedId: string? = nil
local modalOpen = false
local started = false
local buildMode = false
local buildItems: { Types.ItemDef } = {}
local selectedBuildItemId: string? = nil
local buildToggleHandler: (() -> ())? = nil
local shelterTab: "Furniture" | "Upgrade" = "Furniture"

local UIController = {}

local function apply(instance: Instance, properties: { [string]: any })
	for key, value in properties do
		(instance :: any)[key] = value
	end
end

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

local function addPadding(parent: GuiObject, left: number, top: number, right: number, bottom: number)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, left)
	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingRight = UDim.new(0, right)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.Parent = parent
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
	apply(label, properties)
	label.Parent = parent
	return label
end

local function makeButton(parent: Instance, properties: { [string]: any }): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.BackgroundColor3 = SAGE
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = CREAM
	button.TextSize = 14
	button.Text = ""
	apply(button, properties)
	button.Parent = parent
	return button
end

local function addHover(button: TextButton, normal: Color3, hover: Color3)
	button.MouseEnter:Connect(function()
		TweenService:Create(button, TweenInfo.new(0.12), { BackgroundColor3 = hover }):Play()
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(button, TweenInfo.new(0.12), { BackgroundColor3 = normal }):Play()
	end)
end

local function clearGuiChildren(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function formatNumber(value: number): string
	local digits = tostring(math.max(0, math.floor(value)))
	local grouped = ""
	local count = 0
	for index = #digits, 1, -1 do
		grouped = string.sub(digits, index, index) .. grouped
		count += 1
		if count % 3 == 0 and index > 1 then
			grouped = "," .. grouped
		end
	end
	return grouped
end

local function formatGrowth(seconds: number): string
	if seconds < 60 then
		return `{seconds}s`
	end
	local minutes = math.floor(seconds / 60)
	local rest = seconds % 60
	if rest == 0 then
		return `{minutes}m`
	end
	return `{minutes}m {rest}s`
end

local function getRefs(): UiRefs
	local current = refs
	if not current then
		error("[UIController] UI has not started", 2)
	end
	return current
end

local function setCoins(value: number, animate: boolean)
	local ui = getRefs()
	local target = math.max(0, math.floor(value))
	if animate and ui.displayedCoins.Value ~= target then
		TweenService:Create(
			ui.displayedCoins,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Value = target }
		):Play()
	else
		ui.displayedCoins.Value = target
	end
end

local function showToast(message: string, tone: Types.ToastTone?)
	local ui = getRefs()

	local colors: { [Types.ToastTone]: Color3 } = {
		info = CHARCOAL,
		success = DEEP_SAGE,
		error = BRICK,
	}
	local resolvedTone: Types.ToastTone = if tone == "success" or tone == "error" then tone else "info"

	local frame = Instance.new("Frame")
	frame.AutomaticSize = Enum.AutomaticSize.XY
	frame.BackgroundColor3 = colors[resolvedTone]
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromOffset(0, 0)
	addCorner(frame, 10)
	addPadding(frame, 14, 8, 14, 8)

	local label = Instance.new("TextLabel")
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamMedium
	label.Size = UDim2.fromOffset(0, 0)
	label.Text = message
	label.TextColor3 = CREAM
	label.TextSize = 14
	label.TextTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = frame

	frame.Parent = ui.toasts

	local fadeIn = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(frame, fadeIn, { BackgroundTransparency = 0.06 }):Play()
	TweenService:Create(label, fadeIn, { TextTransparency = 0 }):Play()

	task.delay(2.6, function()
		if not frame.Parent then
			return
		end
		local fadeOut = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local backgroundTween = TweenService:Create(frame, fadeOut, { BackgroundTransparency = 1 })
		TweenService:Create(label, fadeOut, { TextTransparency = 1 }):Play()
		backgroundTween.Completed:Once(function()
			frame:Destroy()
		end)
		backgroundTween:Play()
	end)
end

local function itemOwned(itemId: string?): boolean
	if not itemId then
		return false
	end
	return (snapshot.Inventory[itemId] or 0) > 0
end

local function hotbarItemName(item: Types.ItemDef): string
	if item.Category == "Seed" then
		local crop = ItemsConfig.getCropBySeed(item.Id)
		if crop then
			return crop.DisplayName
		end
	elseif item.Category == "Crop" and item.SeedId then
		local crop = ItemsConfig.getCropBySeed(item.SeedId)
		if crop then
			return crop.DisplayName
		end
	elseif item.Category == "Tool" and item.ToolKind == "WateringCan" then
		return "Watering Can"
	end
	return item.DisplayName
end

local function hotbarCategoryLabel(item: Types.ItemDef): (string, Color3)
	if item.Category == "Seed" then
		return "SEED", SAGE_DARK
	elseif item.Category == "Crop" then
		return "HARVEST", GOLD:Lerp(CHARCOAL, 0.28)
	elseif item.Category == "Furniture" then
		return "BUILD", SAGE_DARK
	end
	return "TOOL", Color3.fromRGB(76, 116, 128)
end

local function hotbarSlotTint(item: Types.ItemDef): Color3
	if item.Category == "Seed" then
		return Color3.fromRGB(232, 241, 224)
	elseif item.Category == "Crop" then
		return Color3.fromRGB(248, 236, 212)
	elseif item.Category == "Furniture" then
		return Color3.fromRGB(237, 235, 224)
	end
	return Color3.fromRGB(230, 239, 241)
end

local function isSelectable(item: Types.ItemDef): boolean
	return item.Category == "Seed" or item.Category == "Tool"
end

local function ensureSelection()
	-- Keep any selected item, including held harvested crops. Only fall back to
	-- a seed/tool when the previous selection was used up or no longer exists.
	if selectedItemId and itemOwned(selectedItemId) then
		local current = ItemsConfig.get(selectedItemId)
		if current and current.Category ~= "Furniture" then
			return
		end
	end

	selectedItemId = nil
	for _, item in ItemsConfig.getSorted() do
		if isSelectable(item) and itemOwned(item.Id) then
			selectedItemId = item.Id
			return
		end
	end
end

local function syncHeldItem()
	if selectedItemId == lastEquippedId then
		return
	end
	lastEquippedId = selectedItemId
	Net.fireServer(Net.Events.EquipItem, selectedItemId)
end

local function makeIconBubble(parent: Instance, item: Types.ItemDef, size: number, position: UDim2): Frame
	local isSeed = item.Category == "Seed"
	local isCrop = item.Category == "Crop"
	local isSquare = isSeed or item.Category == "Furniture"

	local bubble = Instance.new("Frame")
	bubble.Size = UDim2.fromOffset(size, size)
	bubble.Position = position
	bubble.BackgroundColor3 = item.AccentColor:Lerp(Color3.new(1, 1, 1), 0.76)
	bubble.BorderSizePixel = 0
	-- Seeds use a rounded packet; furniture a rounded tile; crops/tools a circle.
	addCorner(bubble, if isSquare then 8 else math.floor(size / 2))
	addStroke(bubble, item.AccentColor:Lerp(CREAM, 0.35), 1)
	bubble.Parent = parent

	if isSeed then
		local band = Instance.new("Frame")
		band.Name = "SeedPacketBand"
		band.Size = UDim2.new(0.62, 0, 0, 3)
		band.Position = UDim2.new(0.5, 0, 1, -7)
		band.AnchorPoint = Vector2.new(0.5, 0)
		band.BackgroundColor3 = item.AccentColor
		band.BorderSizePixel = 0
		addCorner(band, 2)
		band.Parent = bubble
	end

	local glyph = makeLabel(bubble, {
		Size = UDim2.fromScale(1, 1),
		Text = item.Icon,
		TextColor3 = item.AccentColor:Lerp(CHARCOAL, 0.2),
		TextSize = math.floor(size * (if isCrop then 0.5 else 0.46)),
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	})
	glyph.Name = "Glyph"
	return bubble
end

local function refreshHotbar()
	local ui = getRefs()
	ensureSelection()

	for _, child in ui.slots:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local owned: { Types.ItemDef } = {}
	for _, item in ItemsConfig.getSorted() do
		-- Furniture lives in the Build Mode bar, not the farming satchel.
		if item.Category ~= "Furniture" and itemOwned(item.Id) then
			table.insert(owned, item)
		end
	end
	hotbarItems = owned

	if #owned == 0 then
		makeLabel(ui.slots, {
			Size = UDim2.fromOffset(360, 82),
			Text = "Your satchel is empty. Visit the Seed Shop.",
			TextColor3 = MUTED,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
	else
		for index, item in owned do
			local capturedItem = item
			local count = snapshot.Inventory[item.Id] or 0
			local selected = item.Id == selectedItemId

			local tint = hotbarSlotTint(item)
			local slot = makeButton(ui.slots, {
				Name = item.Id,
				Size = UDim2.fromOffset(70, 82),
				BackgroundColor3 = if selected then tint:Lerp(SAGE, 0.2) else tint,
				Text = "",
				AutoButtonColor = false,
			})
			slot:SetAttribute("HotbarSlot", true)
			addCorner(slot, 12)
			addStroke(slot, if selected then SAGE else SAND, if selected then 2 else 1)

			makeIconBubble(slot, item, 36, UDim2.fromOffset(17, 7))

			makeLabel(slot, {
				Size = UDim2.new(1, -8, 0, 14),
				Position = UDim2.fromOffset(4, 48),
				Text = hotbarItemName(item),
				TextColor3 = if selected then SAGE_DARK else CHARCOAL,
				TextSize = 10,
				Font = Enum.Font.GothamMedium,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})

			local badge = Instance.new("Frame")
			badge.Size = UDim2.fromOffset(24, 18)
			badge.Position = UDim2.new(1, -6, 0, 6)
			badge.AnchorPoint = Vector2.new(1, 0)
			badge.BackgroundColor3 = CHARCOAL
			badge.BackgroundTransparency = 0.08
			badge.BorderSizePixel = 0
			addCorner(badge, 9)
			badge.Parent = slot

			makeLabel(badge, {
				Size = UDim2.fromScale(1, 1),
				Text = tostring(count),
				TextColor3 = CREAM,
				TextSize = 11,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
			})

			local categoryText, categoryColor = hotbarCategoryLabel(item)
			local keyHint = if index <= 9 then `{index} · {categoryText}` else categoryText
			makeLabel(slot, {
				Size = UDim2.new(1, -8, 0, 11),
				Position = UDim2.fromOffset(4, 66),
				Text = keyHint,
				TextColor3 = categoryColor,
				TextSize = 9,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Center,
			})

			slot.Activated:Connect(function()
				selectedItemId = capturedItem.Id
				refreshHotbar()
			end)
		end
	end

	local selected = if selectedItemId then ItemsConfig.get(selectedItemId) else nil
	ui.selectedLabel.Text = if selected then `Selected  ·  {selected.DisplayName}` else "Select an item"
	syncHeldItem()
end

local function selectHotbarIndex(index: number)
	local item = hotbarItems[index]
	if not item then
		return
	end

	selectedItemId = item.Id
	refreshHotbar()
end

local function refreshBuildBar()
	local ui = getRefs()
	for _, child in ui.buildSlots:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local owned: { Types.ItemDef } = {}
	for _, item in ItemsConfig.getByCategory("Furniture") do
		if itemOwned(item.Id) then
			table.insert(owned, item)
		end
	end
	buildItems = owned

	if selectedBuildItemId and not itemOwned(selectedBuildItemId) then
		selectedBuildItemId = nil
	end
	if not selectedBuildItemId and #owned > 0 then
		selectedBuildItemId = owned[1].Id
	end

	if #owned == 0 then
		makeLabel(ui.buildSlots, {
			Size = UDim2.fromOffset(360, 82),
			Text = "No furniture yet · Buy pieces at the Carpentry Stand.",
			TextColor3 = MUTED,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
	else
		for index, item in owned do
			local capturedItem = item
			local count = snapshot.Inventory[item.Id] or 0
			local selected = item.Id == selectedBuildItemId
			local tint = hotbarSlotTint(item)

			local slot = makeButton(ui.buildSlots, {
				Name = item.Id,
				Size = UDim2.fromOffset(70, 82),
				BackgroundColor3 = if selected then tint:Lerp(SAGE, 0.2) else tint,
				Text = "",
				AutoButtonColor = false,
			})
			addCorner(slot, 12)
			addStroke(slot, if selected then SAGE else SAND, if selected then 2 else 1)

			makeIconBubble(slot, item, 36, UDim2.fromOffset(17, 7))

			makeLabel(slot, {
				Size = UDim2.new(1, -8, 0, 14),
				Position = UDim2.fromOffset(4, 48),
				Text = item.DisplayName,
				TextColor3 = if selected then SAGE_DARK else CHARCOAL,
				TextSize = 10,
				Font = Enum.Font.GothamMedium,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})

			local badge = Instance.new("Frame")
			badge.Size = UDim2.fromOffset(24, 18)
			badge.Position = UDim2.new(1, -6, 0, 6)
			badge.AnchorPoint = Vector2.new(1, 0)
			badge.BackgroundColor3 = CHARCOAL
			badge.BackgroundTransparency = 0.08
			badge.BorderSizePixel = 0
			addCorner(badge, 9)
			badge.Parent = slot
			makeLabel(badge, {
				Size = UDim2.fromScale(1, 1),
				Text = tostring(count),
				TextColor3 = CREAM,
				TextSize = 11,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
			})

			local keyHint = if index <= 9 then `{index} · BUILD` else "BUILD"
			makeLabel(slot, {
				Size = UDim2.new(1, -8, 0, 11),
				Position = UDim2.fromOffset(4, 66),
				Text = keyHint,
				TextColor3 = SAGE_DARK,
				TextSize = 9,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Center,
			})

			slot.Activated:Connect(function()
				selectedBuildItemId = capturedItem.Id
				refreshBuildBar()
			end)
		end
	end

	local state = snapshot.Shelter
	ui.buildCapacityLabel.Text = `Placed: {state.PlacedCount} / {state.MaxFurniture}`
end

local function selectBuildIndex(index: number)
	local item = buildItems[index]
	if not item then
		return
	end
	selectedBuildItemId = item.Id
	refreshBuildBar()
end

local function makePanel(parent: Frame, title: string, subtitle: string, listHeight: number): (Frame, ScrollingFrame)
	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(520, 560)
	panel.BackgroundColor3 = PANEL
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Active = true
	panel.ZIndex = 2
	addCorner(panel, 20)
	addStroke(panel, SAND, 2)
	panel.Parent = parent

	makeLabel(panel, {
		Size = UDim2.new(1, -100, 0, 30),
		Position = UDim2.fromOffset(22, 18),
		Text = title,
		Font = Enum.Font.GothamBold,
		TextSize = 25,
		TextColor3 = CHARCOAL,
	})

	makeLabel(panel, {
		Size = UDim2.new(1, -100, 0, 18),
		Position = UDim2.fromOffset(24, 50),
		Text = subtitle,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = MUTED,
	})

	local close = makeButton(panel, {
		Size = UDim2.fromOffset(32, 32),
		Position = UDim2.new(1, -20, 0, 18),
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = SAND,
		Text = "X",
		TextColor3 = CHARCOAL,
		TextSize = 13,
		ZIndex = 3,
	})
	addCorner(close, 16)
	close.Activated:Connect(function()
		UIController.closePanel()
	end)

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(20, 88)
	list.Size = UDim2.new(1, -40, 0, listHeight)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = SAGE
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	return panel, list
end

local function makeRow(parent: ScrollingFrame, height: number, order: number): Frame
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, height)
	row.BackgroundColor3 = Color3.fromRGB(244, 237, 224)
	row.BorderSizePixel = 0
	row.LayoutOrder = order
	addCorner(row, 12)
	addStroke(row, Color3.fromRGB(235, 225, 208), 1)
	row.Parent = parent
	return row
end

local function makeSmallButton(parent: Frame, text: string, position: UDim2, size: UDim2): TextButton
	local button = makeButton(parent, {
		Position = position,
		AnchorPoint = Vector2.new(1, 0),
		Size = size,
		BackgroundColor3 = SAGE,
		Text = text,
		TextColor3 = CREAM,
		TextSize = 12,
	})
	addCorner(button, 9)
	addHover(button, SAGE, SAGE_DARK)
	return button
end

local function makeSellControl(
	parent: Frame,
	text: string,
	position: UDim2,
	size: UDim2,
	background: Color3,
	textColor: Color3,
	hover: Color3
): TextButton
	local button = makeButton(parent, {
		Position = position,
		Size = size,
		BackgroundColor3 = background,
		Text = text,
		TextColor3 = textColor,
		TextSize = 11,
	})
	addCorner(button, 8)
	addHover(button, background, hover)
	return button
end

local function refreshShop()
	local ui = getRefs()
	clearGuiChildren(ui.shopList)

	local seeds = ItemsConfig.getByCategory("Seed")
	if #seeds == 0 then
		makeLabel(ui.shopList, {
			Size = UDim2.new(1, -12, 0, 60),
			Text = "The seed shelves are empty today.",
			TextColor3 = MUTED,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		return
	end

	for index, seed in seeds do
		local currentSeed = seed
		local crop = ItemsConfig.getCropBySeed(seed.Id)
		if crop then
			local row = makeRow(ui.shopList, 82, index)
			makeIconBubble(row, seed, 44, UDim2.fromOffset(12, 19))

			makeLabel(row, {
				Size = UDim2.new(1, -330, 0, 22),
				Position = UDim2.fromOffset(68, 8),
				Text = crop.DisplayName,
				Font = Enum.Font.GothamBold,
				TextSize = 15,
				TextColor3 = CHARCOAL,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})

			makeLabel(row, {
				Size = UDim2.new(1, -220, 0, 16),
				Position = UDim2.fromOffset(68, 31),
				Text = `{formatGrowth(crop.GrowthTimeSeconds)} grow  ·  {crop.WaterSpeedMultiplier}x watered`,
				TextColor3 = MUTED,
				TextSize = 11,
			})

			makeLabel(row, {
				Size = UDim2.new(1, -220, 0, 16),
				Position = UDim2.fromOffset(68, 50),
				Text = `Owned: {snapshot.Inventory[seed.Id] or 0}`,
				TextColor3 = SAGE_DARK,
				TextSize = 11,
				Font = Enum.Font.GothamMedium,
			})

			local price = seed.BuyPrice or 0
			makeLabel(row, {
				Size = UDim2.fromOffset(112, 14),
				Position = UDim2.new(1, -12, 0, 6),
				AnchorPoint = Vector2.new(1, 0),
				Text = `{price}c each`,
				TextColor3 = GOLD,
				TextSize = 11,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Right,
			})

			local buyOne = makeSmallButton(row, "x1", UDim2.new(1, -70, 0, 42), UDim2.fromOffset(42, 30))
			buyOne.Activated:Connect(function()
				Net.fireServer(Net.Events.BuySeed, currentSeed.Id, 1)
			end)

			local buyFive = makeSmallButton(row, "x5", UDim2.new(1, -12, 0, 42), UDim2.fromOffset(42, 30))
			buyFive.Activated:Connect(function()
				Net.fireServer(Net.Events.BuySeed, currentSeed.Id, 5)
			end)
		end
	end
end

local function getCropSaleSummary(): (number, number)
	local total = 0
	local count = 0
	for _, item in ItemsConfig.getByCategory("Crop") do
		local owned = snapshot.Inventory[item.Id] or 0
		if owned > 0 and item.SellPrice then
			total += item.SellPrice * owned
			count += owned
		end
	end
	return total, count
end

local function refreshSell()
	local ui = getRefs()
	local scrollPosition = ui.sellList.CanvasPosition
	clearGuiChildren(ui.sellList)

	local crops = ItemsConfig.getByCategory("Crop")
	local shown = 0
	for _, cropItem in crops do
		local currentCrop = cropItem
		local owned = math.max(0, math.floor(snapshot.Inventory[cropItem.Id] or 0))
		if owned > 0 then
			shown += 1
			local unitPrice = cropItem.SellPrice or 0
			local quantity = math.clamp(math.floor(sellQuantities[cropItem.Id] or 1), 1, owned)
			sellQuantities[cropItem.Id] = quantity

			local row = makeRow(ui.sellList, 96, shown)
			makeIconBubble(row, cropItem, 40, UDim2.fromOffset(12, 18))

			makeLabel(row, {
				Size = UDim2.new(1, -190, 0, 20),
				Position = UDim2.fromOffset(64, 8),
				Text = cropItem.DisplayName,
				Font = Enum.Font.GothamBold,
				TextSize = 15,
				TextColor3 = CHARCOAL,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})

			makeLabel(row, {
				Size = UDim2.new(1, -80, 0, 16),
				Position = UDim2.fromOffset(64, 31),
				Text = `Unit value {unitPrice}c  ·  You have {owned}`,
				TextColor3 = MUTED,
				TextSize = 11,
			})

			local sellOne = makeSellControl(
				row,
				"Sell 1",
				UDim2.fromOffset(64, 55),
				UDim2.fromOffset(50, 28),
				GOLD,
				CREAM,
				Color3.fromRGB(168, 133, 55)
			)
			sellOne.Activated:Connect(function()
				Net.fireServer(Net.Events.SellCrop, currentCrop.Id, 1)
			end)

			local minus = makeSellControl(
				row,
				"-",
				UDim2.fromOffset(122, 55),
				UDim2.fromOffset(26, 28),
				SAND,
				CHARCOAL,
				Color3.fromRGB(214, 201, 180)
			)

			local quantityBox = Instance.new("TextBox")
			apply(quantityBox, {
				Name = "Quantity",
				Size = UDim2.fromOffset(40, 28),
				Position = UDim2.fromOffset(150, 55),
				BackgroundColor3 = Color3.fromRGB(255, 252, 245),
				BorderSizePixel = 0,
				Font = Enum.Font.GothamBold,
				Text = tostring(quantity),
				TextColor3 = CHARCOAL,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
				ClearTextOnFocus = true,
				PlaceholderText = "Qty",
				PlaceholderColor3 = MUTED,
			})
			addCorner(quantityBox, 8)
			addStroke(quantityBox, SAND, 1)
			quantityBox.Parent = row

			local plus = makeSellControl(
				row,
				"+",
				UDim2.fromOffset(194, 55),
				UDim2.fromOffset(26, 28),
				SAND,
				CHARCOAL,
				Color3.fromRGB(214, 201, 180)
			)

			local sellQuantity = makeSellControl(
				row,
				`Sell {quantity}`,
				UDim2.fromOffset(224, 55),
				UDim2.fromOffset(68, 28),
				GOLD,
				CREAM,
				Color3.fromRGB(168, 133, 55)
			)

			local sellAll = makeSellControl(
				row,
				"Sell All",
				UDim2.fromOffset(296, 55),
				UDim2.fromOffset(64, 28),
				SAND,
				CHARCOAL,
				Color3.fromRGB(214, 201, 180)
			)

			local totalLabel = makeLabel(row, {
				Name = "TotalValue",
				Size = UDim2.fromOffset(110, 20),
				Position = UDim2.new(1, -12, 0, 8),
				AnchorPoint = Vector2.new(1, 0),
				Text = `= {quantity * unitPrice}c`,
				TextColor3 = GOLD:Lerp(CHARCOAL, 0.2),
				TextSize = 12,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextYAlignment = Enum.TextYAlignment.Center,
			})

			local function refreshQuantityControls()
				quantity = math.clamp(quantity, 1, owned)
				sellQuantities[currentCrop.Id] = quantity
				quantityBox.Text = tostring(quantity)
				sellQuantity.Text = `Sell {quantity}`
				totalLabel.Text = `= {quantity * unitPrice}c`
				minus.TextColor3 = if quantity > 1 then CHARCOAL else MUTED
				plus.TextColor3 = if quantity < owned then CHARCOAL else MUTED
			end

			local function commitQuantity()
				local parsed = tonumber(quantityBox.Text)
				local target = quantity
				if parsed and parsed == parsed and parsed ~= math.huge and parsed ~= -math.huge then
					target = parsed
				end
				quantity = math.clamp(math.floor(target), 1, owned)
				refreshQuantityControls()
			end

			quantityBox.FocusLost:Connect(function()
				commitQuantity()
			end)

			minus.Activated:Connect(function()
				if quantity > 1 then
					quantity -= 1
					refreshQuantityControls()
				end
			end)

			plus.Activated:Connect(function()
				if quantity < owned then
					quantity += 1
					refreshQuantityControls()
				end
			end)

			sellQuantity.Activated:Connect(function()
				commitQuantity()
				Net.fireServer(Net.Events.SellCrop, currentCrop.Id, quantity)
			end)

			sellAll.Activated:Connect(function()
				Net.fireServer(Net.Events.SellCrop, currentCrop.Id, owned)
			end)

			refreshQuantityControls()
		end
	end

	if shown == 0 then
		makeLabel(ui.sellList, {
			Size = UDim2.new(1, -12, 0, 70),
			Text = "Your harvest basket is empty.\nPlant something and come back later.",
			TextColor3 = MUTED,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
		})
	end

	local total, count = getCropSaleSummary()
	ui.sellAllButton.Text = if count > 0 then `Sell All Crops  ·  {total}c` else "Sell All Crops"
	ui.sellAllButton.BackgroundColor3 = if count > 0 then GOLD else Color3.fromRGB(201, 190, 172)
	task.defer(function()
		ui.sellList.CanvasPosition = scrollPosition
	end)
end

local function styleShelterTabs(ui: UiRefs)
	local furnitureActive = shelterTab == "Furniture"
	ui.shelterFurnitureTab.BackgroundColor3 = if furnitureActive then SAGE else SAND
	ui.shelterFurnitureTab.TextColor3 = if furnitureActive then CREAM else CHARCOAL
	ui.shelterUpgradeTab.BackgroundColor3 = if not furnitureActive then SAGE else SAND
	ui.shelterUpgradeTab.TextColor3 = if not furnitureActive then CREAM else CHARCOAL
end

local function recipeItemSummary(recipe: Types.ShelterRecipe): string
	local parts: { string } = {}
	for itemId, quantity in recipe.Items do
		local item = ItemsConfig.get(itemId)
		table.insert(parts, `{quantity}x {if item then item.DisplayName else itemId}`)
	end
	if #parts == 0 then
		return ""
	end
	return ` + {table.concat(parts, ", ")}`
end

local function refreshShelter()
	local ui = getRefs()
	clearGuiChildren(ui.shelterList)
	styleShelterTabs(ui)

	if shelterTab == "Furniture" then
		for index, def in FurnitureConfig.getAll() do
			local item = ItemsConfig.get(def.ItemId)
			if item then
				local row = makeRow(ui.shelterList, 88, index)
				makeIconBubble(row, item, 42, UDim2.fromOffset(12, 18))

				makeLabel(row, {
					Size = UDim2.new(1, -210, 0, 20),
					Position = UDim2.fromOffset(64, 8),
					Text = def.DisplayName,
					Font = Enum.Font.GothamBold,
					TextSize = 15,
					TextColor3 = CHARCOAL,
					TextTruncate = Enum.TextTruncate.AtEnd,
				})

				makeLabel(row, {
					Size = UDim2.new(1, -170, 0, 16),
					Position = UDim2.fromOffset(64, 31),
					Text = `{def.Footprint.X}x{def.Footprint.Y} grid  ·  Comfort {def.ComfortScore}`,
					TextColor3 = MUTED,
					TextSize = 11,
				})

				makeLabel(row, {
					Size = UDim2.new(1, -170, 0, 16),
					Position = UDim2.fromOffset(64, 51),
					Text = `Owned: {snapshot.Inventory[def.ItemId] or 0}`,
					TextColor3 = SAGE_DARK,
					TextSize = 11,
					Font = Enum.Font.GothamMedium,
				})

				makeLabel(row, {
					Size = UDim2.fromOffset(86, 16),
					Position = UDim2.new(1, -12, 0, 8),
					AnchorPoint = Vector2.new(1, 0),
					Text = `{def.Price}c`,
					TextColor3 = GOLD,
					TextSize = 12,
					Font = Enum.Font.GothamBold,
					TextXAlignment = Enum.TextXAlignment.Right,
				})

				local buy = makeSmallButton(row, "Buy", UDim2.new(1, -12, 0, 45), UDim2.fromOffset(70, 30))
				buy.Activated:Connect(function()
					Net.fireServer(Net.Events.BuyFurniture, def.ItemId)
				end)
			end
		end
		return
	end

	local state = snapshot.Shelter
	local current = ShelterConfig.get(state.Tier)
	if not current then
		makeLabel(ui.shelterList, {
			Size = UDim2.new(1, -12, 0, 80),
			Text = "Shelter information is still loading.",
			TextColor3 = MUTED,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		return
	end

	local currentCard = makeRow(ui.shelterList, 150, 1)
	makeLabel(currentCard, {
		Size = UDim2.new(1, -24, 0, 18),
		Position = UDim2.fromOffset(12, 10),
		Text = "CURRENT HOME",
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextColor3 = MUTED,
	})
	makeLabel(currentCard, {
		Size = UDim2.new(1, -24, 0, 24),
		Position = UDim2.fromOffset(12, 28),
		Text = current.Name,
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		TextColor3 = CHARCOAL,
	})
	makeLabel(currentCard, {
		Size = UDim2.new(1, -24, 0, 32),
		Position = UDim2.fromOffset(12, 57),
		Text = current.Description,
		TextColor3 = MUTED,
		TextSize = 11,
		TextWrapped = true,
	})
	makeLabel(currentCard, {
		Size = UDim2.new(1, -24, 0, 18),
		Position = UDim2.fromOffset(12, 100),
		Text = `{current.GridCellsX}x{current.GridCellsZ} grid  ·  Furniture {state.PlacedCount}/{current.MaxFurniture}  ·  Comfort {state.ComfortScore}`,
		TextColor3 = SAGE_DARK,
		TextSize = 11,
		Font = Enum.Font.GothamMedium,
	})

	local nextTier = ShelterConfig.getNext(current.Tier)
	if not nextTier then
		local maxCard = makeRow(ui.shelterList, 64, 2)
		makeLabel(maxCard, {
			Size = UDim2.new(1, -24, 0, 64),
			Position = UDim2.fromOffset(12, 0),
			Text = "Max Tier Reached · Your coastal home is complete.",
			TextColor3 = SAGE_DARK,
			TextSize = 14,
			Font = Enum.Font.GothamBold,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		return
	end

	local recipe = nextTier.UpgradeCost
	local costText = if recipe then `{recipe.Coins} Coins` else "Cost not set"
	local extras = if recipe then recipeItemSummary(recipe) else ""

	local nextCard = makeRow(ui.shelterList, 188, 2)
	makeLabel(nextCard, {
		Size = UDim2.new(1, -24, 0, 18),
		Position = UDim2.fromOffset(12, 10),
		Text = "NEXT HOME",
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextColor3 = MUTED,
	})
	makeLabel(nextCard, {
		Size = UDim2.new(1, -24, 0, 24),
		Position = UDim2.fromOffset(12, 28),
		Text = nextTier.Name,
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		TextColor3 = CHARCOAL,
	})
	makeLabel(nextCard, {
		Size = UDim2.new(1, -24, 0, 32),
		Position = UDim2.fromOffset(12, 57),
		Text = nextTier.Description,
		TextColor3 = MUTED,
		TextSize = 11,
		TextWrapped = true,
	})
	makeLabel(nextCard, {
		Size = UDim2.new(1, -24, 0, 18),
		Position = UDim2.fromOffset(12, 100),
		Text = `{nextTier.GridCellsX}x{nextTier.GridCellsZ} grid  ·  Furniture cap {nextTier.MaxFurniture}`,
		TextColor3 = SAGE_DARK,
		TextSize = 11,
		Font = Enum.Font.GothamMedium,
	})
	makeLabel(nextCard, {
		Size = UDim2.new(1, -24, 0, 18),
		Position = UDim2.fromOffset(12, 120),
		Text = `Upgrade cost: {costText}{extras}`,
		TextColor3 = GOLD:Lerp(CHARCOAL, 0.2),
		TextSize = 12,
		Font = Enum.Font.GothamBold,
	})

	local upgrade = makeButton(nextCard, {
		Size = UDim2.new(1, -24, 0, 38),
		Position = UDim2.fromOffset(12, 144),
		BackgroundColor3 = SAGE,
		Text = "Upgrade Shelter",
		TextColor3 = CREAM,
		TextSize = 14,
	})
	addCorner(upgrade, 10)
	addHover(upgrade, SAGE, SAGE_DARK)
	upgrade.Activated:Connect(function()
		Net.fireServer(Net.Events.UpgradeShelter)
	end)
end

local function buildHotbar(screenGui: ScreenGui): (Frame, Frame, TextLabel)
	local panel = Instance.new("Frame")
	panel.Name = "Satchel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -18)
	panel.Size = UDim2.new(0, 0, 0, 128)
	panel.AutomaticSize = Enum.AutomaticSize.X
	panel.BackgroundColor3 = CREAM
	panel.BackgroundTransparency = 0.04
	panel.BorderSizePixel = 0
	panel.ZIndex = 5
	addCorner(panel, 16)
	addStroke(panel, SAND, 1)
	addPadding(panel, 10, 10, 10, 10)
	panel.Parent = screenGui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = panel

	local header = Instance.new("Frame")
	header.Size = UDim2.fromOffset(390, 18)
	header.BackgroundTransparency = 1
	header.BorderSizePixel = 0
	header.LayoutOrder = 1
	header.Parent = panel

	makeLabel(header, {
		Size = UDim2.fromOffset(120, 18),
		Text = "SATCHEL",
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextColor3 = MUTED,
	})

	local selectedLabel = makeLabel(header, {
		Size = UDim2.new(1, -130, 0, 18),
		Position = UDim2.fromOffset(130, 0),
		Text = "Select a seed or tool",
		TextSize = 10,
		TextColor3 = SAGE_DARK,
		Font = Enum.Font.GothamMedium,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local slots = Instance.new("Frame")
	slots.Name = "Slots"
	slots.Size = UDim2.new(0, 0, 0, 82)
	slots.AutomaticSize = Enum.AutomaticSize.X
	slots.BackgroundTransparency = 1
	slots.BorderSizePixel = 0
	slots.LayoutOrder = 2
	slots.Parent = panel

	local slotLayout = Instance.new("UIListLayout")
	slotLayout.FillDirection = Enum.FillDirection.Horizontal
	slotLayout.Padding = UDim.new(0, 8)
	slotLayout.SortOrder = Enum.SortOrder.LayoutOrder
	slotLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	slotLayout.Parent = slots

	return panel, slots, selectedLabel
end

local function buildBuildBar(screenGui: ScreenGui): (Frame, Frame, TextLabel)
	local panel = Instance.new("Frame")
	panel.Name = "BuildBar"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -18)
	panel.Size = UDim2.new(0, 0, 0, 152)
	panel.AutomaticSize = Enum.AutomaticSize.X
	panel.BackgroundColor3 = CREAM
	panel.BackgroundTransparency = 0.04
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.ZIndex = 5
	addCorner(panel, 16)
	addStroke(panel, SAND, 1)
	addPadding(panel, 10, 10, 10, 10)
	panel.Parent = screenGui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = panel

	local header = Instance.new("Frame")
	header.Size = UDim2.fromOffset(420, 18)
	header.BackgroundTransparency = 1
	header.BorderSizePixel = 0
	header.LayoutOrder = 1
	header.Parent = panel

	makeLabel(header, {
		Size = UDim2.fromOffset(160, 18),
		Text = "BUILD MODE",
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextColor3 = MUTED,
	})

	local capacity = makeLabel(header, {
		Size = UDim2.new(1, -170, 0, 18),
		Position = UDim2.fromOffset(170, 0),
		Text = "Placed: 0 / 8",
		TextSize = 10,
		TextColor3 = SAGE_DARK,
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local slots = Instance.new("Frame")
	slots.Name = "BuildSlots"
	slots.Size = UDim2.new(0, 0, 0, 82)
	slots.AutomaticSize = Enum.AutomaticSize.X
	slots.BackgroundTransparency = 1
	slots.BorderSizePixel = 0
	slots.LayoutOrder = 2
	slots.Parent = panel

	local slotLayout = Instance.new("UIListLayout")
	slotLayout.FillDirection = Enum.FillDirection.Horizontal
	slotLayout.Padding = UDim.new(0, 8)
	slotLayout.SortOrder = Enum.SortOrder.LayoutOrder
	slotLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	slotLayout.Parent = slots

	makeLabel(panel, {
		Size = UDim2.fromOffset(420, 16),
		Text = "[R] Rotate  ·  [X] Pick Up  ·  [B] Done",
		Font = Enum.Font.GothamMedium,
		TextSize = 10,
		TextColor3 = MUTED,
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 3,
	})

	return panel, slots, capacity
end

local function buildHud(screenGui: ScreenGui): (TextLabel, NumberValue, TextLabel, TextButton)
	local hud = Instance.new("Frame")
	hud.Name = "CoinHud"
	hud.AnchorPoint = Vector2.new(1, 0)
	hud.Position = UDim2.new(1, -22, 0, 20)
	hud.Size = UDim2.fromOffset(176, 60)
	hud.BackgroundColor3 = CREAM
	hud.BackgroundTransparency = 0.02
	hud.BorderSizePixel = 0
	hud.ZIndex = 5
	addCorner(hud, 30)
	addStroke(hud, SAND, 1)
	hud.Parent = screenGui

	local bubble = Instance.new("Frame")
	bubble.Size = UDim2.fromOffset(38, 38)
	bubble.Position = UDim2.fromOffset(11, 11)
	bubble.BackgroundColor3 = GOLD
	bubble.BorderSizePixel = 0
	addCorner(bubble, 19)
	bubble.Parent = hud

	makeLabel(bubble, {
		Size = UDim2.fromScale(1, 1),
		Text = "C",
		TextColor3 = CREAM,
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	})

	makeLabel(hud, {
		Size = UDim2.fromOffset(100, 12),
		Position = UDim2.fromOffset(60, 11),
		Text = "COINS",
		TextSize = 9,
		Font = Enum.Font.GothamBold,
		TextColor3 = MUTED,
	})

	local valueLabel = makeLabel(hud, {
		Size = UDim2.new(1, -66, 0, 26),
		Position = UDim2.fromOffset(60, 24),
		Text = "0",
		TextSize = 21,
		Font = Enum.Font.GothamBold,
		TextColor3 = CHARCOAL,
	})

	local displayed = Instance.new("NumberValue")
	displayed.Name = "DisplayedCoins"
	displayed.Value = 0
	displayed.Parent = hud
	displayed:GetPropertyChangedSignal("Value"):Connect(function()
		valueLabel.Text = formatNumber(displayed.Value)
	end)

	local comfort = Instance.new("Frame")
	comfort.Name = "ComfortHud"
	comfort.AnchorPoint = Vector2.new(1, 0)
	comfort.Position = UDim2.new(1, -22, 0, 88)
	comfort.Size = UDim2.fromOffset(176, 40)
	comfort.BackgroundColor3 = CREAM
	comfort.BackgroundTransparency = 0.02
	comfort.BorderSizePixel = 0
	comfort.ZIndex = 5
	addCorner(comfort, 20)
	addStroke(comfort, SAND, 1)
	comfort.Parent = screenGui

	local comfortBubble = Instance.new("Frame")
	comfortBubble.Size = UDim2.fromOffset(26, 26)
	comfortBubble.Position = UDim2.fromOffset(8, 7)
	comfortBubble.BackgroundColor3 = SAGE
	comfortBubble.BorderSizePixel = 0
	addCorner(comfortBubble, 13)
	comfortBubble.Parent = comfort
	makeLabel(comfortBubble, {
		Size = UDim2.fromScale(1, 1),
		Text = "C",
		TextColor3 = CREAM,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	})

	makeLabel(comfort, {
		Size = UDim2.fromOffset(100, 10),
		Position = UDim2.fromOffset(44, 5),
		Text = "COMFORT",
		TextSize = 8,
		Font = Enum.Font.GothamBold,
		TextColor3 = MUTED,
	})
	local comfortValue = makeLabel(comfort, {
		Size = UDim2.new(1, -50, 0, 22),
		Position = UDim2.fromOffset(44, 15),
		Text = "0",
		TextSize = 15,
		Font = Enum.Font.GothamBold,
		TextColor3 = CHARCOAL,
	})

	local buildButton = makeButton(screenGui, {
		Name = "BuildButton",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -22, 0, 136),
		Size = UDim2.fromOffset(176, 38),
		BackgroundColor3 = SAGE,
		Text = "BUILD [B]",
		TextColor3 = CREAM,
		TextSize = 12,
		ZIndex = 5,
	})
	addCorner(buildButton, 12)
	addStroke(buildButton, SAGE_DARK, 1)
	buildButton.Activated:Connect(function()
		local handler = buildToggleHandler
		if handler then
			handler()
		end
	end)

	return valueLabel, displayed, comfortValue, buildButton
end

local function buildToastContainer(screenGui: ScreenGui): Frame
	local container = Instance.new("Frame")
	container.Name = "Toasts"
	container.AnchorPoint = Vector2.new(0.5, 1)
	container.Position = UDim2.new(0.5, 0, 1, -158)
	container.Size = UDim2.new(0, 600, 0, 0)
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.ZIndex = 60
	container.Parent = screenGui

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Parent = container

	return container
end

local function buildUi(): UiRefs
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SaltpineCoveUI"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = false
	screenGui.DisplayOrder = 20
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local coinsValue, displayedCoins, comfortValue, buildButton = buildHud(screenGui)
	local satchelPanel, slots, selectedLabel = buildHotbar(screenGui)
	local buildBar, buildSlots, buildCapacityLabel = buildBuildBar(screenGui)
	local toastContainer = buildToastContainer(screenGui)

	local modal = Instance.new("Frame")
	modal.Name = "ModalLayer"
	modal.Size = UDim2.fromScale(1, 1)
	modal.BackgroundTransparency = 1
	modal.BorderSizePixel = 0
	modal.Visible = false
	modal.ZIndex = 40
	modal.Parent = screenGui

	local backdrop = Instance.new("TextButton")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(25, 27, 24)
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.ZIndex = 1
	backdrop.Parent = modal
	backdrop.Activated:Connect(function()
		UIController.closePanel()
	end)

	local shopPanel, shopList = makePanel(modal, "Seeds & Starts", "Plant something and let the cove do the rest.", 450)
	local sellPanel, sellList = makePanel(modal, "Selling Stand", "Fresh harvests, fair prices.", 384)
	local shelterPanel, shelterList = makePanel(modal, "Carpentry & Shelter", "Furnish your yard and grow your home.", 386)
	shelterList.Position = UDim2.fromOffset(20, 126)
	shelterList.Size = UDim2.new(1, -40, 0, 386)

	local furnitureTab = makeButton(shelterPanel, {
		Size = UDim2.fromOffset(150, 30),
		Position = UDim2.fromOffset(20, 84),
		BackgroundColor3 = SAGE,
		Text = "Furniture",
		TextColor3 = CREAM,
		TextSize = 12,
		ZIndex = 3,
	})
	addCorner(furnitureTab, 8)
	furnitureTab.Activated:Connect(function()
		shelterTab = "Furniture"
		refreshShelter()
	end)

	local upgradeTab = makeButton(shelterPanel, {
		Size = UDim2.fromOffset(150, 30),
		Position = UDim2.fromOffset(178, 84),
		BackgroundColor3 = SAND,
		Text = "Shelter",
		TextColor3 = CHARCOAL,
		TextSize = 12,
		ZIndex = 3,
	})
	addCorner(upgradeTab, 8)
	upgradeTab.Activated:Connect(function()
		shelterTab = "Upgrade"
		refreshShelter()
	end)

	local sellAllButton = makeButton(sellPanel, {
		Position = UDim2.new(0, 20, 1, -72),
		Size = UDim2.new(1, -40, 0, 50),
		BackgroundColor3 = GOLD,
		Text = "Sell All Crops",
		TextColor3 = CREAM,
		TextSize = 15,
		ZIndex = 3,
	})
	addCorner(sellAllButton, 12)
	addHover(sellAllButton, GOLD, Color3.fromRGB(168, 133, 55))
	sellAllButton.Activated:Connect(function()
		Net.fireServer(Net.Events.SellAll)
	end)

	return {
		screenGui = screenGui,
		coinsValue = coinsValue,
		displayedCoins = displayedCoins,
		comfortValue = comfortValue,
		buildButton = buildButton,
		satchelPanel = satchelPanel,
		slots = slots,
		selectedLabel = selectedLabel,
		buildBar = buildBar,
		buildSlots = buildSlots,
		buildCapacityLabel = buildCapacityLabel,
		modal = modal,
		shopPanel = shopPanel,
		sellPanel = sellPanel,
		shelterPanel = shelterPanel,
		shopList = shopList,
		sellList = sellList,
		shelterList = shelterList,
		shelterFurnitureTab = furnitureTab,
		shelterUpgradeTab = upgradeTab,
		sellAllButton = sellAllButton,
		toasts = toastContainer,
	}
end

local function applyShelterState(state: Types.ShelterState)
	snapshot.Shelter = state
	local ui = refs
	if not ui then
		return
	end
	ui.comfortValue.Text = tostring(state.ComfortScore)
	if buildMode then
		refreshBuildBar()
	end
	if modalOpen and ui.shelterPanel.Visible then
		refreshShelter()
	end
end

local function applySnapshot(nextSnapshot: Types.ClientSnapshot, animateCoins: boolean)
	snapshot = {
		Coins = nextSnapshot.Coins or 0,
		Inventory = nextSnapshot.Inventory or {},
		Plots = nextSnapshot.Plots or {},
		Shelter = nextSnapshot.Shelter or defaultShelterState(),
	}
	ensureSelection()
	setCoins(snapshot.Coins, animateCoins)
	refreshHotbar()
	applyShelterState(snapshot.Shelter)
	if modalOpen then
		refreshShop()
		refreshSell()
	end
end

function UIController.start()
	if started then
		return
	end
	started = true

	-- The game has its own satchel bar; hide Roblox's default tool backpack bar.
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)

	refs = buildUi()
	refreshHotbar()
	refreshShop()
	refreshSell()

	Net.on(Net.Events.DataSync, function(incoming: any)
		if typeof(incoming) == "table" then
			applySnapshot(incoming :: Types.ClientSnapshot, false)
		end
	end)

	Net.on(Net.Events.CoinsChanged, function(coins: any)
		if typeof(coins) ~= "number" then
			return
		end
		snapshot.Coins = coins
		setCoins(coins, true)
		if modalOpen then
			refreshShop()
			refreshSell()
			if refs and getRefs().shelterPanel.Visible then
				refreshShelter()
			end
		end
	end)

	Net.on(Net.Events.InventoryChanged, function(inventory: any)
		if typeof(inventory) ~= "table" then
			return
		end
		snapshot.Inventory = inventory :: Types.Inventory
		refreshHotbar()
		if buildMode then
			refreshBuildBar()
		end
		if modalOpen then
			refreshShop()
			refreshSell()
			if refs and getRefs().shelterPanel.Visible then
				refreshShelter()
			end
		end
	end)

	Net.on(Net.Events.ShelterStateSync, function(state: any)
		if typeof(state) ~= "table" then
			return
		end
		applyShelterState(state :: Types.ShelterState)
	end)

	Net.on(Net.Events.PlotUpdated, function(plot: any)
		if typeof(plot) ~= "table" then
			return
		end
		local state = plot :: Types.PlotState
		if typeof(state.Id) == "string" then
			snapshot.Plots[state.Id] = state
		end
	end)

	Net.on(Net.Events.Toast, function(message: any, tone: any)
		if typeof(message) ~= "string" then
			return
		end
		local resolved: Types.ToastTone = "info"
		if tone == "success" or tone == "error" then
			resolved = tone
		end
		showToast(message, resolved)
	end)

	Net.on(Net.Events.OpenPanel, function(panel: any)
		if panel == "Shop" then
			UIController.openPanel("Shop")
		elseif panel == "Sell" then
			UIController.openPanel("Sell")
		elseif panel == "Shelter" then
			UIController.openPanel("Shelter")
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or modalOpen then
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end

		local index = HOTBAR_KEYS[input.KeyCode]
		if index then
			if buildMode then
				selectBuildIndex(index)
			else
				selectHotbarIndex(index)
			end
		end
	end)

	task.spawn(function()
		local ok, result = pcall(Net.invokeServer, Net.Functions.GetSnapshot)
		if ok and typeof(result) == "table" then
			applySnapshot(result :: Types.ClientSnapshot, false)
		elseif not ok then
			warn(`[UIController] Could not fetch the initial snapshot: {tostring(result)}`)
		end
	end)
end

function UIController.openPanel(kind: Types.PanelKind)
	local ui = getRefs()
	modalOpen = true
	ui.modal.Visible = true
	ui.shopPanel.Visible = kind == "Shop"
	ui.sellPanel.Visible = kind == "Sell"
	ui.shelterPanel.Visible = kind == "Shelter"

	if kind == "Shop" then
		refreshShop()
		ui.shopList.CanvasPosition = Vector2.new(0, 0)
	elseif kind == "Sell" then
		refreshSell()
		ui.sellList.CanvasPosition = Vector2.new(0, 0)
	else
		shelterTab = "Furniture"
		refreshShelter()
		ui.shelterList.CanvasPosition = Vector2.new(0, 0)
	end
end

function UIController.closePanel()
	local ui = getRefs()
	modalOpen = false
	ui.modal.Visible = false
	ui.shopPanel.Visible = false
	ui.sellPanel.Visible = false
	ui.shelterPanel.Visible = false
end

function UIController.isModalOpen(): boolean
	return modalOpen
end

function UIController.setBuildToggleHandler(handler: () -> ())
	buildToggleHandler = handler
end

function UIController.setBuildMode(active: boolean)
	local ui = getRefs()
	buildMode = active
	ui.satchelPanel.Visible = not active
	ui.buildBar.Visible = active
	ui.buildButton.Text = if active then "DONE [B]" else "BUILD [B]"
	ui.buildButton.BackgroundColor3 = if active then SAGE_DARK else SAGE
	ui.toasts.Position = if active then UDim2.new(0.5, 0, 1, -196) else UDim2.new(0.5, 0, 1, -158)

	if active then
		refreshBuildBar()
	end
end

function UIController.isBuildMode(): boolean
	return buildMode
end

function UIController.getBuildSelectedItemId(): string?
	return selectedBuildItemId
end

function UIController.getShelterState(): Types.ShelterState
	return snapshot.Shelter
end

function UIController.getSelectedItemId(): string?
	return selectedItemId
end

function UIController.getPlot(plotId: string): Types.PlotState?
	return snapshot.Plots[plotId]
end

function UIController.toast(message: string, tone: Types.ToastTone?)
	showToast(message, tone)
end

return UIController
