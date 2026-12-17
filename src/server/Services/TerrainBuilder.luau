--!strict
-- Procedural block landscape: a single, non-overlapping tiled heightfield.
--
-- The playable homestead, market, trails, mountain, and coast stay flat.
-- Around them the meadow is one layer of exact, abutting tiles: the world is
-- partitioned by a 20-stud grid, each emitted tile fills one whole cell (or,
-- only where a cell borders a gameplay exclusion, one aligned sub-tile of
-- that cell), and no two tiles ever occupy the same XZ area. There is no bed
-- under a ragged block, no jittered block through its neighbour, no detail
-- cube on top of a coarse block, and no overlapping rim step, so adjacent
-- tops can meet at an edge but can never interpenetrate or z-fight. Cells
-- wholly inside a gameplay exclusion emit nothing and the flat ground there
-- shows through; cells that merely touch an exclusion are subdivided
-- 20 -> 10 -> 5 studs towards the border and the smallest tiles that still
-- intersect the exclusion are skipped, so a hill never buries a trail or a
-- flat district either. Boulder props sit wholly above their tile top (a
-- small epsilon clear, contained inside one tile) and are not terrain layer
-- geometry. Tile tops are the same low-pass smoothed height field the old
-- coarse blocks sampled, so the hills keep their gentle layered look while
-- every step between neighbouring tiles stays small.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WorldLayout = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("WorldLayout")
)

local TerrainBuilder = {}

type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }

local EXTENT = WorldLayout.TerrainExtent
local COARSE_CELL = 20
local MIN_SUBTILE = 5
-- Tiles extend this far below their top so the block reaches down through
-- the baseplate instead of ending in mid-air at a neighbour's step.
local TILE_DEPTH_BELOW_TOP = 14
-- Smallest top above the flat baseplate. A tile whose smoothed height is
-- lower than this (only right at an exclusion border or the world rim,
-- where the field sinks to zero) is raised to this height instead of being
-- skipped or left coplanar with the baseplate top face.
local MIN_VISIBLE_HEIGHT = 0.15
-- Wider sink/blend bands: peak slope in those bands scales with 1/band width,
-- so widening them directly lowers cell-to-cell steps at flat-zone edges and
-- at the map rim without flattening the mainland itself.
local EDGE_SINK = 150
local TRANSITION_BLEND = 160

local GRASS_COLORS = {
	Color3.fromRGB(99, 132, 79),
	Color3.fromRGB(91, 124, 72),
	Color3.fromRGB(110, 143, 88),
	Color3.fromRGB(84, 116, 68),
	Color3.fromRGB(119, 150, 94),
}
local HIGHLAND_COLORS = {
	Color3.fromRGB(107, 125, 83),
	Color3.fromRGB(94, 112, 75),
	Color3.fromRGB(119, 136, 92),
}
local ROCK_COLORS = {
	Color3.fromRGB(121, 123, 118),
	Color3.fromRGB(104, 107, 104),
	Color3.fromRGB(141, 140, 131),
	Color3.fromRGB(91, 94, 93),
}
local EARTH_COLORS = {
	Color3.fromRGB(112, 92, 70),
	Color3.fromRGB(101, 84, 64),
}

