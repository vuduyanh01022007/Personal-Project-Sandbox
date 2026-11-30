--!nolint
-- Builds the indoor stadium court, net assembly and stadium shell for Phase 1.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsConfig = require(ReplicatedStorage.Config.PhysicsConfig)

local CourtBuilder = {}

local C = PhysicsConfig.Court
local HALF_L = C.Length / 2
local HALF_W = C.Width / 2
local FLOOR = C.FloorY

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
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if props.shape then
		part.Shape = props.shape
	end
	part.Parent = parent
	return part
end

function CourtBuilder.build()
	local world = Instance.new("Folder")
	world.Name = "Court"
	world.Parent = workspace

	-- Free-zone border ring.
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			name = "FreeZoneSide",
			size = Vector3.new(6, 0.2, C.Length + 12),
			cframe = CFrame.new((HALF_W + 3) * side, FLOOR - 0.1, 0),
			color = Color3.fromRGB(46, 104, 118),
			material = Enum.Material.SmoothPlastic,
		}, world)
		makePart({
			name = "FreeZoneEnd",
			size = Vector3.new(C.Width + 12, 0.2, 6),
			cframe = CFrame.new(0, FLOOR - 0.1, (HALF_L + 3) * side),
			color = Color3.fromRGB(46, 104, 118),
			material = Enum.Material.SmoothPlastic,
		}, world)
	end

	-- Playing surface (home = cool, away = warm).
	makePart({
		name = "CourtHome",
		size = Vector3.new(C.Width, 0.2, HALF_L),
		cframe = CFrame.new(0, FLOOR - 0.1, -HALF_L / 2),
		color = Color3.fromRGB(96, 148, 196),
		material = Enum.Material.WoodPlanks,
	}, world)
	makePart({
		name = "CourtAway",
		size = Vector3.new(C.Width, 0.2, HALF_L),
		cframe = CFrame.new(0, FLOOR - 0.1, HALF_L / 2),
		color = Color3.fromRGB(206, 118, 82),
		material = Enum.Material.WoodPlanks,
	}, world)

	-- Lines.
	local function line(name, size, cframe)
		return makePart({
			name = name,
			size = size,
			cframe = cframe,
			color = Color3.fromRGB(245, 245, 245),
			material = Enum.Material.SmoothPlastic,
			transparency = 0.05,
			collide = false,
		}, world)
	end
	local lineY = FLOOR + 0.02
	line("LineEndHome", Vector3.new(C.Width, 0.06, 0.26), CFrame.new(0, lineY, -HALF_L))
	line("LineEndAway", Vector3.new(C.Width, 0.06, 0.26), CFrame.new(0, lineY, HALF_L))
	line("LineSide1", Vector3.new(0.26, 0.06, C.Length), CFrame.new(-HALF_W, lineY, 0))
	line("LineSide2", Vector3.new(0.26, 0.06, C.Length), CFrame.new(HALF_W, lineY, 0))
	line("LineCenter", Vector3.new(C.Width, 0.06, 0.26), CFrame.new(0, lineY, 0))
	line("LineAttackHome", Vector3.new(C.Width, 0.06, 0.26), CFrame.new(0, lineY, -C.AttackLine))
	line("LineAttackAway", Vector3.new(C.Width, 0.06, 0.26), CFrame.new(0, lineY, C.AttackLine))

	-- Serve zones (visual marker behind each endline).
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			name = "ServeZone",
			size = Vector3.new(C.Width, 0.16, C.ServeZoneDepth),
			cframe = CFrame.new(0, FLOOR - 0.06, (HALF_L + C.ServeZoneDepth / 2) * side),
			color = side < 0 and Color3.fromRGB(70, 108, 140) or Color3.fromRGB(150, 90, 76),
			material = Enum.Material.SmoothPlastic,
			transparency = 0.25,
			collide = false,
		}, world)
	end

	-- Net mesh.
	makePart({
		name = "NetMesh",
		size = Vector3.new(C.Width, C.NetHeight, 0.16),
		cframe = CFrame.new(0, FLOOR + C.NetHeight / 2, 0),
		color = Color3.fromRGB(225, 228, 236),
		material = Enum.Material.Fabric,
		transparency = 0.55,
	}, world)
	-- Net tape.
	makePart({
		name = "NetTape",
		size = Vector3.new(C.Width, C.TapeHeight, 0.3),
		cframe = CFrame.new(0, FLOOR + C.NetHeight, 0),
		color = Color3.fromRGB(255, 255, 255),
		material = Enum.Material.SmoothPlastic,
	}, world)

	-- Posts + antennas just outside the sidelines.
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			name = "NetPost",
			size = Vector3.new(0.5, C.NetHeight + 1, 0.5),
			cframe = CFrame.new((HALF_W + 1) * side, FLOOR + (C.NetHeight + 1) / 2, 0),
			color = Color3.fromRGB(210, 210, 216),
			material = Enum.Material.Metal,
		}, world)
		makePart({
			name = "Antenna",
			size = Vector3.new(0.16, 2.4, 0.16),
			cframe = CFrame.new(HALF_W * side, FLOOR + C.NetHeight + 1.2, 0),
			color = Color3.fromRGB(255, 255, 255),
			material = Enum.Material.SmoothPlastic,
		}, world)
		makePart({
			name = "AntennaTip",
			size = Vector3.new(0.2, 0.9, 0.2),
			cframe = CFrame.new(HALF_W * side, FLOOR + C.NetHeight + 2.1, 0),
			color = Color3.fromRGB(230, 60, 60),
			material = Enum.Material.SmoothPlastic,
		}, world)
	end

	-- Invisible player barrier along the centerline (blocks players, not the ball).
	local barrier = makePart({
		name = "CenterlineBarrier",
		size = Vector3.new(C.Width + 2, C.NetHeight + 2, 0.4),
		cframe = CFrame.new(0, FLOOR + (C.NetHeight + 2) / 2, 0),
		color = Color3.fromRGB(255, 255, 255),
		transparency = 1,
		collide = true,
		query = false,
		touch = false,
		shadow = false,
	}, world)
	barrier.CanCollide = true

	-- Stadium shell: side walls, end walls, stands, floodlights.
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			name = "SideWall",
			size = Vector3.new(0.8, 20, C.Length + 24),
			cframe = CFrame.new(24 * side, 10, 0),
			color = Color3.fromRGB(22, 26, 38),
			material = Enum.Material.Concrete,
		}, world)
		makePart({
			name = "Banner",
			size = Vector3.new(0.9, 4, C.Length + 24),
			cframe = CFrame.new(24 * side, 9, 0),
			color = side < 0 and Color3.fromRGB(70, 160, 220) or Color3.fromRGB(220, 110, 100),
			material = Enum.Material.SmoothPlastic,
		}, world)
		makePart({
			name = "EndWall",
			size = Vector3.new(48, 20, 0.8),
			cframe = CFrame.new(0, 10, 40 * side),
			color = Color3.fromRGB(22, 26, 38),
			material = Enum.Material.Concrete,
		}, world)
		for tier = 1, 3 do
			makePart({
				name = "Stand",
				size = Vector3.new(4, 1.6, C.Length + 20),
				cframe = CFrame.new((25 + tier * 4) * side, 1 + tier * 1.6, 0),
				color = Color3.fromRGB(38 + tier * 6, 44 + tier * 6, 60 + tier * 6),
				material = Enum.Material.Concrete,
			}, world)
		end
	end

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

	return { folder = world }
end

return CourtBuilder
