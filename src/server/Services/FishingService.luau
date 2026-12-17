--!strict
-- Phase 3 / Ocean rework fishing state machine. The server owns the session,
-- the bite roll, the fishing region (derived from its own water raycast), the
-- minigame parameters, and the reward. The client only reports a timing
-- result, which is checked against plausible timing.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local FishingConfig = require(Config:WaitForChild("FishingConfig"))
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))
local OceanConfig = require(Config:WaitForChild("OceanConfig"))

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local ToolService = require(script.Parent.ToolService)
local JournalService = require(script.Parent.JournalService)
local OnboardingService = require(script.Parent.OnboardingService)

type FishingState = "Idle" | "Casting" | "WaitingForBite" | "Reeling"

type Session = {
	State: FishingState,
	FishId: string?,
	BiteStartedAt: number?,
	Token: number,
	SweetSpotCenter: number?,
	SweetSpotSize: number?,
	MarkerSpeed: number?,
	Region: Types.OceanRegion?,
	Target: Vector3?,
	FromBoat: boolean,
}

local sessions: { [Player]: Session } = {}
local initialised = false

local FishingService = {}

local function getSession(player: Player): Session
	local session = sessions[player]
	if not session then
		session = {
			State = "Idle",
			FishId = nil,
			BiteStartedAt = nil,
			Token = 0,
			SweetSpotCenter = nil,
			SweetSpotSize = nil,
			MarkerSpeed = nil,
			Region = nil,
			Target = nil,
			FromBoat = false,
		}
		sessions[player] = session
	end
	return session
end

local function resetSession(session: Session)
	session.State = "Idle"
	session.FishId = nil
	session.BiteStartedAt = nil
	session.SweetSpotCenter = nil
	session.SweetSpotSize = nil
	session.MarkerSpeed = nil
	session.Region = nil
	session.Target = nil
	session.FromBoat = false
end

local function closestDistanceToPart(part: BasePart, point: Vector3): number
	local localPoint = part.CFrame:PointToObjectSpace(point)
	local half = part.Size * 0.5
	local clamped = Vector3.new(
		math.clamp(localPoint.X, -half.X, half.X),
		math.clamp(localPoint.Y, -half.Y, half.Y),
		math.clamp(localPoint.Z, -half.Z, half.Z)
	)
	local worldPoint = part.CFrame:PointToWorldSpace(clamped)
	return (worldPoint - point).Magnitude
end

local function distanceToFishingZone(player: Player): number?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return nil
	end

	local best: number? = nil
	for _, instance in CollectionService:GetTagged("FishingZone") do
		if instance:IsA("BasePart") then
			local distance = closestDistanceToPart(instance, root.Position)
			if not best or distance < best then
				best = distance
			end
		end
	end
	return best
end

-- Server-authoritative boat lookup: a boat is "the player's" only when the
-- model in Workspace carries their OwnerUserId and its DriverSeat holds their
-- current character's Humanoid. Client attributes/positions are never read.
local function findOwnedBoat(player: Player): (Model?, VehicleSeat?)
	local folder = Workspace:FindFirstChild("SaltpineBoats")
	if not folder then
		return nil, nil
	end
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	for _, child in folder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == player.UserId then
			local seat = child:FindFirstChild("DriverSeat")
			if seat and seat:IsA("VehicleSeat") then
				if humanoid and seat.Occupant == humanoid then
					return child, seat
				end
			end
		end
	end
	return nil, nil
end

local function boatSpeed(model: Model): number
	local primary = model.PrimaryPart
	if primary and primary:IsA("BasePart") then
		return primary.AssemblyLinearVelocity.Magnitude
	end
	local seat = model:FindFirstChild("DriverSeat")
	if seat and seat:IsA("BasePart") then
		return seat.AssemblyLinearVelocity.Magnitude
	end
	return 0
end

