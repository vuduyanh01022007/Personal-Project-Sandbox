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
}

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

local function setFlying(player: Player, flying: boolean)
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
	end

	-- Everyone reconciles against this; duplicates are already suppressed
	-- because onFlightRequest returns early when state is unchanged.
	Net.fireAll(Net.Events.FlightState, player.UserId, flying)
end

local function onFlightRequest(player: Player, wanted: any)
	if type(wanted) ~= "boolean" then
		return
	end
	if not isAlive(player) then
		return
	end

	local record = records[player]
	if not record then
		record = {
			Flying = false,
			Boosting = false,
			LastPosition = Vector3.zero,
			LastCheck = os.clock(),
		}
		records[player] = record
	end

	if wanted == record.Flying then
		return
	end

	if wanted then
		local humanoid = getHumanoid(player)
		if not isAlive(player) or (humanoid and humanoid:GetState() == Enum.HumanoidStateType.Dead) then
			-- Deny explicitly so a waiting client can clear its pending state.
			Net.fireClient(player, Net.Events.FlightState, player.UserId, false)
			return
		end
		if not getRoot(player) then
			-- Without a root the guard cannot track the character.
			Net.fireClient(player, Net.Events.FlightState, player.UserId, false)
			return
		end
	end

	setFlying(player, wanted)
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

		-- Instantaneous speed cap. The displacement check below catches
		-- teleports, but without this a client could hold a speed just above
		-- the cap and pass every averaged sample forever.
		local velocity = root.AssemblyLinearVelocity
		if velocity.Magnitude > FlightConfig.HardSpeedCap then
			root.AssemblyLinearVelocity = velocity.Unit * FlightConfig.HardSpeedCap
		end

		local now = os.clock()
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
	records[player] = {
		Flying = false,
		Boosting = false,
		LastPosition = Vector3.zero,
		LastCheck = os.clock(),
	}

	restoreGroundMovement(player)

	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			local record = records[player]
			if record then
				record.Flying = false
				record.Boosting = false
			end
		end)
	end

	character:WaitForChild("HumanoidRootPart", 10)
	local record = records[player]
	local root = getRoot(player)
	if record and root then
		record.LastPosition = root.Position
		record.LastCheck = os.clock()
	end
end

local function onPlayerAdded(player: Player)
	records[player] = {
		Flying = false,
		Boosting = false,
		LastPosition = Vector3.zero,
		LastCheck = os.clock(),
	}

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

-- Used by a city reset. The client also receives CityReset so its local flight
-- state and mouse lock stop at the same time.
function FlightService.resetFlight(player: Player)
	if records[player] then
		setFlying(player, false)
	end
end

return FlightService
