--!strict
-- Phase 5 social layer: neighbour list, privacy-checked shelter visits, and a
-- persisted guestbook. The server owns the visit relationship and teleports the
-- guest to the host's runtime shelter pad; guests are flagged with a
-- "VisitingUserId" attribute so farming and building reject edits while away.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local TravelConfig = require(Config:WaitForChild("TravelConfig"))
local Utils = Shared:WaitForChild("Utils")
local Text = require(Utils:WaitForChild("Text"))

local DataService = require(script.Parent.DataService)
local ShelterService = require(script.Parent.ShelterService)
local FishingService = require(script.Parent.FishingService)
local BoatService = require(script.Parent.BoatService)
local SerenityService = require(script.Parent.SerenityService)

local SocialService = {}

local visitsByGuest: { [Player]: Player } = {}
local guestsByHost: { [number]: { [Player]: boolean } } = {}
local lastVisitAt: { [Player]: number } = {}
local lastSignAt: { [Player]: number } = {}
-- Latest-wins guard for fade-covered teleports: only the newest delayed
-- pivot for a player may run; older ones were superseded before they fired.
local teleportTokens: { [Player]: number } = {}
local initialised = false

-- Friend lookups cost a web call, so cache each pair for a minute and only ask
-- when a "Friends"-privacy host actually needs the answer.
local FRIEND_CACHE_TTL = 60
type FriendCacheEntry = { Value: boolean, At: number }

local friendCache: { [number]: { [number]: FriendCacheEntry } } = {}

local function toast(player: Player, message: string, tone: Types.ToastTone?)
	Net.fireClient(player, Net.Events.Toast, message, tone or "info")
end

local function privacyOf(player: Player): Types.PrivacySetting
	local data = DataService.getData(player)
	return if data then data.Settings.Privacy else "Nobody"
end

local function isFriend(guest: Player, host: Player): boolean
	local now = os.clock()
	local guestCache = friendCache[guest.UserId]
	if not guestCache then
		guestCache = {}
		friendCache[guest.UserId] = guestCache
	end
	local cached = guestCache[host.UserId]
	if cached and now - cached.At < FRIEND_CACHE_TTL then
		return cached.Value
	end

	local ok, result = pcall(function()
		return guest:IsFriendsWithAsync(host.UserId)
	end)
	local value = ok and result == true
	guestCache[host.UserId] = { Value = value, At = now }
	return value
end

local function canVisit(guest: Player, host: Player): (boolean, string)
	if guest == host then
		return false, "That is your own shelter."
	end
	local data = DataService.getData(host)
	if not data then
		return false, "Their shelter is still being unpacked."
	end
	if data.Settings.BlockedVisitors and data.Settings.BlockedVisitors[guest.UserId] then
		return false, "They are not accepting visitors right now."
	end
	local privacy = data.Settings.Privacy
	if privacy == "Nobody" then
		return false, "They are not accepting visitors right now."
	end
	if privacy == "Friends" and not isFriend(guest, host) then
		return false, "Only friends may visit this shelter."
	end
	if not ShelterService.getVisitCFrame(host) then
		return false, "Their shelter is not ready yet."
	end
	return true, ""
end

