--!nolint
-- Builds a stadium court on the dark arena floor: bold team halves, clean lines,
-- net, side walls with banners, tiered stands, corner floodlights and the lobby.

local CourtBuilder = {}

-- Court surface height (must match Shared.CourtTop).
local COURT_TOP = 0.17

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
	if props.shape then
		part.Shape = props.shape
	end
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
	billboard.MaxDistance = 400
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

	-- Free-zone border ring (does NOT sit under the court, so no z-fighting).
	-- Side strips.
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			name = "FreeZoneSide",
			size = Vector3.new(6, 0.2, 72),
			cframe = CFrame.new(18 * side, COURT_TOP - 0.05, 0),
			color = Color3.fromRGB(46, 104, 118),
			material = Enum.Material.SmoothPlastic,
		}, world)
	end
	-- Front/back strips double as the serve zones.
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			name = "ServeZone",
			size = Vector3.new(42, 0.2, 6),
			cframe = CFrame.new(0, COURT_TOP - 0.05, 33 * side),
			color = side < 0 and Color3.fromRGB(64, 104, 138) or Color3.fromRGB(150, 90, 76),
			material = Enum.Material.SmoothPlastic,
		}, world)
	end

	-- Playing surface: distinct Team A / Team B tints (abut at the centre line).
	makePart({
		name = "CourtHome",
		size = Vector3.new(30, 0.2, 30),
		cframe = CFrame.new(0, COURT_TOP - 0.1, -15),
		color = Color3.fromRGB(96, 148, 196),
		material = Enum.Material.WoodPlanks,
	}, world)
	makePart({
		name = "CourtAway",
		size = Vector3.new(30, 0.2, 30),
		cframe = CFrame.new(0, COURT_TOP - 0.1, 15),
		color = Color3.fromRGB(206, 118, 82),
		material = Enum.Material.WoodPlanks,
	}, world)

	-- Court lines.
	local lineColor = Color3.fromRGB(245, 245, 245)
	local function line(name, size, cframe)
		return makePart({
			name = name,
			size = size,
			cframe = cframe,
			color = lineColor,
			material = Enum.Material.SmoothPlastic,
			transparency = 0.05,
			collide = false,
			query = false,
		}, world)
	end

	local lineY = COURT_TOP + 0.04
	line("LineBackHome", Vector3.new(30, 0.06, 0.26), CFrame.new(0, lineY, -halfLength))
	line("LineBackAway", Vector3.new(30, 0.06, 0.26), CFrame.new(0, lineY, halfLength))
	line("LineSide1", Vector3.new(0.26, 0.06, 60), CFrame.new(-halfWidth, lineY, 0))
	line("LineSide2", Vector3.new(0.26, 0.06, 60), CFrame.new(halfWidth, lineY, 0))
	line("LineCenter", Vector3.new(30, 0.06, 0.26), CFrame.new(0, lineY, 0))
	line("LineAttackHome", Vector3.new(30, 0.06, 0.26), CFrame.new(0, lineY, -9))
	line("LineAttackAway", Vector3.new(30, 0.06, 0.26), CFrame.new(0, lineY, 9))
	line("LineServeHome", Vector3.new(30, 0.06, 0.2), CFrame.new(0, lineY, -halfLength - 6))
	line("LineServeAway", Vector3.new(30, 0.06, 0.2), CFrame.new(0, lineY, halfLength + 6))

	-- Net.
	makePart({
		name = "Net",
		size = Vector3.new(31, netHeight, 0.22),
		cframe = CFrame.new(0, COURT_TOP + netHeight / 2, 0),
		color = Color3.fromRGB(225, 228, 236),
		material = Enum.Material.Fabric,
		transparency = 0.45,
	}, world)
	makePart({
		name = "NetBand",
		size = Vector3.new(31, 0.4, 0.4),
		cframe = CFrame.new(0, COURT_TOP + netHeight, 0),
		color = Color3.fromRGB(255, 255, 255),
		material = Enum.Material.SmoothPlastic,
	}, world)
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			name = "NetPost",
			size = Vector3.new(0.5, netHeight + 1, 0.5),
			cframe = CFrame.new(16 * side, COURT_TOP + (netHeight + 1) / 2, 0),
			color = Color3.fromRGB(210, 210, 216),
			material = Enum.Material.Metal,
		}, world)
		makePart({
			name = "Antenna",
			size = Vector3.new(0.16, 2.4, 0.16),
			cframe = CFrame.new(15.5 * side, COURT_TOP + netHeight + 1.2, 0),
			color = Color3.fromRGB(255, 255, 255),
			material = Enum.Material.SmoothPlastic,
		}, world)
		makePart({
			name = "AntennaTip",
			size = Vector3.new(0.2, 0.9, 0.2),
			cframe = CFrame.new(15.5 * side, COURT_TOP + netHeight + 2.1, 0),
			color = Color3.fromRGB(230, 60, 60),
			material = Enum.Material.SmoothPlastic,
		}, world)
	end

	-- Neon baseline accents.
	makePart({
		name = "AccentHome",
		size = Vector3.new(30, 0.06, 1.0),
		cframe = CFrame.new(0, COURT_TOP + 0.02, -halfLength + 0.6),
		color = Color3.fromRGB(70, 200, 240),
		material = Enum.Material.Neon,
		collide = false,
	}, world)
	makePart({
		name = "AccentAway",
		size = Vector3.new(30, 0.06, 1.0),
		cframe = CFrame.new(0, COURT_TOP + 0.02, halfLength - 0.6),
		color = Color3.fromRGB(255, 90, 90),
		material = Enum.Material.Neon,
		collide = false,
	}, world)

	-- Side walls with banners.
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			name = "SideWall",
			size = Vector3.new(0.8, 20, 80),
			cframe = CFrame.new(24 * side, 10, 0),
			color = Color3.fromRGB(22, 26, 38),
			material = Enum.Material.Concrete,
		}, world)
		makePart({
			name = "Banner",
			size = Vector3.new(0.9, 4, 80),
			cframe = CFrame.new(24 * side, 9, 0),
			color = side < 0 and Color3.fromRGB(70, 160, 220) or Color3.fromRGB(220, 110, 100),
			material = Enum.Material.SmoothPlastic,
		}, world)
		addBillboard(world, CFrame.new(23.3 * side, 9, 0), UDim2.fromOffset(900, 60), "VOLLEYBALL LEGENDS", Color3.new(1, 1, 1), 30)
	end

	-- End walls.
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			name = "EndWall",
			size = Vector3.new(48, 20, 0.8),
			cframe = CFrame.new(0, 10, 40 * side),
			color = Color3.fromRGB(22, 26, 38),
			material = Enum.Material.Concrete,
		}, world)
	end

	-- Tiered stands behind the side walls.
	for _, side in ipairs({ -1, 1 }) do
		for tier = 1, 3 do
			makePart({
				name = "Stand",
				size = Vector3.new(4, 1.6, 76),
				cframe = CFrame.new((25 + tier * 4) * side, 1 + tier * 1.6, 0),
				color = Color3.fromRGB(38 + tier * 6, 44 + tier * 6, 60 + tier * 6),
				material = Enum.Material.Concrete,
			}, world)
		end
	end

	-- Corner floodlights.
	for _, px in ipairs({ -1, 1 }) do
		for _, pz in ipairs({ -1, 1 }) do
			makePart({
				name = "LightPost",
				size = Vector3.new(1.2, 24, 1.2),
				cframe = CFrame.new(22 * px, 12, 36 * pz),
				color = Color3.fromRGB(50, 54, 66),
				material = Enum.Material.Metal,
			}, world)
			makePart({
				name = "Floodlight",
				size = Vector3.new(4, 2, 2),
				cframe = CFrame.new(22 * px, 24, 36 * pz),
				color = Color3.fromRGB(255, 248, 220),
				material = Enum.Material.Neon,
				collide = false,
				shadow = false,
			}, world)
		end
	end

	-- Lobby deck + queue signs behind the home baseline.
	makePart({
		name = "LobbyDeck",
		size = Vector3.new(60, 0.2, 16),
		cframe = CFrame.new(0, 0.1, -halfLength - 14),
		color = Color3.fromRGB(46, 52, 70),
		material = Enum.Material.SmoothPlastic,
	}, world)

	addBillboard(world, CFrame.new(-16, 10, -halfLength - 14), UDim2.fromOffset(300, 70), "CASUAL QUEUE", Color3.fromRGB(120, 240, 210), 26)
	addBillboard(world, CFrame.new(0, 10, -halfLength - 14), UDim2.fromOffset(300, 70), "PRO SERVERS", Color3.fromRGB(255, 190, 80), 26)
	addBillboard(world, CFrame.new(16, 10, -halfLength - 14), UDim2.fromOffset(300, 70), "RANKED", Color3.fromRGB(255, 110, 160), 26)
	addBillboard(world, CFrame.new(0, 17, -halfLength - 14), UDim2.fromOffset(700, 100), "VOLLEYBALL LEGENDS", Color3.new(1, 1, 1), 42)

	return {
		folder = world,
		halfLength = halfLength,
		halfWidth = halfWidth,
		netHeight = netHeight,
		floorTop = COURT_TOP,
	}
end

return CourtBuilder
