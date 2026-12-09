--!strict
-- Coins, seed purchases, crop sales, and the two Phase 1 world stands.
-- Every transaction is validated against server-owned inventory and coin data.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local Models = Shared:WaitForChild("Models")
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))
local VendorModels = require(Models:WaitForChild("VendorModels"))
local EconomyConfig = require(Config:WaitForChild("EconomyConfig"))

local Utils = Shared:WaitForChild("Utils")
local Proximity = require(Utils:WaitForChild("Proximity"))

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)

local CREAM = Color3.fromRGB(247, 241, 228)
local CHARCOAL = Color3.fromRGB(58, 56, 50)
local SAGE = Color3.fromRGB(121, 150, 112)
local GOLD = Color3.fromRGB(195, 158, 72)
local WOOD = Color3.fromRGB(122, 91, 62)
local LIGHT_WOOD = Color3.fromRGB(156, 119, 84)

-- Public Roblox accounts used only as visual avatars for the two vendors.
-- Swap these IDs to change the vendor appearances.
local SHOPKEEPER_AVATAR_USER_ID = 1
local SELLER_AVATAR_USER_ID = 16

-- Bumped when the generated stand geometry/signage changes, so saved stands
-- from an older build are rebuilt on server start.
local STAND_BUILD_VERSION = 3

-- Interaction points for the server-side distance checks. The panels still
-- open from the stands' ProximityPrompts; these stop a remote spoofer from
-- buying or selling from across the map.
local SEED_SHOP_POSITION = Vector3.new(12, 0, 96)
local SELL_STAND_POSITION = Vector3.new(36, 0, 96)
local CARPENTRY_POSITION = Vector3.new(60, 0, 96)
local STAND_INTERACT_RADIUS = 20

type StandSpec = {
	Name: string,
	Position: Vector3,
	Title: string,
	Subtitle: string,
	VendorName: string,
	ActionText: string,
	Panel: Types.PanelKind,
	Accent: Color3,
}

type SaleLine = {
	ItemId: string,
	Count: number,
	UnitPrice: number,
}

type VendorSpec = {
	ModelName: string,
	AvatarUserId: number,
	DisplayName: string,
	Role: string,
	Position: Vector3,
	FaceTowards: Vector3,
	Accent: Color3,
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

-- Physical timber signboard above the stall, with painted lettering on its
-- front face. No floating BillboardGui nameplate.
local function addSignBoard(model: Model, base: Vector3, spec: StandSpec)
	makePart(
		"SignBoard",
		Vector3.new(6.7, 1.55, 0.4),
		base + Vector3.new(0, 7.0, 1.1),
		WOOD,
		Enum.Material.WoodPlanks,
		model,
		true
	)

	local panel = makePart(
		"SignPanel",
		Vector3.new(6.15, 1.1, 0.08),
		base + Vector3.new(0, 7.0, 0.86),
		CREAM,
		Enum.Material.SmoothPlastic,
		model,
		false
	)

	local surface = Instance.new("SurfaceGui")
	surface.Name = "SignText"
	surface.Adornee = panel
	surface.Face = Enum.NormalId.Front
	surface.LightInfluence = 0
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(800, 143)
	surface.Parent = panel

	local trim = Instance.new("Frame")
	trim.Name = "AccentTrim"
	trim.Size = UDim2.new(1, 0, 0, 8)
	trim.BackgroundColor3 = spec.Accent
	trim.BorderSizePixel = 0
	trim.Parent = surface

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -40, 0, 68)
	title.Position = UDim2.fromOffset(20, 18)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.Text = spec.Title
	title.TextColor3 = CHARCOAL
	title.TextSize = 62
	title.TextScaled = false
	title.TextWrapped = false
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextYAlignment = Enum.TextYAlignment.Center
	title.Parent = surface

	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, -40, 0, 32)
	subtitle.Position = UDim2.fromOffset(20, 94)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.GothamMedium
	subtitle.Text = `{spec.VendorName}  ·  {spec.Subtitle}`
	subtitle.TextColor3 = spec.Accent
	subtitle.TextSize = 25
	subtitle.TextScaled = false
	subtitle.TextWrapped = false
	subtitle.TextXAlignment = Enum.TextXAlignment.Center
	subtitle.TextYAlignment = Enum.TextYAlignment.Center
	subtitle.Parent = surface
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
	local counter = instance:FindFirstChild("Counter")
	if counter and counter:IsA("BasePart") then
		return counter
	end
	local descendant = instance:FindFirstChildWhichIsA("BasePart", true)
	if descendant then
		return descendant :: BasePart
	end
	return nil
end

