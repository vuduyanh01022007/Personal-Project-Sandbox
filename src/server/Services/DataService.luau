--!strict
-- Player persistence. DataStores are best-effort: if API access is disabled
-- (common in unpublished Studio places) the service falls back to in-memory
-- profiles and never overwrites real data with a failed load.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Config = Shared:WaitForChild("Config")
local CropsConfig = require(Config:WaitForChild("CropsConfig"))
local FurnitureConfig = require(Config:WaitForChild("FurnitureConfig"))
local ShelterConfig = require(Config:WaitForChild("ShelterConfig"))
local EconomyConfig = require(Config:WaitForChild("EconomyConfig"))
local Utils = Shared:WaitForChild("Utils")
local GridMath = require(Utils:WaitForChild("GridMath"))

local SCHEMA_VERSION = 6
local STORE_NAME = "SaltpineCove_PlayerData"
local AUTOSAVE_INTERVAL = 120
local MAX_RETRIES = 3
local STARTING_COINS = EconomyConfig.StartingCoins
local MINIMUM_COINS = EconomyConfig.MinimumCoins

type Profile = {
	Data: Types.PlayerData,
	CanSave: boolean,
}

local knownSeeds: { [string]: boolean } = {}
for _, crop in CropsConfig do
	knownSeeds[crop.SeedId] = true
end

local profiles: { [Player]: Profile } = {}
local loading: { [Player]: boolean } = {}
local dataLoadedCallbacks: { (Player, Types.PlayerData) -> () } = {}

local profileStore: DataStore? = nil
local storeUnavailable = false
local warnedMemoryOnly = false
local initialised = false

local function defaultData(): Types.PlayerData
	return {
		SchemaVersion = SCHEMA_VERSION,
		Coins = STARTING_COINS,
		Inventory = {
			seed_turnip = 3,
			tool_watering_can = 1,
			tool_fishing_rod = 1,
			tool_forage_basket_reed = 1,
		},
		Plots = {},
		Shelter = {
			Tier = 1,
			PlacedItems = {},
		},
		Journal = {},
		Tools = { WateringCan = 1, FishingRod = 1, ForageBasket = 1 },
		UnlockedZones = {},
		Settings = { Privacy = "Everyone" },
		Guestbook = {
			welcome_1 = {
				Id = "welcome_1",
				AuthorUserId = 0,
				AuthorName = "Cove Keeper",
				Message = "Welcome to Saltpine Cove. Rest on your shelter pad when the day feels long.",
				CreatedAt = os.time() - 86400,
			},
			welcome_2 = {
				Id = "welcome_2",
				AuthorUserId = 0,
				AuthorName = "Maren",
				Message = "The best turnips grow beside a quiet bench. Leave a note when you visit.",
				CreatedAt = os.time() - 43200,
			},
		},
	}
end

local function deepCopy<T>(value: T): T
	if typeof(value) ~= "table" then
		return value
	end
	local source = value :: any
	local copy: { [any]: any } = {}
	for key, inner in source do
		copy[key] = deepCopy(inner)
	end
	return copy :: any
end

local function safeNumber(value: any, fallback: number, minimum: number?): number
	if typeof(value) ~= "number" then
		return fallback
	end
	if value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return math.max(minimum or 0, math.floor(value))
end

local function safeInteger(value: any, fallback: number): number
	if typeof(value) ~= "number" then
		return fallback
	end
	if value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return math.floor(value)
end

local function isPrivacySetting(value: any): boolean
	return value == "Everyone" or value == "Friends" or value == "Nobody"
end

local function isAccessError(message: string): boolean
	local lower = string.lower(message)
	return string.find(lower, "studio access", 1, true) ~= nil
		or string.find(lower, "api access", 1, true) ~= nil
		or string.find(lower, "not allowed", 1, true) ~= nil
end

