--!strict
-- Server-side crash destruction.
--
-- A player who hits a tagged building while flying fast shatters that building
-- into physics chunks. The server owns the decision and the pieces; clients
-- only receive the impact hint for camera shake. A reset request rebuilds the
-- deterministic city and returns everyone to the spawn plaza.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local DestructionConfig = require(Config:WaitForChild("DestructionConfig"))
local FlightMath = require(Shared:WaitForChild("Utils"):WaitForChild("FlightMath"))
local Validation = require(Shared:WaitForChild("Utils"):WaitForChild("Validation"))
local Net = require(Shared:WaitForChild("Net"))

local FlightService = require(script.Parent.FlightService)
local AvatarService = require(script.Parent.AvatarService)
local CityBuilder = require(script.Parent.CityBuilder)

local DestructionService = {}

local cityWorld: Instance? = nil
local destroyed: { [Model]: boolean } = {}
local registered: { [BasePart]: boolean } = {}
local registeredGround: { [BasePart]: boolean } = {}
local groundSource: BasePart? = nil
local lastCrashAt: { [Player]: number } = {}
local lastGroundCrashAt: { [Player]: number } = {}
local lastClusterAt: { [Model]: number } = {}
local buildingHits: { [Model]: number } = {}
local sonicBoomCounts: { [Player]: number } = {}
local lastSonicBoomAt: { [Player]: number } = {}
local lastTakeoffBlastAt: { [Player]: number } = {}
local lastAsteroidAt: { [Player]: number } = {}
local lastLightningAt: { [Player]: number } = {}
local lastRealityAt: { [Player]: number } = {}
-- Storms currently running. A shared cap keeps a crowd from stacking storms.
local activeLightning = 0
local activeReality = 0
local lastResetAt = 0
-- Falling rocks. Destroyed on a city reset so an old strike cannot land in
-- the rebuilt city.
local activeAsteroids: { Model } = {}
-- Bumped on every reset. A rock spawned before the bump is cancelled.
local cityGeneration = 0
-- Newest last. Older chunks are culled when the cap is reached, so a busy
-- server cannot accumulate unbounded physics parts.
local activeDebris: { BasePart } = {}
local activeCraters: { Instance } = {}
-- A typical 10 second storm puts roughly 340 chunks in the air. The cap is
-- above that typical load; a worst-case storm can still reach it.
local MAX_ACTIVE_DEBRIS = 420
-- A hard stop for scheduled lightning. Normal storms make 13-26 strikes.
local MAX_LIGHTNING_STRIKES = 60

local function trackCrater(part: Instance)
	table.insert(activeCraters, part)
	for index = #activeCraters, 1, -1 do
		if not activeCraters[index].Parent then
			table.remove(activeCraters, index)
		end
	end
end

local function buildingFor(part: BasePart): Model?
	local current: Instance? = part
	while current do
		if current:IsA("Model") and current:GetAttribute("Building") == true then
			return current
		end
		current = current.Parent
	end
	return nil
end

-- True when a point lies over the given ground part's footprint, with a small
-- margin. The ground plane is one tile; effects must not spawn off its edge.
local function overGround(part: BasePart, position: Vector3, margin: number): boolean
	local relative = part.CFrame:PointToObjectSpace(position)
	local half = part.Size * 0.5
	return math.abs(relative.X) <= half.X + margin
		and math.abs(relative.Z) <= half.Z + margin
end

local function inSonicBoomWindow(player: Player): boolean
	local last = lastSonicBoomAt[player]
	return last ~= nil and os.clock() - last <= DestructionConfig.SonicBoomImpactWindow
end

-- Explosions are a sonic-boom impact effect. The fallback handles the first
-- frame of a boom before its event reaches the server; a notch dash is far
-- below BoomImpactSpeed, so it never qualifies.
local function boomImpactAllowed(player: Player, velocity: Vector3): boolean
	if inSonicBoomWindow(player) then
		return true
	end
	return FlightService.isBoosting(player) and velocity.Magnitude >= DestructionConfig.BoomImpactSpeed
end

local function debrisFolder(): Folder
	local existing = Workspace:FindFirstChild("CityDebris")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "CityDebris"
	folder.Parent = Workspace
	return folder
end

local function scheduleChunkDespawn(chunk: Part, fire: Fire)
	local shrinkTime = DestructionConfig.DebrisShrinkDuration
	local wait = math.max(DestructionConfig.DebrisLifetime - shrinkTime, 0.1)
	task.delay(wait, function()
		if not chunk.Parent then
			return
		end
		fire:Destroy()
		local info = TweenInfo.new(shrinkTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local tween = TweenService:Create(chunk, info, { Size = chunk.Size * 0.1, Transparency = 1 })
		tween.Completed:Connect(function()
			if chunk.Parent then
				chunk:Destroy()
			end
		end)
		tween:Play()
	end)
end
local function makeChunk(
	parent: Folder,
	source: BasePart,
	size: Vector3,
	cframe: CFrame,
	hitPosition: Vector3,
	inherited: Vector3,
	rng: Random
): Part
	local chunk = Instance.new("Part")
	chunk.Name = "Debris"
	chunk.Shape = Enum.PartType.Block
	chunk.Size = size
	chunk.CFrame = cframe
	chunk.Color = source.Color
	chunk.Material = source.Material
	chunk.Transparency = source.Transparency
	chunk.Reflectance = source.Reflectance
	chunk.Anchored = false
	chunk.CanCollide = true
	chunk.CanTouch = false
	chunk.CanQuery = false
	chunk.TopSurface = Enum.SurfaceType.Smooth
	chunk.BottomSurface = Enum.SurfaceType.Smooth
	chunk.Parent = parent

	-- Every block burns on the way down. The Fire instance is removed after
	-- DebrisFireDuration, which puts it out without touching the block.
	local largest = math.max(size.X, size.Y, size.Z)
	local fire = Instance.new("Fire")
	fire.Name = "DebrisFire"
	fire.Size = math.clamp(
		largest * DestructionConfig.DebrisFireSizeScale,
		DestructionConfig.DebrisFireSizeMin,
		DestructionConfig.DebrisFireSizeMax
	)
	fire.Heat = DestructionConfig.DebrisFireHeat * rng:NextNumber(0.85, 1.15)
	fire.Color = DestructionConfig.DebrisFireColor
	fire.SecondaryColor = DestructionConfig.DebrisFireSecondary
	fire.Parent = chunk
	Debris:AddItem(fire, DestructionConfig.DebrisFireDuration)

	local outward = cframe.Position - hitPosition
	if outward.Magnitude < 1 then
		outward = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0, 1), rng:NextNumber(-1, 1))
	end
	local direction = outward.Unit
	chunk.AssemblyLinearVelocity = direction * rng:NextNumber(DestructionConfig.DebrisOutwardMin, DestructionConfig.DebrisOutwardMax)
		+ Vector3.new(0, rng:NextNumber(DestructionConfig.DebrisUpMin, DestructionConfig.DebrisUpMax), 0)
		+ inherited * DestructionConfig.DebrisInherit
	chunk.AssemblyAngularVelocity = Vector3.new(
		rng:NextNumber(-4, 4),
		rng:NextNumber(-4, 4),
		rng:NextNumber(-4, 4)
	)
	scheduleChunkDespawn(chunk, fire)

	for index = #activeDebris, 1, -1 do
		if not activeDebris[index].Parent then
			table.remove(activeDebris, index)
		end
	end
	table.insert(activeDebris, chunk)
	while #activeDebris > MAX_ACTIVE_DEBRIS do
		local oldest = table.remove(activeDebris, 1)
		if oldest and oldest.Parent then
			oldest:Destroy()
		end
	end
	return chunk
end

-- Fit a grid of cells into the remaining per-building budget. Divisions are
-- scaled down together so the blocks stay roughly cubic instead of becoming
-- long slabs.
local function fitDivisions(divX: number, divY: number, divZ: number, budget: number): (number, number, number)
	local total = divX * divY * divZ
	if total <= budget then
		return divX, divY, divZ
	end
	local scale = (budget / total) ^ (1 / 3)
	divX = math.max(1, math.floor(divX * scale))
	divY = math.max(1, math.floor(divY * scale))
	divZ = math.max(1, math.floor(divZ * scale))
	while divX * divY * divZ > budget do
		if divX >= divY and divX >= divZ and divX > 1 then
			divX -= 1
		elseif divY >= divZ and divY > 1 then
			divY -= 1
		elseif divZ > 1 then
			divZ -= 1
		else
			break
		end
	end
	return divX, divY, divZ
