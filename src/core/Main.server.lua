--!nolint
-- Server bootstrap: remotes, data, meta, the arena/lobby and mode transitions.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = require(ReplicatedStorage.Config.Shared)
local DataService = require(script.Parent.DataService)
local MetaService = require(script.Parent.MetaService)
local PracticeService = require(script.Parent.PracticeService)
local MatchStateMachine = require(script.Parent.MatchStateMachine)
local CourtBuilder = require(script.Parent.CourtBuilder)

local remotesFolder = Instance.new("Folder")
remotesFolder.Name = "Remotes"

local function makeRemote(className, name)
	local remote = Instance.new(className)
	remote.Name = name
	remote.Parent = remotesFolder
	return remote
end

local remotes = {
	MetaState = makeRemote("RemoteEvent", "MetaState"),
	MatchState = makeRemote("RemoteEvent", "MatchState"),
	Notify = makeRemote("RemoteEvent", "Notify"),
	Hit = makeRemote("RemoteEvent", "Hit"),
	Serve = makeRemote("RemoteEvent", "Serve"),
	Special = makeRemote("RemoteEvent", "Special"),
	Dive = makeRemote("RemoteEvent", "Dive"),
	Practice = makeRemote("RemoteEvent", "Practice"),
	Match2v2 = makeRemote("RemoteEvent", "Match2v2"),
	LeaveMatch = makeRemote("RemoteEvent", "LeaveMatch"),
	Shake = makeRemote("RemoteEvent", "Shake"),
	Spin = makeRemote("RemoteFunction", "Spin"),
	EquipStyle = makeRemote("RemoteFunction", "EquipStyle"),
	EquipAbility = makeRemote("RemoteFunction", "EquipAbility"),
	RedeemCode = makeRemote("RemoteFunction", "RedeemCode"),
}

remotesFolder.Parent = ReplicatedStorage

local court = CourtBuilder.build()
DataService.init()
MetaService.init(remotes)
PracticeService.init(remotes)
MatchStateMachine.init(remotes)

local LOBBY_SPAWN = CFrame.new(0, 1.5, -62)
local COURT_SPAWN = CFrame.new(-6, Shared.CourtTop + 3, -16)

local function teleport(player, cf)
	local char = player.Character
	if char then
		pcall(function()
			char:PivotTo(cf)
		end)
	end
end

local function sendToCourt(player, mode)
	PracticeService.endSession(player)
	MatchStateMachine.endMatch(player)
	teleport(player, COURT_SPAWN)
	if mode == "practice" then
		PracticeService.startSession(player)
	else
		MatchStateMachine.startMatch(player)
	end
end

local function sendToLobby(player)
	MatchStateMachine.endMatch(player)
	PracticeService.endSession(player)
	teleport(player, LOBBY_SPAWN)
end

-- Teleport plates (lobby -> court, court -> lobby).
local padCooldown = {}
local function bindPad(pad)
	pad.Touched:Connect(function(hit)
		local parent = hit.Parent
		local player = Players:GetPlayerFromCharacter(parent)
		if not player and parent and parent.Parent then
			player = Players:GetPlayerFromCharacter(parent.Parent)
		end
		if not player then
			return
		end
		local now = os.clock()
		if padCooldown[player] and now - padCooldown[player] < 2 then
			return
		end
		padCooldown[player] = now

		local mode = pad:GetAttribute("mode")
		if mode == "lobby" then
			sendToLobby(player)
		else
			sendToCourt(player, mode)
		end
	end)
end

for _, pad in ipairs(court.lobbyPads or {}) do
	bindPad(pad)
end
if court.returnPad then
	bindPad(court.returnPad)
end

remotes.Match2v2.OnServerEvent:Connect(function(player)
	sendToCourt(player, "casual")
end)

remotes.LeaveMatch.OnServerEvent:Connect(function(player)
	sendToLobby(player)
end)

local function onPlayerAdded(player)
	task.spawn(function()
		local data = DataService.load(player)
		DataService.attachLeaderstats(player, data)
		MetaService.pushMetaState(player)
	end)
end

local function onPlayerRemoving(player)
	DataService.save(player)
	MatchStateMachine.endMatch(player)
	PracticeService.endSession(player)
	padCooldown[player] = nil
	DataService.release(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

print("[VolleyballLegends] Server ready.")
