--!nolint
-- Client HUD: lobby (bottom menu, yen/level, daily tasks, panels) and
-- the practice-court overlay (hotbar, tools, serve message, feed).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local Hud = {}
Hud.__index = Hud

local PANEL_BG = Color3.fromRGB(16, 18, 28)
local PANEL_BG2 = Color3.fromRGB(24, 27, 40)
local ACCENT = Color3.fromRGB(96, 240, 210)
local CASH_COLOR = Color3.fromRGB(120, 240, 170)
local GEM_COLOR = Color3.fromRGB(120, 190, 255)
local TEXT = Color3.new(1, 1, 1)
local MUTED = Color3.fromRGB(170, 178, 200)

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
		Size = UDim2.fromOffset(210, 56),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Parent = gui,
	})
	corner(topLeft, 10)
	stroke(topLeft, Color3.fromRGB(70, 80, 110), 1.2)

	self.yenLabel = addLabel(topLeft, {
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.fromOffset(180, 24),
		Text = "Yen: $0",
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = CASH_COLOR,
	})
	self.levelLabel = addLabel(topLeft, {
		Position = UDim2.fromOffset(12, 32),
		Size = UDim2.fromOffset(180, 18),
		Text = "Level 1",
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = MUTED,
	})

	-- ---- Top-right: daily tasks ----
	local daily = create("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16),
		Size = UDim2.fromOffset(230, 108),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.15,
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
		Size = UDim2.fromOffset(206, 54),
		Text = "• Win a match\n• Land 5 spikes\n• Redeem a code",
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = MUTED,
	})
	self.dailyReset = addLabel(daily, {
		Position = UDim2.fromOffset(12, 84),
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
		Size = UDim2.fromOffset(610, 48),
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
		Size = UDim2.fromOffset(170, 44),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Parent = gui,
	})
	corner(season, 10)
	stroke(season, Color3.fromRGB(255, 190, 80), 1.2)
	addLabel(season, {
		Position = UDim2.fromOffset(0, 5),
		Size = UDim2.new(1, 0, 0, 20),
		Text = "SEASON 19",
		TextSize = 14,
		TextColor3 = Color3.fromRGB(255, 200, 100),
	})
	addLabel(season, {
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, 16),
		Text = "Ends soon",
		TextSize = 11,
		TextColor3 = MUTED,
	})

	-- ---- Popup panel ----
	local panel = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.fromOffset(380, 440),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})
	corner(panel, 14)
	stroke(panel, ACCENT, 1.5)
	self.panel = panel

	local panelTitle = addLabel(panel, {
		Position = UDim2.fromOffset(16, 10),
		Size = UDim2.fromOffset(340, 24),
		Text = "",
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	self.panelTitle = panelTitle

	local closeBtn = create("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 10),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = Color3.fromRGB(40, 44, 62),
		BorderSizePixel = 0,
		Text = "✕",
		Font = Enum.Font.GothamBlack,
		TextSize = 16,
		TextColor3 = TEXT,
		Parent = panel,
	})
	corner(closeBtn, 8)

	local scroll = create("ScrollingFrame", {
		Position = UDim2.fromOffset(12, 44),
		Size = UDim2.new(1, -24, 1, -56),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Color3.fromRGB(120, 130, 160),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.fromScale(0, 0),
		Parent = panel,
	})
	self.scroll = scroll
	create("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = scroll,
	})

	-- ---- Panel content builders ----
	local function clearScroll()
		for _, child in ipairs(scroll:GetChildren()) do
			if child:IsA("TextLabel") or child:IsA("Frame") or child:IsA("TextButton") then
				child:Destroy()
			end
		end
	end

	local function header(text, order)
		return addLabel(scroll, {
			Size = UDim2.new(1, 0, 0, 22),
			Text = text,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = ACCENT,
			LayoutOrder = order,
		})
	end

	local function bigButton(text, sub, order, color, onClick)
		local btn = create("TextButton", {
			Size = UDim2.new(1, 0, 0, 54),
			BackgroundColor3 = PANEL_BG2,
			BorderSizePixel = 0,
			Text = text .. (sub and ("\n" .. sub) or ""),
			Font = Enum.Font.GothamBold,
			TextSize = 15,
			TextColor3 = TEXT,
			LayoutOrder = order,
			Parent = scroll,
		})
		corner(btn, 10)
		stroke(btn, color or Color3.fromRGB(70, 80, 110), 1.4)
		if onClick then
			btn.MouseButton1Click:Connect(onClick)
		end
		return btn
	end

	-- Style rows.
	self.styleRows = {}
	local function buildStyleRows(filter)
		clearScroll()
		self.styleRows = {}
		local order = 0
		order = order + 1
		header((filter == "owned") and "YOUR STYLES" or "THE ROSTER", order)
		for _, style in ipairs(Config.Styles) do
			local owned = self.meta and self.meta.owned and self.meta.owned[style.id] == true
			if filter ~= "owned" or owned then
				order = order + 1
				local row = create("TextButton", {
					Size = UDim2.new(1, 0, 0, 34),
					BackgroundColor3 = PANEL_BG2,
					BorderSizePixel = 0,
					Text = "",
					LayoutOrder = order,
					Parent = scroll,
				})
				corner(row, 7)

				local nameLabel = addLabel(row, {
					Position = UDim2.fromOffset(8, 0),
					Size = UDim2.new(0.62, 0, 1, 0),
					Text = style.name,
					TextSize = 13,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = Config.rarityColor(style.rarity),
				})

				local statusLabel = addLabel(row, {
					Size = UDim2.new(1, -10, 1, 0),
					Text = "LOCKED",
					TextSize = 13,
					TextXAlignment = Enum.TextXAlignment.Right,
					TextColor3 = MUTED,
				})

				row.MouseButton1Click:Connect(function()
					self:equipStyle(style.id)
				end)

				self.styleRows[style.id] = { nameLabel = nameLabel, statusLabel = statusLabel }
			end
		end
		self._refreshStyleRows()
	end

	local playPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Parent = panel })
	local skillsPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = panel })
	local stylesPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = panel })
	local invPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = panel })
	local shopPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = panel })
	local careerPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = panel })
	local settingsPanel = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = panel })

	-- PLAY panel: practice controls.
	local playTitle = addLabel(playPanel, { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 26), Text = "PRACTICE COURT", TextSize = 16, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	addLabel(playPanel, { Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 20), Text = "Solo practice — no opponents.", TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })
	local spawnBtn = create("TextButton", { Position = UDim2.fromOffset(0, 56), Size = UDim2.fromOffset(168, 42), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Text = "SPAWN BALL", Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = TEXT, Parent = playPanel })
	corner(spawnBtn, 9); stroke(spawnBtn, ACCENT, 1.3)
	local serveBtn = create("TextButton", { Position = UDim2.fromOffset(176, 56), Size = UDim2.fromOffset(168, 42), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Text = "SERVE", Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = TEXT, Parent = playPanel })
	corner(serveBtn, 9); stroke(serveBtn, Color3.fromRGB(120, 240, 170), 1.3)
	self.machineBtn = create("TextButton", { Position = UDim2.fromOffset(0, 106), Size = UDim2.fromOffset(168, 42), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Text = "MACHINE: OFF", Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = TEXT, Parent = playPanel })
	corner(self.machineBtn, 9); stroke(self.machineBtn, Color3.fromRGB(255, 190, 80), 1.3)
	self.targetBtn = create("TextButton", { Position = UDim2.fromOffset(176, 106), Size = UDim2.fromOffset(168, 42), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Text = "SET TARGET: OFF", Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = TEXT, Parent = playPanel })
	corner(self.targetBtn, 9); stroke(self.targetBtn, GEM_COLOR, 1.3)

	spawnBtn.MouseButton1Click:Connect(function() self.remotes.Practice:FireServer("spawn") end)
	serveBtn.MouseButton1Click:Connect(function() self.remotes.Serve:FireServer() end)
	self.machineBtn.MouseButton1Click:Connect(function() self.remotes.Practice:FireServer("machine") end)
	self.targetBtn.MouseButton1Click:Connect(function() self.remotes.Practice:FireServer("setTarget") end)

	addLabel(playPanel, { Position = UDim2.fromOffset(0, 160), Size = UDim2.new(1, 0, 0, 20), Text = "Controls", TextSize = 13, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	addLabel(playPanel, { Position = UDim2.fromOffset(0, 180), Size = UDim2.new(1, 0, 0, 80), Text = "LMB  bump / spike\nQ    set / block\nCtrl dive\nF    special\nClick twice to serve", TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })

	-- ABILITIES panel.
	local abilitiesTitle = addLabel(skillsPanel, { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 26), Text = "UNIVERSAL ABILITIES", TextSize = 16, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	local abilitiesList = ""
	for i, name in ipairs(Config.Abilities) do
		abilitiesList = abilitiesList .. "• " .. name .. "\n"
	end
	addLabel(skillsPanel, { Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 220), Text = abilitiesList, TextSize = 14, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })

	-- SHOP panel.
	local shopTitle = addLabel(shopPanel, { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 26), Text = "STYLE SPINS", TextSize = 16, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	local stdBtn = create("TextButton", { Position = UDim2.fromOffset(0, 34), Size = UDim2.fromOffset(344, 48), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Text = "STANDARD SPIN — 100 Yen", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = TEXT, Parent = shopPanel })
	corner(stdBtn, 9); stroke(stdBtn, CASH_COLOR, 1.3)
	local luckyBtn = create("TextButton", { Position = UDim2.fromOffset(0, 90), Size = UDim2.fromOffset(344, 48), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Text = "LUCKY SPIN — 40 Gems", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = TEXT, Parent = shopPanel })
	corner(luckyBtn, 9); stroke(luckyBtn, GEM_COLOR, 1.3)
	self.spinResult = addLabel(shopPanel, { Position = UDim2.fromOffset(0, 146), Size = UDim2.new(1, 0, 0, 40), Text = "Spins unlock styles.\nDuplicates become XP.", TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })

	local codeBox = create("TextBox", { Position = UDim2.fromOffset(0, 200), Size = UDim2.fromOffset(240, 36), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, PlaceholderText = "Enter code...", PlaceholderColor3 = MUTED, Text = "", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = TEXT, ClearTextOnFocus = false, Parent = shopPanel })
	corner(codeBox, 8)
	local codeBtn = create("TextButton", { Position = UDim2.fromOffset(248, 200), Size = UDim2.fromOffset(96, 36), BackgroundColor3 = ACCENT, BorderSizePixel = 0, Text = "REDEEM", Font = Enum.Font.GothamBlack, TextSize = 13, TextColor3 = Color3.fromRGB(8, 14, 14), Parent = shopPanel })
	corner(codeBtn, 8)

	stdBtn.MouseButton1Click:Connect(function() self:spin("standard") end)
	luckyBtn.MouseButton1Click:Connect(function() self:spin("lucky") end)
	codeBtn.MouseButton1Click:Connect(function()
		local code = codeBox.Text
		if code and code ~= "" then
			local result = self.remotes.RedeemCode:InvokeServer(code)
			if type(result) == "string" then
				self:notify(result, result:match("Redeemed") and "good" or "bad")
			end
			codeBox.Text = ""
		end
	end)

	-- CAREER panel.
	local careerTitle = addLabel(careerPanel, { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 26), Text = "CAREER", TextSize = 16, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	self.careerLabel = addLabel(careerPanel, { Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 120), Text = "Wins 0 · Losses 0\nRank Bronze · 0 RP", TextSize = 15, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })

	-- SETTINGS panel.
	local settingsTitle = addLabel(settingsPanel, { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 26), Text = "SETTINGS", TextSize = 16, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Left })
	local settingsRows = { "Ultra Fast Mode", "Advanced Moves", "Spin Confirmations", "Receive Invites" }
	for i, name in ipairs(settingsRows) do
		local row = create("Frame", { Position = UDim2.fromOffset(0, 34 + (i - 1) * 42), Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = PANEL_BG2, BorderSizePixel = 0, Parent = settingsPanel })
		corner(row, 8)
		addLabel(row, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0.7, 0, 1, 0), Text = name, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left })
		addLabel(row, { Size = UDim2.new(1, -12, 1, 0), Text = "ON", TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = ACCENT })
	end
	addLabel(settingsPanel, { Position = UDim2.fromOffset(0, 220), Size = UDim2.new(1, 0, 0, 20), Text = "Volleyball Legends — v93.0.0", TextSize = 11, TextColor3 = MUTED })

	-- ---- Panel switching ----
	local panelFrames = {
		PLAY = playPanel,
		ABILITIES = skillsPanel,
		STYLES = stylesPanel,
		INVENTORY = invPanel,
		SHOP = shopPanel,
		CAREER = careerPanel,
		SETTINGS = settingsPanel,
	}
	local panelTitles = {
		PLAY = "PLAY",
		ABILITIES = "ABILITIES",
		STYLES = "STYLES",
		INVENTORY = "INVENTORY",
		SHOP = "SHOP",
		CAREER = "CAREER",
		SETTINGS = "SETTINGS",
	}

	local activeMenu = nil
	local function setPanel(name)
		activeMenu = name
		panel.Visible = (name ~= nil)
		scroll.Visible = (name == "STYLES" or name == "INVENTORY")

		if name then
			self.panelTitle.Text = panelTitles[name]
		end

		for key, frame in pairs(panelFrames) do
			frame.Visible = (key == name)
		end

		for key, btn in pairs(self.menuButtons) do
			btn.BackgroundColor3 = (key == name) and Color3.fromRGB(50, 60, 90) or Color3.fromRGB(28, 32, 48)
		end

		if name == "STYLES" then
			buildStyleRows("all")
		elseif name == "INVENTORY" then
			buildStyleRows("owned")
		end
	end
	self.setPanel = setPanel

	closeBtn.MouseButton1Click:Connect(function() setPanel(nil) end)
	for name, btn in pairs(self.menuButtons) do
		btn.MouseButton1Click:Connect(function()
			setPanel(activeMenu == name and nil or name)
		end)
	end

	-- ---- Practice overlay ----
	-- Hotbar (bottom-left).
	local hotbar = create("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -12),
		Size = UDim2.fromOffset(340, 48),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Parent = gui,
	})
	corner(hotbar, 10)
	stroke(hotbar, Color3.fromRGB(70, 80, 110), 1.2)
	local hotbarItems = { "BUMP", "SET (Q)", "DIVE (Ctrl)", "SPECIAL (F)" }
	for i, name in ipairs(hotbarItems) do
		addLabel(hotbar, {
			Position = UDim2.fromOffset(8 + (i - 1) * 82, 0),
			Size = UDim2.fromOffset(76, 48),
			Text = name,
			TextSize = 11,
			TextColor3 = MUTED,
		})
	end

	-- Feed text (center).
	self.feedLabel = create("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.42, 0),
		Size = UDim2.fromOffset(500, 60),
		BackgroundTransparency = 1,
		Text = "",
		Font = Enum.Font.GothamBlack,
		TextSize = 30,
		TextColor3 = ACCENT,
		TextStrokeTransparency = 0.2,
		Parent = gui,
	})

	-- Serve message (green, like the real game).
	self.serveMsg = create("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.34, 0),
		Size = UDim2.fromOffset(500, 40),
		BackgroundTransparency = 1,
		Text = "",
		Font = Enum.Font.GothamBlack,
		TextSize = 22,
		TextColor3 = Color3.fromRGB(120, 240, 170),
		TextStrokeTransparency = 0.2,
		Visible = false,
		Parent = gui,
	})

	-- ---- Toast container ----
	self.toastContainer = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -70),
		Size = UDim2.fromOffset(360, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = gui,
	})
	create("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Parent = self.toastContainer,
	})
	self._toastCount = 0

	-- ---- Remotes ----
	self.remotes = ReplicatedStorage:WaitForChild("Remotes", 30) or {}
	self.meta = nil
	self.practice = { ballState = "idle" }

	local function safeConnect(remote, fn)
		if remote and fn then
			remote.OnClientEvent:Connect(fn)
		end
	end

	safeConnect(self.remotes.MetaState, function(state)
		self:updateMeta(state)
	end)
	safeConnect(self.remotes.MatchState, function(state)
		self:updatePractice(state)
	end)
	safeConnect(self.remotes.Notify, function(text, kind)
		self:notify(text, kind)
	end)

	-- Reset timer to midnight.
	local now = os.time()
	local midnight = os.time({ year = os.date("*t", now).year, month = os.date("*t", now).month, day = os.date("*t", now).day }) + 86400
	self.dailyReset.Text = "Resets in " .. math.floor((midnight - now) / 3600) .. "h"

	return self
