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
local lastCrashAt: { [Player]: number } = {}
local lastResetAt = 0
-- Newest last. Older chunks are culled when the cap is reached, so a busy
-- server cannot accumulate unbounded physics parts.
local activeDebris: { BasePart } = {}
local MAX_ACTIVE_DEBRIS = 240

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
		local structural = part:GetAttribute("Destructible") ~= false
		local chunkCount = 1
		if structural and part.Size.Y > DestructionConfig.ChunkHeight then
			chunkCount = math.clamp(math.floor(part.Size.Y / DestructionConfig.ChunkHeight), 2, 6)
		end
		chunkCount = math.min(chunkCount, remaining)
		remaining -= chunkCount

		local chunkHeight = part.Size.Y / chunkCount
		for index = 1, chunkCount do
			local offsetY = -part.Size.Y * 0.5 + (index - 0.5) * chunkHeight
			makeChunk(
				folder,
				part,
				Vector3.new(part.Size.X, chunkHeight, part.Size.Z),
				part.CFrame * CFrame.new(0, offsetY, 0),
				hitPosition,
				playerVelocity,
				rng
			)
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

	local debugSpeed = root.AssemblyLinearVelocity.Magnitude
	if debugSpeed >= DestructionConfig.CrashSpeed then
		print(`[Skyline] fast touch: {player.Name} flying={FlightService.isFlying(player)} speed={math.floor(debugSpeed)} part={part:GetFullName()}`)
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
		if not part.CanCollide or registered[part] then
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
	table.clear(lastCrashAt)
	for _, chunk in activeDebris do
		if chunk.Parent then
			chunk:Destroy()
		end
	end
	table.clear(activeDebris)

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
	Players.PlayerRemoving:Connect(function(player: Player)
		lastCrashAt[player] = nil
	end)
end

return DestructionService
