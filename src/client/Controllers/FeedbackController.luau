--!strict
-- Phase 6 world feedback renderer. The server broadcasts valued actions as
-- { Position, Kind, Label, ColorHex? }; this controller draws a small floating
-- label, a matching particle puff, and (on High quality) tiny motion flourishes
-- for newly rendered furniture, mature crops, and breeze sway.
-- It never requires UIController, so it cannot create a require cycle.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local SettingsController = require(script.Parent.SettingsController)
local SoundController = require(script.Parent.SoundController)

local POPUP_LIMIT = 12
local BURST_LIMIT = 8
local SWAY_LIMIT = 24
local SWAY_RADIUS = 75
local SWAY_INTERVAL = 0.07
local SWAY_REFRESH = 3

local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local CREAM_GOLD = Color3.fromRGB(247, 226, 168)

type Popup = {
	Part: Part,
	Label: TextLabel,
	Stroke: UIStroke,
	Token: number,
	Active: boolean,
	Tweens: { Tween },
}

type Burst = {
	Part: Part,
	Emitter: ParticleEmitter,
	BusyUntil: number,
}

type SwayPart = {
	Part: BasePart,
	Base: CFrame,
	Applied: CFrame,
	Phase: number,
}

type BurstStyle = {
	Color: Color3,
	Size: NumberRange,
	Speed: NumberRange,
	Lifetime: NumberRange,
	Spread: Vector2,
	Acceleration: Vector3,
	Texture: string,
	Count: number,
}

local FeedbackController = {}

local started = false
local graphicsQuality: "High" | "Lite" = "High"

local popups: { Popup } = {}
local popupCursor = 0
local bursts: { Burst } = {}
local burstCursor = 0

local swayParts: { SwayPart } = {}
local lastSwayRefresh = 0
local lastSwayApply = 0

local popTokens: { [Model]: number } = {}
local seenFurniture: { [string]: boolean } = {}
local furnitureSeeded = false
local plotStages: { [string]: string } = {}

local function ensureFolder(name: string): Folder
	local existing = Workspace:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = name
	created.Parent = Workspace
	return created
end

local function parseColor(raw: any): Color3
	if typeof(raw) ~= "string" then
		return CREAM_GOLD
	end
	local hex = (raw :: string):gsub("#", "")
	if #hex == 6 and hex:match("^%x+$") then
		local r = tonumber(hex:sub(1, 2), 16)
		local g = tonumber(hex:sub(3, 4), 16)
		local b = tonumber(hex:sub(5, 6), 16)
		if r and g and b then
			return Color3.fromRGB(r, g, b)
		end
	end
	return CREAM_GOLD
end

local function cancelTweens(popup: Popup)
	for _, tween in popup.Tweens do
		pcall(function()
			tween:Cancel()
		end)
	end
	table.clear(popup.Tweens)
end

