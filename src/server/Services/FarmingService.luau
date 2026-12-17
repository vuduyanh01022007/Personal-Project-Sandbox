--!strict
-- Farming loop: plot discovery, ownership, planting, watering, timestamp-based
-- growth (works offline), harvest, and procedural placeholder crop visuals.
--
-- Plot ownership is stored implicitly on the owning player's saved Plots map.
-- While a server is running, owners are reserved so a second player cannot
-- overwrite someone else's crops.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))
local LandConfig = require(Config:WaitForChild("LandConfig"))
local ToolsConfig = require(Config:WaitForChild("ToolsConfig"))
local AtmosphereConfig = require(Config:WaitForChild("AtmosphereConfig"))

local Utils = Shared:WaitForChild("Utils")
local Proximity = require(Utils:WaitForChild("Proximity"))

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local AtmosphereService = require(script.Parent.AtmosphereService)
local SerenityService = require(script.Parent.SerenityService)
local OnboardingService = require(script.Parent.OnboardingService)

local FARM_FOLDER_NAME = "FarmPlots"
local PLOT_TAG = "FarmPlot"
local PLOT_SIZE = Vector3.new(7.4, 1, 7.4)
local PLOT_SOIL_CENTER_OFFSET = 1.1
local GROWTH_INTERVAL = 1

local SOIL_DRY = Color3.fromRGB(112, 84, 60)
local SOIL_WET = Color3.fromRGB(70, 54, 41)
local STEM_GREEN = Color3.fromRGB(102, 145, 94)
local LEAF_GREEN = Color3.fromRGB(117, 158, 104)
local PLANTER_WOOD = Color3.fromRGB(118, 84, 56)
local PLANTER_RIM = Color3.fromRGB(154, 112, 74)
local PLANTER_STONE = Color3.fromRGB(146, 140, 126)
local PLANTER_VERSION = 2

local PLOT_POSITIONS: { Vector3 } = {
	Vector3.new(-12, 0, -12),
	Vector3.new(12, 0, -12),
	Vector3.new(-12, 0, 0),
	Vector3.new(12, 0, 0),
	Vector3.new(-12, 0, 12),
	Vector3.new(12, 0, 12),
}

local plots: { [string]: BasePart } = {}
local plotOwners: { [string]: number } = {}
local plotSaves: { [string]: Types.PlotSave } = {}
local plotStates: { [string]: Types.PlotState } = {}
local plotZones: { [string]: string } = {}
local initialised = false

local FarmingService = {}

local function toast(player: Player, message: string, tone: Types.ToastTone?)
	Net.fireClient(player, Net.Events.Toast, message, tone or "info")
end

local function fireFeedback(player: Player, position: Vector3, kind: string, label: string, colorHex: string?)
	local event: Types.FeedbackEvent = {
		Position = position,
		Kind = kind,
		Label = label,
		ColorHex = colorHex,
	}
	Net.fireClient(player, Net.Events.WorldFeedback, event)
end

local function colorHex(color: Color3): string
	local r = math.round(math.clamp(color.R, 0, 1) * 255)
	local g = math.round(math.clamp(color.G, 0, 1) * 255)
	local b = math.round(math.clamp(color.B, 0, 1) * 255)
	return string.format("#%02x%02x%02x", r, g, b)
end

local function emptyState(plotId: string): Types.PlotState
	return {
		Id = plotId,
		OwnerUserId = 0,
		Stage = "Empty",
		Progress = 0,
		IsWatered = false,
		RemainingSeconds = 0,
		IsMutated = false,
	}
end

local function copyState(state: Types.PlotState): Types.PlotState
	return {
		Id = state.Id,
		OwnerUserId = state.OwnerUserId,
		SeedId = state.SeedId,
		CropId = state.CropId,
		Stage = state.Stage,
		Progress = state.Progress,
		IsWatered = state.IsWatered,
		PlantedAt = state.PlantedAt,
		WateredAt = state.WateredAt,
		MatureAt = state.MatureAt,
		RemainingSeconds = state.RemainingSeconds,
		IsMutated = state.IsMutated,
	}
end

local function getCropStage(crop: Types.CropDef, progress: number): Types.PlotStage
	local result: Types.PlotStage = "Sprout"
	for _, stage in crop.Stages do
		if progress >= stage.Threshold then
			result = stage.Name
		else
			break
		end
	end
	return result
end

local function wateringTierStats(tier: number): Types.ToolTierDef
	return ToolsConfig.getTier("WateringCan", tier) or (ToolsConfig.Tiers :: any).WateringCan[1]
end

-- The best of the crop's own water bonus and the can tier. Stored on the plot
-- when watered so later upgrades never speed up (or slow down) old crops.
local function effectiveWaterMultiplier(crop: Types.CropDef, canTier: number?): number
	local canSpeed = wateringTierStats(canTier or 1).WaterSpeedMultiplier or 1
	return math.max(1, crop.WaterSpeedMultiplier, canSpeed)
end