local function teleport(player: Player, cframe: CFrame)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not character or not humanoid or humanoid.Health <= 0 then
		return
	end
	-- Fade out, wait behind the opaque screen, then pivot and fade back in.
	-- Visit/home state in the callers updates immediately as before; only
	-- the visible jump is delayed by 0.20s, covered by the client's 0.22s
	-- fade-out. A newer teleport for the same player supersedes this one,
	-- and an aborted pivot still fires "In" so the screen never stays dark.
	local token = (teleportTokens[player] or 0) + 1
	teleportTokens[player] = token
	Net.fireClient(player, Net.Events.TravelTransition, "Out", "Homestead")
	task.delay(0.2, function()
		if teleportTokens[player] ~= token then
			return
		end
		if not player.Parent then
			return
		end
		local currentCharacter = player.Character
		local currentHumanoid = if currentCharacter then currentCharacter:FindFirstChildOfClass("Humanoid") else nil
		if currentCharacter ~= character or not currentHumanoid or currentHumanoid.Health <= 0 then
			Net.fireClient(player, Net.Events.TravelTransition, "In")
			return
		end

		character:PivotTo(cframe)
		-- Social teleports all arrive just outside the homestead gate, on
		-- the entry path south of the pad. Yaw 180 faces through the gate at
		-- the yard, the shelter, and the guestbook stand inside the pad.
		player:SetAttribute("ArrivalYaw", 180)
		task.delay(2, function()
			if player.Parent and player:GetAttribute("ArrivalYaw") == 180 then
				player:SetAttribute("ArrivalYaw", nil)
			end
		end)
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
		Net.fireClient(player, Net.Events.TravelTransition, "In")
	end)
end

local function homeCFrame(player: Player): CFrame
	local own = ShelterService.getVisitCFrame(player)
	if own then
		return own
	end
	-- Own zone not ready yet: fall back to the homestead destination's
	-- shelter-district approach spot, facing the same way a homestead
	-- arrival faces, instead of landing inside someone else's lot.
	local homestead = TravelConfig.get("homestead")
	local position = if homestead then homestead.Position else Vector3.new(222, 0, 0)
	return CFrame.new(position + Vector3.new(0, TravelConfig.ArrivalHeight, 0))
		* CFrame.Angles(0, math.rad(180), 0)
end

local function guestName(hostUserId: number): (number?, string?)
	local set = guestsByHost[hostUserId]
	if not set then
		return nil, nil
	end
	for guest in set do
		if guest.Parent then
			return guest.UserId, guest.DisplayName
		end
	end
	return nil, nil
end

local function sortedGuestbook(data: Types.PlayerData): { Types.GuestbookEntry }
	local entries: { Types.GuestbookEntry } = {}
	for _, entry in data.Guestbook do
		table.insert(entries, entry)
	end
	table.sort(entries, function(a: Types.GuestbookEntry, b: Types.GuestbookEntry): boolean
		return a.CreatedAt > b.CreatedAt
	end)
	return entries
end

local function trimGuestbook(data: Types.PlayerData)
	local entries = sortedGuestbook(data)
	for index = 51, #entries do
		data.Guestbook[entries[index].Id] = nil
	end
end

local function neighborsFor(player: Player): { Types.NeighborInfo }
	local neighbors: { Types.NeighborInfo } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and DataService.getData(other) then
			local comfort = ShelterService.getComfortScore(other)
			local serenity = SerenityService.getState(other)
			local allowed = false
			pcall(function()
				allowed = canVisit(player, other)
			end)
			local visitingId, visitingName = guestName(other.UserId)
			local otherData = DataService.getData(other)
			local blockedByOther = otherData ~= nil
				and otherData.Settings.BlockedVisitors ~= nil
				and otherData.Settings.BlockedVisitors[player.UserId] == true
			local myData = DataService.getData(player)
			local blockedByMe = myData ~= nil
				and myData.Settings.BlockedVisitors ~= nil
				and myData.Settings.BlockedVisitors[other.UserId] == true
			local otherPrivacy: Types.PrivacySetting = privacyOf(other)
			-- Only spend an IsFriendsWithAsync web call when the host's privacy
			-- actually depends on it.
			local friendStatus = otherPrivacy == "Friends" and isFriend(player, other) or false
			table.insert(neighbors, {
				UserId = other.UserId,
				Name = other.Name,
				DisplayName = other.DisplayName,
				Comfort = comfort,
				SerenityTier = serenity.Tier,
				SerenityTierName = serenity.TierName,
				Privacy = otherPrivacy,
				CanVisit = allowed,
				IsFriend = friendStatus,
				Blocked = blockedByOther,
				BlockedByMe = blockedByMe,
				VisitingUserId = visitingId,
				VisitingName = visitingName,
			})
		end
	end
	table.sort(neighbors, function(a: Types.NeighborInfo, b: Types.NeighborInfo): boolean
		return a.DisplayName < b.DisplayName
	end)
	return neighbors
