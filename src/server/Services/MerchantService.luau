--!strict
-- Phase 4 traveling Ferryman. The server owns the dock/away schedule, the
-- featured demand rolls, per-player rare stock, and every sale. The client only
-- renders the state it is given and requests actions by item id.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local MerchantConfig = require(Config:WaitForChild("MerchantConfig"))
local EconomyConfig = require(Config:WaitForChild("EconomyConfig"))
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))

local Utils = Shared:WaitForChild("Utils")
local Proximity = require(Utils:WaitForChild("Proximity"))

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local EconomyService = require(script.Parent.EconomyService)

local MerchantService = {}

type Featured = {
	ItemId: string,
	DisplayName: string,
	Category: string,
	Icon: string,
	BasePrice: number,
	Multiplier: number,
	Price: number,
}

type Rare = {
	ItemId: string,
	DisplayName: string,
	Price: number,
	StockLimit: number,
	Remaining: number,
	Rarity: Types.RarityTier?,
}

local docked = false
local visit = 0
local departAt = 0
local dockEndsAtClock = 0
local currentTier: MerchantConfig.FerrymanVisitTier? = nil
local featured: { Featured } = {}
local rare: { Rare } = {}
-- Per-visit purchase counts. Kept across a rejoin so leaving and coming back
-- cannot reset the limited stock for the current dock visit.
type PurchaseRecord = { Visit: number, Items: { [string]: number } }

