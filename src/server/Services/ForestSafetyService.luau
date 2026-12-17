--!strict
-- Heartwood Forest lantern safety. At night, in sea mist, or during rain a
-- player deep in the forest needs their Storm Lantern lit. Entering under those
-- conditions (or being inside when the hazard begins with a 60s grace timer)
-- and wandering into the deep trees unlit triggers a "lost in the forest"
-- rescue back to the trailhead and a dark-gray client overlay.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local AtmosphereConfig = require(Config:WaitForChild("AtmosphereConfig"))
local ForestConfig = require(Config:WaitForChild("ForestConfig"))

local AtmosphereService = require(script.Parent.AtmosphereService)
local DataService = require(script.Parent.DataService)

type PlayerForestState = {
	Inside: boolean,
	WasHazard: boolean,
	GraceUntil: number,
	LastRescueAt: number,
	Lit: boolean,
	FrozenUntil: number,
	FrozenRoot: BasePart?,
	LastPayloadKey: string,
}

local safetyStates: { [Player]: PlayerForestState } = {}
local started = false
local ForestSafetyService = {}

local function ownsLantern(player: Player): boolean
	local data = DataService.getData(player)
	if not data then
		return false
	end
	local count = data.Inventory.tool_lantern
	return typeof(count) == "number" and count >= 1
end

local function isLit(player: Player): boolean
	return player:GetAttribute("LanternOn") == true and ownsLantern(player)
end

local function toast(player: Player, message: string, tone: string)
	Net.fireClient(player, Net.Events.Toast, message, tone)
end

local function groundYAt(x: number, z: number): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { Workspace:FindFirstChild("SaltpineForest") }
	params.IgnoreWater = true
	local result = Workspace:Raycast(Vector3.new(x, 700, z), Vector3.new(0, -1000, 0), params)
	return if result then result.Position.Y else nil
end

local function rescuePlayer(player: Player, state: PlayerForestState)
	local character = player.Character
	if not character then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	state.LastRescueAt = os.clock()
	local arrival = ForestConfig.Arrival
	local ground = groundYAt(arrival.X, arrival.Z) or 0
	character:PivotTo(CFrame.new(arrival.X, ground + 3.2, arrival.Z))
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	state.FrozenRoot = root
	state.FrozenUntil = os.clock() + 1.8
	Net.fireClient(player, Net.Events.ForestRescue, {
		Title = "Lost in Heartwood Forest",
		Body = "The trees closed in without a light. A forest warden found you and led you back to the trailhead — rescued.",
		Rescued = true,
	})
end

local function syncPayload(player: Player, state: PlayerForestState, now: number)
	local lit = isLit(player)
	local hazard = state.Inside
		and AtmosphereConfig.isForestHazard(AtmosphereService.getWeather(), AtmosphereService.getState().IsNight)
	local graceRemaining = math.max(0, math.ceil(state.GraceUntil - now))
	local needsLight = hazard and not lit
	local payload = {
		Inside = state.Inside,
		Hazard = hazard,
		Lit = lit,
		NeedsLight = needsLight,
		GraceRemaining = if needsLight then graceRemaining else 0,
		Deep = false,
		WarningActive = needsLight and graceRemaining > 0,
	}
	local character = player.Character
	if character then
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			payload.Deep = state.Inside and ForestConfig.isDeep(root.Position.X, root.Position.Z)
		end
	end
	local key = table.concat({
		tostring(payload.Inside),
		tostring(payload.Hazard),
		tostring(payload.Lit),
		tostring(payload.NeedsLight),
		tostring(payload.GraceRemaining),
		tostring(payload.Deep),
	}, "|")
	if key ~= state.LastPayloadKey then
		state.LastPayloadKey = key
		Net.fireClient(player, Net.Events.ForestState, payload)
	end
end

local function tickPlayer(player: Player, state: PlayerForestState, now: number)
	if state.FrozenRoot then
		if now >= state.FrozenUntil then
			if state.FrozenRoot.Parent then
				state.FrozenRoot.Anchored = false
			end
			state.FrozenRoot = nil
		end
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		state.Inside = false
		syncPayload(player, state, now)
		return
	end

	local inside = ForestConfig.isInside(root.Position.X, root.Position.Z)
	local weatherHazard = AtmosphereConfig.isForestHazard(AtmosphereService.getWeather(), AtmosphereService.getState().IsNight)
	local hazard = inside and weatherHazard

	-- A 60-second warning is granted only when the hazard turns on while the
	-- player is already inside the forest. Entering during an active hazard
	-- gives no grace period; turning the lantern on clears everything.
	if hazard and not state.WasHazard then
		if state.Inside then
			state.GraceUntil = now + ForestConfig.WarningSeconds
		else
			state.GraceUntil = 0
		end
	end
	if not hazard then
		state.GraceUntil = 0
	end
	state.Inside = inside
	state.WasHazard = hazard

	local lit = isLit(player)
	if hazard and not lit and inside then
		local deep = ForestConfig.isDeep(root.Position.X, root.Position.Z)
		local inGrace = now < state.GraceUntil
		if deep and not inGrace and now - state.LastRescueAt >= ForestConfig.RescueCooldown then
			rescuePlayer(player, state)
		end
	end
	syncPayload(player, state, now)
end

local function onToggleLantern(player: Player)
	if not ownsLantern(player) then
		toast(player, "You need a Storm Lantern first.", "error")
		return
	end
	local nextOn = player:GetAttribute("LanternOn") ~= true
	player:SetAttribute("LanternOn", nextOn)
	toast(player, if nextOn then "Storm Lantern lit. Its glow pushes back the dark forest." else "Storm Lantern snuffed.", if nextOn then "success" else "info")
	local state = safetyStates[player]
	if state and nextOn then
		state.GraceUntil = 0
	end
end

function ForestSafetyService.init()
	if started then
		return
	end
	started = true

	Net.on(Net.Events.ToggleLantern, function(player: Player)
		onToggleLantern(player)
	end)

	local function hookPlayer(player: Player)
		if safetyStates[player] then
			return
		end
		safetyStates[player] = {
			Inside = false,
			WasHazard = false,
			GraceUntil = 0,
			LastRescueAt = -math.huge,
			Lit = false,
			FrozenUntil = 0,
			FrozenRoot = nil,
			LastPayloadKey = "",
		}
		player.CharacterAdded:Connect(function(character)
			player:SetAttribute("LanternOn", false)
			local state = safetyStates[player]
			if state then
				state.GraceUntil = 0
				state.LastPayloadKey = ""
				state.WasHazard = false
				if state.FrozenRoot then
					state.FrozenRoot = nil
				end
			end
			task.delay(0.2, function()
				if player.Parent then
					local charRoot = character:FindFirstChild("HumanoidRootPart")
					if charRoot and charRoot:IsA("BasePart") then
						charRoot.Anchored = false
					end
				end
			end)
		end)
		player:SetAttribute("LanternOn", false)
	end

	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in Players:GetPlayers() do
		hookPlayer(player)
	end
	DataService.onPlayerDataLoaded(function(player: Player)
		if not safetyStates[player] then
			hookPlayer(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local state = safetyStates[player]
		if state and state.FrozenRoot and state.FrozenRoot.Parent then
			state.FrozenRoot.Anchored = false
		end
		safetyStates[player] = nil
	end)

	task.spawn(function()
		while started do
			local now = os.clock()
			for player, state in safetyStates do
				tickPlayer(player, state, now)
			end
			task.wait(0.4)
		end
	end)

	print("[SaltpineCove][ForestSafety] lantern rules and deep-forest rescue ready")
end

return ForestSafetyService