end

-- Pick a random rectangular box for a grid cell. Most are small. Each axis is
-- rolled independently, so the result is a box, never a sphere.
local function randomChunkSize(cell: Vector3, partSize: Vector3, rng: Random): Vector3
	local small = rng:NextNumber() < DestructionConfig.ChunkSmallShare
	local minScale = if small then DestructionConfig.ChunkSmallScaleMin else DestructionConfig.ChunkMediumScaleMin
	local maxScale = if small then DestructionConfig.ChunkSmallScaleMax else DestructionConfig.ChunkMediumScaleMax
	local function axis(cellAxis: number, maxAxis: number): number
		local size = cellAxis * rng:NextNumber(minScale, maxScale)
		local floor = math.min(DestructionConfig.ChunkMinEdge, maxAxis)
		return math.clamp(size, floor, maxAxis)
	end
	return Vector3.new(axis(cell.X, partSize.X), axis(cell.Y, partSize.Y), axis(cell.Z, partSize.Z))
end

-- Random box size from absolute ranges, rolled per axis.
local function randomBoxSize(
	rng: Random,
	smallShare: number,
	smallMin: number,
	smallMax: number,
	mediumMin: number,
	mediumMax: number
): Vector3
	local small = rng:NextNumber() < smallShare
	local minSize = if small then smallMin else mediumMin
	local maxSize = if small then smallMax else mediumMax
	return Vector3.new(
		rng:NextNumber(minSize, maxSize),
		rng:NextNumber(minSize, maxSize),
		rng:NextNumber(minSize, maxSize)
	)
end

-- Ground chunks have no grid, so their size comes from absolute ranges.
local function randomGroundChunkSize(rng: Random): Vector3
	return randomBoxSize(
		rng,
		DestructionConfig.GroundDebrisSmallShare,
		DestructionConfig.GroundDebrisSmallMin,
		DestructionConfig.GroundDebrisSmallMax,
		DestructionConfig.GroundDebrisMediumMin,
		DestructionConfig.GroundDebrisMediumMax
	)
end

-- Building-cluster chunks use the same 70/30 split as ground debris.
local function randomClusterChunkSize(rng: Random): Vector3
	return randomBoxSize(
		rng,
		DestructionConfig.ClusterDebrisSmallShare,
		DestructionConfig.ClusterDebrisSmallMin,
		DestructionConfig.ClusterDebrisSmallMax,
		DestructionConfig.ClusterDebrisMediumMin,
		DestructionConfig.ClusterDebrisMediumMax
	)
end

-- Boulders blasted out of an asteroid crater are larger on average.
local function randomAsteroidChunkSize(rng: Random): Vector3
	return randomBoxSize(
		rng,
		DestructionConfig.AsteroidDebrisSmallShare,
		DestructionConfig.AsteroidDebrisSmallMin,
		DestructionConfig.AsteroidDebrisSmallMax,
		DestructionConfig.AsteroidDebrisMediumMin,
		DestructionConfig.AsteroidDebrisMediumMax
	)
end

local function randomTilt(rng: Random): CFrame
	return CFrame.Angles(
		rng:NextNumber(-DestructionConfig.ChunkTiltMax, DestructionConfig.ChunkTiltMax),
		rng:NextNumber(-DestructionConfig.ChunkTiltMax, DestructionConfig.ChunkTiltMax),
		rng:NextNumber(-DestructionConfig.ChunkTiltMax, DestructionConfig.ChunkTiltMax)
	)
end

-- A visual blast with a short lived point light, so explosions read as bright
-- and powerful rather than a flat fireball.
local function blast(position: Vector3, radius: number, scale: number, flashColor: Color3?)
	local explosion = Instance.new("Explosion")
	explosion.BlastPressure = 0
	explosion.BlastRadius = radius
	explosion.DestroyJointRadiusPercent = 0
	explosion.Position = position
	explosion.Visible = true
	explosion.Parent = Workspace

	local flash = Instance.new("Part")
	flash.Name = "ExplosionFlash"
	flash.Size = Vector3.new(1, 1, 1)
	flash.Transparency = 1
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanTouch = false
	flash.CanQuery = false
	flash.CFrame = CFrame.new(position)
	local light = Instance.new("PointLight")
	light.Color = flashColor or Color3.fromRGB(255, 170, 80)
	light.Brightness = DestructionConfig.ExplosionFlashBrightness * scale
	light.Range = DestructionConfig.ExplosionFlashRange * scale
	light.Parent = flash
	flash.Parent = Workspace
	Debris:AddItem(flash, DestructionConfig.ExplosionFlashLifetime)
end

-- A crater is a small model: a dark floor disc, sloped wall plates that meet
-- the floor and rise to a raised lip, broken rim blocks, and a faint scorch
-- ring. It works on the ground and on a building face.
local function craterModel(position: Vector3, normal: Vector3, radius: number, color: Color3, lifetime: number): Model
	local up = normal
	if up.Magnitude < 0.01 then
		up = Vector3.yAxis
	else
		up = up.Unit
	end
	local ref = if math.abs(up.Y) > 0.95 then Vector3.zAxis else Vector3.yAxis
	local right = up:Cross(ref)
	if right.Magnitude < 0.01 then
		right = up:Cross(Vector3.xAxis)
	end
	right = right.Unit
	local forward = right:Cross(up).Unit
	local depth = math.min(radius * DestructionConfig.CraterDepthScale, DestructionConfig.CraterMaxDepth)
	depth = math.max(2, depth)
	local dark = color:Lerp(Color3.new(0, 0, 0), 0.62)
	local rimColor = color:Lerp(Color3.new(0, 0, 0), 0.35)
	local model = Instance.new("Model")
	model.Name = "Crater"

	local function addPart(name: string, size: Vector3, cframe: CFrame, partColor: Color3): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = cframe
		part.Color = partColor
		part.Material = Enum.Material.Slate
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = model
		return part
	end

	-- The dark floor reads as the bottom of the bowl.
	addPart(
		"CraterFloor",
		Vector3.new(0.6, radius * 2.02, radius * 2.02),
		CFrame.fromMatrix(position + up * 0.06, up, right, forward),
		dark
	)
	-- A darker inner disc deepens the centre without blocking the view.
	local shadow = addPart(
		"CraterShadow",
		Vector3.new(0.4, radius * 1.35, radius * 1.35),
		CFrame.fromMatrix(position + up * 0.12, up, right, forward),
		Color3.new(0, 0, 0)
	)
	shadow.Transparency = 0.18
	local core = addPart(
		"CraterCore",
		Vector3.new(0.3, radius * 0.8, radius * 0.8),
		CFrame.fromMatrix(position + up * 0.18, up, right, forward),
		Color3.new(0, 0, 0)
	)
	core.Transparency = 0.04

	-- A broken ejecta lip: random blocks of different heights around the rim
	-- with gaps between them, so the dark floor stays visible from outside.
	local rng = Random.new()
	local rimCount = math.max(14, DestructionConfig.CraterRimChunks * 2)
	for index = 1, rimCount do
		local angle = (index - 0.5) / rimCount * math.pi * 2 + rng:NextNumber(-0.14, 0.14)
		local direction = right * math.cos(angle) + forward * math.sin(angle)
		local chunkWidth = radius * rng:NextNumber(0.13, 0.27)
		local chunkHeight = depth * rng:NextNumber(0.25, 0.8)
		addPart(
			"CraterRim",
			Vector3.new(
				chunkWidth * rng:NextNumber(0.9, 1.5),
				chunkHeight,
				chunkWidth * rng:NextNumber(0.9, 1.5)
			),
			CFrame.new(
				position
					+ direction * radius * rng:NextNumber(0.92, 1.14)
					+ up * (chunkHeight * 0.35)
			)
				* CFrame.Angles(
					rng:NextNumber(-0.25, 0.25),
					rng:NextNumber(0, math.pi * 2),
					rng:NextNumber(-0.25, 0.25)
				),
			rimColor
		)
	end

	-- A low inner ring hints at the bowl wall without fencing it off.
	for index = 1, 14 do
		local angle = (index - 0.5) / 14 * math.pi * 2
		local direction = right * math.cos(angle) + forward * math.sin(angle)
		local wallWidth = math.pi * 2 * radius * 0.78 / 14 * 1.4
		addPart(
			"CraterLip",
			Vector3.new(wallWidth, depth * 0.12, radius * 0.05),
			CFrame.lookAt(
				position + direction * radius * 0.78 + up * (depth * 0.06),
				position + direction * radius * 0.78 + up * (depth * 0.06) + direction,
				up
			),
			dark
		)
	end

	-- A faint scorch ring outside the lip.
	local scorch = addPart(
		"CraterScorch",
		Vector3.new(0.18, radius * 1.8, radius * 1.8),
		CFrame.fromMatrix(position + up * 0.03, up, right, forward),
		Color3.new(0, 0, 0)
	)
	scorch.Transparency = 0.7

	model.Parent = debrisFolder()
	Debris:AddItem(model, lifetime)
	trackCrater(model)
	return model