local function groundYAt(x: number, z: number): number
	local params = RaycastParams.new()
	local result = Workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), params)
	if result then
		return result.Position.Y
	end
	return 0
end

local function buildStand(spec: StandSpec): Model
	local model = Instance.new("Model")
	model.Name = spec.Name

	local base = Vector3.new(spec.Position.X, groundYAt(spec.Position.X, spec.Position.Z), spec.Position.Z)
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
			Vector3.new(0.35, 6.0, 0.35),
			base + Vector3.new(x, 3.0, 1.1),
			LIGHT_WOOD,
			Enum.Material.Wood,
			model
		)
	end

	for index = -1, 1 do
		makePart(
			"Awning",
			Vector3.new(3, 0.25, 4),
			base + Vector3.new(index * 3, 6.15, 0.55),
			if index % 2 == 0 then spec.Accent else CREAM,
			Enum.Material.Fabric,
			model,
			false
		)
	end

	model.PrimaryPart = counter
	model:SetAttribute("StandBuildVersion", STAND_BUILD_VERSION)
	model.Parent = Workspace
	addSignBoard(model, base, spec)
	attachPrompt(counter, spec)
	return model
end

local function ensureStand(spec: StandSpec)
	local existing = Workspace:FindFirstChild(spec.Name)
	if existing then
		-- Rebuild auto-generated stands from older builds so saved places also
		-- receive the current signboard, body, and text layout.
		local isAutoStand = existing:IsA("Model")
			and existing:FindFirstChild("Counter") ~= nil
			and existing:FindFirstChild("Awning") ~= nil
		if isAutoStand and existing:GetAttribute("StandBuildVersion") ~= STAND_BUILD_VERSION then
			existing:Destroy()
			buildStand(spec)
			return
		end

		-- Generated stands may be saved in a Studio place from an older layout.
		-- Rebuild them when they are no longer at the configured market spot.
		if isAutoStand then
			local mainPart = findMainPart(existing)
			if mainPart then
				local flatPos = Vector3.new(mainPart.Position.X, 0, mainPart.Position.Z)
				if (flatPos - spec.Position).Magnitude > 2 then
					existing:Destroy()
					buildStand(spec)
					return
				end
			end
		end

		local mainPart = findMainPart(existing)
		if mainPart then
			attachPrompt(mainPart, spec)
			local oldBillboard = existing:FindFirstChild("StandSign", true)
			if oldBillboard then
				oldBillboard:Destroy()
			end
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
	if not Proximity.isNear(player, SEED_SHOP_POSITION, STAND_INTERACT_RADIUS) then
		toast(player, "Walk up to the Seed Shop to buy seeds.", "info")
		return
	end

	local item = ItemsConfig.get(seedId)
	local price = if item then item.BuyPrice else nil
	if not item or item.Category ~= "Seed" or not price then
		toast(player, "That seed is not for sale.", "error")
		return
	end
	if item.MerchantOnly then
		toast(player, "The Ferryman keeps those seeds behind his counter.", "info")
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

	-- Seeds are the recovery path, so they may spend down to zero even when the
	-- balance is below the safety reserve. Furniture and upgrades cannot.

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

local function buyFurniture(player: Player, itemId: any)
	if typeof(itemId) ~= "string" then
		return
	end
	if not Proximity.isNear(player, CARPENTRY_POSITION, STAND_INTERACT_RADIUS) then
		toast(player, "Visit the carpentry stand to buy furniture.", "info")
		return
	end

	local item = ItemsConfig.get(itemId)
	local price = if item then item.BuyPrice else nil
	if not item or item.Category ~= "Furniture" or not price then
		toast(player, "That furniture is not for sale.", "error")
		return
	end
	if item.MerchantOnly then
		toast(player, "The Ferryman keeps that piece on his boat.", "info")
		return
	end

	local data = DataService.getData(player)
	if not data then
		toast(player, "Your satchel is still being unpacked. One moment...", "info")
		return
	end

	if data.Coins < price then
		toast(player, `Not enough Coins. You need {price} and have {data.Coins}.`, "error")
		return
	end
	if data.Coins - price < EconomyConfig.MinimumCoins then
		toast(
			player,
			`You must keep at least {EconomyConfig.MinimumCoins} Coins in reserve. Grow and sell a crop first.`,
			"info"
		)
		return
	end

	data.Coins -= price
	syncCoins(player, data)

	if not InventoryService.add(player, itemId, 1, false) then
		data.Coins += price
		syncCoins(player, data)
		toast(player, "Could not add that furniture to your inventory.", "error")
		return
	end

	InventoryService.sync(player)
	toast(player, `Bought {item.DisplayName} for {price} Coins.`, "success")