local function buildState(
	plotId: string,
	save: Types.PlotSave,
	ownerUserId: number,
	crop: Types.CropDef
): Types.PlotState
	local now = os.time()
	local beforeWater = math.max(0, now - save.PlantedAt)
	local effectiveElapsed = beforeWater
	local waterSpeed = save.WaterMultiplier or effectiveWaterMultiplier(crop, 1)
	local zone = LandConfig.getZone(plotZones[plotId] or "")
	local zoneSpeed = if zone then zone.GrowthMultiplier else 1
	effectiveElapsed *= zoneSpeed

	if save.WateredAt then
		local preWater = math.max(0, save.WateredAt - save.PlantedAt)
		local postWater = math.max(0, now - save.WateredAt)
		effectiveElapsed = preWater + postWater * waterSpeed
		effectiveElapsed *= zoneSpeed
	end

	local progress = math.clamp(effectiveElapsed / crop.GrowthTimeSeconds, 0, 1)
	local stage: Types.PlotStage = getCropStage(crop, progress)

	local matureAt: number
	if save.WateredAt then
		local preWater = math.max(0, save.WateredAt - save.PlantedAt)
		local preEffective = preWater * zoneSpeed
		if preEffective >= crop.GrowthTimeSeconds then
			matureAt = save.PlantedAt + crop.GrowthTimeSeconds / zoneSpeed
		else
			local remainingEffective = crop.GrowthTimeSeconds - preEffective
			matureAt = save.WateredAt + remainingEffective / (waterSpeed * zoneSpeed)
		end
	else
		matureAt = save.PlantedAt + crop.GrowthTimeSeconds / zoneSpeed
	end

	return {
		Id = plotId,
		OwnerUserId = ownerUserId,
		SeedId = save.SeedId,
		CropId = crop.CropId,
		Stage = stage,
		Progress = progress,
		IsWatered = save.WateredAt ~= nil,
		PlantedAt = save.PlantedAt,
		WateredAt = save.WateredAt,
		MatureAt = matureAt,
		RemainingSeconds = math.max(0, math.ceil(matureAt - now)),
		IsMutated = save.IsMutated == true,
	}
end

local LEAF_SAGE = Color3.fromRGB(135, 158, 122)
local MINT_BLOOM = Color3.fromRGB(226, 237, 208)
local TEA_BRANCH = Color3.fromRGB(105, 81, 55)
local TEA_GOLD = Color3.fromRGB(169, 164, 92)