end

-- Nearest point on the struck part to the player, so the burst lands on the
-- face that was actually hit.
local function buildingSurfacePoint(part: BasePart, position: Vector3): Vector3
	local localPosition = part.CFrame:PointToObjectSpace(position)
	local half = part.Size * 0.5
	local clamped = Vector3.new(
		math.clamp(localPosition.X, -half.X, half.X),
		math.clamp(localPosition.Y, -half.Y, half.Y),
		math.clamp(localPosition.Z, -half.Z, half.Z)
	)
	return part.CFrame:PointToWorldSpace(clamped)
end

-- Full demolition, used by the enhanced sonic boom. `notify` lets the chain
-- stay quiet: the enhanced event already shakes the screen.
local function demolishBuilding(model: Model, hitPosition: Vector3, playerVelocity: Vector3, notify: boolean)
	if not model.Parent or destroyed[model] then
		return
	end
	destroyed[model] = true

	local folder = debrisFolder()
	local rng = Random.new()
	local remaining = DestructionConfig.MaxChunks

	for _, descendant in model:GetDescendants() do
		if remaining <= 0 then
			break
		end
		if not descendant:IsA("BasePart") then
			continue
		end
		local part = descendant
		-- Thin decorations (window bands, mullions, roof units) are skipped so
		-- the block budget goes to the structure that reads as the collapse.
		if not part.CanCollide or part:GetAttribute("Destructible") == false then
			continue
		end
		local target = DestructionConfig.ChunkSize
		local divX = math.clamp(math.round(part.Size.X / target), 1, DestructionConfig.MaxChunkDivisions)
		local divY = math.clamp(math.round(part.Size.Y / target), 1, DestructionConfig.MaxChunkDivisions)
		local divZ = math.clamp(math.round(part.Size.Z / target), 1, DestructionConfig.MaxChunkDivisions)
		divX, divY, divZ = fitDivisions(divX, divY, divZ, remaining)
		local cell = Vector3.new(part.Size.X / divX, part.Size.Y / divY, part.Size.Z / divZ)
		for ix = 1, divX do
			for iy = 1, divY do
				for iz = 1, divZ do
					if remaining <= 0 then
						break
					end
					remaining -= 1
					local offset = Vector3.new(
						(ix - (divX + 1) / 2) * cell.X,
						(iy - (divY + 1) / 2) * cell.Y,
						(iz - (divZ + 1) / 2) * cell.Z
					)
					local jitter = Vector3.new(
						rng:NextNumber(-1, 1) * cell.X * DestructionConfig.ChunkJitter,
						rng:NextNumber(-1, 1) * cell.Y * DestructionConfig.ChunkJitter,
						rng:NextNumber(-1, 1) * cell.Z * DestructionConfig.ChunkJitter
					)
					makeChunk(
						folder,
						part,
						randomChunkSize(cell, part.Size, rng),
						part.CFrame * CFrame.new(offset + jitter) * randomTilt(rng),
						hitPosition,
						playerVelocity,
						rng
					)
				end
			end
		end
	end

	blast(hitPosition + Vector3.new(0, DestructionConfig.ExplosionPositionLift, 0), DestructionConfig.ExplosionRadius, 2)
	model:Destroy()
	if notify then
		Net.fireAll(Net.Events.CityCrash, hitPosition, 2.5, "building")
	end
	print("[Skyline] Building shattered into debris.")
end

-- Normal crash: blow a burst of chunks out of the struck face only, leaving
-- the building standing.
local function explodeBuildingSide(model: Model, part: BasePart, playerPosition: Vector3, playerVelocity: Vector3)
	local now = os.clock()
	local last = lastClusterAt[model]
	if last and now - last < DestructionConfig.ClusterCooldown then
		return
	end
	lastClusterAt[model] = now
	-- Track repeated sonic-boom hits on this building. Enough of them and it
	-- comes down entirely.
	local hits = math.min((buildingHits[model] or 0) + 1, DestructionConfig.ClusterHitsToCollapse)
	buildingHits[model] = hits

	local hitPosition = buildingSurfacePoint(part, playerPosition)
	local normal = playerPosition - hitPosition
	if normal.Magnitude < 0.01 then
		normal = hitPosition - part.Position
	end
	if normal.Magnitude < 0.01 then
		normal = Vector3.new(0, 0, 1)
	end
	normal = Vector3.new(normal.X, normal.Y * 0.25, normal.Z)
	if normal.Magnitude < 0.01 then
		normal = Vector3.new(0, 0, 1)
	end
	normal = normal.Unit

	local folder = debrisFolder()
	local rng = Random.new()
	local clusterCenter = hitPosition + normal * 1.5
	local up = if math.abs(normal.Y) > 0.9 then Vector3.zAxis else Vector3.yAxis
	local tangent = normal:Cross(up)
	if tangent.Magnitude < 0.01 then
		tangent = normal:Cross(Vector3.xAxis)
	end
	tangent = tangent.Unit
	local bitangent = normal:Cross(tangent).Unit

	local count = rng:NextInteger(DestructionConfig.ClusterMinChunks, DestructionConfig.ClusterMaxChunks)
	for _ = 1, count do
		local angle = rng:NextNumber(0, math.pi * 2)
		-- Chunks start on the crater lip, not uniform across the face, so they
		-- read as the block that was there turning into debris.
		local ringRadius = DestructionConfig.ClusterRadius * rng:NextNumber(0.45, 1.15)
		local offset = tangent * (math.cos(angle) * ringRadius) + bitangent * (math.sin(angle) * ringRadius)
		local chunk = makeChunk(
			folder,
			part,
			randomClusterChunkSize(rng),
			CFrame.new(clusterCenter + offset) * randomTilt(rng),
			clusterCenter,
			playerVelocity,
			rng
		)
		local outward = offset
		if outward.Magnitude < 0.01 then
			outward = normal
		end
		outward = outward.Unit
		local spread = DestructionConfig.ClusterSpread * rng:NextNumber(0.7, 1.4)
		chunk.AssemblyLinearVelocity = outward * spread
			+ normal * spread * 0.6
			+ Vector3.new(0, DestructionConfig.ClusterUp * rng:NextNumber(0.6, 1.4), 0)
			+ playerVelocity * DestructionConfig.DebrisInherit * 0.5
		chunk.AssemblyAngularVelocity = Vector3.new(
			rng:NextNumber(-1, 1),
			rng:NextNumber(-1, 1),
			rng:NextNumber(-1, 1)
		) * rng:NextNumber(10, 22)
	end

	blast(clusterCenter, DestructionConfig.ClusterExplosionRadius, 1.5)
	craterModel(hitPosition, normal, DestructionConfig.ClusterScorchRadius, part.Color, DestructionConfig.ClusterScorchLifetime)
	Net.fireAll(Net.Events.CityCrash, clusterCenter, 2.2, "building")
	print(`[Skyline] Building side exploded: {count} chunks ({hits}/{DestructionConfig.ClusterHitsToCollapse}).`)

	if hits >= DestructionConfig.ClusterHitsToCollapse then
		buildingHits[model] = nil
		lastClusterAt[model] = nil
		print("[Skyline] Building collapsing after repeated booms.")
		task.delay(DestructionConfig.ClusterCollapseDelay, function()
			if model.Parent and not destroyed[model] then
				demolishBuilding(model, clusterCenter, playerVelocity, true)
			end
		end)
	end
