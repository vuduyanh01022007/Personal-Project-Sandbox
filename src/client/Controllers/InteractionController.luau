--!strict
-- Turns plot ProximityPrompts into server intents. The server remains the
-- authority on plot ownership, seed ownership, growth stage, and harvests.
-- Also owns two purely local previews: the proximity plot inspection card and
-- the tier-3 brass watering-can AoE ring.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))
local ToolsConfig = require(Config:WaitForChild("ToolsConfig"))

local UIController = require(script.Parent.UIController)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local started = false
local InteractionController = {}

local CREAM = Color3.fromRGB(247, 241, 228)
local CHARCOAL = Color3.fromRGB(58, 56, 50)
local SAGE = Color3.fromRGB(121, 150, 112)
local SAGE_DARK = Color3.fromRGB(82, 107, 76)
local MUTED = Color3.fromRGB(132, 124, 110)
local GOLD = Color3.fromRGB(195, 158, 72)
local MUTATION = Color3.fromRGB(176, 108, 214)
local SAND = Color3.fromRGB(232, 220, 199)
local RING_COLOR = Color3.fromRGB(150, 198, 212)
local RING_INNER = Color3.fromRGB(112, 160, 176)

type InspectCard = {
	Billboard: BillboardGui,
	Frame: Frame,
	Stroke: UIStroke,
	Title: TextLabel,
	Status: TextLabel,
	Water: TextLabel,
	Mutated: Frame,
	MutatedLabel: TextLabel,
	MutatedShown: boolean,
}

local inspectCard: InspectCard? = nil
local inspectToken = 0
local inspectShown = false
local inspectThrottle = 0
local ringThrottle = 0
local ringOuter: Part? = nil
local ringInner: Part? = nil

local function formatClock(seconds: number): string
	local total = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", math.floor(total / 60), total % 60)
end

local function formatDuration(seconds: number): string
	local total = math.max(0, math.ceil(seconds))
	if total <= 0 then
		return "a moment"
	end
	if total < 60 then
		return `{total}s`
	end
	local minutes = math.floor(total / 60)
	local rest = total % 60
	if rest == 0 then
		return `{minutes}m`
	end
	return `{minutes}m {rest}s`
end

local function ensureInspectCard(): InspectCard
	local existing = inspectCard
	if existing then
		return existing
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "PlotInspectCard"
	billboard.Size = UDim2.fromOffset(208, 64)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 28
	billboard.LightInfluence = 0
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0)
	billboard.Enabled = true
	billboard.Parent = playerGui

	local frame = Instance.new("Frame")
	frame.Name = "Card"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = CREAM
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = SAND
	stroke.Thickness = 1
	stroke.Transparency = 1
	stroke.Parent = frame

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, -20, 0, 16)
	title.Position = UDim2.fromOffset(10, 6)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 12
	title.TextColor3 = CHARCOAL
	title.TextTransparency = 1
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = "Crop"
	title.Parent = frame

	local status = Instance.new("TextLabel")
	status.BackgroundTransparency = 1
	status.Size = UDim2.new(1, -20, 0, 16)
	status.Position = UDim2.fromOffset(10, 25)
	status.Font = Enum.Font.GothamBold
	status.TextSize = 11
	status.TextColor3 = SAGE_DARK
	status.TextTransparency = 1
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextTruncate = Enum.TextTruncate.AtEnd
	status.Text = "Growing"
	status.Parent = frame

	local water = Instance.new("TextLabel")
	water.BackgroundTransparency = 1
	water.Size = UDim2.new(1, -20, 0, 14)
	water.Position = UDim2.fromOffset(10, 43)
	water.Font = Enum.Font.Gotham
	water.TextSize = 10
	water.TextColor3 = MUTED
	water.TextTransparency = 1
	water.TextXAlignment = Enum.TextXAlignment.Left
	water.Text = "Watered"
	water.Parent = frame

	local mutated = Instance.new("Frame")
	mutated.Size = UDim2.fromOffset(64, 16)
	mutated.Position = UDim2.new(1, -72, 0, 6)
	mutated.BackgroundColor3 = MUTATION
	mutated.BackgroundTransparency = 1
	mutated.BorderSizePixel = 0
	mutated.Visible = false
	mutated.Parent = frame

	local mutatedCorner = Instance.new("UICorner")
	mutatedCorner.CornerRadius = UDim.new(0, 8)
	mutatedCorner.Parent = mutated

	local mutatedLabel = Instance.new("TextLabel")
	mutatedLabel.BackgroundTransparency = 1
	mutatedLabel.Size = UDim2.fromScale(1, 1)
	mutatedLabel.Font = Enum.Font.GothamBold
	mutatedLabel.TextSize = 8
	mutatedLabel.TextColor3 = CREAM
	mutatedLabel.TextTransparency = 1
	mutatedLabel.Text = "MUTATED 2.5×"
	mutatedLabel.Parent = mutated

	local card: InspectCard = {
		Billboard = billboard,
		Frame = frame,
		Stroke = stroke,
		Title = title,
		Status = status,
		Water = water,
		Mutated = mutated,
		MutatedLabel = mutatedLabel,
		MutatedShown = false,
	}
	inspectCard = card
	return card