end

local function isSellableItem(item: Types.ItemDef?): boolean
	if not item or not item.SellPrice then
		return false
	end
	return item.Category == "Crop"
		or item.Category == "Forage"
		or item.Category == "Fish"
		or item.Category == "RareFind"
end

local function sellCrop(player: Player, cropId: any, quantity: any)
	if typeof(cropId) ~= "string" then
		return
	end
	local qty = readQuantity(quantity, 1_000_000)
	if not qty then
		return
	end
	if not Proximity.isNear(player, SELL_STAND_POSITION, STAND_INTERACT_RADIUS) then
		toast(player, "Walk up to the Selling Stand to sell harvests.", "info")
		return
	end

	local item = ItemsConfig.get(cropId)
	local price = if item then item.SellPrice else nil
	if not item or not isSellableItem(item) or not price then
		toast(player, "The stand only buys harvests, forage, fish, and rare finds.", "error")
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
	if not Proximity.isNear(player, SELL_STAND_POSITION, STAND_INTERACT_RADIUS) then
		toast(player, "Walk up to the Selling Stand to sell harvests.", "info")
		return
	end
	local data = DataService.getData(player)
	if not data then
		toast(player, "Your satchel is still being unpacked. One moment...", "info")
		return
	end

	local lines: { SaleLine } = {}
	for itemId, count in data.Inventory do
		local item = ItemsConfig.get(itemId)
		if item and isSellableItem(item) and item.SellPrice and count > 0 then
			table.insert(lines, {
				ItemId = itemId,
				Count = math.floor(count),
				UnitPrice = item.SellPrice,
			})
		end
	end

	if #lines == 0 then
		toast(player, "Your satchel has nothing the stand wants.", "info")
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
	toast(player, `Sold {soldCount} goods for {total} Coins.`, "success")
end

local function addVendorNameplate(model: Model, spec: VendorSpec)
	local head = model:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "VendorNameplate"
	billboard.Adornee = head
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = 36
	billboard.Size = UDim2.fromOffset(120, 30)
	billboard.StudsOffset = Vector3.new(0, 2.5, 0)

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = CREAM
	frame.BackgroundTransparency = 0.06
	frame.BorderSizePixel = 0
	frame.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = spec.Accent
	stroke.Thickness = 1.5
	stroke.Parent = frame

	local name = Instance.new("TextLabel")
	name.Size = UDim2.new(1, -8, 0, 17)
	name.Position = UDim2.fromOffset(4, 0)
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.GothamBold
	name.Text = spec.DisplayName
	name.TextColor3 = CHARCOAL
	name.TextSize = 13
	name.TextXAlignment = Enum.TextXAlignment.Center
	name.Parent = frame

	local role = Instance.new("TextLabel")
	role.Size = UDim2.new(1, -8, 0, 12)
	role.Position = UDim2.fromOffset(4, 17)
	role.BackgroundTransparency = 1
	role.Font = Enum.Font.GothamMedium
	role.Text = spec.Role
	role.TextColor3 = spec.Accent
	role.TextSize = 9
	role.TextXAlignment = Enum.TextXAlignment.Center
	role.Parent = frame

	billboard.Parent = head
end

local function loadAvatarModel(userId: number): Model?
	for attempt = 1, 3 do
		local ok, result = pcall(function()
			return Players:CreateHumanoidModelFromUserIdAsync(userId)
		end)
		if ok and result then
			return result
		end
		warn(
			`[SaltpineCove][EconomyService] Avatar {userId} load attempt {attempt} failed: {tostring(result)}`
		)
		task.wait(attempt * 1.5)
	end
	return nil
end

local function playVendorIdle(humanoid: Humanoid)
	if humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	local ok = pcall(function()
		local animation = Instance.new("Animation")
		animation.AnimationId = "rbxassetid://507766666"
		animation.Parent = humanoid.Parent
		local track = animator:LoadAnimation(animation)
		track.Looped = true
		track:Play()
	end)
	if not ok then
		warn("[SaltpineCove][EconomyService] Could not play the vendor idle animation.")
	end
end

