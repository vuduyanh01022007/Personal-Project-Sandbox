--!strict
-- Deterministic shelter grid math shared by the client preview and server
-- validation. Cell indices are centered on the pad: for a 16-cell pad, valid
-- X/Z indices are -8..7. Each cell is GRID_SIZE studs.

local GridMath = {}

GridMath.GRID_SIZE = 3

function GridMath.normalizeRotation(rotationSteps: number): number
	local steps = math.floor(rotationSteps) % 4
	if steps < 0 then
		steps += 4
	end
	return steps
end

function GridMath.getRotatedFootprint(footprint: Vector2, rotationSteps: number): Vector2
	local steps = GridMath.normalizeRotation(rotationSteps)
	if steps % 2 == 1 then
		return Vector2.new(footprint.Y, footprint.X)
	end
	return footprint
end

function GridMath.WorldToGrid(originCFrame: CFrame, worldPos: Vector3): (number, number)
	local localPos = originCFrame:PointToObjectSpace(worldPos)
	local gridX = math.floor(localPos.X / GridMath.GRID_SIZE)
	local gridZ = math.floor(localPos.Z / GridMath.GRID_SIZE)
	return gridX, gridZ
end

function GridMath.GridToWorld(
	originCFrame: CFrame,
	gridX: number,
	gridZ: number,
	footprint: Vector2,
	rotationSteps: number
): CFrame
	local steps = GridMath.normalizeRotation(rotationSteps)
	local rotated = GridMath.getRotatedFootprint(footprint, steps)
	local centerX = (gridX + rotated.X * 0.5) * GridMath.GRID_SIZE
	local centerZ = (gridZ + rotated.Y * 0.5) * GridMath.GRID_SIZE
	-- Positive steps rotate clockwise when viewed from above.
	return originCFrame * CFrame.new(centerX, 0, centerZ) * CFrame.Angles(0, -steps * math.pi / 2, 0)
end

function GridMath.GetOccupiedCells(
	gridX: number,
	gridZ: number,
	footprint: Vector2,
	rotationSteps: number
): { string }
	local rotated = GridMath.getRotatedFootprint(footprint, rotationSteps)
	local width = math.max(1, math.floor(rotated.X))
	local depth = math.max(1, math.floor(rotated.Y))
	local cells: { string } = {}

	for x = 0, width - 1 do
		for z = 0, depth - 1 do
			table.insert(cells, `{gridX + x},{gridZ + z}`)
		end
	end

	return cells
end

local function parseCell(key: string): (number?, number?)
	local xText, zText = string.match(key, "^(-?%d+),(-?%d+)$")
	if not xText or not zText then
		return nil, nil
	end
	return tonumber(xText), tonumber(zText)
end

function GridMath.IsWithinBounds(cells: { string }, maxHalfX: number, maxHalfZ: number): boolean
	for _, cell in cells do
		local x, z = parseCell(cell)
		if not x or not z then
			return false
		end
		if x < -maxHalfX or x >= maxHalfX or z < -maxHalfZ or z >= maxHalfZ then
			return false
		end
	end
	return true
end

-- Bounds are cell indices on the shared lattice: min inclusive, max exclusive
-- (so cells -2..1 are described by minX=-2, maxX=2). Used for the interior
-- build region inside a shelter, whose rectangle is not centred on the pad.
function GridMath.IsWithinRegion(
	cells: { string },
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number
): boolean
	if #cells == 0 then
		return false
	end
	for _, cell in cells do
		local x, z = parseCell(cell)
		if x == nil or z == nil or x < minX or x >= maxX or z < minZ or z >= maxZ then
			return false
		end
	end
	return true
end

function GridMath.HasOverlap(newCells: { string }, existingOccupiedMap: { [string]: string }): boolean
	for _, cell in newCells do
		if existingOccupiedMap[cell] then
			return true
		end
	end
	return false
end

return GridMath