local function newPlantPart(
	model: Model,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = true
	part.Material = material
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	if shape then
		part.Shape = shape
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	return part
end

local function addStem(model: Model, origin: CFrame, height: number, radius: number, color: Color3): CFrame
	local center = origin * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	newPlantPart(
		model,
		"Stem",
		Vector3.new(height, radius * 2, radius * 2),
		center,
		color,
		Enum.Material.Grass,
		Enum.PartType.Cylinder
	)
	return origin * CFrame.new(0, height, 0)
end

-- Ball parts collapse to min(Size), so use a sphere SpecialMesh for stretched
-- leaves and domes. SpecialMesh spheres scale to the part's full proportions.
local function stretchSphere(part: Part)
	local mesh = Instance.new("SpecialMesh")
	mesh.Name = "StretchSphere"
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
end

local function addLeaf(
	model: Model,
	origin: CFrame,
	angle: number,
	radius: number,
	height: number,
	length: number,
	width: number,
	color: Color3,
	tilt: number
)
	local center = origin * CFrame.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
	local cframe = center * CFrame.Angles(0, -angle, math.rad(tilt))
	local leaf = newPlantPart(
		model,
		"Leaf",
		Vector3.new(length, 0.075, width),
		cframe,
		color,
		Enum.Material.Grass,
		nil
	)
	stretchSphere(leaf)
end

local function addBloom(model: Model, cframe: CFrame, size: number, color: Color3): Part
	return newPlantPart(
		model,
		"Bloom",
		Vector3.new(size, size, size),
		cframe,
		color,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
end

local function addSoilMound(model: Model, base: CFrame, scale: number)
	local mound = newPlantPart(
		model,
		"SoilMound",
		Vector3.new(1.25 * scale, 0.16 * scale, 1.25 * scale),
		base * CFrame.new(0, 0.02, 0),
		SOIL_DRY:Lerp(SOIL_WET, 0.2),
		Enum.Material.Ground,
		nil
	)
	stretchSphere(mound)
end

local function stageScale(stage: Types.PlotStage): number
	if stage == "Sprout" then
		return 0.45
	elseif stage == "Growing" then
		return 0.75
	end
	return 1
end

local function plantSeed(plotId: string, cropId: string): number
	local hash = 5381
	for index = 1, #plotId do
		hash = (hash * 33 + string.byte(plotId, index)) % 2147483647
	end
	for index = 1, #cropId do
		hash = (hash * 33 + string.byte(cropId, index)) % 2147483647
	end
	return hash
end

local function leafColor(rng: Random): Color3
	return LEAF_GREEN:Lerp(Color3.fromRGB(148, 179, 116), rng:NextNumber(0, 0.65))
end

local function renderTurnip(
	model: Model,
	base: CFrame,
	stage: Types.PlotStage,
	scale: number,
	rng: Random
)
	-- Turnip greens only: a dense leafy rosette. No exposed root bulb, so the
	-- crop can never read as a bare ball at any growth stage.
	local leafCount = if stage == "Sprout" then 7 elseif stage == "Growing" then 10 else 14
	for index = 1, leafCount do
		local angle = (index / leafCount) * math.pi * 2 + rng:NextNumber(-0.22, 0.22)
		local radius = 0.16 + 0.2 * scale + rng:NextNumber(0, 0.08)
		local height = 0.32 * scale + rng:NextNumber(0, 0.42) * scale
		local length = (0.85 + rng:NextNumber(0, 0.35)) * scale
		addLeaf(
			model,
			base,
			angle,
			radius,
			height,
			length,
			0.34 * scale + rng:NextNumber(0, 0.08),
			leafColor(rng),
			16 + rng:NextNumber(-4, 10)
		)
	end
end

local function renderMint(
	model: Model,
	base: CFrame,
	crop: Types.CropDef,
	stage: Types.PlotStage,
	scale: number,
	rng: Random
)
	local stemCount = if stage == "Sprout" then 2 elseif stage == "Growing" then 4 else 6
	for index = 1, stemCount do
		local angle = (index / stemCount) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local radius = 0.16 + rng:NextNumber(0, 0.26)
		local origin = base
			* CFrame.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
			* CFrame.Angles(math.rad(rng:NextNumber(-5, 5)), 0, math.rad(rng:NextNumber(-6, 6)))

		local height = if stage == "Sprout"
			then 0.45 + rng:NextNumber(0, 0.25)
			elseif stage == "Growing" then 0.95 + rng:NextNumber(0, 0.45)
			else 1.35 + rng:NextNumber(0, 0.55)

		local top = addStem(model, origin, height, 0.035, STEM_GREEN)
		local levels = if stage == "Sprout" then 1 elseif stage == "Growing" then 2 else 3

		for level = 1, levels do
			local leafY = height * (0.3 + level * 0.18)
			local leafAngle = angle + level * 1.35 + rng:NextNumber(-0.2, 0.2)
			local leafLength = (0.42 + rng:NextNumber(0, 0.18)) * math.max(scale, 0.6)

			addLeaf(model, origin, leafAngle, 0.06, leafY, leafLength, 0.26, leafColor(rng), 10)
			addLeaf(model, origin, leafAngle + math.pi, 0.06, leafY + 0.04, leafLength, 0.26, leafColor(rng), -8)
		end

		if stage ~= "Sprout" then
			local buds = if stage == "Mature" then 4 else 2
			for bud = 1, buds do
				local offset = CFrame.new(
					rng:NextNumber(-0.12, 0.12),
					rng:NextNumber(0, 0.12),
					rng:NextNumber(-0.12, 0.12)
				)
				addBloom(model, top * offset, if stage == "Mature" then 0.18 else 0.1, MINT_BLOOM)
			end
		end
	end
end

local function renderLavender(
	model: Model,
	base: CFrame,
	crop: Types.CropDef,
	stage: Types.PlotStage,
	scale: number,
	rng: Random
)
	local baseLeafCount = if stage == "Sprout" then 4 elseif stage == "Growing" then 6 else 8
	for index = 1, baseLeafCount do
		local angle = (index / baseLeafCount) * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		addLeaf(
			model,
			base,
			angle,
			0.11,
			0.1,
			(0.65 + rng:NextNumber(0, 0.25)) * scale,
			0.2 * scale,
			LEAF_SAGE,
			10
		)
	end

	local stemCount = if stage == "Sprout" then 3 elseif stage == "Growing" then 5 else 7
	for index = 1, stemCount do
		local angle = (index / stemCount) * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
		local radius = rng:NextNumber(0.04, 0.3)
		local origin = base
			* CFrame.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
			* CFrame.Angles(math.rad(rng:NextNumber(-3, 3)), 0, math.rad(rng:NextNumber(-4, 4)))

		local height = if stage == "Sprout"
			then 0.5 + rng:NextNumber(0, 0.25)
			elseif stage == "Growing" then 1.1 + rng:NextNumber(0, 0.4)
			else 1.75 + rng:NextNumber(0, 0.65)

		local top = addStem(model, origin, height, 0.026, STEM_GREEN)

		for leaf = 1, 2 do
			addLeaf(
				model,
				origin,
				angle + leaf * 1.7,
				0.05,
				height * (0.35 + leaf * 0.12),
				0.34 * scale,
				0.13 * scale,
				LEAF_SAGE,
				8
			)
		end

		if stage ~= "Sprout" then
			local spikeCount = if stage == "Mature" then 5 else 2
			for bud = 1, spikeCount do
				local offset = CFrame.new(
					rng:NextNumber(-0.045, 0.045),
					(bud - 1) * 0.16 * scale,
					rng:NextNumber(-0.045, 0.045)
				)
				local size = (if stage == "Mature" then 0.26 else 0.16) - (bud - 1) * 0.018
				addBloom(
					model,
					top * offset,
					size,
					crop.AccentColor:Lerp(Color3.fromRGB(193, 181, 231), rng:NextNumber(0, 0.35))
				)
			end
		end
	end
end

local function renderTea(
	model: Model,
	base: CFrame,
	crop: Types.CropDef,
	stage: Types.PlotStage,
	scale: number,
	rng: Random
)
	local trunkHeight = if stage == "Sprout" then 0.35 elseif stage == "Growing" then 0.6 else 0.9
	addStem(model, base, trunkHeight, 0.1 * scale + 0.03, TEA_BRANCH)

	local leafCount = if stage == "Sprout" then 5 elseif stage == "Growing" then 10 else 16
	for index = 1, leafCount do
		local angle = (index / leafCount) * math.pi * 2 + rng:NextNumber(-0.35, 0.35)
		local radius = (0.18 + rng:NextNumber(0, 0.5)) * scale
		local height = trunkHeight + rng:NextNumber(0, 0.65) * scale
		local color = if index % 3 == 0 then TEA_GOLD else leafColor(rng)
		addLeaf(
			model,
			base,
			angle,
			radius,
			height,
			(0.55 + rng:NextNumber(0, 0.25)) * scale,
			(0.3 + rng:NextNumber(0, 0.12)) * scale,
			color,
			14 + rng:NextNumber(-6, 12)
		)
	end

	local budCount = if stage == "Sprout" then 0 elseif stage == "Growing" then 2 else 5
	local firstBud: Part? = nil
	for index = 1, budCount do
		local angle = (index / budCount) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local radius = rng:NextNumber(0.15, 0.55) * scale
		local bud = addBloom(
			model,
			base * CFrame.new(math.cos(angle) * radius, trunkHeight + 0.55 * scale, math.sin(angle) * radius),
			(0.2 + rng:NextNumber(0, 0.08)) * scale,
			crop.AccentColor
		)
		if not firstBud then
			firstBud = bud
		end
	end

	if stage == "Mature" and firstBud then
		local glow = Instance.new("PointLight")
		glow.Name = "TeaGlow"
		glow.Color = Color3.fromRGB(255, 224, 156)
		glow.Brightness = 0.45
		glow.Range = 6
		glow.Shadows = false
		glow.Parent = firstBud
	end
end

local function renderFallback(
	model: Model,
	base: CFrame,
	crop: Types.CropDef,
	stage: Types.PlotStage,
	scale: number,
	rng: Random
)
	local height = (if stage == "Sprout" then 0.55 elseif stage == "Growing" then 1.15 else 1.7) * scale
	local top = addStem(model, base, height, 0.04, STEM_GREEN)
	local leafCount = if stage == "Sprout" then 3 elseif stage == "Growing" then 5 else 7
	for index = 1, leafCount do
		local angle = (index / leafCount) * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		addLeaf(model, base, angle, 0.1, height * (0.35 + index * 0.05), 0.65 * scale, 0.3 * scale, leafColor(rng), 12)
	end
	if stage ~= "Sprout" then
		addBloom(model, top, if stage == "Mature" then 0.8 * scale else 0.32 * scale, crop.AccentColor)
	end
end

local function addHarvestGlow(model: Model, crop: Types.CropDef, anchorCFrame: CFrame)
	local anchor = newPlantPart(
		model,
		"GlowAnchor",
		Vector3.new(0.2, 0.2, 0.2),
		anchorCFrame,
		crop.AccentColor,
		Enum.Material.Neon,
		nil
	)
	anchor.Transparency = 1
	anchor.CastShadow = false

	local light = Instance.new("PointLight")
	light.Name = "HarvestGlow"
	light.Color = crop.AccentColor:Lerp(Color3.new(1, 1, 1), 0.2)
	light.Brightness = 1.35
	light.Range = 9
	light.Shadows = false
	light.Parent = anchor
end

local MUTATION_AURA = Color3.fromRGB(201, 137, 234)

-- Mutated plants wear a violet aura from the moment they sprout, so the player
-- can see the rare roll before it is ready to harvest.
local function addMutationAura(model: Model, anchorCFrame: CFrame)
	local anchor = newPlantPart(
		model,
		"MutationAnchor",
		Vector3.new(0.2, 0.2, 0.2),
		anchorCFrame,
		MUTATION_AURA,
		Enum.Material.Neon,
		nil
	)
	anchor.Transparency = 1
	anchor.CastShadow = false

	local light = Instance.new("PointLight")
	light.Name = "MutationGlow"
	light.Color = MUTATION_AURA
	light.Brightness = 0.85
	light.Range = 8
	light.Shadows = false
	light.Parent = anchor
end

local function addCropHighlight(model: Model, crop: Types.CropDef, mutated: boolean)
	local highlight = Instance.new("Highlight")
	highlight.Name = "CropHighlight"
	highlight.Adornee = model
	if mutated then
		highlight.FillColor = MUTATION_AURA
		highlight.OutlineColor = Color3.fromRGB(255, 235, 255)
	else
		highlight.FillColor = crop.AccentColor
		highlight.OutlineColor = Color3.fromRGB(255, 246, 210)
	end
	highlight.FillTransparency = if mutated then 0.78 else 0.74
	highlight.OutlineTransparency = 0.08
	-- Occluded keeps the aura inside the farm instead of glowing through
	-- shelter walls and hills, and one Highlight per model respects the
	-- engine's small per-frame highlight budget.
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = model
end

local function clearCropVisual(plot: BasePart)
	local visual = plot:FindFirstChild("CropVisual")
	if visual then
		visual:Destroy()
	end
end

local function renderCrop(plotId: string, plot: BasePart, state: Types.PlotState, crop: Types.CropDef)
	clearCropVisual(plot)

	local model = Instance.new("Model")
	model.Name = "CropVisual"
	model.Parent = plot

	local base = plot.CFrame * CFrame.new(0, plot.Size.Y / 2 + 0.02, 0)
	local scale = stageScale(state.Stage)
	local rng = Random.new(plantSeed(plotId, crop.CropId))
	addSoilMound(model, base, scale)

	if crop.CropId == "crop_turnip" then
		renderTurnip(model, base, state.Stage, scale, rng)
	elseif crop.CropId == "crop_mint" then
		renderMint(model, base, crop, state.Stage, scale, rng)
	elseif crop.CropId == "crop_lavender" then
		renderLavender(model, base, crop, state.Stage, scale, rng)
	elseif crop.CropId == "crop_tea" then
		renderTea(model, base, crop, state.Stage, scale, rng)
	else
		renderFallback(model, base, crop, state.Stage, scale, rng)
	end

	local mature = state.Stage == "Mature"
	local mutated = state.IsMutated == true
	if mature or mutated then
		local bounds = model:GetBoundingBox()
		if mature then
			addHarvestGlow(model, crop, CFrame.new(bounds.Position))
		end
		if mutated then
			addMutationAura(model, CFrame.new(bounds.Position))
		end
		addCropHighlight(model, crop, mutated)
	end
end

local function updatePlotVisual(plotId: string)
	local plot = plots[plotId]
	local state = plotStates[plotId]
	if not plot or not state then
		return
	end

	plot.Color = if state.IsWatered then SOIL_WET else SOIL_DRY
	plot.Material = Enum.Material.Ground

	local crop = if state.SeedId then ItemsConfig.getCropBySeed(state.SeedId) else nil
	if state.Stage == "Empty" or not crop then
		clearCropVisual(plot)
		return
	end

	renderCrop(plotId, plot, state, crop)
end

local function sendPlot(player: Player, state: Types.PlotState)
	Net.fireClient(player, Net.Events.PlotUpdated, copyState(state))
end

local function ensurePlotPrompt(plot: BasePart)
	for _, child in plot:GetChildren() do
		if child:IsA("ProximityPrompt") then
			return
		end
	end

	local prompt = Instance.new("ProximityPrompt")


	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Name = "TendPlot"
	prompt.ActionText = "Tend"
	prompt.ObjectText = "Farm Plot"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Parent = plot
end

local function nextPlotId(): string
	local index = 1
	while plots[`plot_{index}`] do
		index += 1
	end
	return `plot_{index}`
end

local function registerPlot(plot: BasePart, preferredId: string?)
	local existingId = plot:GetAttribute("PlotId")
	local plotId = nextPlotId()

	local candidate: string? = nil
	if typeof(existingId) == "string" and existingId ~= "" then
		candidate = existingId
	elseif preferredId and preferredId ~= "" then
		candidate = preferredId
	end

	if candidate then
		local claimed = plots[candidate]
		if not claimed or claimed == plot then
			plotId = candidate
		end
	end

	if plots[plotId] == plot then
		ensurePlotPrompt(plot)
		return
	end

	plot:SetAttribute("PlotId", plotId)
	plot.Anchored = true
	plot.CanCollide = true
	plots[plotId] = plot
	plotStates[plotId] = emptyState(plotId)
	ensurePlotPrompt(plot)
	CollectionService:AddTag(plot, PLOT_TAG)
	updatePlotVisual(plotId)
end

local function asPlotPart(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	if instance:IsA("Model") and instance.PrimaryPart then
		return instance.PrimaryPart
	end
	return nil
end

local function addPlanterPart(
	plot: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean
)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = plot.CFrame * offset
	part.Anchored = true
	part.CanCollide = canCollide
	part.CanTouch = false
	part.Material = material
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = plot
end

-- A raised timber planter. The soil surface sits well above the baseplate, and
-- the rim hides any ground seams from low or grazing camera angles.
local function addPlanterFrame(plot: BasePart)
	-- A flat slate apron grounds the timber bed and hides the grass seam.
	addPlanterPart(
		plot,
		"PlanterApron",
		Vector3.new(9.8, 0.16, 9.8),
		CFrame.new(0, -1.16, 0),
		PLANTER_STONE,
		Enum.Material.Slate,
		false
	)

	addPlanterPart(
		plot,
		"PlanterBase",
		Vector3.new(8.4, 0.6, 8.4),
		CFrame.new(0, -0.75, 0),
		PLANTER_WOOD,
		Enum.Material.WoodPlanks,
		true
	)

	for _, z in { -3.975, 3.975 } do
		addPlanterPart(
			plot,
			"PlanterRim",
			Vector3.new(8.4, 1.2, 0.45),
			CFrame.new(0, 0.1, z),
			PLANTER_RIM,
			Enum.Material.Wood,
			true
		)
	end

	for _, x in { -3.975, 3.975 } do
		addPlanterPart(
			plot,
			"PlanterRim",
			Vector3.new(0.45, 1.2, 7.5),
			CFrame.new(x, 0.1, 0),
			PLANTER_RIM,
			Enum.Material.Wood,
			true
		)
	end

	-- Corner posts break up the long rails and match the market carpentry.
	for _, x in { -3.975, 3.975 } do
		for _, z in { -3.975, 3.975 } do
			addPlanterPart(
				plot,
				"PlanterPost",
				Vector3.new(0.6, 1.6, 0.6),
				CFrame.new(x, 0.15, z),
				PLANTER_WOOD,
				Enum.Material.WoodPlanks,
				true
			)
		end
	end

	plot:SetAttribute("PlanterVersion", PLANTER_VERSION)
end

local function findGroundY(x: number, z: number, folder: Folder): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder }
	local result = Workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), params)
	if result then
		return result.Position.Y
	end
	return 0