local function sanitizeData(raw: any): Types.PlayerData
	if typeof(raw) ~= "table" then
		return defaultData()
	end

	local data = defaultData()
	local now = os.time()

	data.Coins = math.max(MINIMUM_COINS, safeNumber(raw.Coins, STARTING_COINS, 0))

	if typeof(raw.Inventory) == "table" then
		local inventory: Types.Inventory = {}
		for itemId, count in raw.Inventory do
			if typeof(itemId) == "string" and typeof(count) == "number" and count > 0 then
				inventory[itemId] = math.floor(count)
			end
		end
		data.Inventory = inventory
	end

	-- Phase 3 migration: every existing homesteader receives a starter rod once.
	if data.Inventory.tool_fishing_rod == nil then
		data.Inventory.tool_fishing_rod = 1
	end
	-- Phase 4: existing profiles also receive the starter forage basket and the
	-- tool-tier tables so upgrades start from a known baseline.
	if data.Inventory.tool_forage_basket_reed == nil then
		data.Inventory.tool_forage_basket_reed = 1
	end

	if typeof(raw.Plots) == "table" then
		local plots: { [string]: Types.PlotSave } = {}
		for plotId, rawPlot in raw.Plots do
			if typeof(plotId) == "string" and typeof(rawPlot) == "table" then
				local seedId = rawPlot.SeedId
				local plantedAt = rawPlot.PlantedAt
				if typeof(seedId) == "string" and knownSeeds[seedId] and typeof(plantedAt) == "number" then
					local planted = math.min(math.floor(plantedAt), now)
					local save: Types.PlotSave = {
						SeedId = seedId,
						PlantedAt = math.max(0, planted),
					}
					local wateredAt = rawPlot.WateredAt
					if typeof(wateredAt) == "number" then
						save.WateredAt = math.clamp(math.floor(wateredAt), save.PlantedAt, now)
					end
					if rawPlot.IsMutated == true then
						save.IsMutated = true
					end
					plots[plotId] = save
				end
			end
		end
		data.Plots = plots
	end

	if typeof(raw.Shelter) == "table" then
		data.Shelter.Tier = math.clamp(safeNumber(raw.Shelter.Tier, 1, 1), 1, ShelterConfig.MaxTier)

		if typeof(raw.Shelter.PlacedItems) == "table" then
			local placed: { [string]: Types.PlacedItemData } = {}
			for key, rawItem in raw.Shelter.PlacedItems do
				if typeof(rawItem) == "table" then
					local itemId = rawItem.ItemId
					if typeof(itemId) == "string" and FurnitureConfig.get(itemId) then
						local uid = rawItem.Uid
						if typeof(uid) ~= "string" or uid == "" then
							if typeof(key) == "string" and key ~= "" then
								uid = key
							else
								uid = HttpService:GenerateGUID(false)
							end
						end
						while placed[uid] do
							uid = HttpService:GenerateGUID(false)
						end

						local state: Types.PlacedItemState = {}
						if typeof(rawItem.State) == "table" and typeof(rawItem.State.IsLit) == "boolean" then
							state.IsLit = rawItem.State.IsLit
						end

						placed[uid] = {
							Uid = uid,
							ItemId = itemId,
							GridX = safeInteger(rawItem.GridX, 0),
							GridZ = safeInteger(rawItem.GridZ, 0),
							Rotation = GridMath.normalizeRotation(safeInteger(rawItem.Rotation, 0)),
							State = state,
						}
					end
				end
			end
			data.Shelter.PlacedItems = placed
		end
	end

	if typeof(raw.Journal) == "table" then
		local journal: Types.JournalData = {}
		for discoveryId, rawEntry in raw.Journal do
			if typeof(discoveryId) == "string" then
				if typeof(rawEntry) == "table" then
					local count = safeNumber(rawEntry.Count, 0, 0)
					if count > 0 then
						journal[discoveryId] = {
							DiscoveredAt = math.max(0, safeNumber(rawEntry.DiscoveredAt, now, 0)),
							Count = count,
						}
					end
				elseif rawEntry == true then
					-- Legacy Phase 1/2 journal format: itemId = true.
					journal[discoveryId] = {
						DiscoveredAt = now,
						Count = 1,
					}
				end
			end
		end
		data.Journal = journal
	end

	if typeof(raw.Tools) == "table" then
		for _, line in { "WateringCan", "FishingRod", "ForageBasket" } do
			data.Tools[line] = math.clamp(safeNumber(raw.Tools[line], 1, 1), 1, 3)
		end
	end

	if typeof(raw.UnlockedZones) == "table" then
		for zoneId, owned in raw.UnlockedZones do
			if typeof(zoneId) == "string" and owned == true then
				data.UnlockedZones[zoneId] = true
			end
		end
	end

	-- Phase 5: visiting privacy and the owner's guestbook. Old profiles default
	-- to an open, friendly cove; both fields are optional on load.
	if typeof(raw.Settings) == "table" and isPrivacySetting(raw.Settings.Privacy) then
		data.Settings.Privacy = raw.Settings.Privacy
	end

	if typeof(raw.Guestbook) == "table" then
		local entries: { Types.GuestbookEntry } = {}
		for key, rawEntry in raw.Guestbook do
			if typeof(rawEntry) == "table" then
				local message = rawEntry.Message
				local authorName = rawEntry.AuthorName
				if typeof(message) == "string" and typeof(authorName) == "string" then
					local cleaned = (string.gsub(string.sub(message, 1, 140), "%c", ""))
					cleaned = string.gsub(cleaned, "^%s*(.-)%s*$", "%1")
					if #cleaned > 0 then
						local id = if typeof(key) == "string" and key ~= "" then key else HttpService:GenerateGUID(false)
						table.insert(entries, {
							Id = id,
							AuthorUserId = safeInteger(rawEntry.AuthorUserId, 0),
							AuthorName = string.sub(authorName, 1, 40),
							Message = cleaned,
							CreatedAt = math.clamp(safeNumber(rawEntry.CreatedAt, now, 0), 0, now),
						})
					end
				end
			end
		end
		table.sort(entries, function(a: Types.GuestbookEntry, b: Types.GuestbookEntry): boolean
			return a.CreatedAt > b.CreatedAt
		end)
		local guestbook: { [string]: Types.GuestbookEntry } = {}
		local kept = 0
		for _, entry in entries do
			if kept >= 50 then
				break
			end
			if guestbook[entry.Id] then
				entry.Id = HttpService:GenerateGUID(false)
			end
			guestbook[entry.Id] = entry
			kept += 1
		end
		data.Guestbook = guestbook
	end

	-- Future schema migrations go here, keyed on raw.SchemaVersion.
	data.SchemaVersion = SCHEMA_VERSION
	return data
