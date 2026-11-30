--!nolint
-- Meta layer: gacha spins, codes, equipping styles, levels and match rewards.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local DataService = require(script.Parent.DataService)

local MetaService = {}

local remotes

local function rollRarity(table)
	local total = 0
	for _, entry in ipairs(table) do
		total = total + entry.weight
	end
	local roll = math.random() * total
	local cumulative = 0
	for _, entry in ipairs(table) do
		cumulative = cumulative + entry.weight
		if roll <= cumulative then
			return entry.rarity
		end
	end
	return table[1].rarity
end

local function pickStyleOfRarity(rarity)
	local styles = Config.stylesOfRarity(rarity)
	if #styles == 0 then
		-- fall back to any style
		styles = Config.Styles
	end
	return styles[math.random(#styles)]
end

local function addXp(data, amount)
	data.xp = data.xp + amount
	local needed = Config.Level.xpForLevel(data.level)
	while data.xp >= needed do
		data.xp = data.xp - needed
		data.level = data.level + 1
		needed = Config.Level.xpForLevel(data.level)
	end
end

function MetaService.init(remoteFolder)
	remotes = remoteFolder

	remotes.Spin.OnServerInvoke = function(player, kind)
		local data = DataService.get(player)
		if not data then
			return { ok = false, msg = "Your save is still loading." }
		end

		local isLucky = (kind == "lucky")
		local cost = isLucky and Config.Spin.luckyCost or Config.Spin.standardCost
		local currency = isLucky and "gems" or "yen"
		local pityKey = isLucky and "pityLucky" or "pityStandard"

		if data[currency] < cost then
			return { ok = false, msg = "Not enough " .. currency .. "." }
		end

		data[currency] = data[currency] - cost
		data[pityKey] = data[pityKey] + 1

		local rarity
		local pityTarget = isLucky and Config.Spin.luckyPity or Config.Spin.standardPity
		if data[pityKey] >= pityTarget then
			rarity = isLucky and "Godly" or "Legendary"
			data[pityKey] = 0
		else
			rarity = rollRarity(isLucky and Config.Spin.lucky or Config.Spin.standard)
			local highRarity = isLucky and (rarity == "Godly" or rarity == "Secret" or rarity == "Ultra")
				or (rarity == "Legendary" or rarity == "Godly" or rarity == "Secret" or rarity == "Ultra")
			if highRarity then
				data[pityKey] = 0
			end
		end

		local style = pickStyleOfRarity(rarity)
		local isNew = data.owned[style.id] ~= true
		local xpGained = 0
		if isNew then
			data.owned[style.id] = true
		else
			xpGained = Config.Spin.xpByRarity[rarity] or 10
			addXp(data, xpGained)
		end

		DataService.syncLeaderstats(player, data)
		MetaService.pushMetaState(player)

		return {
			ok = true,
			styleId = style.id,
			name = style.name,
			rarity = rarity,
			isNew = isNew,
			xpGained = xpGained,
		}
	end

	remotes.RedeemCode.OnServerInvoke = function(player, code)
		return MetaService.redeemCode(player, code)
	end

	remotes.EquipStyle.OnServerInvoke = function(player, styleId)
		local data = DataService.get(player)
		if not data then
			return { ok = false, msg = "Save is loading." }
		end
		if type(styleId) ~= "string" or not data.owned[styleId] then
			return { ok = false, msg = "You do not own that style." }
		end
		data.equipped = styleId
		MetaService.pushMetaState(player)
		return { ok = true, msg = "Equipped " .. Config.getStyle(styleId).name .. "." }
	end
end

function MetaService.redeemCode(player, rawCode)
	local data = DataService.get(player)
	if not data then
		return "Your save is still loading."
	end
	if type(rawCode) ~= "string" or #rawCode > 32 then
		return "Invalid code."
	end

	local code = string.upper((string.gsub(rawCode, "%s", "")))
	local reward = Config.Codes[code]
	if not reward then
		return "That code is not valid."
	end
	if data.codes[code] then
		return "You already redeemed " .. code .. "."
	end

	data.codes[code] = true
	data.yen = data.yen + reward
	DataService.syncLeaderstats(player, data)
	MetaService.pushMetaState(player)
	return "Redeemed " .. code .. " for " .. Util.formatCash(reward) .. "!"
end

function MetaService.grantMatchRewards(player, result)
	local data = DataService.get(player)
	if not data then
		return
	end

	local yenGained = result.won and Config.MatchReward.winYen or Config.MatchReward.loseYen
	local xpGained = result.pointsFor * Config.MatchReward.xpPerPoint
	if result.won then
		data.wins = data.wins + 1
	else
		data.losses = data.losses + 1
	end

	local rpChange = result.won and Config.MatchReward.rpWin or -Config.MatchReward.rpLoss
	data.rp = math.max(0, data.rp + rpChange)
	if data.rp > data.bestRp then
		data.bestRp = data.rp
	end

	data.yen = data.yen + yenGained
	addXp(data, xpGained)
	DataService.syncLeaderstats(player, data)
	MetaService.pushMetaState(player)

	return { yen = yenGained, xp = xpGained, rp = rpChange }
end

function MetaService.getMetaState(player)
	local data = DataService.get(player)
	if not data then
		return nil
	end
	return {
		yen = data.yen,
		gems = data.gems,
		tokens = data.tokens,
		level = data.level,
		xp = data.xp,
		xpNeeded = Config.Level.xpForLevel(data.level),
		owned = data.owned,
		equipped = data.equipped,
		wins = data.wins,
		losses = data.losses,
		rp = data.rp,
		rankName = Config.getRank(data.rp).name,
	}
end

function MetaService.pushMetaState(player)
	if remotes and player and player.Parent then
		local state = MetaService.getMetaState(player)
		if state then
			remotes.MetaState:FireClient(player, state)
		end
	end
end

return MetaService