end

local function createPlot(folder: Folder, index: number)
	local position = PLOT_POSITIONS[index]
	local groundY = findGroundY(position.X, position.Z, folder)

	local plot = Instance.new("Part")
	plot.Name = `Plot_{index}`
	plot.Size = PLOT_SIZE
	plot.Position = Vector3.new(position.X, groundY + PLOT_SOIL_CENTER_OFFSET, position.Z)
	plot.Anchored = true
	plot.CanCollide = true
	plot.CanTouch = false
	plot.Material = Enum.Material.Ground
	plot.Color = SOIL_DRY
	plot.TopSurface = Enum.SurfaceType.Smooth
	plot.BottomSurface = Enum.SurfaceType.Smooth
	plot:SetAttribute("PlotId", `plot_{index}`)
	addPlanterFrame(plot)
	plot.Parent = folder
	registerPlot(plot, `plot_{index}`)
end

local function createExpansionPlot(position: Vector3, plotId: string, zoneId: string): BasePart
	local plot = Instance.new("Part")
	plot.Name = plotId
	plot.Size = PLOT_SIZE
	plot.Position = Vector3.new(position.X, position.Y, position.Z)
	plot.Anchored = true
	plot.CanCollide = true
	plot.CanTouch = false
	plot.Material = Enum.Material.Ground
	plot.Color = SOIL_DRY
	plot.TopSurface = Enum.SurfaceType.Smooth
	plot.BottomSurface = Enum.SurfaceType.Smooth
	plot:SetAttribute("PlotId", plotId)
	plot:SetAttribute("ZoneId", zoneId)
	addPlanterFrame(plot)
	plot.Parent = Workspace:FindFirstChild(FARM_FOLDER_NAME)
	plotZones[plotId] = zoneId
	registerPlot(plot, plotId)
	return plot
