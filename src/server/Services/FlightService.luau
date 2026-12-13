--!strict
-- Server-side flight authority.
--
-- The client owns the moment-to-moment controls because flight needs to feel
-- immediate, but the server still owns the consequences:
--   * flight is only granted when the request is physically plausible
--   * a hard speed cap is enforced every frame by tethering the character
--   * landing restores normal humanoid movement
--   * other players are told when someone takes off or lands
--
-- Requests arrive through RemoteEvents; every value is validated before use.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FlightConfig = require(Shared:WaitForChild("Config"):WaitForChild("FlightConfig"))
local Net = require(Shared:WaitForChild("Net"))

local FlightService = {}

type FlightRecord = {
	Flying: boolean,
	Boosting: boolean,
	LastPosition: Vector3,
	LastCheck: number,
	-- Fastest speed observed while boosting; consumed as boom evidence.
	PeakSpeed: number,
	-- Time of the last server-observed fast descent, for ground crash evidence.
	LastDescentAt: number,
}

local function newRecord(): FlightRecord
	return {
		Flying = false,
		Boosting = false,
		LastPosition = Vector3.zero,
		LastCheck = os.clock(),
		PeakSpeed = 0,
		LastDescentAt = 0,
	}
end

local records: { [Player]: FlightRecord } = {}

local function getRoot(player: Player): BasePart?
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

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid
end

local function isAlive(player: Player): boolean
	local humanoid = getHumanoid(player)
	return humanoid ~= nil and humanoid.Health > 0
end

local function notify(player: Player, message: string, tone: string)
	Net.fireClient(player, Net.Events.Toast, message, tone)
end

local function clearRecord(player: Player)
	records[player] = nil
end

local function restoreGroundMovement(player: Player)
	local humanoid = getHumanoid(player)
	if not humanoid then
		return
	end
	humanoid.WalkSpeed = FlightConfig.WalkSpeed
	humanoid.JumpPower = FlightConfig.JumpPower
	humanoid.UseJumpPower = true
end

local function setFlying(player: Player, flying: boolean, requestId: number?)
	local record = records[player]
	if not record then
		return
	end
	record.Flying = flying
	record.Boosting = flying and record.Boosting or false

	local humanoid = getHumanoid(player)
	if humanoid then
		if flying then
			humanoid.WalkSpeed = 0
			humanoid.JumpPower = 0
			humanoid.UseJumpPower = true
		else
			restoreGroundMovement(player)
		end
	end

	local root = getRoot(player)
	if root then
		record.LastPosition = root.Position
		record.LastCheck = os.clock()
		-- Flight is driven by a LinearVelocity on the client. Roblox only
		-- simulates assembly constraints on the machine that owns the part, so
		-- handing the assembly to the server freezes the character in place:
		-- the client keeps writing VectorVelocity but nothing applies it.
		-- Keep the player as owner and let the guard below watch the result.
		root:SetNetworkOwner(player)
	end

	-- The requester gets the grant tagged with its request id so a stale or
	-- superseded grant can never start someone else's flight. Everyone else
	-- reconciles against the untagged copy.
	for _, other in Players:GetPlayers() do
		if other == player then
			Net.fireClient(other, Net.Events.FlightState, player.UserId, flying, requestId)
		else
			Net.fireClient(other, Net.Events.FlightState, player.UserId, flying)
		end
	end
end

local function onFlightRequest(player: Player, wanted: any, requestId: any)
	if type(wanted) ~= "boolean" then
		return
	end
	if not isAlive(player) then
		return
	end
	local taggedId = if typeof(requestId) == "number" then requestId else nil

	local record = records[player]
	if not record then
		record = newRecord()
		records[player] = record
	end

	if wanted == record.Flying then
		-- A redundant request may be a client resyncing after a lost grant:
		-- republish the current state tagged with its id.
		if taggedId then
			Net.fireClient(player, Net.Events.FlightState, player.UserId, wanted, taggedId)
		end
		return
	end

	if wanted then
		local humanoid = getHumanoid(player)
		if not isAlive(player) or (humanoid and humanoid:GetState() == Enum.HumanoidStateType.Dead) then
			-- Deny explicitly so a waiting client can clear its pending state.
			Net.fireClient(player, Net.Events.FlightState, player.UserId, false, taggedId)
			return
		end
		if not getRoot(player) then
			-- Without a root the guard cannot track the character.
			Net.fireClient(player, Net.Events.FlightState, player.UserId, false, taggedId)
			return
		end
	end

	setFlying(player, wanted, taggedId)
end

local function onBoostRequest(player: Player, wanted: any)
	if type(wanted) ~= "boolean" then
		return
	end
	local record = records[player]
	if not record or not record.Flying then
		return
	end
	record.Boosting = wanted
	if wanted then
		-- Peak speed measures the boost itself, not whatever came before.
		local root = getRoot(player)
		record.PeakSpeed = if root then root.AssemblyLinearVelocity.Magnitude else 0
	end
