--!strict
-- Soft, mossy low-poly highlands: broad grassy terraces, rounded summits,
-- foothill skirts, meadow saddles, short low bridges, and a gentle stepped
-- waterfall. Deterministic, cosmetic, server-built once, and restricted to
-- Block / WedgePart / CornerWedgePart geometry (no spheres or cylinders).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TreeModels = require(Shared:WaitForChild("Models"):WaitForChild("TreeModels"))
local EnvironmentService = require(script.Parent.EnvironmentService)

local BASE_Y = 0
local MOUNTAIN_SEED = 20261217
local STEP_SPACING = 4.2
local MAX_STEP_RISE = 1.2
local MAX_BRIDGE_SPAN = 14
local MAX_FACE_ANGLE = 55
local MAX_WALL_RUN = 30
local MAX_TRAIL_DROP = 12

-- Palette ---------------------------------------------------------------------
-- Warm mid-value rock (never near-black or near-white), gentle greens in 2-3
-- tones, packed warm sand for trails, and muted bridge/water colors.
local ROCK_COLORS: { Color3 } = {
	Color3.fromRGB(150, 146, 136),
	Color3.fromRGB(138, 134, 126),
	Color3.fromRGB(160, 155, 143),
	Color3.fromRGB(126, 124, 116),
}
local ROCK_TAN = Color3.fromRGB(168, 152, 128)
local GRASS_COLORS: { Color3 } = {
	Color3.fromRGB(112, 150, 84),
	Color3.fromRGB(98, 138, 74),
	Color3.fromRGB(126, 160, 92),
	Color3.fromRGB(86, 124, 66),
}
local MOSS_GREEN = Color3.fromRGB(94, 122, 70)
local DRY_GRASS = Color3.fromRGB(150, 148, 98)
local FLOWER_COLORS: { Color3 } = {
	Color3.fromRGB(242, 214, 132),
	Color3.fromRGB(238, 188, 190),
	Color3.fromRGB(226, 230, 238),
	Color3.fromRGB(188, 170, 224),
}
local PATH_COLOR = Color3.fromRGB(200, 176, 128)
local PATH_LIGHT = Color3.fromRGB(212, 190, 146)
local PATH_DARK = Color3.fromRGB(188, 162, 114)
local ARCH_STONE = Color3.fromRGB(174, 168, 154)
local ARCH_STONE_LIGHT = Color3.fromRGB(186, 180, 166)
local BRIDGE_WOOD = Color3.fromRGB(154, 118, 82)
local BRIDGE_WOOD_DARK = Color3.fromRGB(126, 96, 68)
local ROPE_COLOR = Color3.fromRGB(190, 172, 134)
local WATER_COLOR = Color3.fromRGB(132, 196, 214)
local WATER_GLOW = Color3.fromRGB(198, 232, 238)
local FOAM_COLOR = Color3.fromRGB(236, 244, 240)
local WET_ROCK = Color3.fromRGB(134, 134, 128)
local QUARTZ_LIGHT = Color3.fromRGB(174, 168, 184)
local QUARTZ_PALE = Color3.fromRGB(180, 176, 184)
local LAMP_WOOD = Color3.fromRGB(132, 100, 70)
local LAMP_METAL = Color3.fromRGB(92, 86, 76)
local LAMP_STONE = Color3.fromRGB(152, 146, 134)

-- Peak layout ---------------------------------------------------------------
-- Heights: tallest summit 72 studs, secondaries 40-46, foothill gateway 18.
-- Widths keep a footprint at least 2.5x wider than tall and stay clear of the
-- farm/expansion/coast exclusion rectangles.
type PeakSpec = {
	Name: string,
	X: number,
	Z: number,
	Rx: number,
	Rz: number,
	BodyHeight: number,
	Height: number,
	Yaw: number,
	Seed: number,
	ChimneyCount: number,
	QuartzSpires: boolean,
	MarkerColor: Color3,
}

type TrailPoint = { X: number, Y: number, Z: number }

type TrailSpec = {
	Name: string,
	Kind: string,
	Width: number,
	From: string,
	To: string,
	Raw: { TrailPoint },
	LandingFractions: { number }?,
	BenchFractions: { number }?,
	LampFractions: { { Fraction: number, Side: number } }?,
	CairnFractions: { number }?,
}

type TrailSegment = {
	Ax: number,
	Az: number,
	Bx: number,
	Bz: number,
	Ay: number,
	By: number,
	Half: number,
}

type TerrainMeta = {
	Surface: boolean?,
	Grass: boolean?,
	SlopeDeg: number?,
	Accent: boolean?,
	VerticalRun: number?,
}

type TerrainRecord = {
	Name: string,
	SlopeDeg: number,
	Accent: boolean,
	Grass: boolean,
	Surface: boolean,
	VerticalRun: number,
}

local PEAKS: { PeakSpec } = {
	{
		Name = "Foothills Gateway",
		X = -142,
		Z = 38,
		Rx = 48,
		Rz = 42,
		BodyHeight = 18,
		Height = 18,
		Yaw = math.rad(-15),
		Seed = 11,
		ChimneyCount = 0,
		QuartzSpires = false,
		MarkerColor = Color3.fromRGB(132, 158, 104),
	},
	{
		Name = "Waterfall Shelf",
		X = -196,
		Z = 112,
		Rx = 64,
		Rz = 56,
		BodyHeight = 40,
		Height = 40,
		Yaw = math.rad(10),
		Seed = 23,
		ChimneyCount = 0,
		QuartzSpires = false,
		MarkerColor = Color3.fromRGB(126, 178, 196),
	},
	{
		Name = "Saltpine Summit",
		X = -252,
		Z = 30,
		Rx = 108,
		Rz = 94,
		BodyHeight = 72,
		Height = 72,
		Yaw = math.rad(12),
		Seed = 37,
		ChimneyCount = 0,
		QuartzSpires = false,
		MarkerColor = Color3.fromRGB(206, 166, 82),
	},
	{
		Name = "Mist Ridge",
		X = -340,
		Z = 128,
		Rx = 74,
		Rz = 62,
		BodyHeight = 46,
		Height = 46,
		Yaw = math.rad(-8),
		Seed = 41,
		ChimneyCount = 0,
		QuartzSpires = false,
		MarkerColor = Color3.fromRGB(160, 178, 190),
	},
	{
		Name = "Saddle Knoll",
		X = -362,
		Z = 18,
		Rx = 58,
		Rz = 52,
		BodyHeight = 40,
		Height = 40,
		Yaw = math.rad(5),
		Seed = 53,
		ChimneyCount = 0,
		QuartzSpires = false,
		MarkerColor = Color3.fromRGB(172, 139, 102),
	},
	{
		Name = "Quartz Spire",
		X = -328,
		Z = -86,
		Rx = 72,
		Rz = 58,
		BodyHeight = 46,
		Height = 46,
		Yaw = math.rad(-8),
		Seed = 67,
		ChimneyCount = 0,
		QuartzSpires = true,
		MarkerColor = Color3.fromRGB(190, 182, 210),
	},
}

local PEAK_BY_NAME: { [string]: PeakSpec } = {}
for _, peak in PEAKS do
	PEAK_BY_NAME[peak.Name] = peak
end

-- Shared bookkeeping ---------------------------------------------------------
local trailSegments: { TrailSegment } = {}
local denseRoutes: { [string]: { TrailPoint } } = {}
local partCount = 0
local trailBlockCount = 0
local terrainRecords: { TerrainRecord } = {}
local grassArea = 0
local rockArea = 0
local nonAccentSteepest = 0
local bridgeSpans: { number } = {}
local trailDropRail: { [string]: boolean } = {}

local MountainBuilder = {}

-- Geometry creation ----------------------------------------------------------
local function trackTerrain(name: string, size: Vector3, meta: TerrainMeta?)
	if not meta or meta.Surface == false then
		return
	end
	local grass = meta.Grass == true
	local slope = meta.SlopeDeg or 0
	local accent = meta.Accent == true
	local run = meta.VerticalRun or size.Y
	if grass then
		grassArea += size.X * size.Z
	else
		rockArea += size.X * size.Z
	end
	if not accent and slope > nonAccentSteepest then
		nonAccentSteepest = slope
	end
	table.insert(terrainRecords, {
		Name = name,
		SlopeDeg = slope,
		Accent = accent,
		Grass = grass,
		Surface = true,
		VerticalRun = run,
	})
end

-- Keep mountain geometry north of the shoreline (z = -163). Only Quartz's
-- southern skirt reaches this far; hide any block whose footprint would cross
-- the sea so it can never poke up through the ocean tiles.
local function willEnterSea(cframe: CFrame, size: Vector3): boolean
	local pos = cframe.Position
	local half = math.max(size.X, size.Z) * 0.72
	return pos.X < -200 and pos.Z - half < -152
end

local function addBlock(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	canQuery: boolean,
	castShadow: boolean,
	tag: string?,
	meta: TerrainMeta?
): Part
	local hiddenAtSea = tag ~= nil and string.sub(tag, 1, 8) == "Mountain" and willEnterSea(cframe, size)
	local part = Instance.new("Part")
	if hiddenAtSea then
		size = Vector3.new(0.05, 0.05, 0.05)
		cframe = CFrame.new(cframe.Position.X, -12, cframe.Position.Z)
		canCollide = false
		canQuery = false
		castShadow = false
	end
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = canCollide
	part.CanTouch = false
	part.CanQuery = canQuery
	part.Material = material
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CastShadow = castShadow
	part.Parent = parent
	if hiddenAtSea then
		CollectionService:AddTag(part, tag :: string)
	elseif tag then
		CollectionService:AddTag(part, tag)
	end
	partCount += 1
	if meta and not hiddenAtSea then
		trackTerrain(name, size, meta)
	end
	return part
end

local function addWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	canQuery: boolean,
	castShadow: boolean,
	corner: boolean?,
	tag: string?,
	meta: TerrainMeta?
): BasePart
	local part: BasePart = if corner then Instance.new("CornerWedgePart") else Instance.new("WedgePart")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = canCollide
	part.CanTouch = false
	part.CanQuery = canQuery
	part.Material = material
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CastShadow = castShadow
	part.Parent = parent
	if tag then
		CollectionService:AddTag(part, tag)
	end
	partCount += 1
	if meta then
		trackTerrain(name, size, meta)
	end
	return part
end

-- Trail clearance -------------------------------------------------------------
local function segmentBlocked(x: number, z: number, halfSpan: number, maxTopY: number): boolean
	for _, seg in trailSegments do
		local dx = seg.Bx - seg.Ax
		local dz = seg.Bz - seg.Az
		local len2 = dx * dx + dz * dz
		if len2 > 0.0001 then
			local t = math.clamp(((x - seg.Ax) * dx + (z - seg.Az) * dz) / len2, 0, 1)
			local px = seg.Ax + dx * t
			local pz = seg.Az + dz * t
			local reach = seg.Half + halfSpan + 0.75
			local ddx = x - px
			local ddz = z - pz
			if ddx * ddx + ddz * ddz <= reach * reach then
				local trailY = seg.Ay + (seg.By - seg.Ay) * t
				if maxTopY > trailY - 0.4 then
					return true
				end
			end
		end
	end
	return false
end

-- Height field / shapes -------------------------------------------------------
local function peakScale(t: number): number
	return 1 - 0.94 * math.clamp(t, 0, 1)
end

local function localToWorld(peak: PeakSpec, lx: number, lz: number): (number, number)
	local c = math.cos(peak.Yaw)
	local s = math.sin(peak.Yaw)
	return peak.X + lx * c - lz * s, peak.Z + lx * s + lz * c
end

local function peakSurface(peak: PeakSpec, angle: number, t: number): Vector3
	local scale = peakScale(t)
	local lx = math.cos(angle) * peak.Rx * scale
	local lz = math.sin(angle) * peak.Rz * scale
	local x, z = localToWorld(peak, lx, lz)
	return Vector3.new(x, BASE_Y + peak.BodyHeight * t, z)
end

local function peakGroundAt(peak: PeakSpec, x: number, z: number): number
	local dx = x - peak.X
	local dz = z - peak.Z
	local c = math.cos(peak.Yaw)
	local s = math.sin(peak.Yaw)
	local lx = dx * c + dz * s
	local lz = -dx * s + dz * c
	local r = math.sqrt((lx / peak.Rx) ^ 2 + (lz / peak.Rz) ^ 2)
	if r >= 1 then
		return 0
	end
	local t = math.clamp((1 - r) / 0.94, 0, 1)
	return BASE_Y + peak.BodyHeight * t
end

local function mountainGroundAt(x: number, z: number): number
	local best = BASE_Y
	for _, peak in PEAKS do
		local h = peakGroundAt(peak, x, z)
		if h > best then
			best = h
		end
	end
	return best
end

-- Waterfall footprint kept clear of generic terrain dressing.
local WATERFALL_ZONE = { MinX = -158, MaxX = -112, MinZ = 102, MaxZ = 122 }

local function inWaterfallZone(x: number, z: number, halfSpan: number): boolean
	return x + halfSpan > WATERFALL_ZONE.MinX
		and x - halfSpan < WATERFALL_ZONE.MaxX
		and z + halfSpan > WATERFALL_ZONE.MinZ
		and z - halfSpan < WATERFALL_ZONE.MaxZ
end

local function tp(x: number, z: number, y: number): TrailPoint
	return { X = x, Y = y, Z = z }
end

-- Color / material variation --------------------------------------------------
local function vary(color: Color3, rng: Random, amount: number?): Color3
	local v = amount or 0.04
	local f = 1 + rng:NextNumber(-v, v)
	return Color3.new(
		math.clamp(color.R * f, 0, 1),
		math.clamp(color.G * f, 0, 1),
		math.clamp(color.B * f, 0, 1)
	)
end

local function rockLook(rng: Random, heightFrac: number, index: number): (Color3, Enum.Material)
	local base = ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)]
	if rng:NextNumber() < 0.15 then
		base = ROCK_TAN
	end
	local color = vary(base, rng, 0.04)
	if heightFrac < 0.42 and rng:NextNumber() < 0.14 then
		color = color:Lerp(MOSS_GREEN, rng:NextNumber(0.12, 0.24))
	end
	local alternate = index % 2 == 0
	local material = if alternate then Enum.Material.Slate else Enum.Material.Concrete
	if rng:NextNumber() < 0.24 then
		material = if alternate then Enum.Material.Concrete else Enum.Material.Slate
	end
	return color, material
end

