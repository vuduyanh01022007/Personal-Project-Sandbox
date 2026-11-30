--!strict
-- Coins, seed purchases, crop sales, and the two Phase 1 world stands.
-- Every transaction is validated against server-owned inventory and coin data.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)

local CREAM = Color3.fromRGB(247, 241, 228)
local CHARCOAL = Color3.fromRGB(58, 56, 50)
local SAGE = Color3.fromRGB(121, 150, 112)
local GOLD = Color3.fromRGB(195, 158, 72)
local WOOD = Color3.fromRGB(122, 91, 62)
local LIGHT_WOOD = Color3.fromRGB(156, 119, 84)

type StandSpec = {
	Name: string,
	Position: Vector3,
	Title: string,
	Subtitle: string,
	ActionText: string,
	Panel: Types.PanelKind,
	Accent: Color3,
}

type SaleLine = {
	ItemId: string,
	Count: number,
	UnitPrice: number,
}

local connectedPrompts: { [ProximityPrompt]: boolean } = {}
local initialised = false

local EconomyService = {}

local function toast(player: Player, message: string, tone: Types.ToastTone?)
	Net.fireClient(player, Net.Events.Toast, message, tone or "info")
end

local function syncCoins(player: Player, data: Types.PlayerData)
	Net.fireClient(player, Net.Events.CoinsChanged, data.Coins)
end

local function readQuantity(value: any, maximum: number): number?
	if typeof(value) ~= "number" then
		return nil
	end
	if value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	local quantity = math.floor(value)
	if quantity < 1 or quantity > maximum then
		return nil
	end
	return quantity
end

local function makePart(
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	canCollide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = position
	part.Anchored = true
	part.CanCollide = canCollide ~= false
	part.CanTouch = false
	part.Material = material
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function addStandSign(counter: Part, spec: StandSpec)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "StandSign"
	billboard.Adornee = counter
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.MaxDistance = 90
	billboard.Size = UDim2.fromOffset(250, 66)
	billboard.StudsOffset = Vector3.new(0, 6.2, 0)

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = CREAM
	frame.BackgroundTransparency = 0.05
	frame.BorderSizePixel = 0
	frame.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = spec.Accent
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -20, 0, 30)
	title.Position = UDim2.fromOffset(10, 7)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.Text = spec.Title
	title.TextColor3 = CHARCOAL
	title.TextSize = 20
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.Parent = frame

	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, -20, 0, 20)
	subtitle.Position = UDim2.fromOffset(10, 36)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.GothamMedium
	subtitle.Text = spec.Subtitle
	subtitle.TextColor3 = spec.Accent
	subtitle.TextSize = 13
	subtitle.TextXAlignment = Enum.TextXAlignment.Center
	subtitle.Parent = frame

	billboard.Parent = counter
end

local function attachPrompt(part: BasePart, spec: StandSpec)
	local prompt: ProximityPrompt? = nil
	for _, child in part:GetChildren() do
		if child:IsA("ProximityPrompt") then
			prompt = child
			break
		end
	end

	if not prompt then
		local created = Instance.new("ProximityPrompt")
		created.Name = "SaltpinePrompt"
		created.Parent = part
		prompt = created
	end
	local activePrompt = prompt :: ProximityPrompt

	activePrompt.ActionText = spec.ActionText
	activePrompt.ObjectText = spec.Title
	activePrompt.HoldDuration = 0
	activePrompt.MaxActivationDistance = 12
	activePrompt.RequiresLineOfSight = false
	activePrompt.KeyboardKeyCode = Enum.KeyCode.E
	activePrompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	activePrompt.Enabled = true

	if connectedPrompts[activePrompt] then
		return
	end
	connectedPrompts[activePrompt] = true

	activePrompt.Triggered:Connect(function(player: Player)
		if not DataService.getData(player) then
			toast(player, "Your satchel is still being unpacked. One moment...", "info")
			return
		end
		Net.fireClient(player, Net.Events.OpenPanel, spec.Panel)
	end)
end