end

local function ensureFarmPlots()
	local existingFolder = Workspace:FindFirstChild(FARM_FOLDER_NAME)
	local folder: Folder

	if existingFolder and existingFolder:IsA("Folder") then
		folder = existingFolder
	else
		if existingFolder then
			warn(`[FarmingService] Workspace.{FARM_FOLDER_NAME} is not a Folder; creating a new one.`)
		end
		folder = Instance.new("Folder")
		folder.Name = FARM_FOLDER_NAME
		folder.Parent = Workspace
	end

	local customPlots: { BasePart } = {}
	for _, child in folder:GetChildren() do
		local part = asPlotPart(child)
		if part then
			table.insert(customPlots, part)
		end
	end

	if #customPlots == 0 then
		for index = 1, #PLOT_POSITIONS do
			createPlot(folder, index)
		end
	else
		table.sort(customPlots, function(a: BasePart, b: BasePart): boolean
			return a.Name < b.Name
		end)
		for _, part in customPlots do
			-- Upgrade saved plots so older places get the current planter frame
			-- (stone apron, corner posts) instead of keeping the first version.
			if part.Name:match("^Plot_%d+$") and part:GetAttribute("PlanterVersion") ~= PLANTER_VERSION then
				for _, child in part:GetChildren() do
					if child.Name:match("^Planter") then
						child:Destroy()
					end
				end
				local groundY = findGroundY(part.Position.X, part.Position.Z, folder)
				part.Size = PLOT_SIZE
				part.Position = Vector3.new(
					part.Position.X,
					groundY + PLOT_SOIL_CENTER_OFFSET,
					part.Position.Z
				)
				addPlanterFrame(part)
			end
			registerPlot(part)
		end
	end

	for _, instance in CollectionService:GetTagged(PLOT_TAG) do
		local part = asPlotPart(instance)
		if part then
			registerPlot(part)
		end
	end
