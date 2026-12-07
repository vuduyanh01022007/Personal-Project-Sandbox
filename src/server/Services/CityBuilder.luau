--!strict
-- Procedural skyline. The world is built at runtime from a fixed seed so every
-- server is identical and the place file stays small. The city is deliberately
-- laid out as a grid with a clear central plaza and a few tall landmarks, which
-- gives flight a readable horizon and somewhere to aim.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TreeModels = require(Shared:WaitForChild("Models"):WaitForChild("TreeModels"))

local CityBuilder = {}

local BLOCK = 96
local STREET = 34
local CELL = BLOCK + STREET
local GRID = 4 -- cells from the centre in each direction
local SEED = 20261207

local PALETTE = {
	Color3.fromRGB(214, 214, 206),
	Color3.fromRGB(188, 192, 198),
	Color3.fromRGB(160, 168, 178),
	Color3.fromRGB(196, 184, 168),
	Color3.fromRGB(142, 150, 160),
	Color3.fromRGB(178, 170, 158),
	Color3.fromRGB(120, 132, 146),
}

local GLASS = {
	Color3.fromRGB(96, 140, 168),
	Color3.fromRGB(84, 118, 146),
	Color3.fromRGB(112, 158, 176),
	Color3.fromRGB(72, 104, 126),
}

