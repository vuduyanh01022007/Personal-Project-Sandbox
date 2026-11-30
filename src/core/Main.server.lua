--!nolint
-- Server bootstrap: remotes, data, meta, practice court and 2v2 matches.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

CourtBuilder.build()
DataService.init()
MetaService.init(remotes)
PracticeService.init(remotes)
MatchStateMachine.init(remotes)

-- Mode transitions: practice (default) <-> 2v2 match.
remotes.Match2v2.OnServerEvent:Connect(function(player)
	PracticeService.endSession(player)
	MatchStateMachine.startMatch(player)
end)

remotes.LeaveMatch.OnServerEvent:Connect(function(player)
	MatchStateMachine.endMatch(player)
	PracticeService.startSession(player)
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
	DataService.release(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

print("[VolleyballLegends] Server ready.")