local function placeVendor(model: Model, spec: VendorSpec)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.AutoRotate = false
		humanoid.BreakJointsOnDeath = false
		humanoid.DisplayName = spec.DisplayName
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanTouch = false
		end
	end

	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = true
	end

	local boundingBox, boundingSize = model:GetBoundingBox()
	local pivot = model:GetPivot()
	local bottomOffset = (boundingBox.Position.Y - boundingSize.Y / 2) - pivot.Position.Y
	local groundY = groundYAt(spec.Position.X, spec.Position.Z)
	local rootY = groundY - bottomOffset
	local target = Vector3.new(spec.FaceTowards.X, rootY, spec.FaceTowards.Z)
	model:PivotTo(CFrame.lookAt(Vector3.new(spec.Position.X, rootY, spec.Position.Z), target))

	model.Name = spec.ModelName
	model:SetAttribute("VendorRole", spec.Role)
	model.Parent = Workspace
	addVendorNameplate(model, spec)

	if humanoid then
		playVendorIdle(humanoid)
	end
end

local function spawnVendor(spec: VendorSpec)
	local existing = Workspace:FindFirstChild(spec.ModelName)
	if existing then
		-- Refresh the nameplate and move the vendor if the place was saved with
		-- an older market layout.
		local oldNameplate = existing:FindFirstChild("VendorNameplate", true)
		if oldNameplate then
			oldNameplate:Destroy()
		end
		if existing:IsA("Model") then
			placeVendor(existing, spec)
		end
		return
	end

	local avatar = loadAvatarModel(spec.AvatarUserId)
	local model: Model
	if avatar then
		model = avatar
	else
		warn(
			`[SaltpineCove][EconomyService] Could not load a Roblox avatar for {spec.DisplayName} (userId {spec.AvatarUserId}); using the procedural fallback.`
		)
		model = VendorModels.build(spec.Accent)
	end
	placeVendor(model, spec)
end

function EconomyService.getCoins(player: Player): number
	local data = DataService.getData(player)
	if not data then
		return 0
	end
	return data.Coins
end

function EconomyService.getMinimumCoins(): number
	return EconomyConfig.MinimumCoins
end

function EconomyService.canSpend(player: Player, amount: number, keepReserve: boolean?): boolean
	local data = DataService.getData(player)
	if not data then
		return false
	end
	local cost = math.floor(amount)
	if cost <= 0 then
		return false
	end
	local reserve = if keepReserve == false then 0 else EconomyConfig.MinimumCoins
	return data.Coins - cost >= reserve
end

function EconomyService.spendCoins(player: Player, amount: number, keepReserve: boolean?): boolean
	local data = DataService.getData(player)
	if not data then
		return false
	end
	local cost = math.floor(amount)
	if not EconomyService.canSpend(player, cost, keepReserve) then
		return false
	end
	data.Coins -= cost
	syncCoins(player, data)
	return true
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
		Position = Vector3.new(12, 0, 96),
		Title = "SEED SHOP",
		Subtitle = "Seeds & Starts",
		VendorName = "Moss",
		ActionText = "Browse seeds",
		Panel = "Shop",
		Accent = SAGE,
	})

	ensureStand({
		Name = "SellStand",
		Position = Vector3.new(36, 0, 96),
		Title = "SELLING STAND",
		Subtitle = "Fresh Harvests",
		VendorName = "Fern",
		ActionText = "Sell crops",
		Panel = "Sell",
		Accent = GOLD,
	})

	-- Real Roblox avatars loaded from the avatar service: no custom-built bodies.
	-- Loaded sequentially in one background task so the avatar requests cannot
	-- race each other.
	local shopkeeperSpec: VendorSpec = {
		ModelName = "SeedShopkeeper",
		AvatarUserId = SHOPKEEPER_AVATAR_USER_ID,
		DisplayName = "Moss",
		Role = "Seed Keeper",
		Position = Vector3.new(12, 0, 99.8),
		FaceTowards = Vector3.new(12, 0, 0),
		Accent = SAGE,
	}
	local sellerSpec: VendorSpec = {
		ModelName = "SellStandClerk",
		AvatarUserId = SELLER_AVATAR_USER_ID,
		DisplayName = "Fern",
		Role = "Cove Seller",
		Position = Vector3.new(36, 0, 99.8),
		FaceTowards = Vector3.new(36, 0, 0),
		Accent = GOLD,
	}

	task.spawn(function()
		spawnVendor(shopkeeperSpec)
		spawnVendor(sellerSpec)
	end)

	Net.on(Net.Events.BuySeed, function(player: Player, seedId: any, quantity: any)
		buySeed(player, seedId, quantity)
	end)

	Net.on(Net.Events.SellCrop, function(player: Player, cropId: any, quantity: any)
		sellCrop(player, cropId, quantity)
	end)

	Net.on(Net.Events.SellAll, function(player: Player)
		sellAll(player)
	end)

	Net.on(Net.Events.BuyFurniture, function(player: Player, itemId: any)
		buyFurniture(player, itemId)
	end)
end

return EconomyService
