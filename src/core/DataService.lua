--!nolint
-- Player save data: DataStore with an in-memory Studio fallback.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = require(ReplicatedStorage.Config.Shared)
local StylesConfig = require(ReplicatedStorage.Config.StylesConfig)
local AbilitiesConfig = require(ReplicatedStorage.Config.AbilitiesConfig)
local Util = require(ReplicatedStorage.Config.Util)

local DataService = {}

local cache = {}
local store = nil
local storeReady = false

local function dataKey(player)
	return "player_" .. player.UserId
end

local function num(value, fallback, maxValue)
	local n = tonumber(value)
	if not n or n ~= n then
		return fallback
	end
	if n < 0 then
		n = 0
	end
	if maxValue and n > maxValue then
		n = maxValue
	end
	return n
end

function DataService.defaultData()
	local owned = { hinto = true }
	local abilitiesOwned = { supersprint = true }
	return {
		yen = 250,
		gems = 0,
		level = 1,
		xp = 0,
		owned = owned,
		equipped = "hinto",
		abilitiesOwned = abilitiesOwned,
		equippedAbility = "Super Sprint",
		wins = 0,
		losses = 0,
		rp = 0,
		bestRp = 0,
		mvps = 0,
		codes = {},
		pityNormal = 0,
		pitySecret = 0,
		pityUltra = 0,
		created = os.time(),
	}
end

function DataService.sanitize(raw)
	local data = DataService.defaultData()
	if type(raw) ~= "table" then
		return data
	end

	data.yen = num(raw.yen, 250)
	data.gems = num(raw.gems, 0)
	data.level = math.max(1, math.floor(num(raw.level, 1, 1000)))
	data.xp = num(raw.xp, 0)
	data.wins = num(raw.wins, 0)
	data.losses = num(raw.losses, 0)
	data.rp = num(raw.rp, 0)
	data.bestRp = num(raw.bestRp, 0)
	data.mvps = num(raw.mvps, 0)
	data.pityNormal = math.floor(num(raw.pityNormal, 0, 1000))
	data.pitySecret = math.floor(num(raw.pitySecret, 0, 1000))
	data.pityUltra = math.floor(num(raw.pityUltra, 0, 1000))
	data.created = num(raw.created, os.time())

	data.owned = {}
	data.owned.hinto = true
	if type(raw.owned) == "table" then
		for _, style in ipairs(StylesConfig.Styles) do
			if raw.owned[style.id] == true then
				data.owned[style.id] = true
			end
		end
	end

	data.equipped = "hinto"
	if type(raw.equipped) == "string" and data.owned[raw.equipped] then
		data.equipped = raw.equipped
	end

	data.abilitiesOwned = {}
	data.abilitiesOwned.supersprint = true
	if type(raw.abilitiesOwned) == "table" then
		for _, ability in ipairs(AbilitiesConfig.Abilities) do
			if raw.abilitiesOwned[ability.id] == true then
				data.abilitiesOwned[ability.id] = true
			end
		end
	end

	data.equippedAbility = "Super Sprint"
	if type(raw.equippedAbility) == "string" and AbilitiesConfig.getAbilityByName(raw.equippedAbility) then
		data.equippedAbility = raw.equippedAbility
	end

	data.codes = {}
	if type(raw.codes) == "table" then
		for code, redeemed in pairs(raw.codes) do
			if type(code) == "string" and redeemed == true and Shared.Codes[code] ~= nil then
				data.codes[code] = true
			end
		end
	end

	return data
end

function DataService.init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Shared.DataStoreName)
	end)
	if ok and result then
		store = result
		storeReady = true
	else
		warn("[VolleyballLegends] DataStore unavailable, using in-memory saves.")
	end

	task.spawn(function()
		while true do
			task.wait(60)
			DataService.saveAll()
		end
	end)

	game:BindToClose(function()
		DataService.saveAll()
		if not RunService:IsStudio() then
			task.wait(2)
		end
	end)
end

function DataService.load(player)
	local data = nil
	if storeReady and store then
		local ok, result = pcall(function()
			return store:GetAsync(dataKey(player))
		end)
		if ok and type(result) == "table" then
			data = result
		end
	end
	data = DataService.sanitize(data)
	cache[player] = data
	return data
end

function DataService.get(player)
	return cache[player]
end

function DataService.save(player)
	local data = cache[player]
	if not data or not storeReady or not store then
		return
	end
	pcall(function()
		store:SetAsync(dataKey(player), {
			yen = data.yen,
			gems = data.gems,
			level = data.level,
			xp = data.xp,
			owned = data.owned,
			equipped = data.equipped,
			abilitiesOwned = data.abilitiesOwned,
			equippedAbility = data.equippedAbility,
			wins = data.wins,
			losses = data.losses,
			rp = data.rp,
			bestRp = data.bestRp,
			mvps = data.mvps,
			codes = data.codes,
			pityNormal = data.pityNormal,
			pitySecret = data.pitySecret,
			pityUltra = data.pityUltra,
			created = data.created,
		})
	end)
end

function DataService.saveAll()
	for _, player in ipairs(Players:GetPlayers()) do
		DataService.save(player)
	end
end

function DataService.release(player)
	cache[player] = nil
end

function DataService.attachLeaderstats(player, data)
	local existing = player:FindFirstChild("leaderstats")
	if existing then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"

	local yen = Instance.new("NumberValue")
	yen.Name = "Yen"
	yen.Value = Util.round(data.yen)
	yen.Parent = folder

	local wins = Instance.new("IntValue")
	wins.Name = "Wins"
	wins.Value = data.wins
	wins.Parent = folder

	local rp = Instance.new("IntValue")
	rp.Name = "RP"
	rp.Value = data.rp
	rp.Parent = folder

	folder.Parent = player
	return folder
end

function DataService.syncLeaderstats(player, data)
	local folder = player:FindFirstChild("leaderstats")
	if not folder then
		return
	end
	local yen = folder:FindFirstChild("Yen")
	if yen then
		yen.Value = Util.round(data.yen)
	end
	local wins = folder:FindFirstChild("Wins")
	if wins then
		wins.Value = data.wins
	end
	local rp = folder:FindFirstChild("RP")
	if rp then
		rp.Value = data.rp
	end
end

return DataService