local function grassLook(rng: Random, heightFrac: number): (Color3, Enum.Material)
	local base: Color3
	if heightFrac < 0.36 then
		base = if rng:NextNumber() < 0.52 then GRASS_COLORS[3] else GRASS_COLORS[1]
	elseif heightFrac < 0.72 then
		base = if rng:NextNumber() < 0.5 then GRASS_COLORS[2] else GRASS_COLORS[1]
	else
		base = if rng:NextNumber() < 0.55 then GRASS_COLORS[4] else GRASS_COLORS[2]
	end
	local roll = rng:NextNumber()
	if roll < 0.1 then
		base = DRY_GRASS
	elseif roll < 0.2 then
		base = MOSS_GREEN
	end
	return vary(base, rng, 0.04), Enum.Material.Grass
end

-- Generic grass bank: a thick low green block used along slopes and trail edges.
local function buildGrassBank(
	parent: Instance,
	x: number,
	z: number,
	topY: number,
	width: number,
	depth: number,
	thickness: number,
	rng: Random,
	yaw: number?,
	track: boolean?
)
	local color, material = grassLook(rng, math.clamp(topY / 72, 0, 1))
	local cf = CFrame.new(x, topY - thickness * 0.5, z) * CFrame.Angles(0, yaw or rng:NextNumber(0, math.pi * 2), 0)
	addBlock(
		parent,
		"MountainGrassBank",
		Vector3.new(width, thickness, depth),
		cf,
		color,
		material,
		true,
		true,
		false,
		"MountainGrass",
		if track == false then nil else { Surface = true, Grass = true, SlopeDeg = 18, VerticalRun = thickness }
	)
end

-- Scree / boulder field at cliff bases and selected outcrops.
local function buildScreeField(parent: Instance, x: number, z: number, rng: Random, count: number?)
	local pieces = count or rng:NextInteger(6, 10)
	for index = 1, pieces do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(1.5, 8.5)
		local sx = rng:NextNumber(2.0, 5.2)
		local sy = rng:NextNumber(1.6, 4.0)
		local sz = rng:NextNumber(2.0, 5.0)
		local px = x + math.cos(angle) * dist
		local pz = z + math.sin(angle) * dist
		local groundY = mountainGroundAt(px, pz)
		local topY = groundY + sy * rng:NextNumber(0.55, 0.85)
		if inWaterfallZone(px, pz, math.max(sx, sz) * 0.5) then
			continue
		end
		if segmentBlocked(px, pz, math.max(sx, sz) * 0.5, topY) then
			continue
		end
		local isGrass = rng:NextNumber() < 0.28
		local color: Color3
		local material: Enum.Material
		if isGrass then
			color, material = grassLook(rng, topY / 72)
		else
			color, material = rockLook(rng, topY / 72, index)
		end
		local tilt = rng:NextNumber(5, 20)
		addBlock(
			parent,
			"MountainScree",
			Vector3.new(sx, sy, sz),
			CFrame.new(px, topY - sy * 0.5, pz)
				* CFrame.Angles(math.rad(rng:NextNumber(-tilt, tilt)), rng:NextNumber(0, math.pi * 2), math.rad(rng:NextNumber(-tilt, tilt))),
			color,
			material,
			true,
			false,
			false,
			"MountainScree",
			if isGrass then { Surface = true, Grass = true, SlopeDeg = tilt + 4, VerticalRun = sy } else nil
		)
	end
end

-- Gentle low meadow hills filling saddles/valleys between peaks.
local function buildMeadowSaddle(
	parent: Instance,
	centerX: number,
	centerZ: number,
	radiusX: number,
	radiusZ: number,
	count: number,
	rng: Random
)
	for index = 1, count do
		local angle = (index / count) * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
		local dist = rng:NextNumber(0.1, 0.7)
		local px = centerX + math.cos(angle) * radiusX * dist
		local pz = centerZ + math.sin(angle) * radiusZ * dist
		local w = rng:NextNumber(math.max(9, radiusX * 0.8), math.max(13, radiusX * 1.35))
		local d = rng:NextNumber(math.max(8, radiusZ * 0.85), math.max(12, radiusZ * 1.35))
		local h = rng:NextNumber(2.0, 4.2)
		if inWaterfallZone(px, pz, math.max(w, d) * 0.5) then
			continue
		end
		local terrainY = mountainGroundAt(px, pz)
		if terrainY > 2.2 then
			continue
		end
		local topY = math.max(terrainY, 0.2) + h
		if segmentBlocked(px, pz, math.max(w, d) * 0.5, topY) then
			continue
		end
		local color, material = grassLook(rng, 0.15)
		local tilt = rng:NextNumber(0, 3)
		addBlock(
			parent,
			"MountainMeadowHill",
			Vector3.new(w, h * 1.9, d),
			CFrame.new(px, topY - h * 0.95, pz)
				* CFrame.Angles(math.rad(rng:NextNumber(-tilt, tilt)), rng:NextNumber(0, math.pi * 2), math.rad(rng:NextNumber(-tilt, tilt))),
			color,
			material,
			true,
			true,
			false,
			"MountainChunk",
			{ Surface = true, Grass = true, SlopeDeg = 14, VerticalRun = h }
		)
	end
end

-- Foothill skirt: two rings of low, wide grass blocks stepping down to meadow,
-- plus wedge ramps so every peak base blends without an abrupt wall.
local function buildFoothillSkirt(parent: Instance, peak: PeakSpec, rng: Random)
	for ring = 1, 2 do
		local ringCount = 8
		local radial = if ring == 1 then 1.035 else 1.17
		local baseHeight = if ring == 1 then 4.6 else 3.2
		for index = 1, ringCount do
			local angle = (index / ringCount) * math.pi * 2 + peak.Seed * 0.43 + ring * 0.35 + rng:NextNumber(-0.08, 0.08)
			local lx = math.cos(angle) * peak.Rx * radial
			local lz = math.sin(angle) * peak.Rz * radial
			local x, z = localToWorld(peak, lx, lz)
			local w = rng:NextNumber(20, 28)
			local d = rng:NextNumber(16, 24)
			if inWaterfallZone(x, z, math.max(w, d) * 0.5) then
				continue
			end
			local neighborY = 0
			for _, other in PEAKS do
				if other ~= peak then
					neighborY = math.max(neighborY, peakGroundAt(other, x, z))
				end
			end
			if neighborY > 5 then
				continue
			end
			local h = baseHeight + rng:NextNumber(-0.8, 1.2)
			local topY = math.max(neighborY, 0.1) + h
			if segmentBlocked(x, z, math.max(w, d) * 0.5, topY) then
				continue
			end
			local color, material = grassLook(rng, 0.1)
			addBlock(
				parent,
				"MountainFoothill",
				Vector3.new(w, h * 1.7, d),
				CFrame.new(x, topY - h * 0.85, z)
					* CFrame.Angles(math.rad(rng:NextNumber(-2, 2)), rng:NextNumber(0, math.pi * 2), math.rad(rng:NextNumber(-2, 2))),
				color,
				material,
				true,
				true,
				false,
				"MountainChunk",
				{ Surface = true, Grass = true, SlopeDeg = 12, VerticalRun = h }
			)
		end
	end
	-- Wedge ramps soften the outer skirt edge.
	for index = 1, 5 do
		local angle = (index / 5) * math.pi * 2 + peak.Seed * 0.61
		local radial = 1.27
		local x, z = localToWorld(peak, math.cos(angle) * peak.Rx * radial, math.sin(angle) * peak.Rz * radial)
		local h = rng:NextNumber(2.4, 3.3)
		local run = rng:NextNumber(8.0, 10.0)
		if inWaterfallZone(x, z, run * 0.5) or mountainGroundAt(x, z) > 2 then
			continue
		end
		if segmentBlocked(x, z, run * 0.5, h) then
			continue
		end
		local color, _ = grassLook(rng, 0.1)
		local inwardX = peak.X - x
		local inwardZ = peak.Z - z
		local mid = Vector3.new(x, BASE_Y + h * 0.5, z)
		local cf = CFrame.lookAt(mid, Vector3.new(x + inwardX, BASE_Y + h * 0.5, z + inwardZ), Vector3.yAxis)
		addWedge(
			parent,
			"MountainFoothillRamp",
			Vector3.new(rng:NextNumber(8, 12), h, run),
			cf,
			color,
			Enum.Material.Grass,
			true,
			true,
			false,
			false,
			"MountainChunk",
			{ Surface = true, Grass = true, SlopeDeg = math.deg(math.atan(h / run)), VerticalRun = h }
		)
	end
end

-- Rounded summit crown: 3-5 overlapping wide blocks of decreasing size plus
-- chamfer wedges around the plateau rim.
local function buildRoundedSummit(parent: Instance, peak: PeakSpec, rng: Random, topRingY: number)
	local folder = parent
	local summitTop = BASE_Y + peak.BodyHeight + 0.25
	local rise = math.max(0.8, summitTop - topRingY)
	local layers = 4
	local topScale = peakScale(0.955)
	local topRx = peak.Rx * topScale
	local topRz = peak.Rz * topScale
	local wide = math.max(9, topRx * 1.85)
	local deep = math.max(8, topRz * 1.8)
	for layer = 1, layers do
		local frac = (layer - 1) / (layers - 1)
		local w = wide * (1 - 0.5 * frac)
		local d = deep * (1 - 0.5 * frac)
		local h = rise / layers + 0.85
		local topY = topRingY + rise * (layer / layers) + 0.1
		local ox = math.sin(layer * 1.7 + peak.Seed * 0.4) * topRx * 0.12
		local oz = math.cos(layer * 1.3 + peak.Seed * 0.2) * topRz * 0.12
		local x, z = localToWorld(peak, ox, oz)
		local color, material = grassLook(rng, 0.86)
		addBlock(
			folder,
			"MountainSummitCrown",
			Vector3.new(w, h, d),
			CFrame.new(x, topY - h * 0.5, z)
				* CFrame.Angles(math.rad(rng:NextNumber(-3, 3)), rng:NextNumber(0, math.pi * 2), math.rad(rng:NextNumber(-3, 3))),
			color,
			material,
			true,
			true,
			false,
			"MountainChunk",
			{ Surface = true, Grass = true, SlopeDeg = 12, VerticalRun = h }
		)
	end
	-- 45-degree chamfer wedges around the crown plateau edge.
	local rimCount = 8
	local rimRx = topRx * 0.86
	local rimRz = topRz * 0.84
	for index = 1, rimCount do
		local angle = (index / rimCount) * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
		local x, z = localToWorld(peak, math.cos(angle) * rimRx, math.sin(angle) * rimRz)
		local topY = summitTop - 0.35 + rng:NextNumber(-0.15, 0.12)
		local w = math.max(2.4, wide * 0.19)
		local color, _ = grassLook(rng, 0.9)
		local outwardX = x - peak.X
		local outwardZ = z - peak.Z
		local mid = Vector3.new(x, topY - 0.55, z)
		local cf = CFrame.lookAt(mid, Vector3.new(x + outwardX, topY - 0.55, z + outwardZ), Vector3.yAxis)
			* CFrame.Angles(0, math.pi, 0)
		addWedge(
			folder,
			"MountainSummitChamfer",
			Vector3.new(w, 1.2, math.max(2.2, w * 0.9)),
			cf,
			color,
			Enum.Material.Grass,
			true,
			true,
			false,
			index % 2 == 0,
			"MountainChunk",
			{ Surface = true, Grass = true, SlopeDeg = 45, VerticalRun = 1.2 }
		)
	end
	-- Small quartz accents on the Quartz Spire crown (chunky, never tall walls).
	if peak.QuartzSpires then
		for index = 1, 5 do
			local angle = (index / 5) * math.pi * 2 + 0.4
			local dist = rng:NextNumber(6, topRx * 0.72)
			local x, z = localToWorld(peak, math.cos(angle) * dist, math.sin(angle) * dist)
			local h = rng:NextNumber(3.5, 6.5)
			local w = rng:NextNumber(3.5, 5.2)
			local color = QUARTZ_LIGHT:Lerp(QUARTZ_PALE, rng:NextNumber(0, 0.5))
			addBlock(
				folder,
				"MountainQuartzOutcrop",
				Vector3.new(w, h, w * rng:NextNumber(0.75, 1.05)),
				CFrame.new(x, summitTop + h * 0.5 - 0.6, z)
					* CFrame.Angles(math.rad(rng:NextNumber(-8, 8)), rng:NextNumber(0, math.pi * 2), math.rad(rng:NextNumber(-8, 8))),
				vary(color, rng, 0.04),
				Enum.Material.Slate,
				true,
				true,
				false,
				"MountainChunk",
				{ Surface = true, Grass = false, SlopeDeg = 24, VerticalRun = h }
			)
		end
	end
end

-- Limited cliff accent: 2-3 stepped rock chunks (max ~13 studs total), grass
-- lip on top and a grassy/scree skirt at its base.
local function buildCliffAccent(parent: Instance, peak: PeakSpec, index: number, rng: Random)
	local angle = peak.Seed * 0.73 + index * 2.1
	local tBase = 0.7
	local baseScale = peakScale(tBase)
	local lx = math.cos(angle) * peak.Rx * baseScale * 0.9
	local lz = math.sin(angle) * peak.Rz * baseScale * 0.9
	local x, z = localToWorld(peak, lx, lz)
	local groundY = BASE_Y + peak.BodyHeight * tBase - 1.2
	if segmentBlocked(x, z, 6.5, groundY + 13) then
		return
	end
	local totalHeight = math.min(12.5, rng:NextNumber(10.5, 12.5))
	local stack = 3
	local chunkHeight = totalHeight / stack
	local inwardX = peak.X - x
	local inwardZ = peak.Z - z
	local inwardLen = math.max(1, math.sqrt(inwardX * inwardX + inwardZ * inwardZ))
	local ix = inwardX / inwardLen
	local iz = inwardZ / inwardLen
	for step = 1, stack do
		local w = rng:NextNumber(8.5, 11.0) * (1 - (step - 1) * 0.12)
		local d = rng:NextNumber(5.5, 7.5) * (1 - (step - 1) * 0.1)
		local topY = groundY + chunkHeight * step
		local px = x + ix * (step - 1) * 1.15
		local pz = z + iz * (step - 1) * 1.15
		local color, material = rockLook(rng, 0.72, step)
		addBlock(
			parent,
			"MountainCliffAccent",
			Vector3.new(w, chunkHeight + 0.7, d),
			CFrame.new(px, topY - (chunkHeight + 0.7) * 0.5, pz)
				* CFrame.Angles(math.rad(rng:NextNumber(-2.5, 2.5)), rng:NextNumber(0, math.pi * 2), math.rad(rng:NextNumber(-2.5, 2.5))),
			color:Lerp(ROCK_TAN, rng:NextNumber(0, 0.16)),
			material,
			true,
			true,
			false,
			"MountainChunk",
			{ Surface = true, Grass = false, SlopeDeg = 78, Accent = true, VerticalRun = chunkHeight + 0.7 }
		)
	end
	-- Grass lip perched along the accent top.
	local topY = groundY + totalHeight
	local gColor, _ = grassLook(rng, 0.75)
	addBlock(
		parent,
		"MountainCliffGrassLip",
		Vector3.new(10.2, 0.75, 6.2),
		CFrame.new(x + ix * 2.4, topY + 0.75, z + iz * 2.4)
			* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
		gColor,
		Enum.Material.Grass,
		true,
		true,
		false,
		"MountainGrass",
		{ Surface = true, Grass = true, SlopeDeg = 8, VerticalRun = 0.75 }
	)
	-- Grass/scree skirt hides the hard base junction.
	local skirtGround = mountainGroundAt(x, z)
	buildGrassBank(parent, x, z, math.max(skirtGround + 1.8, groundY - 0.2), 12.5, 8.0, 2.4, rng)
	buildScreeField(parent, x, z, rng, 7)
