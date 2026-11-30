--!nolint
-- Builds the volleyball court, net and markings out of plain parts.

local CourtBuilder = {}

local function makePart(props, parent)
	local part = Instance.new("Part")
	part.Name = props.name or "Part"
	part.Anchored = true
	part.CanCollide = props.collide ~= false
	part.CanQuery = props.query ~= false
	part.CanTouch = props.touch ~= false
	part.CastShadow = props.shadow ~= false
	part.Size = props.size or Vector3.new(1, 1, 1)
	part.CFrame = props.cframe or CFrame.new()
	part.Color = props.color or Color3.fromRGB(240, 240, 240)
	part.Material = props.material or Enum.Material.SmoothPlastic
	part.Transparency = props.transparency or 0
	part.Reflectance = props.reflectance or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function line(name, size, cframe, parent)
	return makePart({
		name = name,
		size = size,
		cframe = cframe,
		color = Color3.fromRGB(245, 245, 245),
		material = Enum.Material.SmoothPlastic,
		transparency = 0.15,
		collide = false,
		query = false,
	}, parent)
end

function CourtBuilder.build()
	local folder = Instance.new("Folder")
	folder.Name = "Court"
	folder.Parent = workspace

	local halfLength = 30
	local halfWidth = 15

	-- Playing surface.
	makePart({
		name = "CourtFloor",
		size = Vector3.new(30, 0.2, 60),
		cframe = CFrame.new(0, 0, 0),
		color = Color3.fromRGB(214, 168, 108),
		material = Enum.Material.WoodPlanks,
	}, folder)

	makePart({
		name = "CourtAccent",
		size = Vector3.new(27, 0.22, 57),
		cframe = CFrame.new(0, 0.11, 0),
		color = Color3.fromRGB(224, 182, 122),
		material = Enum.Material.WoodPlanks,
		collide = false,
	}, folder)

	-- Boundary lines.
	line("LineBack1", Vector3.new(30, 0.24, 0.3), CFrame.new(0, 0.13, -halfLength), folder)
	line("LineBack2", Vector3.new(30, 0.24, 0.3), CFrame.new(0, 0.13, halfLength), folder)
	line("LineSide1", Vector3.new(0.3, 0.24, 60), CFrame.new(-halfWidth, 0.13, 0), folder)
	line("LineSide2", Vector3.new(0.3, 0.24, 60), CFrame.new(halfWidth, 0.13, 0), folder)
	line("LineCenter", Vector3.new(30, 0.24, 0.3), CFrame.new(0, 0.13, 0), folder)
	line("LineAttack1", Vector3.new(30, 0.24, 0.3), CFrame.new(0, 0.13, -9), folder)
	line("LineAttack2", Vector3.new(30, 0.24, 0.3), CFrame.new(0, 0.13, 9), folder)

	-- Net.
	local netHeight = 7.5
	makePart({
		name = "Net",
		size = Vector3.new(31, netHeight, 0.35),
		cframe = CFrame.new(0, netHeight / 2, 0),
		color = Color3.fromRGB(240, 240, 245),
		material = Enum.Material.Fabric,
		transparency = 0.35,
	}, folder)
	makePart({
		name = "NetBand",
		size = Vector3.new(31, 0.35, 0.5),
		cframe = CFrame.new(0, netHeight, 0),
		color = Color3.fromRGB(255, 255, 255),
		material = Enum.Material.SmoothPlastic,
	}, folder)
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			name = "NetPost",
			size = Vector3.new(0.5, netHeight + 0.5, 0.5),
			cframe = CFrame.new(16 * side, (netHeight + 0.5) / 2, 0),
			color = Color3.fromRGB(200, 200, 205),
			material = Enum.Material.Metal,
		}, folder)
	end

	-- Team color accents behind each baseline.
	makePart({
		name = "AccentA",
		size = Vector3.new(30, 0.24, 1.4),
		cframe = CFrame.new(0, 0.12, -halfLength + 0.5),
		color = Color3.fromRGB(70, 200, 240),
		material = Enum.Material.Neon,
		collide = false,
	}, folder)
	makePart({
		name = "AccentB",
		size = Vector3.new(30, 0.24, 1.4),
		cframe = CFrame.new(0, 0.12, halfLength - 0.5),
		color = Color3.fromRGB(255, 90, 90),
		material = Enum.Material.Neon,
		collide = false,
	}, folder)

	return {
		folder = folder,
		halfLength = halfLength,
		halfWidth = halfWidth,
		netHeight = netHeight,
	}
end

return CourtBuilder
