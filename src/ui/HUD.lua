--!nolint
-- Client HUD: lobby (bottom menu, yen/level, daily tasks, season badge, panels)
-- plus the practice hotbar and the 2v2 match overlay.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = require(ReplicatedStorage.Config.Shared)
local StylesConfig = require(ReplicatedStorage.Config.StylesConfig)
local AbilitiesConfig = require(ReplicatedStorage.Config.AbilitiesConfig)
local Gacha = require(ReplicatedStorage.Config.GachaTables)
local Util = require(ReplicatedStorage.Config.Util)

local Hud = {}
Hud.__index = Hud

local PANEL_BG = Color3.fromRGB(15, 17, 27)
local PANEL_BG2 = Color3.fromRGB(24, 27, 40)
local ACCENT = Color3.fromRGB(96, 240, 205)
local CASH_COLOR = Color3.fromRGB(120, 240, 170)
local GEM_COLOR = Color3.fromRGB(120, 190, 255)
local TEXT = Color3.new(1, 1, 1)
local MUTED = Color3.fromRGB(168, 176, 198)

local function create(className, props)
	local instance = Instance.new(className)
	for key, value in pairs(props or {}) do
		instance[key] = value
	end
	return instance
end

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
	return c
end

local function stroke(parent, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Parent = parent
	return s
end

local function addLabel(parent, props)
	local label = create("TextLabel", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = TEXT,
		Parent = parent,
	})
	for key, value in pairs(props or {}) do
		label[key] = value
	end
	return label
end

