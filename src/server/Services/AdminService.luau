--!strict
-- Server-authoritative admin pass. Admin status is session-only: it is never
-- written to the player's saved data, so it must be re-entered each session.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

-- Stored only in server code; never print or log this value.
local PASSCODE = "01022007"
local ADMIN_COINS = 1_000_000_000
local TOP_UP_THRESHOLD = 900_000_000
local ADMIN_WALK_SPEED = 18
local MAX_UNLOCK_ATTEMPTS = 5
local ATTEMPT_WINDOW_SECONDS = 30
local TOP_UP_INTERVAL_SECONDS = 2

local admins: { [Player]: boolean } = {}
local attemptTimesByPlayer: { [Player]: { number } } = {}
local hookedPlayers: { [Player]: boolean } = {}
local initialised = false

local AdminService = {}

local function toast(player: Player, message: string, tone: Types.ToastTone?)
	Net.fireClient(player, Net.Events.Toast, message, tone or "info")
end

local function syncAdminState(player: Player)
	Net.fireClient(player, Net.Events.AdminStateSync, { Admin = admins[player] == true })
end

local function applyWalkSpeed(player: Player, character: Model?)
	if not admins[player] then
		return
	end
	local target = character or player.Character
	if not target then
		return
	end
	local humanoid = target:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = ADMIN_WALK_SPEED
		return
	end
	task.spawn(function()
		local waited = target:WaitForChild("Humanoid", 10)
		if waited and waited:IsA("Humanoid") and admins[player] and player.Character == target then
			(waited :: Humanoid).WalkSpeed = ADMIN_WALK_SPEED
		end
	end)
end

local function grantCoins(player: Player)
	local data = DataService.getData(player)
	if not data then
		return
	end
	if data.Coins < ADMIN_COINS then
		EconomyService.addCoins(player, ADMIN_COINS - data.Coins)
	end
end

-- Sliding-window rate limit: at most MAX_UNLOCK_ATTEMPTS attempts per player
-- per ATTEMPT_WINDOW_SECONDS. Blocked attempts are not recorded, so the
-- window can slide forward again once earlier attempts age out.
local function recordAttempt(player: Player): boolean
	local now = os.clock()
	local cutoff = now - ATTEMPT_WINDOW_SECONDS
	local recent: { number } = {}
	local times = attemptTimesByPlayer[player]
	if times then
		for _, at in times do
			if at > cutoff then
				table.insert(recent, at)
			end
		end
	end
	if #recent >= MAX_UNLOCK_ATTEMPTS then
		attemptTimesByPlayer[player] = recent
		return false
	end
	table.insert(recent, now)
	attemptTimesByPlayer[player] = recent
	return true
end

local function onAdminUnlock(player: Player, passcode: any)
	if admins[player] then
		syncAdminState(player)
		return
	end
	if not recordAttempt(player) then
		return
	end
	if typeof(passcode) ~= "string" or passcode ~= PASSCODE then
		toast(player, "Incorrect passcode.", "error")
		return
	end

	admins[player] = true
	attemptTimesByPlayer[player] = nil
	player:SetAttribute("AdminMode", true)
	applyWalkSpeed(player)
	grantCoins(player)
	syncAdminState(player)
	toast(player, "Admin pass accepted. Unlimited Coins and faster walking enabled.", "success")
end

local function hookPlayer(player: Player)
	if hookedPlayers[player] then
		return
	end
	hookedPlayers[player] = true

	player.CharacterAdded:Connect(function(character)
		applyWalkSpeed(player, character)
	end)
end

function AdminService.init()
	if initialised then
		return
	end
	initialised = true

	Net.on(Net.Events.AdminUnlock, onAdminUnlock)

	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in Players:GetPlayers() do
		hookPlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		admins[player] = nil
		attemptTimesByPlayer[player] = nil
		hookedPlayers[player] = nil
	end)

	DataService.onPlayerDataLoaded(function(player: Player)
		if admins[player] then
			applyWalkSpeed(player)
			grantCoins(player)
		end
		syncAdminState(player)
	end)
	DataService.forEachLoadedPlayer(function(player: Player)
		syncAdminState(player)
	end)

	-- Keep admins topped up so granted Coins effectively never run out. The
	-- snapshot avoids mutating the admin table while iterating it.
	task.spawn(function()
		while true do
			task.wait(TOP_UP_INTERVAL_SECONDS)
			local snapshot: { Player } = {}
			for player in admins do
				table.insert(snapshot, player)
			end
			for _, player in snapshot do
				if admins[player] then
					local data = DataService.getData(player)
					if data and data.Coins < TOP_UP_THRESHOLD then
						EconomyService.addCoins(player, ADMIN_COINS - data.Coins)
					end
				end
			end
		end
	end)

	print("[SaltpineCove][Admin] admin pass ready")
end

return AdminService