end

local function getOwner(plotId: string): Player?
	local userId = plotOwners[plotId]
	if not userId then
		return nil
	end
	return Players:GetPlayerByUserId(userId)
end

local function restorePlayerPlots(player: Player)
	local data = DataService.getData(player)
	if not data then
		return
	end

	for plotId, save in data.Plots do
		local plot = plots[plotId]
		local crop = ItemsConfig.getCropBySeed(save.SeedId)
		if plot and crop then
			local ownerUserId = plotOwners[plotId]
			if ownerUserId == nil or ownerUserId == player.UserId then
				plotOwners[plotId] = player.UserId
				-- Keep the same table as data.Plots[plotId] so rain watering,
				-- serenity time-shifts, and watering all persist on the next save.
				plotSaves[plotId] = save
				plotStates[plotId] = buildState(plotId, save, player.UserId, crop)
				updatePlotVisual(plotId)
			else
				warn(
					`[FarmingService] Plot {plotId} for {player.Name} is already claimed by another player this session.`
				)
			end
		end
	end
end

-- When a shared plot is freed, put the first waiting online owner's saved crop
-- back instead of leaving them stranded with an invisible save.
local function restoreWaitingPlot(plotId: string): boolean
	for _, candidate in Players:GetPlayers() do
		local data = DataService.getData(candidate)
		local save = if data then data.Plots[plotId] else nil
		local crop = if save then ItemsConfig.getCropBySeed(save.SeedId) else nil
		if save and crop then
			plotOwners[plotId] = candidate.UserId
			plotSaves[plotId] = save
			plotStates[plotId] = buildState(plotId, save, candidate.UserId, crop)
			updatePlotVisual(plotId)
			sendPlot(candidate, plotStates[plotId])
			toast(candidate, `Your saved {crop.DisplayName} is back in the plot.`, "success")
			return true
		end
	end
	return false
end

-- Free every plot a leaving player owned so the shared six-plot pool does not
-- stay locked for the rest of the server's life. The crops live on in
-- data.Plots and are restored when the player rejoins.
local function releasePlayerPlots(player: Player)
	for plotId, ownerUserId in plotOwners do
		if ownerUserId == player.UserId then
			plotOwners[plotId] = nil
			plotSaves[plotId] = nil
			plotStates[plotId] = emptyState(plotId)
			updatePlotVisual(plotId)
			restoreWaitingPlot(plotId)
		end
	end
end

local function plant(player: Player, plotId: any, seedId: any)
	if typeof(plotId) ~= "string" or typeof(seedId) ~= "string" then
		return
	end

	local plot = plots[plotId]
	local state = plotStates[plotId]
	if not plot or not state then
		toast(player, "That plot is not part of the farm.", "error")
		return
	end
	if not Proximity.isNear(player, plot.Position, 16) then
		toast(player, "Move closer to the plot.", "info")
		return
	end

	local ownerUserId = plotOwners[plotId]
	if ownerUserId and ownerUserId ~= player.UserId then
		toast(player, "That plot belongs to another homesteader.", "error")
		return
	end
	-- Defence in depth against host-plot edits: the replicated state carries
	-- the owner too, so reject when it names somebody else (0 = unclaimed).
	if state.OwnerUserId ~= 0 and state.OwnerUserId ~= player.UserId then
		toast(player, "That plot belongs to another homesteader.", "error")
		return
	end

	if state.Stage ~= "Empty" then
		toast(player, "Something is already growing here.", "info")
		return
	end

	local item = ItemsConfig.get(seedId)
	local crop = ItemsConfig.getCropBySeed(seedId)
	if not item or item.Category ~= "Seed" or not crop then
		toast(player, "That seed cannot be planted.", "error")
		return
	end

	local data = DataService.getData(player)
	if not data then
		toast(player, "Your satchel is still being unpacked. One moment...", "info")
		return
	end
	if player:GetAttribute("VisitingUserId") then
		toast(player, "You can admire a neighbour's garden, but planting is best done at home.", "info")
		return
	end
	-- The six starter plots are shared server-wide, so a save can still exist
	-- here while another player's crop occupies the visible plot. Restore the
	-- save when the plot is free; never overwrite it when it is not.
	if data.Plots[plotId] ~= nil then
		if not plotOwners[plotId] then
			FarmingService.refreshPlotForOwner(player)
			local restored = plotStates[plotId]
			if restored and restored.Stage ~= "Empty" then
				toast(player, "Your saved crop is back. Tend it as usual.", "success")
			else
				toast(player, "A saved crop from an earlier visit is waiting here. Try again after it is restored.", "info")
			end
		else
			toast(player, "A saved crop from an earlier visit is waiting here. Try again after it is restored.", "info")
		end
		return
	end

	local zoneId = plotZones[plotId]
	if zoneId and not data.UnlockedZones[zoneId] then
		toast(player, "Claim this land before planting here.", "error")
		return
	end

	if not InventoryService.has(player, seedId, 1) then
		toast(player, "You do not have that seed in your satchel.", "error")
		return
	end

	if not InventoryService.remove(player, seedId, 1, false) then
		toast(player, "Could not plant that seed.", "error")
		return
	end

	local now = os.time()
	local rng = Random.new(math.floor(os.clock() * 1_000_000) + now)
	local mutated = rng:NextNumber() < (crop.MutationChance or 0)
	local save: Types.PlotSave = {
		SeedId = seedId,
		PlantedAt = now,
	}
	if mutated then
		save.IsMutated = true
	end
	data.Plots[plotId] = save
	plotOwners[plotId] = player.UserId
	plotSaves[plotId] = save
	local newState = buildState(plotId, save, player.UserId, crop)
	plotStates[plotId] = newState
	updatePlotVisual(plotId)
	InventoryService.sync(player)
	sendPlot(player, newState)
	if mutated then
		toast(player, `A mutation stirs! This {crop.DisplayName} will be worth far more.`, "success")
	else
		toast(player, `Planted {crop.DisplayName}.`, "success")
	end
	fireFeedback(player, plot.Position + Vector3.new(0, 3, 0), "PlantSeed", `Planted {crop.DisplayName}`, colorHex(crop.AccentColor))
