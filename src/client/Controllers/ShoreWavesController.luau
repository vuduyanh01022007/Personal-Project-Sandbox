--!strict
-- Ocean shoreline + ambient renderer. Purely visual; the server owns water
-- parts, FishingZone/FishingRegion attributes, landmarks, hotspots, and all
-- gameplay authority. Client work here is cheap offset/tween only:
--   - coherent swell on the tiled region water
--   - foam / breakers / sea ripples scaled by weather (storm chop, rain pocks)
--   - buoys, lighthouse beam, plankton (night), seagulls, dolphins, whale
--     spout, reef turtles, kelp sway, hotspot ripples.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local AtmosphereConfig = require(Config:WaitForChild("AtmosphereConfig"))
local OceanConfig = require(Config:WaitForChild("OceanConfig"))

local SettingsController = require(script.Parent.SettingsController)
local AtmosphereController = require(script.Parent.AtmosphereController)
local SoundController = require(script.Parent.SoundController)

local ShoreWavesController = {}

type WaveState = {
	Part: BasePart,
	Base: CFrame,
	Phase: number,
	Speed: number,
	Travel: number,
}

type WaterState = { Part: BasePart, Base: CFrame, Index: number }

type HorizonState = { Part: BasePart, Base: CFrame }

type RippleState = { Part: BasePart, Base: CFrame, Phase: number, Speed: number, Travel: number }

type BobState = { Part: BasePart, Base: Vector3, Phase: number, Amp: number, DriftX: number, DriftZ: number }

type BuoyState = { Model: Model, Base: CFrame, Phase: number, Amp: number }

type PlanktonState = { Part: BasePart, Phase: number, BaseX: number, BaseY: number, BaseZ: number }

type OrbitState = {
	Model: Model,
	Primary: BasePart,
	Phase: number,
	Radius: number,
	Speed: number,
	CenterX: number,
	CenterZ: number,
	BaseY: number,
}

type BeamState = { Part: BasePart, PivotX: number, PivotY: number, PivotZ: number, Length: number }

type KelpState = { Part: BasePart, Base: CFrame, Phase: number }

type DolphinState = { Model: Model, Primary: BasePart, Base: Vector3, Phase: number, Forward: Vector3 }

type GullState = { Model: Model, Primary: BasePart, Center: Vector3, Phase: number, Radius: number }

type WhaleState = { Model: Model, Primary: BasePart, Plumes: { BasePart }, Base: Vector3 }

type PockState = { Part: BasePart, Base: Vector3, Phase: number, Life: number }

local waterParts: { WaterState } = {}
local horizonParts: { HorizonState } = {}
local waterSurfaceY: number? = nil
local wetSandTopY: number? = nil
local breakers: { WaveState } = {}
local ripples: { RippleState } = {}
local foam: BasePart? = nil
local foamBase: CFrame? = nil
local foamBaseTransparency = 0.55
local foamInset: BasePart? = nil
local foamInsetBase: CFrame? = nil

local bobbing: { BobState } = {}
local buoyModels: { BuoyState } = {}
local plankton: { PlanktonState } = {}
local beams: { BeamState } = {}
local kelp: { KelpState } = {}
local dolphins: { DolphinState } = {}
local gulls: { GullState } = {}
local turtles: { OrbitState } = {}
local whale: WhaleState? = nil
local hotspotRings: { { Part: BasePart, Base: CFrame, Phase: number, Ring: number, SizeX: number, SizeZ: number } } = {}
local hotspotBubbles: { BobState } = {}
local reefGlows: { { Part: BasePart, Phase: number } } = {}

local wavesEnabled = true
local weatherEffectsEnabled = true
local graphicsQuality: "High" | "Lite" = "High"
local started = false
local collected = false
local shoreReady = false
local expectedWaterTiles: number? = nil
local lastRefresh = 0
local dolphinSoundAt = 0
local pocks: { PockState } = {}
local pockFolder: Folder? = nil
local pockRng = Random.new(20261201)
local localFolder: Folder? = nil

local POCK_COUNT = 26

local function localFolderRef(): Folder
	if localFolder and localFolder.Parent then
		return localFolder
	end
	local existing = Workspace:FindFirstChild("SaltpineOceanLocal")
	if existing and existing:IsA("Folder") then
		localFolder = existing
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "SaltpineOceanLocal"
	folder.Parent = Workspace
	localFolder = folder
	return folder
end

local function ensurePocks()
	if pockFolder and pockFolder.Parent then
		return
	end
	pocks = {}
	local folder = Instance.new("Folder")
	folder.Name = "RainPocks"
	folder.Parent = localFolderRef()
	pockFolder = folder
	for index = 1, POCK_COUNT do
		local p = Instance.new("Part")
		p.Name = `RainPock{index}`
		p.Size = Vector3.new(0.55, 0.03, 0.4)
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
		p.Color = Color3.fromRGB(226, 246, 248)
		p.Transparency = 1
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = folder
		local state: PockState = {
			Part = p,
			Base = Vector3.new(0, -100, 0),
			Phase = pockRng:NextNumber(0, 1),
			Life = 0.4 + pockRng:NextNumber(0, 0.5),
		}
		table.insert(pocks, state)
	end
end

local function hideDecorative()
	if foam then
		foam.Transparency = 1
	end
	if foamInset then
		foamInset.Transparency = 1
	end
	for _, wave in breakers do
		wave.Part.Transparency = 1
		wave.Part.CFrame = wave.Base
		local baseX = wave.Part:GetAttribute("BaseSizeX")
		if typeof(baseX) == "number" then
			wave.Part.Size = Vector3.new(baseX, wave.Part.Size.Y, wave.Part.Size.Z)
		end
	end
	for _, ripple in ripples do
		ripple.Part.Transparency = 1
		ripple.Part.CFrame = ripple.Base
	end
