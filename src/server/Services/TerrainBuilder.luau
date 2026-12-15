--!strict
-- Procedural block landscape.
--
-- The playable homestead, market, trails, mountain, and coast stay flat. Around
-- them the meadow is built from randomly sized blocky hills so the map reads as
-- layered terrain instead of one flat baseplate. A distance-based falloff makes
-- the flat zones rise gently into the hills, and small detail cubes soften the
-- seams between them. Cell heights are low-pass averaged with neighbouring
-- cells and per-block offsets are small, so adjacent chunks step gently while
-- the blocky character remains.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WorldLayout = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("WorldLayout")
)

local TerrainBuilder = {}

type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }

local EXTENT = WorldLayout.TerrainExtent
local COARSE_CELL = 20
-- Wider sink/blend bands: peak slope in those bands scales with 1/band width,
-- so widening them directly lowers cell-to-cell steps at flat-zone edges and
-- at the map rim without flattening the mainland itself.
local EDGE_SINK = 150
local TRANSITION_BLEND = 160
local MIN_VISIBLE_HEIGHT = 0.12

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

-- Height used for both the block tops and every piece of scattered scenery.
local function heightAt(x: number, z: number, exclusions: { Rect }): number
	local blend = flatness(x, z, exclusions)
	local height = rawHeight(x, z) * blend + blend * 0.9
	-- Sink the outer band so the world edge rolls away instead of ending in a
	-- square cliff. A wide band avoids a wall of giant steps at the rim.
	local edge = smoothstep((EXTENT - math.max(math.abs(x), math.abs(z))) / EDGE_SINK)
	return height * edge
end

-- Actual block tops recorded per coarse cell. Scenery snaps to these instead
-- of re-sampling the smooth height field, which drifted from the cubes.
local cellTops: { [string]: number } = {}
type TopRect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number, Top: number }
local topRects: { TopRect } = {}

local function cellKey(x: number, z: number): string
	local cx = math.floor(x / COARSE_CELL)
	local cz = math.floor(z / COARSE_CELL)
	return `{cx},{cz}`
end

local function _cellTopAt(x: number, z: number): number?
	return cellTops[cellKey(x, z)]
end

local function stackedFrom(map: { [string]: number }, x: number, z: number): number?
	local cx = math.floor(x / COARSE_CELL)
	local cz = math.floor(z / COARSE_CELL)
	local best: number? = nil
	for ox = -1, 1 do
		for oz = -1, 1 do
			local top = map[`{cx + ox},{cz + oz}`]
			if top and (best == nil or top > best) then
				best = top
			end
		end
	end
	return best
end

-- Highest top among the cell and its neighbours. A ragged block can overlap
-- into the next cell, so the 3x3 window is what a point actually rests on.
local function stackedTopAt(x: number, z: number): number?
	return stackedFrom(cellTops, x, z)
end

-- Exact highest block top under a point. Scenery uses this so its base matches
-- the cube it stands on rather than an approximate grid cell.
local function topAtPoint(x: number, z: number): number?
	local best: number? = nil
	for _, rect in topRects do
		if x >= rect.MinX and x <= rect.MaxX and z >= rect.MinZ and z <= rect.MaxZ then
			if best == nil or rect.Top > best then
				best = rect.Top
			end
		end
	end
	return best
end

local function recordTop(
	into: { [string]: number },
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	top: number
)
	local fromX = math.floor(minX / COARSE_CELL)
	local toX = math.floor((maxX - 0.001) / COARSE_CELL)
	local fromZ = math.floor(minZ / COARSE_CELL)
	local toZ = math.floor((maxZ - 0.001) / COARSE_CELL)
	for cx = fromX, toX do
		for cz = fromZ, toZ do
			local key = `{cx},{cz}`
			local existing = into[key]
			if existing == nil or top > existing then
				into[key] = top
			end
		end
	end
end



