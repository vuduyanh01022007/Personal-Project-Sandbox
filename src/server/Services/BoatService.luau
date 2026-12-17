--!strict
-- Server-authoritative boat rental, hull physics helpers, wading limit,
-- outer fog boundary, first-time sail hint, fish-school hotspots, and
-- drifting ocean collectibles. Clients only send BoatRequest intents; every
-- position, tier, cost, and reward is validated here.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local OceanConfig = require(Config:WaitForChild("OceanConfig"))
local BoatConfig = require(Config:WaitForChild("BoatConfig"))
local EnvironmentConfig = require(Config:WaitForChild("EnvironmentConfig"))
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local EconomyService = require(script.Parent.EconomyService)
local JournalService = require(script.Parent.JournalService)
local EnvironmentService = require(script.Parent.EnvironmentService)
local AtmosphereService = require(script.Parent.AtmosphereService)
local OceanBuilder = require(script.Parent.OceanBuilder)

type BoatRuntime = {
	Player: Player,
	Model: Model,
	Hull: BasePart,
	Seat: VehicleSeat,
	Tier: number,
	Yaw: number,
	Speed: number,
	Linear: LinearVelocity,
	Align: AlignOrientation,
	LanternGlass: BasePart,
	LanternLight: PointLight,
	SpawnedAt: number,
	LastOccupiedAt: number,
	Seated: boolean,
	NearLimit: boolean,
}

type CollectibleRuntime = {
	Model: Model,
	Anchor: BasePart,
	Kind: "Crate" | "Bottle",
	X: number,
	Z: number,
	Heading: number,
	Serial: number,
	BaseY: number,
	NextBob: number,
}

local BOATS_FOLDER = "SaltpineBoats"
local HOTSPOT_FOLDER = "SaltpineOceanHotspots"
local COLLECTIBLE_FOLDER = "SaltpineOceanCollectibles"

local boatsByPlayer: { [Player]: BoatRuntime } = {}
local pushSerial: { [Player]: number } = {}
local pushActive: { [Player]: boolean } = {}
local ideaSerial: { [Player]: number } = {}
local nearLimitSent: { [Player]: boolean } = {}
local hotspots: { Model } = {}
local nextHotspotAt = os.clock() + 35
local hotspotSerial = 0
local collectibles: { CollectibleRuntime } = {}
local collectibleSerial = 0
local nextCrateAt = os.clock() + 15
local nextBottleAt = os.clock() + 30
local oceanBaseY = 0
local waterY = OceanConfig.WaterTopOffset
local initialised = false
local hookPlayers: { [Player]: boolean } = {}
local rng = Random.new(880123)

local BoatService = {}

-- Helpers -----------------------------------------------------------------

local function toast(player: Player, message: string, tone: Types.ToastTone?)
	if player.Parent then
		Net.fireClient(player, Net.Events.Toast, message, tone or "info")
	end
end

