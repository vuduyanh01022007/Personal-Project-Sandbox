--!strict
-- Shared low-poly tree library used by the world scenery and the exploration
-- biomes. Every builder takes a base position already sitting on the ground and
-- builds a self-contained Model, so callers only need to choose a spot and a
-- kind. Trunks are solid; leaves, fronds, and small branches are decorative.

local TreeModels = {}

export type TreeKind =
	"broadleaf"
	| "wide"
	| "tall"
	| "pine"
	| "palm"
	| "birch"
	| "cherry"
	| "maple"
	| "dead"
	| "bush"
	| "fern"

type Palette = { Color3 }

local BARK = Color3.fromRGB(101, 76, 54)
local BARK_DARK = Color3.fromRGB(74, 55, 39)
local BARK_PALE = Color3.fromRGB(223, 214, 196)
local BARK_GREY = Color3.fromRGB(118, 110, 98)

local LEAF_PALETTES: { Palette } = {
	{ Color3.fromRGB(43, 86, 52), Color3.fromRGB(57, 105, 62), Color3.fromRGB(74, 120, 70) },
	{ Color3.fromRGB(51, 96, 58), Color3.fromRGB(69, 118, 68), Color3.fromRGB(86, 136, 82) },
	{ Color3.fromRGB(40, 78, 49), Color3.fromRGB(56, 98, 60), Color3.fromRGB(70, 112, 66) },
	{ Color3.fromRGB(62, 108, 64), Color3.fromRGB(84, 130, 76), Color3.fromRGB(100, 148, 90) },
}
local PINE_PALETTES: { Palette } = {
	{ Color3.fromRGB(35, 72, 46), Color3.fromRGB(48, 88, 54), Color3.fromRGB(62, 104, 60) },
	{ Color3.fromRGB(41, 80, 51), Color3.fromRGB(56, 98, 58), Color3.fromRGB(72, 116, 66) },
	{ Color3.fromRGB(30, 64, 42), Color3.fromRGB(43, 80, 48), Color3.fromRGB(56, 92, 54) },
}
local PALM_LEAF = {
	Color3.fromRGB(46, 94, 58),
	Color3.fromRGB(58, 108, 62),
	Color3.fromRGB(70, 122, 68),
}
local PALM_TRUNK = {
	Color3.fromRGB(140, 106, 72),
	Color3.fromRGB(123, 92, 62),
	Color3.fromRGB(155, 120, 84),
}
local CHERRY_PALETTES: { Palette } = {
	{ Color3.fromRGB(226, 150, 178), Color3.fromRGB(238, 178, 198), Color3.fromRGB(246, 200, 214) },
	{ Color3.fromRGB(212, 132, 164), Color3.fromRGB(228, 160, 184), Color3.fromRGB(240, 190, 206) },
	{ Color3.fromRGB(238, 172, 196), Color3.fromRGB(248, 196, 214), Color3.fromRGB(255, 216, 226) },
}
local MAPLE_PALETTES: { Palette } = {
	{ Color3.fromRGB(196, 120, 48), Color3.fromRGB(216, 146, 58), Color3.fromRGB(232, 174, 74) },
	{ Color3.fromRGB(174, 88, 48), Color3.fromRGB(204, 118, 58), Color3.fromRGB(224, 146, 70) },
	{ Color3.fromRGB(210, 140, 60), Color3.fromRGB(230, 166, 72), Color3.fromRGB(244, 192, 92) },
}
local BIRCH_PALETTES: { Palette } = {
	{ Color3.fromRGB(112, 150, 82), Color3.fromRGB(132, 168, 96), Color3.fromRGB(152, 184, 112) },
	{ Color3.fromRGB(122, 158, 92), Color3.fromRGB(142, 176, 108), Color3.fromRGB(162, 192, 124) },
}

local function addPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
	canCollide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Material = material
	part.Color = color
	part.CanCollide = canCollide == true
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