function Hud.new()
	local self = setmetatable({}, Hud)
	local player = Players.LocalPlayer

	local gui = Instance.new("ScreenGui")
	gui.Name = "VolleyballHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	self.gui = gui

	-- ---- Top-left: yen + level ----
	local topLeft = create("Frame", {
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(220, 58),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.16,
		BorderSizePixel = 0,
		Parent = gui,
	})
	corner(topLeft, 10)
	stroke(topLeft, Color3.fromRGB(70, 80, 110), 1.2)

	self.yenLabel = addLabel(topLeft, {
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.fromOffset(196, 26),
		Text = "Yen: $0",
		TextSize = 21,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = CASH_COLOR,
	})
	self.levelLabel = addLabel(topLeft, {
		Position = UDim2.fromOffset(12, 34),
		Size = UDim2.fromOffset(196, 18),
		Text = "LVL 1",
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = MUTED,
	})

	-- ---- Top-right: daily tasks ----
	local daily = create("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16),
		Size = UDim2.fromOffset(230, 116),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.16,
		BorderSizePixel = 0,
		Parent = gui,
	})
	corner(daily, 10)
	stroke(daily, Color3.fromRGB(70, 80, 110), 1.2)

	addLabel(daily, {
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.fromOffset(200, 18),
		Text = "DAILY TASKS",
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = ACCENT,
	})
	self.dailyTasks = addLabel(daily, {
		Position = UDim2.fromOffset(12, 26),
		Size = UDim2.fromOffset(206, 60),
		Text = "• Play 5 games\n• Land 10 spikes\n• Redeem a code",
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = MUTED,
	})
	self.dailyReset = addLabel(daily, {
		Position = UDim2.fromOffset(12, 90),
		Size = UDim2.fromOffset(206, 18),
		Text = "Resets in --",
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = MUTED,
	})

	-- ---- Bottom menu bar ----
	local menu = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.fromOffset(612, 48),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Parent = gui,
	})
	corner(menu, 12)
	stroke(menu, Color3.fromRGB(70, 80, 110), 1.2)

	local menuNames = { "PLAY", "ABILITIES", "STYLES", "INVENTORY", "SHOP", "CAREER", "SETTINGS" }
	self.menuButtons = {}
	for i, name in ipairs(menuNames) do
		local btn = create("TextButton", {
			Position = UDim2.fromOffset(8 + (i - 1) * 86, 6),
			Size = UDim2.fromOffset(78, 36),
			BackgroundColor3 = Color3.fromRGB(28, 32, 48),
			BorderSizePixel = 0,
			Text = name,
			Font = Enum.Font.GothamBlack,
			TextSize = 13,
			TextColor3 = TEXT,
			Parent = menu,
		})
		corner(btn, 8)
		self.menuButtons[name] = btn
	end

	-- ---- Bottom-right: season badge ----
	local season = create("Frame", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -12),
		Size = UDim2.fromOffset(176, 44),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Parent = gui,
	})
	corner(season, 10)
	stroke(season, Color3.fromRGB(255, 190, 80), 1.2)
	addLabel(season, { Position = UDim2.fromOffset(0, 5), Size = UDim2.new(1, 0, 0, 20), Text = "SEASON 24", TextSize = 14, TextColor3 = Color3.fromRGB(255, 200, 100) })
	addLabel(season, { Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 16), Text = "Ends soon", TextSize = 11, TextColor3 = MUTED })

	-- ---- Update banner (top center) ----
	local banner = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(430, 40),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.16,
		BorderSizePixel = 0,
		Parent = gui,
	})
	corner(banner, 10)
	stroke(banner, Color3.fromRGB(255, 190, 80), 1.4)
	addLabel(banner, { Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 4), Text = "CURRENT UPDATE  ·  NEW SECRET: KORUTO", TextSize = 14, TextColor3 = Color3.fromRGB(255, 210, 130) })
	addLabel(banner, { Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 24), Text = "AVAILABLE NOW", TextSize = 11, TextColor3 = MUTED })

	-- ---- Popup panel ----
	local panel = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.fromOffset(760, 470),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})
	corner(panel, 16)
	stroke(panel, ACCENT, 1.5)
	self.panel = panel

	local panelTitle = addLabel(panel, {
		Position = UDim2.fromOffset(20, 12),
		Size = UDim2.fromOffset(400, 26),
		Text = "",
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	self.panelTitle = panelTitle

	local closeBtn = create("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 12),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Color3.fromRGB(40, 44, 62),
		BorderSizePixel = 0,
		Text = "✕",
		Font = Enum.Font.GothamBlack,
		TextSize = 16,
		TextColor3 = TEXT,
		Parent = panel,
	})
	corner(closeBtn, 8)

	-- Left content area + right info column (spins).
	local leftArea = create("Frame", {
		Position = UDim2.fromOffset(20, 50),
		Size = UDim2.new(1, -290, 1, -66),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = panel,
	})
	self.leftArea = leftArea

	local rightArea = create("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 50),
		Size = UDim2.fromOffset(244, 400),
		BackgroundColor3 = PANEL_BG2,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		Parent = panel,
	})
	corner(rightArea, 12)
	stroke(rightArea, Color3.fromRGB(70, 80, 110), 1.2)
	self.rightArea = rightArea

	-- Right column: spins info (shared across panels).
	addLabel(rightArea, { Position = UDim2.fromOffset(12, 10), Size = UDim2.new(1, -24, 0, 22), Text = "LUCKY SPINS", TextSize = 14, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	self.luckySpinCount = addLabel(rightArea, { Position = UDim2.fromOffset(12, 34), Size = UDim2.new(1, -24, 0, 20), Text = "Lucky Spins: 0", TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })
	local spinBtn = create("TextButton", { Position = UDim2.fromOffset(12, 58), Size = UDim2.new(1, -24, 0, 44), BackgroundColor3 = Color3.fromRGB(40, 46, 66), BorderSizePixel = 0, Text = "SPIN", Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = TEXT, Parent = rightArea })
	corner(spinBtn, 9)
	stroke(spinBtn, GEM_COLOR, 1.3)
	self.rightSpinResult = addLabel(rightArea, { Position = UDim2.fromOffset(12, 110), Size = UDim2.new(1, -24, 0, 40), Text = "", TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true })
	addLabel(rightArea, { Position = UDim2.fromOffset(12, 150), Size = UDim2.new(1, -24, 0, 20), Text = "ODDS", TextSize = 12, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	self.oddsLabel = addLabel(rightArea, { Position = UDim2.fromOffset(12, 170), Size = UDim2.new(1, -24, 0, 80), Text = "COMMON 62.49%\nRARE 35%\nLEGENDARY 2%\nGODLY 0.49%", TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })
	self.pityLabel = addLabel(rightArea, { Position = UDim2.fromOffset(12, 260), Size = UDim2.new(1, -24, 0, 40), Text = "Pity 0/50\nSecret Pity 0/100", TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })

	spinBtn.MouseButton1Click:Connect(function()
		self:spin("lucky")
	end)

	-- ---- Panel builders ----
	local function header(parent, text)
		return addLabel(parent, { Size = UDim2.new(1, 0, 0, 24), Text = text, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = ACCENT })
	end

	-- PLAY panel.
	local playPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Parent = leftArea })
	addLabel(playPanel, { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 28), Text = "PRACTICE COURT", TextSize = 17, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	addLabel(playPanel, { Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 20), Text = "Solo — test bump, set, spike, serve and dive.", TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })

	local practiceButtons = {
		{ "SPAWN BALL", "spawn", ACCENT },
		{ "SERVE", "serve", CASH_COLOR },
		{ "MACHINE: OFF", "machine", Color3.fromRGB(255, 190, 80) },
		{ "SET TARGET: OFF", "setTarget", GEM_COLOR },
	}
	self.practiceBtns = {}
	for i, def in ipairs(practiceButtons) do
		local btn = create("TextButton", {
			Position = UDim2.fromOffset(((i - 1) % 2) * 180, 56 + math.floor((i - 1) / 2) * 52),
			Size = UDim2.fromOffset(172, 44),
			BackgroundColor3 = PANEL_BG2,
			BorderSizePixel = 0,
			Text = def[1],
			Font = Enum.Font.GothamBlack,
			TextSize = 13,
			TextColor3 = TEXT,
			Parent = playPanel,
		})
		corner(btn, 9)
		stroke(btn, def[3], 1.3)
		btn.MouseButton1Click:Connect(function()
			if def[2] == "serve" then
				self.remotes.Serve:FireServer()
			else
				self.remotes.Practice:FireServer(def[2])
			end
		end)
		self.practiceBtns[def[2]] = btn
	end

	local matchBtn = create("TextButton", {
		Position = UDim2.fromOffset(0, 164),
		Size = UDim2.fromOffset(352, 54),
		BackgroundColor3 = Color3.fromRGB(34, 42, 62),
		BorderSizePixel = 0,
		Text = "PLAY 2v2 MATCH\n(you + AI teammate vs 2 AI)",
		Font = Enum.Font.GothamBlack,
		TextSize = 14,
		TextColor3 = TEXT,
		Parent = playPanel,
	})
	corner(matchBtn, 10)
	stroke(matchBtn, ACCENT, 1.6)
	matchBtn.MouseButton1Click:Connect(function()
		self.remotes.Match2v2:FireServer()
		self.setPanel(nil)
	end)

	local leaveBtn = create("TextButton", {
		Position = UDim2.fromOffset(0, 226),
		Size = UDim2.fromOffset(352, 40),
		BackgroundColor3 = Color3.fromRGB(50, 26, 30),
		BorderSizePixel = 0,
		Text = "LEAVE MATCH",
		Font = Enum.Font.GothamBlack,
		TextSize = 13,
		TextColor3 = Color3.fromRGB(255, 120, 120),
		Parent = playPanel,
	})
	corner(leaveBtn, 8)
	stroke(leaveBtn, Color3.fromRGB(255, 110, 110), 1.4)
	leaveBtn.MouseButton1Click:Connect(function()
		self.remotes.LeaveMatch:FireServer()
	end)

	addLabel(playPanel, { Position = UDim2.fromOffset(0, 280), Size = UDim2.new(1, 0, 0, 20), Text = "CONTROLS", TextSize = 13, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	addLabel(playPanel, { Position = UDim2.fromOffset(0, 300), Size = UDim2.new(1, 0, 0, 90), Text = "LMB  bump / spike\nQ    set / block\nCtrl dive\nF    special\nClick twice to serve", TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })

	-- ABILITIES panel.
	local abilitiesPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = leftArea })
	addLabel(abilitiesPanel, { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 28), Text = "ABILITIES", TextSize = 17, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	addLabel(abilitiesPanel, { Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 20), Text = "Equip one ability to boost your game.", TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })

	self.abilityRows = {}
	local lockedAbilities = { ["Divine Strength"] = "LVL 10", ["Extra Touch"] = "LVL 20" }
	for i, ability in ipairs(AbilitiesConfig.Abilities) do
		local row = create("TextButton", {
			Position = UDim2.fromOffset(0, 56 + (i - 1) * 36),
			Size = UDim2.new(1, 0, 0, 32),
			BackgroundColor3 = PANEL_BG2,
			BorderSizePixel = 0,
			Text = "",
			Parent = abilitiesPanel,
		})
		corner(row, 7)
		addLabel(row, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0.6, 0, 1, 0), Text = ability.name, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left })
		local status = addLabel(row, { Size = UDim2.new(1, -12, 1, 0), Text = "UNEQUIPPED", TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = MUTED })
		local locked = lockedAbilities[ability.name]
		row.MouseButton1Click:Connect(function()
			if not locked then
				self:equipAbility(ability.name)
			else
				self:notify("Locked — requires " .. locked, "bad")
			end
		end)
		self.abilityRows[ability.name] = { row = row, status = status, locked = locked }
	end

	-- STYLES panel.
	local stylesPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = leftArea })
	addLabel(stylesPanel, { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 28), Text = "STYLES", TextSize = 17, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })

	-- Current style card.
	local card = create("Frame", { Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 150), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Parent = stylesPanel })
	corner(card, 10)
	stroke(card, ACCENT, 1.4)
	self.currentStyleName = addLabel(card, { Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 26), Text = "Hinto", TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = TEXT })
	self.currentStyleRarity = addLabel(card, { Position = UDim2.fromOffset(12, 34), Size = UDim2.new(1, -24, 0, 18), Text = "Common · All-Rounder", TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED })
	self.currentStyleSpecial = addLabel(card, { Position = UDim2.fromOffset(12, 54), Size = UDim2.new(1, -24, 0, 40), Text = "SPECIAL: —", TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 210, 130), TextWrapped = true })
	self.currentStyleStats = addLabel(card, { Position = UDim2.fromOffset(12, 96), Size = UDim2.new(1, -24, 0, 48), Text = "", TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, TextWrapped = true })
	local upgradeBtn = create("TextButton", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -10), Size = UDim2.fromOffset(150, 34), BackgroundColor3 = Color3.fromRGB(40, 46, 66), BorderSizePixel = 0, Text = "VIEW UPGRADE", Font = Enum.Font.GothamBlack, TextSize = 12, TextColor3 = TEXT, Parent = card })
	corner(upgradeBtn, 8)
	stroke(upgradeBtn, Color3.fromRGB(255, 190, 80), 1.3)

	-- Style list (scroll).
	local styleScroll = create("ScrollingFrame", { Position = UDim2.fromOffset(0, 188), Size = UDim2.new(1, 0, 1, -192), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = Color3.fromRGB(120, 130, 160), AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.fromScale(0, 0), Parent = stylesPanel })
	create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = styleScroll })
	self.styleScroll = styleScroll
	self.styleRows = {}

	for _, style in ipairs(StylesConfig.Styles) do
		local row = create("TextButton", { Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Text = "", Parent = styleScroll })
		corner(row, 6)
		local nameLabel = addLabel(row, { Position = UDim2.fromOffset(8, 0), Size = UDim2.new(0.66, 0, 1, 0), Text = style.name, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Shared.rarityColor(style.rarity) })
		local statusLabel = addLabel(row, { Size = UDim2.new(1, -10, 1, 0), Text = "LOCKED", TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = MUTED })
		row.MouseButton1Click:Connect(function()
			self:equipStyle(style.id)
		end)
		self.styleRows[style.id] = { nameLabel = nameLabel, statusLabel = statusLabel }
	end

	-- INVENTORY panel.
	local invPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = leftArea })
	addLabel(invPanel, { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 28), Text = "INVENTORY", TextSize = 17, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	local invTabs = { "BALLS", "CARDS", "EMOTES", "TITLES", "BUBBLES", "MISC" }
	self.invTabs = {}
	for i, name in ipairs(invTabs) do
		local btn = create("TextButton", { Position = UDim2.fromOffset((i - 1) * 72, 34), Size = UDim2.fromOffset(68, 30), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Text = name, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = TEXT, Parent = invPanel })
		corner(btn, 7)
		self.invTabs[name] = btn
	end
	self.invContent = addLabel(invPanel, { Position = UDim2.fromOffset(0, 74), Size = UDim2.new(1, 0, 0, 300), Text = "", TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, TextWrapped = true })
	local invItems = {
		BALLS = "• Pixel Ball (Rare)\n• Neon Ball (Legendary)\n• Sunset Ball (Epic)\n\nObtained by opening Ball Packs.",
		CARDS = "• Hinto Card\n• Akuto Card\n• Kazana Card\n\nTradable player cards.",
		EMOTES = "• Wave\n• Thumbs Up\n• Point\n\nEquip emotes from the wheel.",
		TITLES = "• S12 Rank Title\n• S13 Rank Title\n• Champion\n\nShow off your title.",
		BUBBLES = "• Chat Bubble: Classic\n• Chat Bubble: Neon\n\nChange your chat style.",
		MISC = "• AFK Servers\n• Season 24 Badge\n\nMiscellaneous items.",
	}
	for name, btn in pairs(self.invTabs) do
		btn.MouseButton1Click:Connect(function()
			self.invContent.Text = invItems[name] or ""
			for key, b in pairs(self.invTabs) do
				b.BackgroundColor3 = (key == name) and Color3.fromRGB(50, 60, 90) or PANEL_BG2
			end
		end)
	end
	self.invContent.Text = invItems.BALLS

	-- SHOP panel.
	local shopPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = leftArea })
	addLabel(shopPanel, { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 28), Text = "SHOP", TextSize = 17, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	local shopSections = { "BUNDLES", "SEASONAL BUNDLES", "PASSES", "LIMITED" }
	for i, name in ipairs(shopSections) do
		local section = create("Frame", { Position = UDim2.fromOffset(0, 34 + (i - 1) * 86), Size = UDim2.new(1, 0, 0, 80), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Parent = shopPanel })
		corner(section, 10)
		addLabel(section, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 18), Text = name, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 200, 100) })
		addLabel(section, { Position = UDim2.fromOffset(12, 28), Size = UDim2.new(1, -24, 0, 44), Text = "x15 Lucky Spins · Yen · Balls", TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, TextWrapped = true })
		local buy = create("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 40), Size = UDim2.fromOffset(90, 30), BackgroundColor3 = Color3.fromRGB(40, 46, 66), BorderSizePixel = 0, Text = "5,000", Font = Enum.Font.GothamBlack, TextSize = 12, TextColor3 = TEXT, Parent = section })
		corner(buy, 7)
	end

	-- CAREER panel.
	local careerPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = leftArea })
	addLabel(careerPanel, { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 28), Text = "CAREER", TextSize = 17, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	local careerCards = { "CAREER STATS", "RANKED MODE", "EDIT PROFILE" }
	for i, name in ipairs(careerCards) do
		local c = create("Frame", { Position = UDim2.fromOffset(((i - 1) % 3) * 156, 34 + math.floor((i - 1) / 3) * 70), Size = UDim2.fromOffset(148, 62), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Parent = careerPanel })
		corner(c, 10)
		addLabel(c, { Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 8), Text = name, TextSize = 12, TextColor3 = ACCENT })
		addLabel(c, { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 30), Text = "View", TextSize = 12, TextColor3 = MUTED })
	end
	self.careerStats = addLabel(careerPanel, { Position = UDim2.fromOffset(0, 120), Size = UDim2.new(1, 0, 0, 220), Text = "", TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MUTED, TextWrapped = true })

	-- SETTINGS panel.
	local settingsPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = leftArea })
	addLabel(settingsPanel, { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 28), Text = "SETTINGS", TextSize = 17, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	local settingsRows = { "Ultra Fast Mode", "Advanced Moves", "Spin Confirmations", "Receive Invites", "Replay Vote Button" }
	for i, name in ipairs(settingsRows) do
		local row = create("Frame", { Position = UDim2.fromOffset(0, 34 + (i - 1) * 40), Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Parent = settingsPanel })
		corner(row, 8)
		addLabel(row, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0.7, 0, 1, 0), Text = name, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left })
		addLabel(row, { Size = UDim2.new(1, -12, 1, 0), Text = "ON", TextSize = 13, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = ACCENT })
	end
	addLabel(settingsPanel, { Position = UDim2.fromOffset(0, 250), Size = UDim2.new(1, 0, 0, 20), Text = "Volleyball Legends — v93.0.0", TextSize = 11, TextColor3 = MUTED })

	-- ---- Panel switching ----
	local panelFrames = {
		PLAY = playPanel,
		ABILITIES = abilitiesPanel,
		STYLES = stylesPanel,
		INVENTORY = invPanel,
		SHOP = shopPanel,
		CAREER = careerPanel,
		SETTINGS = settingsPanel,
	}

	local activeMenu = nil
	local function setPanel(name)
		activeMenu = name
		panel.Visible = (name ~= nil)
		if name then
			self.panelTitle.Text = name
		end
		for key, frame in pairs(panelFrames) do
			frame.Visible = (key == name)
		end
		for key, btn in pairs(self.menuButtons) do
			btn.BackgroundColor3 = (key == name) and Color3.fromRGB(50, 60, 90) or Color3.fromRGB(28, 32, 48)
		end
	end
	self.setPanel = setPanel

	closeBtn.MouseButton1Click:Connect(function()
		setPanel(nil)
	end)
	for name, btn in pairs(self.menuButtons) do
		btn.MouseButton1Click:Connect(function()
			setPanel(activeMenu == name and nil or name)
		end)
	end

	-- ---- Match overlay (2v2) ----
	self.matchOverlay = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = gui })

	local scoreboard = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(360, 60),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.16,
		BorderSizePixel = 0,
		Parent = self.matchOverlay,
	})
	corner(scoreboard, 10)
	stroke(scoreboard, Color3.fromRGB(70, 80, 110), 1.4)
	self.scoreLabel = addLabel(scoreboard, { Position = UDim2.fromOffset(0, 2), Size = UDim2.new(1, 0, 0, 30), Text = "HOME 0 — 0 AWAY", TextSize = 26, TextColor3 = TEXT })
	self.timerLabel = addLabel(scoreboard, { Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 20), Text = "3:00", TextSize = 14, TextColor3 = MUTED })

	self.matchFeed = create("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.4, 0), Size = UDim2.fromOffset(500, 56), BackgroundTransparency = 1, Text = "", Font = Enum.Font.GothamBlack, TextSize = 30, TextColor3 = ACCENT, TextStrokeTransparency = 0.2, Parent = self.matchOverlay })
	self.matchServe = create("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.32, 0), Size = UDim2.fromOffset(500, 40), BackgroundTransparency = 1, Text = "", Font = Enum.Font.GothamBlack, TextSize = 22, TextColor3 = Color3.fromRGB(120, 240, 170), TextStrokeTransparency = 0.2, Parent = self.matchOverlay })

	-- Serve power bar (ping-pong; click to lock).
	local serveBarBg = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.32, 30),
		Size = UDim2.fromOffset(320, 16),
		BackgroundColor3 = Color3.fromRGB(25, 28, 40),
		BorderSizePixel = 0,
		Visible = false,
		Parent = self.matchOverlay,
	})
	corner(serveBarBg, 6)
	self.serveBarBg = serveBarBg
	self.serveBarFill = create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = ACCENT,
		BorderSizePixel = 0,
		Parent = serveBarBg,
	})
	corner(self.serveBarFill, 6)
	self.matchAbility = create("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -64), Size = UDim2.fromOffset(300, 26), BackgroundTransparency = 1, Text = "", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.fromRGB(180, 120, 255), Parent = self.matchOverlay })
	self.replayLabel = create("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40), Size = UDim2.fromOffset(300, 24), BackgroundTransparency = 1, Text = "WATCH REPLAY? 0/3", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = MUTED, Parent = self.matchOverlay })
	self.specialBtn = create("TextButton", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Size = UDim2.fromOffset(120, 46), BackgroundColor3 = Color3.fromRGB(40, 30, 60), BorderSizePixel = 0, Text = "SPECIAL [F]", Font = Enum.Font.GothamBlack, TextSize = 13, TextColor3 = TEXT, Parent = self.matchOverlay })
	corner(self.specialBtn, 10)
	stroke(self.specialBtn, Color3.fromRGB(180, 120, 255), 1.5)

	-- Result overlay.
	self.resultOverlay = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(0, 0, 0), BackgroundTransparency = 0.55, BorderSizePixel = 0, Visible = false, Parent = gui })
	local resultPanel = create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.fromOffset(320, 220), BackgroundColor3 = PANEL_BG, BorderSizePixel = 0, Parent = self.resultOverlay })
	corner(resultPanel, 14)
	stroke(resultPanel, ACCENT, 1.5)
	self.resultTitle = addLabel(resultPanel, { Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 40), Text = "VICTORY", TextSize = 32, TextColor3 = ACCENT })
	self.resultScore = addLabel(resultPanel, { Position = UDim2.fromOffset(0, 60), Size = UDim2.new(1, 0, 0, 30), Text = "15 - 12", TextSize = 22, TextColor3 = TEXT })
	self.resultRewards = addLabel(resultPanel, { Position = UDim2.fromOffset(0, 96), Size = UDim2.new(1, 0, 0, 40), Text = "", TextSize = 15, TextColor3 = CASH_COLOR, TextWrapped = true })
	local closeResult = create("TextButton", { Position = UDim2.fromOffset(80, 156), Size = UDim2.fromOffset(160, 40), BackgroundColor3 = ACCENT, BorderSizePixel = 0, Text = "BACK TO LOBBY", Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.fromRGB(8, 14, 14), Parent = resultPanel })
	corner(closeResult, 8)
	closeResult.MouseButton1Click:Connect(function()
		self.resultOverlay.Visible = false
		self.remotes.LeaveMatch:FireServer()
	end)

	-- ---- Toast container ----
	self.toastContainer = create("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -70), Size = UDim2.fromOffset(360, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Parent = gui })
	create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Bottom, Parent = self.toastContainer })
	self._toastCount = 0

	-- ---- Remotes ----
	self.remotes = ReplicatedStorage:WaitForChild("Remotes", 30) or {}
	self.meta = nil
	self.state = { mode = "practice" }

	local function safeConnect(remote, fn)
		if remote and fn then
			remote.OnClientEvent:Connect(fn)
		end
	end
	safeConnect(self.remotes.MetaState, function(state)
		self:updateMeta(state)
	end)
	safeConnect(self.remotes.MatchState, function(state)
		self:updateState(state)
	end)
	safeConnect(self.remotes.Notify, function(text, kind)
		self:notify(text, kind)
	end)

	-- Reset timer to midnight.
	local now = os.time()
	local t = os.date("*t", now)
	local midnight = os.time({ year = t.year, month = t.month, day = t.day }) + 86400
	self.dailyReset.Text = "Resets in " .. math.floor((midnight - now) / 3600) .. "h"

	return self