end

local function water(player: Player, plotId: any, toolId: any)
	if typeof(plotId) ~= "string" or typeof(toolId) ~= "string" then
		return
	end

	local plot = plots[plotId]
	local state = plotStates[plotId]
	if not plot or not state then
		toast(player, "That plot is not part of the farm.", "error")
		return
	end
	if not Proximity.isNear(player, plot.Position, 16) then
		toast(player, "Move closer to the plot.", "info")
		return
	end

	local ownerUserId = plotOwners[plotId]
	if ownerUserId ~= player.UserId then
		toast(player, "That crop is not yours to water.", "error")
		return
	end
	if state.OwnerUserId ~= player.UserId then
		toast(player, "That crop is not yours to water.", "error")
		return
	end

	local save = plotSaves[plotId]
	local crop = if save then ItemsConfig.getCropBySeed(save.SeedId) else nil
	if not save or not crop then
		toast(player, "There is nothing planted there.", "info")
		return
	end

	local tool = ItemsConfig.get(toolId)
	if not tool or tool.Category ~= "Tool" or tool.ToolKind ~= "WateringCan" then
		toast(player, "Select your watering can from the hotbar first.", "info")
		return
	end
	if not InventoryService.has(player, toolId, 1) then
		toast(player, "You do not have that watering can.", "error")
		return
	end

	if save.WateredAt then
		toast(player, "This crop has already been watered.", "info")
		return
	end

	if state.Stage == "Mature" then
		toast(player, "It is already ready to harvest.", "info")
		return
	end

	local data = DataService.getData(player)
	if not data then
		toast(player, "Your satchel is still being unpacked. One moment...", "info")
		return
	end

	if player:GetAttribute("VisitingUserId") then
		toast(player, "Watering is best saved for your own garden.", "info")
		return
	end

	local toolTier = data.Tools.WateringCan
	save.WateredAt = os.time()
	save.WaterMultiplier = effectiveWaterMultiplier(crop, toolTier)
	data.Plots[plotId] = save
	plotSaves[plotId] = save
	local newState = buildState(plotId, save, player.UserId, crop)
	plotStates[plotId] = newState
	updatePlotVisual(plotId)
	sendPlot(player, newState)
	toast(player, `Watered {crop.DisplayName}. Growth accelerated!`, "success")
	fireFeedback(player, plot.Position + Vector3.new(0, 3, 0), "WaterSplash", `Watered {crop.DisplayName}`, "#9fd0ff")
	OnboardingService.markStep(player, "first_sprouts")

	local radius = wateringTierStats(toolTier).WaterRadius or 0
	if radius <= 0 then
		return
	end

	-- Artisan Brass Can: water adjacent unwatered plots owned by the same player.
	local origin = plot.Position
	local extra = 0
	for otherId, otherPlot in plots do
		if otherId ~= plotId and plotOwners[otherId] == player.UserId then
			local otherSave = plotSaves[otherId]
			local otherState = plotStates[otherId]
			local otherCrop = if otherSave then ItemsConfig.getCropBySeed(otherSave.SeedId) else nil
			if otherSave and otherState and otherCrop and not otherSave.WateredAt and otherState.Stage ~= "Mature" then
				if (otherPlot.Position - origin).Magnitude <= radius then
					otherSave.WateredAt = os.time()
					otherSave.WaterMultiplier = effectiveWaterMultiplier(otherCrop, toolTier)
					data.Plots[otherId] = otherSave
					plotSaves[otherId] = otherSave
					local refreshed = buildState(otherId, otherSave, player.UserId, otherCrop)
					plotStates[otherId] = refreshed
					updatePlotVisual(otherId)
					sendPlot(player, refreshed)
					extra += 1
				end
			end
		end
	end
	if extra > 0 then
		toast(player, `The brass can watered {extra} neighbouring plot(s).`, "success")
	end
end

local function harvest(player: Player, plotId: any)
	if typeof(plotId) ~= "string" then
		return
	end

	local plot = plots[plotId]
	local state = plotStates[plotId]
	if not plot or not state then
		toast(player, "That plot is not part of the farm.", "error")
		return
	end
	if not Proximity.isNear(player, plot.Position, 16) then
		toast(player, "Move closer to the plot.", "info")
		return
	end

	if plotOwners[plotId] ~= player.UserId then
		toast(player, "That crop is not yours to harvest.", "error")
		return
	end
	if state.OwnerUserId ~= player.UserId then
		toast(player, "That crop is not yours to harvest.", "error")
		return
	end

	if state.Stage ~= "Mature" then
		toast(player, "This crop is still growing.", "info")
		return
	end

	local save = plotSaves[plotId]
	local crop = if save then ItemsConfig.getCropBySeed(save.SeedId) else nil
	if not save or not crop then
		toast(player, "There is nothing to harvest.", "info")
		return
	end

	local data = DataService.getData(player)
	if not data then
		toast(player, "Your satchel is still being unpacked. One moment...", "info")
		return
	end

	if player:GetAttribute("VisitingUserId") then
		toast(player, "Harvesting is best done at your own homestead.", "info")
		return
	end

	local amount = math.max(1, math.floor(crop.Yield))
	local mutated = save.IsMutated == true and crop.MutatedCropId ~= nil
	local cropItemId = if mutated and crop.MutatedCropId then crop.MutatedCropId else crop.CropId
	if not InventoryService.add(player, cropItemId, amount, false) then
		toast(player, "Your satchel could not fit that harvest.", "error")
		return
	end

	data.Plots[plotId] = nil
	plotOwners[plotId] = nil
	plotSaves[plotId] = nil
	plotStates[plotId] = emptyState(plotId)
	updatePlotVisual(plotId)
	InventoryService.sync(player)
	sendPlot(player, plotStates[plotId])
	restoreWaitingPlot(plotId)
	if mutated then
		toast(player, `Harvested {amount}x Mutated {crop.DisplayName}!`, "success")
		fireFeedback(player, plot.Position + Vector3.new(0, 3, 0), "HarvestMutated", `Mutated {crop.DisplayName} +{amount}`, "#c989ea")
	else
		toast(player, `Harvested {amount}x {crop.DisplayName}.`, "success")
		fireFeedback(player, plot.Position + Vector3.new(0, 3, 0), "HarvestPop", `+{amount} {crop.DisplayName}`, "#a8d08d")
	end
