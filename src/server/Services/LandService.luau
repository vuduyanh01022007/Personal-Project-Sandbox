--!strict
-- Phase 4 land expansion. Two scenic zones are gated behind Coins + Phase 3
-- materials. The server owns ownership, barriers, and plot registration so a
-- client can never farm a zone it has not claimed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local LandConfig = require(Config:WaitForChild("LandConfig"))
local EconomyConfig = require(Config:WaitForChild("EconomyConfig"))

local Utils = Shared:WaitForChild("Utils")
local Proximity = require(Utils:WaitForChild("Proximity"))

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local FarmingService = require(script.Parent.FarmingService)

local LandService = {}

local ZONE_FOLDER_NAME = "ExpansionZones"
local zoneModels: { [string]: Model } = {}
local plotsSpawned: { [string]: boolean } = {}
local initialised = false

local WOOD = Color3.fromRGB(132, 99, 67)
local WOOD_DARK = Color3.fromRGB(96, 71, 48)
local ROPE = Color3.fromRGB(198, 174, 133)
local STONE = Color3.fromRGB(124, 124, 118)
local GRASS = Color3.fromRGB(92, 132, 76)

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = canCollide ~= false
	part.CanTouch = false
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function makeLabelBoard(parent: Instance, cframe: CFrame, text: string)
	local board = makePart(parent, "DeedBoard", Vector3.new(5.4, 2.4, 0.35), cframe, Color3.fromRGB(236, 226, 204), Enum.Material.WoodPlanks)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "DeedText"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(540, 240)
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = Color3.fromRGB(58, 56, 50)
	label.Text = text
	label.Parent = gui
	return board
end

local function plotPositions(zone: Types.LandZoneDef): { Vector3 }
	return LandConfig.plotPositions(zone)
end

local function spawnPlots(zone: Types.LandZoneDef)
	if plotsSpawned[zone.Id] then
		return
	end
	plotsSpawned[zone.Id] = true
	for index, position in plotPositions(zone) do
		FarmingService.registerExpansionPlot(position, zone.Id, index)
	end
end

local function buildCliffsidePlatform(model: Model, zone: Types.LandZoneDef)
	local baseY = 1
	local topY = zone.Center.Y - 0.5
	makePart(
		model,
		"TerraceBase",
		Vector3.new(38, topY - baseY, 32),
		CFrame.new(zone.Center.X, baseY + (topY - baseY) / 2, zone.Center.Z),
		STONE,
		Enum.Material.Cobblestone
	)
	makePart(
		model,
		"TerraceGrass",
		Vector3.new(38.4, 0.6, 32.4),
		CFrame.new(zone.Center.X, topY - 0.3, zone.Center.Z),
		GRASS,
		Enum.Material.Grass
	)
	for _, offset in {
		Vector3.new(-15.9, 0, -12.9),
		Vector3.new(15.9, 0, -12.9),
		Vector3.new(-15.9, 0, 12.9),
		Vector3.new(15.9, 0, 12.9),
	} do
		makePart(
			model,
			"RimStone",
			Vector3.new(4.2, 2.4, 4.2),
			CFrame.new(zone.Center.X + offset.X, topY + 0.4, zone.Center.Z + offset.Z) * CFrame.Angles(0, math.rad(offset.X + offset.Z), 0),
			Color3.fromRGB(112, 112, 106),
			Enum.Material.Rock
		)
	end

	-- Four broad stone steps so the terrace can be walked up comfortably.
	for step = 1, 4 do
		local stepY = baseY + (topY - baseY) * (step / 4)
		makePart(
			model,
			"TerraceStep",
			Vector3.new(6.5, 1.2, 2.6),
			CFrame.new(zone.Center.X - 21.5, stepY, zone.Center.Z - 6 + step * 2.6),
			STONE,
			Enum.Material.Cobblestone
		)
	end
end