-- A cast is only valid when the topmost surface at that spot is tagged
-- FishingZone inside the playable fishing bounds. Returns the authoritative
-- region derived from the raycast hit itself.
local function isWaterPoint(point: Vector3): (boolean, Types.OceanRegion?, Vector3?)
	if not OceanConfig.isInFishingBounds(point.X, point.Z) then
		return false, nil, nil
	end
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if character then
			table.insert(ignore, character)
		end
	end
	-- Boats, collectibles, and hotspot rings never block the water hit.
	for _, name in { "SaltpineFishingLocal", "SaltpineBoats", "SaltpineOceanCollectibles", "SaltpineOceanHotspots" } do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local hit = Workspace:Raycast(point + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0), params)
	if
		hit
		and hit.Instance:IsA("BasePart")
		and CollectionService:HasTag(hit.Instance, "FishingZone")
		and OceanConfig.isInFishingBounds(hit.Position.X, hit.Position.Z)
	then
		local region: Types.OceanRegion = OceanConfig.getRegion(hit.Position.X, hit.Position.Z) :: Types.OceanRegion
		return true, region, hit.Position
	end
	return false, nil, nil
end

-- Active fish-school hotspots grant a small luck bonus to casts landing
-- within their advertised radius (server-built models in Workspace).
local function hotspotLuckAt(target: Vector3): number
	local folder = Workspace:FindFirstChild("SaltpineOceanHotspots")
	if not folder then
		return 1
	end
	local best = 1
	for _, child in folder:GetChildren() do
		if child:IsA("Model") then
			local hx = child:GetAttribute("HotspotX")
			local hz = child:GetAttribute("HotspotZ")
			local radius = child:GetAttribute("HotspotRadius")
			if typeof(hx) == "number" and typeof(hz) == "number" and typeof(radius) == "number" then
				local dx = target.X - hx
				local dz = target.Z - hz
				if dx * dx + dz * dz <= radius * radius then
					best = math.max(best, OceanConfig.HotspotLuckMultiplier)
				end
			end
		end
	end
	return best
end

-- Any tier of rod works. Upgrades remove the tier-1 item, so look the equipped
-- rod up by ToolKind instead of a single hard-coded item id.
local function hasFishingRod(player: Player): boolean
	local data = DataService.getData(player)
	if not data then
		return false
	end
	for itemId, count in data.Inventory do
		if count > 0 then
			local item = ItemsConfig.get(itemId)
			if item and item.Category == "Tool" and item.ToolKind == "FishingRod" then
				return true
			end
		end
	end
	return false
end

-- Marker position (0..1) after `elapsed` seconds, mirroring the client's
-- triangle wave so the server can judge the reel without trusting the client.
local function markerPosition(elapsed: number, speed: number): number
	local cycle = (elapsed * speed) % 2
	if cycle < 0 then
		cycle += 2
	end
	return if cycle <= 1 then cycle else 2 - cycle
end

-- Allows a little network latency by checking whether the marker passed
-- through the sweet spot in the moments before the click arrived.
local function markerHitNoClientTrust(
	elapsed: number,
	speed: number,
	center: number,
	size: number
): boolean
	local half = math.max(0, size) * 0.5
	local lookback = 0.42
	local step = 0.02
	local from = math.max(0, elapsed - lookback)
	local t = from
	while t <= elapsed + 0.0001 do
		if math.abs(markerPosition(t, speed) - center) <= half then
			return true
		end
		t += step
	end
	return false
end

-- Phase 4 rod tier luck, with a Phase 5 attribute hook that stacks cleanly.
local function getLuckMultiplier(player: Player): number
	local value = player:GetAttribute("LuckMultiplier")
	local buff = if typeof(value) == "number" and value > 0 then value else 1.0
	return ToolService.GetFishingStats(player).LuckMultiplier * buff
end

local function fireFeedback(player: Player, position: Vector3, kind: string, label: string, colorHex: string?)
	local event: Types.FeedbackEvent = {
		Position = position,
		Kind = kind,
		Label = label,
		ColorHex = colorHex,
	}
	Net.fireClient(player, Net.Events.WorldFeedback, event)
end

local function playerRootPosition(player: Player): Vector3?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function cancelSession(player: Player, notify: boolean, message: string?)
	local session = sessions[player]
	if not session or session.State == "Idle" then
		return
	end
	session.Token += 1
	resetSession(session)
	if notify and player:IsDescendantOf(Players) then
		Net.fireClient(player, Net.Events.FishingCancelled, {
			Message = message or "The line went quiet.",
		})
	end
end

-- Returns nil when the session is still valid, otherwise a friendly cancel
-- message. Shared by the bite delay and the 1 Hz monitor.
local function boatSessionProblem(player: Player, session: Session): string?
	if not session.FromBoat then
		return nil
	end
	local model, seat = findOwnedBoat(player)
	if not model or not seat then
		return "The boat drifted off - the line went quiet."
	end
	if boatSpeed(model) > FishingConfig.BoatCancelSpeed then
		return "The boat is moving - hold still to fish."
	end
	return nil
