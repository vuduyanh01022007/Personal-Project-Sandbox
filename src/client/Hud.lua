--!nolint
-- Client HUD: lobby (currency, styles, spins, codes) and match overlay.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local Hud = {}
Hud.__index = Hud

local PANEL_BG = Color3.fromRGB(14, 16, 26)
local ACCENT = Color3.fromRGB(96, 240, 210)
local CASH_COLOR = Color3.fromRGB(120, 240, 170)
local GEM_COLOR = Color3.fromRGB(120, 190, 255)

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

	-- ---- Top-left status card ----
	local card = create("Frame", {
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(250, 108),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Parent = gui,
	})
	corner(card, 12)
	stroke(card, Color3.fromRGB(90, 100, 130), 1.5)

	create("TextLabel", {
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.fromOffset(220, 18),
		BackgroundTransparency = 1,
		Text = Config.GameName,
		Font = Enum.Font.GothamBlack,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.new(1, 1, 1),
		Parent = card,
	})

	local yenLabel = create("TextLabel", {
		Position = UDim2.fromOffset(14, 30),
		Size = UDim2.fromOffset(220, 24),
		BackgroundTransparency = 1,
		Text = "Yen: $0",
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = CASH_COLOR,
		Parent = card,
	})
	self.yenLabel = yenLabel

	local gemLabel = create("TextLabel", {
		Position = UDim2.fromOffset(14, 56),
		Size = UDim2.fromOffset(220, 20),
		BackgroundTransparency = 1,
		Text = "Gems: 0",
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = GEM_COLOR,
		Parent = card,
	})
	self.gemLabel = gemLabel

	local rankLabel = create("TextLabel", {
		Position = UDim2.fromOffset(14, 78),
		Size = UDim2.fromOffset(220, 18),
		BackgroundTransparency = 1,
		Text = "Level 1 · Bronze · 0 RP",
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(170, 178, 200),
		Parent = card,
	})
	self.rankLabel = rankLabel

	-- ---- Menu buttons ----
	local buttons = {}
	local buttonDefs = { "PLAY", "STYLES", "SPINS", "CODES" }
	for i, name in ipairs(buttonDefs) do
		local btn = create("TextButton", {
			Position = UDim2.fromOffset(16 + (i - 1) * 63, 132),
			Size = UDim2.fromOffset(58, 34),
			BackgroundColor3 = Color3.fromRGB(30, 34, 52),
			BackgroundTransparency = 0.05,
			BorderSizePixel = 0,
			Text = name,
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			TextColor3 = Color3.new(1, 1, 1),
			Parent = gui,
		})
		corner(btn, 8)
		stroke(btn, Color3.fromRGB(70, 80, 110), 1.2)
		buttons[name] = btn
	end
	self.buttons = buttons

	-- ---- Panels ----
	local panel = create("Frame", {
		Position = UDim2.fromOffset(16, 174),
		Size = UDim2.fromOffset(340, 420),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})
	corner(panel, 12)
	stroke(panel, ACCENT, 1.5)
	self.panel = panel

	local panelTitle = create("TextLabel", {
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.fromOffset(300, 22),
		BackgroundTransparency = 1,
		Text = "",
		Font = Enum.Font.GothamBlack,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.new(1, 1, 1),
		Parent = panel,
	})
	self.panelTitle = panelTitle

	local scroll = create("ScrollingFrame", {
		Position = UDim2.fromOffset(8, 38),
		Size = UDim2.new(1, -16, 1, -46),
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

	-- Style rows (built lazily).
	self.styleRows = {}

	local function clearScroll()
		for _, child in ipairs(scroll:GetChildren()) do
			if child:IsA("TextLabel") or child:IsA("Frame") or child:IsA("TextButton") then
				child:Destroy()
			end
		end
	end

	local function buildStyles()
		clearScroll()
		self.styleRows = {}
		local order = 0
		for _, style in ipairs(Config.Styles) do
			order = order + 1
			local row = create("TextButton", {
				Size = UDim2.new(1, 0, 0, 32),
				BackgroundColor3 = Color3.fromRGB(22, 25, 38),
				BackgroundTransparency = 0.05,
				BorderSizePixel = 0,
				Text = "",
				LayoutOrder = order,
				Parent = scroll,
			})
			corner(row, 7)

			local nameLabel = create("TextLabel", {
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.new(0.6, 0, 1, 0),
				BackgroundTransparency = 1,
				Text = style.name,
				Font = Enum.Font.GothamBold,
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = Config.rarityColor(style.rarity),
				Parent = row,
			})

			local statusLabel = create("TextLabel", {
				Size = UDim2.new(1, -10, 1, 0),
				BackgroundTransparency = 1,
				Text = "LOCKED",
				Font = Enum.Font.GothamBold,
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = Color3.fromRGB(170, 178, 200),
				Parent = row,
			})

			row.MouseButton1Click:Connect(function()
				self:equipStyle(style.id)
			end)

			self.styleRows[style.id] = { row = row, nameLabel = nameLabel, statusLabel = statusLabel }
		end
	end

	buildStyles()

	-- Spins view.
	local spinView = create("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
		Parent = panel,
	})
	self.spinView = spinView

	local standardBtn = create("TextButton", {
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(316, 60),
		BackgroundColor3 = Color3.fromRGB(24, 28, 44),
		BorderSizePixel = 0,
		Text = "STANDARD SPIN — 100 Yen\nCommon 58% · Rare 30% · Legendary+",
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1),
		Parent = spinView,
	})
	corner(standardBtn, 10)
	stroke(standardBtn, CASH_COLOR, 1.5)

	local luckyBtn = create("TextButton", {
		Position = UDim2.fromOffset(12, 82),
		Size = UDim2.fromOffset(316, 60),
		BackgroundColor3 = Color3.fromRGB(24, 28, 44),
		BorderSizePixel = 0,
		Text = "LUCKY SPIN — 40 Gems\nRare 40% · Legendary 20% · Godly 12%",
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1),
		Parent = spinView,
	})
	corner(luckyBtn, 10)
	stroke(luckyBtn, GEM_COLOR, 1.5)

	local spinResult = create("TextLabel", {
		Position = UDim2.fromOffset(12, 156),
		Size = UDim2.fromOffset(316, 60),
		BackgroundTransparency = 1,
		Text = "Spin to unlock new styles.\nDuplicates convert to XP.",
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = Color3.fromRGB(170, 178, 200),
		TextWrapped = true,
		Parent = spinView,
	})
	self.spinResult = spinResult

	standardBtn.MouseButton1Click:Connect(function()
		self:spin("standard")
	end)
	luckyBtn.MouseButton1Click:Connect(function()
		self:spin("lucky")
	end)

	-- Codes view.
	local codeView = create("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
		Parent = panel,
	})
	self.codeView = codeView

	local codeBox = create("TextBox", {
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(230, 36),
		BackgroundColor3 = Color3.fromRGB(24, 27, 40),
		BorderSizePixel = 0,
		PlaceholderText = "Enter code...",
		PlaceholderColor3 = Color3.fromRGB(140, 148, 170),
		Text = "",
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = Color3.new(1, 1, 1),
		ClearTextOnFocus = false,
		Parent = codeView,
	})
	corner(codeBox, 8)
	self.codeBox = codeBox

	local codeBtn = create("TextButton", {
		Position = UDim2.fromOffset(248, 12),
		Size = UDim2.fromOffset(80, 36),
		BackgroundColor3 = ACCENT,
		BorderSizePixel = 0,
		Text = "REDEEM",
		Font = Enum.Font.GothamBlack,
		TextSize = 14,
		TextColor3 = Color3.fromRGB(8, 14, 14),
		Parent = codeView,
	})
	corner(codeBtn, 8)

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

	local codesHint = create("TextLabel", {
		Position = UDim2.fromOffset(12, 60),
		Size = UDim2.fromOffset(316, 40),
		BackgroundTransparency = 1,
		Text = "Codes: LEGEND · VOLLEYBALL · SPIKE\nAKARI · RAINBOW · SETTER · ACE",
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = Color3.fromRGB(160, 168, 190),
		TextWrapped = true,
		Parent = codeView,
	})

	-- ---- Match overlay ----
	self.matchOverlay = create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})

	-- Scoreboard.
	local scoreboard = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(300, 56),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Parent = self.matchOverlay,
	})
	corner(scoreboard, 10)
	stroke(scoreboard, Color3.fromRGB(90, 100, 130), 1.5)

	self.scoreLabel = create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "YOU 0 — 0 RIVALS",
		Font = Enum.Font.GothamBlack,
		TextSize = 26,
		TextColor3 = Color3.new(1, 1, 1),
		Parent = scoreboard,
	})

	-- Feed text (point announcements).
	self.feedLabel = create("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.4, 0),
		Size = UDim2.fromOffset(400, 60),
		BackgroundTransparency = 1,
		Text = "",
		Font = Enum.Font.GothamBlack,
		TextSize = 32,
		TextColor3 = ACCENT,
		TextStrokeTransparency = 0.2,
		Parent = self.matchOverlay,
	})

	-- Serve meter.
	local serveMeter = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -60),
		Size = UDim2.fromOffset(320, 50),
		BackgroundColor3 = PANEL_BG,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Visible = false,
		Parent = self.matchOverlay,
	})
	corner(serveMeter, 8)
	stroke(serveMeter, ACCENT, 1.5)
	self.serveMeter = serveMeter

	create("TextLabel", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		Text = "SERVE",
		Font = Enum.Font.GothamBlack,
		TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1),
		Parent = serveMeter,
	})

	local serveTrack = create("Frame", {
		Position = UDim2.fromOffset(8, 22),
		Size = UDim2.fromOffset(304, 18),
		BackgroundColor3 = Color3.fromRGB(25, 28, 40),
		BorderSizePixel = 0,
		Parent = serveMeter,
	})
	corner(serveTrack, 4)
	self.serveFill = create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = ACCENT,
		BorderSizePixel = 0,
		Parent = serveTrack,
	})
	corner(self.serveFill, 4)

	-- Special button.
	self.specialBtn = create("TextButton", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.fromOffset(110, 50),
		BackgroundColor3 = Color3.fromRGB(40, 30, 60),
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Text = "SPECIAL [F]",
		Font = Enum.Font.GothamBlack,
		TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1),
		Parent = self.matchOverlay,
	})
	corner(self.specialBtn, 10)
	stroke(self.specialBtn, Color3.fromRGB(180, 120, 255), 1.5)

	-- Result overlay.
	self.resultOverlay = create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})
	local resultPanel = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.fromOffset(320, 220),
		BackgroundColor3 = PANEL_BG,
		BorderSizePixel = 0,
		Parent = self.resultOverlay,
	})
	corner(resultPanel, 14)
	stroke(resultPanel, ACCENT, 1.5)

	self.resultTitle = create("TextLabel", {
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		Text = "VICTORY",
		Font = Enum.Font.GothamBlack,
		TextSize = 32,
		TextColor3 = ACCENT,
		Parent = resultPanel,
	})
	self.resultScore = create("TextLabel", {
		Position = UDim2.fromOffset(0, 60),
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		Text = "15 - 12",
		Font = Enum.Font.GothamBold,
		TextSize = 22,
		TextColor3 = Color3.new(1, 1, 1),
		Parent = resultPanel,
	})
	self.resultRewards = create("TextLabel", {
		Position = UDim2.fromOffset(0, 96),
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		Text = "",
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = CASH_COLOR,
		TextWrapped = true,
		Parent = resultPanel,
	})
	local closeResult = create("TextButton", {
		Position = UDim2.fromOffset(80, 156),
		Size = UDim2.fromOffset(160, 40),
		BackgroundColor3 = ACCENT,
		BorderSizePixel = 0,
		Text = "BACK TO LOBBY",
		Font = Enum.Font.GothamBlack,
		TextSize = 14,
		TextColor3 = Color3.fromRGB(8, 14, 14),
		Parent = resultPanel,
	})
	corner(closeResult, 8)
	closeResult.MouseButton1Click:Connect(function()
		self.resultOverlay.Visible = false
	end)

	-- ---- Toast container ----
	self.toastContainer = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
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

	-- ---- Panel state ----
	local activePanel = nil
	local function setPanel(name)
		activePanel = name
		local title = name
		if name == "STYLES" then
			title = "THE ROSTER"
		elseif name == "SPINS" then
			title = "STYLE SPINS"
		elseif name == "CODES" then
			title = "REDEEM CODES"
		end
		panel.Visible = (name ~= nil and name ~= "PLAY")
		self.panelTitle.Text = title

		scroll.Visible = (name == "STYLES")
		spinView.Visible = (name == "SPINS")
		codeView.Visible = (name == "CODES")
	end
	self.setPanel = setPanel

	buttons.PLAY.MouseButton1Click:Connect(function()
		self.remotes.StartMatch:FireServer()
	end)
	buttons.STYLES.MouseButton1Click:Connect(function()
		setPanel(activePanel == "STYLES" and nil or "STYLES")
	end)
	buttons.SPINS.MouseButton1Click:Connect(function()
		setPanel(activePanel == "SPINS" and nil or "SPINS")
	end)
	buttons.CODES.MouseButton1Click:Connect(function()
		setPanel(activePanel == "CODES" and nil or "CODES")
	end)

	-- ---- Remotes ----
	self.remotes = ReplicatedStorage:WaitForChild("Remotes", 30) or {}
	self.meta = nil

	local function safeConnect(remote, fn)
		if remote and fn then
			remote.OnClientEvent:Connect(fn)
		end
	end

	safeConnect(self.remotes.MetaState, function(state)
		self:updateMeta(state)
	end)
	safeConnect(self.remotes.MatchState, function(state)
		self:updateMatch(state)
	end)
	safeConnect(self.remotes.Notify, function(text, kind)
		self:notify(text, kind)
	end)

	return self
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
	self.gemLabel.Text = "Gems: " .. Util.formatNumber(state.gems)
	self.rankLabel.Text = "Level " .. state.level .. " · " .. state.rankName .. " · " .. Util.formatNumber(state.rp) .. " RP"

	if self.styleRows then
		for id, row in pairs(self.styleRows) do
			local owned = state.owned and state.owned[id] == true
			if state.equipped == id then
				row.statusLabel.Text = "EQUIPPED"
				row.statusLabel.TextColor3 = Color3.fromRGB(96, 240, 210)
			elseif owned then
				row.statusLabel.Text = "OWNED"
				row.statusLabel.TextColor3 = Color3.fromRGB(120, 240, 170)
			else
				row.statusLabel.Text = "LOCKED"
				row.statusLabel.TextColor3 = Color3.fromRGB(170, 178, 200)
			end
		end
	end
