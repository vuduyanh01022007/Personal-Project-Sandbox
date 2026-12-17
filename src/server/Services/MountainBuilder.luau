--!strict
-- Blocky interconnected Saltpine mountain range.
-- Everything here is deterministic (fixed seeds), cosmetic, server-built once,
-- and uses only Block / WedgePart / CornerWedgePart geometry (no spheres or
-- cylinders). Trails are generated as horizontal step blocks with supports so
-- they are walkable without AutoJump.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TreeModels = require(Shared:WaitForChild("Models"):WaitForChild("TreeModels"))
local EnvironmentService = require(script.Parent.EnvironmentService)

local BASE_Y = 0
local MOUNTAIN_SEED = 20261217
local STEP_SPACING = 2.8

local MOUNTAIN_PATH = Color3.fromRGB(183, 157, 117)
local MOUNTAIN_PATH_LIGHT = Color3.fromRGB(202, 181, 143)
local MOUNTAIN_PATH_DARK = Color3.fromRGB(158, 134, 99)
local MOUNTAIN_CURB = Color3.fromRGB(116, 108, 96)
local ARCH_STONE = Color3.fromRGB(176, 168, 150)
local ARCH_STONE_LIGHT = Color3.fromRGB(198, 190, 172)
local BRIDGE_WOOD = Color3.fromRGB(142, 104, 68)
local BRIDGE_WOOD_DARK = Color3.fromRGB(102, 74, 48)
local ROPE_COLOR = Color3.fromRGB(188, 168, 126)
local WATER_COLOR = Color3.fromRGB(132, 196, 214)
local WATER_GLOW = Color3.fromRGB(216, 242, 248)
local FOAM_COLOR = Color3.fromRGB(236, 244, 240)
local WET_ROCK = Color3.fromRGB(78, 90, 96)
local QUARTZ_LIGHT = Color3.fromRGB(206, 198, 232)
local QUARTZ_PALE = Color3.fromRGB(224, 218, 244)
local LAMP_WOOD = Color3.fromRGB(122, 91, 62)
local LAMP_METAL = Color3.fromRGB(72, 68, 60)
local LAMP_STONE = Color3.fromRGB(136, 133, 122)

local GRASS_COLORS = {
	Color3.fromRGB(92, 126, 74),
	Color3.fromRGB(84, 116, 68),
	Color3.fromRGB(108, 140, 86),
	Color3.fromRGB(74, 112, 64),
}
local MOSS_COLORS = {
	Color3.fromRGB(64, 98, 52),
	Color3.fromRGB(78, 112, 60),
	Color3.fromRGB(54, 86, 46),
}
local STONE_COLORS = {
	Color3.fromRGB(136, 134, 126),
	Color3.fromRGB(120, 118, 112),
	Color3.fromRGB(104, 102, 96),
	Color3.fromRGB(152, 148, 138),
	Color3.fromRGB(88, 87, 82),
	Color3.fromRGB(168, 164, 152),
}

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

local trailSegments: { TrailSegment } = {}
local denseRoutes: { [string]: { TrailPoint } } = {}
local partCount = 0
local trailBlockCount = 0

local MountainBuilder = {}

local PEAKS: { PeakSpec } = {
	{
		Name = "Foothills Gateway",
		X = -128,
		Z = 38,
		Rx = 34,
		Rz = 28,
		BodyHeight = 24,
		Height = 27,
		Yaw = math.rad(-15),
		Seed = 11,
		ChimneyCount = 0,
		QuartzSpires = false,
		MarkerColor = Color3.fromRGB(132, 158, 104),
	},
	{
		Name = "Waterfall Shelf",
		X = -188,
		Z = 120,
		Rx = 42,
		Rz = 38,
		BodyHeight = 60,
		Height = 65,
		Yaw = math.rad(10),
		Seed = 23,
		ChimneyCount = 1,
		QuartzSpires = false,
		MarkerColor = Color3.fromRGB(126, 178, 196),
	},
	{
		Name = "Saltpine Summit",
		X = -250,
		Z = 30,
		Rx = 68,
		Rz = 60,
		BodyHeight = 120,
		Height = 130,
		Yaw = math.rad(12),
		Seed = 37,
		ChimneyCount = 2,
		QuartzSpires = false,
		MarkerColor = Color3.fromRGB(206, 166, 82),
	},
	{
		Name = "Mist Ridge",
		X = -345,
		Z = 140,
		Rx = 54,
		Rz = 24,
		BodyHeight = 88,
		Height = 95,
		Yaw = math.rad(-78),
		Seed = 41,
		ChimneyCount = 1,
		QuartzSpires = false,
		MarkerColor = Color3.fromRGB(160, 178, 190),
	},
	{
		Name = "Saddle Knoll",
		X = -366,
		Z = 14,
		Rx = 32,
		Rz = 26,
		BodyHeight = 70,
		Height = 75,
		Yaw = math.rad(5),
		Seed = 53,
		ChimneyCount = 1,
		QuartzSpires = false,
		MarkerColor = Color3.fromRGB(172, 139, 102),
	},
	{
		Name = "Quartz Spire",
		X = -330,
		Z = -106,
		Rx = 34,
		Rz = 32,
		BodyHeight = 82,
		Height = 104,
		Yaw = math.rad(-8),
		Seed = 67,
		ChimneyCount = 0,
		QuartzSpires = true,
		MarkerColor = Color3.fromRGB(196, 184, 226),
	},
}

local PEAK_BY_NAME: { [string]: PeakSpec } = {}
for _, peak in PEAKS do
	PEAK_BY_NAME[peak.Name] = peak
end

local function peakScale(t: number): number
	return math.max(0.15, (1 - 0.80 * t) ^ 0.82)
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

local function tp(x: number, z: number, y: number): TrailPoint
	return { X = x, Y = y, Z = z }
end

local function registerBlock(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	canQuery: boolean,
	castShadow: boolean,
	tag: string?
): Part
	local part = Instance.new("Part")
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
	return part
end