end

local function buildSocialState(player: Player): Types.SocialState
	local data = DataService.getData(player)
	local host: Player? = visitsByGuest[player]
	local rawTarget = player:GetAttribute("GuestbookTargetUserId")
	local target = if not host and typeof(rawTarget) == "number" and rawTarget ~= player.UserId
		then Players:GetPlayerByUserId(rawTarget)
		else nil
	local owner: Player = host or target or player
	local ownerData = DataService.getData(owner)
	local entries: { Types.GuestbookEntry } = if ownerData then sortedGuestbook(ownerData) else {}
	local blockedPlayers: { Types.BlockedPlayerInfo } = {}
	if data and data.Settings.BlockedVisitors then
		for userId, blocked in data.Settings.BlockedVisitors do
			if blocked then
				local known = Players:GetPlayerByUserId(userId)
				table.insert(blockedPlayers, {
					UserId = userId,
					DisplayName = if known then known.DisplayName else `Player {userId}`,
				})
			end
		end
		table.sort(blockedPlayers, function(a: Types.BlockedPlayerInfo, b: Types.BlockedPlayerInfo): boolean
			return a.DisplayName < b.DisplayName
		end)
	end
	return {
		Neighbors = neighborsFor(player),
		Privacy = if data then data.Settings.Privacy else "Nobody",
		BlockedPlayers = blockedPlayers,
		VisitingUserId = if host then host.UserId else nil,
		VisitingName = if host then host.DisplayName else nil,
		GuestbookOwnerUserId = owner.UserId,
		GuestbookOwnerName = owner.DisplayName,
		Guestbook = entries,
		-- A neighbour's physical stand can be read and signed without formally
		-- starting a visit, as long as their gate is open to this player.
		CanSign = owner ~= player and (host ~= nil or canVisit(player, owner)),
		IsOwnGuestbook = owner == player,
	}
end

local function syncPlayer(player: Player)
	Net.fireClient(player, Net.Events.SocialSync, buildSocialState(player))
end

local function syncGuestbook(player: Player)
	local state = buildSocialState(player)
	Net.fireClient(player, Net.Events.GuestbookSync, {
		GuestbookOwnerUserId = state.GuestbookOwnerUserId,
		GuestbookOwnerName = state.GuestbookOwnerName,
		Guestbook = state.Guestbook,
		CanSign = state.CanSign,
		IsOwnGuestbook = state.IsOwnGuestbook,
	})
end

local function syncAll()
	DataService.forEachLoadedPlayer(function(player: Player)
		syncPlayer(player)
	end)
end

local function endVisit(guest: Player, message: string?, travelHome: boolean)
	local host = visitsByGuest[guest]
	if not host then
		return
	end
	visitsByGuest[guest] = nil
	local set = guestsByHost[host.UserId]
	if set then
		set[guest] = nil
		if next(set) == nil then
			guestsByHost[host.UserId] = nil
		end
	end
	guest:SetAttribute("VisitingUserId", nil)
	guest:SetAttribute("VisitingName", nil)
	guest:SetAttribute("GuestbookTargetUserId", nil)
	if travelHome and guest.Parent then
		FishingService.cancelForPlayer(guest, "You packed up your line and headed home.")
		BoatService.clearForPlayer(guest, false)
		teleport(guest, homeCFrame(guest))
	end
	if message then
		toast(guest, message, "info")
	end
	syncAll()
end