end

-- F takeoff: a small cluster of blasts left behind the player. This is a
-- visual show, not damage, so it does not shatter anything.
local function onTakeoffBlastRequest(player: Player, position: any, direction: any)
	if not Validation.isFiniteVector(position) or not Validation.isFiniteVector(direction) then
		return
	end
	local now = os.clock()
	local last = lastTakeoffBlastAt[player]
	if last and now - last < DestructionConfig.TakeoffBlastCooldown then
		return
	end
	lastTakeoffBlastAt[player] = now

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	if (root.Position - position).Magnitude > 30 then
		return
	end

	local behind = Vector3.new(direction.X, 0, direction.Z)
	if behind.Magnitude < 0.01 then
		behind = Vector3.new(0, 0, 1)
	end
	behind = behind.Unit
	local lateral = Vector3.new(-behind.Z, 0, behind.X)
	local rng = Random.new()

	for _ = 1, DestructionConfig.TakeoffBlastCount do
		local offset = behind * rng:NextNumber(1, DestructionConfig.TakeoffBlastBehind)
			+ lateral * rng:NextNumber(-DestructionConfig.TakeoffBlastSpread, DestructionConfig.TakeoffBlastSpread) * 0.5
		local scale = rng:NextNumber(0.7, 1.2)
		blast(
			position + offset + Vector3.new(0, DestructionConfig.TakeoffBlastRadius * 0.2, 0),
			DestructionConfig.TakeoffBlastRadius * scale,
			1.2 * scale
		)
	end
	Net.fireAll(Net.Events.TakeoffBlast, position)
end