local function smoothstep(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

local function distanceOutside(rect: Rect, x: number, z: number): number
	local dx = math.max(rect.MinX - x, 0, x - rect.MaxX)
	local dz = math.max(rect.MinZ - z, 0, z - rect.MaxZ)
	if dx == 0 and dz == 0 then
		return 0
	end
	return math.sqrt(dx * dx + dz * dz)
end

local function intersectsExclusion(
	exclusions: { Rect },
	x: number,
	z: number,
	halfX: number,
	halfZ: number,
	margin: number
): boolean
	local minX, maxX = x - halfX, x + halfX
	local minZ, maxZ = z - halfZ, z + halfZ
	for _, rect in exclusions do
		if maxX > rect.MinX - margin and minX < rect.MaxX + margin and maxZ > rect.MinZ - margin and minZ < rect.MaxZ + margin then
			return true
		end
	end
	return false
end

-- True when the tile rect [minX, maxX] x [minZ, maxZ] lies wholly inside one
-- gameplay exclusion. Such tiles emit nothing: the flat area already has its
-- own ground there.
local function rectWhollyInsideExclusion(
	exclusions: { Rect },
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number
): boolean
	for _, rect in exclusions do
		if minX >= rect.MinX and maxX <= rect.MaxX and minZ >= rect.MinZ and maxZ <= rect.MaxZ then
			return true
		end
	end
	return false
end

-- True when the tile rect overlaps an exclusion with positive area. Touching
-- along a shared edge does not count, which is what lets neighbouring tiles
-- (and tiles next to an exclusion) abut exactly.
local function rectIntersectsExclusion(
	exclusions: { Rect },
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number
): boolean
	for _, rect in exclusions do
		if maxX > rect.MinX and minX < rect.MaxX and maxZ > rect.MinZ and minZ < rect.MaxZ then
			return true
		end
	end
	return false
end

-- Distance to the nearest gameplay rectangle, with a slow wobble so the edge
-- of the hills is an organic curve rather than a ruler-straight wall.
local function edgeDistance(x: number, z: number, exclusions: { Rect }): number
	local nearest = math.huge
	for _, rect in exclusions do
		nearest = math.min(nearest, distanceOutside(rect, x, z))
	end
	local wobble = math.noise(x / 38, z / 38, 8.37) * 6
	return math.max(0, nearest + wobble)
end

local function flatness(x: number, z: number, exclusions: { Rect }): number
	return smoothstep(edgeDistance(x, z, exclusions) / TRANSITION_BLEND)
end

local function rawHeight(x: number, z: number): number
	-- Soft rolling meadow close to the settlement. The land lifts very gently
	-- as it moves away from the flat farm, market, and shelter district, then
	-- gains a little more shape toward the distant tree line. This keeps the
	-- near fields walkable while the horizon still reads as a valley.
	-- Lower frequencies and smaller amplitudes than before halve most
	-- gradients: noise is also damped near the settlement (noiseReach) and
	-- only reaches full strength toward the tree line.
	local broad = math.noise(x / 320, z / 320, 0.37)
	local medium = math.noise(x / 160, z / 160, 1.71)
	local fine = math.noise(x / 85, z / 85, 4.13)
	local distance = math.sqrt(x * x + z * z)
	local noiseReach = 0.45 + 0.55 * smoothstep((distance - 140) / 340)
	local rise = smoothstep((distance - 150) / 500)
	local height = 2.0 + (broad * 3.2 + medium * 1.6 + fine * 0.6) * noiseReach + rise * 16
	-- A soft rim frames the cove without turning into a wall. It starts later
	-- and climbs more slowly, so the horizon rises in long slopes, not steps.
	height += math.max(0, distance - 460) / 180 * 10
	return math.clamp(height, 0, 44)
end

-- Border mountain range -----------------------------------------------------
-- Tall peaks ring the playable map on the three land sides (north, west,
-- east) just inside EXTENT. They are deliberately much taller than the
-- mountain district's 81-stud main cliff so the district reads as hills
-- inside a walled valley: raw peak heights are ~104-142 studs and the tile
-- smoothing keeps the resulting tops roughly in the 95-130 stud band.
-- Each peak is an elliptical smoothstep cone plus a broad, low foothill
-- apron (30% of peak height out to 1.9x the cone radius) so the approaches
-- climb gradually. East peaks are asymmetric: their west radius is short,
-- which keeps the cone base outside the shelter district lots (right edge
-- near x=624) while the range still looms behind them. No border mountain
-- spawns on the ocean side: everything south of the coast line tapers to
-- zero by z=-95.
type BorderPeak = {
	X: number,
	Z: number,
	Height: number,
	RWest: number,
	REast: number,
	RZ: number,
}

local BORDER_PEAKS: { BorderPeak } = {}

local function addBorderPeak(x: number, z: number, height: number, rWest: number, rEast: number, rZ: number)
	table.insert(BORDER_PEAKS, {
		X = x,
		Z = z,
		Height = height,
		RWest = rWest,
		REast = rEast,
		RZ = rZ,
	})
end

local function peakVariation(index: number): number
	return 0.5 + 0.5 * math.sin(index * 2.7 + 1.3)
end

-- North ridge: a row of broad massifs along z~648.
for index = 0, 10 do
	local px = -600 + index * 115
	local pz = 648 + math.noise(px / 170, 0, 7.3) * 20
	addBorderPeak(px, pz, 112 + peakVariation(index) * 22, 130, 130, 130)
end
-- West ridge: down the x~-652 line, tapering out before the coast.
for index = 0, 6 do
	local pz = -40 + index * 115
	local px = -652 + math.noise(0, pz / 170, 3.1) * 16
	addBorderPeak(px, pz, 106 + peakVariation(index + 20) * 24, 115, 125, 125)
end
-- East ridge: centres near x=664 with a short west face so the cone base
-- stays outside the shelter lots; the long east radius runs off-extent.
for index = 0, 6 do
	local pz = -40 + index * 115
	local px = 664 + math.noise(0, pz / 170, 5.9) * 12
	addBorderPeak(px, pz, 120 + peakVariation(index + 40) * 22, 50, 115, 105)
end
-- Corner massifs closing the north-west and north-east corners.
addBorderPeak(-615, 618, 130, 140, 140, 140)
addBorderPeak(615, 618, 130, 140, 140, 140)

local function borderHeightAt(x: number, z: number): number
	local southTaper = smoothstep((z + 95) / 40)
	if southTaper <= 0 then
		return 0
	end
	local best = 0
	for _, peak in BORDER_PEAKS do
		local dx = x - peak.X
		local dz = z - peak.Z
		if math.abs(dx) < 280 and math.abs(dz) < 280 then
			local rx = if dx < 0 then peak.RWest else peak.REast
			local norm = math.sqrt((dx / rx) * (dx / rx) + (dz / peak.RZ) * (dz / peak.RZ))
			if norm < 1 then
				local t = 1 - norm
				local profile = t * t * (3 - 2 * t)
				best = math.max(best, peak.Height * profile)
			end
			-- Broad foothill apron: gentle, walkable slopes under the peaks.
			local apronT = 1 - norm / 1.9
			if apronT > 0 then
				local apronProfile = apronT * apronT * (3 - 2 * apronT)
				best = math.max(best, peak.Height * 0.3 * apronProfile)
			end
		end
	end
	return best * southTaper
end

-- Smooth height field used for every tile top and, through the recorded tile
-- tops below, for all scattered scenery.
local function heightAt(x: number, z: number, exclusions: { Rect }): number
	local blend = flatness(x, z, exclusions)
	local height = rawHeight(x, z) * blend + blend * 0.9
	-- Sink the outer band so the world edge rolls away instead of ending in a
	-- square cliff. A wide band avoids a wall of giant steps at the rim.
	local edge = smoothstep((EXTENT - math.max(math.abs(x), math.abs(z))) / EDGE_SINK)
	local normal = height * edge
	-- The ocean side stays open water: normal meadow height sinks away south
	-- of the coast line (under the expanded sea sheets) instead of poking
	-- through the surface in the south-west / south-east corners.
	local oceanFade = 1 - smoothstep((-95 - z) / 80)
	normal *= oceanFade
	-- Soften the meadow rim around the hand-built Saltpine range so terrain
	-- tiles ramp down toward the mountain's foothill skirts instead of meeting
	-- them with a tall step at the exclusion border.
	local mountainDistance = distanceOutside(
		{ MinX = -432, MaxX = -80, MinZ = -182, MaxZ = 198 },
		x,
		z
	)
	local mountainBlend = smoothstep(mountainDistance / 70)
	normal *= 0.35 + 0.65 * mountainBlend
	-- The border range overrides the meadow (and its rim sink) on the land
	-- sides, so the peaks read as a continuous wall just inside the extent.
	return math.max(normal, borderHeightAt(x, z))
end

-- Smoothed tile height at a tile centre, plus a slope proxy for colouring.
-- The kernel is exactly what the old coarse blocks sampled (footprint mean
-- blended with its minimum, averaged with the four neighbouring coarse
-- centres) generalised to any centre, so a subdivided 10- or 5-stud tile
-- uses the same fixed 20-stud smoothing radius as a full cell and the two
-- agree where they meet at an exclusion border. Returns (height, slope),
-- slope being the largest centre-to-footprint-edge height change.
local function smoothedHeightAt(x: number, z: number, exclusions: { Rect }): (number, number)
	local centreHeight = heightAt(x, z, exclusions)
	local westHeight = heightAt(x - COARSE_CELL * 0.5, z, exclusions)
	local eastHeight = heightAt(x + COARSE_CELL * 0.5, z, exclusions)
	local northHeight = heightAt(x, z - COARSE_CELL * 0.5, exclusions)
	local southHeight = heightAt(x, z + COARSE_CELL * 0.5, exclusions)
	local footprintMin = math.min(centreHeight, westHeight, eastHeight, northHeight, southHeight)
	local footprintMean = (centreHeight + westHeight + eastHeight + northHeight + southHeight) / 5
	local footprintHeight = footprintMean * 0.65 + footprintMin * 0.35
	local neighbourMean = (
		centreHeight
		+ heightAt(x - COARSE_CELL, z, exclusions)
		+ heightAt(x + COARSE_CELL, z, exclusions)
		+ heightAt(x, z - COARSE_CELL, exclusions)
		+ heightAt(x, z + COARSE_CELL, exclusions)
	) / 5
	local slope = math.max(
		math.abs(westHeight - centreHeight),
		math.abs(eastHeight - centreHeight),
		math.abs(northHeight - centreHeight),
		math.abs(southHeight - centreHeight)
	)
	return (footprintHeight + neighbourMean) * 0.5, slope
end

-- Recorded tile tops, kept per tile size. Tiles form a partition, so a point
-- is covered by at most one tile: surfaceAt probes the 20-stud map for its
-- parent cell, then the 10-stud map, then the 5-stud map, and the first hit
-- is the exact top under the point (no scan, no neighbour guessing). A miss
-- in all three means the point is in a skipped exclusion sliver or outside
-- the extent, where the flat ground at groundY is the surface.
local tileTops20: { [number]: number } = {}
local tileTops10: { [number]: number } = {}
local tileTops5: { [number]: number } = {}

local function recordTileTop(size: number, minX: number, minZ: number, topY: number)
	if size == COARSE_CELL then
		local cx = math.floor(minX / COARSE_CELL)
		local cz = math.floor(minZ / COARSE_CELL)
		tileTops20[(cx + 64) * 128 + (cz + 64)] = topY
	elseif size == COARSE_CELL * 0.5 then
		local cx = math.floor(minX / (COARSE_CELL * 0.5))
		local cz = math.floor(minZ / (COARSE_CELL * 0.5))
		tileTops10[(cx + 128) * 256 + (cz + 128)] = topY
	else
		local cx = math.floor(minX / MIN_SUBTILE)
		local cz = math.floor(minZ / MIN_SUBTILE)
		tileTops5[(cx + 256) * 512 + (cz + 256)] = topY
	end
end

local function pickColor(colors: { Color3 }, rng: Random): Color3
	return colors[rng:NextInteger(1, #colors)]
end

-- Builds a single anchored block. Recording tops is the caller's job (boulder
-- props intentionally do not record themselves as terrain).
local function makeBlock(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	rng: Random
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Block
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = true
	part.CanTouch = false
	part.CanQuery = true
	part.CastShadow = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	-- Slight per-block tint variation keeps large faces from looking flat.
	local tint = rng:NextNumber(-0.025, 0.025)
	part.Color = Color3.new(
		math.clamp(color.R + tint, 0, 1),
		math.clamp(color.G + tint, 0, 1),
		math.clamp(color.B + tint, 0, 1)
	)
	part.Parent = parent
	return part
end

local function surfaceMaterial(height: number, rng: Random): (Color3, Enum.Material)
	if height > 25 and rng:NextNumber() < 0.58 then
		return pickColor(ROCK_COLORS, rng), Enum.Material.Rock
	end
	if height > 16 and rng:NextNumber() < 0.25 then
		return pickColor(ROCK_COLORS, rng), Enum.Material.Slate
	end
	if height > 10 then
		return pickColor(HIGHLAND_COLORS, rng), Enum.Material.Grass
	end
	return pickColor(GRASS_COLORS, rng), Enum.Material.Grass
end

-- Emits the tile covering [minX, minX+size] x [minZ, minZ+size], subdividing
-- towards an exclusion border as needed. Returns the number of tiles emitted
-- (0 or 1, or the sum over quadrants when subdivided). Because subdivision
-- splits its parent into four exact quadrants and top-level cells partition
-- the extent, every emitted tile is disjoint in XZ from every other.
local function buildTile(
	parent: Instance,
	minX: number,
	minZ: number,
	size: number,
	groundY: number,
	exclusions: { Rect },
	rng: Random
): number
	local maxX = minX + size
	local maxZ = minZ + size
	if rectWhollyInsideExclusion(exclusions, minX, maxX, minZ, maxZ) then
		return 0
	end
	if rectIntersectsExclusion(exclusions, minX, maxX, minZ, maxZ) then
		if size <= MIN_SUBTILE then
			-- Smallest tile still crossing the border: skip it rather than
			-- raise a slab over flat gameplay ground. Its outside sliver is
			-- where the height field is already sinking to the flat, so
			-- flat ground showing there reads as the apron of the area.
			return 0
		end
		local half = size * 0.5
		return buildTile(parent, minX, minZ, half, groundY, exclusions, rng)
			+ buildTile(parent, minX + half, minZ, half, groundY, exclusions, rng)
			+ buildTile(parent, minX, minZ + half, half, groundY, exclusions, rng)
			+ buildTile(parent, minX + half, minZ + half, half, groundY, exclusions, rng)
	end

	local centerX = minX + size * 0.5
	local centerZ = minZ + size * 0.5
	local smoothedHeight, slope = smoothedHeightAt(centerX, centerZ, exclusions)
	local height = math.max(smoothedHeight, MIN_VISIBLE_HEIGHT)
	local color, material = surfaceMaterial(height, rng)
	if slope > 3.4 and rng:NextNumber() < 0.6 then
		color = pickColor(if rng:NextNumber() < 0.25 then EARTH_COLORS else ROCK_COLORS, rng)
		material = if rng:NextNumber() < 0.5 then Enum.Material.Rock else Enum.Material.Slate
	elseif slope > 1.5 then
		-- Steep grass reads darker, like the shadowed slopes in the
		-- reference, without turning the whole meadow rocky.
		color = pickColor(HIGHLAND_COLORS, rng)
	end
	local depth = height + TILE_DEPTH_BELOW_TOP
	local topY = groundY + height
	makeBlock(
		parent,
		"TerrainTile",
		Vector3.new(size, depth, size),
		CFrame.new(centerX, topY - depth * 0.5, centerZ),
		color,
		material,
		rng
	)
	recordTileTop(size, minX, minZ, topY)
	return 1
end

local function buildTiles(parent: Instance, groundY: number, exclusions: { Rect }, rng: Random): number
	local count = 0
	for gx = -EXTENT, EXTENT - COARSE_CELL, COARSE_CELL do
		for gz = -EXTENT, EXTENT - COARSE_CELL, COARSE_CELL do
			count += buildTile(parent, gx, gz, COARSE_CELL, groundY, exclusions, rng)
		end
	end
	return count
end

-- A handful of chunky boulders break up the hills the way the reference
-- screenshots do. They are props sitting on a tile, not a terrain layer: each
-- one is yaw-only (so its flat bottom stays parallel to the tile top), lifted
-- a hair clear of the tile it sits on, kept wholly inside a single tile top,
-- and kept apart from the other boulders, so no volumes interpenetrate.
local function buildBoulders(
	parent: Instance,
	groundY: number,
	exclusions: { Rect },
	rng: Random,
	surfaceAt: (x: number, z: number) -> number
): number
	local count = 0
	local attempts = 0
	local placed: { { X: number, Z: number, Radius: number } } = {}
	while count < 90 and attempts < 6000 do
		attempts += 1
		local x = rng:NextNumber(-EXTENT + 30, EXTENT - 30)
		local z = rng:NextNumber(-EXTENT + 30, EXTENT - 30)
		local size = rng:NextNumber(4.5, 10.5)
		local sizeY = size * rng:NextNumber(0.6, 1.25)
		local topY = surfaceAt(x, z)
		-- The footprint (yaw-rotated, so bounded by a circle of this radius)
		-- must lie inside one tile: the cardinal probes at that radius have
		-- to report the same top as the centre.
		local radius = size * 0.8
		local onOneTile = surfaceAt(x + radius, z) == topY
			and surfaceAt(x - radius, z) == topY
			and surfaceAt(x, z + radius) == topY
			and surfaceAt(x, z - radius) == topY
		local separated = true
		for _, other in placed do
			local dx = other.X - x
			local dz = other.Z - z
			local minDistance = other.Radius + radius + 2
			if dx * dx + dz * dz < minDistance * minDistance then
				separated = false
				break
			end
		end
		if topY - groundY > 2 and onOneTile and separated and not intersectsExclusion(exclusions, x, z, 7, 7, 4) then
			local yaw = rng:NextNumber(0, math.pi * 2)
			local part = makeBlock(
				parent,
				"Boulder",
				Vector3.new(size, sizeY, size * rng:NextNumber(0.75, 1.3)),
				CFrame.new(x, topY + sizeY * 0.5 + 0.05, z) * CFrame.Angles(0, yaw, 0),
				pickColor(ROCK_COLORS, rng),
				Enum.Material.Rock,
				rng
			)
			part.CastShadow = false
			table.insert(placed, { X = x, Z = z, Radius = radius })
			count += 1
		end
	end
	return count
end

function TerrainBuilder.build(parent: Instance, groundY: number, exclusions: { Rect }): (number, (x: number, z: number) -> number)
	local rng = Random.new(20261212)
	tileTops20 = {}
	tileTops10 = {}
	tileTops5 = {}
	local tiles = buildTiles(parent, groundY, exclusions, rng)

	-- Scenery snaps to the recorded tile top under the point, which is the
	-- highest (and only) terrain block there, so trees stand exactly on the
	-- tile they were placed over. Points with no tile (inside an exclusion or
	-- outside the extent) rest on the flat ground at groundY.
	local function surfaceAt(x: number, z: number): number
		if x < -EXTENT or x > EXTENT or z < -EXTENT or z > EXTENT then
			return groundY
		end
		-- The far rim belongs to the last tile row/column on its inclusive
		-- edge; nudge those exact-boundary points into it.
		local qx = if x == EXTENT then EXTENT - 0.001 else x
		local qz = if z == EXTENT then EXTENT - 0.001 else z
		local cx20 = math.floor(qx / COARSE_CELL)
		local cz20 = math.floor(qz / COARSE_CELL)
		local top20 = tileTops20[(cx20 + 64) * 128 + (cz20 + 64)]
		if top20 ~= nil then
			return top20
		end
		local cx10 = math.floor(qx / (COARSE_CELL * 0.5))
		local cz10 = math.floor(qz / (COARSE_CELL * 0.5))
		local top10 = tileTops10[(cx10 + 128) * 256 + (cz10 + 128)]
		if top10 ~= nil then
			return top10
		end
		local cx5 = math.floor(qx / MIN_SUBTILE)
		local cz5 = math.floor(qz / MIN_SUBTILE)
		return tileTops5[(cx5 + 256) * 512 + (cz5 + 256)] or groundY
	end

	local boulders = buildBoulders(parent, groundY, exclusions, rng, surfaceAt)

	print(`[SaltpineCove][Terrain] tiles={tiles} boulders={boulders} blocks={tiles + boulders}`)
	return tiles + boulders, surfaceAt
end

return TerrainBuilder
