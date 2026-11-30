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

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)

local FARM_FOLDER_NAME = "FarmPlots"
local PLOT_TAG = "FarmPlot"
local PLOT_SIZE = Vector3.new(8, 1, 8)
local GROWTH_INTERVAL = 1

local SOIL_DRY = Color3.fromRGB(112, 84, 60)
local SOIL_WET = Color3.fromRGB(70, 54, 41)
local STEM_GREEN = Color3.fromRGB(102, 145, 94)
local LEAF_GREEN = Color3.fromRGB(117, 158, 104)

local PLOT_POSITIONS: { Vector3 } = {
	Vector3.new(-12, 0.5, -12),
	Vector3.new(12, 0.5, -12),
	Vector3.new(-12, 0.5, 0),
	Vector3.new(12, 0.5, 0),
	Vector3.new(-12, 0.5, 12),
	Vector3.new(12, 0.5, 12),
}

local plots: { [string]: BasePart } = {}
local plotOwners: { [string]: number } = {}
local plotSaves: { [string]: Types.PlotSave } = {}
local plotStates: { [string]: Types.PlotState } = {}
local initialised = false

local FarmingService = {}

local function toast(player: Player, message: string, tone: Types.ToastTone?)
	Net.fireClient(player, Net.Events.Toast, message, tone or "info")
end

local function emptyState(plotId: string): Types.PlotState
	return {
		Id = plotId,
		OwnerUserId = 0,
		Stage = "Empty",
		Progress = 0,
		IsWatered = false,
		RemainingSeconds = 0,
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

local function buildState(
	plotId: string,
	save: Types.PlotSave,
	ownerUserId: number,
	crop: Types.CropDef
): Types.PlotState
	local now = os.time()
	local beforeWater = math.max(0, now - save.PlantedAt)
	local effectiveElapsed = beforeWater

	if save.WateredAt then
		local preWater = math.max(0, save.WateredAt - save.PlantedAt)
		local postWater = math.max(0, now - save.WateredAt)
		effectiveElapsed = preWater + postWater * crop.WaterSpeedMultiplier
	end

	local progress = math.clamp(effectiveElapsed / crop.GrowthTimeSeconds, 0, 1)
	local stage: Types.PlotStage = getCropStage(crop, progress)

	local matureAt: number
	if save.WateredAt then
		local preWater = math.max(0, save.WateredAt - save.PlantedAt)
		local remainingGrowth = math.max(0, crop.GrowthTimeSeconds - preWater)
		matureAt = save.WateredAt + remainingGrowth / crop.WaterSpeedMultiplier
	else
		matureAt = save.PlantedAt + crop.GrowthTimeSeconds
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
	}
end