local function buildCoastalPatch(model: Model, zone: Types.LandZoneDef)
	local width = 44
	local depth = 28
	local topY = zone.Center.Y - 0.5
	makePart(
		model,
		"OrchardSoil",
		Vector3.new(width, 0.5, depth),
		CFrame.new(zone.Center.X, 1.05, zone.Center.Z),
		Color3.fromRGB(105, 128, 74),
		Enum.Material.Grass
	)
	-- Low slate curb. After the zone is claimed the rope fence is removed, and
	-- without this the grass bed reads as part of the baseplate.
	for _, z in { -depth / 2, depth / 2 } do
		makePart(
			model,
			"OrchardRim",
			Vector3.new(width + 0.6, 0.5, 0.6),
			CFrame.new(zone.Center.X, topY + 0.1, zone.Center.Z + z),
			STONE,
			Enum.Material.Slate
		)
	end
	for _, x in { -width / 2, width / 2 } do
		makePart(
			model,
			"OrchardRim",
			Vector3.new(0.6, 0.5, depth),
			CFrame.new(zone.Center.X + x, topY + 0.1, zone.Center.Z),
			STONE,
			Enum.Material.Slate
		)
	end
	for index = 1, 4 do
		local x = zone.Center.X - 16.5 + (index - 1) * 11
		makePart(
			model,
			"OrchardStone",
			Vector3.new(2.2, 1.1, 2.2),
			CFrame.new(x, 1.5, zone.Center.Z - 12),
			Color3.fromRGB(146, 142, 132),
			Enum.Material.Rock
		)
	end
end