local function makePart(parent: Instance, props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = parent
	return part
end

local function buildBaseplate(parent: Instance)
	local ground = makePart(parent, {
		Name = "Ground",
		Size = Vector3.new(GRID * 2 * CELL + CELL, 2, GRID * 2 * CELL + CELL),
		Position = Vector3.new(0, -1, 0),
		Material = Enum.Material.Asphalt,
		Color = Color3.fromRGB(58, 60, 64),
	})
	ground:SetAttribute("Destructible", false)
end

local function buildSidewalk(parent: Instance, centre: Vector3, width: number, depth: number)
	local pad = makePart(parent, {
		Name = "Sidewalk",
		Size = Vector3.new(width, 1.2, depth),
		Position = centre + Vector3.new(0, 0.6, 0),
		Material = Enum.Material.Concrete,
		Color = Color3.fromRGB(146, 146, 142),
	})
	pad:SetAttribute("Destructible", false)
end

-- One tower: a stack of setback floors plus a lit crown. Setbacks make the
-- silhouette read from the air and give the eye a sense of scale.
local function buildTower(
	parent: Instance,
	centre: Vector3,
	footprint: Vector2,
	height: number,
	rng: Random
)
	local model = Instance.new("Model")
	model.Name = "Tower"

	local floors = math.clamp(math.floor(height / 26), 3, 14)
	local currentFootprint = footprint
	local y = 0
	local bodyColor = PALETTE[rng:NextInteger(1, #PALETTE)]
	local glassColor = GLASS[rng:NextInteger(1, #GLASS)]

	for floor = 1, floors do
		local floorHeight = height / floors
		local width = currentFootprint.X
		local depth = currentFootprint.Y

		local body = makePart(model, {
			Name = "Floor",
			Size = Vector3.new(width, floorHeight, depth),
			Position = centre + Vector3.new(0, y + floorHeight / 2, 0),
			Material = Enum.Material.Concrete,
			Color = bodyColor,
		})
		body:SetAttribute("Destructible", true)
		body:SetAttribute("StructureKind", "Floor")

		-- Window band: a slightly inset glass slab on every side of the floor.
		local band = makePart(model, {
			Name = "Glass",
			Size = Vector3.new(width + 0.6, floorHeight * 0.62, depth + 0.6),
			Position = centre + Vector3.new(0, y + floorHeight * 0.55, 0),
			Material = Enum.Material.Glass,
			Color = glassColor,
			Transparency = 0.18,
			Reflectance = 0.18,
			CanCollide = false,
		})
		band:SetAttribute("Destructible", true)
		band:SetAttribute("StructureKind", "Glass")

		y += floorHeight

		-- Every other floor pulls in a little, which reads as a setback tower.
		if floor % 2 == 0 and floor < floors - 1 then
			currentFootprint = Vector2.new(
				math.max(currentFootprint.X - rng:NextNumber(2, 6), footprint.X * 0.55),
				math.max(currentFootprint.Y - rng:NextNumber(2, 6), footprint.Y * 0.55)
			)
		end
	end

	local crownHeight = rng:NextNumber(6, 16)
	local crown = makePart(model, {
		Name = "Crown",
		Size = Vector3.new(currentFootprint.X * 0.6, crownHeight, currentFootprint.Y * 0.6),
		Position = centre + Vector3.new(0, y + crownHeight / 2, 0),
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(120, 124, 132),
	})
	crown:SetAttribute("Destructible", true)
	crown:SetAttribute("StructureKind", "Crown")

	local beacon = makePart(model, {
		Name = "Beacon",
		Size = Vector3.new(1.6, 1.6, 1.6),
		Position = centre + Vector3.new(0, y + crownHeight + 1, 0),
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 96, 84),
		Shape = Enum.PartType.Ball,
		CanCollide = false,
	})
	beacon:SetAttribute("Destructible", false)

	model:SetAttribute("Height", y + crownHeight)
	model.Parent = parent
	return model
end

local function buildLandmark(parent: Instance)
	local model = Instance.new("Model")
	model.Name = "Landmark"

	local base = makePart(model, {
		Name = "Base",
		Size = Vector3.new(58, 8, 58),
		Position = Vector3.new(0, 4, -CELL * 2),
		Material = Enum.Material.Marble,
		Color = Color3.fromRGB(226, 224, 216),
	})
	base:SetAttribute("Destructible", true)

	local shaft = makePart(model, {
		Name = "Shaft",
		Size = Vector3.new(20, 210, 20),
		Position = Vector3.new(0, 113, -CELL * 2),
		Material = Enum.Material.Marble,
		Color = Color3.fromRGB(238, 236, 228),
	})
	shaft:SetAttribute("Destructible", true)
	shaft:SetAttribute("StructureKind", "Shaft")

	local collar = makePart(model, {
		Name = "Collar",
		Size = Vector3.new(30, 5, 30),
		Position = Vector3.new(0, 214, -CELL * 2),
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(198, 168, 96),
	})
	collar:SetAttribute("Destructible", true)

	local spire = makePart(model, {
		Name = "Spire",
		Size = Vector3.new(6, 44, 6),
		Position = Vector3.new(0, 238, -CELL * 2),
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(214, 184, 108),
	})
	spire:SetAttribute("Destructible", true)

	local halo = Instance.new("PointLight")
	halo.Color = Color3.fromRGB(255, 224, 150)
	halo.Range = 90
	halo.Brightness = 1.4
	halo.Parent = collar

	model.Parent = parent
	return model
end

local function scatterTrees(parent: Instance, rng: Random)
	local treeFolder = Instance.new("Folder")
	treeFolder.Name = "Trees"
	treeFolder.Parent = parent

	for gx = -GRID, GRID do
		for gz = -GRID, GRID do
			if gx == 0 and gz == 0 then
				continue
			end
			-- Plant a couple of street trees on the sidewalk corners.
			for _ = 1, 2 do
				local offsetX = rng:NextNumber(-BLOCK * 0.42, BLOCK * 0.42)
				local offsetZ = rng:NextNumber(-BLOCK * 0.42, BLOCK * 0.42)
				if math.abs(offsetX) < 12 and math.abs(offsetZ) < 12 then
					continue
				end
				local base = Vector3.new(gx * CELL + offsetX, 1.2, gz * CELL + offsetZ)
				TreeModels.spawn(treeFolder, base, rng, if rng:NextNumber() < 0.5 then "broadleaf" else "pine")
			end
		end
	end
end

function CityBuilder.build(parent: Instance)
	local root = Instance.new("Folder")
	root.Name = "Skyline"
	root.Parent = parent

	local rng = Random.new(SEED)
	local cityFolder = Instance.new("Folder")
	cityFolder.Name = "City"
	cityFolder.Parent = root

	buildBaseplate(cityFolder)

	for gx = -GRID, GRID do
		for gz = -GRID, GRID do
			local centre = Vector3.new(gx * CELL, 0, gz * CELL)
			local isPlaza = gx == 0 and gz == 0

			buildSidewalk(cityFolder, centre, BLOCK + 10, BLOCK + 10)

			if isPlaza then
				-- Leave the spawn plaza open so the player can take off cleanly.
				continue
			end

			-- A cell holds one to four towers around a small courtyard.
			local slots = rng:NextInteger(1, 4)
			if slots == 1 then
				local footprint = Vector2.new(rng:NextNumber(34, 58), rng:NextNumber(34, 58))
				local height = rng:NextNumber(70, 260)
				buildTower(cityFolder, centre, footprint, height, rng)
			else
				for sx = -1, 1, 2 do
					for sz = -1, 1, 2 do
						if rng:NextNumber() < 0.28 then
							continue
						end
						local footprint = Vector2.new(rng:NextNumber(18, 30), rng:NextNumber(18, 30))
						local height = rng:NextNumber(45, 190)
						local spot = centre + Vector3.new(sx * BLOCK * 0.26, 0, sz * BLOCK * 0.26)
						buildTower(cityFolder, spot, footprint, height, rng)
					end
				end
			end
		end
	end

	buildLandmark(cityFolder)
	scatterTrees(cityFolder, rng)

	return root
end

return CityBuilder