end

-- Keep the shoreline readable while waves are off: water stays where the map
-- put it, and only the animated foam, breakers, and ripples disappear.
local function settleWater()
	for _, water in waterParts do
		water.Part.CFrame = water.Base
		local baseTransparency = water.Part:GetAttribute("BaseTransparency")
		water.Part.Transparency = if typeof(baseTransparency) == "number" then baseTransparency else 0.3
	end
	for _, horizon in horizonParts do
		horizon.Part.CFrame = horizon.Base
	end
	if foam and foamBase then
		foam.CFrame = foamBase
		foam.Transparency = foamBaseTransparency
	end
	if foamInset and foamInsetBase then
		foamInset.CFrame = foamInsetBase
		foamInset.Transparency = 0.76
	end
	hideDecorative()
	for _, pock in pocks do
		pock.Part.Transparency = 1
	end
end

local function resetLists()
	waterParts = {}
	horizonParts = {}
	waterSurfaceY = nil
	wetSandTopY = nil
	expectedWaterTiles = nil
	breakers = {}
	ripples = {}
	bobbing = {}
	buoyModels = {}
	plankton = {}
	beams = {}
	kelp = {}
	dolphins = {}
	gulls = {}
	turtles = {}
	whale = nil
	hotspotRings = {}
	hotspotBubbles = {}
	reefGlows = {}
end

local function attributeVector(part: BasePart, xName: string, yName: string, zName: string): Vector3?
	local x = part:GetAttribute(xName)
	local y = part:GetAttribute(yName)
	local z = part:GetAttribute(zName)
	if typeof(x) == "number" and typeof(y) == "number" and typeof(z) == "number" then
		return Vector3.new(x, y, z)
	end
	return nil
end

local function collectFromCoastalShore()
	local zones = Workspace:FindFirstChild("ExplorationZones")
	local coast = zones and zones:FindFirstChild("CoastalShore")
	if not coast then
		return
	end

	local shoreFoam = coast:FindFirstChild("ShoreFoam")
	if shoreFoam and shoreFoam:IsA("BasePart") then
		foam = shoreFoam
		-- Prefer the builder's stored anchor over the live CFrame so a retry
		-- can never capture an already-animated position as the new base.
		local anchor = attributeVector(shoreFoam, "WaveBaseX", "WaveBaseY", "WaveBaseZ")
		foamBase = if anchor then CFrame.new(anchor) else shoreFoam.CFrame
		local stored = shoreFoam:GetAttribute("WaveBaseTransparency")
		if typeof(stored) == "number" then
			foamBaseTransparency = stored
		end
	end
	local inset = coast:FindFirstChild("ShoreFoamInset")
	if inset and inset:IsA("BasePart") then
		foamInset = inset
		local anchor = attributeVector(inset, "WaveBaseX", "WaveBaseY", "WaveBaseZ")
		foamInsetBase = if anchor then CFrame.new(anchor) else inset.CFrame
	end
	local wetSand = coast:FindFirstChild("WetSand")
	if wetSand and wetSand:IsA("BasePart") then
		wetSandTopY = wetSand.Position.Y + wetSand.Size.Y * 0.5
	end

	for _, child in coast:GetChildren() do
		if child:IsA("BasePart") and child.Name == "ShoreWave" then
			local phase = child:GetAttribute("WavePhase")
			local speed = child:GetAttribute("WaveSpeed")
			local travel = child:GetAttribute("WaveTravel")
			local anchor = attributeVector(child, "WaveBaseX", "WaveBaseY", "WaveBaseZ")
			table.insert(breakers, {
				Part = child,
				Base = if anchor then CFrame.new(anchor) else child.CFrame,
				Phase = if typeof(phase) == "number" then phase else 0,
				Speed = if typeof(speed) == "number" then speed else 1,
				Travel = if typeof(travel) == "number" then travel else 10,
			})
		elseif child:IsA("BasePart") and child.Name == "SeaRipple" then
			local phase = child:GetAttribute("RipplePhase")
			local speed = child:GetAttribute("RippleSpeed")
			local travel = child:GetAttribute("RippleTravel")
			local anchor = attributeVector(child, "RippleBaseX", "RippleBaseY", "RippleBaseZ")
			local yaw = child:GetAttribute("RippleYaw")
			local base = if anchor
				then CFrame.new(anchor) * CFrame.Angles(0, if typeof(yaw) == "number" then yaw else 0, 0)
				else child.CFrame
			table.insert(ripples, {
				Part = child,
				Base = base,
				Phase = if typeof(phase) == "number" then phase else 0,
				Speed = if typeof(speed) == "number" then speed else 1,
				Travel = if typeof(travel) == "number" then travel else 14,
			})
		end
	end

	-- Water slabs live in CoastalShore/Water, tagged FishingZone and named
	-- SeaWater_{col}_{row}.
	local waterFolder = coast:FindFirstChild("Water")
	if waterFolder then
		local tileCount = waterFolder:GetAttribute("TileCount")
		if typeof(tileCount) == "number" then
			expectedWaterTiles = tileCount
		end
		local index = 0
		for _, child in waterFolder:GetChildren() do
			if child:IsA("BasePart") and child.Name:sub(1, 9) == "SeaWater" and child:GetAttribute("FishingRegion") ~= nil then
				index += 1
				local baseTransparency = child.Transparency
				child:SetAttribute("BaseTransparency", baseTransparency)
				local base = child.CFrame
				if waterSurfaceY == nil then
					waterSurfaceY = base.Position.Y + child.Size.Y * 0.5
				end
				table.insert(waterParts, { Part = child, Base = base, Index = index })
			elseif child:IsA("BasePart") and (child.Name == "SeaHorizon" or child.Name == "SeaHorizonSide") then
				table.insert(horizonParts, { Part = child, Base = child.CFrame })
			end
		end
	end
	if waterSurfaceY == nil and foamBase then
		waterSurfaceY = foamBase.Position.Y - 0.21
	end
	if wetSandTopY == nil and waterSurfaceY then
		wetSandTopY = waterSurfaceY + 0.18
	end