local purchases: { [number]: PurchaseRecord } = {}
local boatModel: Model? = nil
local initialised = false
local rng = Random.new(927451)

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function spawnBoat()
	if boatModel then
		boatModel:Destroy()
		boatModel = nil
	end
	local model = Instance.new("Model")
	model.Name = "FerrymanBoat"
	model:SetAttribute("Merchant", true)
	model.Parent = Workspace
	boatModel = model

	local base = MerchantConfig.BoatPosition
	local hull = makePart(model, "Hull", Vector3.new(8, 2.4, 18), CFrame.new(base), Color3.fromRGB(126, 88, 58), Enum.Material.WoodPlanks)
	makePart(model, "HullTrim", Vector3.new(8.6, 0.5, 18.6), CFrame.new(base + Vector3.new(0, 1.15, 0)), Color3.fromRGB(92, 64, 43), Enum.Material.Wood)
	makePart(model, "Cabin", Vector3.new(6, 3.4, 8), CFrame.new(base + Vector3.new(0, 2.6, 2)), Color3.fromRGB(150, 112, 76), Enum.Material.WoodPlanks)
	makePart(model, "CabinRoof", Vector3.new(7.2, 0.6, 9.4), CFrame.new(base + Vector3.new(0, 4.5, 2)), Color3.fromRGB(84, 58, 40), Enum.Material.Wood)
	makePart(model, "Mast", Vector3.new(0.5, 9, 0.5), CFrame.new(base + Vector3.new(0, 6, -5)), Color3.fromRGB(88, 62, 42), Enum.Material.Wood)
	makePart(model, "Sail", Vector3.new(0.3, 6, 9), CFrame.new(base + Vector3.new(0, 6.5, -1.5)), Color3.fromRGB(238, 228, 205), Enum.Material.Fabric)
	makePart(model, "Lantern", Vector3.new(0.8, 1.2, 0.8), CFrame.new(base + Vector3.new(2.8, 3.2, -3.2)), Color3.fromRGB(255, 208, 128), Enum.Material.Neon)
	makePart(model, "Rope", Vector3.new(0.2, 0.2, 8), CFrame.new(base + Vector3.new(4.2, 1.45, -8)), Color3.fromRGB(198, 174, 133), Enum.Material.Fabric)

	-- Dock plank from the boat to the pier deck.
	makePart(model, "Gangplank", Vector3.new(6, 0.3, 2.4), CFrame.new(base + Vector3.new(-5.5, 1.15, 1)), Color3.fromRGB(132, 99, 67), Enum.Material.WoodPlanks)

	local npcPos = MerchantConfig.NpcPosition
	local npc = makePart(model, "Ferryman", Vector3.new(2, 4, 1), CFrame.new(npcPos), Color3.fromRGB(64, 58, 54), Enum.Material.Fabric)
	makePart(model, "FerrymanHead", Vector3.new(1.3, 1.3, 1.3), CFrame.new(npcPos + Vector3.new(0, 2.6, 0)), Color3.fromRGB(219, 186, 150), Enum.Material.SmoothPlastic)
	makePart(model, "FerrymanHat", Vector3.new(2.2, 0.45, 2.2), CFrame.new(npcPos + Vector3.new(0, 3.35, 0)), Color3.fromRGB(74, 66, 52), Enum.Material.Fabric)
	makePart(model, "BoatLanternPost", Vector3.new(0.4, 4, 0.4), CFrame.new(npcPos + Vector3.new(1.7, 0, 0)), Color3.fromRGB(88, 62, 42), Enum.Material.Wood)

	-- A pier-side sign makes the ferry findable from the beach approach. It
	-- exists only while docked, so its absence means the boat is away.
	local signBase = Vector3.new(3.0, 1.3, -186)
	-- Tall post so the board (centre 8.2 over signBase, bottom 7.25 over the
	-- pier deck) clears heads on the pier instead of hanging at forehead
	-- height. The board is thicker than the post (0.42 vs 0.34) so the post
	-- stays buried behind it, and at x=3.0 with width 5.8 it spans
	-- 0.1..5.9, inside the ±6 pier instead of overhanging the edge. It
	-- carries its text on Front and Back faces, so it reads from the beach
	-- approach and from the pier alike.
	makePart(model, "FerrySignPost", Vector3.new(0.34, 9.2, 0.34), CFrame.new(signBase + Vector3.new(0, 4.6, 0)), Color3.fromRGB(88, 62, 42), Enum.Material.Wood)
	local board = makePart(
		model,
		"FerrySignBoard",
		Vector3.new(5.8, 1.9, 0.42),
		CFrame.new(signBase + Vector3.new(0, 8.2, 0)),
		Color3.fromRGB(156, 119, 84),
		Enum.Material.WoodPlanks
	)
	for _, faceInfo in {
		{ Face = Enum.NormalId.Front, Name = "FerrySignText" },
		{ Face = Enum.NormalId.Back, Name = "FerrySignTextBack" },
	} do
		local surface = Instance.new("SurfaceGui")
		surface.Name = faceInfo.Name
		surface.Adornee = board
		surface.Face = faceInfo.Face
		surface.LightInfluence = 0
		surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		surface.CanvasSize = Vector2.new(600, 196)
		surface.Parent = board

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, -24, 0, 92)
		title.Position = UDim2.fromOffset(12, 8)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.Text = "FERRYMAN"
		title.TextColor3 = Color3.fromRGB(247, 241, 228)
		title.TextSize = 60
		title.TextXAlignment = Enum.TextXAlignment.Center
		title.TextYAlignment = Enum.TextYAlignment.Center
		title.Parent = surface

		local hint = Instance.new("TextLabel")
		hint.Size = UDim2.new(1, -24, 0, 34)
		hint.Position = UDim2.fromOffset(12, 130)
		hint.BackgroundTransparency = 1
		hint.Font = Enum.Font.GothamMedium
		hint.Text = "TRADING AT THE PIER END"
		hint.TextColor3 = Color3.fromRGB(226, 208, 172)
		hint.TextSize = 22
		hint.TextXAlignment = Enum.TextXAlignment.Center
		hint.TextYAlignment = Enum.TextYAlignment.Center
		hint.Parent = surface
	end

	local prompt = Instance.new("ProximityPrompt")


	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Name = "TradeWithFerryman"
	prompt.ActionText = "Trade with Ferryman"
	prompt.ObjectText = "Traveling Ferryman"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = MerchantConfig.PromptRadius
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = npc
	prompt.Triggered:Connect(function(player: Player)
		if docked and player.Parent then
			MerchantService.sync(player)
			Net.fireClient(player, Net.Events.OpenPanel, "Merchant")
		end
	end)

	local light = Instance.new("PointLight")
	light.Brightness = 1.8
	light.Range = 18
	light.Color = Color3.fromRGB(255, 198, 124)
	light.Parent = hull
end

local function destroyBoat()
	if boatModel then
		boatModel:Destroy()
		boatModel = nil
	end
end

