--!nolint
-- Builds the wooden court, net, markings and the lobby deck with queue signs.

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

local function addBillboard(parent, cframe, size, text, color, textSize)
	local holder = makePart({
		name = "Sign",
		size = Vector3.new(0.2, 0.2, 0.2),
		cframe = cframe,
		transparency = 1,
		collide = false,
		query = false,
		shadow = false,
	}, parent)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Label"
	billboard.Size = size
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 300
	billboard.Parent = holder

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.Font = Enum.Font.GothamBlack
	label.TextSize = textSize or 24
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.Parent = billboard

	return holder
end

function CourtBuilder.build()
	local world = Instance.new("Folder")
	world.Name = "Court"
	world.Parent = workspace

	local halfLength = 30
	local halfWidth = 15
	local netHeight = 7.5

	-- Lobby deck behind the home baseline.
	makePart({
		name = "LobbyDeck",
		size = Vector3.new(46, 0.2, 20),
		cframe = CFrame.new(0, 0, -halfLength - 10),
		color = Color3.fromRGB(170, 128, 82),
		material = Enum.Material.WoodPlanks,
	}, world)

	-- Court free zone.
	makePart({
		name = "FreeZone",
		size = Vector3.new(36, 0.18, 66),
		cframe = CFrame.new(0, 0, 0),
		color = Color3.fromRGB(120, 170, 150),
		material = Enum.Material.SmoothPlastic,
	}, world)

	-- Playing surface: distinct Team A (home, z<0) and Team B (away, z>0) tints.
	makePart({
		name = "CourtHome",
		size = Vector3.new(30, 0.2, 30),
		cframe = CFrame.new(0, 0.02, -15),
		color = Color3.fromRGB(150, 178, 200),
		material = Enum.Material.WoodPlanks,
	}, world)
	makePart({
		name = "CourtAway",
		size = Vector3.new(30, 0.2, 30),
		cframe = CFrame.new(0, 0.02, 15),
		color = Color3.fromRGB(208, 150, 118),
		material = Enum.Material.WoodPlanks,
	}, world)

	-- Serve zones: shaded run-up area behind each endline.
	makePart({
		name = "ServeZoneHome",
		size = Vector3.new(30, 0.16, 6),
		cframe = CFrame.new(0, 0.06, -halfLength - 3.2),
		color = Color3.fromRGB(110, 140, 165),
		material = Enum.Material.SmoothPlastic,
		collide = false,
	}, world)
	makePart({
		name = "ServeZoneAway",
		size = Vector3.new(30, 0.16, 6),
		cframe = CFrame.new(0, 0.06, halfLength + 3.2),
		color = Color3.fromRGB(180, 120, 100),
		material = Enum.Material.SmoothPlastic,
		collide = false,
	}, world)

	-- Boundary and court lines.
	local lineColor = Color3.fromRGB(245, 245, 245)
	local function line(name, size, cframe)
		return makePart({
			name = name,
			size = size,
			cframe = cframe,
			color = lineColor,
			material = Enum.Material.SmoothPlastic,
			transparency = 0.1,
			collide = false,
			query = false,
		}, world)
	end

	line("LineBackHome", Vector3.new(30, 0.24, 0.25), CFrame.new(0, 0.14, -halfLength))
	line("LineBackAway", Vector3.new(30, 0.24, 0.25), CFrame.new(0, 0.14, halfLength))
	line("LineSide1", Vector3.new(0.25, 0.24, 60), CFrame.new(-halfWidth, 0.14, 0))
	line("LineSide2", Vector3.new(0.25, 0.24, 60), CFrame.new(halfWidth, 0.14, 0))
	line("LineCenter", Vector3.new(30, 0.24, 0.25), CFrame.new(0, 0.14, 0))
	line("LineAttackHome", Vector3.new(30, 0.24, 0.25), CFrame.new(0, 0.14, -9))
	line("LineAttackAway", Vector3.new(30, 0.24, 0.25), CFrame.new(0, 0.14, 9))
	line("LineServeHome", Vector3.new(30, 0.2, 0.2), CFrame.new(0, 0.14, -halfLength - 6))
	line("LineServeAway", Vector3.new(30, 0.2, 0.2), CFrame.new(0, 0.14, halfLength + 6))

	-- Net.
	makePart({
		name = "Net",
		size = Vector3.new(31, netHeight, 0.3),
		cframe = CFrame.new(0, netHeight / 2, 0),
		color = Color3.fromRGB(240, 240, 245),
		material = Enum.Material.Fabric,
		transparency = 0.35,
	}, world)

	makePart({
		name = "NetBand",
		size = Vector3.new(31, 0.35, 0.45),
		cframe = CFrame.new(0, netHeight, 0),
		color = Color3.fromRGB(255, 255, 255),
		material = Enum.Material.SmoothPlastic,
	}, world)

	for _, side in ipairs({ -1, 1 }) do
		makePart({
			name = "NetPost",
			size = Vector3.new(0.5, netHeight + 0.5, 0.5),
			cframe = CFrame.new(16 * side, (netHeight + 0.5) / 2, 0),
			color = Color3.fromRGB(200, 200, 205),
			material = Enum.Material.Metal,
		}, world)

		-- Antenna.
		makePart({
			name = "Antenna",
			size = Vector3.new(0.16, 2.4, 0.16),
			cframe = CFrame.new(15.5 * side, netHeight + 1.2, 0),
			color = Color3.fromRGB(255, 255, 255),
			material = Enum.Material.SmoothPlastic,
		}, world)
		makePart({
			name = "AntennaTip",
			size = Vector3.new(0.2, 0.9, 0.2),
			cframe = CFrame.new(15.5 * side, netHeight + 2.1, 0),
			color = Color3.fromRGB(230, 60, 60),
			material = Enum.Material.SmoothPlastic,
		}, world)
	end

	-- Team accent strips.
	makePart({
		name = "AccentHome",
		size = Vector3.new(30, 0.24, 1.2),
		cframe = CFrame.new(0, 0.13, -halfLength + 0.5),
		color = Color3.fromRGB(70, 200, 240),
		material = Enum.Material.Neon,
		collide = false,
	}, world)
	makePart({
		name = "AccentAway",
		size = Vector3.new(30, 0.24, 1.2),
		cframe = CFrame.new(0, 0.13, halfLength - 0.5),
		color = Color3.fromRGB(255, 90, 90),
		material = Enum.Material.Neon,
		collide = false,
	}, world)

	-- Lobby queue signs.
	addBillboard(world, CFrame.new(-16, 9, -halfLength - 10), UDim2.fromOffset(300, 70), "CASUAL QUEUE", Color3.fromRGB(120, 240, 210), 26)
	addBillboard(world, CFrame.new(0, 9, -halfLength - 10), UDim2.fromOffset(300, 70), "PRO SERVERS", Color3.fromRGB(255, 190, 80), 26)
	addBillboard(world, CFrame.new(16, 9, -halfLength - 10), UDim2.fromOffset(300, 70), "RANKED", Color3.fromRGB(255, 110, 160), 26)

	-- Title sign.
	addBillboard(world, CFrame.new(0, 16, -halfLength - 10), UDim2.fromOffset(700, 100), "VOLLEYBALL LEGENDS", Color3.new(1, 1, 1), 42)

	return {
		folder = world,
		halfLength = halfLength,
		halfWidth = halfWidth,
		netHeight = netHeight,
	}
end

return CourtBuilder
