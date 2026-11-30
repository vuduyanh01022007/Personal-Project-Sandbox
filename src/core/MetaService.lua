--!nolint
-- Meta layer: gacha spins (styles + abilities), equipping, levels and rewards.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = require(ReplicatedStorage.Config.Shared)
local StylesConfig = require(ReplicatedStorage.Config.StylesConfig)
local AbilitiesConfig = require(ReplicatedStorage.Config.AbilitiesConfig)
local Gacha = require(ReplicatedStorage.Config.GachaTables)
local Util = require(ReplicatedStorage.Config.Util)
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
	local styles = StylesConfig.stylesOfRarity(rarity)
	if #styles == 0 then
		styles = StylesConfig.Styles
	end
	return styles[math.random(#styles)]
end

local function pickAbilityOfRarity(rarity)
	local list = {}
	for _, ability in ipairs(AbilitiesConfig.Abilities) do
		if ability.rarity == rarity then
			table.insert(list, ability)
		end
	end
	if #list == 0 then
		list = AbilitiesConfig.Abilities
	end
	return list[math.random(#list)]
end

local function isHighRarity(rarity)
	return rarity == "Legendary" or rarity == "Godly" or rarity == "Secret" or rarity == "Ultra" or rarity == "Evo"
end

local function addXp(data, amount)
	data.xp = data.xp + amount
	local needed = Shared.Level.xpForLevel(data.level)
	while data.xp >= needed do
		data.xp = data.xp - needed
		data.level = data.level + 1
		needed = Shared.Level.xpForLevel(data.level)
	end
end

function MetaService.init(remoteFolder)
	remotes = remoteFolder

	remotes.Spin.OnServerInvoke = function(player, kind)
		local data = DataService.get(player)
		if not data then
			return { ok = false, msg = "Your save is still loading." }
		end

		if kind == "ability" then
			return MetaService.spinAbility(player, data)
		end

		local isLucky = (kind == "lucky")
		if isLucky and data.level < Shared.Level15Gate then
			return { ok = false, msg = "Reach Level " .. Shared.Level15Gate .. " to unlock Lucky Spins." }
		end

		local cost = isLucky and Gacha.Costs.lucky or Gacha.Costs.styleNormal
		local currency = isLucky and "gems" or "yen"
		if data[currency] < cost then
			return { ok = false, msg = "Not enough " .. currency .. "." }
		end
		data[currency] = data[currency] - cost

		local rarity
		if isLucky then
			data.pitySecret = data.pitySecret + 1
			data.pityUltra = data.pityUltra + 1
			if data.pityUltra >= Gacha.Pity.ultra then
				rarity = "Ultra"
				data.pityUltra = 0
				data.pitySecret = 0
			elseif data.pitySecret >= Gacha.Pity.secret then
				rarity = "Secret"
				data.pitySecret = 0
			else
				rarity = rollRarity(Gacha.StyleLuckyOdds)
				if rarity == "Ultra" or rarity == "Evo" then
					data.pityUltra = 0
				end
				if rarity == "Secret" then
					data.pitySecret = 0
				end
			end
		else
			data.pityNormal = data.pityNormal + 1
			if data.pityNormal >= Gacha.Pity.normal then
				rarity = (math.random() < 0.95) and "Legendary" or "Godly"
				data.pityNormal = 0
			else
				rarity = rollRarity(Gacha.StyleNormalOdds)
				if isHighRarity(rarity) then
					data.pityNormal = 0
				end
			end
		end

		local style = pickStyleOfRarity(rarity)
		local isNew = data.owned[style.id] ~= true
		local xpGained = 0
		if isNew then
			data.owned[style.id] = true
		else
			xpGained = Gacha.XpByRarity[rarity] or 10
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
			pity = isLucky and data.pitySecret or data.pityNormal,
		}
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
		return { ok = true, msg = "Equipped " .. StylesConfig.getStyle(styleId).name .. "." }
	end

	remotes.EquipAbility.OnServerInvoke = function(player, abilityName)
		local data = DataService.get(player)
		if not data then
			return { ok = false, msg = "Save is loading." }
		end
		local ability = AbilitiesConfig.getAbilityByName(abilityName)
		if not ability or not data.abilitiesOwned[ability.id] then
			return { ok = false, msg = "You do not own that ability." }
		end
		data.equippedAbility = ability.name
		MetaService.pushMetaState(player)
		return { ok = true, msg = "Equipped " .. ability.name .. "." }
	end

	remotes.RedeemCode.OnServerInvoke = function(player, code)
		return MetaService.redeemCode(player, code)
	end
end

function MetaService.spinAbility(player, data)
	if data.level < Shared.Level15Gate then
		return { ok = false, msg = "Reach Level " .. Shared.Level15Gate .. " to unlock Ability Spins." }
	end
	if data.yen < Gacha.Costs.abilityNormal then
		return { ok = false, msg = "Not enough yen." }
	end
	data.yen = data.yen - Gacha.Costs.abilityNormal

	local rarity = rollRarity(Gacha.AbilityOdds)
	local ability = pickAbilityOfRarity(rarity)
	local isNew = data.abilitiesOwned[ability.id] ~= true
	local xpGained = 0
	if isNew then
		data.abilitiesOwned[ability.id] = true
	else
		xpGained = Gacha.XpByRarity[rarity] or 10
		addXp(data, xpGained)
	end

	DataService.syncLeaderstats(player, data)
	MetaService.pushMetaState(player)
	return { ok = true, isAbility = true, name = ability.name, rarity = rarity, isNew = isNew, xpGained = xpGained }
end

function MetaService.redeemCode(player, rawCode)
	local data = DataService.get(player)
	if not data then
		return "Your save is still loading."
	end
	if data.level < Shared.Level15Gate then
		return "Codes unlock at Level " .. Shared.Level15Gate .. "."
	end
	if type(rawCode) ~= "string" or #rawCode > 32 then
		return "Invalid code."
	end

	local code = string.upper((string.gsub(rawCode, "%s", "")))
	local reward = Shared.Codes[code]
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

	local yenGained = result.won and Shared.MatchReward.winYen or Shared.MatchReward.loseYen
	local xpGained = result.pointsFor * Shared.MatchReward.xpPerPoint
	if result.won then
		data.wins = data.wins + 1
	else
		data.losses = data.losses + 1
	end
	if result.mvp then
		yenGained = yenGained + Shared.MatchReward.mvpYen
		data.mvps = data.mvps + 1
	end

	local rpChange = result.won and Shared.MatchReward.rpWin or -Shared.MatchReward.rpLoss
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
		level = data.level,
		xp = data.xp,
		xpNeeded = Shared.Level.xpForLevel(data.level),
		owned = data.owned,
		equipped = data.equipped,
		abilitiesOwned = data.abilitiesOwned,
		equippedAbility = data.equippedAbility,
		wins = data.wins,
		losses = data.losses,
		rp = data.rp,
		mvps = data.mvps,
		rankName = Shared.getRank(data.rp).name,
		pity = data.pityNormal,
		pitySecret = data.pitySecret,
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