end

function Hud:updateMatch(state)
	if not state then
		return
	end

	local inMatch = state.active or state.over
	self.matchOverlay.Visible = inMatch

	if state.active then
		self.resultOverlay.Visible = false
		self.scoreLabel.Text = "YOU " .. tostring(state.scoreA) .. " — " .. tostring(state.scoreB) .. " RIVALS"
		self.feedLabel.Text = state.feed or ""

		local serving = state.servePhase
		self.serveMeter.Visible = serving
		if serving then
			if state.yourServe then
				self.serveFill.Size = UDim2.fromScale(state.serveCharge or 0, 1)
				self.serveMeter.Visible = true
			else
				self.serveMeter.Visible = false
			end
		end

		self.specialBtn.Text = state.specialReady and "SPECIAL [F]" or "SPECIAL..."
	elseif state.over and state.result then
		local r = state.result
		self.resultOverlay.Visible = true
		self.resultTitle.Text = r.won and "VICTORY" or "DEFEAT"
		self.resultTitle.TextColor3 = r.won and Color3.fromRGB(120, 240, 170) or Color3.fromRGB(255, 110, 110)
		self.resultScore.Text = tostring(r.scoreA) .. " — " .. tostring(r.scoreB)
		local rewards = state.rewards
		if rewards then
			self.resultRewards.Text = "+" .. Util.formatCash(rewards.yen) .. " yen · +" .. Util.formatNumber(rewards.xp) .. " XP · " .. (rewards.rp >= 0 and "+" or "") .. tostring(rewards.rp) .. " RP"
		else
			self.resultRewards.Text = ""
		end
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
	create("TextLabel", {
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Text = "  " .. text .. "  ",
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = color,
		Parent = toast,
	})

	task.delay(3, function()
		if toast and toast.Parent then
			toast:Destroy()
		end
	end)
end

return Hud