local function nextPopup(): Popup
	if #popups < POPUP_LIMIT then
		local anchorPart = Instance.new("Part")
		anchorPart.Name = "FeedbackAnchor"
		anchorPart.Size = Vector3.new(0.2, 0.2, 0.2)
		anchorPart.Transparency = 1
		anchorPart.Anchored = true
		anchorPart.CanCollide = false
		anchorPart.CanTouch = false
		anchorPart.CanQuery = false
		anchorPart.CastShadow = false
		anchorPart.Parent = ensureFolder("SaltpineFeedback")

		local billboard = Instance.new("BillboardGui")
		billboard.Name = "FeedbackPopup"
		billboard.Size = UDim2.fromOffset(190, 34)
		billboard.AlwaysOnTop = true
		billboard.MaxDistance = 80
		billboard.LightInfluence = 0
		billboard.Adornee = anchorPart
		billboard.Parent = anchorPart

		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.GothamBold
		label.Text = ""
		label.TextColor3 = CREAM_GOLD
		label.TextSize = 15
		label.TextScaled = true
		label.TextWrapped = false
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.Parent = billboard

		local constraint = Instance.new("UITextSizeConstraint")
		constraint.MinTextSize = 10
		constraint.MaxTextSize = 16
		constraint.Parent = label

		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = Color3.fromRGB(46, 42, 36)
		stroke.Transparency = 0
		stroke.Parent = label

		local popup: Popup = {
			Part = anchorPart,
			Label = label,
			Stroke = stroke,
			Token = 0,
			Active = false,
			Tweens = {},
		}
		table.insert(popups, popup)
		return popup
	end

	for _, popup in popups do
		if not popup.Active then
			return popup
		end
	end
	popupCursor = (popupCursor % #popups) + 1
	return popups[popupCursor]
end

local function showPopup(position: Vector3, text: string, color: Color3)
	local popup = nextPopup()
	popup.Token += 1
	local token = popup.Token
	popup.Active = true
	cancelTweens(popup)

	local start = CFrame.new(position + Vector3.new(0, 2.5, 0))
	popup.Part.CFrame = start
	popup.Label.Text = text
	popup.Label.TextColor3 = color
	popup.Label.TextTransparency = 0
	popup.Stroke.Transparency = 0

	local info = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local move = TweenService:Create(popup.Part, info, { CFrame = start + Vector3.new(0, 2.2, 0) })
	local fadeLabel = TweenService:Create(popup.Label, info, { TextTransparency = 1 })
	local fadeStroke = TweenService:Create(popup.Stroke, info, { Transparency = 1 })
	table.insert(popup.Tweens, move)
	table.insert(popup.Tweens, fadeLabel)
	table.insert(popup.Tweens, fadeStroke)
	move.Completed:Once(function()
		if popup.Token ~= token then
			return
		end
		popup.Active = false
		popup.Label.TextTransparency = 1
		popup.Stroke.Transparency = 1
	end)
	move:Play()
	fadeLabel:Play()
	fadeStroke:Play()
end

-- Particle bursts -----------------------------------------------------------

local function burstStyle(kind: string): BurstStyle?
	if kind == "PlantSeed" then
		return {
			Color = Color3.fromRGB(139, 105, 72),
			Size = NumberRange.new(0.5, 1.1),
			Speed = NumberRange.new(2, 4.5),
			Lifetime = NumberRange.new(0.45, 0.8),
			Spread = Vector2.new(140, 140),
			Acceleration = Vector3.new(0, -7, 0),
			Texture = SMOKE_TEXTURE,
			Count = 10,
		}
	elseif kind == "WaterSplash" then
		return {
			Color = Color3.fromRGB(168, 214, 232),
			Size = NumberRange.new(0.16, 0.4),
			Speed = NumberRange.new(4, 7),
			Lifetime = NumberRange.new(0.35, 0.65),
			Spread = Vector2.new(160, 160),
			Acceleration = Vector3.new(0, -12, 0),
			Texture = SMOKE_TEXTURE,
			Count = 10,
		}
	elseif kind == "HarvestPop" then
		return {
			Color = Color3.fromRGB(166, 196, 142),
			Size = NumberRange.new(0.2, 0.45),
			Speed = NumberRange.new(3, 6),
			Lifetime = NumberRange.new(0.4, 0.75),
			Spread = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -2, 0),
			Texture = SPARKLE_TEXTURE,
			Count = 9,
		}
	elseif kind == "HarvestMutated" then
		return {
			Color = Color3.fromRGB(201, 137, 234),
			Size = NumberRange.new(0.22, 0.5),
			Speed = NumberRange.new(3, 6.5),
			Lifetime = NumberRange.new(0.5, 0.9),
			Spread = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, 1.5, 0),
			Texture = SPARKLE_TEXTURE,
			Count = 12,
		}
	elseif kind == "FurniturePlace" or kind == "ShelterUpgrade" then
		return {
			Color = Color3.fromRGB(214, 184, 136),
			Size = NumberRange.new(0.3, 0.7),
			Speed = NumberRange.new(2.5, 5),
			Lifetime = NumberRange.new(0.4, 0.7),
			Spread = Vector2.new(150, 150),
			Acceleration = Vector3.new(0, -6, 0),
			Texture = SMOKE_TEXTURE,
			Count = 8,
		}
	elseif kind == "CoinClink" then
		return {
			Color = Color3.fromRGB(242, 199, 92),
			Size = NumberRange.new(0.12, 0.28),
			Speed = NumberRange.new(2, 4),
			Lifetime = NumberRange.new(0.3, 0.55),
			Spread = Vector2.new(120, 120),
			Acceleration = Vector3.new(0, 2, 0),
			Texture = SPARKLE_TEXTURE,
			Count = 6,
		}
	end
	return nil