local function makeCropPart(name: string, parent: Model, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function ensureCropVisual(plot: BasePart): Model
	local existing = plot:FindFirstChild("CropVisual")
	if existing and existing:IsA("Model") then
		return existing
	end

	local model = Instance.new("Model")
	model.Name = "CropVisual"

	local stem = makeCropPart("Stem", model, Enum.Material.Grass)
	stem.Color = STEM_GREEN

	local leafLeft = makeCropPart("LeafLeft", model, Enum.Material.Grass)
	leafLeft.Color = LEAF_GREEN

	local leafRight = makeCropPart("LeafRight", model, Enum.Material.Grass)
	leafRight.Color = LEAF_GREEN

	local bloom = makeCropPart("Bloom", model, Enum.Material.SmoothPlastic)
	bloom.Shape = Enum.PartType.Ball

	model.PrimaryPart = stem
	model.Parent = plot
	return model
end

local function getVisualPart(model: Model, name: string): BasePart
	local part = model:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		return part
	end
	error(`[FarmingService] CropVisual is missing part "{name}"`)
end

local function clearCropVisual(plot: BasePart)
	local visual = plot:FindFirstChild("CropVisual")
	if visual then
		visual:Destroy()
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

	local model = ensureCropVisual(plot)
	local stem = getVisualPart(model, "Stem")
	local bloom = getVisualPart(model, "Bloom")
	local leafLeft = getVisualPart(model, "LeafLeft")
	local leafRight = getVisualPart(model, "LeafRight")

	local base = plot.CFrame * CFrame.new(0, plot.Size.Y / 2 + 0.03, 0)
	local stemHeight: number
	local bloomSize: number
	local bloomTransparency: number
	local leafTransparency: number

	if state.Stage == "Sprout" then
		stemHeight = 0.6
		bloomSize = 0.001
		bloomTransparency = 1
		leafTransparency = 1
	elseif state.Stage == "Growing" then
		stemHeight = 1.4
		bloomSize = 0.65
		bloomTransparency = 0
		leafTransparency = 0
	else
		stemHeight = 2.1
		bloomSize = 1.3
		bloomTransparency = 0
		leafTransparency = 0
	end

	stem.Size = Vector3.new(0.22, stemHeight, 0.22)
	stem.CFrame = base * CFrame.new(0, stemHeight / 2, 0)

	bloom.Color = crop.AccentColor
	bloom.Size = Vector3.new(bloomSize, bloomSize, bloomSize)
	bloom.CFrame = base * CFrame.new(0, stemHeight + bloomSize / 2 + 0.04, 0)
	bloom.Transparency = bloomTransparency

	local leafY = stemHeight * 0.55
	leafLeft.Size = Vector3.new(0.8, 0.07, 0.38)
	leafLeft.CFrame = base * CFrame.new(-0.38, leafY, 0) * CFrame.Angles(0, 0, math.rad(28))
	leafLeft.Transparency = leafTransparency

	leafRight.Size = Vector3.new(0.8, 0.07, 0.38)
	leafRight.CFrame = base * CFrame.new(0.38, leafY, 0) * CFrame.Angles(0, 0, math.rad(-28))
	leafRight.Transparency = leafTransparency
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

local function createPlot(folder: Folder, index: number)
	local plot = Instance.new("Part")
	plot.Name = `Plot_{index}`
	plot.Size = PLOT_SIZE
	plot.Position = PLOT_POSITIONS[index]
	plot.Anchored = true
	plot.CanCollide = true
	plot.CanTouch = false
	plot.Material = Enum.Material.Ground
	plot.Color = SOIL_DRY
	plot.TopSurface = Enum.SurfaceType.Smooth
	plot.BottomSurface = Enum.SurfaceType.Smooth
	plot:SetAttribute("PlotId", `plot_{index}`)
	plot.Parent = folder
	registerPlot(plot, `plot_{index}`)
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
				plotSaves[plotId] = {
					SeedId = save.SeedId,
					PlantedAt = save.PlantedAt,
					WateredAt = save.WateredAt,
				}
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

	local ownerUserId = plotOwners[plotId]
	if ownerUserId and ownerUserId ~= player.UserId then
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

	if not InventoryService.has(player, seedId, 1) then
		toast(player, "You do not have that seed in your satchel.", "error")
		return
	end

	if not InventoryService.remove(player, seedId, 1, false) then
		toast(player, "Could not plant that seed.", "error")
		return
	end

	local now = os.time()
	local save: Types.PlotSave = {
		SeedId = seedId,
		PlantedAt = now,
	}
	data.Plots[plotId] = save
	plotOwners[plotId] = player.UserId
	plotSaves[plotId] = save
	local newState = buildState(plotId, save, player.UserId, crop)
	plotStates[plotId] = newState
	updatePlotVisual(plotId)
	InventoryService.sync(player)
	sendPlot(player, newState)
	toast(player, `Planted {crop.DisplayName}.`, "success")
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

	local ownerUserId = plotOwners[plotId]
	if ownerUserId ~= player.UserId then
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

	save.WateredAt = os.time()
	data.Plots[plotId] = save
	plotSaves[plotId] = save
	local newState = buildState(plotId, save, player.UserId, crop)
	plotStates[plotId] = newState
	updatePlotVisual(plotId)
	sendPlot(player, newState)
	toast(player, `Watered {crop.DisplayName}. Growth accelerated!`, "success")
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

	if plotOwners[plotId] ~= player.UserId then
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

	local amount = math.max(1, math.floor(crop.Yield))
	if not InventoryService.add(player, crop.CropId, amount, false) then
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
	toast(player, `Harvested {amount}x {crop.DisplayName}.`, "success")
end

local function growthLoop()
	while true do
		task.wait(GROWTH_INTERVAL)

		for plotId, save in plotSaves do
			local state = plotStates[plotId]
			local ownerUserId = plotOwners[plotId]
			local crop = ItemsConfig.getCropBySeed(save.SeedId)
			if state and ownerUserId and crop then
				local newState = buildState(plotId, save, ownerUserId, crop)
				local stageChanged = newState.Stage ~= state.Stage
				plotStates[plotId] = newState

				if stageChanged then
					updatePlotVisual(plotId)
					local owner = getOwner(plotId)
					if owner then
						sendPlot(owner, newState)
						if newState.Stage == "Mature" then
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
end

return FarmingService