end

local function fmtTime(seconds)
	local m = math.floor(seconds / 60)
	local s = math.floor(seconds % 60)
	return string.format("%d:%02d", m, s)
end

function Hud:equipStyle(styleId)
	local result = self.remotes.EquipStyle:InvokeServer(styleId)
	if result and type(result) == "table" then
		self:notify(result.msg or "Equipped.", result.ok and "good" or "bad")
	end
end

function Hud:equipAbility(ability)
	local result = self.remotes.EquipAbility:InvokeServer(ability)
	if result and type(result) == "table" then
		self:notify(result.msg or "Equipped.", result.ok and "good" or "bad")
	end
end

function Hud:spin(kind)
	local result = self.remotes.Spin:InvokeServer(kind)
	if not result then
		return
	end
	if not result.ok then
		self:notify(result.msg or "Spin failed.", "bad")
		return
	end
	local text = result.name .. " (" .. result.rarity .. ")"
	if result.isNew then
		text = "NEW! " .. text
	else
		text = text .. " → +" .. (result.xpGained or 0) .. " XP"
	end
	self.rightSpinResult.Text = text
	self.rightSpinResult.TextColor3 = Shared.rarityColor(result.rarity)
	self:notify(text, result.isNew and "good" or "info")
end

function Hud:updateMeta(state)
	self.meta = state
	if not state then
		return
	end
	self.yenLabel.Text = "Yen: " .. Util.formatCash(state.yen)
	self.levelLabel.Text = "LVL " .. state.level
	self.luckySpinCount.Text = "Lucky Spins: " .. Util.formatNumber(state.gems)
	self.pityLabel.Text = "Pity " .. state.pity .. "/" .. Gacha.Pity.normal
		.. "\nSecret Pity " .. state.pitySecret .. "/" .. Gacha.Pity.secret

	self.careerStats.Text = "MVPs  " .. Util.formatNumber(state.wins * 20)
		.. "\nGames  " .. (state.wins + state.losses)
		.. "\nWins  " .. state.wins
		.. "\nPoints  " .. Util.formatNumber(state.wins * 42)
		.. "\nSpikes  " .. Util.formatNumber(state.wins * 18)
		.. "\n\nRank  " .. state.rankName .. " · " .. Util.formatNumber(state.rp) .. " RP"

	-- Ability states.
	for ability, row in pairs(self.abilityRows) do
		if state.equippedAbility == ability then
			row.status.Text = "EQUIPPED"
			row.status.TextColor3 = ACCENT
		elseif row.locked then
			row.status.Text = "LOCKED"
			row.status.TextColor3 = Color3.fromRGB(200, 100, 100)
		else
			row.status.Text = "UNEQUIPPED"
			row.status.TextColor3 = MUTED
		end
	end

	-- Current style card.
	local style = StylesConfig.getStyle(state.equipped)
	if style then
		self.currentStyleName.Text = style.name
		self.currentStyleName.TextColor3 = Shared.rarityColor(style.rarity)
		self.currentStyleRarity.Text = style.rarity .. " · " .. style.role
		self.currentStyleSpecial.Text = style.special and ("SPECIAL: " .. style.special) or ("ABILITY: " .. (state.equippedAbility or "—"))
		self.currentStyleStats.Text = string.format("Spike %d%%  Block %d%%  Bump %d%%\nDive %d%%  Jump %d%%  Serve %d%%\nSet %d%%  Speed %d%%  Tilt %d%%",
			style.spike, style.block, style.bump, style.dive, style.jump, style.serve, style.set, style.speed, style.tilt)
	end

	-- Style rows.
	for id, row in pairs(self.styleRows) do
		local owned = state.owned and state.owned[id] == true
		if state.equipped == id then
			row.statusLabel.Text = "EQUIPPED"
			row.statusLabel.TextColor3 = ACCENT
		elseif owned then
			row.statusLabel.Text = "OWNED"
			row.statusLabel.TextColor3 = CASH_COLOR
		else
			row.statusLabel.Text = "LOCKED"
			row.statusLabel.TextColor3 = MUTED
		end
	end