end

local function collectTagged()
	for _, part in CollectionService:GetTagged("BobbingFloat") do
		if part:IsA("BasePart") then
			local phase = part:GetAttribute("BobPhase")
			local baseY = part:GetAttribute("BobBaseY")
			local amp = part:GetAttribute("BobAmp")
			local driftX = part:GetAttribute("DriftX")
			local driftZ = part:GetAttribute("DriftZ")
			table.insert(bobbing, {
				Part = part,
				Base = Vector3.new(part.Position.X, if typeof(baseY) == "number" then baseY else part.Position.Y, part.Position.Z),
				Phase = if typeof(phase) == "number" then phase else 0,
				Amp = if typeof(amp) == "number" then amp else 0.09,
				DriftX = if typeof(driftX) == "number" then driftX else 0,
				DriftZ = if typeof(driftZ) == "number" then driftZ else 0,
			})
		end
	end
	for _, model in CollectionService:GetTagged("BobbingBuoy") do
		if model:IsA("Model") and model.PrimaryPart then
			local phase = model:GetAttribute("BobPhase")
			local amp = model:GetAttribute("BobAmp")
			table.insert(buoyModels, {
				Model = model,
				Base = model.PrimaryPart.CFrame,
				Phase = if typeof(phase) == "number" then phase else 0,
				Amp = if typeof(amp) == "number" then amp else 0.14,
			})
		end
	end

	for _, part in CollectionService:GetTagged("PlanktonSpeck") do
		if part:IsA("BasePart") then
			if part.Name == "CoralGlowTip" then
				table.insert(reefGlows, { Part = part, Phase = part.Position.X * 0.1 })
			else
				local phase = part:GetAttribute("PlanktonPhase")
				local bx = part:GetAttribute("PlanktonBaseX")
				local by = part:GetAttribute("PlanktonBaseY")
				local bz = part:GetAttribute("PlanktonBaseZ")
				table.insert(plankton, {
					Part = part,
					Phase = if typeof(phase) == "number" then phase else 0,
					BaseX = if typeof(bx) == "number" then bx else part.Position.X,
					BaseY = if typeof(by) == "number" then by else part.Position.Y,
					BaseZ = if typeof(bz) == "number" then bz else part.Position.Z,
				})
			end
		end
	end

	for _, part in CollectionService:GetTagged("RotatingBeam") do
		if part:IsA("BasePart") then
			local px = part:GetAttribute("PivotX")
			local py = part:GetAttribute("PivotY")
			local pz = part:GetAttribute("PivotZ")
			local len = part:GetAttribute("BeamLength")
			table.insert(beams, {
				Part = part,
				PivotX = if typeof(px) == "number" then px else part.Position.X,
				PivotY = if typeof(py) == "number" then py else part.Position.Y,
				PivotZ = if typeof(pz) == "number" then pz else part.Position.Z,
				Length = if typeof(len) == "number" then len else part.Size.X,
			})
		end
	end

	for _, part in CollectionService:GetTagged("KelpStrand") do
		if part:IsA("BasePart") then
			local phase = part:GetAttribute("SwayPhase")
			table.insert(kelp, {
				Part = part,
				Base = part.CFrame,
				Phase = if typeof(phase) == "number" then phase else part.Position.X * 0.13 + part.Position.Z * 0.09,
			})
		end
	end

	for _, part in CollectionService:GetTagged("HotspotRipple") do
		if part:IsA("BasePart") then
			local phase = part:GetAttribute("RipplePhase")
			local ring = part:GetAttribute("RippleRing")
			table.insert(hotspotRings, {
				Part = part,
				Base = part.CFrame,
				Phase = if typeof(phase) == "number" then phase else 0,
				Ring = if typeof(ring) == "number" then ring else 0,
				SizeX = part.Size.X,
				SizeZ = part.Size.Z,
			})
		end
	end
	for _, part in CollectionService:GetTagged("HotspotBubble") do
		if part:IsA("BasePart") then
			local phase = part:GetAttribute("BubblePhase")
			local baseY = part:GetAttribute("BubbleBaseY")
			table.insert(hotspotBubbles, {
				Part = part,
				Base = Vector3.new(part.Position.X, if typeof(baseY) == "number" then baseY else part.Position.Y, part.Position.Z),
				Phase = if typeof(phase) == "number" then phase else 0,
				Amp = 0.16,
				DriftX = 0,
				DriftZ = 0,
			})
		end
	end

	for _, model in CollectionService:GetTagged("Seagull") do
		-- The tag sits on the gull body Part, whose parent is the Model.
		if model:IsA("BasePart") then
			local parent = model.Parent
			if parent and parent:IsA("Model") then
				local phase = model:GetAttribute("GullPhase")
				local radius = model:GetAttribute("GullRadius")
				table.insert(gulls, {
					Model = parent,
					Primary = model,
					Center = model.Position,
					Phase = if typeof(phase) == "number" then phase else 0,
					Radius = if typeof(radius) == "number" then radius else 16,
				})
			end
		end
	end
	for _, model in CollectionService:GetTagged("Dolphin") do
		if model:IsA("BasePart") then
			local parent = model.Parent
			if parent and parent:IsA("Model") then
				local phase = model:GetAttribute("LeapPhase")
				table.insert(dolphins, {
					Model = parent,
					Primary = model,
					Base = model.Position,
					Phase = if typeof(phase) == "number" then phase else 0,
					Forward = Vector3.new(1, 0, 0.35).Unit,
				})
			end
		end
	end
	for _, part in CollectionService:GetTagged("Whale") do
		if part:IsA("BasePart") then
			local parent = part.Parent
			if parent and parent:IsA("Model") then
				local plumes: { BasePart } = {}
				for _, child in parent:GetChildren() do
					if child:IsA("BasePart") and child.Name == "WhalePlume" then
						table.insert(plumes, child)
					end
				end
				whale = { Model = parent, Primary = part, Plumes = plumes, Base = part.Position }
			end
		end
	end
	for _, part in CollectionService:GetTagged("SeaTurtle") do
		if part:IsA("BasePart") then
			local parent = part.Parent
			if parent and parent:IsA("Model") then
				local radius = part:GetAttribute("OrbitRadius")
				local phase = part:GetAttribute("OrbitPhase")
				local speed = part:GetAttribute("OrbitSpeed")
				local cx = part:GetAttribute("OrbitCenterX")
				local cz = part:GetAttribute("OrbitCenterZ")
				table.insert(turtles, {
					Model = parent,
					Primary = part,
					Phase = if typeof(phase) == "number" then phase else 0,
					Radius = if typeof(radius) == "number" then radius else 26,
					Speed = if typeof(speed) == "number" then speed else 0.14,
					CenterX = if typeof(cx) == "number" then cx else part.Position.X - 26,
					CenterZ = if typeof(cz) == "number" then cz else part.Position.Z,
					BaseY = part.Position.Y,
				})
			end
		end
	end
