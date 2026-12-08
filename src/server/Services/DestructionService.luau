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
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local DestructionConfig = require(Config:WaitForChild("DestructionConfig"))
local Net = require(Shared:WaitForChild("Net"))

local FlightService = require(script.Parent.FlightService)
local CityBuilder = require(script.Parent.CityBuilder)

local DestructionService = {}

local cityWorld: Instance? = nil
local destroyed: { [Model]: boolean } = {}
local registered: { [BasePart]: boolean } = {}
local registeredGround: { [BasePart]: boolean } = {}
local groundSource: BasePart? = nil
local lastCrashAt: { [Player]: number } = {}
local lastGroundCrashAt: { [Player]: number } = {}
local lastResetAt = 0
-- Newest last. Older chunks are culled when the cap is reached, so a busy
-- server cannot accumulate unbounded physics parts.
local activeDebris: { BasePart } = {}
local activeCraters: { BasePart } = {}
local MAX_ACTIVE_DEBRIS = 320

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
	Debris:AddItem(chunk, DestructionConfig.DebrisLifetime)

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

-- Ground chunks have no grid, so their size comes from absolute ranges.
local function randomGroundChunkSize(rng: Random): Vector3
	local small = rng:NextNumber() < DestructionConfig.GroundDebrisSmallShare
	local minSize = if small then DestructionConfig.GroundDebrisSmallMin else DestructionConfig.GroundDebrisMediumMin
	local maxSize = if small then DestructionConfig.GroundDebrisSmallMax else DestructionConfig.GroundDebrisMediumMax
	return Vector3.new(
		rng:NextNumber(minSize, maxSize),
		rng:NextNumber(minSize, maxSize),
		rng:NextNumber(minSize, maxSize)
	)
end

local function randomTilt(rng: Random): CFrame
	return CFrame.Angles(
		rng:NextNumber(-DestructionConfig.ChunkTiltMax, DestructionConfig.ChunkTiltMax),
		rng:NextNumber(-DestructionConfig.ChunkTiltMax, DestructionConfig.ChunkTiltMax),
		rng:NextNumber(-DestructionConfig.ChunkTiltMax, DestructionConfig.ChunkTiltMax)
	)
end

local function shatter(model: Model, hitPosition: Vector3, playerVelocity: Vector3)
	if destroyed[model] then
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

	-- A visual-only blast. BlastPressure 0 means no damage, and no joints are
	-- broken by radius, so only the tagged building comes down.
	local explosion = Instance.new("Explosion")
	explosion.BlastPressure = 0
	explosion.BlastRadius = DestructionConfig.ExplosionRadius
	explosion.DestroyJointRadiusPercent = 0
	explosion.Position = hitPosition + Vector3.new(0, DestructionConfig.ExplosionPositionLift, 0)
	explosion.Visible = true
	explosion.Parent = Workspace

	model:Destroy()
	Net.fireAll(Net.Events.CityCrash, hitPosition, 1)
	print("[Skyline] Building shattered into debris.")
end

-- A fast dive into the ground leaves a crater, throws asphalt chunks, and
-- fires a visual-only blast. The ground tiles are anchored and huge, so this
-- carves a crater decal over them rather than shattering the tile itself.
local function groundExplosion(source: BasePart, hitPosition: Vector3, playerVelocity: Vector3)
	local folder = debrisFolder()
	local rng = Random.new()

	local crater = Instance.new("Part")
	crater.Name = "Crater"
	crater.Shape = Enum.PartType.Cylinder
	crater.Size = Vector3.new(0.4, DestructionConfig.GroundCraterRadius * 2, DestructionConfig.GroundCraterRadius * 2)
	crater.CFrame = CFrame.new(hitPosition + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	crater.Color = source.Color:Lerp(Color3.new(0, 0, 0), 0.5)
	crater.Material = Enum.Material.Slate
	crater.Anchored = true
	crater.CanCollide = false
	crater.CanTouch = false
	crater.CanQuery = false
	crater.TopSurface = Enum.SurfaceType.Smooth
	crater.BottomSurface = Enum.SurfaceType.Smooth
	crater.Parent = folder
	Debris:AddItem(crater, DestructionConfig.GroundCraterLifetime)
	table.insert(activeCraters, crater)
	for index = #activeCraters, 1, -1 do
		if not activeCraters[index].Parent then
			table.remove(activeCraters, index)
		end
	end

	for _ = 1, DestructionConfig.GroundDebrisCount do
		local angle = rng:NextNumber(0, math.pi * 2)
		local radius = rng:NextNumber(2, DestructionConfig.GroundCraterRadius)
		local offset = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		local chunkSize = randomGroundChunkSize(rng)
		local cframe = CFrame.new(hitPosition + offset + Vector3.new(0, chunkSize.Y * 0.5, 0)) * randomTilt(rng)
		makeChunk(folder, source, chunkSize, cframe, hitPosition, playerVelocity, rng)
	end

	local explosion = Instance.new("Explosion")
	explosion.BlastPressure = 0
	explosion.BlastRadius = DestructionConfig.GroundExplosionRadius
	explosion.DestroyJointRadiusPercent = 0
	explosion.Position = hitPosition + Vector3.new(0, 2, 0)
	explosion.Visible = true
	explosion.Parent = Workspace

	Net.fireAll(Net.Events.CityCrash, hitPosition, 1.5)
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
	groundExplosion(part, Vector3.new(root.Position.X, groundTop, root.Position.Z), velocity)
end

-- The client stops flight a probe-distance above the ground, so the server
-- may never see the touchdown. The client reports the hard landing instead;
-- the server re-checks position and speed before spawning anything.
local function onGroundCrashRequest(player: Player, position: any, velocity: any)
	if typeof(position) ~= "Vector3" or typeof(velocity) ~= "Vector3" then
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

	local speed = velocity.Magnitude
	if speed < DestructionConfig.GroundCrashSpeed then
		return
	end
	if velocity.Y > -DestructionConfig.GroundCrashDownSpeed then
		return
	end

	local now = os.clock()
	local last = lastGroundCrashAt[player]
	if last and now - last < DestructionConfig.GroundCrashCooldown then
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
	shatter(model, part.Position, velocity)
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

local function teleportHome(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		player:LoadCharacter()
		character = player.Character or player.CharacterAdded:Wait()
	end
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	root.CFrame = CFrame.new(DestructionConfig.ResetSpawn)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	if humanoid and humanoid.Health > 0 then
		humanoid:ChangeState(Enum.HumanoidStateType.Landed)
	end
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

	for _, other in Players:GetPlayers() do
		teleportHome(other)
	end

	Net.fireAll(Net.Events.Toast, "City rebuilt. Back to the plaza.", "info")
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
	Players.PlayerRemoving:Connect(function(player: Player)
		lastCrashAt[player] = nil
		lastGroundCrashAt[player] = nil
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
			groundExplosion(source, Vector3.new(root.Position.X, groundTop, root.Position.Z), velocity)
		end
	end)
end

return DestructionService