local function visit(guest: Player, rawUserId: any)
	if typeof(rawUserId) ~= "number" then
		return
	end
	local host = Players:GetPlayerByUserId(rawUserId)
	if not host then
		toast(guest, "That neighbour is no longer here.", "info")
		return
	end
	if guest == host then
		toast(guest, "You are already home.", "info")
		return
	end

	local now = os.clock()
	local last = lastVisitAt[guest]
	if last and now - last < 4 then
		toast(guest, "Give the trail a moment before setting off again.", "info")
		return
	end

	local allowed, reason = canVisit(guest, host)
	if not allowed then
		toast(guest, reason, "info")
		return
	end

	local target = ShelterService.getVisitCFrame(host)
	if not target then
		toast(guest, "Their shelter is not ready yet.", "info")
		return
	end

	if visitsByGuest[guest] then
		endVisit(guest, nil, false)
	end
	lastVisitAt[guest] = now

	FishingService.cancelForPlayer(guest, "You packed up your line and set off to visit.")
	BoatService.clearForPlayer(guest, false)
	teleport(guest, target)
	visitsByGuest[guest] = host
	local set = guestsByHost[host.UserId]
	if not set then
		set = {}
		guestsByHost[host.UserId] = set
	end
	set[guest] = true
	guest:SetAttribute("VisitingUserId", host.UserId)
	guest:SetAttribute("VisitingName", host.DisplayName)
	toast(guest, `Visiting {host.DisplayName}'s shelter. Be a kind guest.`, "success")
	toast(host, `{guest.DisplayName} is visiting your shelter.`, "info")
	syncAll()
end

local function leaveVisit(player: Player)
	if not visitsByGuest[player] then
		toast(player, "You are already home.", "info")
		return
	end
	endVisit(player, "You returned home. The cove is glad to have you back.", true)
end

local function setPrivacy(player: Player, raw: any)
	if raw ~= "Everyone" and raw ~= "Friends" and raw ~= "Nobody" then
		return
	end
	local data = DataService.getData(player)
	if not data then
		return
	end
	data.Settings.Privacy = raw
	data.Settings.PlotPrivacy = raw
	local guests = guestsByHost[player.UserId]
	if guests then
		-- Re-check every current guest against the new gate setting.
		for guest in guests do
			local allowed = canVisit(guest, player)
			if not allowed and visitsByGuest[guest] == player then
				endVisit(guest, "The host changed their visiting privacy.", true)
			end
		end
	end
	toast(player, `Visiting privacy set to {raw}.`, "info")
	syncAll()
end

local function cleanMessage(raw: any): string?
	if typeof(raw) ~= "string" then
		return nil
	end
	local text = Text.clean(raw, 140)
	if Text.length(text) < 2 then
		return nil
	end
	return text
end