local function addSphere(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	-- A Ball part is always uniform, so a flattened canopy renders smaller with
	-- gaps. A Sphere SpecialMesh on a Block keeps the designed non-uniform size.
	local part = addPart(parent, name, size, cframe, color, material, nil, canCollide)
	local mesh = Instance.new("SpecialMesh")
	mesh.Name = "StretchSphere"
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

local function addTrunk(
	parent: Instance,
	base: Vector3,
	height: number,
	radius: number,
	color: Color3,
	lean: number?
): Part
	local cframe = CFrame.new(base + Vector3.new(0, height * 0.5, 0))
	if lean and math.abs(lean) > 0.001 then
		cframe = cframe * CFrame.Angles(0, 0, lean)
	end
	return addPart(
		parent,
		"Trunk",
		Vector3.new(height, radius * 2, radius * 2),
		cframe * CFrame.Angles(0, 0, math.rad(90)),
		color,
		Enum.Material.Wood,
		Enum.PartType.Cylinder,
		true
	)
end

local function addBranch(
	parent: Instance,
	from: Vector3,
	to: Vector3,
	thickness: number,
	color: Color3
): Part
	local delta = to - from
	local length = delta.Magnitude
	if length < 0.01 then
		return addPart(parent, "Branch", Vector3.one * thickness, CFrame.new(from), color, Enum.Material.Wood)
	end
	return addPart(
		parent,
		"Branch",
		Vector3.new(thickness, thickness, length),
		CFrame.lookAt(from + delta * 0.5, to),
		color,
		Enum.Material.Wood
	)
end

local function pickPalette(palettes: { Palette }, rng: Random): Palette
	return palettes[rng:NextInteger(1, #palettes)]
end

local function scaleFrom(rng: Random, minScale: number, maxScale: number): number
	return rng:NextNumber(minScale, maxScale)
end

local function buildBroadleaf(
	parent: Instance,
	base: Vector3,
	rng: Random,
	kind: TreeKind,
	palette: Palette
)
	local model = Instance.new("Model")
	model.Name = `Tree_{kind}`
	local scale = scaleFrom(rng, 0.86, 1.22)
	local tall = kind == "tall"
	local wide = kind == "wide"
	local height = (if tall then 16 else if wide then 11 else 13) * scale
	local trunkHeight = height * (if tall then 0.52 else 0.44)
	local trunkRadius = (if wide then 1.55 else 1.15) * scale
	local lean = rng:NextNumber(-0.05, 0.05)

	addTrunk(model, base, trunkHeight, trunkRadius, if kind == "cherry" then BARK_DARK else BARK, lean)

	-- A couple of exposed branches give the silhouette character.
	local branchY = base.Y + trunkHeight * 0.82
	addBranch(
		model,
		Vector3.new(base.X, branchY, base.Z),
		Vector3.new(base.X + rng:NextNumber(2.5, 4.8) * scale, branchY + rng:NextNumber(2.2, 4.2), base.Z + rng:NextNumber(-2.4, 2.4)),
		rng:NextNumber(0.4, 0.7),
		BARK_DARK
	)
	addBranch(
		model,
		Vector3.new(base.X, branchY - 0.8, base.Z),
		Vector3.new(base.X - rng:NextNumber(2.2, 4.2) * scale, branchY + rng:NextNumber(1.8, 3.6), base.Z + rng:NextNumber(-2.2, 2.2)),
		rng:NextNumber(0.35, 0.6),
		BARK_DARK
	)

	local canopyY = base.Y + trunkHeight + 2.1 * scale
	local clusterCount = rng:NextInteger(6, 9)
	local spread = (if wide then 4.6 else 3.4) * scale
	for index = 1, clusterCount do
		local angle = (index / clusterCount) * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		local ring = if index == 1 then 0 else rng:NextNumber(0.8, spread)
		local size = rng:NextNumber(4.0, 6.6) * scale * (if tall then 1.04 else 1)
		addSphere(
			model,
			"Canopy",
			Vector3.new(size, size * rng:NextNumber(0.72, 0.94), size),
			CFrame.new(
				base.X + math.cos(angle) * ring,
				canopyY + rng:NextNumber(-1.4, 2.2) * scale,
				base.Z + math.sin(angle) * ring
			) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
			palette[rng:NextInteger(1, #palette)],
			Enum.Material.LeafyGrass
		)
	end

	-- Crown cap so the top reads as one rounded mass.
	local crownSize = rng:NextNumber(4.2, 6.2) * scale
	addSphere(
		model,
		"Crown",
		Vector3.new(crownSize, crownSize * 0.8, crownSize),
		CFrame.new(base.X, canopyY + 2.4 * scale, base.Z),
		palette[1],
		Enum.Material.LeafyGrass
	)

	model.Parent = parent
	return model
end

local function buildPine(parent: Instance, base: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Tree_pine"
	local scale = scaleFrom(rng, 0.82, 1.24)
	local height = rng:NextNumber(11, 16) * scale
	local trunkHeight = height * 0.9
	local trunkRadius = rng:NextNumber(0.8, 1.1) * scale
	local palette = pickPalette(PINE_PALETTES, rng)

	addTrunk(model, base, trunkHeight, trunkRadius, BARK_DARK, rng:NextNumber(-0.03, 0.03))

	local tiers = rng:NextInteger(7, 9)
	local baseRadius = rng:NextNumber(4.3, 5.5) * scale
	for tier = 1, tiers do
		local t = (tier - 0.5) / tiers
		local radius = baseRadius * (1.08 - t * 0.92)
		addPart(
			model,
			"PineTier",
			Vector3.new(2.6, radius * 2, radius * 2),
			CFrame.new(base.X, base.Y + height * (0.16 + t * 0.76), base.Z)
				* CFrame.Angles(0, rng:NextNumber(0, math.pi), math.rad(90)),
			palette[math.min(#palette, 1 + tier % #palette)],
			Enum.Material.LeafyGrass,
			Enum.PartType.Cylinder
		)
	end

	local tip = rng:NextNumber(1.6, 2.4) * scale
	addPart(
		model,
		"PineTip",
		Vector3.new(2.0, tip * 2, tip * 2),
		CFrame.new(base.X, base.Y + height * 0.97, base.Z) * CFrame.Angles(0, 0, math.rad(90)),
		palette[1],
		Enum.Material.LeafyGrass,
		Enum.PartType.Cylinder
	)

	model.Parent = parent
	return model
end

local function buildPalm(parent: Instance, base: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Tree_palm"
	local scale = scaleFrom(rng, 0.9, 1.28)
	local height = rng:NextNumber(9, 12) * scale
	local segments = 5
	local segmentHeight = height / segments
	local leanX = rng:NextNumber(-0.35, 0.35)
	local leanZ = rng:NextNumber(-0.35, 0.35)
	local trunkColor = PALM_TRUNK[rng:NextInteger(1, #PALM_TRUNK)]
	local current = Vector3.new(base.X, base.Y, base.Z)

	for index = 1, segments do
		local radius = (0.95 - index * 0.06) * scale
		local nextPoint = current
			+ Vector3.new(
				leanX * segmentHeight * (0.2 + index * 0.12),
				segmentHeight,
				leanZ * segmentHeight * (0.2 + index * 0.12)
			)
		local delta = nextPoint - current
		local midpoint = current + delta * 0.5
		-- Cylinders run along local X, so look down the segment first and yaw
		-- X onto that direction. Each segment then follows the lean instead of
		-- stacking as vertical steps. A perfectly vertical segment would make
		-- lookAt degenerate, so keep the old upright orientation for it.
		local flat = Vector3.new(delta.X, 0, delta.Z)
		local segmentCFrame = if flat.Magnitude > 1e-4
			then CFrame.lookAt(midpoint, nextPoint) * CFrame.Angles(0, math.rad(90), 0)
			else CFrame.new(midpoint) * CFrame.Angles(0, 0, math.rad(90))
		addPart(
			model,
			"PalmTrunk",
			Vector3.new(delta.Magnitude + 0.4, radius * 2, radius * 2),
			segmentCFrame,
			trunkColor,
			Enum.Material.Wood,
			Enum.PartType.Cylinder,
			true
		)
		current = nextPoint
	end

	local crown = current + Vector3.new(0, 0.4, 0)
	addSphere(
		model,
		"PalmCrown",
		Vector3.new(2.8, 2.0, 2.8) * scale,
		CFrame.new(crown),
		PALM_LEAF[1],
		Enum.Material.LeafyGrass
	)

	local fronds = rng:NextInteger(8, 10)
	for index = 1, fronds do
		local angle = (index / fronds) * math.pi * 2 + rng:NextNumber(-0.18, 0.18)
		local length = rng:NextNumber(5.0, 7.0) * scale
		local direction = Vector3.new(math.cos(angle), rng:NextNumber(-0.5, -0.22), math.sin(angle))
		local start = crown + Vector3.new(math.cos(angle) * 1.1, 0.3, math.sin(angle) * 1.1)
		local finish = start + direction * length
		addPart(
			model,
			"PalmFrond",
			Vector3.new(2.0, 0.18, length),
			CFrame.lookAt(start + (finish - start) * 0.5, finish),
			PALM_LEAF[rng:NextInteger(1, #PALM_LEAF)],
			Enum.Material.LeafyGrass
		)
	end

	for index = 1, rng:NextInteger(2, 3) do
		local angle = (index / 3) * math.pi * 2
		addSphere(
			model,
			"Coconut",
			Vector3.new(0.8, 0.8, 0.8) * scale,
			CFrame.new(crown + Vector3.new(math.cos(angle) * 0.9, -0.5, math.sin(angle) * 0.9)),
			Color3.fromRGB(112, 82, 50),
			Enum.Material.Wood
		)
	end

	model.Parent = parent
	return model
end

local function buildBirch(parent: Instance, base: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Tree_birch"
	local scale = scaleFrom(rng, 0.85, 1.15)
	local height = rng:NextNumber(12, 17) * scale
	local trunkHeight = height * 0.82
	local radius = rng:NextNumber(0.55, 0.75) * scale
	local palette = pickPalette(BIRCH_PALETTES, rng)

	addTrunk(model, base, trunkHeight, radius, BARK_PALE, rng:NextNumber(-0.03, 0.03))
	for band = 1, rng:NextInteger(5, 8) do
		local y = base.Y + rng:NextNumber(2.4, trunkHeight - 1.2)
		addPart(
			model,
			"BirchBand",
			Vector3.new(0.22, radius * 2.18, radius * 2.18),
			CFrame.new(base.X, y, base.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(58, 54, 48),
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
	end

	local canopyY = base.Y + trunkHeight + 2.2 * scale
	local count = rng:NextInteger(5, 7)
	for index = 1, count do
		local angle = (index / count) * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local ring = if index == 1 then 0 else rng:NextNumber(0.8, 3.4) * scale
		local size = rng:NextNumber(4.0, 6.0) * scale
		addSphere(
			model,
			"Canopy",
			Vector3.new(size, size * 0.76, size),
			CFrame.new(
				base.X + math.cos(angle) * ring,
				canopyY + rng:NextNumber(-1.0, 2.0) * scale,
				base.Z + math.sin(angle) * ring
			),
			palette[rng:NextInteger(1, #palette)],
			Enum.Material.LeafyGrass
		)
	end

	model.Parent = parent
	return model
end

local function buildDeadTree(parent: Instance, base: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Tree_dead"
	local scale = scaleFrom(rng, 0.8, 1.1)
	local height = rng:NextNumber(9, 14) * scale
	local trunkHeight = height * 0.72
	addTrunk(model, base, trunkHeight, rng:NextNumber(0.7, 1.0) * scale, BARK_GREY, rng:NextNumber(-0.06, 0.06))

	local top = Vector3.new(base.X, base.Y + trunkHeight, base.Z)
	for index = 1, rng:NextInteger(4, 6) do
		local angle = (index / 6) * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
		local reach = rng:NextNumber(2.6, 5.2) * scale
		local finish = top
			+ Vector3.new(
				math.cos(angle) * reach,
				rng:NextNumber(2.0, 5.0) * scale,
				math.sin(angle) * reach
			)
		addBranch(model, top - Vector3.new(0, rng:NextNumber(0.8, 2.2), 0), finish, rng:NextNumber(0.3, 0.55), BARK_GREY)
	end

	model.Parent = parent
	return model
end

local function buildBush(parent: Instance, base: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Bush"
	local scale = scaleFrom(rng, 0.85, 1.25)
	local count = rng:NextInteger(4, 6)
	for index = 1, count do
		local angle = (index / count) * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
		local radius = rng:NextNumber(0.3, 1.3) * scale
		local size = rng:NextNumber(2.0, 3.6) * scale
		addSphere(
			model,
			"BushLeaf",
			Vector3.new(size, size * rng:NextNumber(0.66, 0.84), size),
			CFrame.new(
				base.X + math.cos(angle) * radius,
				base.Y + size * 0.28 + rng:NextNumber(0, 0.5),
				base.Z + math.sin(angle) * radius
			),
			LEAF_PALETTES[rng:NextInteger(1, #LEAF_PALETTES)][rng:NextInteger(1, 3)],
			Enum.Material.LeafyGrass,
			false
		)
	end
	if rng:NextNumber() < 0.45 then
		for index = 1, rng:NextInteger(2, 5) do
			local angle = rng:NextNumber(0, math.pi * 2)
			addSphere(
				model,
				"BushBerry",
				Vector3.new(0.35, 0.35, 0.35),
				CFrame.new(
					base.X + math.cos(angle) * rng:NextNumber(0.4, 1.6),
					base.Y + rng:NextNumber(1.4, 2.4),
					base.Z + math.sin(angle) * rng:NextNumber(0.4, 1.6)
				),
				Color3.fromRGB(196, 72, 82),
				Enum.Material.SmoothPlastic
			)
		end
	end
	model.Parent = parent
	return model
end

local function buildFern(parent: Instance, base: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Fern"
	local scale = scaleFrom(rng, 0.8, 1.2)
	local fronds = rng:NextInteger(6, 9)
	local color = LEAF_PALETTES[rng:NextInteger(1, #LEAF_PALETTES)][2]
	for index = 1, fronds do
		local angle = (index / fronds) * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		local length = rng:NextNumber(2.6, 4.4) * scale
		local start = base + Vector3.new(0, 0.2, 0)
		local finish = base
			+ Vector3.new(
				math.cos(angle) * length * 0.8,
				rng:NextNumber(0.8, 1.6) * scale,
				math.sin(angle) * length * 0.8
			)
		addPart(
			model,
			"FernFrond",
			Vector3.new(0.28, 0.12, length),
			CFrame.lookAt(start + (finish - start) * 0.5, finish),
			color,
			Enum.Material.LeafyGrass
		)
	end
	model.Parent = parent
	return model
end

local function spawnKind(parent: Instance, base: Vector3, rng: Random, kind: TreeKind): Model
	if kind == "pine" then
		return buildPine(parent, base, rng)
	elseif kind == "palm" then
		return buildPalm(parent, base, rng)
	elseif kind == "birch" then
		return buildBirch(parent, base, rng)
	elseif kind == "cherry" then
		return buildBroadleaf(parent, base, rng, kind, pickPalette(CHERRY_PALETTES, rng))
	elseif kind == "maple" then
		return buildBroadleaf(parent, base, rng, kind, pickPalette(MAPLE_PALETTES, rng))
	elseif kind == "dead" then
		return buildDeadTree(parent, base, rng)
	elseif kind == "bush" then
		return buildBush(parent, base, rng)
	elseif kind == "fern" then
		return buildFern(parent, base, rng)
	elseif kind == "tall" or kind == "wide" then
		return buildBroadleaf(parent, base, rng, kind, pickPalette(LEAF_PALETTES, rng))
	else
		return buildBroadleaf(parent, base, rng, "broadleaf", pickPalette(LEAF_PALETTES, rng))
	end
end

function TreeModels.spawn(parent: Instance, base: Vector3, rng: Random, kind: TreeKind?): Model
	local resolved: TreeKind = kind or "broadleaf"
	local model = spawnKind(parent, base, rng, resolved)
	model:SetAttribute("TreeKind", resolved)
	return model
end

-- Spawns a tree and scales every part around its ground anchor. Used for the
-- oversized broadleaf trees that frame the reference cliff.
function TreeModels.spawnScaled(
	parent: Instance,
	base: Vector3,
	rng: Random,
	kind: TreeKind?,
	scale: number
): Model
	local model = TreeModels.spawn(parent, base, rng, kind)
	if math.abs(scale - 1) < 0.001 then
		return model
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Size = descendant.Size * scale
			descendant.Position = base + (descendant.Position - base) * scale
		end
	end
	return model
end

function TreeModels.spawnMixed(parent: Instance, base: Vector3, rng: Random, biome: string?): Model
	local roll = rng:NextNumber()
	local kind: TreeKind
	if biome == "coast" then
		if roll < 0.44 then
			kind = "palm"
		elseif roll < 0.64 then
			kind = "broadleaf"
		elseif roll < 0.76 then
			kind = "birch"
		elseif roll < 0.86 then
			kind = "bush"
		elseif roll < 0.94 then
			kind = "fern"
		else
			kind = "pine"
		end
	elseif biome == "mountain" then
		if roll < 0.3 then
			kind = "broadleaf"
		elseif roll < 0.5 then
			kind = "pine"
		elseif roll < 0.63 then
			kind = "birch"
		elseif roll < 0.74 then
			kind = "cherry"
		elseif roll < 0.83 then
			kind = "maple"
		elseif roll < 0.92 then
			kind = "dead"
		elseif roll < 0.97 then
			kind = "bush"
		else
			kind = "fern"
		end
	else
		if roll < 0.36 then
			kind = "broadleaf"
		elseif roll < 0.56 then
			kind = "pine"
		elseif roll < 0.68 then
			kind = "birch"
		elseif roll < 0.78 then
			kind = "cherry"
		elseif roll < 0.86 then
			kind = "maple"
		elseif roll < 0.92 then
			kind = "dead"
		elseif roll < 0.97 then
			kind = "bush"
		else
			kind = "fern"
		end
	end
	local model = spawnKind(parent, base, rng, kind)
	model:SetAttribute("TreeKind", kind)
	return model
end

return TreeModels