end

local function cast(player: Player, target: any)
	local session = getSession(player)
	if session.State ~= "Idle" then
		Net.fireClient(player, Net.Events.FishingCancelled, { Message = "" })
		return
	end
	if not DataService.getData(player) then
		Net.fireClient(player, Net.Events.FishingCancelled, { Message = "" })
		return
	end
	if not hasFishingRod(player) then
		Net.fireClient(player, Net.Events.FishingCancelled, {
			Message = "You need a fishing rod first.",
		})
		return
	end
	if typeof(target) ~= "Vector3" then
		Net.fireClient(player, Net.Events.FishingCancelled, {
			Message = "Aim at open water to cast.",
		})
		return
	end

	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		Net.fireClient(player, Net.Events.FishingCancelled, { Message = "" })
		return
	end

	local boatModel, boatSeat = findOwnedBoat(player)
	local fromBoat = boatModel ~= nil and boatSeat ~= nil
	if fromBoat and boatModel then
		if boatSpeed(boatModel) > FishingConfig.BoatCastSpeed then
			Net.fireClient(player, Net.Events.FishingCancelled, {
				Message = "Hold still to fish from the boat.",
			})
			return
		end
	end

	local distance = distanceToFishingZone(player)
	if not distance or distance > FishingConfig.CastDistance then
		Net.fireClient(player, Net.Events.FishingCancelled, {
			Message = "Stand closer to the water to cast.",
		})
		return
	end

	local reach = (target - root.Position).Magnitude
	if reach < FishingConfig.MinCastDistance or reach > FishingConfig.MaxCastDistance then
		Net.fireClient(player, Net.Events.FishingCancelled, {
			Message = "That cast is out of range.",
		})
		return
	end
	local waterOk, rawRegion, hitPoint = isWaterPoint(target)
	local region = rawRegion :: Types.OceanRegion?
	if not waterOk or not region or not hitPoint then
		Net.fireClient(player, Net.Events.FishingCancelled, {
			Message = "The line needs to land on open water.",
		})
		return
	end

	session.State = "WaitingForBite"
	session.Token += 1
	session.Region = region :: Types.OceanRegion
	session.Target = hitPoint
	session.FromBoat = fromBoat
	local token = session.Token
	fireFeedback(player, target, "BobberPlop", "Plop!", "#9fd0ff")
	local biteDelay = FishingConfig.BiteMinSeconds
		+ math.random() * (FishingConfig.BiteMaxSeconds - FishingConfig.BiteMinSeconds)

	task.delay(biteDelay, function()
		if sessions[player] ~= session or session.State ~= "WaitingForBite" or session.Token ~= token then
			return
		end
		if not player:IsDescendantOf(Players) then
			resetSession(session)
			return
		end

		local currentDistance = distanceToFishingZone(player)
		if not currentDistance or currentDistance > FishingConfig.CancelDistance then
			cancelSession(player, true, "You drifted away from the water.")
			return
		end
		local boatProblem = boatSessionProblem(player, session)
		if boatProblem then
			cancelSession(player, true, boatProblem)
			return
		end

		local targetPoint = session.Target
		local luck = getLuckMultiplier(player)
		if targetPoint then
			luck *= hotspotLuckAt(targetPoint)
		end
		local fish = FishingConfig.rollFish(luck, session.Region)
		local rod = ToolService.GetFishingStats(player)
		local sweetSpotCenter = 0.25 + math.random() * 0.5
		session.State = "Reeling"
		session.FishId = fish.Id
		session.BiteStartedAt = os.clock()
		session.SweetSpotCenter = sweetSpotCenter
		session.SweetSpotSize = fish.SweetSpotSize + rod.SweetSpotBonus
		session.MarkerSpeed = fish.MarkerSpeed

		Net.fireClient(player, Net.Events.FishingBite, {
			FishId = fish.Id,
			DisplayName = fish.DisplayName,
			Rarity = fish.Rarity,
			AccentColor = fish.AccentColor,
			SweetSpotSize = session.SweetSpotSize,
			MarkerSpeed = session.MarkerSpeed,
			SweetSpotCenter = sweetSpotCenter,
			Region = session.Region,
		})
	end)
end

