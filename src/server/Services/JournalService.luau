--!strict
-- Phase 3 discovery journal. Persists one entry per discovered item and emits a
-- dedicated first-discovery event so the client can show a warm banner.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))

local DataService = require(script.Parent.DataService)

local JournalService = {}
local initialised = false

local function copyJournal(journal: Types.JournalData): Types.JournalData
	local copy: Types.JournalData = {}
	for itemId, entry in journal do
		copy[itemId] = {
			DiscoveredAt = entry.DiscoveredAt,
			Count = entry.Count,
		}
	end
	return copy
end

function JournalService.getState(player: Player): Types.JournalData
	local data = DataService.getData(player)
	if not data then
		return {}
	end
	return copyJournal(data.Journal)
end

function JournalService.getTotalDiscoverable(): number
	return #ItemsConfig.getAllJournalItems()
end

function JournalService.getDiscoveredCount(player: Player): number
	local data = DataService.getData(player)
	if not data then
		return 0
	end

	local known: { [string]: boolean } = {}
	for _, item in ItemsConfig.getAllJournalItems() do
		known[item.Id] = true
	end

	local count = 0
	for itemId, entry in data.Journal do
		if known[itemId] and entry.Count > 0 then
			count += 1
		end
	end
	return count
end

function JournalService.sync(player: Player)
	Net.fireClient(player, Net.Events.JournalSync, JournalService.getState(player))
end

function JournalService.RecordDiscovery(player: Player, itemId: string): boolean
	local data = DataService.getData(player)
	local item = ItemsConfig.get(itemId)
	if not data or not item then
		return false
	end

	local existing = data.Journal[itemId]
	local isFirst = existing == nil or existing.Count <= 0
	if existing then
		existing.Count += 1
	else
		data.Journal[itemId] = {
			DiscoveredAt = os.time(),
			Count = 1,
		}
	end

	JournalService.sync(player)

	if isFirst then
		Net.fireClient(player, Net.Events.DiscoveryUnlocked, {
			ItemId = item.Id,
			DisplayName = item.DisplayName,
			Rarity = item.Rarity,
			Category = item.Category,
			Biome = item.Biome,
			JournalTab = item.JournalTab,
			SellPrice = item.SellPrice,
			AccentColor = item.AccentColor,
		})
	end

	return isFirst
end

function JournalService.init()
	if initialised then
		return
	end
	initialised = true

	DataService.onPlayerDataLoaded(function(player: Player)
		JournalService.sync(player)
	end)
	DataService.forEachLoadedPlayer(function(player: Player)
		JournalService.sync(player)
	end)
end

return JournalService