end

function Hud:_refreshStyleRows()
	if not self.meta then
		return
	end
	for id, row in pairs(self.styleRows) do
		local owned = self.meta.owned and self.meta.owned[id] == true
		if self.meta.equipped == id then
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

function Hud:equipStyle(styleId)
	local result = self.remotes.EquipStyle:InvokeServer(styleId)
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
	self.spinResult.Text = text
	self.spinResult.TextColor3 = Config.rarityColor(result.rarity)
	self:notify(text, result.isNew and "good" or "info")
end

function Hud:updateMeta(state)
	self.meta = state
	if not state then
		return
	end
	self.yenLabel.Text = "Yen: " .. Util.formatCash(state.yen)
	self.levelLabel.Text = "Level " .. state.level
	self.careerLabel.Text = "Wins " .. state.wins .. " · Losses " .. state.losses
		.. "\nRank " .. state.rankName .. " · " .. Util.formatNumber(state.rp) .. " RP"
	self:_refreshStyleRows()
end

function Hud:updatePractice(state)
	if not state then
		return
	end
	self.practice = state

	self.machineBtn.Text = state.machine and "MACHINE: ON" or "MACHINE: OFF"
	self.machineBtn.BackgroundColor3 = state.machine and Color3.fromRGB(60, 46, 24) or PANEL_BG2
	self.targetBtn.Text = state.setTarget and "SET TARGET: ON" or "SET TARGET: OFF"
	self.targetBtn.BackgroundColor3 = state.setTarget and Color3.fromRGB(24, 40, 60) or PANEL_BG2

	self.feedLabel.Text = state.feed or ""

	if state.ballState == "tossed" then
		self.serveMsg.Text = "Click to serve!"
		self.serveMsg.Visible = true
	elseif state.ballState == "idle" then
		self.serveMsg.Text = "Click to toss & serve"
		self.serveMsg.Visible = true
	else
		self.serveMsg.Visible = false
	end
end

function Hud:notify(text, kind)
	if not self.toastContainer then
		return
	end
	local colors = {
		good = Color3.fromRGB(96, 240, 170),
		bad = Color3.fromRGB(255, 110, 110),
		info = Color3.fromRGB(160, 190, 255),
	}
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
	addLabel(toast, {
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = "  " .. text .. "  ",
		TextSize = 15,
		TextColor3 = color,
	})

	task.delay(3, function()
		if toast and toast.Parent then
			toast:Destroy()
		end
	end)
end

return Hud