end

local function tweenInspect(card: InspectCard, visible: boolean)
	local info = TweenInfo.new(if visible then 0.18 else 0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(card.Frame, info, { BackgroundTransparency = if visible then 0.04 else 1 }):Play()
	TweenService:Create(card.Stroke, info, { Transparency = if visible then 0.08 else 1 }):Play()
	for _, label in { card.Title, card.Status, card.Water } do
		TweenService:Create(label, info, { TextTransparency = if visible then 0 else 1 }):Play()
	end
	local showMutated = visible and card.MutatedShown
	TweenService:Create(card.Mutated, info, { BackgroundTransparency = if showMutated then 0.05 else 1 }):Play()
	TweenService:Create(card.MutatedLabel, info, { TextTransparency = if showMutated then 0 else 1 }):Play()
end

local function hideInspectCard()
	local card = inspectCard
	if not card or not inspectShown then
		return
	end
	inspectShown = false
	inspectToken += 1
	local token = inspectToken
	tweenInspect(card, false)
	task.delay(0.12, function()
		if inspectToken == token then
			card.Billboard.Enabled = false
		end
	end)
end

local function rootPosition(): Vector3?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function nearestPlot(maxDistance: number, requireOccupied: boolean): BasePart?
	local origin = rootPosition()
	if not origin then
		return nil
	end
	local best: BasePart? = nil
	local bestDistance = maxDistance + 0.001
	for _, instance in CollectionService:GetTagged("FarmPlot") do
		if instance:IsA("BasePart") then
			local plotId = instance:GetAttribute("PlotId")
			if typeof(plotId) == "string" then
				local plot = UIController.getPlot(plotId)
				local eligible = if requireOccupied then plot ~= nil and plot.Stage ~= "Empty" else plot ~= nil
				if eligible then
					local distance = (instance.Position - origin).Magnitude
					if distance <= maxDistance and distance < bestDistance then
						best = instance
						bestDistance = distance
					end
				end
			end
		end
	end
	return best
end

local function refreshInspectCard()
	if UIController.isModalOpen() or UIController.isBuildMode() then
		hideInspectCard()
		return
	end
	local plotPart = nearestPlot(10, true)
	if not plotPart then
		hideInspectCard()
		return
	end
	local plotId = plotPart:GetAttribute("PlotId")
	if typeof(plotId) ~= "string" then
		hideInspectCard()
		return
	end
	local plot = UIController.getPlot(plotId)
	if not plot or plot.Stage == "Empty" then
		hideInspectCard()
		return
	end

	local card = ensureInspectCard()
	local wasHidden = not inspectShown
	card.Billboard.Enabled = true
	card.Billboard.Adornee = plotPart
	inspectShown = true

	local crop = if plot.CropId then ItemsConfig.get(plot.CropId) else nil
	if not crop and plot.SeedId then
		crop = ItemsConfig.get(plot.SeedId)
	end
	card.Title.Text = if crop then crop.DisplayName else "Growing Plot"
	local mutated = plot.IsMutated == true
	card.Mutated.Visible = mutated
	if mutated ~= card.MutatedShown then
		card.MutatedShown = mutated
		local info = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(card.Mutated, info, { BackgroundTransparency = if mutated then 0.05 else 1 }):Play()
		TweenService:Create(card.MutatedLabel, info, { TextTransparency = if mutated then 0 else 1 }):Play()
	end

	if plot.Stage == "Mature" then
		card.Status.Text = "Ready to Harvest!"
		card.Status.TextColor3 = GOLD
	else
		local remaining = if plot.MatureAt then math.max(0, plot.MatureAt - os.time()) else plot.RemainingSeconds
		card.Status.Text = `Growing • {formatClock(remaining)}`
		card.Status.TextColor3 = SAGE_DARK
	end

	if plot.IsWatered then
		card.Water.Text = "● Watered"
		card.Water.TextColor3 = SAGE
	else
		card.Water.Text = "● Needs Water"
		card.Water.TextColor3 = MUTED
	end

	if wasHidden then
		inspectToken += 1
		tweenInspect(card, true)
	end
end

local function ensureRing()
	if ringOuter and ringOuter.Parent and ringInner and ringInner.Parent then
		return
	end
	local folder = Workspace:FindFirstChild("SaltpineToolFx")
	if not folder or not folder:IsA("Folder") then
		local created = Instance.new("Folder")
		created.Name = "SaltpineToolFx"
		created.Parent = Workspace
		folder = created
	end
	local parent = folder :: Folder

	local outer = Instance.new("Part")
	outer.Name = "BrassCanRing"
	outer.Anchored = true
	outer.CanCollide = false
	outer.CanTouch = false
	outer.CanQuery = false
	outer.CastShadow = false
	outer.Material = Enum.Material.Neon
	outer.Color = RING_COLOR
	outer.Transparency = 1
	outer.Shape = Enum.PartType.Cylinder
	outer.Parent = parent
	ringOuter = outer

	local inner = Instance.new("Part")
	inner.Name = "BrassCanRingInner"
	inner.Anchored = true
	inner.CanCollide = false
	inner.CanTouch = false
	inner.CanQuery = false
	inner.CastShadow = false
	inner.Material = Enum.Material.Neon
	inner.Color = RING_INNER
	inner.Transparency = 1
	inner.Shape = Enum.PartType.Cylinder
	inner.Parent = parent
	ringInner = inner
end

local function hideRing()
	if ringOuter then
		ringOuter.Transparency = 1
	end
	if ringInner then
		ringInner.Transparency = 1
	end
end

local function refreshBrassRing()
	if UIController.isModalOpen() or UIController.isBuildMode() then
		hideRing()
		return
	end
	local selectedId = UIController.getSelectedItemId()
	local item = if selectedId then ItemsConfig.get(selectedId) else nil
	if not item or item.ToolKind ~= "WateringCan" or UIController.getToolTier("WateringCan") < 3 then
		hideRing()
		return
	end
	local plotPart = nearestPlot(18, false)
	if not plotPart then
		hideRing()
		return
	end
	ensureRing()
	local outer = ringOuter
	local inner = ringInner
	if not outer or not inner then
		return
	end
	local tierDef = ToolsConfig.getTier("WateringCan", 3)
	local rawRadius = if tierDef then tierDef.WaterRadius else nil
	local radius = if rawRadius and rawRadius > 0 then rawRadius else 13
	local center = plotPart.Position
	outer.Size = Vector3.new(0.06, radius * 2, radius * 2)
	outer.CFrame = CFrame.new(center + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
	outer.Transparency = 0.72
	inner.Size = Vector3.new(0.05, radius * 1.1, radius * 1.1)
	inner.CFrame = CFrame.new(center + Vector3.new(0, 0.13, 0)) * CFrame.Angles(0, 0, math.rad(90))
	inner.Transparency = 0.86
end

local function selectedItem(): Types.ItemDef?
	local selectedId = UIController.getSelectedItemId()
	if not selectedId then
		return nil
	end
	return ItemsConfig.get(selectedId)
end

local function handlePlotPrompt(prompt: ProximityPrompt)
	if UIController.isModalOpen() or UIController.isBuildMode() then
		return
	end

	local plotPart = prompt.Parent
	if not plotPart or not plotPart:IsA("BasePart") then
		return
	end

	-- Phase 3: forage nodes are collected through the server-authoritative
	-- ForageRequest remote. The server owns the rolled item and respawn timer.
	local nodeModel = plotPart.Parent
	if nodeModel and nodeModel:IsA("Model") and CollectionService:HasTag(nodeModel, "ForageNode") then
		if nodeModel:GetAttribute("Available") == false then
			return
		end
		local nodeId = nodeModel:GetAttribute("NodeId")
		if typeof(nodeId) == "string" and nodeId ~= "" then
			Net.fireServer(Net.Events.ForageRequest, nodeId)
		end
		return
	end

	if not CollectionService:HasTag(plotPart, "FarmPlot") then
		return
	end

	local plotId = plotPart:GetAttribute("PlotId")
	if typeof(plotId) ~= "string" or plotId == "" then
		return
	end

	local plot = UIController.getPlot(plotId)
	local item = selectedItem()

	if plot and plot.Stage == "Mature" then
		Net.fireServer(Net.Events.HarvestRequest, plotId)
		return
	end

	if not plot or plot.Stage == "Empty" then
		if item and item.Category == "Seed" then
			Net.fireServer(Net.Events.PlantRequest, plotId, item.Id)
		else
			UIController.toast("Select a seed in your satchel, then tend the plot.", "info")
		end
		return
	end

	if not plot.IsWatered then
		if item and item.ToolKind == "WateringCan" then
			Net.fireServer(Net.Events.WaterRequest, plotId, item.Id)
		else
			UIController.toast("Select your watering can to water this crop.", "info")
		end
		return
	end

	local remaining = if plot.MatureAt then math.max(0, plot.MatureAt - os.time()) else plot.RemainingSeconds
	UIController.toast(`Still growing — ready in about {formatDuration(math.ceil(remaining))}.`, "info")
end

function InteractionController.start()
	if started then
		return
	end
	started = true

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, triggeredBy: Player)
		if triggeredBy ~= player then
			return
		end
		handlePlotPrompt(prompt)
	end)

	-- Local-only previews, throttled: the card at 5 Hz and the ring at 10 Hz.
	RunService.Heartbeat:Connect(function(dt: number)
		inspectThrottle += dt
		if inspectThrottle >= 0.2 then
			inspectThrottle = 0
			refreshInspectCard()
		end
		ringThrottle += dt
		if ringThrottle >= 0.1 then
			ringThrottle = 0
			refreshBrassRing()
		end
	end)
end

return InteractionController