end

local function rainAutoWater()
	if not AtmosphereService.isRaining() then
		return
	end
	for plotId, save in plotSaves do
		local state = plotStates[plotId]
		local ownerUserId = plotOwners[plotId]
		local crop = ItemsConfig.getCropBySeed(save.SeedId)
		if state and ownerUserId and crop and not save.WateredAt and state.Stage ~= "Mature" then
			-- Rain should never be worse than the owner's own watering can.
			local owner = getOwner(plotId)
			local ownerData = if owner then DataService.getData(owner) else nil
			local canTier = if ownerData then ownerData.Tools.WateringCan else 1
			save.WateredAt = os.time()
			save.WaterMultiplier = effectiveWaterMultiplier(crop, canTier)
			plotSaves[plotId] = save
			local newState = buildState(plotId, save, ownerUserId, crop)
			plotStates[plotId] = newState
			updatePlotVisual(plotId)
			if owner then
				sendPlot(owner, newState)
			end
		end
	end
end

local function weatherLoop()
	while true do
		task.wait(AtmosphereConfig.RainAutoWaterInterval)
		rainAutoWater()
	end
end

local function growthLoop()
	while true do
		task.wait(GROWTH_INTERVAL)

		for plotId, save in plotSaves do
			local state = plotStates[plotId]
			local ownerUserId = plotOwners[plotId]
			local crop = ItemsConfig.getCropBySeed(save.SeedId)
			if state and ownerUserId and crop then
				-- Serenity is a one-way boost: shift the saved timestamps forward
				-- instead of multiplying elapsed time, so progress never rolls
				-- backwards when a buff expires.
				local serenitySpeed = SerenityService.getGrowthMultiplier(ownerUserId)
				local serenityActive = serenitySpeed > 1 and state.Stage ~= "Mature"
				if serenityActive then
					local extra = GROWTH_INTERVAL * (serenitySpeed - 1)
					save.PlantedAt = math.max(0, save.PlantedAt - extra)
					if save.WateredAt then
						save.WateredAt = math.max(0, save.WateredAt - extra)
					end
					plotSaves[plotId] = save
				end

				local newState = buildState(plotId, save, ownerUserId, crop)
				local stageChanged = newState.Stage ~= state.Stage
				plotStates[plotId] = newState

				-- While Serenity is speeding growth, refresh the owner's remaining
				-- time even when the stage has not changed yet.
				if stageChanged or serenityActive then
					if stageChanged then
						updatePlotVisual(plotId)
					end
					local owner = getOwner(plotId)
					if owner then
						sendPlot(owner, newState)
						if stageChanged and newState.Stage == "Mature" then
							toast(owner, `Your {crop.DisplayName} is ready to harvest.`, "success")
						end
					end
				end
			end
		end
	end
end

function FarmingService.getPlotsForPlayer(player: Player): { [string]: Types.PlotState }
	local result: { [string]: Types.PlotState } = {}
	for plotId, state in plotStates do
		if plotOwners[plotId] == player.UserId then
			result[plotId] = copyState(state)
		end
	end
	return result
end

-- LandService calls this once per expansion plot after a zone is claimed.
-- The returned plot id is stable and is what the player's save uses.
function FarmingService.registerExpansionPlot(position: Vector3, zoneId: string, index: number): string?
	local dataFolder = Workspace:FindFirstChild(FARM_FOLDER_NAME)
	if not dataFolder or not dataFolder:IsA("Folder") then
		return nil
	end
	local plotId = `plot_{zoneId}_{index}`
	if plots[plotId] then
		return plotId
	end
	createExpansionPlot(position, plotId, zoneId)
	return plotId
end

function FarmingService.getPlotZone(plotId: string): string?
	return plotZones[plotId]
end

function FarmingService.refreshPlotForOwner(player: Player)
	restorePlayerPlots(player)
end

function FarmingService.init()
	if initialised then
		return
	end
	initialised = true

	ensureFarmPlots()

	CollectionService:GetInstanceAddedSignal(PLOT_TAG):Connect(function(instance)
		local part = asPlotPart(instance)
		if part then
			registerPlot(part)
		end
	end)

	DataService.onPlayerDataLoaded(function(player: Player)
		restorePlayerPlots(player)
	end)
	-- In case a profile finished loading before this service registered.
	DataService.forEachLoadedPlayer(function(player: Player)
		restorePlayerPlots(player)
	end)
	Players.PlayerRemoving:Connect(releasePlayerPlots)

	Net.on(Net.Events.PlantRequest, function(player: Player, plotId: any, seedId: any)
		plant(player, plotId, seedId)
	end)

	Net.on(Net.Events.WaterRequest, function(player: Player, plotId: any, toolId: any)
		water(player, plotId, toolId)
	end)

	Net.on(Net.Events.HarvestRequest, function(player: Player, plotId: any)
		harvest(player, plotId)
	end)

	task.spawn(growthLoop)
	task.spawn(weatherLoop)
end

return FarmingService
