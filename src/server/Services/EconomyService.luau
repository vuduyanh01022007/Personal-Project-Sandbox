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
local WorldLayout = require(Config:WaitForChild("WorldLayout"))
local ToolsConfig = require(Config:WaitForChild("ToolsConfig"))
local LandConfig = require(Config:WaitForChild("LandConfig"))
local ShelterConfig = require(Config:WaitForChild("ShelterConfig"))
local FurnitureConfig = require(Config:WaitForChild("FurnitureConfig"))
local MaterialConfig = require(Config:WaitForChild("MaterialConfig"))

local Utils = Shared:WaitForChild("Utils")
local Proximity = require(Utils:WaitForChild("Proximity"))

local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local OnboardingService = require(script.Parent.OnboardingService)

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
local STAND_BUILD_VERSION = 6

-- Interaction points for the server-side distance checks. The panels still
-- open from the stands' ProximityPrompts; these stop a remote spoofer from
-- buying or selling from across the map.
local stallX = WorldLayout.MarketStallX
local stallZ = WorldLayout.MarketStallZ
local SEED_SHOP_POSITION = Vector3.new(stallX[1], 0, stallZ)
local SELL_STAND_POSITION = Vector3.new(stallX[2], 0, stallZ)
local CARPENTRY_POSITION = Vector3.new(stallX[3], 0, stallZ)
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

-- Items that are spent as upgrade materials somewhere (tool tiers above 1,
-- land zones, shelter tiers). Built once from the configs so no item id is
-- hard-coded here; Sell All uses it to honour ProtectUpgradeMaterials.
local upgradeMaterials: { [string]: boolean } = {}
local upgradeMaterialsBuilt = false

local function ensureUpgradeMaterials()
	if upgradeMaterialsBuilt then
		return
	end
	upgradeMaterialsBuilt = true
	for _, tiers in ToolsConfig.Tiers do
		for _, def in tiers do
			if def.Tier > 1 then
				for itemId in def.Materials do
					upgradeMaterials[itemId] = true
				end
			end
		end
	end
	for _, zone in LandConfig.Zones do
		for itemId in zone.Materials do
			upgradeMaterials[itemId] = true
		end
	end
	for _, tierDef in ShelterConfig.Tiers do
		local cost = tierDef.UpgradeCost
		if cost then
			for itemId in cost.Items do
				upgradeMaterials[itemId] = true
			end
		end
	end
	-- Furniture crafting materials are protected too: Sell All must never
	-- liquidate the timber earmarked for the next homestead piece.
	for _, def in FurnitureConfig.All do
		if def.CraftCost then
			for itemId in def.CraftCost do
				upgradeMaterials[itemId] = true
			end
		end
	end
	for _, item in MaterialConfig.All do
		upgradeMaterials[item.Id] = true
	end
end