end

-- Single soft tiered peak -----------------------------------------------------
local function buildPeak(parent: Instance, peak: PeakSpec, seedOffset: number)
	local folder = Instance.new("Folder")
	folder.Name = `Peak_{string.gsub(peak.Name, " ", "")}`
	folder.Parent = parent
	local rng = Random.new(MOUNTAIN_SEED + peak.Seed * 101 + seedOffset)
	local levels = math.clamp(math.floor(peak.BodyHeight / 6.9 + 0.5), 3, 11)
	local tierHeight = peak.BodyHeight * 0.955 / levels
	-- Inset per side is ~1.25-1.6x track, well above the 1.2x height rule.

	for level = 1, levels do
		local tTop = (level / levels) * 0.955
		local topY = BASE_Y + peak.BodyHeight * tTop
		local scale = peakScale(tTop)
		local rx = peak.Rx * scale
		local rz = peak.Rz * scale
		local avg = math.max(5, (rx + rz) * 0.5)
		trailBlockCount += 0

		-- Broad overlapping core foundations (hidden mostly under grass caps).
		local cols = math.clamp(math.ceil(rx / 26), 1, 3)
		local rows = math.clamp(math.ceil(rz / 26), 1, 3)
		if cols * rows > 6 then
			if cols >= rows then
				cols = 3
				rows = 2
			else
				cols = 2
				rows = 3
			end
		end
		local coreW = (2 * rx * 0.82) / cols * 1.35
		local coreD = (2 * rz * 0.82) / rows * 1.35
		for cx = 1, cols do
			for cz = 1, rows do
				local gx = if cols == 1 then 0 else ((cx - 0.5) / (cols - 1) * 2 - 1) * rx * 0.34
				local gz = if rows == 1 then 0 else ((cz - 0.5) / (rows - 1) * 2 - 1) * rz * 0.34
				local wx, wz = localToWorld(peak, gx, gz)
				local color, material = rockLook(rng, tTop, level + cx + cz)
				local coreTop = topY + rng:NextNumber(-0.12, 0.06)
				addBlock(
					folder,
					"MountainCore",
					Vector3.new(coreW * rng:NextNumber(0.94, 1.08), tierHeight * 1.04, coreD * rng:NextNumber(0.94, 1.08)),
					CFrame.new(wx, coreTop - tierHeight * 0.52, wz)
						* CFrame.Angles(0, peak.Yaw + rng:NextNumber(-0.08, 0.08), 0),
					color,
					material,
					true,
					true,
					true,
					"MountainCore",
					nil
				)
			end
		end

		-- Chunky perimeter chunks: varied footprint/yaw/tilt, mostly grassy.
		local circumference = 2 * math.pi * avg
		local perimeterCount = math.clamp(math.floor(circumference / math.max(9, tierHeight * 3.0)), 4, 12)
		local legacyBaseAngle = level * 1.37 + peak.Seed * 0.17
		local grassChance = if level > math.floor(levels * 0.66) then 0.64 else 0.8
		local lastYaw = -100
		local lastHeight = -100
		for index = 0, perimeterCount - 1 do
			local angle = legacyBaseAngle + (index / perimeterCount) * math.pi * 2 + rng:NextNumber(-0.12, 0.12)
			local radial = rng:NextNumber(0.66, 0.94)
			local px, pz = localToWorld(
				peak,
				math.cos(angle) * rx * radial,
				math.sin(angle) * rz * radial
			)
			local chord = circumference / perimeterCount
			local w = math.max(tierHeight * 1.7, chord * rng:NextNumber(0.78, 1.0))
			local d = math.max(tierHeight * 1.4, chord * rng:NextNumber(0.62, 0.9))
			-- Keep horizontal aspect <=3:1 and height <=1.5x width.
			w = math.min(w, d * 2.9)
			d = math.min(d, w * 2.9)
			local h = tierHeight * rng:NextNumber(0.92, 1.08)
			local yaw = rng:NextNumber(0, math.pi * 2)
			if math.abs(yaw - lastYaw) < 0.25 then
				yaw = (yaw + 0.8) % (math.pi * 2)
			end
			if math.abs(h - lastHeight) < 0.12 then
				h += 0.18
			end
			lastYaw = yaw
			lastHeight = h
			local top = topY + rng:NextNumber(-tierHeight * 0.12, tierHeight * 0.06)
			if segmentBlocked(px, pz, math.max(w, d) * 0.5, top) then
				continue
			end
			local isGrass = rng:NextNumber() < grassChance
			local color: Color3
			local material: Enum.Material
			if isGrass then
				color, material = grassLook(rng, tTop)
			else
				color, material = rockLook(rng, tTop, level + index)
			end
			local tilt = if rng:NextNumber() < 0.25 then rng:NextNumber(3, 9) else rng:NextNumber(0, 2.2)
			addBlock(
				folder,
				if isGrass then "MountainGrassTerrace" else "MountainRockChunk",
				Vector3.new(w, h, d),
				CFrame.new(px, top - h * 0.5, pz)
					* CFrame.Angles(math.rad(rng:NextNumber(-tilt, tilt)), yaw, math.rad(rng:NextNumber(-tilt, tilt))),
				color,
				material,
				true,
				true,
				false,
				if isGrass then "MountainGrass" else "MountainChunk",
				{
					Surface = true,
					Grass = isGrass,
					SlopeDeg = math.min(54, math.deg(math.atan(h / math.max(2.0, tierHeight * 1.25)))),
					VerticalRun = h,
				}
			)
		end

		-- Grass cap slabs covering each tier (2-3 tones, broken into varied
		-- overlapping slabs so no large single-color plane dominates).
		local capCount = math.clamp(math.floor(rx / 14), 2, 6)
		for capIndex = 1, capCount do
			local angle = (capIndex / capCount) * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
			local dist = if capIndex == 1 then rng:NextNumber(0.0, 0.22) else rng:NextNumber(0.3, 0.62)
			local gx, gz = localToWorld(
				peak,
				math.cos(angle) * rx * dist,
				math.sin(angle) * rz * dist
			)
			local w = math.clamp(rx * rng:NextNumber(0.52, 0.82), 6, 34)
			local d = math.clamp(rz * rng:NextNumber(0.45, 0.72), 5, 28)
			w = math.min(w, d * 2.9)
			local thick = if level <= math.ceil(levels * 2 / 3) then rng:NextNumber(2.0, 2.9) else rng:NextNumber(0.8, 1.3)
			local capTop = topY + rng:NextNumber(0.12, 0.32)
			if segmentBlocked(gx, gz, math.max(w, d) * 0.5, capTop) then
				continue
			end
			local color, material = grassLook(rng, tTop)
			addBlock(
				folder,
				"MountainGrassCap",
				Vector3.new(w, thick, d),
				CFrame.new(gx, capTop - thick * 0.5, gz)
					* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
				color,
				material,
				true,
				true,
				false,
				"MountainGrass",
				{ Surface = true, Grass = true, SlopeDeg = 8, VerticalRun = thick }
			)
		end

		-- A small deterministic rock outcrop poking through the grass.
		if rng:NextNumber() < 0.46 and level < levels then
			local angle = rng:NextNumber(0, math.pi * 2)
			local px, pz = localToWorld(
				peak,
				math.cos(angle) * rx * rng:NextNumber(0.35, 0.72),
				math.sin(angle) * rz * rng:NextNumber(0.35, 0.72)
			)
			local w = rng:NextNumber(3.2, 5.8)
			local d = rng:NextNumber(3.0, 5.2)
			local h = rng:NextNumber(2.0, 3.8)
			local top = topY + h * rng:NextNumber(0.4, 0.72)
			if not segmentBlocked(px, pz, math.max(w, d) * 0.5, top) then
				local color, material = rockLook(rng, tTop, level)
				addBlock(
					folder,
					"MountainOutcrop",
					Vector3.new(w, h, d),
					CFrame.new(px, top - h * 0.5, pz)
						* CFrame.Angles(math.rad(rng:NextNumber(-10, 10)), rng:NextNumber(0, math.pi * 2), math.rad(rng:NextNumber(-10, 10))),
					color,
					material,
					true,
					true,
					false,
					"MountainChunk",
					{ Surface = true, Grass = false, SlopeDeg = 44, VerticalRun = h }
				)
			end
		end

		-- One grass bank ramp tucked against the tier shoulder.
		if level < levels and rng:NextNumber() < 0.8 then
			local angle = rng:NextNumber(0, math.pi * 2)
			local px, pz = localToWorld(peak, math.cos(angle) * rx * 0.94, math.sin(angle) * rz * 0.94)
			local bankW = math.max(6.0, rx * rng:NextNumber(0.28, 0.42))
			local bankD = math.max(5.0, rz * rng:NextNumber(0.24, 0.36))
			local bankH = tierHeight * rng:NextNumber(0.5, 0.7)
			local bankY = topY - tierHeight * 0.4
			if not segmentBlocked(px, pz, math.max(bankW, bankD) * 0.5, bankY) then
				local color, _ = grassLook(rng, tTop)
				addBlock(
					folder,
					"MountainGrassTerraceRamp",
					Vector3.new(bankW, bankH * 1.8, bankD),
					CFrame.new(px, bankY - bankH * 0.9, pz)
						* CFrame.Angles(math.rad(rng:NextNumber(-4, 4)), rng:NextNumber(0, math.pi * 2), 0),
					color,
					Enum.Material.Grass,
					true,
					true,
					false,
					"MountainGrass",
					{ Surface = true, Grass = true, SlopeDeg = 34, VerticalRun = bankH }
				)
			end
		end
	end

	-- Rounded crown.
	buildRoundedSummit(folder, peak, rng, BASE_Y + peak.BodyHeight * 0.955)

	-- Limited cliff accents (upper third, one sector per tall peak).
	if peak.BodyHeight >= 40 then
		buildCliffAccent(folder, peak, 1, rng)
	end
	-- Scree/boulder field at the lower skirt.
	local skirtAngle = peak.Seed * 1.1
	local sx, sz = localToWorld(peak, math.cos(skirtAngle) * peak.Rx * 1.04, math.sin(skirtAngle) * peak.Rz * 1.04)
	if not inWaterfallZone(sx, sz, 8) then
		buildScreeField(folder, sx, sz, rng, 8)
	end
	-- Foothill ring around every peak base.
	buildFoothillSkirt(folder, peak, rng)
	return folder
end