local function pickColor(colors: { Color3 }, rng: Random): Color3
	return colors[rng:NextInteger(1, #colors)]
end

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
	table.insert(topRects, {
		MinX = part.CFrame.X - part.Size.X * 0.5,
		MaxX = part.CFrame.X + part.Size.X * 0.5,
		MinZ = part.CFrame.Z - part.Size.Z * 0.5,
		MaxZ = part.CFrame.Z + part.Size.Z * 0.5,
		Top = part.CFrame.Y + part.Size.Y * 0.5,
	})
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

local function buildCoarse(parent: Instance, groundY: number, exclusions: { Rect }, rng: Random): number
	local count = 0
	local halfExtent = EXTENT

	for gx = -halfExtent, halfExtent - 1, COARSE_CELL do
		for gz = -halfExtent, halfExtent - 1, COARSE_CELL do
			local centerX = gx + COARSE_CELL * 0.5
			local centerZ = gz + COARSE_CELL * 0.5
			-- Sample the footprint too; using the centre alone leaves a tall
			-- cube face hanging over the flat zones. Blend the footprint mean
			-- with its minimum (the mean lowers chunk-to-chunk variance while
			-- keeping part of the minimum guards the downhill/flat-zone edge),
			-- then low-pass against neighbouring cell centres so adjacent
			-- chunk tops stay close where the fine field wiggles.
			local centreHeight = heightAt(centerX, centerZ, exclusions)
			local westHeight = heightAt(centerX - COARSE_CELL * 0.5, centerZ, exclusions)
			local eastHeight = heightAt(centerX + COARSE_CELL * 0.5, centerZ, exclusions)
			local northHeight = heightAt(centerX, centerZ - COARSE_CELL * 0.5, exclusions)
			local southHeight = heightAt(centerX, centerZ + COARSE_CELL * 0.5, exclusions)
			local footprintMin = math.min(centreHeight, westHeight, eastHeight, northHeight, southHeight)
			local footprintMean = (centreHeight + westHeight + eastHeight + northHeight + southHeight) / 5
			local footprintHeight = footprintMean * 0.65 + footprintMin * 0.35
			local neighbourMean = (
				centreHeight
				+ heightAt(centerX - COARSE_CELL, centerZ, exclusions)
				+ heightAt(centerX + COARSE_CELL, centerZ, exclusions)
				+ heightAt(centerX, centerZ - COARSE_CELL, exclusions)
				+ heightAt(centerX, centerZ + COARSE_CELL, exclusions)
			) / 5
			local height = (footprintHeight + neighbourMean) * 0.5
			if height >= MIN_VISIBLE_HEIGHT then
				-- A continuous 16-stud bed closes the ragged tops so gaps can
				-- never expose the baseplate as a shaft.
				if not intersectsExclusion(exclusions, centerX, centerZ, COARSE_CELL * 0.5 + 0.3, COARSE_CELL * 0.5 + 0.3, 0.5) then
					local bedTop = groundY + height
					local bedDepth = height + 14
					makeBlock(
						parent,
						"TerrainBed",
						Vector3.new(COARSE_CELL + 0.6, bedDepth, COARSE_CELL + 0.6),
						CFrame.new(centerX, bedTop - bedDepth * 0.5, centerZ),
						pickColor(HIGHLAND_COLORS, rng),
						Enum.Material.Grass,
						rng
					)
					recordTop(
						cellTops,
						centerX - COARSE_CELL * 0.5,
						centerX + COARSE_CELL * 0.5,
						centerZ - COARSE_CELL * 0.5,
						centerZ + COARSE_CELL * 0.5,
						height
					)
					count += 1
				end

				-- Modest jitter/size variation so tops do not read as identical
				-- terraces, kept small enough that neighbouring chunks do not
				-- step by several studs from randomness alone.
				local jitterX = rng:NextNumber(-1.5, 1.5)
				local jitterZ = rng:NextNumber(-1.5, 1.5)
				local width = rng:NextNumber(19, 24)
				local depth = rng:NextNumber(19, 24)
				local raggedHeight = math.max(MIN_VISIBLE_HEIGHT, height + rng:NextNumber(-0.45, 0.65))
				local x = centerX + jitterX
				local z = centerZ + jitterZ
				if not intersectsExclusion(exclusions, x, z, width * 0.5, depth * 0.5, 3) then
					local slope = math.max(
						math.abs(heightAt(x + 8, z, exclusions) - height),
						math.abs(heightAt(x - 8, z, exclusions) - height),
						math.abs(heightAt(x, z + 8, exclusions) - height),
						math.abs(heightAt(x, z - 8, exclusions) - height)
					)
					local color, material = surfaceMaterial(raggedHeight, rng)
					if slope > 3.4 and rng:NextNumber() < 0.6 then
						color = pickColor(if rng:NextNumber() < 0.25 then EARTH_COLORS else ROCK_COLORS, rng)
						material = if rng:NextNumber() < 0.5 then Enum.Material.Rock else Enum.Material.Slate
					elseif slope > 1.5 then
						-- Steep grass reads darker, like the shadowed slopes in the
						-- reference, without turning the whole meadow rocky.
						color = pickColor(HIGHLAND_COLORS, rng)
					end
					local baseDepth = raggedHeight + 14
					local topY = groundY + raggedHeight
					local size = Vector3.new(width, baseDepth, depth)
					local cframe = CFrame.new(x, topY - baseDepth * 0.5, z)
					makeBlock(parent, "TerrainBlock", size, cframe, color, material, rng)
					recordTop(
						cellTops,
						x - width * 0.5,
						x + width * 0.5,
						z - depth * 0.5,
						z + depth * 0.5,
						raggedHeight
					)
					count += 1
				end
			end
		end
	end

	return count
end

local function buildDetails(parent: Instance, groundY: number, exclusions: { Rect }, rng: Random): number
	local count = 0
	local halfExtent = EXTENT

	for gx = -halfExtent, halfExtent - 1, COARSE_CELL do
		for gz = -halfExtent, halfExtent - 1, COARSE_CELL do
			local centerX = gx + COARSE_CELL * 0.5
			local centerZ = gz + COARSE_CELL * 0.5
			local height = heightAt(centerX, centerZ, exclusions)
			if height >= MIN_VISIBLE_HEIGHT then
				local rolls = rng:NextInteger(2, 4)
				for _ = 1, rolls do
					-- More detail near the transition, where the eye reads the seam.
					local nearFlat = flatness(centerX, centerZ, exclusions) < 0.85
					if nearFlat or rng:NextNumber() < 0.35 then
						local sizeX = rng:NextNumber(4.5, 11)
						local sizeZ = rng:NextNumber(4.5, 11)
						local offsetX = centerX + rng:NextNumber(-COARSE_CELL * 0.42, COARSE_CELL * 0.42)
						local offsetZ = centerZ + rng:NextNumber(-COARSE_CELL * 0.42, COARSE_CELL * 0.42)
						local lift = rng:NextNumber(0.15, 0.75)
						-- Layer on the recorded cube top, not the smooth field, so
						-- details are visible instead of buried inside the coarse
						-- block above them.
						local baseHeight = stackedTopAt(offsetX, offsetZ)
						local color, material
						if baseHeight and baseHeight > 12 and rng:NextNumber() < 0.3 then
							color = pickColor(ROCK_COLORS, rng)
							material = Enum.Material.Rock
						else
							color = pickColor(if baseHeight and baseHeight > 10 then HIGHLAND_COLORS else GRASS_COLORS, rng)
							material = Enum.Material.Grass
						end
						if
							baseHeight
							and not intersectsExclusion(exclusions, offsetX, offsetZ, sizeX * 0.5, sizeZ * 0.5, 1.5)
						then
							local topY = groundY + baseHeight + lift
							local baseDepth = math.min(baseHeight + lift + 8, 44)
							local part = makeBlock(
								parent,
								"TerrainDetail",
								Vector3.new(sizeX, baseDepth, sizeZ),
								CFrame.new(offsetX, topY - baseDepth * 0.5, offsetZ),
								color,
								material,
								rng
							)
							part.CastShadow = false
							part.CanQuery = false
							count += 1
						end
					end
				end
			end
		end
	end

	return count
end

-- Low, small blocks along the edge of every flat gameplay area. Coarse cells
-- that touch an exclusion are skipped, which would otherwise leave a visible
-- wall between the meadow and the first hills. This band steps the ground up
-- gradually instead.
local function buildTransitionRim(parent: Instance, groundY: number, exclusions: { Rect }, rng: Random): number
	local count = 0
	local step = 8
	for gx = -EXTENT, EXTENT - step, step do
		for gz = -EXTENT, EXTENT - step, step do
			local x = gx + step * 0.5
			local z = gz + step * 0.5
			local nearest = edgeDistance(x, z, exclusions)
			if nearest > 0.5 and nearest <= 20 then
				local sizeX = rng:NextNumber(9, 12)
				local sizeZ = rng:NextNumber(9, 12)
				if not intersectsExclusion(exclusions, x, z, sizeX * 0.5, sizeZ * 0.5, 0.5) then
					local height = heightAt(x, z, exclusions)
					-- Monotonic ramp plus a tiny epsilon keeps overlapping steps
					-- from sharing a coplanar top. The first step stays low
					-- (~0.22) and rises outward to ~0.77 at 20 studs, meeting
					-- the coarse blocks, so leaving a gameplay area feels like
					-- a gentle slope instead of a lip then a dip. (The previous
					-- ramp ran the other way: ~2.4 at the edge falling outward.)
					local ramp = smoothstep(nearest / 20) * 0.55
					local top = groundY + math.max(0.22 + ramp, height * 0.9) + rng:NextNumber(0, 0.05)
					local depth = math.min(7 + height, 20)
					local color = pickColor(if height > 8 then HIGHLAND_COLORS else GRASS_COLORS, rng)
					local part = makeBlock(
						parent,
						"TerrainStep",
						Vector3.new(sizeX, depth, sizeZ),
						CFrame.new(x, top - depth * 0.5, z),
						color,
						Enum.Material.Grass,
						rng
					)
					part.CastShadow = false
					recordTop(
						cellTops,
						x - sizeX * 0.5,
						x + sizeX * 0.5,
						z - sizeZ * 0.5,
						z + sizeZ * 0.5,
						top - groundY
					)
					count += 1
				end
			end
		end
	end
	return count
end

-- A handful of chunky boulders break up the hills the way the reference
-- screenshots do. They sit outside gameplay zones and never block a trail.
local function buildBoulders(parent: Instance, groundY: number, exclusions: { Rect }, rng: Random): number
	local count = 0
	local attempts = 0
	while count < 90 and attempts < 1200 do
		attempts += 1
		local x = rng:NextNumber(-EXTENT + 30, EXTENT - 30)
		local z = rng:NextNumber(-EXTENT + 30, EXTENT - 30)
		local height = stackedTopAt(x, z)
		if height and height > 2 and not intersectsExclusion(exclusions, x, z, 7, 7, 4) then
			local size = rng:NextNumber(4.5, 10.5)
			local sizeY = size * rng:NextNumber(0.6, 1.25)
			local color = pickColor(ROCK_COLORS, rng)
			local yaw = rng:NextNumber(0, math.pi * 2)
			local part = makeBlock(
				parent,
				"Boulder",
				Vector3.new(size, sizeY, size * rng:NextNumber(0.75, 1.3)),
				CFrame.new(x, groundY + height + sizeY * 0.24, z) * CFrame.Angles(0, yaw, rng:NextNumber(-0.08, 0.08)),
				color,
				Enum.Material.Rock,
				rng
			)
			part.CastShadow = false
			count += 1
		end
	end
	return count
end

function TerrainBuilder.build(parent: Instance, groundY: number, exclusions: { Rect }): (number, (x: number, z: number) -> number)
	local rng = Random.new(20261212)
	cellTops = {}
	topRects = {}
	local coarse = buildCoarse(parent, groundY, exclusions, rng)
	local steps = buildTransitionRim(parent, groundY, exclusions, rng)
	local details = buildDetails(parent, groundY, exclusions, rng)
	local boulders = buildBoulders(parent, groundY, exclusions, rng)

	-- Scenery snaps to the recorded cube top in its cell, so trees stand on the
	-- blocks rather than floating over or sinking into the height field.
	local function surfaceAt(x: number, z: number): number
		return topAtPoint(x, z) or groundY
	end

	print(
		`[SaltpineCove][Terrain] coarse={coarse} steps={steps} details={details} boulders={boulders} blocks={coarse + steps + details + boulders}`
	)
	return coarse + steps + details + boulders, surfaceAt
end

return TerrainBuilder