-- Flatten every building inside the asteroid's radius, nearest first. The
-- small delay per building makes the shockwave read as it spreads instead of
-- popping the whole district in one frame.
local function demolishArea(center: Vector3, radius: number, limit: number): number
	local world = cityWorld
	if not world then
		return 0
	end

	local found: { { model: Model, distance: number } } = {}
	for _, descendant in world:GetDescendants() do
		if not descendant:IsA("Model") or descendant:GetAttribute("Building") ~= true then
			continue
		end
		if destroyed[descendant] then
			continue
		end
		local box = descendant:GetBoundingBox()
		local distance = (box.Position - center).Magnitude
		if distance > radius then
			continue
		end
		table.insert(found, { model = descendant, distance = distance })
	end
	table.sort(found, function(a, b)
		return a.distance < b.distance
	end)

	local count = 0
	for index = 1, math.min(#found, limit) do
		local target = found[index].model
		local distance = found[index].distance
		count += 1
		local delay = math.min(distance / 700, DestructionConfig.AsteroidMaxDelay)
		task.delay(delay, function()
			if target.Parent and not destroyed[target] then
				demolishBuilding(target, center, Vector3.new(0, -160, 0), false)
			end
		end)
	end
	return count
end

-- The asteroid has landed. Fire a central blast and a ring of secondary ones,
-- carve a crater with boulders, and flatten the district around the point.
local function asteroidImpact(center: Vector3, size: number)
	local rng = Random.new()
	local radius = size * DestructionConfig.AsteroidDestroyRadiusScale
	local folder = debrisFolder()

	blast(center + Vector3.new(0, size * 0.25, 0), radius * 0.8, DestructionConfig.AsteroidExplosionScale)
	for _ = 1, 6 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local offset = Vector3.new(math.cos(angle), rng:NextNumber(-0.15, 0.3), math.sin(angle))
			* radius
			* rng:NextNumber(0.25, 0.65)
		blast(
			center + offset,
			radius * rng:NextNumber(0.2, 0.45),
			DestructionConfig.AsteroidExplosionScale * rng:NextNumber(0.45, 0.8)
		)
	end

	local source = groundSource
	if source and source.Parent then
		local groundTop = source.Position.Y + source.Size.Y / 2
		local craterCenter = Vector3.new(center.X, groundTop, center.Z)
		local craterRadius = math.min(
			size * DestructionConfig.AsteroidCraterRadiusScale,
			DestructionConfig.AsteroidMaxCraterRadius
		)

		craterModel(craterCenter, Vector3.yAxis, craterRadius, source.Color, DestructionConfig.AsteroidCraterLifetime)

		for _ = 1, DestructionConfig.AsteroidDebrisCount do
			local angle = rng:NextNumber(0, math.pi * 2)
			-- Boulders start on the crater lip and are thrown outward.
			local distance = craterRadius * rng:NextNumber(0.2, 1.0)
			local offset = Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
			local chunkSize = randomAsteroidChunkSize(rng)
			local cframe = CFrame.new(craterCenter + offset + Vector3.new(0, chunkSize.Y * 0.5, 0)) * randomTilt(rng)
			local chunk = makeChunk(folder, source, chunkSize, cframe, craterCenter, Vector3.new(0, -200, 0), rng)
			-- Throw the boulders much harder than ordinary crash debris.
			chunk.AssemblyLinearVelocity = offset.Unit * rng:NextNumber(70, 160)
				+ Vector3.new(0, rng:NextNumber(50, 120), 0)
			chunk.AssemblyAngularVelocity = Vector3.new(
				rng:NextNumber(-1, 1),
				rng:NextNumber(-1, 1),
				rng:NextNumber(-1, 1)
			) * rng:NextNumber(12, 28)
		end
	end

	local demolished = demolishArea(center, radius, DestructionConfig.AsteroidMaxBuildings)
	Net.fireAll(Net.Events.AsteroidImpact, center, radius, size)
	print(`[Skyline] Asteroid impact: size {math.floor(size)}, {demolished} buildings destroyed.`)
end

-- Drop a randomly sized rock from high above the target. It starts beyond the
-- target along the caster's aim line, so the fall arcs into view from the sky
-- instead of dropping straight down onto the camera.
local function spawnAsteroid(target: Vector3, from: Vector3, size: number)
	local rng = Random.new()

	local toTarget = target - from
	local flat = Vector3.new(toTarget.X, 0, toTarget.Z)
	if flat.Magnitude < 1 then
		flat = Vector3.new(0, 0, -1)
	else
		flat = flat.Unit
	end
	local side = Vector3.new(-flat.Z, 0, flat.X)
	local spawn = target
		+ flat * DestructionConfig.AsteroidSpawnAhead
		+ side * rng:NextNumber(-DestructionConfig.AsteroidDrift, DestructionConfig.AsteroidDrift)
		+ Vector3.new(0, DestructionConfig.AsteroidSpawnHeight, 0)

	local boulder = Instance.new("Model")
	boulder.Name = "Asteroid"

	local core = Instance.new("Part")
	core.Name = "BoulderCore"
	core.Shape = if rng:NextNumber() < 0.5 then Enum.PartType.Ball else Enum.PartType.Block
	core.Size = Vector3.new(
		size * rng:NextNumber(0.85, 1.1),
		size * rng:NextNumber(0.78, 1.12),
		size * rng:NextNumber(0.85, 1.1)
	)
	core.CFrame = CFrame.new(spawn)
		* CFrame.Angles(rng:NextNumber(0, math.pi * 2), rng:NextNumber(0, math.pi * 2), rng:NextNumber(0, math.pi * 2))
	core.Anchored = true
	core.CanCollide = false
	core.CanTouch = false
	core.CanQuery = false
	core.Material = Enum.Material.Slate
	core.Color = DestructionConfig.AsteroidColor
	core.Parent = boulder

	-- Overlapping lumps break the sphere silhouette into a rough boulder. They
	-- are welded to the anchored core, so the fall tween carries the whole rock.
	for _ = 1, DestructionConfig.AsteroidLumpCount do
		local lump = Instance.new("Part")
		lump.Name = "BoulderLump"
		lump.Shape = if rng:NextNumber() < 0.5 then Enum.PartType.Ball else Enum.PartType.Block
		local lumpSize = size * rng:NextNumber(0.28, 0.62)
		lump.Size = Vector3.new(
			lumpSize,
			lumpSize * rng:NextNumber(0.62, 1.05),
			lumpSize * rng:NextNumber(0.62, 1.05)
		)
		local offset = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.8, 0.9), rng:NextNumber(-1, 1))
		if offset.Magnitude < 0.01 then
			offset = Vector3.new(1, 0, 0)
		end
		offset = offset.Unit * size * rng:NextNumber(0.28, 0.46)
		lump.CFrame = core.CFrame
			* CFrame.new(offset)
			* CFrame.Angles(rng:NextNumber(0, math.pi * 2), rng:NextNumber(0, math.pi * 2), rng:NextNumber(0, math.pi * 2))
		lump.Anchored = false
		lump.Massless = true
		lump.CanCollide = false
		lump.CanTouch = false
		lump.CanQuery = false
		lump.Material = Enum.Material.Slate
		-- Vary each lump a shade darker so the rock has depth.
		lump.Color = DestructionConfig.AsteroidColor:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.18))
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = core
		weld.Part1 = lump
		weld.Parent = lump
		lump.Parent = boulder
	end

	boulder.PrimaryPart = core
	boulder.Parent = Workspace

	local fire = Instance.new("Fire")
	fire.Name = "AsteroidFire"
	fire.Size = size * 0.8
	fire.Heat = 14
	fire.Color = Color3.fromRGB(255, 140, 48)
	fire.SecondaryColor = Color3.fromRGB(255, 232, 150)
	fire.Parent = core

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 150, 60)
	light.Brightness = 8
	light.Range = size * 2.6
	light.Parent = core

	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, size * 0.45, 0)
	top.Parent = core
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -size * 0.45, 0)
	bottom.Parent = core
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Lifetime = 0.75
	trail.MinLength = 4
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.55, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 236, 170)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 140, 48)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 20, 0)),
	})
	trail.LightEmission = 1
	trail.Parent = core

	table.insert(activeAsteroids, boulder)
	local generation = cityGeneration
	local fall = TweenService:Create(
		core,
		TweenInfo.new(DestructionConfig.AsteroidFallTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{
			CFrame = CFrame.new(target)
				* CFrame.Angles(rng:NextNumber(0, math.pi * 2), rng:NextNumber(0, math.pi * 2), rng:NextNumber(0, math.pi * 2)),
		}
	)
	fall:Play()
	fall.Completed:Once(function()
		if not boulder.Parent then
			return
		end
		boulder:Destroy()
		for index = #activeAsteroids, 1, -1 do
			if activeAsteroids[index] == boulder then
				table.remove(activeAsteroids, index)
			end
		end
		if generation ~= cityGeneration then
			return
		end
		asteroidImpact(target, size)
	end)
end

local function onAsteroidRequest(player: Player, target: any)
	if not Validation.isFiniteVector(target) then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	if (root.Position - target).Magnitude > DestructionConfig.AsteroidMaxTargetDistance then
		return
	end
	-- Never accept a point thrown far into the sky above the caster.
	if target.Y > root.Position.Y + 500 then
		return
	end
	if #activeAsteroids >= DestructionConfig.AsteroidMaxActive then
		return
	end

	local now = os.clock()
	local last = lastAsteroidAt[player]
	if last and now - last < DestructionConfig.AsteroidCooldown then
		return
	end
	lastAsteroidAt[player] = now
	Net.fireClient(player, Net.Events.AsteroidAccepted)

	-- Pick the size now so the warning can show it. The rock itself drops after
	-- the spark, and the strike is cancelled if the city is reset.
	local from = root.Position
	local rng = Random.new()
	local size = rng:NextNumber(DestructionConfig.AsteroidMinSize, DestructionConfig.AsteroidMaxSize)
	local generation = cityGeneration
	local warningTime = DestructionConfig.AsteroidTelegraphTime
		+ DestructionConfig.AsteroidFallTime
		+ DestructionConfig.AsteroidSkyLinger
	Net.fireAll(Net.Events.AsteroidIncoming, target, size, warningTime, player.UserId)
	task.delay(DestructionConfig.AsteroidTelegraphTime, function()
		if generation ~= cityGeneration then
			return
		end
		spawnAsteroid(target, from, size)
	end)
end

-- C skill: bolts are raycast down from the cloud layer, so each one lands on
-- whatever is actually beneath it: a roof, a wall, a tower or the street.
local function lightningContact(aim: Vector3): (Vector3?, Vector3?, BasePart?)
	local world = cityWorld
	if not world then
		return nil, nil, nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { world }
	params.IgnoreWater = true
	local height = DestructionConfig.LightningStrikeHeight
	local origin = Vector3.new(aim.X, aim.Y + height, aim.Z)
	local result = Workspace:Raycast(origin, Vector3.new(0, -(height + 300), 0), params)
	if not result then
		return nil, nil, nil
	end
	return result.Position, result.Normal, result.Instance
end

local function lightningBuildingHit(model: Model, point: Vector3)
	if not model.Parent or destroyed[model] then
		return
	end
	local hits = math.min((buildingHits[model] or 0) + 1, DestructionConfig.ClusterHitsToCollapse)
	buildingHits[model] = hits
	if hits >= DestructionConfig.ClusterHitsToCollapse then
		buildingHits[model] = nil
		task.delay(DestructionConfig.ClusterCollapseDelay, function()
			if model.Parent and not destroyed[model] then
				demolishBuilding(model, point, Vector3.new(0, -120, 0), false)
			end
		end)
	end
end

-- The blast reaches past the contact point: nearby buildings inside
-- LightningBlastRadius take a hit too, nearest first.
local function lightningHitNearby(center: Vector3, direct: Model?, radius: number?, maxBuildings: number?)
	local world = cityWorld
	if not world then
		return
	end
	local reach = radius or DestructionConfig.LightningBlastRadius
	local limit = maxBuildings or DestructionConfig.LightningMaxSideBuildings
	local found: { { model: Model, distance: number } } = {}
	for _, descendant in world:GetDescendants() do
		if not descendant:IsA("Model") or descendant:GetAttribute("Building") ~= true then
			continue
		end
		if descendant == direct or destroyed[descendant] then
			continue
		end
		local distance = (descendant:GetBoundingBox().Position - center).Magnitude
		if distance <= reach then
			table.insert(found, { model = descendant, distance = distance })
		end
	end
	table.sort(found, function(a, b)
		return a.distance < b.distance
	end)
	for index = 1, math.min(#found, limit) do
		lightningBuildingHit(found[index].model, center)
	end
end

local function lightningImpact(point: Vector3, normal: Vector3, part: BasePart)
	local surface = if normal.Magnitude > 0.01 then normal.Unit else Vector3.yAxis
	local model = buildingFor(part)
	local source = if model then part else (if part:GetAttribute("Ground") == true then part else groundSource)
	if not source or not source.Parent then
		return
	end
	local rng = Random.new()
	local folder = debrisFolder()
	local radius = DestructionConfig.LightningCraterRadius
	local color = source.Color

	blast(
		point + surface * 2,
		DestructionConfig.LightningBlastRadius,
		DestructionConfig.LightningExplosionScale,
		Color3.fromRGB(190, 220, 255)
	)
	craterModel(point, surface, radius, color, DestructionConfig.LightningCraterLifetime)

	local up = if math.abs(surface.Y) > 0.9 then Vector3.zAxis else Vector3.yAxis
	local tangent = surface:Cross(up)
	if tangent.Magnitude < 0.01 then
		tangent = surface:Cross(Vector3.xAxis)
	end
	tangent = tangent.Unit
	local bitangent = surface:Cross(tangent).Unit

	for _ = 1, DestructionConfig.LightningDebrisCount do
		local angle = rng:NextNumber(0, math.pi * 2)
		local radial = tangent * math.cos(angle) + bitangent * math.sin(angle)
		local offset = radial * radius * rng:NextNumber(0.2, 1)
		local size = if model then randomClusterChunkSize(rng) else randomGroundChunkSize(rng)
		local cframe = CFrame.new(point + offset + surface * 0.6) * randomTilt(rng)
		local chunk = makeChunk(folder, source, size, cframe, point, Vector3.new(0, -80, 0), rng)
		chunk.AssemblyLinearVelocity = radial * rng:NextNumber(45, 100)
			+ surface * rng:NextNumber(30, 70)
			+ Vector3.new(0, rng:NextNumber(26, 80), 0)
		chunk.AssemblyAngularVelocity = Vector3.new(
			rng:NextNumber(-1, 1),
			rng:NextNumber(-1, 1),
			rng:NextNumber(-1, 1)
		) * rng:NextNumber(18, 34)
	end

	Net.fireAll(Net.Events.LightningStrike, point, surface, if model then "building" else "ground")

	if model then
		lightningBuildingHit(model, point)
	end
	lightningHitNearby(point, model)
end

local function onLightningRequest(player: Player, target: any)
	if not Validation.isFiniteVector(target) then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	if (root.Position - target).Magnitude > DestructionConfig.LightningMaxTargetDistance then
		return
	end
	if target.Y > root.Position.Y + 600 then
		return
	end
	if activeLightning >= DestructionConfig.LightningMaxActive then
		return
	end

	local now = os.clock()
	local last = lastLightningAt[player]
	if last and now - last < DestructionConfig.LightningCooldown then
		return
	end
	lastLightningAt[player] = now
	activeLightning += 1
	Net.fireClient(player, Net.Events.LightningAccepted)

	local rng = Random.new()
	local radius = DestructionConfig.LightningBarrageRadius
	local duration = DestructionConfig.LightningBarrageDuration
	local telegraph = DestructionConfig.LightningTelegraphTime
	local generation = cityGeneration
	local warningTime = telegraph
		+ duration
		+ DestructionConfig.LightningSkyLinger
	Net.fireAll(
		Net.Events.LightningIncoming,
		target,
		radius,
		warningTime,
		player.UserId,
		telegraph + duration
	)

	-- One bolt every StrikeIntervalMin..Max seconds for the whole duration.
	-- The first bolt lands on the aimed spot; every later one picks a random
	-- point inside the barrage radius, so the storm keeps moving instead of
	-- dumping every bolt at once.
	local strikes = 0
	local function strike(aim: Vector3, delay: number)
		strikes += 1
		task.delay(math.max(delay, 0.1), function()
			if generation ~= cityGeneration then
				return
			end
			local point, normal, part = lightningContact(aim)
			if point and normal and part then
				lightningImpact(point, normal, part)
			end
		end)
	end

	strike(target, telegraph)
	local elapsed = 0
	while elapsed < duration and strikes < MAX_LIGHTNING_STRIKES do
		local interval = math.max(
			rng:NextNumber(
				DestructionConfig.LightningStrikeIntervalMin,
				DestructionConfig.LightningStrikeIntervalMax
			),
			0.05
		)
		-- Stop before the end instead of squeezing a final bolt a few
		-- milliseconds after the previous one.
		local nextElapsed = elapsed + interval
		if nextElapsed > duration then
			break
		end
		elapsed = nextElapsed
		local spread = radius * math.sqrt(rng:NextNumber(0.02, 1))
		local angle = rng:NextNumber(0, math.pi * 2)
		strike(
			Vector3.new(
				target.X + math.cos(angle) * spread,
				target.Y,
				target.Z + math.sin(angle) * spread
			),
			telegraph + elapsed
		)
	end

	-- Free the shared storm slot just after the last bolt. The sky keeps its
	-- own linger, but a third player should not wait on a finished storm. A
	-- reset already cleared the counter, so a stale timer must not free a slot
	-- that now belongs to a newer storm.
	task.delay(telegraph + duration + 0.5, function()
		if generation ~= cityGeneration then
			return
		end
		activeLightning = math.max(0, activeLightning - 1)
	end)
	print(string.format("[Skyline] Lightning storm: %d strikes over %.0fs.", strikes, duration))
end

local function realityChunks(point: Vector3, normal: Vector3, source: BasePart, count: number, spread: number)
	local rng = Random.new()
	local folder = debrisFolder()
	local up = if math.abs(normal.Y) > 0.9 then Vector3.zAxis else Vector3.yAxis
	local tangent = normal:Cross(up)
	if tangent.Magnitude < 0.01 then
		tangent = normal:Cross(Vector3.xAxis)
	end
	tangent = tangent.Unit
	local bitangent = normal:Cross(tangent).Unit
	for _ = 1, count do
		local angle = rng:NextNumber(0, math.pi * 2)
		local radial = tangent * math.cos(angle) + bitangent * math.sin(angle)
		local offset = radial * spread * rng:NextNumber(0.1, 1)
		local size = if source:GetAttribute("Ground") == true
			then randomGroundChunkSize(rng)
			else randomClusterChunkSize(rng)
		local chunk = makeChunk(folder, source, size, CFrame.new(point + offset), point, Vector3.new(0, -80, 0), rng)
		chunk.AssemblyLinearVelocity = radial * rng:NextNumber(45, 105)
			+ normal * rng:NextNumber(30, 70)
			+ Vector3.new(0, rng:NextNumber(25, 75), 0)
	end
end

local function realityContact(point: Vector3): (Vector3?, Vector3?, BasePart?)
	local world = cityWorld
	if not world then
		return nil, nil, nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { world }
	params.IgnoreWater = true
	local origin = Vector3.new(point.X, point.Y + 220, point.Z)
	local result = Workspace:Raycast(origin, Vector3.new(0, -460, 0), params)
	if not result then
		return nil, nil, nil
	end
	return result.Position, result.Normal, result.Instance
end

local function realityImpact(point: Vector3, normal: Vector3, part: BasePart, final: boolean)
	local surface = if normal.Magnitude > 0.01 then normal.Unit else Vector3.yAxis
	local model = buildingFor(part)
	local source = if model then part else (if part:GetAttribute("Ground") == true then part else groundSource)
	if not source or not source.Parent then
		return
	end
	local radius = if final then DestructionConfig.RealityBreakFinalRadius else DestructionConfig.RealityBreakBlastRadius
	local scale = if final then DestructionConfig.RealityBreakFinalScale else DestructionConfig.RealityBreakExplosionScale
	local crater = if final then DestructionConfig.RealityBreakFinalCraterRadius else DestructionConfig.RealityBreakCraterRadius
	blast(point + surface * 2, radius, scale, Color3.fromRGB(255, 250, 228))
	craterModel(point, surface, crater, source.Color, DestructionConfig.RealityBreakCraterLifetime)
	realityChunks(point, surface, source, if final then 50 else 18, crater)
	if model then
		lightningBuildingHit(model, point)
	end
	lightningHitNearby(
		point,
		model,
		radius,
		if final then DestructionConfig.RealityBreakFinalMaxBuildings else DestructionConfig.RealityBreakMaxBuildings
	)
	Net.fireAll(Net.Events.RealityBreakHit, point, final)
end

local function onRealityRequest(player: Player, path: any)
	if typeof(path) ~= "table" then
		return
	end
	local points = {}
	for _, point in path do
		if not Validation.isFiniteVector(point) then
			return
		end
		table.insert(points, point)
	end
	local count = #points
	if count < DestructionConfig.RealityBreakMinPoints or count > DestructionConfig.RealityBreakMaxPoints + 2 then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	if (points[1] - root.Position).Magnitude > 120 then
		return
	end
	if activeReality >= DestructionConfig.RealityBreakMaxActive then
		return
	end
	local now = os.clock()
	local last = lastRealityAt[player]
	if last and now - last < DestructionConfig.RealityBreakCooldown then
		return
	end
	lastRealityAt[player] = now
	activeReality += 1
	Net.fireClient(player, Net.Events.RealityBreakAccepted)
	Net.fireAll(Net.Events.RealityBreakIncoming, points, player.UserId)
	local generation = cityGeneration
	-- The client eases into each leg, so an impact lands when the body reaches
	-- that point, not on a fixed interval. The same pure timing functions run
	-- on both sides and keep the explosions under the avatar. The client holds
	-- still through the wind-up first, so every impact waits for it too.
	local elapsed = DestructionConfig.RealityBreakWindUp
	local total = elapsed
	for index = 2, count do
		local leg = index
		local length = (points[leg] - points[leg - 1]).Magnitude
		elapsed += FlightMath.realitySegmentDuration(
			length,
			DestructionConfig.RealityBreakSpeed,
			DestructionConfig.RealityBreakEase
		)
		total = elapsed
		task.delay(elapsed, function()
			if generation ~= cityGeneration then
				return
			end
			local final = leg == count
			local point, normal, part = realityContact(points[leg])
			if point and normal and part then
				realityImpact(point, normal, part, final)
			end
		end)
	end
	-- Movement guard is suspended for the dash so the server does not snap the
	-- body back to its pre-dash position. The tail covers the client's network
	-- latency plus a frame or two after the last leg.
	player:SetAttribute("SkylineRealityBreak", true)
	task.delay(total + 1.0, function()
		-- A reset already cleared the counter and the attribute; a stale timer
		-- must not free a slot or drop the guard for a newer dash.
		if generation ~= cityGeneration then
			return
		end
		activeReality = math.max(0, activeReality - 1)
		if player.Parent then
			player:SetAttribute("SkylineRealityBreak", false)
		end
	end)
end

-- A fast dive into the ground leaves a crater, throws asphalt chunks, and
-- fires a visual-only blast. The ground tiles are anchored and huge, so this
-- carves a crater decal over them rather than shattering the tile itself.
local function groundExplosion(source: BasePart, hitPosition: Vector3, playerVelocity: Vector3)
	local folder = debrisFolder()
	local rng = Random.new()

	craterModel(hitPosition, Vector3.yAxis, DestructionConfig.GroundCraterRadius, source.Color, DestructionConfig.GroundCraterLifetime)

	for _ = 1, DestructionConfig.GroundDebrisCount do
		local angle = rng:NextNumber(0, math.pi * 2)
		-- Chunks start on the crater lip and fly outward, leaving the bowl open.
		local radius = DestructionConfig.GroundCraterRadius * rng:NextNumber(0.3, 1.05)
		local offset = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		local chunkSize = randomGroundChunkSize(rng)
		local cframe = CFrame.new(hitPosition + offset + Vector3.new(0, chunkSize.Y * 0.5, 0)) * randomTilt(rng)
		makeChunk(folder, source, chunkSize, cframe, hitPosition, playerVelocity, rng)
	end

	blast(hitPosition + Vector3.new(0, 2, 0), DestructionConfig.GroundExplosionRadius, 2)
	Net.fireAll(Net.Events.CityCrash, hitPosition, 2, "ground")
	print("[Skyline] Ground exploded on impact.")
end

local function onGroundTouched(part: BasePart, other: BasePart)
	local character = other:FindFirstAncestorOfClass("Model")
	if not character then
		return
	end
	local player = Players:GetPlayerFromCharacter(character)
	if not player then
		return
	end
	if not FlightService.isFlying(player) then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	if not overGround(part, root.Position, 4) then
		return
	end

	local now = os.clock()
	local last = lastGroundCrashAt[player]
	if last and now - last < DestructionConfig.GroundCrashCooldown then
		return
	end

	local velocity = root.AssemblyLinearVelocity
	if velocity.Magnitude < DestructionConfig.GroundCrashSpeed then
		return
	end
	if velocity.Y > -DestructionConfig.GroundCrashDownSpeed then
		return
	end

	lastGroundCrashAt[player] = now
	local groundTop = part.Position.Y + part.Size.Y / 2
	local hitPosition = Vector3.new(root.Position.X, groundTop, root.Position.Z)
	if not boomImpactAllowed(player, velocity) then
		Net.fireAll(Net.Events.CityCrash, hitPosition, 0.7, "bump")
		return
	end
	groundExplosion(part, hitPosition, velocity)
end

-- The client stops flight a probe-distance above the ground, so the server
-- may never see the touchdown. The client reports the hard landing instead;
-- the server re-checks position and speed before spawning anything.
local function onGroundCrashRequest(player: Player, position: any, velocity: any)
	if not Validation.isFiniteVector(position) or not Validation.isFiniteVector(velocity) then
		return
	end
	local source = groundSource
	if not source or not source.Parent then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end

	local groundTop = source.Position.Y + source.Size.Y / 2
	if root.Position.Y > groundTop + 8 then
		return
	end
	if (root.Position - position).Magnitude > 20 then
		return
	end
	if not overGround(source, position, 8) then
		return
	end

	local speed = velocity.Magnitude
	if speed < DestructionConfig.GroundCrashSpeed then
		return
	end
	if velocity.Y > -DestructionConfig.GroundCrashDownSpeed then
		return
	end

	-- The reported impact must match a descent the server itself observed.
	if not FlightService.hadRecentDescent(player, 1.5) then
		return
	end

	local now = os.clock()
	local last = lastGroundCrashAt[player]
	if last and now - last < DestructionConfig.GroundCrashCooldown then
		return
	end
	if not boomImpactAllowed(player, velocity) then
		return
	end

	lastGroundCrashAt[player] = now
	local cap = DestructionConfig.GroundCrashSpeed * 4
	local clamped = if speed > cap then velocity.Unit * cap else velocity
	groundExplosion(source, Vector3.new(root.Position.X, groundTop, root.Position.Z), clamped)
end

local function onTouched(part: BasePart, other: BasePart)
	local model = buildingFor(part)
	if not model or destroyed[model] then
		return
	end

	local character = other:FindFirstAncestorOfClass("Model")
	if not character then
		return
	end
	local player = Players:GetPlayerFromCharacter(character)
	if not player then
		return
	end
	if not FlightService.isFlying(player) then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end

	-- The touch must come from the character at this part, not a stale or
	-- displaced collision elsewhere in the assembly.
	local relative = part.CFrame:PointToObjectSpace(root.Position)
	local half = part.Size * 0.5
	if math.abs(relative.X) > half.X + 6
		or math.abs(relative.Y) > half.Y + 6
		or math.abs(relative.Z) > half.Z + 6
	then
		return
	end

	local now = os.clock()
	local last = lastCrashAt[player]
	if last and now - last < DestructionConfig.CrashCooldown then
		return
	end

	local velocity = root.AssemblyLinearVelocity
	if velocity.Magnitude < DestructionConfig.CrashSpeed then
		return
	end

	lastCrashAt[player] = now
	-- Only a sonic-boom impact explodes something. A normal high-speed bump
	-- still shakes and bounces the body, but leaves the building intact.
	if not boomImpactAllowed(player, velocity) then
		Net.fireAll(Net.Events.CityCrash, part.Position, 0.7, "bump")
		return
	end
	explodeBuildingSide(model, part, root.Position, velocity)
end

local function enhancedSonicBoom(player: Player, position: Vector3, direction: Vector3)
	local center = position + direction * 18
	local rng = Random.new()

	-- A cluster of blasts around the boom point, rather than one flat ball.
	for _ = 1, 5 do
		local offset = Vector3.new(
			rng:NextNumber(-1, 1),
			rng:NextNumber(-0.25, 1),
			rng:NextNumber(-1, 1)
		) * rng:NextNumber(4, 22)
		local scale = rng:NextNumber(0.8, 1.4)
		blast(
			center + offset + Vector3.new(0, DestructionConfig.EnhancedBoomExplosionLift, 0),
			DestructionConfig.EnhancedBoomExplosionRadius * scale,
			2.5 * scale
		)
	end
	Net.fireAll(Net.Events.SonicBoomEnhanced, center, direction, DestructionConfig.EnhancedBoomRadius)

	local world = cityWorld
	if not world then
		return
	end

	local function collect(radius: number, limit: number): { Model }
		local found: { { model: Model, distance: number } } = {}
		for _, descendant in world:GetDescendants() do
			if not descendant:IsA("Model") or descendant:GetAttribute("Building") ~= true then
				continue
			end
			if destroyed[descendant] then
				continue
			end
			local cframe = descendant:GetBoundingBox()
			local distance = (cframe.Position - center).Magnitude
			if distance > radius then
				continue
			end
			table.insert(found, { model = descendant, distance = distance })
		end
		table.sort(found, function(a, b)
			return a.distance < b.distance
		end)
		local models: { Model } = {}
		for index = 1, math.min(#found, limit) do
			table.insert(models, found[index].model)
		end
		return models
	end

	-- Prefer buildings around the boom. If the player is already outside the
	-- city, reach for the nearest ones so the enhanced boom still lands.
	local targets = collect(DestructionConfig.EnhancedBoomRadius, DestructionConfig.EnhancedBoomMaxBuildings)
	if #targets == 0 then
		-- Already outside the city: take the nearest buildings anywhere so the
		-- enhanced boom still has an effect.
		targets = collect(math.huge, DestructionConfig.EnhancedBoomFallbackCount)
	end

	local count = 0
	for _, target in targets do
		count += 1
		local cframe = target:GetBoundingBox()
		local delay = math.min((cframe.Position - center).Magnitude / 500, DestructionConfig.EnhancedBoomMaxDelay)
		task.delay(delay, function()
			if target.Parent and not destroyed[target] then
				demolishBuilding(target, center, direction * 180, false)
			end
		end)
	end
	print(`[Skyline] Enhanced sonic boom: {count} buildings.`)
end

local function onSonicBoom(player: Player, position: any, direction: any)
	if not Validation.isFiniteVector(position) or not Validation.isFiniteVector(direction) then
		return
	end
	if direction.Magnitude < 0.01 then
		return
	end
	if not FlightService.isFlying(player) then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	if (root.Position - position).Magnitude > DestructionConfig.SonicBoomMaxPositionError then
		return
	end
	-- The report only times the effect. A boom is real only when the server
	-- saw a boost cross the sound barrier, and each boost authorizes once.
	if not FlightService.consumeBoomEvidence(player) then
		return
	end
	local now = os.clock()
	local last = lastSonicBoomAt[player]
	if last and now - last < DestructionConfig.SonicBoomCooldown then
		return
	end
	lastSonicBoomAt[player] = now

	local count = (sonicBoomCounts[player] or 0) + 1
	if count > DestructionConfig.BoomStreakToEnhance then
		sonicBoomCounts[player] = 0
		enhancedSonicBoom(player, position, direction.Unit)
	else
		sonicBoomCounts[player] = count
	end
end

local function registerCity(root: Instance)
	for _, descendant in root:GetDescendants() do
		if not descendant:IsA("BasePart") then
			continue
		end
		local part = descendant
		if not part.CanCollide then
			continue
		end
		if part:GetAttribute("Ground") == true then
			if registeredGround[part] then
				continue
			end
			registeredGround[part] = true
			groundSource = groundSource or part
			part.Touched:Connect(function(other: BasePart)
				onGroundTouched(part, other)
			end)
			continue
		end
		if registered[part] then
			continue
		end
		if part:GetAttribute("Destructible") == false then
			continue
		end
		if not buildingFor(part) then
			continue
		end
		registered[part] = true
		part.Touched:Connect(function(other: BasePart)
			onTouched(part, other)
		end)
	end
end

-- Returns true when the player was moved to the plaza. A dead or missing
-- character respawns through AvatarService so the accessory-free description
-- loads and one load per player is enforced there.
local function teleportHome(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		AvatarService.Respawn(player)
		local deadline = os.clock() + 15
		while os.clock() < deadline do
			character = player.Character
			humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if character and humanoid and humanoid.Health > 0 then
				break
			end
			task.wait(0.1)
		end
	end
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	root.CFrame = CFrame.new(DestructionConfig.ResetSpawn)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	if humanoid and humanoid.Health > 0 then
		humanoid:ChangeState(Enum.HumanoidStateType.Landed)
	end
	return true
end

local function resetCity(player: Player)
	local now = os.clock()
	if now - lastResetAt < DestructionConfig.ResetCooldown then
		Net.fireClient(player, Net.Events.Toast, "The city is still settling.", "info")
		return
	end
	lastResetAt = now

	local world = cityWorld
	if not world then
		return
	end

	for _, other in Players:GetPlayers() do
		FlightService.resetFlight(other)
	end
	Net.fireAll(Net.Events.CityReset)

	local existing = world:FindFirstChild("Skyline")
	if existing then
		existing:Destroy()
	end
	table.clear(destroyed)
	table.clear(registered)
	table.clear(registeredGround)
	table.clear(lastCrashAt)
	table.clear(lastGroundCrashAt)
	table.clear(lastClusterAt)
	table.clear(buildingHits)
	table.clear(sonicBoomCounts)
	table.clear(lastSonicBoomAt)
	table.clear(lastTakeoffBlastAt)
	table.clear(lastAsteroidAt)
	table.clear(lastLightningAt)
	table.clear(lastRealityAt)
	-- The resetFlight loop above must clear every player's reality guard before
	-- this bump: older cleanup timers become inert and no longer clear it.
	cityGeneration += 1
	-- Old storms are cancelled by the generation bump. Free their slots now
	-- so a reset player is not locked out while the cleanup timers expire.
	activeLightning = 0
	activeReality = 0
	for _, asteroid in activeAsteroids do
		if asteroid.Parent then
			asteroid:Destroy()
		end
	end
	table.clear(activeAsteroids)
	groundSource = nil
	for _, chunk in activeDebris do
		if chunk.Parent then
			chunk:Destroy()
		end
	end
	table.clear(activeDebris)
	for _, crater in activeCraters do
		if crater.Parent then
			crater:Destroy()
		end
	end
	table.clear(activeCraters)

	local root = CityBuilder.build(world)
	registerCity(root)

	local returned = 0
	local failed = 0
	for _, other in Players:GetPlayers() do
		local ok, moved = pcall(teleportHome, other)
		if ok and moved then
			returned += 1
		else
			failed += 1
			warn(`[Skyline] Reset could not return {other.Name} to the plaza.`)
		end
	end

	if failed == 0 then
		Net.fireAll(Net.Events.Toast, "City rebuilt. Back to the plaza.", "info")
	else
		Net.fireAll(
			Net.Events.Toast,
			`City rebuilt. {returned} at the plaza, {failed} still respawning.`,
			"info"
		)
	end
	print("[Skyline] City rebuilt after a reset.")
end

function DestructionService.init(world: Instance)
	cityWorld = world
	local existing = world:FindFirstChild("Skyline")
	if existing then
		registerCity(existing)
	end

	Net.on(Net.Events.ResetCityRequest, resetCity)
	Net.on(Net.Events.GroundCrashRequest, onGroundCrashRequest)
	Net.on(Net.Events.TakeoffBlastRequest, onTakeoffBlastRequest)
	Net.on(Net.Events.AsteroidRequest, onAsteroidRequest)
	Net.on(Net.Events.LightningRequest, onLightningRequest)
	Net.on(Net.Events.RealityBreakRequest, onRealityRequest)
	Net.on(Net.Events.SonicBoom, onSonicBoom)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastCrashAt[player] = nil
		lastGroundCrashAt[player] = nil
		sonicBoomCounts[player] = nil
		lastSonicBoomAt[player] = nil
		lastTakeoffBlastAt[player] = nil
		lastAsteroidAt[player] = nil
		lastLightningAt[player] = nil
		lastRealityAt[player] = nil
	end)

	-- Touched can be skipped at very high speed, so the same ground crash is
	-- also checked from the player's altitude each frame.
	RunService.Heartbeat:Connect(function()
		local source = groundSource
		if not source or not source.Parent then
			return
		end
		local groundTop = source.Position.Y + source.Size.Y / 2
		for _, player in Players:GetPlayers() do
			if not FlightService.isFlying(player) then
				continue
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not root or not root:IsA("BasePart") then
				continue
			end
			if root.Position.Y > groundTop + 4 then
				continue
			end
			if not overGround(source, root.Position, 8) then
				continue
			end
			local velocity = root.AssemblyLinearVelocity
			if velocity.Magnitude < DestructionConfig.GroundCrashSpeed then
				continue
			end
			if velocity.Y > -DestructionConfig.GroundCrashDownSpeed then
				continue
			end
			local now = os.clock()
			local last = lastGroundCrashAt[player]
			if last and now - last < DestructionConfig.GroundCrashCooldown then
				continue
			end
			lastGroundCrashAt[player] = now
			local hitPosition = Vector3.new(root.Position.X, groundTop, root.Position.Z)
			if not boomImpactAllowed(player, velocity) then
				-- Still send the bump so the client recoils backward, even
				-- though no explosion is allowed.
				Net.fireAll(Net.Events.CityCrash, hitPosition, 0.7, "bump")
				continue
			end
			groundExplosion(source, hitPosition, velocity)
		end
	end)
end

return DestructionService