end

local function collectHotspots()
	hotspotRings = {}
	hotspotBubbles = {}
	for _, part in CollectionService:GetTagged("HotspotRipple") do
		if part:IsA("BasePart") then
			local phase = part:GetAttribute("RipplePhase")
			local ring = part:GetAttribute("RippleRing")
			table.insert(hotspotRings, {
				Part = part,
				Base = part.CFrame,
				Phase = if typeof(phase) == "number" then phase else 0,
				Ring = if typeof(ring) == "number" then ring else 0,
				SizeX = part.Size.X,
				SizeZ = part.Size.Z,
			})
		end
	end
	for _, part in CollectionService:GetTagged("HotspotBubble") do
		if part:IsA("BasePart") then
			local phase = part:GetAttribute("BubblePhase")
			local baseY = part:GetAttribute("BubbleBaseY")
			table.insert(hotspotBubbles, {
				Part = part,
				Base = Vector3.new(part.Position.X, if typeof(baseY) == "number" then baseY else part.Position.Y, part.Position.Z),
				Phase = if typeof(phase) == "number" then phase else 0,
				Amp = 0.16,
				DriftX = 0,
				DriftZ = 0,
			})
		end
	end
end

local function collect()
	if collected and shoreReady and #waterParts > 0 then
		return
	end
	resetLists()
	foam = nil
	foamBase = nil
	foamInset = nil
	foamInsetBase = nil
	collectFromCoastalShore()
	collectTagged()
	local expected = expectedWaterTiles
	local complete = foam ~= nil
		and #breakers > 0
		and #waterParts > 0
		and (expected == nil or #waterParts >= expected)
	if complete then
		collected = true
		shoreReady = true
	end
	if not wavesEnabled then
		settleWater()
	end
end

-- Weather snapshot ---------------------------------------------------------

type WeatherInfo = { storm: number, rain: number, wind: number, isNight: boolean, oceanMist: number }

local function weatherInfo(): WeatherInfo
	local state = AtmosphereController.getState()
	local isNight = false
	local kind = "Clear"
	local intensity = 0
	if state then
		kind = state.Weather
		intensity = state.Intensity
		local clock = AtmosphereController.getClock()
		isNight = AtmosphereConfig.isNightAt(clock)
	end
	local storm = if kind == "Storm" then math.max(0.65, intensity) else 0
	local rain = if kind == "Rain" or kind == "Storm" then math.max(0.45, intensity) else 0
	local wind = if kind == "Windy" then math.max(0.35, intensity) else 0
	local mist = if kind == "Mist" then 1 else 0
	return { storm = storm, rain = rain, wind = wind, isNight = isNight, oceanMist = mist }
end

-- Animation ----------------------------------------------------------------

-- Shared sea-surface height used by the water tiles and every surface decal
-- (foam, breakers, ripples) so the tide never leaves strips hovering above
-- the water or buried under the sand. Slow, low-amplitude sines keep the
-- shoreline calm and readable.
local function tideAt(clock: number): number
	return math.sin(clock * 0.15) * 0.045 + math.sin(clock * 0.06 + 1.3) * 0.02
end

local function swellAmp(info: WeatherInfo): number
	return 0.02 + info.storm * 0.055 + info.wind * 0.02
end

local function seaOffsetAt(clock: number, info: WeatherInfo, x: number, z: number): number
	return tideAt(clock)
		+ math.sin(clock * (0.42 + info.storm * 0.4) + x * 0.03 + z * 0.045) * swellAmp(info)
end

local function nominalWaterTop(): number
	if waterSurfaceY then
		return waterSurfaceY
	end
	if foamBase then
		return foamBase.Position.Y - 0.21
	end
	return OceanConfig.WaterTopOffset
end

local function surfaceTopAt(clock: number, info: WeatherInfo, x: number, z: number): number
	return nominalWaterTop() + seaOffsetAt(clock, info, x, z)
end

local function wideSurfaceTopAt(clock: number, info: WeatherInfo, z: number): number
	local top = -math.huge
	for _, x in { -216, -108, 0, 108, 216 } do
		top = math.max(top, surfaceTopAt(clock, info, x, z))
	end
	return top
end

local function smooth01(value: number): number
	local t = math.clamp(value, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Hard shoreline limits: the wash may only creep a fixed distance onto the
-- wet sand, and breakers/ripples fade out before reaching the beach.
local FOAM_LAND_REACH = 2.6
local FOAM_MAX_EDGE_Z = OceanConfig.WaterlineZ + FOAM_LAND_REACH
local INSET_LAND_REACH = 1.6
local INSET_MAX_EDGE_Z = OceanConfig.WaterlineZ + INSET_LAND_REACH
local BREAKER_STOP_Z = OceanConfig.WaterlineZ - 0.35
local RIPPLE_STOP_Z = OceanConfig.WaterlineZ - 4

local function updateWater(clock: number, info: WeatherInfo)
	local tide = tideAt(clock)
	for _, water in waterParts do
		local pos = water.Base.Position
		local offset = seaOffsetAt(clock, info, pos.X, pos.Z)
		water.Part.CFrame = water.Base + Vector3.new(0, offset, 0)
		local baseTransparency = water.Part:GetAttribute("BaseTransparency")
		local bt = if typeof(baseTransparency) == "number" then baseTransparency else 0.3
		-- Spatial phase keeps neighboring tiles in step instead of shimmering
		-- independently like a grid.
		water.Part.Transparency = bt + math.sin(clock * 0.3 + pos.X * 0.02 + pos.Z * 0.03) * 0.01 - info.storm * 0.04
	end
	for _, horizon in horizonParts do
		horizon.Part.CFrame = horizon.Base + Vector3.new(0, tide, 0)
	end

	local wetSand = wetSandTopY or (nominalWaterTop() + 0.18)
	if foam and foamBase then
		local thickness = foam.Size.Y
		local halfZ = foam.Size.Z * 0.5
		local cycle = (math.sin(clock * (0.55 + info.storm * 0.22)) + 1) * 0.5
		-- Foam washes from just offshore up onto the wet sand and retreats,
		-- with a hard cap on how far its leading edge can climb the beach.
		local advance = 0.5 + cycle * (3.0 + info.storm * 0.3) + math.max(0, tide) * 0.5
		local centerZ = math.min(foamBase.Position.Z + advance, FOAM_MAX_EDGE_Z - halfZ)
		local advanceApplied = centerZ - foamBase.Position.Z
		local shoreEdge = centerZ + halfZ
		local blend = smooth01((shoreEdge - (OceanConfig.WaterlineZ - 0.15)) / 1.15)
		local seaY = wideSurfaceTopAt(clock, info, centerZ) + thickness * 0.5 + 0.012
		local sandY = wetSand + thickness * 0.5 + 0.012
		local y = seaY + (math.max(seaY, sandY) - seaY) * blend
		foam.CFrame = foamBase + Vector3.new(0, y - foamBase.Position.Y, advanceApplied)
		foam.Transparency = math.clamp(foamBaseTransparency - cycle * 0.14, 0, 1)
	end
	if foamInset and foamInsetBase then
		local thickness = foamInset.Size.Y
		local halfZ = foamInset.Size.Z * 0.5
		local wash = (math.sin(clock * (0.46 + info.storm * 0.18) + 1.1) + 1) * 0.5
		local advance = 0.15 + wash * 1.35 + math.max(0, tide) * 0.3
		local centerZ = math.min(foamInsetBase.Position.Z + advance, INSET_MAX_EDGE_Z - halfZ)
		local advanceApplied = centerZ - foamInsetBase.Position.Z
		local shoreEdge = centerZ + halfZ
		local blend = smooth01((shoreEdge - (OceanConfig.WaterlineZ - 0.1)) / 0.7)
		local seaY = wideSurfaceTopAt(clock, info, centerZ) + thickness * 0.5 + 0.01
		local sandY = wetSand + thickness * 0.5 + 0.01
		local y = seaY + (math.max(seaY, sandY) - seaY) * blend
		foamInset.CFrame = foamInsetBase + Vector3.new(0, y - foamInsetBase.Position.Y, advanceApplied)
		foamInset.Transparency = math.clamp(0.68 + wash * 0.16, 0, 1)
	end
end

local function updateBreakers(clock: number, info: WeatherInfo)
	local amp = 1 + info.storm * 1.1 + info.wind * 0.35
	for _, wave in breakers do
		local base = wave.Base
		local pos = base.Position
		local progress = (clock * (0.22 + info.storm * 0.1) * wave.Speed + wave.Phase) % 1
		-- Clamp against the absolute waterline stop, never against the live or
		-- previously animated position, so breakers can never creep inland.
		local maxTravel = math.max(0, math.min(wave.Travel * amp, BREAKER_STOP_Z - pos.Z))
		local travel = smooth01(progress) * maxTravel
		local worldZ = pos.Z + travel
		local scale = 1 + info.storm * 0.35
		local size = wave.Part:GetAttribute("BaseSizeX")
		if typeof(size) ~= "number" then
			wave.Part:SetAttribute("BaseSizeX", wave.Part.Size.X)
			size = wave.Part.Size.X
		end
		wave.Part.Size = Vector3.new((size :: number) * scale, wave.Part.Size.Y, wave.Part.Size.Z)
		-- Ride the animated water surface all the way in; crest softly and
		-- dissolve completely at both ends so loops never pop.
		local crest = math.sin(progress * math.pi) * 0.022
		local y = surfaceTopAt(clock, info, pos.X, worldZ) + wave.Part.Size.Y * 0.5 + 0.008 + crest
		wave.Part.CFrame = base + Vector3.new(0, y - pos.Y, travel)
		local fade = math.sin(progress * math.pi)
		local peak = 0.48 - info.storm * 0.06
		wave.Part.Transparency = math.clamp(1 - fade * (1 - peak), 0, 1)
	end
end

local function updateRipples(clock: number, info: WeatherInfo)
	local amp = 1 + info.storm * 0.7 + info.wind * 0.5
	for _, ripple in ripples do
		local base = ripple.Base
		local pos = base.Position
		local progress = (clock * 0.09 * ripple.Speed + ripple.Phase) % 1
		local maxTravel = math.max(0, math.min(ripple.Travel * amp, RIPPLE_STOP_Z - pos.Z))
		local travel = smooth01(progress) * maxTravel
		local worldZ = pos.Z + travel
		local y = surfaceTopAt(clock, info, pos.X, worldZ) + ripple.Part.Size.Y * 0.5 + 0.003
		ripple.Part.CFrame = base + Vector3.new(0, y - pos.Y, travel)
		local fade = math.sin(progress * math.pi)
		ripple.Part.Transparency = math.clamp(1 - fade * 0.28, 0, 1)
	end
end

local function updateRainPocks(clock: number, dt: number, info: WeatherInfo, camera: Camera?)
	if not weatherEffectsEnabled or not camera then
		for _, pock in pocks do
			pock.Part.Transparency = 1
		end
		return
	end
	local active = info.rain > 0.05
	if not active then
		for _, pock in pocks do
			pock.Part.Transparency = 1
		end
		return
	end
	local camPos = camera.CFrame.Position
	local count = if graphicsQuality == "Lite" then math.floor(POCK_COUNT * 0.5) else POCK_COUNT
	-- Only pock the water where the camera can actually see ocean.
	local overOcean = camPos.Z < -140
	for index, pock in pocks do
		if index > count or not overOcean then
			pock.Part.Transparency = 1
			continue
		end
		pock.Life -= dt
		if pock.Life <= 0 then
			pock.Life = 0.5 + pockRng:NextNumber(0, 0.5)
			local x = camPos.X + pockRng:NextNumber(-48, 48)
			local z = camPos.Z - pockRng:NextNumber(18, 80)
			local waterY = 0.45
			local coastWater = Workspace:FindFirstChild("ExplorationZones")
			if coastWater then
				local coast = coastWater:FindFirstChild("CoastalShore")
				if coast then
					local wf = coast:FindFirstChild("Water")
					if wf then
						local tile = wf:FindFirstChild("SeaWater_0_0")
						if tile and tile:IsA("BasePart") then
							waterY = tile.Position.Y + 0.24
						end
					end
				end
			end
			pock.Base = Vector3.new(x, waterY, z)
			pock.Phase = pockRng:NextNumber(0, 6.28)
		end
		local t = 1 - math.clamp(pock.Life / 0.7, 0, 1)
		local scale = 0.4 + t * 1.7
		pock.Part.Size = Vector3.new(0.55 * scale, 0.03, 0.4 * scale)
		pock.Part.CFrame = CFrame.new(pock.Base + Vector3.new(0, 0, 0)) * CFrame.Angles(0, pock.Phase, 0)
		pock.Part.Transparency = 0.55 + t * 0.4
	end
end

local function updateBobbing(clock: number, info: WeatherInfo)
	local chop = 1 + info.storm * 1.4 + info.wind * 0.4
	for _, b in bobbing do
		if b.Part.Parent then
			local y = b.Base.Y + math.sin(clock * (1.5 + info.storm * 0.8) + b.Phase) * b.Amp * chop
			local tilt = math.sin(clock * 1.2 + b.Phase) * (0.05 + info.storm * 0.12)
			local wanderX = if b.DriftX > 0 then math.sin(clock * 0.28 + b.Phase) * b.DriftX else 0
			local wanderZ = if b.DriftZ > 0 then math.cos(clock * 0.22 + b.Phase) * b.DriftZ else 0
			b.Part.CFrame = CFrame.new(b.Base.X + wanderX, y, b.Base.Z + wanderZ)
				* CFrame.Angles(tilt, clock * 0.05 + b.Phase, tilt * 0.7)
		end
	end
	for _, buoy in buoyModels do
		if buoy.Model.PrimaryPart then
			local y = math.sin(clock * (1.4 + info.storm * 0.8) + buoy.Phase) * buoy.Amp * chop
			local tilt = math.sin(clock * 1.1 + buoy.Phase) * (0.06 + info.storm * 0.12)
			buoy.Model:PivotTo(buoy.Base * CFrame.new(0, y, 0) * CFrame.Angles(tilt, 0, tilt * 0.7))
		end
	end
end

local function updatePlankton(clock: number, info: WeatherInfo)
	local visible = info.isNight and graphicsQuality == "High"
	for _, p in plankton do
		if p.Part.Parent then
			if visible then
				local twinkle = 0.5 + 0.5 * math.sin(clock * 1.6 + p.Phase)
				p.Part.Transparency = 0.72 - twinkle * 0.35
				p.Part.CFrame = CFrame.new(
					p.BaseX + math.sin(clock * 0.25 + p.Phase) * 1.2,
					p.BaseY + math.sin(clock * 0.9 + p.Phase) * 0.05,
					p.BaseZ + math.cos(clock * 0.2 + p.Phase) * 1.2
				)
			else
				p.Part.Transparency = 1
			end
		end
	end
	for _, glow in reefGlows do
		if glow.Part.Parent then
			if visible then
				local pulse = 0.5 + 0.5 * math.sin(clock * 1.3 + glow.Phase)
				glow.Part.Transparency = 0.36 - pulse * 0.22
			else
				glow.Part.Transparency = 0.45
			end
		end
	end
end

local function updateBeams(clock: number, info: WeatherInfo)
	local night = info.isNight
	for _, beam in beams do
		if beam.Part.Parent then
			if night then
				local angle = clock * 0.55
				local cx = beam.PivotX + math.cos(angle) * beam.Length * 0.5
				local cz = beam.PivotZ + math.sin(angle) * beam.Length * 0.5
				beam.Part.CFrame = CFrame.new(cx, beam.PivotY, cz) * CFrame.Angles(0, -angle, 0)
				beam.Part.Transparency = 0.86 + math.sin(clock * 2) * 0.02
			else
				beam.Part.Transparency = 1
			end
		end
	end
end

local function updateKelp(clock: number, info: WeatherInfo)
	local sway = 0.035 + info.storm * 0.07 + info.wind * 0.04
	for _, k in kelp do
		if k.Part.Parent then
			local basePos = k.Base.Position
			local bottom = basePos - Vector3.new(0, k.Part.Size.Y * 0.5, 0)
			local pivot = CFrame.new(bottom)
			local angle = math.sin(clock * 1.05 + k.Phase) * sway
			k.Part.CFrame = pivot
				* CFrame.Angles(angle, 0, math.cos(clock * 0.8 + k.Phase) * sway * 0.6)
				* pivot:Inverse()
				* k.Base
		end
	end
end

local function updateGulls(clock: number)
	for _, gull in gulls do
		if gull.Model.PrimaryPart then
			local t = clock * 0.22 + gull.Phase
			local x = gull.Center.X + math.cos(t) * gull.Radius
			local z = gull.Center.Z + math.sin(t * 0.7) * gull.Radius * 0.6
			local y = gull.Center.Y + math.sin(clock * 0.9 + gull.Phase) * 1.8
			local heading = -t + math.pi * 0.5
			local bank = math.sin(clock * 1.1 + gull.Phase) * 0.12
			local bob = math.sin(clock * 4 + gull.Phase) * 0.25
			gull.Model:PivotTo(CFrame.new(x, y + bob, z) * CFrame.Angles(0, heading, bank))
		end
	end
end

local function updateDolphins(clock: number, info: WeatherInfo, camera: Camera?)
	local LEAP_CYCLE = 19
	local LEAP_DURATION = 2.6
	for index, dolphin in dolphins do
		if dolphin.Model.PrimaryPart then
			local cycleT = ((clock + dolphin.Phase * LEAP_CYCLE) % LEAP_CYCLE)
			if cycleT <= LEAP_DURATION then
				local t = cycleT / LEAP_DURATION
				local arc = math.sin(t * math.pi) * 3.4
				local forward = dolphin.Forward
				local x = dolphin.Base.X + forward.X * (t - 0.5) * 8
				local z = dolphin.Base.Z + forward.Z * (t - 0.5) * 8
				local y = dolphin.Base.Y - 0.8 + arc
				local pitch = math.rad(48) * (1 - t * 2)
				local yaw = math.atan2(-forward.X, -forward.Z)
				dolphin.Model:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0))
				if t > 0.42 and t < 0.55 and clock - dolphinSoundAt > 6 and camera then
					local dist = (camera.CFrame.Position - Vector3.new(x, y, z)).Magnitude
					if dist < 140 and dist > 8 then
						dolphinSoundAt = clock
						SoundController.play("WaterSplash", { VolumeScale = 0.18 * math.clamp(1 - dist / 160, 0.15, 1), Pitch = 1.25 })
					end
				end
			else
				-- Wait beneath the surface.
				dolphin.Model:PivotTo(CFrame.new(dolphin.Base.X, dolphin.Base.Y - 9, dolphin.Base.Z))
			end
			local _ = index
		end
	end
