--!strict
-- Centralised remote plumbing. The server creates one RemoteEvent per channel
-- and the client waits for the folder. Each channel has a clear direction.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "SkylineNet"

export type EventCallback = (...any) -> ()
export type FunctionHandler = (Player, ...any) -> ...any

local EVENTS: { [string]: string } = {
	-- Client -> server: intent only. The server validates and owns the result.
	FlightRequest = "FlightRequest",
	BoostRequest = "BoostRequest",
	ResetCityRequest = "ResetCityRequest",
	-- Client -> server: the client is about to land hard and reports where.
	GroundCrashRequest = "GroundCrashRequest",
	-- Client -> server: the player jumped into flight with F.
	TakeoffBlastRequest = "TakeoffBlastRequest",
	-- Client -> server: the X skill, with the zigzag path to fly and slam.
	RealityBreakRequest = "RealityBreakRequest",
	-- Client -> server: the V skill, with the point to drop the asteroid on.
	AsteroidRequest = "AsteroidRequest",
	-- Client -> server: the C skill, with the point to focus the storm on.
	LightningRequest = "LightningRequest",
	-- Client -> server: a sonic boom fired, with where and which way.
	SonicBoom = "SonicBoom",
	-- Server -> the caster: an asteroid request was accepted and is falling.
	AsteroidAccepted = "AsteroidAccepted",
	-- Server -> the caster: a lightning barrage was accepted.
	LightningAccepted = "LightningAccepted",

	-- Server -> client: feedback and rejection messages.
	Toast = "Toast",
	-- Server -> all clients: accepted flight-state transitions, so everyone
	-- reconciles against the server's authority.
	FlightState = "FlightState",
	-- A building or the ground was hit, with the point, shake and kind.
	CityCrash = "CityCrash",
	-- The enhanced sonic boom detonated at a point.
	SonicBoomEnhanced = "SonicBoomEnhanced",
	-- An F takeoff left a blast cluster behind.
	TakeoffBlast = "TakeoffBlast",
	-- A sky asteroid hit the city, with its point, blast radius and size.
	AsteroidImpact = "AsteroidImpact",
	-- The sky is about to darken and the rock will fall after a spark.
	AsteroidIncoming = "AsteroidIncoming",
	-- A lightning barrage is about to rake the area; the sky turns deep blue.
	LightningIncoming = "LightningIncoming",
	-- The X skill was accepted; clients invert and play the light show.
	RealityBreakAccepted = "RealityBreakAccepted",
	RealityBreakIncoming = "RealityBreakIncoming",
	RealityBreakHit = "RealityBreakHit",
	-- One bolt connected with an object. Clients draw the bolt and the blast.
	LightningStrike = "LightningStrike",
	-- The city was rebuilt; clients stop flight and let the server reposition.
	CityReset = "CityReset",
}

local FUNCTIONS: { [string]: string } = {
	GetSnapshot = "GetSnapshot",
}

local Net = {
	Events = EVENTS,
	Functions = FUNCTIONS,
}

local remoteCache: { [string]: Instance } = {}
local initialised = false

local function isServer(): boolean
	return RunService:IsServer()
end

local function getRemote(name: string, className: string): Instance
	local cached = remoteCache[name]
	if cached and cached:IsA(className) then
		return cached
	end

	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME, 15)
	if not folder or not folder:IsA("Folder") then
		error(`[Net] Timed out waiting for ReplicatedStorage.{FOLDER_NAME}`, 2)
	end

	local remote = folder:WaitForChild(name, 15)
	if not remote then
		error(`[Net] Timed out waiting for remote "{name}"`, 2)
	end
	if not remote:IsA(className) then
		error(`[Net] Remote "{name}" is not a {className}`, 2)
	end

	remoteCache[name] = remote
	return remote
end

function Net.init()
	if not isServer() then
		error("Net.init() can only be called on the server", 2)
	end
	if initialised then
		return
	end
	initialised = true

	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and not existing:IsA("Folder") then
		existing:Destroy()
		existing = nil
	end

	local folder: Folder
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end

	for _, name in EVENTS do
		local remote = folder:FindFirstChild(name)
		if remote and not remote:IsA("RemoteEvent") then
			remote:Destroy()
			remote = nil
		end
		if not remote then
			local event = Instance.new("RemoteEvent")
			event.Name = name
			event.Parent = folder
		end
	end

	for _, name in FUNCTIONS do
		local remote = folder:FindFirstChild(name)
		if remote and not remote:IsA("RemoteFunction") then
			remote:Destroy()
			remote = nil
		end
		if not remote then
			local fn = Instance.new("RemoteFunction")
			fn.Name = name
			fn.Parent = folder
		end
	end
end

-- Server callbacks receive (player, ...). Client callbacks receive (...).
function Net.on(name: string, callback: EventCallback): RBXScriptConnection
	local remote = getRemote(name, "RemoteEvent") :: RemoteEvent
	if isServer() then
		return remote.OnServerEvent:Connect(function(player, ...)
			callback(player, ...)
		end)
	end
	return remote.OnClientEvent:Connect(function(...)
		callback(...)
	end)
end

function Net.fireServer(name: string, ...: any)
	if isServer() then
		error("Net.fireServer() can only be called on the client", 2)
	end
	local remote = getRemote(name, "RemoteEvent") :: RemoteEvent
	remote:FireServer(...)
end

function Net.fireClient(player: Player, name: string, ...: any)
	if not isServer() then
		error("Net.fireClient() can only be called on the server", 2)
	end
	local remote = getRemote(name, "RemoteEvent") :: RemoteEvent
	remote:FireClient(player, ...)
end

function Net.fireAll(name: string, ...: any)
	if not isServer() then
		error("Net.fireAll() can only be called on the server", 2)
	end
	local remote = getRemote(name, "RemoteEvent") :: RemoteEvent
	remote:FireAllClients(...)
end

function Net.handleFunction(name: string, handler: FunctionHandler)
	if not isServer() then
		error("Net.handleFunction() can only be called on the server", 2)
	end
	local remote = getRemote(name, "RemoteFunction") :: RemoteFunction
	remote.OnServerInvoke = function(player, ...)
		return handler(player, ...)
	end
end

function Net.invokeServer(name: string, ...: any): any
	if isServer() then
		error("Net.invokeServer() can only be called on the client", 2)
	end
	local remote = getRemote(name, "RemoteFunction") :: RemoteFunction
	return remote:InvokeServer(...)
end

return Net