end

function Hud:updateState(state)
	if not state then
		return
	end
	self.state = state

	if state.mode == "2v2" then
		self.matchOverlay.Visible = state.active or state.over

		if state.active then
			self.scoreLabel.Text = "HOME " .. tostring(state.scoreA) .. " — " .. tostring(state.scoreB) .. " AWAY"
			self.timerLabel.Text = fmtTime(state.timeLeft or 0)
			self.matchFeed.Text = state.feed or ""
			self.matchAbility.Text = state.equippedAbility or ""
			self.specialBtn.Text = state.specialReady and "SPECIAL [F]" or "SPECIAL..."

			if state.yourServe then
				self.matchServe.Text = state.tossed and "Click to SERVE!" or "Click to toss"
				self.matchServe.Visible = true
				self.serveBarBg.Visible = true
				self.serveBarFill.Size = UDim2.fromScale(math.clamp(state.serveCharge or 0, 0, 1), 1)
			else
				self.matchServe.Visible = false
				self.serveBarBg.Visible = false
			end
		elseif state.over and state.result then
			local r = state.result
			self.resultOverlay.Visible = true
			self.resultTitle.Text = r.won and "VICTORY" or "DEFEAT"
			self.resultTitle.TextColor3 = r.won and Color3.fromRGB(120, 240, 170) or Color3.fromRGB(255, 110, 110)
			self.resultScore.Text = tostring(r.scoreA) .. " — " .. tostring(r.scoreB)
			if state.rewards then
				self.resultRewards.Text = "+" .. Util.formatCash(state.rewards.yen) .. " yen · +" .. Util.formatNumber(state.rewards.xp) .. " XP · " .. (state.rewards.rp >= 0 and "+" or "") .. tostring(state.rewards.rp) .. " RP"
			else
				self.resultRewards.Text = ""
			end
		end
	else
		-- Practice mode.
		self.matchOverlay.Visible = false
		self.resultOverlay.Visible = false
		if self.practiceBtns then
			self.practiceBtns.machine.Text = state.machine and "MACHINE: ON" or "MACHINE: OFF"
			self.practiceBtns.setTarget.Text = state.setTarget and "SET TARGET: ON" or "SET TARGET: OFF"
		end
	end
end

function Hud:notify(text, kind)
	if not self.toastContainer then
		return
	end
	local colors = { good = Color3.fromRGB(96, 240, 170), bad = Color3.fromRGB(255, 110, 110), info = Color3.fromRGB(160, 190, 255) }
	local color = colors[kind] or colors.info

	self._toastCount = self._toastCount + 1
	local toast = create("Frame", {
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Color3.fromRGB(14, 16, 26),
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		LayoutOrder = self._toastCount,
		Parent = self.toastContainer,
	})
	corner(toast, 8)
	stroke(toast, color, 1.5)
	addLabel(toast, { Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(0, 34), AutomaticSize = Enum.AutomaticSize.X, Text = "  " .. text .. "  ", TextSize = 15, TextColor3 = color })

	task.delay(3, function()
		if toast and toast.Parent then
			toast:Destroy()
		end
	end)
end

return Hud