local function registerWedge(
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
	tag: string?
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
	return part
end

local function segmentBlocked(x: number, z: number, halfSpan: number, maxTopY: number): boolean
	for _, seg in trailSegments do
		local dx = seg.Bx - seg.Ax
		local dz = seg.Bz - seg.Az
		local len2 = dx * dx + dz * dz
		if len2 > 0.0001 then
			local t = math.clamp(((x - seg.Ax) * dx + (z - seg.Az) * dz) / len2, 0, 1)
			local px = seg.Ax + dx * t
			local pz = seg.Az + dz * t
			local reach = seg.Half + halfSpan + 0.65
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

local function rockLook(rng: Random, heightFraction: number): (Color3, Enum.Material)
	local color = STONE_COLORS[rng:NextInteger(1, #STONE_COLORS)]
	color = color:Lerp(STONE_COLORS[rng:NextInteger(1, #STONE_COLORS)], rng:NextNumber(0, 0.28))
	if heightFraction < 0.35 and rng:NextNumber() < 0.22 then
		color = color:Lerp(MOSS_COLORS[rng:NextInteger(1, #MOSS_COLORS)], rng:NextNumber(0.16, 0.4))
	end
	local roll = rng:NextNumber()
	if heightFraction > 0.52 then
		if roll < 0.42 then
			return color, Enum.Material.Slate
		elseif roll < 0.68 then
			return color, Enum.Material.Rock
		elseif roll < 0.85 then
			return color, Enum.Material.Concrete
		end
		return color, Enum.Material.Granite
	end
	if roll < 0.32 then
		return color, Enum.Material.Cobblestone
	elseif roll < 0.58 then
		return color, Enum.Material.Rock
	elseif roll < 0.8 then
		return color, Enum.Material.Slate
	end
	return color, Enum.Material.Concrete
end

local function addMountainChunk(
	parent: Instance,
	name: string,
	x: number,
	z: number,
	desiredTop: number,
	sx: number,
	sy: number,
	sz: number,
	tiltDeg: number,
	color: Color3,
	material: Enum.Material,
	rng: Random,
	ignoreTrail: boolean?,
	yawOverride: number?,
	shadow: boolean?,
	tag: string?
): Part?
	local tiltRad = math.rad(tiltDeg)
	local c = math.cos(tiltRad)
	local s = math.sin(tiltRad)
	local maxH = math.max(sx, sz)
	local topHalf = 0.5 * (sy * c + maxH * s)
	local horiz = 0.5 * (math.sqrt(sx * sx + sz * sz) * c + sy * s)
	local centerY = desiredTop - sy * 0.5
	local maxTop = centerY + topHalf
	if not ignoreTrail and segmentBlocked(x, z, horiz, maxTop) then
		return nil
	end
	local yaw = if yawOverride then yawOverride else rng:NextNumber(0, math.pi * 2)
	local pitch = math.rad(rng:NextNumber(-tiltDeg, tiltDeg))
	local roll = math.rad(rng:NextNumber(-tiltDeg, tiltDeg))
	local cf = CFrame.new(x, centerY, z) * CFrame.Angles(pitch, yaw, roll)
	return registerBlock(
		parent,
		name,
		Vector3.new(sx, sy, sz),
		cf,
		color,
		material,
		true,
		true,
		shadow ~= false,
		tag or "MountainChunk"
	)
end

local function addMountainWedge(
	parent: Instance,
	name: string,
	x: number,
	z: number,
	desiredTop: number,
	sx: number,
	sy: number,
	sz: number,
	tiltDeg: number,
	yaw: number,
	color: Color3,
	material: Enum.Material,
	rng: Random,
	ignoreTrail: boolean?,
	shadow: boolean?,
	corner: boolean?
): BasePart?
	local tiltRad = math.rad(tiltDeg)
	local c = math.cos(tiltRad)
	local s = math.sin(tiltRad)
	local topHalf = 0.5 * (sy * c + math.max(sx, sz) * s)
	local horiz = 0.5 * (math.sqrt(sx * sx + sz * sz) * c + sy * s)
	local centerY = desiredTop - sy * 0.5
	local maxTop = centerY + topHalf
	if not ignoreTrail and segmentBlocked(x, z, horiz, maxTop) then
		return nil
	end
	local pitch = math.rad(rng:NextNumber(-tiltDeg, tiltDeg))
	local roll = math.rad(rng:NextNumber(-tiltDeg, tiltDeg))
	local cf = CFrame.new(x, centerY, z) * CFrame.Angles(pitch, yaw, roll)
	return registerWedge(
		parent,
		name,
		Vector3.new(sx, sy, sz),
		cf,
		color,
		material,
		true,
		true,
		shadow ~= false,
		corner,
		"MountainChunk"
	)
end

-- Peaks ----------------------------------------------------------------------

local function buildChimneys(parent: Instance, peak: PeakSpec, rng: Random)
	for index = 1, peak.ChimneyCount do
		local angle = rng:NextNumber(0, math.pi * 2)
		local baseT = 0.2 + index * 0.07
		local scale = peakScale(baseT)
		local x, z = localToWorld(
			peak,
			math.cos(angle) * peak.Rx * scale * rng:NextNumber(0.68, 0.86),
			math.sin(angle) * peak.Rz * scale * rng:NextNumber(0.68, 0.86)
		)
		local startTop = BASE_Y + peak.BodyHeight * baseT
		local total = peak.BodyHeight * rng:NextNumber(0.24, 0.34)
		local stack = 3
		local widthBase = rng:NextNumber(7.5, 11.5)
		for layer = 1, stack do
			local targetTop = startTop + total * (layer / stack)
			local partH = total / stack * 1.45
			local width = widthBase * (1 - (layer - 1) * 0.16)
			local color, material = rockLook(rng, baseT + 0.1)
			addMountainChunk(
				parent,
				"MountainChimney",
				x + rng:NextNumber(-1.1, 1.1),
				z + rng:NextNumber(-1.1, 1.1),
				targetTop,
				width * rng:NextNumber(0.86, 1.14),
				partH,
				width * rng:NextNumber(0.86, 1.14),
				rng:NextNumber(4, 9),
				color,
				material,
				rng
			)
		end
	end
end

local function buildQuartzSpires(parent: Instance, peak: PeakSpec, rng: Random)
	local baseT = 0.78
	local baseScale = peakScale(baseT)
	local baseTop = BASE_Y + peak.BodyHeight * baseT - 4
	local angles = { 150, 196, 240, 284, 328 }
	for index, degrees in angles do
		local angle = math.rad(degrees)
		local x, z = localToWorld(
			peak,
			math.cos(angle) * peak.Rx * baseScale * rng:NextNumber(0.68, 0.9),
			math.sin(angle) * peak.Rz * baseScale * rng:NextNumber(0.68, 0.9)
		)
		local targetTop = BASE_Y + peak.BodyHeight + 2 + rng:NextNumber(0, 14)
		local lowerTop = baseTop + (targetTop - baseTop) * 0.52
		local width = rng:NextNumber(6.6, 9.8)
		local stoneColor = STONE_COLORS[rng:NextInteger(1, #STONE_COLORS)]:Lerp(QUARTZ_LIGHT, rng:NextNumber(0.28, 0.6))
		local lowerH = lowerTop - (baseTop - 2)
		local lower = addMountainChunk(
			parent,
			"MountainQuartzSpire",
			x,
			z,
			lowerTop,
			width * rng:NextNumber(0.9, 1.15),
			lowerH,
			width * rng:NextNumber(0.9, 1.15),
			rng:NextNumber(3, 7),
			stoneColor,
			if rng:NextNumber() < 0.5 then Enum.Material.Slate else Enum.Material.Granite,
			rng
		)
		if lower then
			local upperTop = targetTop
			local upperH = (upperTop - lowerTop) + 3.2
			local upperColor = stoneColor:Lerp(QUARTZ_PALE, rng:NextNumber(0.25, 0.55))
			local upper = addMountainChunk(
				parent,
				"MountainQuartzSpireTip",
				x + rng:NextNumber(-0.8, 0.8),
				z + rng:NextNumber(-0.8, 0.8),
				upperTop,
				width * rng:NextNumber(0.55, 0.76),
				upperH,
				width * rng:NextNumber(0.55, 0.76),
				rng:NextNumber(4, 9),
				upperColor,
				Enum.Material.Slate,
				rng
			)
			if upper and index % 2 == 1 then
				addMountainChunk(
					parent,
					"MountainQuartzBlade",
					x + rng:NextNumber(-2.5, 2.5),
					z + rng:NextNumber(-2.5, 2.5),
					upperTop + rng:NextNumber(-2, 1.5),
					rng:NextNumber(1.8, 2.8),
					rng:NextNumber(8, 14),
					rng:NextNumber(1.5, 2.2),
					11,
					QUARTZ_PALE,
					Enum.Material.Neon,
					rng
				)
			end
		end
	end
end

local function buildPeak(parent: Instance, peak: PeakSpec, seedOffset: number)
	local folder = Instance.new("Folder")
	folder.Name = `Peak_{string.gsub(peak.Name, " ", "")}`
	folder.Parent = parent
	local rng = Random.new(MOUNTAIN_SEED + peak.Seed * 101 + seedOffset)
	local levels = math.clamp(math.ceil(peak.BodyHeight / 13), 4, 9)
	local segHeight = peak.BodyHeight / levels

	for level = 1, levels do
		local t = level / levels
		local topY = BASE_Y + peak.BodyHeight * t
		local scale = peakScale(t)
		local rx = peak.Rx * scale
		local rz = peak.Rz * scale
		local avg = math.max(5, (rx + rz) * 0.5)
		local coreX = math.min(58, math.max(if level == levels then 18 else 9, 2 * rx * 0.88))
		local coreZ = math.min(58, math.max(if level == levels then 16 else 8, 2 * rz * 0.88))
		local coreY = segHeight * 1.44
		local coreShiftX = math.sin(level * 1.7 + peak.Seed * 0.31) * rx * 0.045
		local coreShiftZ = math.cos(level * 1.3 + peak.Seed * 0.2) * rz * 0.045
		local coreXWorld, coreZWorld = localToWorld(peak, coreShiftX, coreShiftZ)
		if level == levels then
			coreXWorld = peak.X
			coreZWorld = peak.Z
		end
		local coreColor, coreMaterial = rockLook(rng, t)
		if level == 1 then
			coreColor = coreColor:Lerp(MOSS_COLORS[rng:NextInteger(1, #MOSS_COLORS)], 0.25)
		end
		addMountainChunk(
			folder,
			"MountainCore",
			coreXWorld,
			coreZWorld,
			topY,
			coreX,
			coreY,
			coreZ,
			if level == levels then 0 else 0.8,
			coreColor,
			coreMaterial,
			rng,
			false,
			peak.Yaw,
			true,
			"MountainCore"
		)

		-- Overlapping perimeter chunks make the silhouette rough and blocky.
		local perimeterCount = math.clamp(math.floor((2 * math.pi * avg) / math.max(6.5, avg * 0.42)), 3, 10)
		local baseAngle = level * 1.37 + peak.Seed * 0.17
		for index = 0, perimeterCount - 1 do
			if index > 0 and rng:NextNumber() < 0.12 then
				continue
			end
			local angle = baseAngle + (index / perimeterCount) * math.pi * 2 + rng:NextNumber(-0.34, 0.34)
			local radial = rng:NextNumber(0.72, 1.06)
			local px, pz = localToWorld(
				peak,
				math.cos(angle) * rx * radial + coreShiftX * 0.4,
				math.sin(angle) * rz * radial + coreShiftZ * 0.4
			)
			local baseSize = math.clamp(avg * rng:NextNumber(0.26, 0.46), 4, 23)
			local sx = baseSize * rng:NextNumber(0.8, 1.32)
			local sz = baseSize * rng:NextNumber(0.8, 1.32)
			local sy = math.clamp(segHeight * rng:NextNumber(1.05, 1.72), 4.5, 27)
			local topJitter = rng:NextNumber(-segHeight * 0.22, segHeight * 0.26)
			local desiredTop = if level == levels
				then math.min(topY + topJitter, BASE_Y + peak.BodyHeight - 0.8)
				else topY + topJitter
			local color, material = rockLook(rng, t)
			local tilt = if rng:NextNumber() < 0.72 then rng:NextNumber(3, 10) else rng:NextNumber(0, 3)
			addMountainChunk(
				folder,
				"MountainChunk",
				px,
				pz,
				desiredTop,
				sx,
				sy,
				sz,
				tilt,
				color,
				material,
				rng
			)
		end

		-- Small detail chunks nested onto the face for hand-built layering.
		for _ = 1, 2 do
			local angle = rng:NextNumber(0, math.pi * 2)
			local px, pz = localToWorld(
				peak,
				math.cos(angle) * rx * rng:NextNumber(0.5, 0.98) + coreShiftX * 0.4,
				math.sin(angle) * rz * rng:NextNumber(0.5, 0.98) + coreShiftZ * 0.4
			)
			local dSize = math.clamp(avg * rng:NextNumber(0.12, 0.23), 3, 10)
			local sy = math.clamp(segHeight * rng:NextNumber(0.7, 1.3), 3, 11)
			local color, material = rockLook(rng, t)
			addMountainChunk(
				folder,
				"MountainDetailChunk",
				px,
				pz,
				topY + rng:NextNumber(-segHeight * 0.2, segHeight * 0.22),
				dSize * rng:NextNumber(0.85, 1.25),
				sy,
				dSize * rng:NextNumber(0.85, 1.25),
				rng:NextNumber(3, 10),
				color,
				material,
				rng
			)
		end

		-- Grass caps and moss strips on exposed ledges.
		for grassIndex = 1, if level == levels then 2 else 1 do
			local angle = rng:NextNumber(0, math.pi * 2)
			local gx, gz = localToWorld(
				peak,
				coreShiftX + math.cos(angle) * coreX * 0.31,
				coreShiftZ + math.sin(angle) * coreZ * 0.31
			)
			local gColor = GRASS_COLORS[rng:NextInteger(1, #GRASS_COLORS)]
			addMountainChunk(
				folder,
				"MountainGrassCap",
				gx,
				gz,
				topY + 0.24,
				rng:NextNumber(3.5, 7.5),
				0.55,
				rng:NextNumber(2.6, 5.6),
				0,
				gColor,
				Enum.Material.Grass,
				rng,
				false,
				peak.Yaw + angle + math.pi * 0.5,
				false,
				"MountainGrass"
			)
		end
		local mossAngle = rng:NextNumber(0, math.pi * 2)
		local mx, mz = localToWorld(
			peak,
			coreShiftX + math.cos(mossAngle) * (coreX * 0.5 + 0.08),
			coreShiftZ + math.sin(mossAngle) * (coreZ * 0.5 + 0.08)
		)
		addMountainChunk(
			folder,
			"MountainMossStrip",
			mx,
			mz,
			topY - segHeight * rng:NextNumber(0.03, 0.22),
			rng:NextNumber(3, 6.5),
			segHeight * rng:NextNumber(0.32, 0.58),
			0.42,
			0,
			MOSS_COLORS[rng:NextInteger(1, #MOSS_COLORS)],
			Enum.Material.Grass,
			rng,
			false,
			peak.Yaw + mossAngle + math.pi * 0.5,
			false,
			"MountainMoss"
		)

		-- Cantilevered overhangs on upper shelves.
		if level >= math.max(2, math.floor(levels * 0.5)) and level < levels and rng:NextNumber() < 0.72 then
			local angle = rng:NextNumber(0, math.pi * 2)
			local boundary = (rx * rz) / math.sqrt((rz * math.cos(angle)) ^ 2 + (rx * math.sin(angle)) ^ 2)
			local radialLen = rng:NextNumber(10, 18)
			local dist = math.max(2, boundary - radialLen * 0.24)
			local px = peak.X + math.cos(angle) * dist
			local pz = peak.Z + math.sin(angle) * dist
			local color, material = rockLook(rng, t)
			local part = addMountainChunk(
				folder,
				"MountainOverhang",
				px,
				pz,
				topY + rng:NextNumber(-1.2, 1.2),
				rng:NextNumber(6.5, 12.5),
				rng:NextNumber(3.2, 6.2),
				radialLen,
				rng:NextNumber(3, 8),
				color,
				material,
				rng,
				false,
				math.atan2(math.cos(angle), math.sin(angle))
			)
			if part then
				-- A supporting chunk tucked under the inner half.
				addMountainChunk(
					folder,
					"MountainOverhangSupport",
					peak.X + math.cos(angle) * (dist - radialLen * 0.28),
					peak.Z + math.sin(angle) * (dist - radialLen * 0.28),
					topY - 2.2,
					rng:NextNumber(5, 9),
					rng:NextNumber(6, 11),
					rng:NextNumber(8, 12),
					rng:NextNumber(3, 7),
					color,
					material,
					rng
				)
			end
		end
	end

	-- Wedge buttresses hugging the lower to mid flanks.
	local buttressCount = math.clamp(math.ceil(peak.BodyHeight / 28), 3, 6)
	for index = 1, buttressCount do
		local angle = (index / buttressCount) * math.pi * 2 + peak.Seed * 0.21 + rng:NextNumber(-0.25, 0.25)
		local frac = 0.16 + rng:NextNumber(0, 0.24)
		local topBase = BASE_Y + peak.BodyHeight * frac
		local scale = peakScale(frac)
		local bx, bz = localToWorld(
			peak,
			math.cos(angle) * peak.Rx * scale * 0.92,
			math.sin(angle) * peak.Rz * scale * 0.92
		)
		local h = topBase - (BASE_Y - 2)
		local width = rng:NextNumber(10, 19)
		local depth = rng:NextNumber(12, 23)
		local color, material = rockLook(rng, frac)
		addMountainWedge(
			folder,
			"MountainButtress",
			bx,
			bz,
			topBase,
			width,
			h,
			depth,
			rng:NextNumber(0, 3),
			math.atan2(math.cos(angle), math.sin(angle)),
			color,
			material,
			rng,
			false,
			true
		)
	end

	-- Angular scree skirt at the foot of each peak.
	local screeCount = math.clamp(math.floor((peak.Rx + peak.Rz) * 0.13), 7, 20)
	for _ = 1, screeCount do
		local angle = rng:NextNumber(0, math.pi * 2)
		local f = rng:NextNumber(1.03, 1.34)
		local sx = rng:NextNumber(3, 8)
		local sz = rng:NextNumber(3, 8)
		local sy = rng:NextNumber(2.2, 5)
		local pxx, pzz = localToWorld(peak, math.cos(angle) * peak.Rx * f, math.sin(angle) * peak.Rz * f)
		local color = STONE_COLORS[rng:NextInteger(1, #STONE_COLORS)]
		if rng:NextNumber() < 0.22 then
			color = color:Lerp(MOSS_COLORS[rng:NextInteger(1, #MOSS_COLORS)], 0.35)
		end
		addMountainChunk(
			folder,
			"MountainScree",
			pxx,
			pzz,
			BASE_Y + sy * rng:NextNumber(0.62, 0.9),
			sx,
			sy,
			sz,
			rng:NextNumber(4, 12),
			color,
			if rng:NextNumber() < 0.25 then Enum.Material.Grass else Enum.Material.Slate,
			rng,
			false,
			nil,
			false
		)
	end

	buildChimneys(folder, peak, rng)
	if peak.QuartzSpires then
		buildQuartzSpires(folder, peak, rng)
	end
	return folder
end

-- Trails ---------------------------------------------------------------------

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
		local t = tStart + (tEnd - tStart) * f
		local angle = startAngle + turns * math.pi * 2 * f
		local p = peakSurface(peak, angle, t)
		table.insert(pts, tp(p.X, p.Z, p.Y + 0.4))
	end
	if includeCenter then
		table.insert(pts, tp(peak.X, peak.Z, BASE_Y + peak.BodyHeight + 0.4))
	end
	return pts
end

local function registerMountainTrail(spec: TrailSpec)
	local dense = densifyMountainTrail(spec.Raw, 4.2)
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

local function buildLanding(
	parent: Instance,
	x: number,
	z: number,
	topY: number,
	dirX: number,
	dirZ: number,
	size: number,
	color: Color3,
	material: Enum.Material
)
	local yaw = math.atan2(dirX, dirZ)
	local cf = CFrame.new(x, topY - 0.9, z) * CFrame.Angles(0, yaw, 0)
	registerBlock(parent, "MountainTrailLanding", Vector3.new(size, 1.8, size), cf, color, material, true, true, false, "MountainTrail")
	-- Small chamfer wedges at the two forward corners.
	for _, side in { -1, 1 } do
		local wcf = CFrame.new(x + dirX * (size * 0.5 - 1.1) + math.cos(yaw) * side * (size * 0.5 - 1.1), topY - 0.9, z + dirZ * (size * 0.5 - 1.1) - math.sin(yaw) * side * (size * 0.5 - 1.1))
			* CFrame.Angles(0, yaw + math.pi, 0)
		registerWedge(parent, "MountainLandingChamfer", Vector3.new(1.8, 1.8, 1.8), wcf, color, material, true, true, false, nil, "MountainTrail")
	end
end

local function buildTrailStairs(
	parent: Instance,
	dense: { TrailPoint },
	width: number,
	rng: Random,
	pattern: string
)
	local isStone = pattern == "arch"
	local material = if isStone then Enum.Material.Cobblestone else Enum.Material.Ground
	for index = 1, #dense - 1 do
		local a = dense[index]
		local b = dense[index + 1]
		local dx = b.X - a.X
		local dy = b.Y - a.Y
		local dz = b.Z - a.Z
		local horiz = math.sqrt(dx * dx + dz * dz)
		local len = math.sqrt(horiz * horiz + dy * dy)
		if len > 0.05 and horiz > 0.01 then
			local dirX = dx / horiz
			local dirZ = dz / horiz
			local pieces = math.max(1, math.ceil(horiz / STEP_SPACING))
			for piece = 0, pieces - 1 do
				local t = (piece + 0.5) / pieces
				local px = a.X + dx * t
				local pz = a.Z + dz * t
				local py = a.Y + dy * t
				local yaw = math.atan2(dirX, dirZ)
				local stepLen = (horiz / pieces) * 1.18
				local baseColor = if isStone
					then ARCH_STONE:Lerp(ARCH_STONE_LIGHT, rng:NextNumber(0, 0.55))
					else MOUNTAIN_PATH:Lerp(if rng:NextNumber() < 0.5 then MOUNTAIN_PATH_LIGHT else MOUNTAIN_PATH_DARK, rng:NextNumber(0.05, 0.45))
				registerBlock(
					parent,
					"MountainTrailStep",
					Vector3.new(width, 1.7, stepLen),
					CFrame.new(px, py - 0.85, pz) * CFrame.Angles(0, yaw, 0),
					baseColor,
					material,
					true,
					true,
					false,
					"MountainTrail"
				)
				-- Low curb blocks along the edges every few steps.
				if (piece % 3) == 1 then
					for _, side in { -1, 1 } do
						local rightX = -dirZ * side
						local rightZ = dirX * side
						local cx = px + rightX * (width * 0.5 - 0.14)
						local cz = pz + rightZ * (width * 0.5 - 0.14)
						registerBlock(
							parent,
							"MountainTrailCurb",
							Vector3.new(0.34, 0.32, stepLen * 2.95),
							CFrame.new(cx, py + 0.12, cz) * CFrame.Angles(0, yaw, 0),
							MOUNTAIN_CURB,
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
end

local function trailSupportBlocks(
	parent: Instance,
	dense: { TrailPoint },
	width: number,
	kind: string,
	rng: Random
)
	local supportName = if kind == "ridge" then "MountainRidgeSupport" else "MountainTrailSupport"
	local extraWidth = if kind == "ridge" then 6.5 else 4.8
	local stride = 2
	for index = 1, #dense, stride do
		local point = dense[index]
		local prev = dense[math.max(1, index - 1)]
		local nxt = dense[math.min(#dense, index + 1)]
		local dirX, dirZ = horizontalDir(prev.X, prev.Z, nxt.X, nxt.Z)
		local yaw = math.atan2(dirX, dirZ)
		local topY = point.Y - 0.78
		local h = topY - (BASE_Y - 2.5)
		if h > 0.8 then
			local frac = math.clamp((topY - BASE_Y) / 120, 0.1, 1)
			local color, material = rockLook(rng, frac)
			local span = 4.2 * stride * 1.85
			addMountainChunk(
				parent,
				supportName,
				point.X,
				point.Z,
				topY,
				width + extraWidth,
				h,
				span,
				0,
				color,
				material,
				rng,
				true,
				yaw,
				false,
				"MountainSupport"
			)
		end
	end
end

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
			local cf = CFrame.lookAt(mid, mid + dir, Vector3.new(0, 1, 0))
			local color = BRIDGE_WOOD:Lerp(BRIDGE_WOOD_DARK, if index % 2 == 0 then 0.35 else 0.08)
			registerBlock(
				parent,
				"MountainBridgeDeck",
				Vector3.new(width, 0.55, len + 0.7),
				cf * CFrame.new(0, -0.275, 0),
				color,
				Enum.Material.WoodPlanks,
				true,
				true,
				false,
				"MountainTrail"
			)
			for _, side in { -1, 1 } do
				registerBlock(
					parent,
					"MountainBridgeRail",
					Vector3.new(0.24, 0.24, len + 0.5),
					cf * CFrame.new(side * (width * 0.5 - 0.38), 1.35, 0),
					BRIDGE_WOOD_DARK,
					Enum.Material.Wood,
					true,
					true,
					false,
					"MountainBridgeDetail"
				)
				registerBlock(
					parent,
					"MountainBridgeRailLower",
					Vector3.new(0.16, 0.16, len + 0.5),
					cf * CFrame.new(side * (width * 0.5 - 0.38), 0.72, 0),
					BRIDGE_WOOD_DARK,
					Enum.Material.Wood,
					false,
					false,
					false,
					"MountainBridgeDetail"
				)
			end
		end
		if index % 2 == 1 or index == #dense - 1 then
			local point = dense[index]
			local nxt = dense[math.min(#dense, index + 1)]
			local prv = dense[math.max(1, index - 1)]
			local dirX, dirZ = horizontalDir(prv.X, prv.Z, nxt.X, nxt.Z)
			local rightX = -dirZ
			local rightZ = dirX
			for _, side in { -1, 1 } do
				registerBlock(
					parent,
					"MountainBridgePost",
					Vector3.new(0.4, 2.4, 0.4),
					CFrame.new(point.X + rightX * side * (width * 0.5 - 0.38), point.Y + 1.2, point.Z + rightZ * side * (width * 0.5 - 0.38))
						* CFrame.Angles(0, math.atan2(dirX, dirZ), 0),
					BRIDGE_WOOD_DARK,
					Enum.Material.Wood,
					true,
					true,
					false,
					"MountainBridgeDetail"
				)
				registerBlock(
					parent,
					"MountainBridgePostCap",
					Vector3.new(0.56, 0.16, 0.56),
					CFrame.new(point.X + rightX * side * (width * 0.5 - 0.38), point.Y + 2.45, point.Z + rightZ * side * (width * 0.5 - 0.38))
						* CFrame.Angles(0, math.atan2(dirX, dirZ), 0),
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
	-- Timber pylons descending to the ground under the span.
	for _, fraction in { 0.27, 0.52, 0.78 } do
		local idx = math.clamp(math.round(fraction * (#dense - 1)) + 1, 1, #dense)
		local point = dense[idx]
		local topY = point.Y - 0.55
		local h = topY - (BASE_Y - 2.5)
		if h > 2 then
			local prv = dense[math.max(1, idx - 1)]
			local nxt = dense[math.min(#dense, idx + 1)]
			local dirX, dirZ = horizontalDir(prv.X, prv.Z, nxt.X, nxt.Z)
			local yaw = math.atan2(dirX, dirZ)
			registerBlock(
				parent,
				"MountainBridgePylon",
				Vector3.new(3.4, h, 3.4),
				CFrame.new(point.X, topY - h * 0.5, point.Z) * CFrame.Angles(0, yaw, 0),
				BRIDGE_WOOD_DARK,
				Enum.Material.Wood,
				true,
				true,
				true,
				"MountainSupport"
			)
			for _, side in { -1, 1 } do
				local brace = CFrame.new(point.X + math.cos(yaw) * side * 2.3, topY - 2.1, point.Z - math.sin(yaw) * side * 2.3)
					* CFrame.Angles(0, yaw, math.rad(side * 26))
				registerBlock(
					parent,
					"MountainBridgeBrace",
					Vector3.new(0.45, 4.6, 0.45),
					brace,
					BRIDGE_WOOD_DARK,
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

local function buildArchBridge(parent: Instance, dense: { TrailPoint }, width: number, rng: Random)
	buildTrailStairs(parent, dense, width, rng, "arch")
	-- Stone piers at thirds and wedge haunches under the walkway.
	for _, fraction in { 0.2, 0.33, 0.5, 0.67, 0.8 } do
		local idx = math.clamp(math.round(fraction * (#dense - 1)) + 1, 1, #dense)
		local point = dense[idx]
		local topY = point.Y - 0.9
		local h = topY - (BASE_Y - 2.5)
		if h > 2 then
			local prv = dense[math.max(1, idx - 1)]
			local nxt = dense[math.min(#dense, idx + 1)]
			local dirX, dirZ = horizontalDir(prv.X, prv.Z, nxt.X, nxt.Z)
			local yaw = math.atan2(dirX, dirZ)
			local color, material = rockLook(rng, 0.38)
			registerBlock(
				parent,
				"MountainArchPier",
				Vector3.new(width + 1.4, h, 5.4),
				CFrame.new(point.X, topY - h * 0.5, point.Z) * CFrame.Angles(0, yaw, 0),
				ARCH_STONE:Lerp(color, 0.35),
				Enum.Material.Cobblestone,
				true,
				true,
				true,
				"MountainSupport"
			)
			for _, side in { -1, 1 } do
				local wcf = CFrame.new(
					point.X + dirX * side * 3.4,
					topY - 2.1,
					point.Z + dirZ * side * 3.4
				) * CFrame.Angles(0, yaw + (if side > 0 then 0 else math.pi), 0)
				registerWedge(
					parent,
					"MountainArchHaunch",
					Vector3.new(width + 0.6, 3.8, 5.4),
					wcf * CFrame.new(0, -1.2, 0),
					ARCH_STONE,
					material,
					true,
					true,
					true,
					nil,
					"MountainSupport"
				)
			end
		end
	end
end

local function buildTrailCairns(parent: Instance, spec: TrailSpec, dense: { TrailPoint }, rng: Random)
	for _, fraction in (spec.CairnFractions or ({} :: { number })) do
		local idx = math.clamp(math.round(fraction * (#dense - 1)) + 1, 1, #dense)
		local a = dense[math.max(1, idx - 1)]
		local b = dense[math.min(#dense, idx + 1)]
		local dirX, dirZ = horizontalDir(a.X, a.Z, b.X, b.Z)
		local rightX = -dirZ
		local rightZ = dirX
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local off = spec.Width * 0.5 + 1.35
		local x = dense[idx].X + rightX * side * off
		local z = dense[idx].Z + rightZ * side * off
		local y = dense[idx].Y - 0.78
		local sizes = { 1.75, 1.35, 0.95, 0.6 }
		local current = y
		for stackIndex, size in sizes do
			local h = if stackIndex == 1 then 0.85 else 0.62
			registerBlock(
				parent,
				"MountainCairn",
				Vector3.new(size, h, size * rng:NextNumber(0.85, 1.1)),
				CFrame.new(x + rng:NextNumber(-0.12, 0.12), current + h * 0.5, z + rng:NextNumber(-0.12, 0.12))
					* CFrame.Angles(math.rad(rng:NextNumber(-9, 9)), rng:NextNumber(0, math.pi * 2), math.rad(rng:NextNumber(-9, 9))),
				STONE_COLORS[(stackIndex + idx) % #STONE_COLORS + 1],
				Enum.Material.Slate,
				true,
				false,
				false,
				"MountainCairn"
			)
			current += h * 0.92
		end
	end
end

local function buildRopeRails(parent: Instance, spec: TrailSpec, dense: { TrailPoint })
	if spec.Kind ~= "ridge" then
		return
	end
	local lastPost: { [number]: TrailPoint? } = { [-1] = nil, [1] = nil }
	local postEvery = 4
	for index = 1, #dense, postEvery do
		local p = dense[index]
		local prev = dense[math.max(1, index - 1)]
		local nxt = dense[math.min(#dense, index + 1)]
		local dirX, dirZ = horizontalDir(prev.X, prev.Z, nxt.X, nxt.Z)
		local rightX = -dirZ
		local rightZ = dirX
		for _, side in { -1, 1 } do
			local px = p.X + rightX * side * (spec.Width * 0.5 + 0.45)
			local pz = p.Z + rightZ * side * (spec.Width * 0.5 + 0.45)
			local base = p.Y - 0.78
			registerBlock(
				parent,
				"MountainRopePost",
				Vector3.new(0.3, 1.55, 0.3),
				CFrame.new(px, base + 0.775, pz) * CFrame.Angles(0, math.atan2(dirX, dirZ), 0),
				LAMP_WOOD,
				Enum.Material.Wood,
				true,
				true,
				false,
				"MountainRopeRail"
			)
			local prior = lastPost[side]
			if prior then
				local dx = px - prior.X
				local dy = (base + 1.15) - (prior.Y - 0.78 + 1.15)
				local dz = pz - prior.Z
				local len = math.sqrt(dx * dx + dy * dy + dz * dz)
				if len > 0.2 then
					local mid = Vector3.new((px + prior.X) * 0.5, (base + prior.Y - 0.78) * 0.5 + 1.15, (pz + prior.Z) * 0.5)
					registerBlock(
						parent,
						"MountainRopeRail",
						Vector3.new(0.09, 0.09, len),
						CFrame.lookAt(mid, mid + Vector3.new(dx, dy, dz), Vector3.new(0, 1, 0)),
						ROPE_COLOR,
						Enum.Material.Fabric,
						false,
						false,
						false,
						"MountainRopeRail"
					)
				end
			end
			lastPost[side] = { X = px, Y = p.Y, Z = pz }
		end
	end
end

local function buildBench(parent: Instance, x: number, z: number, topY: number, dirX: number, dirZ: number)
	local yaw = math.atan2(dirX, dirZ)
	local cf = CFrame.new(x, topY, z) * CFrame.Angles(0, yaw, 0)
	registerBlock(parent, "MountainBenchSeat", Vector3.new(5.2, 0.45, 1.7), cf * CFrame.new(0, 1.35, 0), BRIDGE_WOOD, Enum.Material.WoodPlanks, true, true, false, "MountainRestArea")
	registerBlock(parent, "MountainBenchBack", Vector3.new(5.2, 1.2, 0.35), cf * CFrame.new(0, 2.1, 0.68), BRIDGE_WOOD, Enum.Material.WoodPlanks, true, true, false, "MountainRestArea")
	for _, side in { -1, 1 } do
		registerBlock(parent, "MountainBenchLeg", Vector3.new(0.45, 1.3, 1.3), cf * CFrame.new(side * 2.0, 0.65, 0), BRIDGE_WOOD_DARK, Enum.Material.Wood, true, true, false, "MountainRestArea")
	end
end

local function buildMountainLamp(parent: Instance, x: number, z: number, gy: number, rng: Random)
	local root = CFrame.new(x, gy, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	registerBlock(parent, "MountainLampBase", Vector3.new(0.85, 0.36, 0.85), root * CFrame.new(0, 0.18, 0), LAMP_STONE, Enum.Material.Slate, true, true, false, "MountainLampDetail")
	registerBlock(parent, "MountainLampPost", Vector3.new(0.28, 3.3, 0.28), root * CFrame.new(0, 2.0, 0), LAMP_WOOD, Enum.Material.Wood, true, true, false, "MountainLampDetail")
	registerBlock(parent, "MountainLampCap", Vector3.new(0.9, 0.12, 0.9), root * CFrame.new(0, 3.86, 0), LAMP_METAL, Enum.Material.Metal, false, false, false, "MountainLampDetail")
	registerBlock(parent, "MountainLampTray", Vector3.new(0.74, 0.1, 0.74), root * CFrame.new(0, 3.3, 0), LAMP_METAL, Enum.Material.Metal, false, false, false, "MountainLampDetail")
	local glass = registerBlock(
		parent,
		"MountainLampGlass",
		Vector3.new(0.62, 0.62, 0.62),
		root * CFrame.new(0, 3.61, 0),
		Color3.fromRGB(148, 142, 126),
		Enum.Material.SmoothPlastic,
		false,
		false,
		false,
		"MountainLampDetail"
	)
	for _, offset in { Vector3.new(-0.39, 0, 0), Vector3.new(0.39, 0, 0), Vector3.new(0, 0, -0.39), Vector3.new(0, 0, 0.39) } do
		registerBlock(
			parent,
			"MountainLampCage",
			Vector3.new(0.05, 0.74, 0.05),
			root * CFrame.new(offset.X, 3.61, offset.Z),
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
	light.Color = Color3.fromRGB(255, 196, 108)
	light.Brightness = 2.8
	light.Range = 20
	light.Shadows = false
	light.Enabled = false
	light.Parent = glass
	EnvironmentService.registerLamp(glass, light)
end

local function buildTrailVisuals(
	parent: Instance,
	spec: TrailSpec,
	dense: { TrailPoint },
	rng: Random
)
	local kind = spec.Kind
	if kind == "bridge" then
		buildWoodBridge(parent, dense, spec.Width, rng)
		return
	end
	if kind == "arch" then
		buildArchBridge(parent, dense, spec.Width, rng)
	else
		buildTrailStairs(parent, dense, spec.Width, rng, "trail")
		trailSupportBlocks(parent, dense, spec.Width, kind, rng)
	end
	buildRopeRails(parent, spec, dense)
	buildTrailCairns(parent, spec, dense, rng)

	-- Flat landings on switchbacks and rest points.
	for _, fraction in (spec.LandingFractions or ({} :: { number })) do
		local idx = math.clamp(math.round(fraction * (#dense - 1)) + 1, 1, #dense)
		local p = dense[idx]
		local prev = dense[math.max(1, idx - 1)]
		local nxt = dense[math.min(#dense, idx + 1)]
		local dirX, dirZ = horizontalDir(prev.X, prev.Z, nxt.X, nxt.Z)
		local padSize = math.max(10, spec.Width + 3.6)
		local color = if kind == "arch" then ARCH_STONE_LIGHT else MOUNTAIN_PATH_LIGHT
		local material = if kind == "arch" then Enum.Material.Cobblestone else Enum.Material.Ground
		buildLanding(parent, p.X, p.Z, p.Y + 0.03, dirX, dirZ, padSize, color, material)
	end
	-- Benches on a few selected landings / overlooks.
	for _, fraction in (spec.BenchFractions or ({} :: { number })) do
		local idx = math.clamp(math.round(fraction * (#dense - 1)) + 1, 1, #dense)
		local p = dense[idx]
		local prev = dense[math.max(1, idx - 1)]
		local nxt = dense[math.min(#dense, idx + 1)]
		local dirX, dirZ = horizontalDir(prev.X, prev.Z, nxt.X, nxt.Z)
		local rightX = -dirZ
		local rightZ = dirX
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		buildBench(parent, p.X + rightX * side * (spec.Width * 0.5 + 2.3), p.Z + rightZ * side * (spec.Width * 0.5 + 2.3), p.Y + 0.03, dirX, dirZ)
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
				local off = spec.Width * 0.5 + 1.25
				buildMountainLamp(
					parent,
					p.X + rightX * entry.Side * off,
					p.Z + rightZ * entry.Side * off,
					p.Y - 0.76,
					rng
				)
			end
		end
	end
end

-- Summit markers / sign / dressing -------------------------------------------

local function buildSummitMarker(parent: Instance, peak: PeakSpec, yaw: number)
	local x, z = localToWorld(peak, 3.8, 1.4)
	local topY = BASE_Y + peak.BodyHeight
	local cf = CFrame.new(x, topY, z) * CFrame.Angles(0, yaw, 0)
	registerBlock(parent, "MountainSummitCairn", Vector3.new(3.4, 1.3, 3.4), cf * CFrame.new(0, 0.65, 0), ARCH_STONE, Enum.Material.Cobblestone, true, true, false, "MountainSummit")
	registerBlock(parent, "MountainSummitCairnTop", Vector3.new(2.4, 0.9, 2.4), cf * CFrame.new(0.2, 1.65, -0.1) * CFrame.Angles(0, 0.5, 0), ARCH_STONE_LIGHT, Enum.Material.Cobblestone, true, true, false, "MountainSummit")
	local board = registerBlock(
		parent,
		"MountainSummitBoard",
		Vector3.new(3.3, 0.85, 0.18),
		cf * CFrame.new(0, 2.05, -1.22) * CFrame.Angles(math.rad(-18), 0, 0),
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
	registerBlock(parent, "MountainSummitPole", Vector3.new(0.32, 7.4, 0.32), cf * CFrame.new(1.25, 4.2, 0.7), LAMP_WOOD, Enum.Material.Wood, true, true, false, "MountainSummit")
	registerBlock(parent, "MountainSummitFlag", Vector3.new(2.5, 1.25, 0.14), cf * CFrame.new(2.45, 7.2, 0.7), peak.MarkerColor, Enum.Material.Fabric, false, false, false, "MountainSummit")
end

local function buildTrailSign(parent: Instance, x: number, z: number, title: string, yaw: number)
	local gy = BASE_Y
	local base = CFrame.new(x, gy, z) * CFrame.Angles(0, math.rad(yaw), 0)
	registerBlock(parent, "MountainTrailSignPost", Vector3.new(0.42, 9.2, 0.42), base * CFrame.new(0, 4.6, 0), LAMP_WOOD, Enum.Material.Wood, true, false, true, "MountainTrailSign")
	registerBlock(parent, "MountainTrailSignBoard", Vector3.new(5.6, 1.75, 0.3), base * CFrame.new(0, 7.8, 0), Color3.fromRGB(156, 119, 84), Enum.Material.WoodPlanks, true, false, true, "MountainTrailSign")
	local function face(offsetZ: number, faceId: Enum.NormalId, panelName: string, guiName: string)
		local panel = registerBlock(
			parent,
			panelName,
			Vector3.new(5.1, 1.35, 0.08),
			base * CFrame.new(0, 7.8, offsetZ),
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
	face(-0.2, Enum.NormalId.Front, "MountainSignPanel", "MountainSignText")
	face(0.2, Enum.NormalId.Back, "MountainSignPanelBack", "MountainSignTextBack")
end

local function buildDressing(parent: Instance, specs: { TrailSpec }, rng: Random)
	for _, peak in PEAKS do
		buildSummitMarker(parent, peak, peak.Yaw)
	end

	-- Trees mostly on lower outer skirts, plus one windswept dead tree near
	-- each summit shelf where it does not crowd the trail.
	for _, peak in PEAKS do
		for index = 1, 5 do
			local angle = (index / 5) * math.pi * 2 + peak.Seed * 0.7
			local f = rng:NextNumber(1.16, 1.42)
			local lx = math.cos(angle) * peak.Rx * f
			local lz = math.sin(angle) * peak.Rz * f
			local wx, wz = localToWorld(peak, lx, lz)
			if not segmentBlocked(wx, wz, 2.6, BASE_Y + 5) then
				local kind: "broadleaf" | "pine" = if peak.BodyHeight > 90 and index % 2 == 0 then "broadleaf" else "pine"
				local treeY = BASE_Y
				TreeModels.spawnScaled(parent, Vector3.new(wx, treeY, wz), rng, kind, rng:NextNumber(0.9, 1.28))
			end
		end
		local dx, dz = localToWorld(peak, -5.7, -1.8)
		local topY = BASE_Y + peak.BodyHeight
		if not segmentBlocked(dx, dz, 1.7, topY + 2) then
			TreeModels.spawnScaled(parent, Vector3.new(dx, topY + 0.22, dz), rng, "dead", 0.72)
		end
	end
	-- A few trail-side pines near the foothill entry where it stays open.
	local extraPines = {
		Vector3.new(-96, 0, 56),
		Vector3.new(-106, 0, 68),
		Vector3.new(-142, 0, 86),
		Vector3.new(-128, 0, 150),
		Vector3.new(-214, 0, 150),
		Vector3.new(-290, 0, 112),
	}
	for index, pos in extraPines do
		if not segmentBlocked(pos.X, pos.Z, 2.8, BASE_Y + 5) then
			TreeModels.spawnScaled(parent, pos, rng, if index % 2 == 0 then "broadleaf" else "pine", rng:NextNumber(0.95, 1.3))
		end
	end
	local _ = specs
end

-- Waterfall Shelf waterfall + blocky pool ------------------------------------

local function buildWaterfallFeature(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Waterfall"
	folder.Parent = parent
	local rng = Random.new(MOUNTAIN_SEED + 909)
	local function water(name: string, size: Vector3, cf: CFrame, transparency: number, color: Color3?): Part
		local p = registerBlock(folder, name, size, cf, color or WATER_COLOR, Enum.Material.SmoothPlastic, false, false, false, "MountainWater")
		p.Transparency = transparency
		p.Reflectance = 0.04
		return p
	end
	local function foam(name: string, size: Vector3, cf: CFrame, transparency: number): Part
		local p = registerBlock(folder, name, size, cf, FOAM_COLOR, Enum.Material.SmoothPlastic, false, false, false, "MountainWater")
		p.Transparency = transparency
		return p
	end
	-- Spring basin and channel on the top shelf (east edge of Waterfall Shelf).
	registerBlock(folder, "WaterfallSpringLip", Vector3.new(9, 2.2, 9), CFrame.new(-175.5, 59.1, 120), STONE_COLORS[5], Enum.Material.Slate, true, true, false, "MountainChunk")
	water("WaterfallSpring", Vector3.new(8, 0.3, 8), CFrame.new(-179.8, 60.38, 120), 0.18)
	water("WaterfallChannel", Vector3.new(11, 0.3, 4.2), CFrame.new(-170.2, 60.0, 120), 0.2)
	foam("WaterfallSpringFoam", Vector3.new(5.2, 0.12, 3.4), CFrame.new(-174.2, 60.24, 120), 0.35)

	-- Drop 1: top shelf -> mid shelf.
	registerBlock(folder, "WaterfallUpperBacking", Vector3.new(1.8, 20.2, 7.5), CFrame.new(-166.9, 50.0, 120), WET_ROCK, Enum.Material.Slate, true, true, false, "MountainChunk")
	water("WaterfallUpperSheet", Vector3.new(0.65, 19.2, 5.6), CFrame.new(-165.8, 50.7, 120) * CFrame.Angles(0, 0, math.rad(-4)), 0.18)
	water("WaterfallUpperCore", Vector3.new(0.35, 18.2, 2.7), CFrame.new(-165.3, 50.6, 120) * CFrame.Angles(0, 0, math.rad(-4)), 0.4, WATER_GLOW)
	foam("WaterfallUpperSplash", Vector3.new(6.2, 0.16, 7.4), CFrame.new(-162.4, 41.65, 120), 0.32)
	registerBlock(folder, "WaterfallMidShelf", Vector3.new(14.5, 2.8, 11.5), CFrame.new(-159.0, 40.0, 120), STONE_COLORS[3], Enum.Material.Slate, true, true, true, "MountainChunk")
	water("WaterfallMidBasin", Vector3.new(10.4, 0.3, 7.6), CFrame.new(-159.8, 41.55, 120), 0.2)

	-- Drop 2: mid shelf -> lower shelf.
	registerBlock(folder, "WaterfallMidBacking", Vector3.new(1.8, 19.8, 8.0), CFrame.new(-155.0, 32.0, 120), WET_ROCK, Enum.Material.Slate, true, true, false, "MountainChunk")
	water("WaterfallMidSheet", Vector3.new(0.7, 18.0, 6.3), CFrame.new(-153.8, 32.5, 120) * CFrame.Angles(0, 0, math.rad(-4)), 0.17)
	water("WaterfallMidCore", Vector3.new(0.36, 17.1, 3.0), CFrame.new(-153.25, 32.4, 120) * CFrame.Angles(0, 0, math.rad(-4)), 0.4, WATER_GLOW)
	foam("WaterfallMidSplash", Vector3.new(6.8, 0.16, 8.2), CFrame.new(-150.8, 24.15, 120), 0.32)
	registerBlock(folder, "WaterfallLowerShelf", Vector3.new(15.5, 2.8, 12.5), CFrame.new(-150.0, 22.6, 120), STONE_COLORS[4], Enum.Material.Slate, true, true, true, "MountainChunk")
	water("WaterfallLowerBasin", Vector3.new(11.2, 0.3, 8.4), CFrame.new(-151.0, 24.15, 120), 0.2)

	-- Drop 3: lower shelf -> pool.
	registerBlock(folder, "WaterfallLowerBacking", Vector3.new(2.0, 21.8, 8.8), CFrame.new(-143.4, 13.4, 120), WET_ROCK, Enum.Material.Slate, true, true, false, "MountainChunk")
	water("WaterfallLowerSheet", Vector3.new(0.82, 20.4, 7.0), CFrame.new(-142.2, 13.2, 120) * CFrame.Angles(0, 0, math.rad(-3)), 0.16)
	water("WaterfallLowerCore", Vector3.new(0.4, 19.4, 3.4), CFrame.new(-141.6, 13.1, 120) * CFrame.Angles(0, 0, math.rad(-3)), 0.4, WATER_GLOW)

	-- Blocky pool basin (rectangular overlapping slabs + wedge corners).
	registerBlock(folder, "WaterfallPoolFloor", Vector3.new(18, 2.1, 14), CFrame.new(-138.5, 1.05, 120), STONE_COLORS[3], Enum.Material.Slate, true, true, false, "MountainChunk")
	water("WaterfallPoolMain", Vector3.new(17, 0.5, 11), CFrame.new(-138.5, 2.58, 120), 0.2)
	water("WaterfallPoolCross", Vector3.new(11, 0.5, 13), CFrame.new(-138.5, 2.6, 120), 0.2)
	foam("WaterfallPoolFoam", Vector3.new(6.4, 0.12, 5.4), CFrame.new(-144.2, 2.9, 120), 0.34)
	foam("WaterfallPoolFoamEdge", Vector3.new(3.2, 0.1, 2.4), CFrame.new(-134.0, 2.88, 116.5), 0.5)
	for index = 1, 14 do
		local angle = (index / 14) * math.pi * 2
		local rx = 9.4 + rng:NextNumber(-0.5, 0.7)
		local rz = 7.4 + rng:NextNumber(-0.5, 0.7)
		local x = -138.5 + math.cos(angle) * rx
		local z = 120 + math.sin(angle) * rz
		local size = rng:NextNumber(2.4, 4.2)
		local sy = rng:NextNumber(1.6, 2.8)
		local color = STONE_COLORS[rng:NextInteger(1, #STONE_COLORS)]
		if index % 4 == 0 then
			registerWedge(
				folder,
				"WaterfallPoolRimWedge",
				Vector3.new(size, sy, size * 0.9),
				CFrame.new(x, 2.2 + sy * 0.5 - sy * 0.5 + 0.5, z) * CFrame.Angles(0, -angle, 0),
				color,
				Enum.Material.Slate,
				true,
				true,
				false,
				false,
				"MountainChunk"
			)
		else
			addMountainChunk(
				folder,
				"WaterfallPoolRim",
				x,
				z,
				2.55 + sy * rng:NextNumber(0.42, 0.68),
				size,
				sy,
				size * rng:NextNumber(0.8, 1.15),
				rng:NextNumber(2, 9),
				color,
				Enum.Material.Slate,
				rng,
				true,
				nil,
				false,
				"MountainChunk"
			)
		end
	end
	-- Two fitted stone steps from the east bank into the pool.
	registerBlock(folder, "WaterfallPoolStep", Vector3.new(4.5, 1.4, 5.2), CFrame.new(-127.8, 1.7, 120), ARCH_STONE, Enum.Material.Cobblestone, true, true, false, "MountainTrail")
	registerBlock(folder, "WaterfallPoolStepLow", Vector3.new(3.6, 0.9, 4.4), CFrame.new(-131.4, 1.15, 120), ARCH_STONE_LIGHT, Enum.Material.Cobblestone, true, true, false, "MountainTrail")
end

-- Connectivity ---------------------------------------------------------------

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

-- Main entry -----------------------------------------------------------------

function MountainBuilder.build(parent: Folder)
	trailSegments = {}
	denseRoutes = {}
	partCount = 0
	trailBlockCount = 0

	local gateway = PEAK_BY_NAME["Foothills Gateway"]
	local waterfall = PEAK_BY_NAME["Waterfall Shelf"]
	local saltpine = PEAK_BY_NAME["Saltpine Summit"]
	local mist = PEAK_BY_NAME["Mist Ridge"]
	local saddle = PEAK_BY_NAME["Saddle Knoll"]
	local quartz = PEAK_BY_NAME["Quartz Spire"]

	local gatewaySpiral = spiralRoute(gateway, math.rad(-10), 0.85, 0.02, 0.955, 26, true)
	local waterfallSpiral = spiralRoute(waterfall, math.rad(-55), -0.86, 0.32, 0.955, 26, true)
	local saltpineSpiral = spiralRoute(saltpine, math.rad(32), 1.35, 0.47, 0.955, 40, true)

	local gatewaySummit = gatewaySpiral[#gatewaySpiral]
	local waterfallStart = waterfallSpiral[1]
	local waterfallSummit = waterfallSpiral[#waterfallSpiral]
	local saltpineSpiralStart = saltpineSpiral[1]
	local saltpineSummit = saltpineSpiral[#saltpineSpiral]
	local mistSummit = tp(mist.X, mist.Z, BASE_Y + mist.BodyHeight + 0.4)
	local saddleSummit = tp(saddle.X, saddle.Z, BASE_Y + saddle.BodyHeight + 0.4)

	local specs: { TrailSpec } = {
		{
			Name = "Approach",
			Kind = "trail",
			Width = 6.4,
			From = "trailhead",
			To = "gatewayBase",
			Raw = { tp(-69.5, 20, 0.36), tp(-78, 20.2, 0.37), tp(-88, 20.6, 0.38), tp(gatewaySpiral[1].X, gatewaySpiral[1].Z, 0.4) },
			LandingFractions = { 0.35 },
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
			Kind = "arch",
			Width = 6.6,
			From = "gatewaySummit",
			To = "waterfallStart",
			Raw = {
				gatewaySummit,
				tp(-139, 50, 23.8),
				tp(-150, 63, 23.0),
				tp(-160, 82, 21.35),
				waterfallStart,
			},
			LandingFractions = { 0.32, 0.68 },
			LampFractions = {},
			CairnFractions = {},
		},
		{
			Name = "WaterfallSpiral",
			Kind = "trail",
			Width = 6.4,
			From = "waterfallStart",
			To = "waterfallSummit",
			Raw = waterfallSpiral,
			LandingFractions = { 0.02, 0.48, 0.96 },
			BenchFractions = { 0.48 },
			LampFractions = { { Fraction = 0.25, Side = 1 }, { Fraction = 0.72, Side = -1 } },
			CairnFractions = { 0.16, 0.84 },
		},
		{
			Name = "WaterfallBridge",
			Kind = "bridge",
			Width = 8.0,
			From = "waterfallSummit",
			To = "saltpineSpiralStart",
			Raw = {
				waterfallSummit,
				tp(-195, 106, 59.75),
				tp(-202, 90, 59.0),
				tp(-209, 75, 58.1),
				tp(-213, 66, 57.4),
				saltpineSpiralStart,
			},
		},
		{
			Name = "SaltpineSpiral",
			Kind = "trail",
			Width = 6.4,
			From = "saltpineSpiralStart",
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
			Width = 6.6,
			From = "saltpineSummit",
			To = "mistSummit",
			Raw = {
				saltpineSummit,
				tp(-260, 47, 113.0),
				tp(-268, 62, 106.5),
				tp(-273, 78, 101.0),
				tp(-278, 94, 96.0),
				tp(-286, 108, 92.0),
				tp(-298, 119, 89.5),
				tp(-313, 127, 88.7),
				tp(-328, 134, 88.4),
				mistSummit,
			},
			LandingFractions = { 0.38, 0.74 },
			BenchFractions = { 0.38 },
			LampFractions = { { Fraction = 0.56, Side = 1 } },
			CairnFractions = { 0.2, 0.9 },
		},
		{
			Name = "MistSaddleRidge",
			Kind = "ridge",
			Width = 6.6,
			From = "mistSummit",
			To = "saddleSummit",
			Raw = {
				mistSummit,
				tp(-349, 124, 86.0),
				tp(-353, 109, 82.0),
				tp(-357, 94, 78.5),
				tp(-359, 79, 75.5),
				tp(-362, 64, 73.0),
				tp(-365, 49, 71.5),
				tp(-366, 34, 70.8),
				saddleSummit,
			},
			LandingFractions = { 0.46, 0.86 },
			BenchFractions = { 0.46 },
			LampFractions = { { Fraction = 0.3, Side = -1 }, { Fraction = 0.78, Side = 1 } },
			CairnFractions = { 0.22, 0.68 },
		},
		{
			Name = "SaltpineSaddleLoop",
			Kind = "trail",
			Width = 6.2,
			From = "saltpineSummit",
			To = "saddleSummit",
			Raw = {
				saltpineSummit,
				tp(-258, 22, 116.5),
				tp(-266, 12, 112.5),
				tp(-272, 0, 108.5),
				tp(-278, -14, 104.0),
				tp(-287, -24, 99.0),
				tp(-298, -28, 94.0),
				tp(-309, -26, 89.0),
				tp(-320, -20, 84.0),
				tp(-330, -10, 79.5),
				tp(-338, 0, 76.0),
				tp(-346, 6, 73.5),
				tp(-356, 8, 71.8),
				saddleSummit,
			},
			LandingFractions = { 0.22, 0.5, 0.8 },
			BenchFractions = { 0.5 },
			LampFractions = { { Fraction = 0.38, Side = 1 }, { Fraction = 0.7, Side = -1 } },
			CairnFractions = { 0.16, 0.62, 0.9 },
		},
		{
			Name = "SaddleQuartzBridge",
			Kind = "bridge",
			Width = 8.0,
			From = "saddleSummit",
			To = "quartzShelf",
			Raw = {
				saddleSummit,
				tp(-360, -4, 71.6),
				tp(-354, -24, 73.7),
				tp(-347, -45, 76.1),
				tp(-340, -66, 78.6),
				tp(-334, -84, 80.8),
				tp(quartz.X, quartz.Z - 8.5, BASE_Y + quartz.BodyHeight + 0.4),
			},
		},
	}

	for _, spec in specs do
		registerMountainTrail(spec)
	end

	-- Peaks and their chunk geometry (all trail corridors registered first).
	local peaksFolder = Instance.new("Folder")
	peaksFolder.Name = "Peaks"
	peaksFolder.Parent = parent
	local seedOffset = 0
	for _, peak in PEAKS do
		seedOffset += 17
		buildPeak(peaksFolder, peak, seedOffset)
	end

	buildWaterfallFeature(parent)

	-- Trails, bridges, landings, lamps and dressing.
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
	buildDressing(dressingFolder, specs, dressingRng)

	local connected = checkConnectivity(specs)

	-- Accessible forage spots distributed across the trail network.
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
		Vector3.new(quartz.X + 1.5, BASE_Y + quartz.BodyHeight + 0.35, quartz.Z + 2.5),
	}
	local lampSpots: { Vector3 } = {
		sampleRoute("Approach", 0.5),
		sampleRoute("GatewaySpiral", 0.55),
		sampleRoute("WaterfallSpiral", 0.25),
		sampleRoute("SaltpineSpiral", 0.38),
		sampleRoute("SaltpineSpiral", 0.86),
		sampleRoute("SaltpineMistRidge", 0.56),
		sampleRoute("MistSaddleRidge", 0.46),
		sampleRoute("SaltpineSaddleLoop", 0.5),
	}

	print(
		`[SaltpineCove][Exploration] mountain range ready: {#PEAKS} peaks, {partCount} parts, {trailBlockCount} trail segments, connectivity {if connected then "OK" else "FAILED"}`
	)
	return {
		Peaks = PEAKS,
		ForageSpots = forageSpots,
		LampSpots = lampSpots,
		Connected = connected,
	}
end

return MountainBuilder