end

local function updateWhale(clock: number)
	local w = whale
	if not w or not w.Primary.Parent then
		return
	end
	local cycle = (clock % 17) / 17
	local spout = if cycle < 0.22 then math.sin((cycle / 0.22) * math.pi) else 0
	-- Keep the whale body and tail together; only the spout plumes animate.
	for index, plume in w.Plumes do
		if plume.Parent then
			local puff = math.sin(clock * 1.4 + index) * 0.12
			plume.Size = Vector3.new(0.8 + index * 0.5 + spout * 0.6, 2.2 + index * 1.4 + spout * 2.6, 0.8 + index * 0.5 + spout * 0.6)
			plume.Transparency = if spout <= 0.01 then 1 else 0.55 - spout * 0.25
			plume.CFrame = CFrame.new(plume.Position.X, w.Base.Y + 1.8 + index * 0.9 + spout * 1.6 + puff, plume.Position.Z)
		end
	end
end

local function updateTurtles(clock: number)
	for _, turtle in turtles do
		if turtle.Model.PrimaryPart then
			local angle = clock * turtle.Speed + turtle.Phase
			local x = turtle.CenterX + math.cos(angle) * turtle.Radius
			local z = turtle.CenterZ + math.sin(angle) * turtle.Radius
			local y = turtle.BaseY + math.sin(clock * 1.1 + turtle.Phase) * 0.12
			turtle.Model:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, -angle + math.pi * 0.5, 0))
		end
	end