end

local function nextBurst(): Burst
	local now = os.clock()
	for _, burst in bursts do
		if burst.BusyUntil <= now then
			return burst
		end
	end
	if #bursts < BURST_LIMIT then
		local anchorPart = Instance.new("Part")
		anchorPart.Name = "BurstAnchor"
		anchorPart.Size = Vector3.new(0.2, 0.2, 0.2)
		anchorPart.Transparency = 1
		anchorPart.Anchored = true
		anchorPart.CanCollide = false
		anchorPart.CanTouch = false
		anchorPart.CanQuery = false
		anchorPart.CastShadow = false
		anchorPart.Parent = ensureFolder("SaltpineFeedback")

		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "Burst"
		emitter.Rate = 0
		emitter.Enabled = true
		emitter.Parent = anchorPart

		local burst: Burst = { Part = anchorPart, Emitter = emitter, BusyUntil = 0 }
		table.insert(bursts, burst)
		return burst
	end
	burstCursor = (burstCursor % #bursts) + 1
	return bursts[burstCursor]
end

local function emitBurst(kind: string, position: Vector3)
	local style = burstStyle(kind)
	if not style then
		return
	end
	local burst = nextBurst()
	local emitter = burst.Emitter
	pcall(function()
		burst.Part.CFrame = CFrame.new(position + Vector3.new(0, 1, 0))
		emitter.Texture = style.Texture
		emitter.Color = ColorSequence.new(style.Color)
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, style.Size.Min),
			NumberSequenceKeypoint.new(1, style.Size.Max),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Speed = style.Speed
		emitter.Lifetime = style.Lifetime
		emitter.SpreadAngle = style.Spread
		emitter.Acceleration = style.Acceleration
		emitter.Drag = 1
		emitter.LightEmission = 0.35
		emitter.LightInfluence = 0.6
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-40, 40)
		local count = if graphicsQuality == "Lite" then math.max(2, math.floor(style.Count / 2)) else style.Count
		emitter:Emit(count)
	end)
	burst.BusyUntil = os.clock() + style.Lifetime.Max + 0.1
end

-- Gentle motion -------------------------------------------------------------

local function backOut(alpha: number): number
	local c1 = 1.70158
	local c3 = c1 + 1
	local x = alpha - 1
	return 1 + c3 * x * x * x + c1 * x * x
end

local function popModel(model: Model)
	if graphicsQuality ~= "High" or not model.Parent then
		return
	end
	local token = (popTokens[model] or 0) + 1
	popTokens[model] = token
	pcall(function()
		model:ScaleTo(0.82)
	end)

	task.spawn(function()
		local elapsed = 0
		local duration = 0.25
		while elapsed < duration do
			local dt = RunService.Heartbeat:Wait()
			if popTokens[model] ~= token or not model.Parent then
				return
			end
			if graphicsQuality ~= "High" then
				pcall(function()
					model:ScaleTo(1)
				end)
				return
			end
			elapsed += dt
			local alpha = math.clamp(elapsed / duration, 0, 1)
			local scale = 0.82 + 0.18 * backOut(alpha)
			pcall(function()
				model:ScaleTo(scale)
			end)
		end
		pcall(function()
			model:ScaleTo(1)
		end)
	end)