end

local function ensureStore(): DataStore?
	if storeUnavailable then
		return nil
	end
	if profileStore then
		return profileStore
	end

	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		profileStore = result :: DataStore
		return profileStore
	end

	storeUnavailable = true
	warn(`[SaltpineCove][DataService] Could not open DataStore: {tostring(result)}`)
	return nil
end

local function loadFromStore(key: string): (boolean, any, string?)
	local store = ensureStore()
	if not store then
		return false, nil, "DataStore API access is disabled"
	end

	local lastError = "unknown DataStore error"
	for attempt = 1, MAX_RETRIES do
		local ok, result = pcall(function()
			return store:GetAsync(key)
		end)
		if ok then
			return true, result, nil
		end

		lastError = tostring(result)
		if isAccessError(lastError) then
			storeUnavailable = true
			break
		end
		task.wait(attempt * 0.5)
	end

	return false, nil, lastError
end

local function saveProfile(player: Player, profile: Profile): boolean
	if not profile.CanSave then
		return false
	end

	local store = ensureStore()
	if not store then
		profile.CanSave = false
		return false
	end

	local key = `Player_{player.UserId}`
	local payload = deepCopy(profile.Data)

	for attempt = 1, MAX_RETRIES do
		local ok, err = pcall(function()
			store:SetAsync(key, payload)
		end)
		if ok then
			return true
		end

		local message = tostring(err)
		warn(`[SaltpineCove][DataService] Save attempt {attempt} failed for {player.Name}: {message}`)
		if isAccessError(message) then
			storeUnavailable = true
			profile.CanSave = false
			return false
		end
		task.wait(attempt * 0.75)
	end

	return false