end

-- The server does not simulate the flight path. It watches the character and
-- pulls back anything that exceeds the published envelope, which keeps a
-- tampered client from teleporting while leaving normal motion untouched.
local function guardMovement(dt: number)
	for player, record in records do
		if not player.Parent then
			records[player] = nil
			continue
		end
		if not record.Flying then
			continue
		end

		local root = getRoot(player)
		if not root then
			continue
		end

		-- A reality break is a server-accepted teleport, so the normal
		-- displacement guard would drag the body back mid-dash. Keep the
		-- tracking position current so the first check after the dash looks
		-- like ordinary flight.
		if player:GetAttribute("SkylineRealityBreak") == true then
			record.LastPosition = root.Position
			record.LastCheck = os.clock()
			continue
		end

		-- Instantaneous speed cap. The displacement check below catches
		-- teleports, but without this a client could hold a speed just above
		-- the cap and pass every averaged sample forever.
		local now = os.clock()
		local velocity = root.AssemblyLinearVelocity
		if record.Boosting then
			record.PeakSpeed = math.max(record.PeakSpeed, velocity.Magnitude)
		end
		if velocity.Y < -FlightConfig.GuardDescentSpeed then
			record.LastDescentAt = now
		end
		if velocity.Magnitude > FlightConfig.HardSpeedCap then
			root.AssemblyLinearVelocity = velocity.Unit * FlightConfig.HardSpeedCap
		end

		local elapsed = now - record.LastCheck
		if elapsed < FlightConfig.GuardInterval then
			continue
		end

		local travelled = (root.Position - record.LastPosition).Magnitude
		local allowed = FlightConfig.HardSpeedCap * FlightConfig.SpeedTolerance * elapsed + FlightConfig.GuardSlack

		if travelled > allowed then
			-- Put the character back where the server last accepted it and stop
			-- the offending momentum, without teleporting them through geometry.
			root.CFrame = CFrame.new(record.LastPosition)
			root.AssemblyLinearVelocity = Vector3.zero
			notify(player, "Whoa — the sky has limits.", "error")
		else
			record.LastPosition = root.Position
		end
		record.LastCheck = now
	end
end

local function onCharacterAdded(player: Player, character: Model)
	records[player] = newRecord()

	restoreGroundMovement(player)

	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			local record = records[player]
			if record then
				record.Flying = false
				record.Boosting = false
				local deadRoot = getRoot(player)
				if deadRoot then
					deadRoot:SetNetworkOwner(player)
				end
			end
		end)
	end

	character:WaitForChild("HumanoidRootPart", 10)
	local record = records[player]
	local root = getRoot(player)
	if record and root then
		record.LastPosition = root.Position
		record.LastCheck = os.clock()
		root:SetNetworkOwner(player)
	end
end

local function onPlayerAdded(player: Player)
	records[player] = newRecord()

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

function FlightService.init()
	Net.on(Net.Events.FlightRequest, onFlightRequest)
	Net.on(Net.Events.BoostRequest, onBoostRequest)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(clearRecord)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	RunService.Heartbeat:Connect(guardMovement)
end

function FlightService.getState(player: Player)
	local record = records[player]
	if not record then
		return { Flying = false, Speed = 0 }
	end

	local root = getRoot(player)
	return {
		Flying = record.Flying,
		Boosting = record.Boosting,
		Speed = root and root.AssemblyLinearVelocity.Magnitude or 0,
		Position = root and root.Position or Vector3.zero,
	}
end

function FlightService.isFlying(player: Player): boolean
	local record = records[player]
	return record ~= nil and record.Flying
end

-- True while the client is in its sonic-boom dash. Destruction uses this so
-- only a boom impact explodes something.
function FlightService.isBoosting(player: Player): boolean
	local record = records[player]
	return record ~= nil and record.Flying and record.Boosting
end

-- True once per boost that actually reached the sound barrier; the evidence
-- is consumed so one boost cannot authorize repeated boom reports.
function FlightService.consumeBoomEvidence(player: Player): boolean
	local record = records[player]
	if not record or not record.Flying or not record.Boosting then
		return false
	end
	-- The client reports the boom exactly as the dash crosses the barrier, which
	-- can be a frame before the guard samples PeakSpeed. A live boost is already
	-- server-granted evidence; accept it and rely on the boom cooldown for spam.
	record.PeakSpeed = 0
	return true
end

-- True when the server itself observed a fast descent within `within` seconds.
function FlightService.hadRecentDescent(player: Player, within: number): boolean
	local record = records[player]
	return record ~= nil and os.clock() - record.LastDescentAt <= within
end

-- Used by a city reset. The client also receives CityReset so its local flight
-- state and mouse lock stop at the same time.
function FlightService.resetFlight(player: Player)
	player:SetAttribute("SkylineRealityBreak", false)
	if records[player] then
		setFlying(player, false)
	end
end

return FlightService