local function finishCatch(player: Player, session: Session)
	local fishId = session.FishId
	local fish = if fishId then ItemsConfig.get(fishId) else nil
	if not fish then
		cancelSession(player, true, "The line went slack.")
		return
	end

	if not InventoryService.add(player, fish.Id, 1, false) then
		cancelSession(player, true, "Your satchel is too full for that catch.")
		return
	end
	InventoryService.sync(player)
	local isFirst = JournalService.RecordDiscovery(player, fish.Id)

	Net.fireClient(player, Net.Events.FishingResult, {
		Success = true,
		FishId = fish.Id,
		DisplayName = fish.DisplayName,
		Rarity = fish.Rarity,
		SellPrice = fish.SellPrice,
		IsFirst = isFirst,
	})
	local rootPos = playerRootPosition(player)
	if rootPos then
		fireFeedback(player, rootPos + Vector3.new(0, 3, 0), "FishCatch", `+1 {fish.DisplayName}`, "#86c5d8")
		if isFirst then
			fireFeedback(player, rootPos + Vector3.new(0, 3, 0), "DiscoveryChime", `New discovery: {fish.DisplayName}`, "#f2c75c")
		end
	end
	OnboardingService.markStep(player, "explore_the_cove")
	resetSession(session)
end

local function reelResult(player: Player, _success: any)
	local session = sessions[player]
	if not session or session.State ~= "Reeling" or not session.FishId or not session.BiteStartedAt then
		return
	end

	-- The client starts its marker when the bite arrives, one network hop after
	-- this server timestamp. Remove that hop so a correct press stays correct
	-- on a high-latency connection.
	local halfTrip = math.clamp(player:GetNetworkPing() * 0.5, 0, 0.6)
	local elapsed = math.max(0, os.clock() - session.BiteStartedAt - halfTrip)
	if elapsed < FishingConfig.MinReelSeconds or elapsed > FishingConfig.MaxReelSeconds then
		cancelSession(player, true, "The moment passed - the fish slipped away.")
		return
	end

	local distance = distanceToFishingZone(player)
	if not distance or distance > FishingConfig.CancelDistance then
		cancelSession(player, true, "You moved too far from the water.")
		return
	end
	local boatProblem = boatSessionProblem(player, session)
	if boatProblem then
		cancelSession(player, true, boatProblem)
		return
	end

	local center = session.SweetSpotCenter
	local size = session.SweetSpotSize
	local speed = session.MarkerSpeed
	if not center or not size or not speed then
		cancelSession(player, true, "The line went slack.")
		return
	end

	-- The client's button press is only a timestamp. Position is derived from
	-- the server's own bite clock, so an exploiter cannot force a success flag.
	if markerHitNoClientTrust(elapsed, speed, center, size) then
		finishCatch(player, session)
	else
		Net.fireClient(player, Net.Events.FishingResult, {
			Success = false,
			Message = "The fish slipped away. Cast again when you are ready.",
		})
		resetSession(session)
	end
end

local function monitorSessions()
	while true do
		task.wait(1)
		for player, session in sessions do
			if session.State ~= "Idle" then
				if not player:IsDescendantOf(Players) then
					resetSession(session)
					sessions[player] = nil
				else
					local distance = distanceToFishingZone(player)
					local boatProblem = boatSessionProblem(player, session)
					if not distance or distance > FishingConfig.CancelDistance then
						cancelSession(player, true, "You moved too far from the water.")
					elseif boatProblem then
						cancelSession(player, true, boatProblem)
					elseif
						session.State == "Reeling"
						and session.BiteStartedAt
						and os.clock() - session.BiteStartedAt > FishingConfig.ReelTimeoutSeconds
					then
						cancelSession(player, true, "The fish let go. Try again.")
					end
				end
			end
		end
	end
end

function FishingService.init()
	if initialised then
		return
	end
	initialised = true

	Net.on(Net.Events.FishingCast, function(player: Player, target: any)
		cast(player, target)
	end)

	Net.on(Net.Events.FishingReelResult, function(player: Player, success: any)
		reelResult(player, success)
	end)

	Net.on(Net.Events.FishingCancel, function(player: Player)
		cancelSession(player, false, nil)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		sessions[player] = nil
	end)

	task.spawn(monitorSessions)
	print("[SaltpineCove][Fishing] state machine ready")
end

function FishingService.cancelForPlayer(player: Player, message: string?)
	cancelSession(player, true, message)
end

return FishingService