-- Trail route helpers ---------------------------------------------------------
local function densifyMountainTrail(raw: { TrailPoint }, step: number): { TrailPoint }
	local dense: { TrailPoint } = {}
	for index = 1, #raw - 1 do
		local a = raw[index]
		local b = raw[index + 1]
		local dx = b.X - a.X
		local dy = b.Y - a.Y
		local dz = b.Z - a.Z
		local len = math.sqrt(dx * dx + dy * dy + dz * dz)
		local pieces = math.max(1, math.ceil(len / step))
		for piece = 0, pieces - 1 do
			if not (index > 1 and piece == 0) then
				local t = piece / pieces
				table.insert(dense, { X = a.X + dx * t, Y = a.Y + dy * t, Z = a.Z + dz * t })
			end
		end
	end
	table.insert(dense, { X = raw[#raw].X, Y = raw[#raw].Y, Z = raw[#raw].Z })
	return dense
end

local function liftRoutePoint(p: Vector3): TrailPoint
	local ground = mountainGroundAt(p.X, p.Z)
	return tp(p.X, p.Z, math.max(p.Y + 0.4, ground + 0.4))
end

local function spiralRoute(
	peak: PeakSpec,
	startAngle: number,
	turns: number,
	tStart: number,
	tEnd: number,
	samples: number,
	includeCenter: boolean
): { TrailPoint }
	local pts: { TrailPoint } = {}
	for index = 0, samples do
		local f = index / samples
		local eased = 1 - (1 - f) ^ 1.9
		local t = tStart + (tEnd - tStart) * eased
		local angle = startAngle + turns * math.pi * 2 * f
		local p = peakSurface(peak, angle, t)
		table.insert(pts, liftRoutePoint(p))
	end
	if includeCenter then
		table.insert(pts, tp(peak.X, peak.Z, BASE_Y + peak.BodyHeight + 0.4))
	end
	return pts
end

local function baseFoot(peak: PeakSpec, angleDeg: number, radial: number?): TrailPoint
	local angle = math.rad(angleDeg)
	local r = radial or 1.0
	local x, z = localToWorld(peak, math.cos(angle) * peak.Rx * r, math.sin(angle) * peak.Rz * r)
	return tp(x, z, mountainGroundAt(x, z) + 0.4)
end

local function baseArc(peak: PeakSpec, startDeg: number, endDeg: number, stepDeg: number, radial: number): { TrailPoint }
	local pts: { TrailPoint } = {}
	local count = math.max(1, math.floor((endDeg - startDeg) / stepDeg + 0.5))
	for index = 0, count do
		local ang = startDeg + (endDeg - startDeg) * (index / count)
		table.insert(pts, baseFoot(peak, ang, radial))
	end
	return pts
end

local function midpointRoute(a: TrailPoint, b: TrailPoint): TrailPoint
	local x = (a.X + b.X) * 0.5
	local z = (a.Z + b.Z) * 0.5
	return tp(x, z, math.max(mountainGroundAt(x, z), 0) + 0.4)
end

local function reversed(points: { TrailPoint }): { TrailPoint }
	local out: { TrailPoint } = {}
	for index = #points, 1, -1 do
		table.insert(out, points[index])
	end
	return out
end

local function registerMountainTrail(spec: TrailSpec)
	local dense = densifyMountainTrail(spec.Raw, STEP_SPACING)
	denseRoutes[spec.Name] = dense
	local half = spec.Width * 0.5
	for index = 1, #dense - 1 do
		local a = dense[index]
		local b = dense[index + 1]
		table.insert(trailSegments, {
			Ax = a.X,
			Az = a.Z,
			Bx = b.X,
			Bz = b.Z,
			Ay = a.Y,
			By = b.Y,
			Half = half,
		})
	end
	trailBlockCount += #dense - 1
	local horiz = 0
	for index = 1, #spec.Raw - 1 do
		local a = spec.Raw[index]
		local b = spec.Raw[index + 1]
		horiz += math.sqrt((b.X - a.X) ^ 2 + (b.Z - a.Z) ^ 2)
	end
	if spec.Kind == "bridge" then
		table.insert(bridgeSpans, horiz)
	end
end

local function horizontalDir(ax: number, az: number, bx: number, bz: number): (number, number)
	local dx = bx - ax
	local dz = bz - az
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 0.001 then
		return 1, 0
	end
	return dx / len, dz / len
end

-- Trail visuals --------------------------------------------------------------
local function buildLanding(
	parent: Instance,
	x: number,
	z: number,
	topY: number,
	dirX: number,
	dirZ: number,
	size: number,
	rng: Random
)
	local yaw = math.atan2(dirX, dirZ)
	local color = vary(PATH_LIGHT:Lerp(ARCH_STONE_LIGHT, 0.35), rng, 0.03)
	local cf = CFrame.new(x, topY - 0.75, z) * CFrame.Angles(0, yaw, 0)
	addBlock(parent, "MountainTrailLanding", Vector3.new(size, 1.5, size), cf, color, Enum.Material.Sand, true, true, false, "MountainTrail")
	-- Flat corner stones/chamfers keep the landing edges soft.
	for _, side in { -1, 1 } do
		local wx = x + dirX * (size * 0.5 - 0.9) + math.cos(yaw) * side * (size * 0.5 - 0.9)
		local wz = z + dirZ * (size * 0.5 - 0.9) - math.sin(yaw) * side * (size * 0.5 - 0.9)
		addWedge(
			parent,
			"MountainLandingChamfer",
			Vector3.new(1.45, 1.2, 1.45),
			CFrame.new(wx, topY - 0.8, wz) * CFrame.Angles(0, yaw + math.pi, 0),
			color,
			Enum.Material.Sand,
			true,
			true,
			false,
			false,
			"MountainTrail"
		)
	end
end

local function buildTrailStairs(parent: Instance, dense: { TrailPoint }, width: number, rng: Random)
	for index = 1, #dense - 1 do
		local a = dense[index]
		local b = dense[index + 1]
		local dx = b.X - a.X
		local dy = b.Y - a.Y
		local dz = b.Z - a.Z
		local horiz = math.sqrt(dx * dx + dz * dz)
		if horiz > 0.02 then
			local dirX = dx / horiz
			local dirZ = dz / horiz
			local grade = math.abs(dy) / horiz
			local spacing = math.clamp(MAX_STEP_RISE * 0.96 / math.max(grade, 0.018), 2.4, 5.0)
			local pieces = math.max(1, math.ceil(horiz / spacing))
			local yaw = math.atan2(dirX, dirZ)
			for piece = 0, pieces - 1 do
				local t = (piece + 0.5) / pieces
				local px = a.X + dx * t
				local pz = a.Z + dz * t
				local py = a.Y + dy * t
				local stepLen = (horiz / pieces) * 1.18
				local color = vary(PATH_COLOR:Lerp(if piece % 2 == 0 then PATH_LIGHT else PATH_DARK, rng:NextNumber(0.04, 0.28)), rng, 0.03)
				addBlock(
					parent,
					"MountainTrailStep",
					Vector3.new(width, 1.7, stepLen),
					CFrame.new(px, py - 0.85, pz) * CFrame.Angles(0, yaw, 0),
					color,
					Enum.Material.Sand,
					true,
					true,
					false,
					"MountainTrail"
				)
				-- Flat edge stones (never tall curbs), alternating sides.
				if (piece + index) % 3 == 0 then
					local side = if ((piece + index) // 3) % 2 == 0 then -1 else 1
					local rightX = -dirZ * side
					local rightZ = dirX * side
					local stX = px + rightX * (width * 0.5 - 0.04)
					local stZ = pz + rightZ * (width * 0.5 - 0.04)
					local stoneColor = vary(ARCH_STONE, rng, 0.04)
					addBlock(
						parent,
						"MountainTrailEdgeStone",
						Vector3.new(0.72, 0.14, math.max(1.0, stepLen * 1.45)),
						CFrame.new(stX, py - 0.02, stZ) * CFrame.Angles(0, yaw + rng:NextNumber(-0.04, 0.04), 0),
						stoneColor,
						Enum.Material.Slate,
						false,
						false,
						false,
						"MountainTrailDetail"
					)
				end
			end
		end
	end
end

-- Short, wide, low wooden bridge with sturdy posts, rails, and stone abutments.
local function buildWoodBridge(parent: Instance, dense: { TrailPoint }, width: number, rng: Random)
	for index = 1, #dense - 1 do
		local a = dense[index]
		local b = dense[index + 1]
		local va = Vector3.new(a.X, a.Y, a.Z)
		local vb = Vector3.new(b.X, b.Y, b.Z)
		local dir = vb - va
		local len = dir.Magnitude
		if len > 0.05 then
			local mid = (va + vb) * 0.5
			local cf = CFrame.lookAt(mid, mid + dir, Vector3.yAxis)
			local color = vary(BRIDGE_WOOD:Lerp(BRIDGE_WOOD_DARK, if index % 2 == 0 then 0.22 else 0.06), rng, 0.03)
			addBlock(
				parent,
				"MountainBridgeDeck",
				Vector3.new(width, 0.5, len + 0.65),
				cf * CFrame.new(0, -0.25, 0),
				color,
				Enum.Material.WoodPlanks,
				true,
				true,
				false,
				"MountainTrail"
			)
			for _, side in { -1, 1 } do
				addBlock(
					parent,
					"MountainBridgeRail",
					Vector3.new(0.24, 0.24, len + 0.4),
					cf * CFrame.new(side * (width * 0.5 - 0.35), 1.05, 0),
					BRIDGE_WOOD_DARK,
					Enum.Material.Wood,
					true,
					true,
					false,
					"MountainBridgeDetail"
				)
				addBlock(
					parent,
					"MountainBridgeRailLower",
					Vector3.new(0.16, 0.16, len + 0.4),
					cf * CFrame.new(side * (width * 0.5 - 0.35), 0.58, 0),
					BRIDGE_WOOD_DARK,
					Enum.Material.Wood,
					false,
					false,
					false,
					"MountainBridgeDetail"
				)
			end
			if index % 2 == 1 or index == #dense - 1 then
				local point = dense[index]
				local nxt = dense[math.min(#dense, index + 1)]
				local prv = dense[math.max(1, index - 1)]
				local dirX, dirZ = horizontalDir(prv.X, prv.Z, nxt.X, nxt.Z)
				local rightX = -dirZ
				local rightZ = dirX
				local yaw = math.atan2(dirX, dirZ)
				for _, side in { -1, 1 } do
					local px = point.X + rightX * side * (width * 0.5 - 0.35)
					local pz = point.Z + rightZ * side * (width * 0.5 - 0.35)
					addBlock(
						parent,
						"MountainBridgePost",
						Vector3.new(0.42, 2.1, 0.42),
						CFrame.new(px, point.Y + 1.05, pz) * CFrame.Angles(0, yaw, 0),
						BRIDGE_WOOD_DARK,
						Enum.Material.Wood,
						true,
						true,
						false,
						"MountainBridgeDetail"
					)
					addBlock(
						parent,
						"MountainBridgePostCap",
						Vector3.new(0.58, 0.16, 0.58),
						CFrame.new(px, point.Y + 2.16, pz) * CFrame.Angles(0, yaw, 0),
						BRIDGE_WOOD,
						Enum.Material.Wood,
						false,
						false,
						false,
						"MountainBridgeDetail"
					)
				end
			end
		end
	end
	-- Stone abutments at both ends, tucked into grass.
	for _, idx in { 1, #dense } do
		local p = dense[idx]
		local color = vary(ARCH_STONE, rng, 0.04)
		addBlock(
			parent,
			"MountainBridgeAbutment",
			Vector3.new(width + 1.8, 2.0, 2.2),
			CFrame.new(p.X, p.Y - 1.35, p.Z),
			color,
			Enum.Material.Slate,
			true,
			true,
			true,
			"MountainSupport"
		)
		buildGrassBank(parent, p.X + rng:NextNumber(-2, 2), p.Z + rng:NextNumber(-2, 2), p.Y - 0.55, 7.5, 4.2, 1.1, rng)
	end
end

local function buildTrailCairns(parent: Instance, spec: TrailSpec, dense: { TrailPoint }, rng: Random)
	if spec.Kind == "bridge" then
		return
	end
	for _, fraction in (spec.CairnFractions or ({} :: { number })) do
		local idx = math.clamp(math.round(fraction * (#dense - 1)) + 1, 1, #dense)
		local a = dense[math.max(1, idx - 1)]
		local b = dense[math.min(#dense, idx + 1)]
		local dirX, dirZ = horizontalDir(a.X, a.Z, b.X, b.Z)
		local rightX = -dirZ
		local rightZ = dirX
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local off = spec.Width * 0.5 + 1.2
		local x = dense[idx].X + rightX * side * off
		local z = dense[idx].Z + rightZ * side * off
		local y = dense[idx].Y - 0.78
		local sizes = { 1.35, 1.0, 0.7, 0.48 }
		local current = y
		for stackIndex, size in sizes do
			local h = if stackIndex == 1 then 0.62 else 0.46
			local warmStone = ROCK_COLORS[(stackIndex + idx) % #ROCK_COLORS + 1]:Lerp(ROCK_TAN, 0.35)
			addBlock(
				parent,
				"MountainCairn",
				Vector3.new(size, h, size * rng:NextNumber(0.85, 1.12)),
				CFrame.new(x + rng:NextNumber(-0.08, 0.08), current + h * 0.5, z + rng:NextNumber(-0.08, 0.08))
					* CFrame.Angles(math.rad(rng:NextNumber(-7, 7)), rng:NextNumber(0, math.pi * 2), math.rad(rng:NextNumber(-7, 7))),
				vary(warmStone, rng, 0.04),
				Enum.Material.Slate,
				true,
				false,
				false,
				"MountainCairn"
			)
			current += h * 0.9
		end
	end
end

-- Low rope rails where a trail edge borders a drop (and along bridges).
local function buildDropRails(parent: Instance, spec: TrailSpec, dense: { TrailPoint }, rng: Random)
	if spec.Kind == "bridge" then
		return
	end
	local postEvery = 2
	for sideIndex, side in { -1, 1 } do
		local lastPost: TrailPoint? = nil
		for index = 1, #dense, postEvery do
			local p = dense[index]
			local prev = dense[math.max(1, index - 1)]
			local nxt = dense[math.min(#dense, index + 1)]
			local dirX, dirZ = horizontalDir(prev.X, prev.Z, nxt.X, nxt.Z)
			local rightX = -dirZ
			local rightZ = dirX
			local off = spec.Width * 0.5 + 0.5
			local px = p.X + rightX * side * off
			local pz = p.Z + rightZ * side * off
			local sideGround = mountainGroundAt(px, pz)
			local drop = (p.Y - 0.4) - sideGround
			local nearBridgeEnd = spec.To == "saltpineBase" or spec.From == "saltpineBase" or spec.Name == "SaltpineSaddleLoop"
			if drop > 4.5 or (nearBridgeEnd and drop > 1.2) then
				if drop > MAX_TRAIL_DROP then
					trailDropRail[spec.Name .. ":" .. tostring(sideIndex) .. ":" .. tostring(index)] = true
				end
				local baseY = p.Y - 0.82
				addBlock(
					parent,
					"MountainRopePost",
					Vector3.new(0.26, 1.25, 0.26),
					CFrame.new(px, baseY + 0.62, pz) * CFrame.Angles(0, math.atan2(dirX, dirZ), 0),
					LAMP_WOOD,
					Enum.Material.Wood,
					true,
					true,
					false,
					"MountainRopeRail"
				)
				local prior = lastPost
				if prior then
					local dx = px - prior.X
					local dy = (baseY + 0.95) - (prior.Y - 0.82 + 0.95)
					local dz = pz - prior.Z
					local len = math.sqrt(dx * dx + dy * dy + dz * dz)
					if len > 0.2 then
						local mid = Vector3.new((px + prior.X) * 0.5, (baseY + prior.Y - 0.82) * 0.5 + 0.95, (pz + prior.Z) * 0.5)
						addBlock(
							parent,
							"MountainRopeRail",
							Vector3.new(0.08, 0.08, len),
							CFrame.lookAt(mid, mid + Vector3.new(dx, dy, dz), Vector3.yAxis),
							ROPE_COLOR,
							Enum.Material.Fabric,
							false,
							false,
							false,
							"MountainRopeRail"
						)
					end
				end
				lastPost = tp(px, pz, p.Y)
			end
		end
	end
end

local function buildBench(parent: Instance, x: number, z: number, topY: number, dirX: number, dirZ: number)
	local yaw = math.atan2(dirX, dirZ)
	local cf = CFrame.new(x, topY, z) * CFrame.Angles(0, yaw, 0)
	addBlock(parent, "MountainBenchSeat", Vector3.new(4.2, 0.4, 1.5), cf * CFrame.new(0, 1.15, 0), BRIDGE_WOOD, Enum.Material.WoodPlanks, true, true, false, "MountainRestArea")
	addBlock(parent, "MountainBenchBack", Vector3.new(4.2, 0.95, 0.3), cf * CFrame.new(0, 1.8, 0.6), BRIDGE_WOOD, Enum.Material.WoodPlanks, true, true, false, "MountainRestArea")
	for _, side in { -1, 1 } do
		addBlock(parent, "MountainBenchLeg", Vector3.new(0.4, 1.1, 1.15), cf * CFrame.new(side * 1.6, 0.55, 0), BRIDGE_WOOD_DARK, Enum.Material.Wood, true, true, false, "MountainRestArea")
	end
end

local function buildMountainLamp(parent: Instance, x: number, z: number, gy: number, rng: Random)
	local root = CFrame.new(x, gy, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	addBlock(parent, "MountainLampBase", Vector3.new(0.72, 0.3, 0.72), root * CFrame.new(0, 0.15, 0), LAMP_STONE, Enum.Material.Slate, true, true, false, "MountainLampDetail")
	addBlock(parent, "MountainLampPost", Vector3.new(0.24, 2.8, 0.24), root * CFrame.new(0, 1.6, 0), LAMP_WOOD, Enum.Material.Wood, true, true, false, "MountainLampDetail")
	addBlock(parent, "MountainLampCap", Vector3.new(0.78, 0.1, 0.78), root * CFrame.new(0, 3.22, 0), LAMP_METAL, Enum.Material.Metal, false, false, false, "MountainLampDetail")
	addBlock(parent, "MountainLampTray", Vector3.new(0.64, 0.09, 0.64), root * CFrame.new(0, 2.78, 0), LAMP_METAL, Enum.Material.Metal, false, false, false, "MountainLampDetail")
	local glass = addBlock(
		parent,
		"MountainLampGlass",
		Vector3.new(0.54, 0.54, 0.54),
		root * CFrame.new(0, 3.0, 0),
		Color3.fromRGB(198, 178, 142),
		Enum.Material.SmoothPlastic,
		false,
		false,
		false,
		"MountainLampDetail"
	)
	for _, offset in { Vector3.new(-0.34, 0, 0), Vector3.new(0.34, 0, 0), Vector3.new(0, 0, -0.34), Vector3.new(0, 0, 0.34) } do
		addBlock(
			parent,
			"MountainLampCage",
			Vector3.new(0.045, 0.62, 0.045),
			root * CFrame.new(offset.X, 3.0, offset.Z),
			LAMP_METAL,
			Enum.Material.Metal,
			false,
			false,
			false,
			"MountainLampDetail"
		)
	end
	local light = Instance.new("PointLight")
	light.Name = "LampGlow"
	light.Color = Color3.fromRGB(255, 200, 120)
	light.Brightness = 2.6
	light.Range = 19
	light.Shadows = false
	light.Enabled = false
	light.Parent = glass
	EnvironmentService.registerLamp(glass, light)
end

-- Soft grass embankment under a raised trail / ridge where the raw terrain drops.
local function buildTrailEmbankment(parent: Instance, dense: { TrailPoint }, width: number, rng: Random)
	for index = 1, #dense, 2 do
		local p = dense[index]
		if inWaterfallZone(p.X, p.Z, width) then
			continue
		end
		local ground = mountainGroundAt(p.X, p.Z)
		local trailGround = p.Y - 0.4
		local gap = trailGround - ground
		if gap > 1.4 then
			local prev = dense[math.max(1, index - 1)]
			local nxt = dense[math.min(#dense, index + 1)]
			local dirX, dirZ = horizontalDir(prev.X, prev.Z, nxt.X, nxt.Z)
			local yaw = math.atan2(dirX, dirZ)
			local bankH = math.min(8.0, gap + 1.2)
			buildGrassBank(parent, p.X, p.Z, trailGround - 0.75, width + 3.2, 5.2, bankH, rng, yaw, true)
		end
	end
end

local function buildTrailVisuals(parent: Instance, spec: TrailSpec, dense: { TrailPoint }, rng: Random)
	if #dense < 2 then
		return
	end
	if spec.Kind == "bridge" then
		buildWoodBridge(parent, dense, spec.Width, rng)
		buildTrailCairns(parent, spec, dense, rng)
		return
	end
	buildTrailStairs(parent, dense, spec.Width, rng)
	buildTrailEmbankment(parent, dense, spec.Width, rng)
	buildDropRails(parent, spec, dense, rng)
	buildTrailCairns(parent, spec, dense, rng)

	-- Explicit landings / rest pads.
	for _, fraction in (spec.LandingFractions or ({} :: { number })) do
		local idx = math.clamp(math.round(fraction * (#dense - 1)) + 1, 1, #dense)
		local p = dense[idx]
		local prev = dense[math.max(1, idx - 1)]
		local nxt = dense[math.min(#dense, idx + 1)]
		local dirX, dirZ = horizontalDir(prev.X, prev.Z, nxt.X, nxt.Z)
		buildLanding(parent, p.X, p.Z, p.Y + 0.02, dirX, dirZ, math.max(8.6, spec.Width + 2.2), rng)
	end
	-- Automatic landings roughly every 25 studs along climbing trails.
	local odometer = 0
	local lastLanding = 0
	for index = 1, #dense - 1 do
		local a = dense[index]
		local b = dense[index + 1]
		odometer += math.sqrt((b.X - a.X) ^ 2 + (b.Z - a.Z) ^ 2)
		if odometer - lastLanding >= 25 and index < #dense - 4 then
			lastLanding = odometer
			local dirX, dirZ = horizontalDir(a.X, a.Z, b.X, b.Z)
			buildLanding(parent, a.X, a.Z, a.Y + 0.01, dirX, dirZ, math.max(8.6, spec.Width + 2.2), rng)
		end
	end
	for _, fraction in (spec.BenchFractions or ({} :: { number })) do
		local idx = math.clamp(math.round(fraction * (#dense - 1)) + 1, 1, #dense)
		local p = dense[idx]
		local prev = dense[math.max(1, idx - 1)]
		local nxt = dense[math.min(#dense, idx + 1)]
		local dirX, dirZ = horizontalDir(prev.X, prev.Z, nxt.X, nxt.Z)
		local rightX = -dirZ
		local rightZ = dirX
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		buildBench(parent, p.X + rightX * side * (spec.Width * 0.5 + 2.4), p.Z + rightZ * side * (spec.Width * 0.5 + 2.4), p.Y + 0.02, dirX, dirZ)
	end
	-- A few grass banks and flower tufts along the lower path edges.
	local bankStride = math.max(4, math.floor(#dense / 6))
	for index = bankStride, #dense - 2, bankStride do
		local p = dense[index]
		local prev = dense[index - 1]
		local nxt = dense[index + 1]
		local dirX, dirZ = horizontalDir(prev.X, prev.Z, nxt.X, nxt.Z)
		local rightX = -dirZ
		local rightZ = dirX
		for _, side in { -1, 1 } do
			if rng:NextNumber() < 0.72 then
				local w = rng:NextNumber(5.0, 7.5)
				local d = rng:NextNumber(6.0, 9.0)
				local off = spec.Width * 0.5 + w * 0.5 + 0.75
				local bx = p.X + rightX * side * off
				local bz = p.Z + rightZ * side * off
				if not inWaterfallZone(bx, bz, w * 0.5) and not segmentBlocked(bx, bz, w * 0.5, p.Y + 0.2) then
					-- segmentBlocked sees this trail itself; only bank when truly clear.
					local terrain = mountainGroundAt(bx, bz)
					local top = math.min(p.Y - 0.15, terrain + 2.2)
					if p.Y - terrain < 5.5 and top - terrain > 0.6 then
						local yaw = math.atan2(dirX, dirZ)
						local color, _ = grassLook(rng, p.Y / 72)
						addBlock(
							parent,
							"MountainTrailGrassBank",
							Vector3.new(w, 2.2, d),
							CFrame.new(bx, top - 1.1, bz) * CFrame.Angles(0, yaw, 0),
							color,
							Enum.Material.Grass,
							true,
							false,
							false,
							"MountainGrass",
							{ Surface = true, Grass = true, SlopeDeg = 24, VerticalRun = 1.1 }
						)
					end
				end
			end
		end
	end
end

local function buildTrailLampSpots(parent: Instance, specs: { TrailSpec }, rng: Random)
	for _, spec in specs do
		local dense = denseRoutes[spec.Name]
		if dense then
			for _, entry in (spec.LampFractions or ({} :: { { Fraction: number, Side: number } })) do
				local idx = math.clamp(math.round(entry.Fraction * (#dense - 1)) + 1, 1, #dense)
				local p = dense[idx]
				local prev = dense[math.max(1, idx - 1)]
				local nxt = dense[math.min(#dense, idx + 1)]
				local dirX, dirZ = horizontalDir(prev.X, prev.Z, nxt.X, nxt.Z)
				local rightX = -dirZ
				local rightZ = dirX
				local off = spec.Width * 0.5 + 1.1
				local lx = p.X + rightX * entry.Side * off
				local lz = p.Z + rightZ * entry.Side * off
				if not inWaterfallZone(lx, lz, 1.5) then
					buildMountainLamp(parent, lx, lz, p.Y - 0.78, rng)
				end
			end
		end
	end
end

-- Summit markers / trailhead sign ---------------------------------------------
local function buildSummitMarker(parent: Instance, peak: PeakSpec)
	local x, z = localToWorld(peak, 3.8, 1.4)
	local topY = BASE_Y + peak.BodyHeight + 0.25
	local cf = CFrame.new(x, topY, z) * CFrame.Angles(0, peak.Yaw, 0)
	addBlock(parent, "MountainSummitCairn", Vector3.new(2.7, 1.0, 2.7), cf * CFrame.new(0, 0.5, 0), ARCH_STONE, Enum.Material.Slate, true, true, false, "MountainSummit")
	addBlock(parent, "MountainSummitCairnTop", Vector3.new(1.8, 0.7, 1.8), cf * CFrame.new(0.15, 1.3, -0.1) * CFrame.Angles(0, 0.5, 0), ARCH_STONE_LIGHT, Enum.Material.Slate, true, true, false, "MountainSummit")
	local board = addBlock(
		parent,
		"MountainSummitBoard",
		Vector3.new(3.1, 0.8, 0.18),
		cf * CFrame.new(0, 1.75, -1.15) * CFrame.Angles(math.rad(-16), 0, 0),
		Color3.fromRGB(247, 241, 228),
		Enum.Material.SmoothPlastic,
		true,
		true,
		false,
		"MountainSummit"
	)
	local surface = Instance.new("SurfaceGui")
	surface.Name = "SummitNameGui"
	surface.Adornee = board
	surface.Face = Enum.NormalId.Front
	surface.LightInfluence = 0
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(460, 120)
	surface.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -12, 1, -8)
	label.Position = UDim2.fromOffset(6, 4)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = string.upper(peak.Name)
	label.TextColor3 = Color3.fromRGB(58, 56, 50)
	label.TextScaled = true
	label.Parent = surface
	addBlock(parent, "MountainSummitPole", Vector3.new(0.28, 5.6, 0.28), cf * CFrame.new(1.1, 3.2, 0.65), LAMP_WOOD, Enum.Material.Wood, true, true, false, "MountainSummit")
	addBlock(parent, "MountainSummitFlag", Vector3.new(2.2, 1.1, 0.14), cf * CFrame.new(2.2, 5.6, 0.65), peak.MarkerColor, Enum.Material.Fabric, false, false, false, "MountainSummit")
end

local function buildTrailSign(parent: Instance, x: number, z: number, title: string, yaw: number)
	local gy = BASE_Y
	local base = CFrame.new(x, gy, z) * CFrame.Angles(0, math.rad(yaw), 0)
	addBlock(parent, "MountainTrailSignPost", Vector3.new(0.4, 8.2, 0.4), base * CFrame.new(0, 4.1, 0), LAMP_WOOD, Enum.Material.Wood, true, false, true, "MountainTrailSign")
	addBlock(parent, "MountainTrailSignBoard", Vector3.new(5.2, 1.6, 0.28), base * CFrame.new(0, 6.9, 0), Color3.fromRGB(156, 119, 84), Enum.Material.WoodPlanks, true, false, true, "MountainTrailSign")
	local function face(offsetZ: number, faceId: Enum.NormalId, panelName: string, guiName: string)
		local panel = addBlock(
			parent,
			panelName,
			Vector3.new(4.75, 1.25, 0.08),
			base * CFrame.new(0, 6.9, offsetZ),
			Color3.fromRGB(247, 241, 228),
			Enum.Material.SmoothPlastic,
			false,
			false,
			false,
			"MountainTrailSign"
		)
		local surface = Instance.new("SurfaceGui")
		surface.Name = guiName
		surface.Adornee = panel
		surface.Face = faceId
		surface.LightInfluence = 0
		surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		surface.CanvasSize = Vector2.new(840, 220)
		surface.Parent = panel
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, -40, 1, -22)
		label.Position = UDim2.fromOffset(20, 11)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.Text = title
		label.TextColor3 = Color3.fromRGB(58, 56, 50)
		label.TextSize = 78
		label.Parent = surface
	end
	face(-0.18, Enum.NormalId.Front, "MountainSignPanel", "MountainSignText")
	face(0.18, Enum.NormalId.Back, "MountainSignPanelBack", "MountainSignTextBack")
end

-- Vegetation and soft props ---------------------------------------------------
local function nearAnySpot(x: number, z: number, spots: { Vector3 }, radius: number): boolean
	for _, spot in spots do
		local dx = spot.X - x
		local dz = spot.Z - z
		if dx * dx + dz * dz < radius * radius then
			return true
		end
	end
	return false
end

local function placeTree(
	parent: Instance,
	x: number,
	z: number,
	kind: TreeModels.TreeKind,
	rng: Random,
	scale: number,
	forageSpots: { Vector3 },
	minTrailClear: number
)
	if inWaterfallZone(x, z, 3.5) then
		return false
	end
	if nearAnySpot(x, z, forageSpots, 4.8) then
		return false
	end
	local y = mountainGroundAt(x, z)
	if y > 30 then
		return false
	end
	if segmentBlocked(x, z, minTrailClear, y + 13) then
		return false
	end
	-- Sink the trunk base slightly so trees root into blocky terraces cleanly.
	TreeModels.spawnScaled(parent, Vector3.new(x, y - 0.9, z), rng, kind, scale)
	return true
end

local function buildDressing(parent: Instance, rng: Random, forageSpots: { Vector3 })
	for _, peak in PEAKS do
		buildSummitMarker(parent, peak)
	end

	-- Tree clusters on lower / mid slopes (clusters of 4-6, never in rows).
	for _, peak in PEAKS do
		local clusterCount = if peak.BodyHeight >= 40 then 3 else 2
		for cluster = 1, clusterCount do
			local cAngle = (cluster / clusterCount) * math.pi * 2 + peak.Seed * 0.57 + rng:NextNumber(-0.3, 0.3)
			local cRadial = rng:NextNumber(1.07, 1.26)
			local cx, cz = localToWorld(peak, math.cos(cAngle) * peak.Rx * cRadial, math.sin(cAngle) * peak.Rz * cRadial)
			local members = rng:NextInteger(4, if clusterCount > 2 then 6 else 5)
			for member = 1, members do
				local angle = (member / members) * math.pi * 2 + rng:NextNumber(-0.5, 0.5)
				local dist = rng:NextNumber(2.5, 9.5)
				local x = cx + math.cos(angle) * dist
				local z = cz + math.sin(angle) * dist
				local roll = rng:NextNumber()
				local kind: TreeModels.TreeKind
				if roll < 0.34 then
					kind = "pine"
				elseif roll < 0.58 then
					kind = "broadleaf"
				elseif roll < 0.72 then
					kind = "birch"
				elseif roll < 0.81 then
					kind = "tall"
				elseif roll < 0.87 then
					kind = "cherry"
				elseif roll < 0.93 then
					kind = "maple"
				else
					kind = "wide"
				end
				placeTree(parent, x, z, kind, rng, rng:NextNumber(0.82, 1.18), forageSpots, 3.0)
			end
		end
		-- Sparse windswept pine near a mid-upper shoulder.
		local wAngle = peak.Seed * 0.91 + 1.3
		local wx, wz = localToWorld(peak, math.cos(wAngle) * peak.Rx * 0.42, math.sin(wAngle) * peak.Rz * 0.42)
		if peak.BodyHeight >= 40 then
			placeTree(parent, wx, wz, if rng:NextNumber() < 0.6 then "pine" else "dead", rng, rng:NextNumber(0.72, 0.95), forageSpots, 3.2)
		end
		-- Mid/lower slope groves around the shoulders.
		for grove = 1, if peak.BodyHeight >= 40 then 4 else 3 do
			local gAngle = peak.Seed * 0.61 + grove * 1.8 + rng:NextNumber(-0.2, 0.2)
			local gRadial = rng:NextNumber(0.72, 1.05)
			local gx, gz = localToWorld(peak, math.cos(gAngle) * peak.Rx * gRadial, math.sin(gAngle) * peak.Rz * gRadial)
			local trees = rng:NextInteger(3, 5)
			for tree = 1, trees do
				local ta = (tree / trees) * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
				local td = rng:NextNumber(2.0, 6.5)
				local roll = rng:NextNumber()
				local kind: TreeModels.TreeKind
				if roll < 0.38 then
					kind = "pine"
				elseif roll < 0.62 then
					kind = "broadleaf"
				elseif roll < 0.77 then
					kind = "birch"
				elseif roll < 0.86 then
					kind = "maple"
				elseif roll < 0.93 then
					kind = "cherry"
				else
					kind = "tall"
				end
				placeTree(parent, gx + math.cos(ta) * td, gz + math.sin(ta) * td, kind, rng, rng:NextNumber(0.78, 1.08), forageSpots, 2.8)
			end
		end
	end
	-- Extra rounded lowland tree groves in the meadow forts between peaks.
	local groveCenters: { { X: number, Z: number } } = {
		{ X = -114, Z = 96 }, { X = -122, Z = 106 }, { X = -236, Z = 140 },
		{ X = -226, Z = -26 }, { X = -236, Z = -36 }, { X = -302, Z = -54 },
		{ X = -294, Z = -64 }, { X = -390, Z = -30 }, { X = -392, Z = -20 },
		{ X = -296, Z = 62 }, { X = -306, Z = 56 }, { X = -188, Z = 160 },
		{ X = -176, Z = 150 }, { X = -134, Z = 68 }, { X = -342, Z = 58 },
	}
	for groveIndex, center in groveCenters do
		for member = 1, 3 do
			local angle = (member / 3) * math.pi * 2 + groveIndex * 0.7
			local dist = rng:NextNumber(2.5, 8.0)
			local x = center.X + math.cos(angle) * dist
			local z = center.Z + math.sin(angle) * dist
			local roll = rng:NextNumber()
			local kind: TreeModels.TreeKind = if roll < 0.4 then "birch" elseif roll < 0.68 then "maple" elseif roll < 0.86 then "broadleaf" else "cherry"
			placeTree(parent, x, z, kind, rng, rng:NextNumber(0.85, 1.15), forageSpots, 3.2)
		end
	end
	-- A few extra trail-side trees in the open foothill clearings.
	local trailTrees: { { X: number, Z: number, Kind: TreeModels.TreeKind } } = {
		{ X = -92, Z = 48, Kind = "birch" },
		{ X = -116, Z = 62, Kind = "maple" },
		{ X = -138, Z = 96, Kind = "pine" },
		{ X = -170, Z = 140, Kind = "cherry" },
		{ X = -228, Z = 154, Kind = "broadleaf" },
		{ X = -304, Z = 118, Kind = "pine" },
		{ X = -280, Z = 78, Kind = "birch" },
		{ X = -190, Z = 66, Kind = "pine" },
		{ X = -260, Z = -8, Kind = "broadleaf" },
		{ X = -300, Z = -58, Kind = "maple" },
		{ X = -380, Z = 82, Kind = "pine" },
		{ X = -400, Z = -12, Kind = "birch" },
	}
	for index, entry in trailTrees do
		placeTree(parent, entry.X, entry.Z, entry.Kind, rng, 0.9 + (index % 3) * 0.08, forageSpots, 3.2)
	end

	-- Ferns, bushes, flower patches, mossy boulders, and fallen logs.
	local function tryGroundProp(x: number, z: number, kind: TreeModels.TreeKind, scale: number)
		if inWaterfallZone(x, z, 2.5) or nearAnySpot(x, z, forageSpots, 3.5) then
			return
		end
		local y = mountainGroundAt(x, z)
		if y > 34 or segmentBlocked(x, z, 1.8, y + 3.2) then
			return
		end
		TreeModels.spawnScaled(parent, Vector3.new(x, y - 0.35, z), rng, kind, scale)
	end
	for _, peak in PEAKS do
		for index = 1, 14 do
			local angle = rng:NextNumber(0, math.pi * 2)
			local radial = rng:NextNumber(0.42, 1.32)
			local x, z = localToWorld(peak, math.cos(angle) * peak.Rx * radial, math.sin(angle) * peak.Rz * radial)
			local kind: TreeModels.TreeKind = if index % 3 == 0 then "bush" elseif index % 3 == 1 then "fern" else "fern"
			tryGroundProp(x, z, kind, rng:NextNumber(0.75, 1.15))
		end
		-- Flower patches (small colored blocks, non-collidable).
		for index = 1, 4 do
			local angle = rng:NextNumber(0, math.pi * 2)
			local radial = rng:NextNumber(1.04, 1.32)
			local px, pz = localToWorld(peak, math.cos(angle) * peak.Rx * radial, math.sin(angle) * peak.Rz * radial)
			if not inWaterfallZone(px, pz, 2.5) and not segmentBlocked(px, pz, 2.0, 3.5) and mountainGroundAt(px, pz) < 12 then
				local baseY = mountainGroundAt(px, pz)
				local count = rng:NextInteger(3, 5)
				for petal = 1, count do
					local a = (petal / count) * math.pi * 2
					local fx = px + math.cos(a) * rng:NextNumber(0.5, 1.6)
					local fz = pz + math.sin(a) * rng:NextNumber(0.5, 1.6)
					local color = FLOWER_COLORS[rng:NextInteger(1, #FLOWER_COLORS)]
					addBlock(
						parent,
						"MountainFlowerPatch",
						Vector3.new(rng:NextNumber(0.32, 0.55), rng:NextNumber(0.35, 0.65), rng:NextNumber(0.32, 0.55)),
						CFrame.new(fx, baseY + 0.45, fz) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
						color,
						Enum.Material.Grass,
						false,
						false,
						false,
						"MountainFlower"
					)
				end
			end
		end
		-- Mossy boulder cluster.
		for index = 1, 3 do
			local angle = rng:NextNumber(0, math.pi * 2)
			local radial = rng:NextNumber(1.04, 1.27)
			local px, pz = localToWorld(peak, math.cos(angle) * peak.Rx * radial, math.sin(angle) * peak.Rz * radial)
			if not inWaterfallZone(px, pz, 3.0) and not segmentBlocked(px, pz, 2.6, mountainGroundAt(px, pz) + 2.8) and mountainGroundAt(px, pz) < 16 then
				local baseY = mountainGroundAt(px, pz)
				local w = rng:NextNumber(2.4, 4.2)
				local h = rng:NextNumber(1.6, 2.6)
				local color = ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)]:Lerp(MOSS_GREEN, rng:NextNumber(0.25, 0.5))
				addBlock(
					parent,
					"MountainMossyBoulder",
					Vector3.new(w, h, w * rng:NextNumber(0.8, 1.15)),
					CFrame.new(px, baseY + h * 0.42, pz)
						* CFrame.Angles(math.rad(rng:NextNumber(-10, 10)), rng:NextNumber(0, math.pi * 2), math.rad(rng:NextNumber(-10, 10))),
					vary(color, rng, 0.04),
					Enum.Material.Slate,
					true,
					false,
					false,
					"MountainChunk"
				)
			end
		end
		-- Fallen log.
		local logAngle = rng:NextNumber(0, math.pi * 2)
		local logRadial = rng:NextNumber(1.1, 1.28)
		local lx, lz = localToWorld(peak, math.cos(logAngle) * peak.Rx * logRadial, math.sin(logAngle) * peak.Rz * logRadial)
		if not inWaterfallZone(lx, lz, 4.0) and not segmentBlocked(lx, lz, 4.2, mountainGroundAt(lx, lz) + 2) then
			local baseY = mountainGroundAt(lx, lz)
			local yaw = rng:NextNumber(0, math.pi * 2)
			addBlock(
				parent,
				"MountainFallenLog",
				Vector3.new(1.05, 1.0, rng:NextNumber(4.8, 7.2)),
				CFrame.new(lx, baseY + 0.5, lz) * CFrame.Angles(0, yaw, math.rad(rng:NextNumber(-4, 4))),
				Color3.fromRGB(118, 92, 68),
				Enum.Material.Wood,
				true,
				false,
				false,
				"MountainLog"
			)
			addBlock(
				parent,
				"MountainFallenLogMoss",
				Vector3.new(1.1, 0.22, 2.2),
				CFrame.new(lx + math.sin(yaw) * 1.0, baseY + 1.0, lz + math.cos(yaw) * 1.0) * CFrame.Angles(0, yaw, 0),
				MOSS_GREEN,
				Enum.Material.Grass,
				false,
				false,
				false,
				"MountainLog"
			)
		end
	end
	-- Ferns and bushes along the lower trail sides.
	local trailBushes: { { X: number, Z: number } } = {
		{ X = -88, Z = 28 }, { X = -104, Z = 32 }, { X = -112, Z = 70 }, { X = -146, Z = 70 }, { X = -168, Z = 96 },
		{ X = -232, Z = 138 }, { X = -244, Z = 110 }, { X = -278, Z = 96 }, { X = -292, Z = 132 }, { X = -356, Z = 108 },
		{ X = -392, Z = 90 }, { X = -378, Z = 74 }, { X = -384, Z = -30 }, { X = -362, Z = -44 }, { X = -330, Z = -30 },
		{ X = -266, Z = -110 }, { X = -246, Z = -72 }, { X = -212, Z = -28 }, { X = -182, Z = -52 }, { X = -162, Z = 66 },
	}
	for index, entry in trailBushes do
		tryGroundProp(entry.X, entry.Z, if index % 2 == 0 then "bush" else "fern", 0.95 + (index % 3) * 0.1)
	end
end

-- Gentle stepped waterfall cascade + shallow pond ------------------------------
local function buildWaterfallFeature(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Waterfall"
	folder.Parent = parent
	local rng = Random.new(MOUNTAIN_SEED + 909)

	local function waterBlock(name: string, size: Vector3, cf: CFrame, transparency: number, color: Color3?, collide: boolean?)
		local p = addBlock(
			folder,
			name,
			size,
			cf,
			color or WATER_COLOR,
			Enum.Material.SmoothPlastic,
			collide == true,
			false,
			false,
			"MountainWater"
		)
		p.Transparency = transparency
		p.Reflectance = 0.04
		return p
	end

	local function foamBlock(name: string, size: Vector3, cf: CFrame, transparency: number)
		local p = addBlock(folder, name, size, cf, FOAM_COLOR, Enum.Material.SmoothPlastic, false, false, false, "MountainWater")
		p.Transparency = transparency
		return p
	end

	local function shelf(name: string, cx: number, cz: number, topY: number, w: number, d: number)
		local rockColor, rockMaterial = rockLook(rng, 0.2, 2)
		local groundY = math.min(mountainGroundAt(cx, cz), topY - 1.6)
		local rockBottom = groundY - 1.6
		local rockHeight = math.max(2.4, topY - 0.4 - rockBottom)
		addBlock(
			folder,
			name .. "Rock",
			Vector3.new(w, rockHeight, d),
			CFrame.new(cx, topY - 0.4 - rockHeight * 0.5, cz),
			WET_ROCK:Lerp(rockColor, 0.35),
			rockMaterial,
			true,
			true,
			false,
			"MountainChunk",
			{ Surface = true, Grass = false, SlopeDeg = 36, VerticalRun = math.min(7, rockHeight) }
		)
		local grassColor, _ = grassLook(rng, 0.2)
		addBlock(
			folder,
			name .. "GrassCap",
			Vector3.new(w + 0.8, 0.75, d + 0.8),
			CFrame.new(cx, topY - 0.32, cz),
			grassColor,
			Enum.Material.Grass,
			true,
			true,
			false,
			"MountainGrass",
			{ Surface = true, Grass = true, SlopeDeg = 10, VerticalRun = 0.75 }
		)
	end

	-- Five low ledges (each drop ~1.8 studs) from the east foot into a shallow pond.
	local shelves = {
		{ X = -145.5, Z = 112, TopY = 10.0, W = 11.0, D = 14.0, WaterY = 10.28 },
		{ X = -142.0, Z = 112, TopY = 8.2, W = 9.5, D = 12.5, WaterY = 8.46 },
		{ X = -138.5, Z = 112, TopY = 6.4, W = 9.0, D = 11.5, WaterY = 6.66 },
		{ X = -135.0, Z = 112, TopY = 4.6, W = 8.5, D = 10.5, WaterY = 4.86 },
		{ X = -131.5, Z = 112, TopY = 2.8, W = 8.0, D = 9.8, WaterY = 3.06 },
	}
	for index, s in shelves do
		shelf("WaterfallLedge" .. index, s.X, s.Z, s.TopY, s.W, s.D)
		local basinColor = WATER_GLOW:Lerp(WATER_COLOR, 0.55)
		waterBlock("WaterfallBasin" .. index, Vector3.new(s.W - 2.6, 0.22, s.D - 3.4), CFrame.new(s.X + 0.4, s.WaterY, s.Z), 0.28, basinColor)
		foamBlock(
			"WaterfallFoam" .. index,
			Vector3.new(2.6, 0.08, 2.0),
			CFrame.new(s.X - s.W * 0.30, s.WaterY + 0.09, s.Z + rng:NextNumber(-1.0, 1.0)),
			0.4
		)
		-- Sloped transparent water sheet from this ledge to the next.
		local nextShelf = shelves[index + 1]
		local upperX = s.X + s.W * 0.42
		local lowerX = if nextShelf then nextShelf.X + nextShelf.W * 0.18 else -127.5
		local lowerY = if nextShelf then nextShelf.WaterY + 0.1 else 1.75
		local a = Vector3.new(upperX, s.WaterY + 0.1, s.Z)
		local b = Vector3.new(lowerX, lowerY, s.Z)
		local delta = b - a
		local length = delta.Magnitude
		local mid = (a + b) * 0.5
		local cf = CFrame.lookAt(mid, b, Vector3.yAxis)
		waterBlock("WaterfallSheet" .. index, Vector3.new(5.2, 0.14, length + 0.35), cf, 0.24, WATER_COLOR)
		waterBlock("WaterfallSheetCore" .. index, Vector3.new(2.2, 0.1, length + 0.3), cf * CFrame.new(0, 0.08, 0), 0.42, WATER_GLOW)
	end

	-- Shallow pond basin + water slabs.
	local pondX, pondZ = -127.5, 112
	addBlock(
		folder,
		"WaterfallPondFloor",
		Vector3.new(15.5, 1.3, 14.0),
		CFrame.new(pondX, 0.65, pondZ),
		WET_ROCK:Lerp(ARCH_STONE, 0.35),
		Enum.Material.Slate,
		true,
		true,
		false,
		"MountainChunk",
		{ Surface = true, Grass = false, SlopeDeg = 20, VerticalRun = 1.3 }
	)
	waterBlock("WaterfallPondMain", Vector3.new(14.6, 0.3, 10.8), CFrame.new(pondX, 1.46, pondZ), 0.34, WATER_COLOR:Lerp(WATER_GLOW, 0.25), true)
	waterBlock("WaterfallPondCross", Vector3.new(9.6, 0.28, 13.0), CFrame.new(pondX, 1.45, pondZ), 0.42, WATER_COLOR:Lerp(WATER_GLOW, 0.25), true)
	foamBlock("WaterfallPondFoam", Vector3.new(4.8, 0.1, 3.6), CFrame.new(pondX - 4.2, 1.66, pondZ), 0.42)
	foamBlock("WaterfallPondFoamEdge", Vector3.new(2.4, 0.08, 1.8), CFrame.new(pondX + 3.8, 1.64, pondZ + 3.2), 0.55)

	-- Grass banks and mossy rim stones around the pond.
	for index = 1, 10 do
		local angle = (index / 10) * math.pi * 2 + rng:NextNumber(-0.12, 0.12)
		local rx = 9.2 + rng:NextNumber(-0.4, 0.8)
		local rz = 7.8 + rng:NextNumber(-0.4, 0.8)
		local x = pondX + math.cos(angle) * rx
		local z = pondZ + math.sin(angle) * rz
		local color, _ = grassLook(rng, 0.12)
		local w = rng:NextNumber(3.4, 5.2)
		local h = rng:NextNumber(1.1, 1.7)
		addBlock(
			folder,
			"WaterfallPondBank",
			Vector3.new(w, h, w * rng:NextNumber(0.7, 1.0)),
			CFrame.new(x, 0.55 + h * 0.5, z) * CFrame.Angles(0, -angle + math.pi * 0.5, 0),
			color,
			Enum.Material.Grass,
			true,
			true,
			false,
			"MountainGrass",
			{ Surface = true, Grass = true, SlopeDeg = 24, VerticalRun = h }
		)
		if index % 2 == 0 then
			local stoneColor = ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)]
			addBlock(
				folder,
				"WaterfallPondRimStone",
				Vector3.new(rng:NextNumber(1.6, 2.5), rng:NextNumber(0.9, 1.5), rng:NextNumber(1.6, 2.4)),
				CFrame.new(x - math.cos(angle) * 0.5, 1.0, z - math.sin(angle) * 0.5) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
				vary(stoneColor, rng, 0.04),
				Enum.Material.Slate,
				true,
				true,
				false,
				"MountainChunk",
				{ Surface = true, Grass = false, SlopeDeg = 35, VerticalRun = 1.5 }
			)
		end
	end

	-- Flat stepping stones across the pond (slightly above the water).
	for _, offset in { { -2.8, -1.8 }, { -1.2, 0.2 }, { 0.5, 1.4 }, { 2.2, 0.3 }, { 3.8, -1.1 } } do
		local stoneColor = ARCH_STONE:Lerp(ROCK_TAN, rng:NextNumber(0.1, 0.35))
		addBlock(
			folder,
			"WaterfallSteppingStone",
			Vector3.new(rng:NextNumber(1.5, 2.0), 0.24, rng:NextNumber(1.3, 1.8)),
			CFrame.new(pondX + offset[1], 1.72, pondZ + offset[2]) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
			vary(stoneColor, rng, 0.04),
			Enum.Material.Slate,
			true,
			true,
			false,
			"MountainTrail"
		)
	end

	-- Short, low footbridge over the pond outlet stream to the east.
	local bridgeStartX = -119.8
	local bridgeEndX = -109.4
	local bridgeZ = pondZ
	local bridgeY = 1.62
	local length = bridgeEndX - bridgeStartX
	for step = 0, 2 do
		local t = (step + 0.5) / 3
		addBlock(
			folder,
			"WaterfallFootbridgeDeck",
			Vector3.new(length / 3 + 0.25, 0.42, 4.0),
			CFrame.new(bridgeStartX + length * t, bridgeY - 0.21, bridgeZ),
			BRIDGE_WOOD:Lerp(BRIDGE_WOOD_DARK, if step % 2 == 0 then 0.05 else 0.22),
			Enum.Material.WoodPlanks,
			true,
			true,
			false,
			"MountainTrail"
		)
	end
	for _, side in { -1, 1 } do
		addBlock(
			folder,
			"WaterfallFootbridgeRail",
			Vector3.new(length + 0.4, 0.2, 0.2),
			CFrame.new((bridgeStartX + bridgeEndX) * 0.5, bridgeY + 0.72, bridgeZ + side * 1.78),
			BRIDGE_WOOD_DARK,
			Enum.Material.Wood,
			true,
			true,
			false,
			"MountainBridgeDetail"
		)
		for _, px in { bridgeStartX + 0.45, bridgeEndX - 0.45 } do
			addBlock(
				folder,
				"WaterfallFootbridgePost",
				Vector3.new(0.36, 1.55, 0.36),
				CFrame.new(px, bridgeY + 0.72, bridgeZ + side * 1.78),
				BRIDGE_WOOD_DARK,
				Enum.Material.Wood,
				true,
				true,
				false,
				"MountainBridgeDetail"
			)
		end
	end
	-- Little outlet stream slabs running low in a shallow grass-lined channel.
	for step = 0, 3 do
		local sx = -124.6 + step * 3.1
		local sz = pondZ + math.sin(step * 1.4) * 0.45
		local streamY = 1.12 - step * 0.07
		waterBlock(
			"WaterfallOutletStream",
			Vector3.new(3.35, 0.16, 2.4),
			CFrame.new(sx, streamY, sz),
			0.4,
			WATER_COLOR:Lerp(WATER_GLOW, 0.2)
		)
		for _, side in { -1, 1 } do
			local color, _ = grassLook(rng, 0.12)
			addBlock(
				folder,
				"WaterfallOutletGrassBank",
				Vector3.new(3.5, 1.15, 2.0),
				CFrame.new(sx, 0.38, sz + side * 2.15),
				color,
				Enum.Material.Grass,
				true,
				true,
				false,
				"MountainGrass",
				{ Surface = true, Grass = true, SlopeDeg = 24, VerticalRun = 1.15 }
			)
		end
	end
	-- Stone footbridge abutments tucked into both banks.
	for _, endX in { bridgeStartX + 0.85, bridgeEndX - 0.85 } do
		local stoneColor = ARCH_STONE:Lerp(ROCK_TAN, rng:NextNumber(0.1, 0.3))
		addBlock(
			folder,
			"WaterfallFootbridgeAbutment",
			Vector3.new(2.1, 1.7, 4.6),
			CFrame.new(endX, bridgeY - 0.95, bridgeZ),
			vary(stoneColor, rng, 0.04),
			Enum.Material.Slate,
			true,
			true,
			false,
			"MountainSupport"
		)
	end
	buildScreeField(folder, -146, 116, rng, 4)
end

-- Connectivity / validation ----------------------------------------------------
local function checkConnectivity(specs: { TrailSpec }): (boolean, { string })
	local adjacency: { [string]: { string } } = {}
	local function edge(a: string, b: string)
		adjacency[a] = adjacency[a] or {}
		adjacency[b] = adjacency[b] or {}
		table.insert(adjacency[a], b)
		table.insert(adjacency[b], a)
	end
	for _, spec in specs do
		edge(spec.From, spec.To)
	end
	local visited: { [string]: boolean } = {}
	local queue = { "trailhead" }
	visited["trailhead"] = true
	local head = 1
	while head <= #queue do
		local node = queue[head]
		head += 1
		for _, neighbor in (adjacency[node] or ({} :: { string })) do
			if not visited[neighbor] then
				visited[neighbor] = true
				table.insert(queue, neighbor)
			end
		end
	end
	local required = {
		"gatewaySummit",
		"waterfallSummit",
		"saltpineSummit",
		"mistSummit",
		"saddleSummit",
		"quartzShelf",
	}
	local missing: { string } = {}
	for _, name in (required :: { string }) do
		if not visited[name] then
			table.insert(missing, name)
			warn(`[SaltpineCove][Exploration] mountain connectivity: {name} is not connected to the trailhead`)
		end
	end
	return #missing == 0, missing
end

local function validateMountain(specs: { TrailSpec }): (number, number, number)
	local steepViolations = 0
	local wallViolations = 0
	local worstWall = 0
	for _, record in terrainRecords do
		if record.SlopeDeg > MAX_FACE_ANGLE and not record.Accent then
			steepViolations += 1
			warn(
				`[SaltpineCove][Exploration] mountain validation: {record.Name} face is {math.floor(record.SlopeDeg)}° (limit {MAX_FACE_ANGLE}°)`
			)
		end
		if record.VerticalRun > worstWall then
			worstWall = record.VerticalRun
		end
		if record.VerticalRun > MAX_WALL_RUN then
			wallViolations += 1
			warn(
				`[SaltpineCove][Exploration] mountain validation: {record.Name} continuous face run {math.floor(record.VerticalRun)} studs (limit {MAX_WALL_RUN})`
			)
		end
	end
	-- Trail-side drops >12 studs without a barrier.
	local dropViolations = 0
	for _, spec in specs do
		if spec.Kind ~= "bridge" then
			local dense = denseRoutes[spec.Name]
			if dense then
				local off = spec.Width * 0.5 + 2.0
				for index = 1, #dense, 2 do
					local p = dense[index]
					local prv = dense[math.max(1, index - 1)]
					local nxt = dense[math.min(#dense, index + 1)]
					local dirX, dirZ = horizontalDir(prv.X, prv.Z, nxt.X, nxt.Z)
					local rightX = -dirZ
					local rightZ = dirX
					for sideIndex, side in { -1, 1 } do
						local sx = p.X + rightX * side * off
						local sz = p.Z + rightZ * side * off
						local drop = (p.Y - 0.4) - mountainGroundAt(sx, sz)
						if drop > MAX_TRAIL_DROP then
							local key = spec.Name .. ":" .. tostring(sideIndex) .. ":" .. tostring(index)
							if trailDropRail[key] then
								trailDropRail[key] = true
							else
								dropViolations += 1
								warn(
									`[SaltpineCove][Exploration] mountain validation: {spec.Name} trail drop {math.floor(drop)} studs beside segment {index}`
								)
							end
						end
					end
				end
			end
		end
	end
	-- Bridge span check.
	local longestBridge = 0
	for _, span in bridgeSpans do
		if span > longestBridge then
			longestBridge = span
		end
		if span > MAX_BRIDGE_SPAN then
			warn(
				`[SaltpineCove][Exploration] mountain validation: bridge span {math.floor(span)} studs exceeds {MAX_BRIDGE_SPAN}`
			)
		end
	end
	local totalArea = grassArea + rockArea
	local coverage = if totalArea > 0 then grassArea / totalArea * 100 else 0
	if coverage < 60 then
		warn(
			`[SaltpineCove][Exploration] mountain validation: grass coverage {math.floor(coverage)}% is below 60%`
		)
	end
	if steepViolations == 0 and wallViolations == 0 and dropViolations == 0 then
		print(
			`[SaltpineCove][Exploration] mountain validation OK: grass {math.floor(coverage)}%, steepest non-accent slope {math.floor(nonAccentSteepest)}°, longest vertical run {math.floor(worstWall)} studs`
		)
	end
	return coverage, nonAccentSteepest, longestBridge
end

-- Main entry -----------------------------------------------------------------
function MountainBuilder.build(parent: Folder)
	trailSegments = {}
	denseRoutes = {}
	partCount = 0
	trailBlockCount = 0
	terrainRecords = {}
	grassArea = 0
	rockArea = 0
	nonAccentSteepest = 0
	bridgeSpans = {}
	trailDropRail = {}

	local gateway = PEAK_BY_NAME["Foothills Gateway"]
	local waterfall = PEAK_BY_NAME["Waterfall Shelf"]
	local saltpine = PEAK_BY_NAME["Saltpine Summit"]
	local mist = PEAK_BY_NAME["Mist Ridge"]
	local saddle = PEAK_BY_NAME["Saddle Knoll"]
	local quartz = PEAK_BY_NAME["Quartz Spire"]

	-- Spiral ascent/descent routes (all lifted a hair above overlapping shoulders).
	local gatewaySpiral = spiralRoute(gateway, math.rad(355), 1.0, 0.0, 0.955, 30, true)
	local gatewayDescent = reversed(spiralRoute(gateway, math.rad(110), -0.85, 0.0, 0.955, 30, true))
	local waterfallSpiral = spiralRoute(waterfall, math.rad(-50), 0.60, 0.0, 0.955, 36, true)
	local waterfallDescent = reversed(spiralRoute(waterfall, math.rad(150), -0.85, 0.0, 0.955, 32, true))
	local saltpineSpiral = spiralRoute(saltpine, math.rad(85), 0.75, 0.0, 0.955, 44, true)
	local saltpineDescent = reversed(spiralRoute(saltpine, math.rad(295), 0.85, 0.0, 0.955, 44, true))
	local mistSpiral = spiralRoute(mist, math.rad(10), 1.15, 0.0, 0.955, 38, true)
	local saddleSpiral = spiralRoute(saddle, math.rad(100), 0.90, 0.0, 0.955, 32, true)
	local quartzSpiral = spiralRoute(quartz, math.rad(140), -1.15, 0.0, 0.955, 40, true)

	local gatewayBase = gatewaySpiral[1]
	local waterfallBaseWest = waterfallSpiral[1]
	local waterfallBaseSouth = baseFoot(waterfall, 150)
	local saltpineBase = saltpineSpiral[1]
	local saltpineBaseSW = saltpineDescent[#saltpineDescent]
	local mistBase = mistSpiral[1]
	local saddleBase = saddleSpiral[1]
	local quartzBase = quartzSpiral[1]
	local quartzApproach = baseFoot(saddle, 250, 1.035)

	-- Perimeter ridge arcs around Mist and Saddle, kept low and grassy.
	local mistArc = baseArc(mist, 15, 250, 5, 1.035)
	local saddleArc = baseArc(saddle, 105, 250, 5, 1.035)

	-- Valley meadow connector from Saltpine's SW foot toward Quartz base.
	local loopEnd = saltpineBaseSW
	local function valleyPoint(f: number): TrailPoint
		local x = loopEnd.X + (quartzBase.X - loopEnd.X) * f
		local z = loopEnd.Z + (quartzBase.Z - loopEnd.Z) * f
		return tp(x, z, math.max(mountainGroundAt(x, z), 0) + 0.4)
	end
	local loopValley = {
		valleyPoint(0),
		valleyPoint(0.25),
		valleyPoint(0.5),
		valleyPoint(0.75),
		quartzBase,
	}

	local specs: { TrailSpec } = {
		{
			Name = "Approach",
			Kind = "trail",
			Width = 6.4,
			From = "trailhead",
			To = "gatewayBase",
			Raw = { tp(-69.5, 20, 0.4), tp(-78, 20.2, 0.4), tp(-88, 20.6, 0.4), gatewayBase },
			LampFractions = { { Fraction = 0.5, Side = 1 } },
			CairnFractions = { 0.72 },
		},
		{
			Name = "GatewaySpiral",
			Kind = "trail",
			Width = 6.4,
			From = "gatewayBase",
			To = "gatewaySummit",
			Raw = gatewaySpiral,
			LandingFractions = { 0.02, 0.36, 0.68, 0.98 },
			BenchFractions = { 0.36 },
			LampFractions = { { Fraction = 0.55, Side = -1 } },
			CairnFractions = { 0.2, 0.85 },
		},
		{
			Name = "GatewayArch",
			Kind = "ridge",
			Width = 6.8,
			From = "gatewaySummit",
			To = "waterfallBaseWest",
			Raw = {
				table.unpack(gatewayDescent),
				midpointRoute(gatewayDescent[#gatewayDescent], waterfallBaseWest),
				waterfallBaseWest,
			} :: { TrailPoint },
		},
		{
			Name = "WaterfallSpiral",
			Kind = "trail",
			Width = 6.4,
			From = "waterfallBaseWest",
			To = "waterfallSummit",
			Raw = waterfallSpiral,
			LandingFractions = { 0.02, 0.48, 0.96 },
			BenchFractions = { 0.48 },
			LampFractions = { { Fraction = 0.25, Side = 1 }, { Fraction = 0.72, Side = -1 } },
			CairnFractions = { 0.16, 0.84 },
		},
		{
			Name = "WaterfallDescent",
			Kind = "trail",
			Width = 6.4,
			From = "waterfallSummit",
			To = "waterfallBaseSouth",
			Raw = {
				table.unpack(waterfallDescent),
				waterfallBaseSouth,
			} :: { TrailPoint },
			LandingFractions = { 0.35, 0.85 },
			LampFractions = { { Fraction = 0.6, Side = 1 } },
			CairnFractions = { 0.52 },
		},
		{
			Name = "WaterfallBridge",
			Kind = "bridge",
			Width = 8.0,
			From = "waterfallBaseSouth",
			To = "saltpineBase",
			Raw = {
				waterfallBaseSouth,
				midpointRoute(waterfallBaseSouth, saltpineBase),
				saltpineBase,
			},
		},
		{
			Name = "SaltpineSpiral",
			Kind = "trail",
			Width = 6.4,
			From = "saltpineBase",
			To = "saltpineSummit",
			Raw = saltpineSpiral,
			LandingFractions = { 0.02, 0.24, 0.48, 0.72, 0.96 },
			BenchFractions = { 0.24, 0.72 },
			LampFractions = {
				{ Fraction = 0.12, Side = 1 },
				{ Fraction = 0.38, Side = -1 },
				{ Fraction = 0.62, Side = 1 },
				{ Fraction = 0.86, Side = -1 },
			},
			CairnFractions = { 0.18, 0.5, 0.84 },
		},
		{
			Name = "SaltpineMistRidge",
			Kind = "ridge",
			Width = 6.8,
			From = "saltpineBase",
			To = "mistBase",
			Raw = {
				saltpineBase,
				midpointRoute(saltpineBase, mistBase),
				mistBase,
			},
			CairnFractions = { 0.4 },
		},
		{
			Name = "MistSpiral",
			Kind = "trail",
			Width = 6.4,
			From = "mistBase",
			To = "mistSummit",
			Raw = mistSpiral,
			LandingFractions = { 0.02, 0.45, 0.96 },
			BenchFractions = { 0.45 },
			LampFractions = { { Fraction = 0.32, Side = 1 }, { Fraction = 0.78, Side = -1 } },
			CairnFractions = { 0.2, 0.82 },
		},
		{
			Name = "MistSaddleRidge",
			Kind = "ridge",
			Width = 6.8,
			From = "mistBase",
			To = "saddleBase",
			Raw = {
				mistBase,
				table.unpack(mistArc),
				saddleBase,
			} :: { TrailPoint },
			LampFractions = { { Fraction = 0.3, Side = -1 }, { Fraction = 0.78, Side = 1 } },
			CairnFractions = { 0.22, 0.68 },
		},
		{
			Name = "SaddleSpiral",
			Kind = "trail",
			Width = 6.4,
			From = "saddleBase",
			To = "saddleSummit",
			Raw = saddleSpiral,
			LandingFractions = { 0.02, 0.5, 0.96 },
			BenchFractions = { 0.5 },
			LampFractions = { { Fraction = 0.38, Side = 1 } },
			CairnFractions = { 0.25, 0.8 },
		},
		{
			Name = "SaddleQuartzRidge",
			Kind = "ridge",
			Width = 6.8,
			From = "saddleBase",
			To = "quartzApproach",
			Raw = {
				saddleBase,
				table.unpack(saddleArc),
			} :: { TrailPoint },
			LampFractions = { { Fraction = 0.55, Side = -1 } },
			CairnFractions = { 0.5 },
		},
		{
			Name = "SaddleQuartzBridge",
			Kind = "bridge",
			Width = 8.0,
			From = "quartzApproach",
			To = "quartzBase",
			Raw = {
				quartzApproach,
				midpointRoute(quartzApproach, quartzBase),
				quartzBase,
			},
		},
		{
			Name = "QuartzSpiral",
			Kind = "trail",
			Width = 6.4,
			From = "quartzBase",
			To = "quartzShelf",
			Raw = quartzSpiral,
			LandingFractions = { 0.02, 0.5, 0.96 },
			BenchFractions = { 0.5 },
			LampFractions = { { Fraction = 0.32, Side = 1 }, { Fraction = 0.78, Side = -1 } },
			CairnFractions = { 0.2, 0.84 },
		},
		{
			Name = "SaltpineSaddleLoop",
			Kind = "trail",
			Width = 6.4,
			From = "saltpineSummit",
			To = "quartzBase",
			Raw = {
				table.unpack(saltpineDescent),
				table.unpack(loopValley),
			} :: { TrailPoint },
			LandingFractions = { 0.35, 0.7 },
			BenchFractions = { 0.45 },
			LampFractions = { { Fraction = 0.3, Side = 1 }, { Fraction = 0.72, Side = -1 } },
			CairnFractions = { 0.16, 0.62, 0.9 },
		},
	}

	for _, spec in specs do
		registerMountainTrail(spec)
	end

	-- Accessible forage spots (same mountain_1..mountain_8 ordering/ids).
	local function sampleRoute(name: string, fraction: number): Vector3
		local dense = denseRoutes[name]
		if not dense or #dense == 0 then
			return Vector3.new(gateway.X, 4, gateway.Z)
		end
		local idx = math.clamp(math.round(fraction * (#dense - 1)) + 1, 1, #dense)
		local p = dense[idx]
		return Vector3.new(p.X, p.Y, p.Z)
	end
	local forageSpots: { Vector3 } = {
		sampleRoute("Approach", 0.72),
		sampleRoute("GatewaySpiral", 0.48),
		sampleRoute("GatewayArch", 0.55),
		sampleRoute("WaterfallSpiral", 0.34),
		sampleRoute("SaltpineSpiral", 0.30),
		sampleRoute("SaltpineSpiral", 0.74),
		sampleRoute("MistSaddleRidge", 0.44),
		Vector3.new(quartz.X + 1.5, BASE_Y + quartz.BodyHeight + 0.25, quartz.Z + 2.5),
	}
	local lampSpots: { Vector3 } = {
		sampleRoute("Approach", 0.5),
		sampleRoute("GatewaySpiral", 0.55),
		sampleRoute("WaterfallSpiral", 0.25),
		sampleRoute("SaltpineSpiral", 0.38),
		sampleRoute("SaltpineSpiral", 0.86),
		sampleRoute("MistSpiral", 0.32),
		sampleRoute("MistSaddleRidge", 0.3),
		sampleRoute("SaddleSpiral", 0.38),
		sampleRoute("SaltpineSaddleLoop", 0.3),
		sampleRoute("QuartzSpiral", 0.78),
	}

	-- Waterfall cascade / pond first so its footprint is reserved on the east
	-- shoulder before generic peaks and meadow hills are placed.
	buildWaterfallFeature(parent)

	-- Peaks and their soft terraced terrain (all trail corridors registered first).
	local peaksFolder = Instance.new("Folder")
	peaksFolder.Name = "Peaks"
	peaksFolder.Parent = parent
	local seedOffset = 0
	for _, peak in PEAKS do
		seedOffset += 17
		buildPeak(peaksFolder, peak, seedOffset)
	end

	-- Gentle meadow hills/saddles linking the peaks as one landmass.
	local meadowFolder = Instance.new("Folder")
	meadowFolder.Name = "Meadows"
	meadowFolder.Parent = parent
	local meadowRng = Random.new(MOUNTAIN_SEED + 313)
	buildMeadowSaddle(meadowFolder, -118, 96, 22, 12, 5, meadowRng)
	buildMeadowSaddle(meadowFolder, -242, 138, 16, 12, 4, meadowRng)
	buildMeadowSaddle(meadowFolder, -256, 110, 15, 8, 3, meadowRng)
	buildMeadowSaddle(meadowFolder, -230, -26, 26, 14, 5, meadowRng)
	buildMeadowSaddle(meadowFolder, -292, -58, 24, 14, 5, meadowRng)
	buildMeadowSaddle(meadowFolder, -424, 30, 7, 22, 4, meadowRng)
	buildMeadowSaddle(meadowFolder, -398, 128, 8, 14, 3, meadowRng)
	buildMeadowSaddle(meadowFolder, -186, 164, 26, 12, 4, meadowRng)
	buildMeadowSaddle(meadowFolder, -320, 62, 18, 10, 4, meadowRng)
	buildMeadowSaddle(meadowFolder, -344, -40, 12, 8, 3, meadowRng)

	-- Trails, short bridges, landings, lamps, and small warm cairns/benches.
	local trailsFolder = Instance.new("Folder")
	trailsFolder.Name = "Trails"
	trailsFolder.Parent = parent
	local trailRng = Random.new(MOUNTAIN_SEED + 5001)
	for _, spec in specs do
		buildTrailVisuals(trailsFolder, spec, denseRoutes[spec.Name], trailRng)
	end

	local dressingFolder = Instance.new("Folder")
	dressingFolder.Name = "Dressing"
	dressingFolder.Parent = parent
	local dressingRng = Random.new(MOUNTAIN_SEED + 7003)
	buildTrailSign(dressingFolder, -72.4, 14.6, "MOUNTAIN TRAIL", 165)
	buildTrailLampSpots(dressingFolder, specs, dressingRng)
	buildDressing(dressingFolder, dressingRng, forageSpots)

	local connected = checkConnectivity(specs)
	local coverage, steepest, longestBridge = validateMountain(specs)

	print(
		`[SaltpineCove][Exploration] mountain softened: {#PEAKS} peaks, {partCount} parts, grass coverage {math.floor(coverage)}%, steepest slope {math.floor(steepest)}°, longest bridge {math.floor(longestBridge)} studs, connectivity {if connected then "OK" else "FAILED"}`
	)
	local grassPercent = string.format("%.1f", grassArea / math.max(1, grassArea + rockArea) * 100)
	print(
		`[SaltpineCove][Exploration] mountain trails: {trailBlockCount} dense trail links, {#terrainRecords} terrain chunks, {grassPercent}% grass surface area`
	)
	return {
		Peaks = PEAKS,
		ForageSpots = forageSpots,
		LampSpots = lampSpots,
		Connected = connected,
	}
end

return MountainBuilder