local function findMainPart(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	local descendant = instance:FindFirstChildWhichIsA("BasePart", true)
	if descendant then
		return descendant :: BasePart
	end
	return nil
end

local function buildStand(spec: StandSpec): Model
	local model = Instance.new("Model")
	model.Name = spec.Name

	local base = spec.Position
	local counter = makePart(
		"Counter",
		Vector3.new(8, 3, 3),
		base + Vector3.new(0, 1.5, 0),
		WOOD,
		Enum.Material.WoodPlanks,
		model
	)
	makePart(
		"CounterTop",
		Vector3.new(8.5, 0.3, 3.5),
		base + Vector3.new(0, 3.15, 0),
		LIGHT_WOOD,
		Enum.Material.Wood,
		model
	)

	for _, x in { -3.8, 3.8 } do
		makePart(
			"Post",
			Vector3.new(0.35, 4.9, 0.35),
			base + Vector3.new(x, 2.45, 1.1),
			LIGHT_WOOD,
			Enum.Material.Wood,
			model
		)
	end

	for index = -1, 1 do
		makePart(
			"Awning",
			Vector3.new(3, 0.25, 4),
			base + Vector3.new(index * 3, 5.0, 0.55),
			if index % 2 == 0 then spec.Accent else CREAM,
			Enum.Material.Fabric,
			model,
			false
		)
	end

	model.PrimaryPart = counter
	model.Parent = Workspace
	addStandSign(counter, spec)
	attachPrompt(counter, spec)
	return model
end

local function ensureStand(spec: StandSpec)
	local existing = Workspace:FindFirstChild(spec.Name)
	if existing then
		local mainPart = findMainPart(existing)
		if mainPart then
			attachPrompt(mainPart, spec)
		else
			warn(`[SaltpineCove][EconomyService] {spec.Name} exists but has no BasePart for its prompt.`)
		end
		return
	end
	buildStand(spec)
end

local function buySeed(player: Player, seedId: any, quantity: any)
	if typeof(seedId) ~= "string" then
		return
	end
	local qty = readQuantity(quantity, 99)
	if not qty then
		return
	end

	local item = ItemsConfig.get(seedId)
	local price = if item then item.BuyPrice else nil
	if not item or item.Category ~= "Seed" or not price then
		toast(player, "That seed is not for sale.", "error")
		return
	end

	local data = DataService.getData(player)
	if not data then
		toast(player, "Your satchel is still being unpacked. One moment...", "info")
		return
	end

	local total = price * qty
	if data.Coins < total then
		toast(player, `Not enough Coins. You need {total} and have {data.Coins}.`, "error")
		return
	end

	data.Coins -= total
	syncCoins(player, data)

	if not InventoryService.add(player, seedId, qty, false) then
		data.Coins += total
		syncCoins(player, data)
		toast(player, "Could not add that seed to your satchel.", "error")
		return
	end
	InventoryService.sync(player)
	toast(player, `Bought {qty}x {item.DisplayName} for {total} Coins.`, "success")
end

local function sellCrop(player: Player, cropId: any, quantity: any)
	if typeof(cropId) ~= "string" then
		return
	end
	local qty = readQuantity(quantity, 999)
	if not qty then
		return
	end

	local item = ItemsConfig.get(cropId)
	local price = if item then item.SellPrice else nil
	if not item or item.Category ~= "Crop" or not price then
		toast(player, "The stand only buys harvested crops.", "error")
		return
	end

	local data = DataService.getData(player)
	if not data then
		toast(player, "Your satchel is still being unpacked. One moment...", "info")
		return
	end

	if (data.Inventory[cropId] or 0) < qty then
		toast(player, "You do not have that many to sell.", "error")
		return
	end

	if not InventoryService.remove(player, cropId, qty, false) then
		toast(player, "Could not complete that sale.", "error")
		return
	end

	local total = price * qty
	data.Coins = math.min(1_000_000_000_000, data.Coins + total)
	InventoryService.sync(player)
	syncCoins(player, data)
	toast(player, `Sold {qty}x {item.DisplayName} for {total} Coins.`, "success")
end

local function sellAll(player: Player)
	local data = DataService.getData(player)
	if not data then
		toast(player, "Your satchel is still being unpacked. One moment...", "info")
		return
	end

	local lines: { SaleLine } = {}
	for itemId, count in data.Inventory do
		local item = ItemsConfig.get(itemId)
		local price = if item then item.SellPrice else nil
		if item and item.Category == "Crop" and price and count > 0 then
			table.insert(lines, {
				ItemId = itemId,
				Count = math.floor(count),
				UnitPrice = price,
			})
		end
	end

	if #lines == 0 then
		toast(player, "Your harvest basket is empty.", "info")
		return
	end

	local total = 0
	local soldCount = 0
	for _, line in lines do
		if InventoryService.remove(player, line.ItemId, line.Count, false) then
			total += line.UnitPrice * line.Count
			soldCount += line.Count
		end
	end

	if soldCount == 0 then
		toast(player, "Could not complete that sale.", "error")
		return
	end

	data.Coins = math.min(1_000_000_000_000, data.Coins + total)
	InventoryService.sync(player)
	syncCoins(player, data)
	toast(player, `Sold {soldCount} crops for {total} Coins.`, "success")
end

function EconomyService.getCoins(player: Player): number
	local data = DataService.getData(player)
	if not data then
		return 0
	end
	return data.Coins
end

-- Public hook for future systems (merchant, quests, refunds).
function EconomyService.addCoins(player: Player, amount: number): boolean
	local data = DataService.getData(player)
	if not data then
		return false
	end
	local delta = math.floor(amount)
	if delta <= 0 then
		return false
	end
	data.Coins = math.min(1_000_000_000_000, data.Coins + delta)
	syncCoins(player, data)
	return true
end

function EconomyService.init()
	if initialised then
		return
	end
	initialised = true

	ensureStand({
		Name = "SeedShopStand",
		Position = Vector3.new(-18, 0, 24),
		Title = "SEED SHOP",
		Subtitle = "Starts for every season",
		ActionText = "Browse seeds",
		Panel = "Shop",
		Accent = SAGE,
	})

	ensureStand({
		Name = "SellStand",
		Position = Vector3.new(18, 0, 24),
		Title = "SELLING STAND",
		Subtitle = "Fresh harvests, fair prices",
		ActionText = "Sell crops",
		Panel = "Sell",
		Accent = GOLD,
	})

	Net.on(Net.Events.BuySeed, function(player: Player, seedId: any, quantity: any)
		buySeed(player, seedId, quantity)
	end)

	Net.on(Net.Events.SellCrop, function(player: Player, cropId: any, quantity: any)
		sellCrop(player, cropId, quantity)
	end)

	Net.on(Net.Events.SellAll, function(player: Player)
		sellAll(player)
	end)
end

return EconomyService