end

local function updateHotspots(clock: number)
	for _, ring in hotspotRings do
		if ring.Part.Parent then
			local pulse = 0.5 + 0.5 * math.sin(clock * 1.8 + ring.Phase)
			local scale = if ring.Ring == 0 then 0.92 + pulse * 0.14 else 0.96 + pulse * 0.08
			ring.Part.Size = Vector3.new(ring.SizeX, 0.06, ring.SizeZ * scale)
			ring.Part.CFrame = ring.Base + Vector3.new(0, 0.02 * pulse, 0)
			ring.Part.Transparency = 0.52 - pulse * 0.16
		end
	end
	for _, bubble in hotspotBubbles do
		if bubble.Part.Parent then
			local rise = (math.sin(clock * 2.2 + bubble.Phase) + 1) * 0.5
			bubble.Part.CFrame = CFrame.new(bubble.Base.X, bubble.Base.Y + rise * 0.3, bubble.Base.Z)
			bubble.Part.Transparency = 0.25 + rise * 0.45
		end
	end
end

local function updateAmbient(clock: number, dt: number, info: WeatherInfo)
	updateBobbing(clock, info)
	updatePlankton(clock, info)
	updateBeams(clock, info)
	updateKelp(clock, info)
	updateGulls(clock)
	updateDolphins(clock, info, Workspace.CurrentCamera)
	updateWhale(clock)
	updateTurtles(clock)
	updateHotspots(clock)
	local _ = dt