local function boatsFolder(): Folder
	local existing = Workspace:FindFirstChild(BOATS_FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = BOATS_FOLDER
	folder.Parent = Workspace
	return folder
end

local function ensureRuntimeFolder(name: string, root: Instance): Folder
	local existing = root:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = root
	return folder
end

local function makeBoatPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cf
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = material
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part.CollisionGroup = "Boat"
	CollectionService:AddTag(part, "BoatPart")
	part.Parent = parent
	return part
end

local function weldTo(part: BasePart, hull: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hull
	weld.Part1 = part
	weld.Parent = part
end

local function playerRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function playerHumanoid(player: Player): Humanoid?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		return humanoid
	end
	return nil
end

local function getBoat(player: Player): BoatRuntime?
	local runtime = boatsByPlayer[player]
	if runtime and (not runtime.Model.Parent or runtime.Model:GetAttribute("OwnerUserId") ~= player.UserId) then
		boatsByPlayer[player] = nil
		return nil
	end
	return runtime
end

local function getCurrentTier(player: Player): number
	local data = DataService.getData(player)
	if not data then
		return BoatConfig.DefaultTier
	end
	return math.clamp(data.Boat.Tier, 1, BoatConfig.MaxTier)
end

local function buildState(player: Player): Types.BoatState
	local data = DataService.getData(player)
	local runtime = getBoat(player)
	local tier = getCurrentTier(player)
	local def = BoatConfig.getTier(tier)
	local seated = false
	local pos: Vector3? = nil
	local yaw = 0
	if runtime then
		seated = runtime.Seated
		if runtime.Hull.Parent then
			pos = runtime.Hull.Position
		end
		yaw = runtime.Yaw
	end
	local serial = pushSerial[player] or 0
	local idea = ideaSerial[player] or 0
	return {
		HasBoat = runtime ~= nil,
		Seated = seated,
		Tier = tier,
		TierName = def.Name,
		MaxSpeed = def.MaxSpeed,
		BoatPosition = pos,
		BoatYaw = yaw,
		NearLimit = runtime ~= nil and runtime.NearLimit,
		PushSerial = serial,
		IdeaSeen = data ~= nil and data.Settings.SailCoveIdeaSeen == true,
		IdeaSerial = idea,
	}
end

local function sync(player: Player)
	if player.Parent then
		Net.fireClient(player, Net.Events.BoatStateSync, buildState(player))
	end
end

local function playerInOwnBoat(player: Player): BasePart?
	local runtime = getBoat(player)
	if not runtime then
		return nil
	end
	local humanoid = playerHumanoid(player)
	if humanoid and runtime.Seat.Occupant == humanoid then
		return runtime.Seat
	end
	return nil
end

function BoatService.isSeatedInBoat(player: Player): boolean
	return playerInOwnBoat(player) ~= nil
end

-- Same check as FishingService uses for "boat speed": hull linear speed.
function BoatService.getBoatSpeed(player: Player): number
	local runtime = getBoat(player)
	if runtime and runtime.Hull.Parent then
		return runtime.Hull.AssemblyLinearVelocity.Magnitude
	end
	return 0
end

function BoatService.getState(player: Player): Types.BoatState
	return buildState(player)
end

-- Boat construction ---------------------------------------------------------

local function buildBoatModel(player: Player, tier: number): (Model, BasePart, VehicleSeat, BasePart, PointLight)
	local def = BoatConfig.getTier(tier)
	local folder = boatsFolder()
	local model = Instance.new("Model")
	model.Name = "SaltpineBoat"
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("BoatTier", tier)

	local hullSize = BoatConfig.HullSize
	local hull = makeBoatPart(
		model,
		"Hull",
		hullSize,
		CFrame.new(0, 0, 0),
		def.HullColor,
		Enum.Material.WoodPlanks
	)
	-- Only the hull collides, so islands, rocks, pier posts, and the
	-- BoatBarrier stop the boat while lanterns/sails/rails stay harmless.
	hull.CanCollide = true
	hull.CastShadow = true
	hull.CollisionGroup = "Boat"

	-- Chassis trim and deck.
	local trimL = makeBoatPart(model, "HullTrimL", Vector3.new(0.45, 0.35, hullSize.Z + 0.4), CFrame.new(-hullSize.X * 0.5, 0.5, 0), def.TrimColor, Enum.Material.Wood)
	local trimR = makeBoatPart(model, "HullTrimR", Vector3.new(0.45, 0.35, hullSize.Z + 0.4), CFrame.new(hullSize.X * 0.5, 0.5, 0), def.TrimColor, Enum.Material.Wood)
	local deck = makeBoatPart(model, "Deck", Vector3.new(hullSize.X - 0.6, 0.18, hullSize.Z - 0.6), CFrame.new(0, 0.62, 0), Color3.fromRGB(196, 168, 128), Enum.Material.WoodPlanks)
	local bow = Instance.new("WedgePart")
	bow.Name = "Bow"
	bow.Size = Vector3.new(hullSize.X, hullSize.Y * 0.8, 2.6)
	bow.Anchored = false
	bow.CanCollide = false
	bow.CanTouch = false
	bow.CanQuery = false
	bow.Massless = true
	bow.Material = Enum.Material.WoodPlanks
	bow.Color = def.HullColor
	bow.CollisionGroup = "Boat"
	CollectionService:AddTag(bow, "BoatPart")
	bow.CFrame = CFrame.new(0, 0.05, -hullSize.Z * 0.5 - 1.2) * CFrame.Angles(0, math.pi, 0)
	bow.Parent = model
	local stern = makeBoatPart(model, "Stern", Vector3.new(hullSize.X * 0.9, 0.9, 0.5), CFrame.new(0, 0.25, hullSize.Z * 0.5 + 0.2), def.TrimColor, Enum.Material.Wood)
	weldTo(trimL, hull)
	weldTo(trimR, hull)
	weldTo(deck, hull)
	weldTo(bow, hull)
	weldTo(stern, hull)

	-- Oars / side rails (purely decorative; CanCollide false).
	for _, side in { -1, 1 } do
		local oar = makeBoatPart(
			model,
			"Oar",
			Vector3.new(0.18, 0.18, 4.6),
			CFrame.new(side * (hullSize.X * 0.5 + 0.7), 0.9, 0.8) * CFrame.Angles(0, math.rad(side * 14), math.rad(side * 20)),
			Color3.fromRGB(176, 142, 98),
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		weldTo(oar, hull)
	end

	if def.HasSail then
		local mast = makeBoatPart(model, "Mast", Vector3.new(0.4, 8.4, 0.4), CFrame.new(0, 4.6, -1.6), def.TrimColor, Enum.Material.Wood)
		local sail = makeBoatPart(model, "Sail", Vector3.new(0.16, 5.6, 4.2), CFrame.new(0, 5.8, -0.4), Color3.fromRGB(242, 234, 214), Enum.Material.Fabric)
		sail:SetAttribute("BoatSail", true)
		local boom = makeBoatPart(model, "Boom", Vector3.new(0.26, 0.26, 4.8), CFrame.new(0, 3.1, -0.2), def.TrimColor, Enum.Material.Wood)
		weldTo(mast, hull)
		weldTo(sail, hull)
		weldTo(boom, hull)
	else
		-- Small wrapped bundle for a lived-in look.
		local bundle = makeBoatPart(model, "RopeBundle", Vector3.new(0.9, 0.5, 1.1), CFrame.new(0, 0.86, -2.6), Color3.fromRGB(198, 174, 133), Enum.Material.Fabric)
		weldTo(bundle, hull)
	end

	-- Driver seat: a VehicleSeat welded to the hull.
	local seat = Instance.new("VehicleSeat")
	seat.Name = BoatConfig.SeatName
	seat.Size = BoatConfig.SeatSize
	seat.CFrame = CFrame.new(BoatConfig.SeatOffset)
	seat.Anchored = false
	seat.CanCollide = false
	seat.CanTouch = false
	seat.CanQuery = false
	seat.Massless = true
	seat.Material = Enum.Material.Wood
	seat.Color = def.TrimColor
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.MaxSpeed = def.MaxSpeed
	seat.Torque = 10
	seat.TurnSpeed = 12
	seat.CollisionGroup = "Boat"
	CollectionService:AddTag(seat, "BoatPart")
	seat.Parent = model
	local seatBase = makeBoatPart(model, "SeatBase", Vector3.new(2.2, 0.4, 2.2), CFrame.new(0, 0.78, BoatConfig.SeatOffset.Z), def.TrimColor, Enum.Material.Wood)
	local seatBack = makeBoatPart(model, "SeatBack", Vector3.new(2.2, 1.2, 0.3), CFrame.new(0, 1.35, BoatConfig.SeatOffset.Z + 1.0), def.TrimColor, Enum.Material.Wood)
	weldTo(seat, hull)
	weldTo(seatBase, hull)
	weldTo(seatBack, hull)

	-- Bow lantern, registered with the shared night-lamp system.
	local lanternPost = makeBoatPart(model, "LanternPost", Vector3.new(0.22, 2.2, 0.22), CFrame.new(0, 1.5, -3.4), Color3.fromRGB(88, 62, 42), Enum.Material.Wood)
	weldTo(lanternPost, hull)
	local glass = makeBoatPart(model, "BoatLanternGlass", Vector3.new(0.46, 0.56, 0.46), CFrame.new(0, 2.7, -3.4), EnvironmentConfig.LampOffColor, Enum.Material.SmoothPlastic)
	weldTo(glass, hull)
	local cap = makeBoatPart(model, "BoatLanternCap", Vector3.new(0.66, 0.12, 0.66), CFrame.new(0, 3.02, -3.4), Color3.fromRGB(72, 68, 60), Enum.Material.Metal)
	weldTo(cap, hull)

	local light = Instance.new("PointLight")
	light.Name = "BoatLanternGlow"
	light.Color = EnvironmentConfig.LampLightColor
	light.Brightness = 2.6
	light.Range = 18
	light.Shadows = false
	light.Enabled = false
	light.Parent = glass
	EnvironmentService.registerNightLamp(glass, light)

	model.PrimaryPart = hull
	model.Parent = folder
	return model, hull, seat, glass, light
end

local function destroyBoat(player: Player, moveOccupantToDock: boolean)
	local runtime = boatsByPlayer[player]
	if not runtime then
		return
	end
	boatsByPlayer[player] = nil
	nearLimitSent[player] = nil
	local character = player.Character
	local occupant = runtime.Seat.Occupant
	if occupant then
		local humanoid = occupant
		humanoid.Sit = false
		if moveOccupantToDock and character then
			local safe = OceanConfig.DockSafePoint
			character:PivotTo(CFrame.new(safe.X, oceanBaseY + safe.Y + 3.0, safe.Z) * CFrame.Angles(0, math.pi, 0))
			local root = character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
			end
		end
	end
	if runtime.Model.Parent then
		EnvironmentService.unregisterLamp(runtime.LanternGlass)
		pcall(function()
			runtime.Hull:SetNetworkOwner(nil)
		end)
		runtime.Model:Destroy()
	end
	sync(player)
end

function BoatService.clearForPlayer(player: Player, moveToDock: boolean?)
	local runtime = getBoat(player)
	if runtime then
		destroyBoat(player, moveToDock == true)
	end
end

local function seatPlayer(runtime: BoatRuntime, player: Player)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not character or not humanoid or humanoid.Health <= 0 then
		return false
	end
	character:PivotTo(CFrame.new(runtime.Hull.Position + Vector3.new(0, 1.6, 0)) * CFrame.Angles(0, runtime.Yaw, 0))
	task.wait(0.05)
	if runtime.Model.Parent and runtime.Seat.Parent then
		pcall(function()
			runtime.Seat:Sit(humanoid)
		end)
	end
	task.wait(0.12)
	if runtime.Seat.Occupant == humanoid then
		runtime.Seated = true
		runtime.LastOccupiedAt = os.clock()
		return true
	end
	-- Fallback: force-sit so the seat always grabs the driver.
	humanoid.Sit = true
	runtime.Hull.CFrame = CFrame.new(runtime.Hull.Position) * CFrame.Angles(0, runtime.Yaw, 0)
	runtime.Seated = humanoid.SeatPart == runtime.Seat
	return runtime.Seated
end

local function spawnBoatFor(player: Player): boolean
	local data = DataService.getData(player)
	if not data then
		return false
	end
	local humanoid = playerHumanoid(player)
	local root = playerRoot(player)
	if not humanoid or not root then
		toast(player, "You need to be standing to board a boat.", "info")
		return false
	end

	-- Validate proximity to the dock (server-side; client coordinates are never
	-- trusted). The dock is the T-head sign at the end of the pier.
	local dockPos = Vector3.new(OceanConfig.DockSignPosition.X, oceanBaseY + 3, OceanConfig.DockSignPosition.Z)
	if (root.Position - dockPos).Magnitude > BoatConfig.DockPromptRadius + 10 then
		toast(player, "Visit the Boat Dock at the end of the pier to rent a boat.", "info")
		return false
	end

	-- One boat per player: retire any unoccupied previous hull first.
	local existing = getBoat(player)
	if existing then
		if existing.Seated then
			toast(player, "You already have a boat out on the water.", "info")
			return false
		end
		destroyBoat(player, false)
	end

	local tier = getCurrentTier(player)
	local model, hull, seat, glass, light = buildBoatModel(player, tier)
	local spawn = OceanConfig.BoatSpawnPosition
	local spawnY = waterY + BoatConfig.HullSize.Y * 0.5
	local yaw = math.rad(BoatConfig.SpawnYaw)
	model:PivotTo(CFrame.new(spawn.X, spawnY, spawn.Z) * CFrame.Angles(0, yaw, 0))

	-- Attachments and motion constraints. LinearVelocity holds the hull at
	-- water level (gentle sine bob added each tick); AlignOrientation holds yaw.
	local attachment = Instance.new("Attachment")
	attachment.Name = "BoatDriveAttachment"
	attachment.Parent = hull

	local align = Instance.new("AlignOrientation")
	align.Name = "BoatHeading"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.CFrame = CFrame.Angles(0, yaw, 0)
	align.Responsiveness = 14
	align.MaxTorque = 90000
	align.RigidityEnabled = false
	align.Enabled = true
	align.Parent = hull

	local linear = Instance.new("LinearVelocity")
	linear.Name = "BoatDrive"
	linear.Attachment0 = attachment
	linear.RelativeTo = Enum.ActuatorRelativeTo.World
	linear.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	linear.VectorVelocity = Vector3.zero
	linear.MaxForce = 300000
	linear.Enabled = true
	linear.Parent = hull

	local runtime: BoatRuntime = {
		Player = player,
		Model = model,
		Hull = hull,
		Seat = seat,
		Tier = tier,
		Yaw = yaw,
		Speed = 0,
		Linear = linear,
		Align = align,
		LanternGlass = glass,
		LanternLight = light,
		SpawnedAt = os.clock(),
		LastOccupiedAt = os.clock(),
		Seated = false,
		NearLimit = false,
	}
	boatsByPlayer[player] = runtime

	pcall(function()
		hull:SetNetworkOwner(player)
	end)

	local seated = seatPlayer(runtime, player)
	if not seated then
		destroyBoat(player, false)
		toast(player, "The dock boards were slick - try renting again.", "info")
		return false
	end
	sync(player)
	return true
end

-- Request handlers -----------------------------------------------------------

local function handleBuy(player: Player, tier: any)
	if typeof(tier) ~= "number" then
		return
	end
	local requested = math.floor(tier)
	if requested <= 1 or requested > BoatConfig.MaxTier then
		return
	end
	local data = DataService.getData(player)
	if not data then
		return
	end
	local root = playerRoot(player)
	local dockPos = Vector3.new(OceanConfig.DockSignPosition.X, oceanBaseY + 3, OceanConfig.DockSignPosition.Z)
	if not root or (root.Position - dockPos).Magnitude > BoatConfig.DockPromptRadius + 10 then
		toast(player, "Upgrades are fitted at the Boat Dock at the end of the pier.", "info")
		return
	end
	local current = math.clamp(data.Boat.Tier, 1, BoatConfig.MaxTier)
	if requested <= current then
		toast(player, "You already own that boat.", "info")
		return
	end
	if requested ~= current + 1 then
		toast(player, "Upgrade one boat tier at a time at the Boat Dock.", "info")
		return
	end
	local def = BoatConfig.getTier(requested)
	if def.Coins > 0 and not EconomyService.canSpend(player, def.Coins, true) then
		toast(
			player,
			`That costs {def.Coins} Coins. Keep {EconomyService.getMinimumCoins()} Coins in reserve (grow and sell a crop first).`,
			"info"
		)
		return
	end
	for itemId, count in def.Materials do
		if not InventoryService.has(player, itemId, count) then
			local item = ItemsConfig.get(itemId)
			toast(player, `You need {count}x {if item then item.DisplayName else itemId} for that boat.`, "info")
			return
		end
	end
	-- All checks passed; take materials first, then coins. If coin spend
	-- somehow fails (balance changed mid-flight), refund the materials.
	for itemId, count in def.Materials do
		InventoryService.remove(player, itemId, count, false)
	end
	if def.Coins > 0 and not EconomyService.spendCoins(player, def.Coins, true) then
		for itemId, count in def.Materials do
			InventoryService.add(player, itemId, count, false)
		end
		InventoryService.sync(player)
		toast(player, "The tide changed the price - not enough Coins.", "info")
		return
	end
	InventoryService.sync(player)
	data.Boat.Tier = requested
	toast(player, `Your new {def.Name} is ready at the Boat Dock.`, "success")
	-- Swap an owned, unoccupied boat to the new hull immediately.
	local existing = getBoat(player)
	if existing and not existing.Seated then
		destroyBoat(player, false)
	end
	sync(player)
end

local function handleBoatRequest(player: Player, payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local action = (payload :: any).Action
	if action == "Sync" then
		sync(player)
		return
	end
	if action == "Summon" then
		spawnBoatFor(player)
		return
	end
	if action == "Buy" then
		handleBuy(player, (payload :: any).Tier)
		return
	end
	if action == "ClearIdea" then
		local data = DataService.getData(player)
		if data and data.Settings.SailCoveIdeaSeen ~= true then
			data.Settings.SailCoveIdeaSeen = true
		end
		sync(player)
		return
	end
	if action == "Dismiss" or action == "Dock" then
		local runtime = getBoat(player)
		if not runtime then
			return
		end
		if action == "Dock" and runtime.Seated then
			destroyBoat(player, true)
			toast(player, "Docked at the pier. Your boat is tucked away.", "success")
			return
		end
		-- Dismiss: the server teleports a still-seated driver safely to the
		-- T-head and removes the hull; an unoccupied boat can be returned from
		-- anywhere (one boat per player, no stranded hulls).
		destroyBoat(player, runtime.Seated)
		toast(player, "Boat returned to the dock.", "success")
	end
end

-- Wading pushback + first-time sail hint ------------------------------------

local function triggerIdea(player: Player, data: Types.PlayerData?)
	if not data or data.Settings.SailCoveIdeaSeen == true then
		return
	end
	data.Settings.SailCoveIdeaSeen = true
	local serial = (ideaSerial[player] or 0) + 1
	ideaSerial[player] = serial
end

local function nudgeWalkerBack(player: Player, root: BasePart, overshoot: number, targetX: number, targetZ: number)
	local character = player.Character
	if not character then
		return
	end
	local dx = targetX - root.Position.X
	local dz = targetZ - root.Position.Z
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist < 0.001 then
		return
	end
	-- Past the soft wading band, snap straight back to the boundary so no
	-- walk speed (including the 26 studs/s Cove Bike) can outrun the current.
	-- Near the line, keep the gentle sub-stud nudge to avoid jitter.
	local step = if overshoot > 1.2
		then dist
		else math.min(dist, math.max(overshoot + 0.25, 0.25), 1.0)
	local pivot = character:GetPivot()
	local delta = Vector3.new(dx / dist * step, 0, dz / dist * step)
	character:PivotTo(pivot + delta)
	local velocity = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(velocity.X * 0.15, velocity.Y, velocity.Z * 0.15)

	-- One friendly toast/vignette per pushback episode (reset once the player
	-- is back inside the wading limit).
	if not pushActive[player] then
		pushActive[player] = true
		pushSerial[player] = (pushSerial[player] or 0) + 1
	end
	local data = DataService.getData(player)
	if data then
		triggerIdea(player, data)
	end
	sync(player)
end

-- True when the player is actually standing on a raised OceanWalkable
-- surface (pier, T-head, slip finger, island top, lighthouse pad). A ray down
-- ignores characters and checks the tag plus deck height above the water, so
-- wading beside or underneath the pier is never mistaken for standing on it.
local function isOnWalkableDeck(root: BasePart): boolean
	-- Restrict the ray to OceanWalkable parts so untagged props resting on a
	-- deck (HutFloor, signs, crates) can never shadow the tagged surface below.
	local walkables: { Instance } = {}
	for _, part in CollectionService:GetTagged("OceanWalkable") do
		if part:IsA("BasePart") then
			table.insert(walkables, part)
		end
	end
	if #walkables == 0 then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = walkables
	params.IgnoreWater = true
	local hit = Workspace:Raycast(root.Position + Vector3.new(0, 2, 0), Vector3.new(0, -30, 0), params)
	if
		hit
		and hit.Instance:IsA("BasePart")
		and CollectionService:HasTag(hit.Instance, "OceanWalkable")
		and hit.Position.Y > waterY - 0.1
	then
		return true
	end
	return false
end

local function walkerTick()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local root = playerRoot(player)
		if character and humanoid and humanoid.Health > 0 and root then
			if playerInOwnBoat(player) or isOnWalkableDeck(root) then
				-- Seated drivers and people on raised decks are never nudged.
				pushActive[player] = nil
			else
				local overshoot, targetX, targetZ = OceanConfig.walkerOvershoot(root.Position.X, root.Position.Z)
				if overshoot > 0.35 then
					nudgeWalkerBack(player, root, overshoot, targetX, targetZ)
				else
					pushActive[player] = nil
				end
			end
		end
	end
end

-- Boat physics loop ------------------------------------------------------------

local function clampPosition(x: number, z: number): (number, number, boolean)
	local rect = OceanConfig.BoatBounds
	local cx = math.clamp(x, rect.MinX, rect.MaxX)
	local cz = math.clamp(z, rect.MinZ, rect.MaxZ)
	return cx, cz, cx ~= x or cz ~= z
end

local function clampHullSpeed(runtime: BoatRuntime, maxSpeed: number)
	-- Extra server-side guard: an exploited client with hull network ownership
	-- cannot rocket past the tier's designed top speed.
	local hull = runtime.Hull
	local vel = hull.AssemblyLinearVelocity
	local planar = Vector3.new(vel.X, 0, vel.Z)
	local limit = maxSpeed * 1.45 + 6
	if planar.Magnitude > limit then
		local scaled = planar.Unit * limit
		hull.AssemblyLinearVelocity = Vector3.new(scaled.X, vel.Y, scaled.Z)
	end
end

local function updateBoat(runtime: BoatRuntime, dt: number)
	local player = runtime.Player
	local model = runtime.Model
	local hull = runtime.Hull
	if not model.Parent or not hull.Parent then
		return
	end
	local def = BoatConfig.getTier(runtime.Tier)
	local humanoid = playerHumanoid(player)
	local occupied = humanoid ~= nil and runtime.Seat.Occupant == humanoid
	runtime.Seated = occupied
	if occupied then
		runtime.LastOccupiedAt = os.clock()
	end

	-- Remove boats left empty for a minute.
	if not occupied and os.clock() - runtime.LastOccupiedAt > BoatConfig.UnoccupiedDespawnSeconds then
		destroyBoat(player, false)
		return
	end

	local clock = os.clock()
	local weather = AtmosphereService.getWeather()
	local storm = weather == "Storm"
	local rain = weather == "Rain" or storm
	-- Storms slow smaller hulls; the Tideglass Sailboat is storm-capable.
	local weatherPenalty = if storm and not def.StormCapable
		then BoatConfig.StormSpeedPenalty
		elseif rain and not def.StormCapable then BoatConfig.RainSpeedPenalty
		else 1
	local bobAmp = if storm then BoatConfig.StormBobAmplitude else BoatConfig.BobAmplitude
	local bobFreq = if storm then 2.1 else 1.3
	local desiredY = waterY + BoatConfig.HullSize.Y * 0.5 + math.sin(clock * bobFreq + runtime.SpawnedAt) * bobAmp

	local speedLimit = def.MaxSpeed * weatherPenalty
	clampHullSpeed(runtime, speedLimit)
	if not occupied then
		runtime.Speed += (0 - runtime.Speed) * math.min(1, dt * 3)
	else
		local throttle = math.clamp(runtime.Seat.ThrottleFloat, -1, 1)
		local steer = math.clamp(runtime.Seat.SteerFloat, -1, 1)
		-- Fallback to the driver's WASD MoveDirection if the VehicleSeat
		-- throttle/steer properties are not populated for a welded seat.
		if math.abs(throttle) < 0.05 and math.abs(steer) < 0.05 and humanoid then
			local move = humanoid.MoveDirection
			local flat = Vector3.new(move.X, 0, move.Z)
			if flat.Magnitude > 0.1 then
				local fx = -math.sin(runtime.Yaw)
				local fz = -math.cos(runtime.Yaw)
				local rx = math.cos(runtime.Yaw)
				local rz = -math.sin(runtime.Yaw)
				throttle = math.clamp(flat.X * fx + flat.Z * fz, -1, 1)
				steer = math.clamp(flat.X * rx + flat.Z * rz, -1, 1)
			end
		end
		local targetSpeed = if throttle >= 0 then throttle * speedLimit else throttle * def.ReverseSpeed
		local rate = if math.abs(targetSpeed) > math.abs(runtime.Speed) then def.Acceleration else def.Deceleration
		rate *= weatherPenalty
		local delta = targetSpeed - runtime.Speed
		local maxStep = rate * dt
		if math.abs(delta) <= maxStep then
			runtime.Speed = targetSpeed
		else
			runtime.Speed += if delta > 0 then maxStep else -maxStep
		end

		local speedRatio = math.clamp(math.abs(runtime.Speed) / math.max(1, def.MaxSpeed), 0, 1)
		local turnFactor = 0.5 + 0.5 * speedRatio
		local reverseSign = if runtime.Speed < -0.2 then -0.7 else 1
		runtime.Yaw -= steer * def.TurnRate * turnFactor * reverseSign * dt
		-- Gentle self-straightening while coasting untouched.
		if math.abs(steer) < 0.05 and math.abs(runtime.Speed) < 0.5 then
			runtime.Speed *= 1 - math.min(1, dt * 1.5)
		end
	end

	-- Turn back softly at the outer BoatLimit and keep hull above the seabed.
	local pos = hull.Position
	local proposedX = pos.X
	local proposedZ = pos.Z
	local forwardX = -math.sin(runtime.Yaw)
	local forwardZ = -math.cos(runtime.Yaw)
	local desiredVX = forwardX * runtime.Speed
	local desiredVZ = forwardZ * runtime.Speed

	local nearRect = OceanConfig.BoatBounds
	-- Outer edges are the open-sea south/west/east limits; the inner MaxZ edge
	-- is the shoreward buoy line and must not trigger the fog warning.
	local outerDist = math.min(
		proposedX - nearRect.MinX,
		nearRect.MaxX - proposedX,
		proposedZ - nearRect.MinZ
	)
	local allDist = math.min(outerDist, nearRect.MaxZ - proposedZ)
	local near = outerDist <= BoatConfig.BoatLimitNearDistance
	local outside = allDist < 0
	if near ~= runtime.NearLimit then
		runtime.NearLimit = near
		sync(player)
	end
	if outside then
		-- Damp speed and drift inward rather than stopping dead.
		local cx, cz = clampPosition(proposedX, proposedZ)
		local toX = cx - proposedX
		local toZ = cz - proposedZ
		local len = math.sqrt(toX * toX + toZ * toZ)
		if len > 0.001 then
			local push = math.min(6, len * 2.4 + 2.5)
			desiredVX = desiredVX * 0.35 + (toX / len) * push
			desiredVZ = desiredVZ * 0.35 + (toZ / len) * push
		end
		runtime.Speed *= 0.62
		if len > 3 then
			-- Gentle snap back inside if a driver slipped through; max 2.5
			-- studs per heartbeat so it reads as a nudge, never a teleport.
			local step = math.min(len, 2.5)
			hull.CFrame = CFrame.new(
				proposedX + toX / len * step,
				hull.Position.Y,
				proposedZ + toZ / len * step
			) * CFrame.Angles(0, runtime.Yaw, 0)
		end
	end

	local floorY = oceanBaseY + 0.25
	if hull.Position.Y < floorY then
		hull.CFrame = CFrame.new(hull.Position.X, floorY, hull.Position.Z) * CFrame.Angles(0, runtime.Yaw, 0)
	end

	local verticalV = math.clamp((desiredY - hull.Position.Y) * 7.5, -8, 8)
	runtime.Align.CFrame = CFrame.Angles(0, runtime.Yaw, 0)
	runtime.Linear.VectorVelocity = Vector3.new(desiredVX, verticalV, desiredVZ)
end

local function physicsLoop()
	while true do
		local dt = math.min(task.wait(), 0.1)
		for player, runtime in boatsByPlayer do
			if player.Parent and runtime.Model.Parent then
				updateBoat(runtime, dt)
			end
		end
	end
end

local function boundsTick()
	for player, runtime in boatsByPlayer do
		if player.Parent and runtime.Model.Parent then
			local hull = runtime.Hull
			local pos = hull.Position
			local cx, cz, changed = clampPosition(pos.X, pos.Z)
			if changed then
				local toX = cx - pos.X
				local toZ = cz - pos.Z
				local len = math.sqrt(toX * toX + toZ * toZ)
				if len > 0.001 then
					-- Gentle 2-stud nudge for normal overrun; an exploited jump
					-- far outside the limit is snapped back to the boundary.
					if len > 12 then
						hull.CFrame = CFrame.new(cx, pos.Y, cz) * CFrame.Angles(0, runtime.Yaw, 0)
					else
						local step = math.min(len, 2.0)
						hull.CFrame = CFrame.new(
							pos.X + toX / len * step,
							pos.Y,
							pos.Z + toZ / len * step
						) * CFrame.Angles(0, runtime.Yaw, 0)
					end
				end
				runtime.Speed *= 0.5
				-- Only the three outer edges trigger the fog warning, never the
				-- shoreward buoy edge.
				local rect = OceanConfig.BoatBounds
				local outerDist = math.min(pos.X - rect.MinX, rect.MaxX - pos.X, pos.Z - rect.MinZ)
				runtime.NearLimit = outerDist <= BoatConfig.BoatLimitNearDistance
				sync(player)
			end
		end
	end
end

-- Sync loop --------------------------------------------------------------------

local function syncTick()
	for player in Players:GetPlayers() do
		sync(player)
	end
end

-- Hotspots ----------------------------------------------------------------------

local function hotspotToast(region: string): string
	if region == "Reef" then
		return "Fish are jumping near the reef."
	elseif region == "Shallows" then
		return "Fish are jumping near the shallows."
	elseif region == "DeepTrench" then
		return "Something stirs over the deep trench."
	end
	return "Fish are jumping out in the open sea."
end

local function pickHotspotPoint(): (number, number)
	for _ = 1, 10 do
		local x = rng:NextNumber(OceanConfig.FishingBounds.MinX + 70, OceanConfig.FishingBounds.MaxX - 70)
		local z = rng:NextNumber(-560, -235)
		-- Keep clear of islands, wreck, lighthouse, dock lane, and spawn slip.
		local clear = true
		for _, island in OceanConfig.Islands do
			local dx = x - island.X
			local dz = z - island.Z
			if dx * dx + dz * dz < (island.Radius + 20) * (island.Radius + 20) then
				clear = false
				break
			end
		end
		local wreckDx = x - OceanConfig.Shipwreck.X
		local wreckDz = z - OceanConfig.Shipwreck.Z
		if wreckDx * wreckDx + wreckDz * wreckDz < 50 * 50 then
			clear = false
		end
		local lhDx = x - OceanConfig.Lighthouse.X
		local lhDz = z - OceanConfig.Lighthouse.Z
		if lhDx * lhDx + lhDz * lhDz < 60 * 60 then
			clear = false
		end
		if clear then
			return x, z
		end
	end
	return 60, -380
end

local function spawnHotspot()
	hotspotSerial += 1
	local folder = ensureRuntimeFolder(HOTSPOT_FOLDER, Workspace)
	local x, z = pickHotspotPoint()
	local center = Vector3.new(x, waterY, z)
	local model = OceanBuilder.buildHotspotVisual(folder, center, OceanConfig.HotspotRadius, hotspotSerial)
	model:SetAttribute("HotspotX", x)
	model:SetAttribute("HotspotZ", z)
	model:SetAttribute("HotspotRadius", OceanConfig.HotspotRadius)
	local expiresAt = os.clock() + rng:NextNumber(OceanConfig.HotspotDurationMin, OceanConfig.HotspotDurationMax)
	model:SetAttribute("ExpiresAt", expiresAt)
	local region = OceanConfig.getRegion(x, z)
	model:SetAttribute("HotspotRegion", region)
	table.insert(hotspots, model)
	Net.fireAll(Net.Events.Toast, hotspotToast(region), "success")
	nextHotspotAt = expiresAt + rng:NextNumber(OceanConfig.HotspotMinSeconds, OceanConfig.HotspotMaxSeconds)
end

local function updateHotspots()
	local now = os.clock()
	local index = 1
	while index <= #hotspots do
		local model = hotspots[index]
		local expires = model:GetAttribute("ExpiresAt")
		if not model.Parent or (typeof(expires) == "number" and now >= expires) then
			model:Destroy()
			table.remove(hotspots, index)
		else
			index += 1
		end
	end
	if #hotspots == 0 and now >= nextHotspotAt then
		spawnHotspot()
	end
end

function BoatService.clearHotspots()
	for _, model in hotspots do
		model:Destroy()
	end
	table.clear(hotspots)
	nextHotspotAt = os.clock() + 35
end

-- Collectibles ------------------------------------------------------------------

local function collectibleFolder(): Folder
	return ensureRuntimeFolder(COLLECTIBLE_FOLDER, Workspace)
end

local function buildCollectible(kind: "Crate" | "Bottle", x: number, z: number): CollectibleRuntime
	collectibleSerial += 1
	local folder = collectibleFolder()
	local model = Instance.new("Model")
	model.Name = if kind == "Crate" then "FloatingCrate" else "MessageBottle"
	model:SetAttribute("Kind", kind)
	model:SetAttribute("Serial", collectibleSerial)

	local baseY = waterY
	local anchor: BasePart
	if kind == "Crate" then
		local crateColor = Color3.fromRGB(166, 126, 84)
		local trimColor = Color3.fromRGB(116, 86, 58)
		anchor = Instance.new("Part")
		anchor.Name = "CrateBody"
		anchor.Size = Vector3.new(2.4, 1.5, 2.4)
		anchor.CFrame = CFrame.new(x, baseY, z)
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanTouch = false
		anchor.CanQuery = false
		anchor.Material = Enum.Material.WoodPlanks
		anchor.Color = crateColor
		anchor.CanTouch = false
		CollectionService:AddTag(anchor, "OceanCollectible")
		anchor.Parent = model
		local function addTrim(name: string, size: Vector3, cf: CFrame, color: Color3)
			local p = Instance.new("Part")
			p.Name = name
			p.Size = size
			p.CFrame = cf
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.CastShadow = false
			p.Material = Enum.Material.Wood
			p.Color = color
			CollectionService:AddTag(p, "OceanCollectible")
			p.Parent = model
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = anchor
			weld.Part1 = p
			weld.Parent = model
		end
		local baseCF = anchor.CFrame
		addTrim("CrateLid", Vector3.new(2.6, 0.24, 2.6), baseCF * CFrame.new(0, 0.82, 0), trimColor)
		addTrim("CrateBandX", Vector3.new(0.22, 1.62, 2.56), baseCF * CFrame.new(0, 0, 0), trimColor)
		addTrim("CrateBandZ", Vector3.new(2.56, 1.62, 0.22), baseCF * CFrame.new(0, 0, 0), trimColor)
		addTrim("CrateGlint", Vector3.new(0.5, 0.3, 0.08), baseCF * CFrame.new(0, 0.4, -1.24), Color3.fromRGB(240, 214, 132))
	else
		local glassColor = Color3.fromRGB(146, 206, 198)
		anchor = Instance.new("Part")
		anchor.Name = "BottleBody"
		anchor.Size = Vector3.new(0.75, 0.75, 2.2)
		anchor.CFrame = CFrame.new(x, baseY + 0.08, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), math.rad(84))
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanTouch = false
		anchor.CanQuery = false
		anchor.Material = Enum.Material.SmoothPlastic
		anchor.Color = glassColor
		anchor.Transparency = 0.22
		CollectionService:AddTag(anchor, "OceanCollectible")
		anchor.Parent = model
		local function addPart(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, transparency: number?)
			local p = Instance.new("Part")
			p.Name = name
			p.Size = size
			p.CFrame = anchor.CFrame * offset
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.CastShadow = false
			p.Material = material
			p.Color = color
			p.Transparency = transparency or 0
			CollectionService:AddTag(p, "OceanCollectible")
			p.Parent = model
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = anchor
			weld.Part1 = p
			weld.Parent = model
		end
		addPart("BottleNeck", Vector3.new(0.34, 0.34, 0.6), CFrame.new(0, 0, -1.3), glassColor, Enum.Material.SmoothPlastic, 0.22)
		addPart("BottleCork", Vector3.new(0.3, 0.3, 0.24), CFrame.new(0, 0, -1.68), Color3.fromRGB(176, 140, 96), Enum.Material.Wood)
		addPart("BottleNote", Vector3.new(0.4, 0.4, 0.9), CFrame.new(0, 0, 0.1), Color3.fromRGB(242, 234, 210), Enum.Material.Fabric)
		addPart("BottleGlow", Vector3.new(0.48, 0.48, 0.2), CFrame.new(0, 0, 0.9), Color3.fromRGB(196, 232, 220), Enum.Material.Neon, 0.3)
	end
	model.PrimaryPart = anchor

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = if kind == "Crate" then "OpenFloatingCrate" else "ReadMessageBottle"
	prompt.ActionText = if kind == "Crate" then "Open Crate" else "Read Note"
	prompt.ObjectText = if kind == "Crate" then "Floating Crate" else "Message in a Bottle"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = OceanConfig.CollectiblePickupRadius
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = anchor
	CollectionService:AddTag(prompt, "OceanCollectiblePrompt")

	model.Parent = folder

	local runtime: CollectibleRuntime = {
		Model = model,
		Anchor = anchor,
		Kind = kind,
		X = x,
		Z = z,
		Heading = rng:NextNumber(0, math.pi * 2),
		Serial = collectibleSerial,
		BaseY = baseY + (if kind == "Crate" then 0 else 0.08),
		NextBob = 0,
	}

	local function award(player: Player)
		if not player.Parent or not model.Parent then
			return
		end
		local root = playerRoot(player)
		if not root or (root.Position - anchor.Position).Magnitude > OceanConfig.CollectiblePickupRadius + 5 then
			return
		end
		-- Take the model out of Workspace immediately so a rapid double-trigger
		-- fails the parent guard above; the tracking prune removes it next tick.
		model.Parent = nil
		if kind == "Crate" then
			local coins = rng:NextInteger(24, 64)
			EconomyService.addCoins(player, coins)
			toast(player, `Found {coins} Coins tucked inside the floating crate.`, "success")
			nextCrateAt = os.clock()
				+ rng:NextNumber(OceanConfig.CollectibleCrateRespawnMin, OceanConfig.CollectibleCrateRespawnMax)
		else
			local total = 0
			for _, entry in OceanConfig.BottleLoot do
				total += entry.Weight
			end
			local roll = rng:NextNumber(0, total)
			local cursor = 0
			local chosen = OceanConfig.BottleLoot[1].ItemId
			for _, entry in OceanConfig.BottleLoot do
				cursor += entry.Weight
				if roll <= cursor then
					chosen = entry.ItemId
					break
				end
			end
			local item = ItemsConfig.get(chosen)
			if item then
				if InventoryService.add(player, item.Id, 1, false) then
					InventoryService.sync(player)
					local first = JournalService.RecordDiscovery(player, item.Id)
					if not first then
						local rarity = if item.Rarity then ` ({item.Rarity})` else ""
						toast(player, `The bottle held {item.DisplayName}{rarity}.`, "success")
					end
				else
					toast(player, "Your satchel is too full for the bottle's keepsake.", "info")
					-- Put the bottle back so they can return once there's room.
					model.Parent = folder
					return
				end
			end
			nextBottleAt = os.clock()
				+ rng:NextNumber(OceanConfig.CollectibleBottleRespawnMin, OceanConfig.CollectibleBottleRespawnMax)
		end
		-- Remove from the tracking list on next update tick (model.Parent is nil).
	end
	prompt.Triggered:Connect(award)
	return runtime
end

local function countCollectibles(kind: "Crate" | "Bottle"): number
	local count = 0
	for _, entry in collectibles do
		if entry.Kind == kind and entry.Model.Parent then
			count += 1
		end
	end
	return count
end

local function pickCollectiblePoint(): (number, number)
	for _ = 1, 12 do
		local x = rng:NextNumber(-470, 470)
		local z = rng:NextNumber(-570, -245)
		local ok = true
		for _, island in OceanConfig.Islands do
			local dx = x - island.X
			local dz = z - island.Z
			if dx * dx + dz * dz < (island.Radius + 16) * (island.Radius + 16) then
				ok = false
				break
			end
		end
		local lx = x - OceanConfig.Lighthouse.X
		local lz = z - OceanConfig.Lighthouse.Z
		if lx * lx + lz * lz < 50 * 50 then
			ok = false
		end
		local wx = x - OceanConfig.Shipwreck.X
		local wz = z - OceanConfig.Shipwreck.Z
		if wx * wx + wz * wz < 36 * 36 then
			ok = false
		end
		if ok then
			return x, z
		end
	end
	return -60, -420
end

local function updateCollectibles(dt: number)
	-- Prune destroyed entries.
	local i = 1
	while i <= #collectibles do
		if not collectibles[i].Model.Parent then
			table.remove(collectibles, i)
		else
			i += 1
		end
	end
	local now = os.clock()
	if countCollectibles("Crate") < OceanConfig.CollectibleCrateMax and now >= nextCrateAt then
		local x, z = pickCollectiblePoint()
		table.insert(collectibles, buildCollectible("Crate", x, z))
		nextCrateAt = now + 6
	end
	if countCollectibles("Bottle") < OceanConfig.CollectibleBottleMax and now >= nextBottleAt then
		local x, z = pickCollectiblePoint()
		table.insert(collectibles, buildCollectible("Bottle", x, z))
		nextBottleAt = now + 6
	end
	for _, entry in collectibles do
		if entry.Model.Parent then
			-- Drift slowly in open water and bounce off the soft inner bounds.
			local dx = math.cos(entry.Heading) * OceanConfig.CollectibleDriftSpeed * dt
			local dz = math.sin(entry.Heading) * OceanConfig.CollectibleDriftSpeed * dt
			local nx = entry.X + dx
			local nz = entry.Z + dz
			if nx < -540 or nx > 540 then
				entry.Heading = math.pi - entry.Heading
				nx = math.clamp(nx, -540, 540)
			end
			if nz < -600 or nz > -235 then
				entry.Heading = -entry.Heading
				nz = math.clamp(nz, -600, -235)
			end
			entry.X = nx
			entry.Z = nz
			local bob = math.sin(now * 1.4 + entry.Serial * 1.7) * 0.09
			local y = entry.BaseY + bob
			entry.Model:PivotTo(CFrame.new(nx, y, nz) * CFrame.Angles(0, entry.Heading * 0.35, math.sin(now * 1.1 + entry.Serial) * 0.06))
		end
	end
end

function BoatService.clearCollectibles()
	for _, entry in collectibles do
		entry.Model:Destroy()
	end
	table.clear(collectibles)
	nextCrateAt = os.clock() + 15
	nextBottleAt = os.clock() + 30
end

-- Player lifecycle -------------------------------------------------------------

local function hookPlayer(player: Player)
	if hookPlayers[player] then
		return
	end
	hookPlayers[player] = true
	local function bindCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(function()
				BoatService.clearForPlayer(player, false)
			end)
		end
	end
	player.CharacterAdded:Connect(bindCharacter)
	if player.Character then
		task.spawn(function()
			local character = player.Character
			if character then
				bindCharacter(character)
			end
		end)
	end
	player.CharacterRemoving:Connect(function()
		task.defer(function()
			BoatService.clearForPlayer(player, false)
		end)
	end)
	DataService.onPlayerDataLoaded(function(loaded: Player)
		if loaded == player then
			sync(player)
		end
	end)
	if DataService.getData(player) then
		sync(player)
	end
end

function BoatService.init()
	if initialised then
		return
	end
	initialised = true

	oceanBaseY = 0
	OceanBuilder.setupCollisionGroups()
	local zones = Workspace:FindFirstChild("ExplorationZones")
	if zones then
		local coast = zones:FindFirstChild("CoastalShore")
		if coast then
			local shallow = coast:FindFirstChild("Water")
			if shallow then
				local first = shallow:FindFirstChild("SeaWater_0_0")
				if first and first:IsA("BasePart") then
					oceanBaseY = first.Position.Y - 0.3
				end
			end
		end
	end
	-- Fall back to the actual terrain/baseplate top if the ocean was not built.
	if oceanBaseY == 0 then
		local baseplate = Workspace:FindFirstChild("Baseplate")
		if baseplate and baseplate:IsA("BasePart") then
			oceanBaseY = baseplate.Position.Y + baseplate.Size.Y * 0.5
		end
	end
	waterY = oceanBaseY + OceanConfig.WaterTopOffset

	ensureRuntimeFolder(BOATS_FOLDER, Workspace)
	ensureRuntimeFolder(HOTSPOT_FOLDER, Workspace)
	ensureRuntimeFolder(COLLECTIBLE_FOLDER, Workspace)

	Net.on(Net.Events.BoatRequest, handleBoatRequest)

	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in Players:GetPlayers() do
		hookPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		BoatService.clearForPlayer(player, false)
		hookPlayers[player] = nil
		pushSerial[player] = nil
		pushActive[player] = nil
		ideaSerial[player] = nil
		nearLimitSent[player] = nil
	end)

	task.spawn(physicsLoop)
	task.spawn(function()
		while true do
			task.wait(BoatConfig.WalkerCheckInterval)
			walkerTick()
			boundsTick()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(BoatConfig.SyncInterval)
			syncTick()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(5)
			updateHotspots()
		end
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(0.25)
			local now = os.clock()
			updateCollectibles(math.min(0.25, now - last))
			last = now
		end
	end)

	print("[SaltpineCove][Ocean] boat rentals, wading limit, hotspots, and drifting finds ready")
end

return BoatService