local function buildFence(zone: Types.LandZoneDef, gate: Model)
	local width = if zone.Id == "zone_cliffside_farm" then 38 else 44
	local depth = if zone.Id == "zone_cliffside_farm" then 32 else 28
	local topY = zone.Center.Y - 0.5
	local corners = {
		Vector3.new(zone.Center.X - width / 2, topY, zone.Center.Z - depth / 2),
		Vector3.new(zone.Center.X + width / 2, topY, zone.Center.Z - depth / 2),
		Vector3.new(zone.Center.X + width / 2, topY, zone.Center.Z + depth / 2),
		Vector3.new(zone.Center.X - width / 2, topY, zone.Center.Z + depth / 2),
	}
	for index, corner in corners do
		-- The fence is decorative: physical blocking is shared between players,
		-- so the server gates the land through planting rules instead.
		makePart(gate, "FencePost", Vector3.new(0.7, 4.4, 0.7), CFrame.new(corner), WOOD_DARK, Enum.Material.Wood, false)
		local nextCorner = corners[(index % #corners) + 1]
		local midpoint = (corner + nextCorner) * 0.5
		local length = (nextCorner - corner).Magnitude
		local angle = math.atan2(nextCorner.Z - corner.Z, nextCorner.X - corner.X)
		makePart(
			gate,
			"FenceRail",
			Vector3.new(length, 0.18, 0.18),
			CFrame.new(midpoint + Vector3.new(0, 2.6, 0)) * CFrame.Angles(0, -angle, 0),
			WOOD,
			Enum.Material.Wood,
			false
		)
		makePart(
			gate,
			"FenceRope",
			Vector3.new(length, 0.1, 0.1),
			CFrame.new(midpoint + Vector3.new(0, 1.8, 0)) * CFrame.Angles(0, -angle, 0),
			ROPE,
			Enum.Material.Fabric,
			false
		)
	end
end

local function buildDeedSign(zone: Types.LandZoneDef, parent: Instance)
	-- Keep the deed post on the terrace but in front of the plot grid. The old
	-- spot sat inside the first plot and clipped the planter and crop.
	local depth = if zone.Id == "zone_cliffside_farm" then 32 else 28
	local signZ = zone.Center.Z + depth / 2 - 2
	local sign = makePart(parent, "LandDeedSign", Vector3.new(0.5, 5.2, 0.5), CFrame.new(zone.Center.X, zone.Center.Y + 1.4, signZ), WOOD_DARK, Enum.Material.Wood)
	local boardCFrame = CFrame.new(sign.Position + Vector3.new(0, 1.9, -0.35)) * CFrame.Angles(0, 0, 0)
	local board = makeLabelBoard(parent, boardCFrame * CFrame.Angles(0, math.rad(180), 0), zone.DisplayName)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ClaimLand"
	prompt.ActionText = "Inspect Land"
	prompt.ObjectText = zone.DisplayName
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = board
	return prompt
end

local function buildZone(zone: Types.LandZoneDef)
	local existing = Workspace:FindFirstChild(ZONE_FOLDER_NAME)
	local root: Folder
	if existing and existing:IsA("Folder") then
		root = existing
	else
		root = Instance.new("Folder")
		root.Name = ZONE_FOLDER_NAME
		root.Parent = Workspace
	end

	local model = Instance.new("Model")
	model.Name = zone.Id
	model:SetAttribute("ZoneId", zone.Id)
	model.Parent = root
	zoneModels[zone.Id] = model

	if zone.Id == "zone_cliffside_farm" then
		buildCliffsidePlatform(model, zone)
	else
		buildCoastalPatch(model, zone)
	end

	local gate = Instance.new("Model")
	gate.Name = "LockedBarrier"
	gate.Parent = model
	buildFence(zone, gate)

	local prompt = buildDeedSign(zone, model)
	prompt.Triggered:Connect(function(player: Player)
		if player.Parent then
			Net.fireClient(player, Net.Events.OpenPanel, "Land")
		end
	end)
end

local function syncZones(player: Player)
	local data = DataService.getData(player)
	if data then
		for zoneId, owned in data.UnlockedZones do
			if owned then
				local zone = LandConfig.getZone(zoneId)
				if zone then
					spawnPlots(zone)
				end
			end
		end
	end
	-- Expansion plots are registered after FarmingService restored this player,
	-- so re-run the restore now that the plots exist on this server.
	FarmingService.refreshPlotForOwner(player)

	Net.fireClient(player, Net.Events.ZonesSync, {
		Unlocked = if data then data.UnlockedZones else {},
	})
end

local function hasMaterials(player: Player, materials: { [string]: number }): boolean
	for itemId, needed in materials do
		if InventoryService.count(player, itemId) < needed then
			return false
		end
	end
	return true
end

local function unlock(player: Player, rawZoneId: any)
	if typeof(rawZoneId) ~= "string" then
		return
	end
	local zone = LandConfig.getZone(rawZoneId)
	if not zone then
		return
	end
	local data = DataService.getData(player)
	if not data then
		Net.fireClient(player, Net.Events.Toast, "Your deed book is still being unpacked.", "info")
		return
	end
	if data.UnlockedZones[zone.Id] then
		Net.fireClient(player, Net.Events.Toast, "You already own this land.", "info")
		return
	end
	if not Proximity.isNear(player, zone.Center, 24) then
		Net.fireClient(player, Net.Events.Toast, "Walk up to the deed sign to claim this land.", "info")
		return
	end
	if data.Coins - zone.Cost < EconomyConfig.MinimumCoins then
		Net.fireClient(
			player,
			Net.Events.Toast,
			`You need {zone.Cost + EconomyConfig.MinimumCoins - data.Coins} more Coins to claim {zone.DisplayName} (and keep {EconomyConfig.MinimumCoins} in reserve).`,
			"error"
		)
		return
	end
	if not hasMaterials(player, zone.Materials) then
		Net.fireClient(player, Net.Events.Toast, "You are missing the deed materials for this land.", "error")
		return
	end

	local removed: { [string]: number } = {}
	for itemId, needed in zone.Materials do
		if not InventoryService.remove(player, itemId, needed, false) then
			for removedId, removedCount in removed do
				InventoryService.add(player, removedId, removedCount, false)
			end
			InventoryService.sync(player)
			Net.fireClient(player, Net.Events.Toast, "The claim could not be completed.", "error")
			return
		end
		removed[itemId] = needed
	end
	data.Coins -= zone.Cost
	data.UnlockedZones[zone.Id] = true

	spawnPlots(zone)
	FarmingService.refreshPlotForOwner(player)

	Net.fireClient(player, Net.Events.CoinsChanged, data.Coins)
	InventoryService.sync(player)
	syncZones(player)
	Net.fireClient(player, Net.Events.Toast, `Claimed {zone.DisplayName}! {zone.PlotCount} new plots are ready.`, "success")
end

function LandService.init()
	if initialised then
		return
	end
	initialised = true

	for _, zone in LandConfig.Zones do
		buildZone(zone)
	end

	Net.on(Net.Events.LandUnlockRequest, unlock)
	DataService.onPlayerDataLoaded(function(player: Player)
		syncZones(player)
	end)
	DataService.forEachLoadedPlayer(function(player: Player)
		syncZones(player)
	end)
	print("[SaltpineCove][Land] expansion zones ready")
end

return LandService