local function playerRootPosition(player: Player): Vector3?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function makePart(
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	canCollide: boolean?,
	shape: Enum.PartType?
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
	if shape then
		part.Shape = shape
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Physical timber signboard above the stall, with painted lettering on its
-- front face. No floating BillboardGui nameplate. The board is wide enough
-- to meet both stall posts and held high (centre 8.4, bottom 7.45 over the
-- stall base) so it clears heads and sits above the awning. Its Front face
-- is -Z toward the market entrance approach; a back panel repeats the text
-- for the way around/behind the stall.
local function addSignBoard(model: Model, base: Vector3, spec: StandSpec)
	makePart(
		"SignBoard",
		Vector3.new(8.4, 1.9, 0.4),
		base + Vector3.new(0, 8.4, 1.1),
		WOOD,
		Enum.Material.WoodPlanks,
		model,
		true
	)

	local function addSignFace(offsetZ: number, face: Enum.NormalId, panelName: string, guiName: string)
		local panel = makePart(
			panelName,
			Vector3.new(7.8, 1.45, 0.08),
			base + Vector3.new(0, 8.4, offsetZ),
			CREAM,
			Enum.Material.SmoothPlastic,
			model,
			false
		)

		local surface = Instance.new("SurfaceGui")
		surface.Name = guiName
		surface.Adornee = panel
		surface.Face = face
		surface.LightInfluence = 0
		surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		surface.CanvasSize = Vector2.new(860, 160)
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
		subtitle.Position = UDim2.fromOffset(20, 116)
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
	addSignFace(0.85, Enum.NormalId.Front, "SignPanel", "SignText")
	addSignFace(1.35, Enum.NormalId.Back, "SignPanelBack", "SignTextBack")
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

		created.Style = Enum.ProximityPromptStyle.Custom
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

local function buildStallCrate(model: Model, base: Vector3, x: number, z: number, size: number)
	makePart(
		"StallCrate",
		Vector3.new(size, size * 0.82, size),
		base + Vector3.new(x, size * 0.41 + 0.5, z),
		LIGHT_WOOD,
		Enum.Material.WoodPlanks,
		model,
		true
	)
	for index = -1, 1, 2 do
		makePart(
			"StallCrateBand",
			Vector3.new(size + 0.06, 0.12, size + 0.06),
			base + Vector3.new(x, size * 0.41 + 0.5 + index * size * 0.27, z),
			WOOD,
			Enum.Material.Wood,
			model,
			false
		)
	end
end

local function addChalkboard(model: Model, base: Vector3, spec: StandSpec)
	local board = makePart(
		"StallBoard",
		Vector3.new(2.4, 1.6, 0.18),
		base + Vector3.new(-5.6, 2.6, -2.2),
		Color3.fromRGB(64, 72, 62),
		Enum.Material.SmoothPlastic,
		model,
		false
	)
	for _, x in { -0.8, 0.8 } do
		makePart(
			"StallBoardLeg",
			Vector3.new(0.16, 2.1, 0.16),
			base + Vector3.new(-5.6 + x, 1.55, -2.12),
			LIGHT_WOOD,
			Enum.Material.Wood,
			model,
			true
		)
	end

	local surface = Instance.new("SurfaceGui")
	surface.Name = "StallBoardText"
	surface.Adornee = board
	surface.Face = Enum.NormalId.Front
	surface.LightInfluence = 0
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(300, 200)
	surface.Parent = board

	local topText = if spec.Panel == "Shop" then "SEEDS" elseif spec.Panel == "Sell" then "FRESH" else "OPEN"
	local bottomText = if spec.Panel == "Shop" then "& STARTS" elseif spec.Panel == "Sell" then "HARVEST" else "TODAY"

	local top = Instance.new("TextLabel")
	top.Size = UDim2.new(1, -20, 0, 58)
	top.Position = UDim2.fromOffset(10, 24)
	top.BackgroundTransparency = 1
	top.Font = Enum.Font.GothamBold
	top.Text = topText
	top.TextColor3 = CREAM
	top.TextSize = 46
	top.TextXAlignment = Enum.TextXAlignment.Center
	top.Parent = surface

	local bottom = Instance.new("TextLabel")
	bottom.Size = UDim2.new(1, -20, 0, 38)
	bottom.Position = UDim2.fromOffset(10, 88)
	bottom.BackgroundTransparency = 1
	bottom.Font = Enum.Font.GothamMedium
	bottom.Text = bottomText
	bottom.TextColor3 = spec.Accent
	bottom.TextSize = 26
	bottom.TextXAlignment = Enum.TextXAlignment.Center
	bottom.Parent = surface
end

local function addStallDecor(model: Model, base: Vector3, spec: StandSpec)
	-- Woven mat and inset stripe keep the stall grounded on the plaza.
	makePart("StallMat", Vector3.new(7.4, 0.08, 2.8), base + Vector3.new(0, 0.56, -2.5), CREAM, Enum.Material.Fabric, model, false)
	makePart("StallMatInset", Vector3.new(6.8, 0.03, 2.2), base + Vector3.new(0, 0.62, -2.5), spec.Accent, Enum.Material.Fabric, model, false)

	-- Scalloped fabric valance under the awning.
	for index = -1, 1 do
		makePart(
			"AwningValance",
			Vector3.new(2.78, 0.42, 0.12),
			base + Vector3.new(index * 2.8, 5.86, -1.5),
			if index % 2 == 0 then spec.Accent else CREAM,
			Enum.Material.Fabric,
			model,
			false
		)
	end

	addChalkboard(model, base, spec)

	buildStallCrate(model, base, 4.9, 0.9, 2.0)
	buildStallCrate(model, base, 4.8, 1.8, 1.4)

	-- Counter stock: seed sacks for Moss, produce baskets for Fern.
	for index = -1, 1 do
		local x = index * 1.9
		if spec.Panel == "Shop" then
			makePart(
				"SeedSack",
				Vector3.new(0.8, 0.62, 0.7),
				base + Vector3.new(x, 3.62, -0.65),
				Color3.fromRGB(190, 162, 114),
				Enum.Material.Fabric,
				model,
				false
			)
			makePart(
				"SackTie",
				Vector3.new(0.84, 0.12, 0.74),
				base + Vector3.new(x, 3.77, -0.65),
				WOOD,
				Enum.Material.Wood,
				model,
				false
			)
			makePart(
				"SeedSprout",
				Vector3.new(0.5, 0.3, 0.5),
				base + Vector3.new(x, 3.98, -0.65),
				Color3.fromRGB(110, 152, 96),
				Enum.Material.Grass,
				model,
				false,
				Enum.PartType.Ball
			)
		else
			makePart(
				"ProduceBasket",
				Vector3.new(1.0, 0.34, 1.0),
				base + Vector3.new(x, 3.48, -0.6),
				Color3.fromRGB(174, 136, 88),
				Enum.Material.Wood,
				model,
				false
			)
			for offset = -1, 1, 2 do
				local color = if index == -1
					then Color3.fromRGB(236, 208, 172)
					elseif index == 0 then Color3.fromRGB(130, 166, 108)
					else Color3.fromRGB(178, 146, 206)
				makePart(
					"Produce",
					Vector3.new(0.42, 0.42, 0.42),
					base + Vector3.new(x + offset * 0.16, 3.64, -0.6 + offset * 0.12),
					color,
					Enum.Material.SmoothPlastic,
					model,
					false,
					Enum.PartType.Ball
				)
			end
		end
	end

	-- A small warm lantern hooked to the right awning post.
	makePart("StallLanternHook", Vector3.new(0.08, 0.5, 0.08), base + Vector3.new(4.1, 5.8, -1.15), CHARCOAL, Enum.Material.Metal, model, false)
	makePart("StallLantern", Vector3.new(0.5, 0.65, 0.5), base + Vector3.new(4.1, 5.28, -1.15), Color3.fromRGB(246, 214, 138), Enum.Material.Neon, model, false)
	makePart("StallLanternCap", Vector3.new(0.7, 0.14, 0.7), base + Vector3.new(4.1, 5.65, -1.15), CHARCOAL, Enum.Material.Metal, model, false)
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
			Vector3.new(0.35, 9.4, 0.35),
			base + Vector3.new(x, 4.7, 1.1),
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
	addStallDecor(model, base, spec)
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
		toast(player, "Visit the carpentry stand to craft furniture.", "info")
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

	-- Furniture is now crafted, not just bought: the Coin price is the bench
	-- fee and the piece also spends its CraftCost materials (timber, fiber,
	-- resin, stone...) gathered from the forest. Every material is verified
	-- before anything is deducted, and any later failure refunds in full.
	local def = FurnitureConfig.get(itemId)
	local craftCost = if def then def.CraftCost else nil
	local costIds: { string } = {}
	if craftCost then
		for materialId in craftCost do
			table.insert(costIds, materialId)
		end
		table.sort(costIds)
		local missing: { string } = {}
		for _, materialId in costIds do
			local need = craftCost[materialId]
			local have = InventoryService.count(player, materialId)
			if have < need then
				local materialItem = ItemsConfig.get(materialId)
				local materialName = if materialItem then materialItem.DisplayName else materialId
				table.insert(missing, `{need - have} more {materialName}`)
			end
		end
		if #missing > 0 then
			toast(
				player,
				`Missing materials for {item.DisplayName}: need {table.concat(missing, ", ")}. Chop trees in the forest for timber and materials.`,
				"error"
			)
			return
		end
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

	local spentMaterials: { string } = {}
	local materialError = false
	if craftCost then
		for _, materialId in costIds do
			if InventoryService.remove(player, materialId, craftCost[materialId], false) then
				table.insert(spentMaterials, materialId)
			else
				materialError = true
				break
			end
		end
	end
	if materialError then
		if craftCost then
			for _, materialId in spentMaterials do
				InventoryService.add(player, materialId, craftCost[materialId], false)
			end
		end
		data.Coins += price
		syncCoins(player, data)
		InventoryService.sync(player)
		toast(player, "Crafting failed — nothing was spent. Please try again.", "error")
		return
	end

	if not InventoryService.add(player, itemId, 1, false) then
		if craftCost then
			for _, materialId in spentMaterials do
				InventoryService.add(player, materialId, craftCost[materialId], false)
			end
		end
		data.Coins += price
		syncCoins(player, data)
		InventoryService.sync(player)
		toast(player, "Could not add that furniture to your inventory.", "error")
		return
	end

	InventoryService.sync(player)
	toast(player, `Crafted {item.DisplayName} for {price} Coins.`, "success")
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

	if data.LockedItems[cropId] == true then
		toast(player, "Unlock this item first to sell it.", "info")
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
	local rootPos = playerRootPosition(player)
	local feedbackPos = if rootPos then rootPos + Vector3.new(0, 3, 0) else SELL_STAND_POSITION + Vector3.new(0, 4, 0)
	EconomyService.fireWorldFeedback(player, feedbackPos, "CoinClink", `+{total} Coins`, "#f2c75c")
	OnboardingService.markStep(player, "market_visit")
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

	local protectMaterials = data.Settings.ProtectUpgradeMaterials ~= false
	local lines: { SaleLine } = {}
	local protectedCount = 0
	for itemId, count in data.Inventory do
		local item = ItemsConfig.get(itemId)
		if item and isSellableItem(item) and item.SellPrice and count > 0 then
			local units = math.floor(count)
			local locked = data.LockedItems[itemId] == true
			local protectedMaterial = protectMaterials and EconomyService.isUpgradeMaterial(itemId)
			if locked or protectedMaterial then
				protectedCount += units
			else
				table.insert(lines, {
					ItemId = itemId,
					Count = units,
					UnitPrice = item.SellPrice,
				})
			end
		end
	end

	if #lines == 0 then
		if protectedCount > 0 then
			toast(
				player,
				"All sellable goods are locked or protected. Unlock them or turn off protection in the Selling Stand.",
				"info"
			)
		else
			toast(player, "Your satchel has nothing the stand wants.", "info")
		end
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
		if protectedCount > 0 then
			toast(
				player,
				"All sellable goods are locked or protected. Unlock them or turn off protection in the Selling Stand.",
				"info"
			)
		else
			toast(player, "Could not complete that sale.", "error")
		end
		return
	end

	data.Coins = math.min(1_000_000_000_000, data.Coins + total)
	InventoryService.sync(player)
	syncCoins(player, data)
	local message = `Sold {soldCount} items for {total} Coins`
	if protectedCount > 0 then
		message ..= ` ({protectedCount} protected items kept)`
	end
	toast(player, message .. ".", "success")
	local rootPos = playerRootPosition(player)
	local feedbackPos = if rootPos then rootPos + Vector3.new(0, 3, 0) else SELL_STAND_POSITION + Vector3.new(0, 4, 0)
	EconomyService.fireWorldFeedback(player, feedbackPos, "CoinClink", `+{total} Coins`, "#f2c75c")
	OnboardingService.markStep(player, "market_visit")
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
	-- The timber stand signboard already carries the vendor name and role.
	-- Showing a second floating nameplate puts text on top of that board.
	local staleNameplate = model:FindFirstChild("VendorNameplate", true)
	if staleNameplate then
		staleNameplate:Destroy()
	end
	model.Parent = Workspace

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
	if not (amount > 0) or amount == math.huge then
		return false
	end
	local delta = math.floor(amount)
	if not (delta > 0) then
		return false
	end
	data.Coins = math.min(1_000_000_000_000, data.Coins + delta)
	syncCoins(player, data)
	return true
end

function EconomyService.isUpgradeMaterial(itemId: string): boolean
	ensureUpgradeMaterials()
	return upgradeMaterials[itemId] == true
end

function EconomyService.isItemLocked(player: Player, itemId: string): boolean
	local data = DataService.getData(player)
	if not data then
		return false
	end
	return data.LockedItems[itemId] == true
end

-- Alias kept for callers that probe lock state by the shorter name.
function EconomyService.isLocked(player: Player, itemId: string): boolean
	return EconomyService.isItemLocked(player, itemId)
end

function EconomyService.syncLockedItems(player: Player)
	local data = DataService.getData(player)
	local copy: Types.LockedItems = {}
	if data then
		for itemId, locked in data.LockedItems do
			copy[itemId] = locked == true
		end
	end
	Net.fireClient(player, Net.Events.LockedItemsSync, copy)
end

-- Shared WorldFeedback sender so every service agrees on the payload shape
-- ({ Position, Kind, Label, ColorHex? }); the client renders/sounds it.
function EconomyService.fireWorldFeedback(
	player: Player,
	position: Vector3,
	kind: string,
	label: string,
	colorHex: string?
)
	local event: Types.FeedbackEvent = {
		Position = position,
		Kind = kind,
		Label = label,
		ColorHex = colorHex,
	}
	Net.fireClient(player, Net.Events.WorldFeedback, event)
end

local function onLockItem(player: Player, itemId: any)
	if typeof(itemId) ~= "string" then
		return
	end
	local item = ItemsConfig.get(itemId)
	if not item then
		return
	end
	local data = DataService.getData(player)
	if not data then
		return
	end
	if data.LockedItems[itemId] == true then
		data.LockedItems[itemId] = nil
		toast(player, `Unlocked {item.DisplayName}.`, "info")
	else
		data.LockedItems[itemId] = true
		toast(player, `Locked {item.DisplayName}.`, "info")
	end
	EconomyService.syncLockedItems(player)
end

function EconomyService.init()
	if initialised then
		return
	end
	initialised = true
	ensureUpgradeMaterials()

	ensureStand({
		Name = "SeedShopStand",
		Position = Vector3.new(stallX[1], 0, stallZ),
		Title = "SEED SHOP",
		Subtitle = "Seeds & Starts",
		VendorName = "Moss",
		ActionText = "Browse seeds",
		Panel = "Shop",
		Accent = SAGE,
	})

	ensureStand({
		Name = "SellStand",
		Position = Vector3.new(stallX[2], 0, stallZ),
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
		Position = Vector3.new(stallX[1], 0, stallZ + 3.8),
		FaceTowards = Vector3.new(stallX[1], 0, 0),
		Accent = SAGE,
	}
	local sellerSpec: VendorSpec = {
		ModelName = "SellStandClerk",
		AvatarUserId = SELLER_AVATAR_USER_ID,
		DisplayName = "Fern",
		Role = "Cove Seller",
		Position = Vector3.new(stallX[2], 0, stallZ + 3.8),
		FaceTowards = Vector3.new(stallX[2], 0, 0),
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

	Net.on(Net.Events.LockItem, onLockItem)
end

return EconomyService