end

local function resetPops()
	local models: { Model } = {}
	for model in popTokens do
		table.insert(models, model)
	end
	table.clear(popTokens)
	for _, model in models do
		if model.Parent then
			pcall(function()
				model:ScaleTo(1)
			end)
		end
	end
end

local function findPlotPart(plotId: string): BasePart?
	for _, instance in CollectionService:GetTagged("FarmPlot") do
		if instance:IsA("BasePart") and instance:GetAttribute("PlotId") == plotId then
			return instance
		end
	end
	return nil
end

local function findFurnitureModel(uid: string): Model?
	local shelterFolder = Workspace:FindFirstChild("ShelterZone")
	if not shelterFolder then
		return nil
	end
	for _, descendant in shelterFolder:GetDescendants() do
		if descendant:IsA("Model") and descendant:GetAttribute("Uid") == uid then
			return descendant
		end
	end
	return nil
end

local function isSwayPartName(name: string): boolean
	return name == "Bloom" or name == "Leaf" or name == "FlowerBloom" or name == "FlowerHeart"
end

local function rebuildSway(camera: Camera)
	-- Restore the previous offsets first so bases never capture our own sway.
	for _, candidate in swayParts do
		if candidate.Part.Parent then
			candidate.Part.CFrame = candidate.Base
		end
	end
	local origin = camera.CFrame.Position
	local found: { { Part: BasePart, Distance: number } } = {}

	local function consider(part: BasePart)
		if not part.Parent or not part.Anchored or not isSwayPartName(part.Name) then
			return
		end
		local distance = (part.Position - origin).Magnitude
		if distance <= SWAY_RADIUS then
			table.insert(found, { Part = part, Distance = distance })
		end
	end

	for _, instance in CollectionService:GetTagged("FarmPlot") do
		if instance:IsA("BasePart") and (instance.Position - origin).Magnitude <= SWAY_RADIUS then
			local visual = instance:FindFirstChild("CropVisual")
			if visual and visual:IsA("Model") and visual:FindFirstChild("HarvestGlow", true) then
				for _, descendant in visual:GetDescendants() do
					if descendant:IsA("BasePart") then
						consider(descendant)
					end
				end
			end
		end
	end

	local scenery = Workspace:FindFirstChild("SaltpineScenery")
	if scenery then
		-- Only direct Models named Flowers; a full descendant walk of every
		-- scenery part every few seconds would be wasteful.
		for _, child in scenery:GetChildren() do
			if child:IsA("Model") and child.Name == "Flowers" then
				local pivot = child:GetPivot().Position
				if (pivot - origin).Magnitude <= SWAY_RADIUS then
					for _, part in child:GetChildren() do
						if part:IsA("BasePart") then
							consider(part)
						end
					end
				end
			end
		end
	end

	table.sort(found, function(a, b)
		return a.Distance < b.Distance
	end)

	swayParts = {}
	for index = 1, math.min(SWAY_LIMIT, #found) do
		local entry = found[index]
		table.insert(swayParts, {
			Part = entry.Part,
			Base = entry.Part.CFrame,
			Applied = entry.Part.CFrame,
			Phase = (index % 9) * 0.7,
		})
	end
	lastSwayRefresh = os.clock()
end

local function restoreSway()
	for _, candidate in swayParts do
		if candidate.Part.Parent then
			candidate.Part.CFrame = candidate.Base
		end
	end
	table.clear(swayParts)
end

local function updateSway(camera: Camera)
	if graphicsQuality ~= "High" then
		return
	end
	local now = os.clock()
	if now - lastSwayRefresh > SWAY_REFRESH or #swayParts == 0 then
		rebuildSway(camera)
	end
	if now - lastSwayApply < SWAY_INTERVAL then
		return
	end
	lastSwayApply = now

	for _, candidate in swayParts do
		local part = candidate.Part
		if part.Parent then
			-- A server reload may move the base part while it is cached; adopt
			-- the new transform instead of fighting it.
			if (part.CFrame.Position - candidate.Applied.Position).Magnitude > 0.05 then
				candidate.Base = part.CFrame
			end
			local z = math.rad(math.sin(now * 1.1 + candidate.Phase) * 1.5)
			local x = math.rad(math.cos(now * 0.8 + candidate.Phase) * 1.0)
			local target = candidate.Base * CFrame.Angles(x, 0, z)
			part.CFrame = target
			candidate.Applied = target
		end
	end
end

-- Events --------------------------------------------------------------------

local function onWorldFeedback(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local position = payload.Position
	local kind = payload.Kind
	local label = payload.Label
	if typeof(position) ~= "Vector3" or typeof(kind) ~= "string" or typeof(label) ~= "string" then
		return
	end
	local color = parseColor(payload.ColorHex)
	showPopup(position :: Vector3, label :: string, color)
	emitBurst(kind :: string, position :: Vector3)
	-- Cue names mirror the world-feedback kinds; SoundController silently
	-- ignores any kind without a registered cue.
	SoundController.play(kind :: string)
end

local function seedWorld()
	local shelterFolder = Workspace:FindFirstChild("ShelterZone")
	if shelterFolder then
		for _, descendant in shelterFolder:GetDescendants() do
			if descendant:IsA("Model") then
				local uid = descendant:GetAttribute("Uid")
				if typeof(uid) == "string" then
					seenFurniture[uid :: string] = true
				end
			end
		end
	end
	furnitureSeeded = true
end

function FeedbackController.start()
	if started then
		return
	end
	started = true
	graphicsQuality = if SettingsController.getString("GraphicsQuality") == "Lite" then "Lite" else "High"
	ensureFolder("SaltpineFeedback")

	Net.on(Net.Events.WorldFeedback, onWorldFeedback)

	Net.on(Net.Events.ShelterStateSync, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		local placed = payload.PlacedItems
		if typeof(placed) ~= "table" then
			return
		end
		local fresh: { string } = {}
		for uid in placed do
			if typeof(uid) == "string" and not seenFurniture[uid] then
				seenFurniture[uid] = true
				table.insert(fresh, uid)
			end
		end
		if not furnitureSeeded then
			return
		end
		for index, uid in fresh do
			if index > 3 then
				break
			end
			task.defer(function()
				task.wait()
				local model = findFurnitureModel(uid)
				if model then
					popModel(model)
				end
			end)
		end
	end)

	Net.on(Net.Events.PlotUpdated, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		local plotId = payload.Id
		local stage = payload.Stage
		if typeof(plotId) ~= "string" or typeof(stage) ~= "string" then
			return
		end
		local previous = plotStages[plotId]
		plotStages[plotId] = stage
		if stage ~= "Mature" or previous == nil or previous == "Mature" then
			return
		end
		local id = plotId :: string
		task.defer(function()
			task.wait()
			local plotPart = findPlotPart(id)
			if not plotPart then
				return
			end
			local visual = plotPart:FindFirstChild("CropVisual")
			if visual and visual:IsA("Model") then
				popModel(visual)
			end
		end)
	end)

	SettingsController.onChanged("GraphicsQuality", function(value: any)
		graphicsQuality = if value == "Lite" then "Lite" else "High"
		if graphicsQuality == "Lite" then
			resetPops()
			restoreSway()
		end
	end)

	RunService.Heartbeat:Connect(function()
		local camera = Workspace.CurrentCamera
		if camera then
			updateSway(camera)
		end
	end)

	task.defer(function()
		task.wait(2)
		seedWorld()
	end)

	print("[SaltpineCove][Feedback] floating labels, bursts, and motion ready")
end

return FeedbackController