local function pickFeatured(categoryPool: { any }, tier: MerchantConfig.FerrymanVisitTier): Featured?
	if #categoryPool == 0 then
		return nil
	end
	local item = categoryPool[rng:NextInteger(1, #categoryPool)]
	local basePrice = item.SellPrice or 0
	if basePrice <= 0 then
		return nil
	end
	local minMultiplier = tier.FeaturedMultiplierMin or MerchantConfig.FeaturedMultiplierMin
	local maxMultiplier = tier.FeaturedMultiplierMax or MerchantConfig.FeaturedMultiplierMax
	local multiplier = rng:NextNumber(minMultiplier, maxMultiplier)
	multiplier = math.round(multiplier * 100) / 100
	return {
		ItemId = item.Id,
		DisplayName = item.DisplayName,
		Category = item.Category,
		Icon = item.Icon,
		BasePrice = basePrice,
		Multiplier = multiplier,
		Price = math.max(1, math.round(basePrice * multiplier)),
	}
end

local function filtered(category: string): { any }
	local list = {}
	for _, item in ItemsConfig.getByCategory(category :: any) do
		if not item.MerchantOnly then
			table.insert(list, item)
		end
	end
	return list
end

local function rollFeatured(tier: MerchantConfig.FerrymanVisitTier)
	featured = {}
	local cropPool = filtered("Crop")
	local fishPool = filtered("Fish")
	local otherPool = filtered("Forage")
	for _, item in filtered("RareFind") do
		table.insert(otherPool, item)
	end
	local crop = pickFeatured(cropPool, tier)
	local fish = pickFeatured(fishPool, tier)
	local other = pickFeatured(otherPool, tier)
	for _, item in { crop, fish, other } do
		if item then
			table.insert(featured, item)
		end
	end
end

local function rollRare(tier: MerchantConfig.FerrymanVisitTier)
	rare = {}
	for _, itemId in tier.RareItems do
		local def = MerchantConfig.rareDef(itemId)
		local item = ItemsConfig.get(itemId)
		if def and item then
			table.insert(rare, {
				ItemId = itemId,
				DisplayName = item.DisplayName,
				Price = def.Price,
				StockLimit = def.StockLimit,
				Remaining = def.StockLimit,
				Rarity = def.Rarity or item.Rarity,
			})
		end
	end
end

local function pickVisitTier(): MerchantConfig.FerrymanVisitTier
	local totalWeight = 0
	for _, tier in MerchantConfig.VisitTiers do
		totalWeight += tier.Weight
	end
	local roll = rng:NextNumber(0, math.max(totalWeight, 0.001))
	local cursor = 0
	for _, tier in MerchantConfig.VisitTiers do
		cursor += tier.Weight
		if roll <= cursor then
			return tier
		end
	end
	return MerchantConfig.VisitTiers[#MerchantConfig.VisitTiers]
end

local function purchasesFor(player: Player): { [string]: number }
	local key = player.UserId
	local record = purchases[key]
	if not record or record.Visit ~= visit then
		local fresh: PurchaseRecord = { Visit = visit, Items = {} }
		purchases[key] = fresh
		return fresh.Items
	end
	return record.Items
end

local function payloadFor(player: Player)
	local map = purchasesFor(player)
	local rarePayload = {}
	for _, entry in rare do
		local bought = map[entry.ItemId] or 0
		table.insert(rarePayload, {
			ItemId = entry.ItemId,
			DisplayName = entry.DisplayName,
			Price = entry.Price,
			StockLimit = entry.StockLimit,
			Remaining = math.max(0, entry.StockLimit - bought),
			Rarity = entry.Rarity,
		})
	end
	return {
		Docked = docked,
		DepartAt = departAt,
		DurationSeconds = if currentTier then currentTier.DurationSeconds else 0,
		VisitLabel = if currentTier then currentTier.Label else "",
		VisitRarity = if currentTier then currentTier.Rarity else nil,
		Visit = visit,
		VisitNumber = visit,
		Featured = featured,
		Rare = rarePayload,
	}
end

function MerchantService.sync(player: Player)
	Net.fireClient(player, Net.Events.MerchantStateSync, payloadFor(player))
end

local function toastAll(message: string, tone: string?)
	for _, player in Players:GetPlayers() do
		Net.fireClient(player, Net.Events.Toast, message, tone or "info")
	end
end

local function syncAll()
	for _, player in Players:GetPlayers() do
		MerchantService.sync(player)
	end
end

local function depart()
	if not docked then
		return
	end
	docked = false
	departAt = 0
	dockEndsAtClock = 0
	currentTier = nil
	destroyBoat()
	toastAll("The Ferryman has departed. The roulette will spin again each minute.", "info")
	syncAll()
end

local function arrive(tier: MerchantConfig.FerrymanVisitTier)
	docked = true
	visit += 1
	currentTier = tier
	departAt = os.time() + tier.DurationSeconds
	dockEndsAtClock = os.clock() + tier.DurationSeconds
	rollFeatured(tier)
	rollRare(tier)
	spawnBoat()
	if MerchantConfig.ToastOnArrival then
		toastAll(tier.ArrivalMessage or ("The Ferryman has docked with " .. tier.Label .. "!"), "success")
	end
	syncAll()
end

local function salePrice(itemId: string): (number, Featured?)
	for _, entry in featured do
		if entry.ItemId == itemId then
			return entry.Price, entry
		end
	end
	return 0, nil
end

local function nearMerchant(player: Player): boolean
	return Proximity.isNear(player, MerchantConfig.NpcPosition, MerchantConfig.PromptRadius + 6)
end

local function feedbackPosition(player: Player): Vector3
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		return root.Position + Vector3.new(0, 3, 0)
	end
	return MerchantConfig.NpcPosition + Vector3.new(0, 4, 0)
end

local function sellOne(player: Player, itemId: any, quantity: any)
	if not docked then
		Net.fireClient(player, Net.Events.Toast, "The Ferryman has already departed.", "error")
		return
	end
	if typeof(itemId) ~= "string" then
		return
	end
	if not nearMerchant(player) then
		Net.fireClient(player, Net.Events.Toast, "Visit the Ferryman at the pier.", "info")
		return
	end
	local data = DataService.getData(player)
	if not data then
		return
	end
	if EconomyService.isItemLocked(player, itemId) then
		Net.fireClient(player, Net.Events.Toast, "Unlock this item first to sell it.", "info")
		return
	end
	local price = salePrice(itemId)
	if price <= 0 then
		Net.fireClient(player, Net.Events.Toast, "The Ferryman is not buying that today.", "error")
		return
	end
	if typeof(quantity) ~= "number" or quantity ~= quantity or quantity == math.huge or quantity <= 0 then
		Net.fireClient(player, Net.Events.Toast, "Choose a valid quantity.", "error")
		return
	end
	local desired = math.floor(quantity)
	local owned = InventoryService.count(player, itemId)
	if owned <= 0 then
		Net.fireClient(player, Net.Events.Toast, "You have none to sell.", "error")
		return
	end
	local amount = math.clamp(desired, 1, owned)
	if not InventoryService.remove(player, itemId, amount, false) then
		return
	end
	InventoryService.sync(player)
	if not EconomyService.addCoins(player, price * amount) then
		return
	end
	Net.fireClient(player, Net.Events.Toast, `Sold {amount}x for {price * amount} Coins.`, "success")
	EconomyService.fireWorldFeedback(player, feedbackPosition(player), "CoinClink", `+{price * amount} Coins`, "#f2c75c")
end

local function sellAllFeatured(player: Player)
	if not docked then
		Net.fireClient(player, Net.Events.Toast, "The Ferryman has already departed.", "error")
		return
	end
	if not nearMerchant(player) then
		Net.fireClient(player, Net.Events.Toast, "Visit the Ferryman at the pier.", "info")
		return
	end
	local data = DataService.getData(player)
	if not data then
		return
	end
	local protectMaterials = data.Settings.ProtectUpgradeMaterials ~= false
	local total = 0
	local protectedCount = 0
	for _, entry in featured do
		local owned = InventoryService.count(player, entry.ItemId)
		if owned > 0 then
			local locked = EconomyService.isItemLocked(player, entry.ItemId)
			local protectedMaterial = protectMaterials and EconomyService.isUpgradeMaterial(entry.ItemId)
			if locked or protectedMaterial then
				protectedCount += owned
			elseif InventoryService.remove(player, entry.ItemId, owned, false) then
				total += entry.Price * owned
			end
		end
	end
	if total <= 0 then
		if protectedCount > 0 then
			Net.fireClient(
				player,
				Net.Events.Toast,
				"All sellable goods are locked or protected. Unlock them or turn off protection in the Selling Stand.",
				"info"
			)
		else
			Net.fireClient(player, Net.Events.Toast, "You have no featured goods to sell.", "info")
		end
		return
	end
	InventoryService.sync(player)
	if EconomyService.addCoins(player, total) then
		local message = `Sold all featured goods for {total} Coins`
		if protectedCount > 0 then
			message ..= ` ({protectedCount} protected items kept)`
		end
		Net.fireClient(player, Net.Events.Toast, message .. ".", "success")
		EconomyService.fireWorldFeedback(player, feedbackPosition(player), "CoinClink", `+{total} Coins`, "#f2c75c")
	end
end

local function buyRare(player: Player, itemId: any)
	if not docked then
		Net.fireClient(player, Net.Events.Toast, "The Ferryman has already departed.", "error")
		return
	end
	if typeof(itemId) ~= "string" then
		return
	end
	if not nearMerchant(player) then
		Net.fireClient(player, Net.Events.Toast, "Visit the Ferryman at the pier.", "info")
		return
	end
	local entry: Rare? = nil
	for _, candidate in rare do
		if candidate.ItemId == itemId then
			entry = candidate
			break
		end
	end
	if not entry then
		Net.fireClient(player, Net.Events.Toast, "That item is not in this visit's stock.", "error")
		return
	end
	local map = purchasesFor(player)
	local bought = map[itemId] or 0
	if bought >= entry.StockLimit then
		Net.fireClient(player, Net.Events.Toast, "You have bought this visit's stock limit.", "info")
		return
	end
	local data = DataService.getData(player)
	if not data then
		return
	end
	if data.Coins - entry.Price < EconomyConfig.MinimumCoins then
		Net.fireClient(
			player,
			Net.Events.Toast,
			`You need {entry.Price + EconomyConfig.MinimumCoins - data.Coins} more Coins (and must keep {EconomyConfig.MinimumCoins} in reserve).`,
			"error"
		)
		return
	end
	-- Deliver first, then charge, so a failed inventory add cannot eat coins.
	if not InventoryService.add(player, itemId, 1, false) then
		Net.fireClient(player, Net.Events.Toast, "There is no room for that in your satchel.", "error")
		return
	end
	if not EconomyService.spendCoins(player, entry.Price, true) then
		local inventory = DataService.getData(player)
		if inventory then
			InventoryService.remove(player, itemId, 1, false)
		end
		return
	end
	map[itemId] = bought + 1
	InventoryService.sync(player)
	MerchantService.sync(player)
	Net.fireClient(player, Net.Events.Toast, `Bought {entry.DisplayName}.`, "success")
end

-- Minute roulette: while away, one roll per RouletteIntervalSeconds. While
-- docked the roulette is paused until the exact departure time, then it
-- resumes on the next loop (a fresh roll right after the visit ends).
local function runRoulette()
	task.wait(MerchantConfig.InitialDelaySeconds)
	while true do
		if docked then
			local remaining = dockEndsAtClock - os.clock()
			if remaining > 0 then
				task.wait(math.min(remaining, 15))
			else
				depart()
			end
		else
			if rng:NextNumber() < MerchantConfig.RouletteChancePerMinute then
				arrive(pickVisitTier())
			else
				task.wait(MerchantConfig.RouletteIntervalSeconds)
			end
		end
	end
end

function MerchantService.init()
	if initialised then
		return
	end
	initialised = true

	Net.on(Net.Events.MerchantSell, sellOne)
	Net.on(Net.Events.MerchantSellAll, sellAllFeatured)
	Net.on(Net.Events.MerchantBuy, buyRare)
	Net.on(Net.Events.MerchantOpenRequest, function(player: Player)
		MerchantService.sync(player)
	end)

	DataService.onPlayerDataLoaded(function(player: Player)
		MerchantService.sync(player)
	end)
	DataService.forEachLoadedPlayer(function(player: Player)
		MerchantService.sync(player)
	end)

	task.spawn(runRoulette)
	local chancePercent = math.round(MerchantConfig.RouletteChancePerMinute * 100)
	print(
		"[SaltpineCove][Merchant] ferryman roulette ready: "
			.. chancePercent
			.. "% each "
			.. MerchantConfig.RouletteIntervalSeconds
			.. "s, dock tiers 5/7.5/10m"
	)
end

return MerchantService