end

local function refreshIfNeeded(now: number)
	if now - lastRefresh < 3 then
		return
	end
	lastRefresh = now
	-- Re-scan tags so dynamically spawned hotspots and new ambient models are
	-- picked up; static lists are cheap to rebuild every 3 seconds.
	if #waterParts == 0 then
		collect()
		return
	end
	-- Only hotspot visuals are dynamic. Rebuild their lists without touching
	-- the static bases of foam, breakers, tiles, buoys, kelp, or sea life.
	local taggedRings = #CollectionService:GetTagged("HotspotRipple")
	local taggedBubbles = #CollectionService:GetTagged("HotspotBubble")
	local liveRings = 0
	for _, ring in hotspotRings do
		if ring.Part.Parent then
			liveRings += 1
		end
	end
	local liveBubbles = 0
	for _, bubble in hotspotBubbles do
		if bubble.Part.Parent then
			liveBubbles += 1
		end
	end
	if taggedRings ~= liveRings or taggedBubbles ~= liveBubbles then
		collectHotspots()
	end
end

function ShoreWavesController.start()
	if started then
		return
	end
	started = true

	wavesEnabled = SettingsController.get("OceanWavesEnabled")
	weatherEffectsEnabled = SettingsController.get("WeatherEffectsEnabled")
	graphicsQuality = if SettingsController.getString("GraphicsQuality") == "Lite" then "Lite" else "High"

	SettingsController.onChanged("OceanWavesEnabled", function(enabled: boolean)
		wavesEnabled = enabled
		if not enabled then
			settleWater()
		end
	end)
	SettingsController.onChanged("WeatherEffectsEnabled", function(enabled: boolean)
		weatherEffectsEnabled = enabled
	end)
	SettingsController.onChanged("GraphicsQuality", function(value: any)
		graphicsQuality = if value == "Lite" then "Lite" else "High"
	end)

	ensurePocks()

	task.spawn(function()
		local zones = Workspace:WaitForChild("ExplorationZones", 30)
		if not zones then
			warn("[SaltpineCove][ShoreWaves] exploration zones did not load; waves disabled")
			return
		end
		zones.ChildAdded:Connect(function(child)
			if child.Name == "CoastalShore" then
				task.wait(1)
				collect()
			end
		end)
		collect()

		-- The coast folder may exist before its children have replicated. Retry
		-- until the full static shore + tile set is present. Animations stay
		-- frozen until then, and anchor attributes keep retries idempotent.
		task.spawn(function()
			for _ = 1, 20 do
				if shoreReady then
					break
				end
				task.wait(1)
				collect()
			end
			if not shoreReady then
				warn("[SaltpineCove][ShoreWaves] shoreline parts incomplete; tide animation waiting")
			end
		end)

		RunService.Heartbeat:Connect(function(dt: number)
			if not shoreReady then
				return
			end
			local clock = os.clock()
			refreshIfNeeded(clock)
			local info = weatherInfo()
			if wavesEnabled then
				updateWater(clock, info)
				updateBreakers(clock, info)
				updateRipples(clock, info)
			end
			updateRainPocks(clock, dt, info, Workspace.CurrentCamera)
			updateAmbient(clock, dt, info)
			local _ = Lighting
		end)
	end)
end

return ShoreWavesController