end

local function notifyLoaded(player: Player, data: Types.PlayerData)
	for _, callback in dataLoadedCallbacks do
		local ok, err = pcall(function()
			callback(player, data)
			return true
		end)
		if not ok then
			warn(`[SaltpineCove][DataService] PlayerDataLoaded callback failed: {tostring(err)}`)
		end
	end
end

local function loadPlayer(player: Player)
	if profiles[player] or loading[player] then
		return
	end
	loading[player] = true

	local key = `Player_{player.UserId}`
	local ok, stored, err = loadFromStore(key)
	local data: Types.PlayerData
	local canSave = ok

	if ok then
		data = sanitizeData(stored)
	else
		data = defaultData()
		canSave = false

		if storeUnavailable then
			if not warnedMemoryOnly then
				warnedMemoryOnly = true
				warn(
					"[SaltpineCove][DataService] DataStore API access is disabled. "
						.. "Using in-memory profiles for this session. "
						.. "Enable Studio Access to API Services for persistence."
				)
			end
		else
			warn(
				`[SaltpineCove][DataService] Could not load {player.Name}; `
					.. `saving is disabled for this session to avoid overwriting data. {tostring(err)}`
			)
		end
	end

	-- The player may have left while the DataStore request was in flight.
	if not player:IsDescendantOf(Players) then
		loading[player] = nil
		return
	end

	profiles[player] = {
		Data = data,
		CanSave = canSave,
	}
	loading[player] = nil
	notifyLoaded(player, data)
end

local DataService = {}

function DataService.init()
	if initialised then
		return
	end
	initialised = true

	Players.PlayerAdded:Connect(function(player)
		task.spawn(loadPlayer, player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		local profile = profiles[player]
		if profile then
			saveProfile(player, profile)
		end
		profiles[player] = nil
		loading[player] = nil
	end)

	game:BindToClose(function()
		for player, profile in profiles do
			saveProfile(player, profile)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for player, profile in profiles do
				saveProfile(player, profile)
			end
		end
	end)

	for _, player in Players:GetPlayers() do
		task.spawn(loadPlayer, player)
	end
end

function DataService.onPlayerDataLoaded(callback: (Player, Types.PlayerData) -> ())
	table.insert(dataLoadedCallbacks, callback)
end

function DataService.getData(player: Player): Types.PlayerData?
	local profile = profiles[player]
	if not profile then
		return nil
	end
	return profile.Data
end

function DataService.forEachLoadedPlayer(callback: (Player, Types.PlayerData) -> ())
	for player, profile in profiles do
		if player:IsDescendantOf(Players) then
			local ok, err = pcall(function()
				callback(player, profile.Data)
				return true
			end)
			if not ok then
				warn(`[SaltpineCove][DataService] Loaded-player callback failed: {tostring(err)}`)
			end
		end
	end
end

function DataService.waitForData(player: Player, timeout: number?): Types.PlayerData?
	local deadline = os.clock() + (timeout or 15)
	while os.clock() < deadline do
		local profile = profiles[player]
		if profile then
			return profile.Data
		end
		if not player:IsDescendantOf(Players) then
			return nil
		end
		task.wait(0.1)
	end
	return nil
end

function DataService.saveNow(player: Player): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	return saveProfile(player, profile)
end

return DataService