-- Roblox requires user-written text shown to other players to be filtered.
-- Returns nil if the filter service refuses, so unfiltered text is never saved.
local function filterForBroadcast(message: string, authorUserId: number): string?
	local ok, result = pcall(function()
		local filtered = TextService:FilterStringAsync(message, authorUserId, Enum.TextFilterContext.PublicChat)
		return filtered:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or typeof(result) ~= "string" then
		warn(`[SaltpineCove][Social] Guestbook filter failed: {tostring(result)}`)
		return nil
	end
	local cleaned = Text.clean(result, 140)
	if Text.length(cleaned) < 2 then
		return nil
	end
	return cleaned
end

-- Persistent per-author cap: at most three notes per host per ten minutes,
-- even if the author leaves and rejoins to reset visit state.
local GUESTBOOK_WINDOW_SECONDS = 600
local GUESTBOOK_AUTHOR_LIMIT = 3

local function recentNotesFrom(hostData: Types.PlayerData, authorUserId: number): number
	local now = os.time()
	local count = 0
	for _, entry in hostData.Guestbook do
		if entry.AuthorUserId == authorUserId and now - entry.CreatedAt < GUESTBOOK_WINDOW_SECONDS then
			count += 1
		end
	end
	return count
end

local function signGuestbook(player: Player, rawMessage: any)
	local host = visitsByGuest[player]
	if not host then
		local rawTarget = player:GetAttribute("GuestbookTargetUserId")
		if typeof(rawTarget) == "number" and rawTarget ~= player.UserId then
			host = Players:GetPlayerByUserId(rawTarget)
		end
	end
	if not host then
		toast(player, "Visit a neighbour's shelter to sign their guestbook.", "info")
		return
	end
	local allowed, reason = canVisit(player, host)
	if not allowed then
		toast(player, reason, "info")
		return
	end
	local hostData = DataService.getData(host)
	if not hostData then
		return
	end

	local now = os.clock()
	local last = lastSignAt[player]
	if last and now - last < 6 then
		toast(player, "You just signed. Give the ink a moment to dry.", "info")
		return
	end

	if hostData.Settings.BlockedVisitors and hostData.Settings.BlockedVisitors[player.UserId] then
		toast(player, "The host is not taking notes from you right now.", "info")
		return
	end
	if recentNotesFrom(hostData, player.UserId) >= GUESTBOOK_AUTHOR_LIMIT then
		toast(player, "Leave a little room for other visitors' notes.", "info")
		return
	end

	local message = cleanMessage(rawMessage)
	if not message then
		toast(player, "Write a note of at least two characters.", "info")
		return
	end

	local filtered = filterForBroadcast(message, player.UserId)
	if not filtered then
		toast(player, "That note could not be posted. Please try different words.", "error")
		return
	end

	lastSignAt[player] = now
	local entryId = HttpService:GenerateGUID(false)
	hostData.Guestbook[entryId] = {
		Id = entryId,
		AuthorUserId = player.UserId,
		AuthorName = player.DisplayName,
		Message = filtered,
		CreatedAt = os.time(),
	}
	trimGuestbook(hostData)

	toast(player, `Signed {host.DisplayName}'s guestbook.`, "success")
	toast(host, `{player.DisplayName} left a note in your guestbook.`, "info")
	syncGuestbook(player)
	syncGuestbook(host)
	syncPlayer(player)
	syncPlayer(host)
end

local function deleteGuestbookEntry(player: Player, rawEntryId: any)
	if typeof(rawEntryId) ~= "string" then
		return
	end
	local data = DataService.getData(player)
	if not data then
		return
	end
	local entry = data.Guestbook[rawEntryId]
	if not entry then
		return
	end
	data.Guestbook[rawEntryId] = nil
	toast(player, "Note removed from your guestbook.", "info")
	syncGuestbook(player)
	syncPlayer(player)
end

local function toggleBlockedAuthor(player: Player, rawUserId: any)
	if typeof(rawUserId) ~= "number" then
		return
	end
	local targetUserId = math.floor(rawUserId)
	if targetUserId <= 0 or targetUserId == player.UserId then
		return
	end
	local data = DataService.getData(player)
	if not data then
		return
	end
	local blocked = data.Settings.BlockedVisitors or {}
	data.Settings.BlockedVisitors = blocked

	if blocked[targetUserId] then
		blocked[targetUserId] = nil
		toast(player, "That neighbour can visit and sign again.", "info")
	else
		blocked[targetUserId] = true
		-- Also clear their old notes so a blocked author leaves no trace.
		for entryId, entry in data.Guestbook do
			if entry.AuthorUserId == targetUserId then
				data.Guestbook[entryId] = nil
			end
		end
		local target = Players:GetPlayerByUserId(targetUserId)
		if target and visitsByGuest[target] == player then
			endVisit(target, "The host ended your visit.", true)
		end
		if target and target:GetAttribute("GuestbookTargetUserId") == player.UserId then
			target:SetAttribute("GuestbookTargetUserId", nil)
			syncPlayer(target)
		end
		toast(player, "That neighbour can no longer visit or sign.", "info")
	end

	syncGuestbook(player)
	syncPlayer(player)
	syncAll()
end

local function onPlayerRemoving(player: Player)
	lastVisitAt[player] = nil
	lastSignAt[player] = nil
	teleportTokens[player] = nil
	friendCache[player.UserId] = nil

	if visitsByGuest[player] then
		endVisit(player, nil, false)
	end

	local guests = guestsByHost[player.UserId]
	local displacedGuests: { Player } = {}
	if guests then
		for guest in guests do
			if visitsByGuest[guest] == player then
				visitsByGuest[guest] = nil
				guest:SetAttribute("VisitingUserId", nil)
				guest:SetAttribute("VisitingName", nil)
				guest:SetAttribute("GuestbookTargetUserId", nil)
				table.insert(displacedGuests, guest)
				toast(guest, "Your host has left. You returned home.", "info")
				FishingService.cancelForPlayer(guest, "Your host left, so you packed up your line.")
				BoatService.clearForPlayer(guest, false)
				teleport(guest, homeCFrame(guest))
			end
		end
		guestsByHost[player.UserId] = nil
	end
	-- Defer so the departing host's own removal from Players:GetPlayers() has
	-- settled, then push fresh state (VisitingUserId now nil) to each guest.
	task.defer(function()
		syncAll()
		for _, guest in displacedGuests do
			if guest.Parent then
				syncPlayer(guest)
			end
		end
	end)
end

function SocialService.isVisiting(player: Player): boolean
	local host: Player? = visitsByGuest[player]
	return host ~= nil
end

-- Fast travel and other systems can call this before moving a visitor. It clears
-- the visiting state without teleporting so the caller keeps control of arrival.
function SocialService.leaveForTravel(player: Player)
	local host: Player? = visitsByGuest[player]
	if not host then
		return
	end
	endVisit(player, nil, false)
	task.defer(syncAll)
end

function SocialService.getHost(player: Player): Player?
	return visitsByGuest[player]
end

function SocialService.init()
	if initialised then
		return
	end
	initialised = true

	Net.on(Net.Events.SocialRequest, function(player: Player)
		syncPlayer(player)
	end)
	Net.on(Net.Events.VisitRequest, visit)
	Net.on(Net.Events.LeaveVisit, leaveVisit)
	Net.on(Net.Events.SetPrivacy, setPrivacy)
	Net.on(Net.Events.GuestbookSign, signGuestbook)
	Net.on(Net.Events.GuestbookRequest, function(player: Player)
		syncGuestbook(player)
	end)
	Net.on(Net.Events.GuestbookDelete, deleteGuestbookEntry)
	Net.on(Net.Events.GuestbookBlock, toggleBlockedAuthor)

	DataService.onPlayerDataLoaded(function(player: Player)
		syncPlayer(player)
		syncAll()
	end)
	DataService.forEachLoadedPlayer(function(player: Player)
		syncPlayer(player)
	end)

	Players.PlayerRemoving:Connect(onPlayerRemoving)

	local function watchRespawn(player: Player)
		player.CharacterAdded:Connect(function()
			if visitsByGuest[player] then
				endVisit(player, "Your visit ended when you respawned.", false)
			end
		end)
	end

	Players.PlayerAdded:Connect(watchRespawn)
	for _, existing in Players:GetPlayers() do
		watchRespawn(existing)
	end

	-- A guest who walks off the host's lot has gone home; clear the visitor
	-- flag so their own farm and build tools work again without a menu trip.
	task.spawn(function()
		while true do
			task.wait(3)
			for guest, host in visitsByGuest do
				local character = guest.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if not root or not root:IsA("BasePart") then
					continue
				end
				local hostPos, hostX, hostZ = ShelterService.getRestBounds(host)
				local ownPos, ownX, ownZ = ShelterService.getRestBounds(guest)
				local leftHost = false
				local atHome = false
				if hostPos then
					local offset = root.Position - hostPos
					leftHost = math.abs(offset.X) > hostX + 90 or math.abs(offset.Z) > hostZ + 90
				end
				if ownPos then
					local offset = root.Position - ownPos
					atHome = math.abs(offset.X) <= ownX + 20 and math.abs(offset.Z) <= ownZ + 20
				end
				if leftHost or atHome then
					endVisit(guest, "You wandered home. Your visit ended.", false)
				end
			end
		end
	end)

	print("[SaltpineCove][Social] neighbour visits, privacy, and guestbook ready")
end

return SocialService
