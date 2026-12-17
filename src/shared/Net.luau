--!strict
-- Centralised remote plumbing. Server creates one RemoteEvent per channel and
-- one RemoteFunction for the initial snapshot; clients wait for the folder.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "SaltpineCoveNet"

export type EventCallback = (...any) -> ()
export type FunctionHandler = (Player, ...any) -> ...any

local EVENTS: { [string]: string } = {
	-- Server -> client
	DataSync = "DataSync",
	CoinsChanged = "CoinsChanged",
	InventoryChanged = "InventoryChanged",
	PlotUpdated = "PlotUpdated",
	ShelterStateSync = "ShelterStateSync",
	Toast = "Toast",
	OpenPanel = "OpenPanel",
	JournalSync = "JournalSync",
	DiscoveryUnlocked = "DiscoveryUnlocked",
	ToolsSync = "ToolsSync",
	ZonesSync = "ZonesSync",
	MerchantStateSync = "MerchantStateSync",
	MerchantStockSync = "MerchantStockSync",
	FishingBite = "FishingBite",
	FishingResult = "FishingResult",
	FishingCancelled = "FishingCancelled",
	AtmosphereSync = "AtmosphereSync",
	WeatherChanged = "WeatherChanged",
	SerenitySync = "SerenitySync",
	SocialSync = "SocialSync",
	GuestbookSync = "GuestbookSync",
	AdminStateSync = "AdminStateSync",
	LockedItemsSync = "LockedItemsSync",
	WorldFeedback = "WorldFeedback",
	OnboardingSync = "OnboardingSync",
	TravelTransition = "TravelTransition",
	ForestState = "ForestState",
	ForestRescue = "ForestRescue",
	TreeLocked = "TreeLocked",
	BoatStateSync = "BoatStateSync",

	-- Client -> server
	EquipItem = "EquipItem",
	ParkBike = "ParkBike",
	PlantRequest = "PlantRequest",
	WaterRequest = "WaterRequest",
	HarvestRequest = "HarvestRequest",
	BuySeed = "BuySeed",
	SellCrop = "SellCrop",
	SellAll = "SellAll",
	BuyFurniture = "BuyFurniture",
	PlaceFurniture = "PlaceFurniture",
	RemoveFurniture = "RemoveFurniture",
	UpgradeShelter = "UpgradeShelter",
	ForageRequest = "ForageRequest",
	FishingCast = "FishingCast",
	FishingReelResult = "FishingReelResult",
	FishingCancel = "FishingCancel",
	TeleportRequest = "TeleportRequest",
	ToolUpgradeRequest = "ToolUpgradeRequest",
	LandUnlockRequest = "LandUnlockRequest",
	MerchantBuy = "MerchantBuy",
	MerchantSell = "MerchantSell",
	MerchantSellAll = "MerchantSellAll",
	MerchantOpenRequest = "MerchantOpenRequest",
	SocialRequest = "SocialRequest",
	VisitRequest = "VisitRequest",
	LeaveVisit = "LeaveVisit",
	SetPrivacy = "SetPrivacy",
	GuestbookSign = "GuestbookSign",
	GuestbookRequest = "GuestbookRequest",
	GuestbookDelete = "GuestbookDelete",
	GuestbookBlock = "GuestbookBlock",
	UpdateSetting = "UpdateSetting",
	AdminUnlock = "AdminUnlock",
	LockItem = "LockItem",
	MoveFurniture = "MoveFurniture",
	OnboardingClaim = "OnboardingClaim",
	OnboardingDismiss = "OnboardingDismiss",
	ToggleLantern = "ToggleLantern",
	BoatRequest = "BoatRequest",
}

local FUNCTIONS: { [string]: string } = {
	GetSnapshot = "GetSnapshot",
	GetAtmosphere = "GetAtmosphere",
}

local Net = {
	Events = EVENTS,
	Functions = FUNCTIONS,
}

local remoteCache: { [string]: Instance } = {}
local initialised = false

type Bucket = {
	Tokens: number,
	Last: number,
}

-- Default server-side anti-spam budget for client remotes. High-frequency
-- gameplay channels (equip, cast) fit comfortably; UI enumeration calls get a
-- tighter budget below so they cannot be used to amplify web requests.
local DEFAULT_RATE = 12
local DEFAULT_BURST = 24
local CHANNEL_BUDGETS: { [string]: { Rate: number, Burst: number } } = {
	SocialRequest = { Rate = 1, Burst = 3 },
	GuestbookRequest = { Rate = 1, Burst = 3 },
	GuestbookSign = { Rate = 0.4, Burst = 2 },
	GuestbookDelete = { Rate = 0.5, Burst = 3 },
	GuestbookBlock = { Rate = 0.5, Burst = 3 },
	VisitRequest = { Rate = 0.5, Burst = 2 },
	LeaveVisit = { Rate = 0.5, Burst = 2 },
	SetPrivacy = { Rate = 0.5, Burst = 2 },
	LockItem = { Rate = 3, Burst = 6 },
	MoveFurniture = { Rate = 6, Burst = 12 },
	OnboardingClaim = { Rate = 1, Burst = 3 },
	OnboardingDismiss = { Rate = 0.5, Burst = 2 },
	ToggleLantern = { Rate = 4, Burst = 8 },
	-- Boat panel Sync/Summon/Buy/Dock intents arrive in short bursts (opening
	-- the panel sends a Sync, then the action button sends Summon/Buy/Dock).
	-- Keep enough tokens for that flow; the server still validates every action.
	BoatRequest = { Rate = 2, Burst = 10 },
}
local buckets: { [Player]: { [string]: Bucket } } = {}

local function isServer(): boolean
	return RunService:IsServer()
end

-- Per-player token bucket. Returns false when the channel budget is exhausted.
local function allowRemote(player: Player, name: string): boolean
	local budget = CHANNEL_BUDGETS[name]
	local rate = if budget then budget.Rate else DEFAULT_RATE
	local burst = if budget then budget.Burst else DEFAULT_BURST

	local playerBuckets = buckets[player]
	if not playerBuckets then
		playerBuckets = {}
		buckets[player] = playerBuckets
	end
	local bucket = playerBuckets[name]
	local now = os.clock()
	if not bucket then
		bucket = { Tokens = burst, Last = now }
		playerBuckets[name] = bucket
	end

	bucket.Tokens = math.min(burst, bucket.Tokens + (now - bucket.Last) * rate)
	bucket.Last = now
	if bucket.Tokens < 1 then
		return false
	end
	bucket.Tokens -= 1
	return true
end

local function getRemote(name: string, className: string): Instance
	-- Guard against nil/unknown channel names: WaitForChild(nil) would throw an
	-- opaque argument error and abort service initialization (e.g. BoatRequest).
	if typeof(name) ~= "string" or (EVENTS[name] == nil and (FUNCTIONS :: any)[name] == nil) then
		error(`[Net] Unknown remote "{tostring(name)}"`, 2)
	end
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

	Players.PlayerRemoving:Connect(function(player)
		buckets[player] = nil
	end)
end

-- Server callbacks receive (player, ...). Client callbacks receive (...).
function Net.on(name: string, callback: EventCallback): RBXScriptConnection
	local remote = getRemote(name, "RemoteEvent") :: RemoteEvent
	if isServer() then
		return remote.OnServerEvent:Connect(function(player, ...)
			if not allowRemote(player, name) then
				return
			end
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
		if not allowRemote(player, name) then
			return nil
		end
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
