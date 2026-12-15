--!strict
-- Single source of truth for item counts. All mutations stay server-side and
-- are mirrored to the owning client as a full inventory snapshot.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))

local DataService = require(script.Parent.DataService)

local InventoryService = {}

-- Internal change signal so services (e.g. held-tool visuals) can react without
-- each system having to poll the inventory.
local changedEvent = Instance.new("BindableEvent")

function InventoryService.onChanged(callback: (Player) -> ()): RBXScriptConnection
	return changedEvent.Event:Connect(callback)
end

local function copyInventory(inventory: Types.Inventory): Types.Inventory
	local copy: Types.Inventory = {}
	for itemId, count in inventory do
		copy[itemId] = count
	end
	return copy
end

function InventoryService.copyInventory(inventory: Types.Inventory): Types.Inventory
	return copyInventory(inventory)
end

function InventoryService.getInventory(player: Player): Types.Inventory?
	local data = DataService.getData(player)
	if not data then
		return nil
	end
	return copyInventory(data.Inventory)
end

function InventoryService.count(player: Player, itemId: string): number
	local data = DataService.getData(player)
	if not data then
		return 0
	end
	return data.Inventory[itemId] or 0
end

function InventoryService.has(player: Player, itemId: string, quantity: number?): boolean
	local needed = math.max(1, math.floor(quantity or 1))
	return InventoryService.count(player, itemId) >= needed
end

function InventoryService.sync(player: Player)
	local data = DataService.getData(player)
	if not data then
		return
	end
	Net.fireClient(player, Net.Events.InventoryChanged, copyInventory(data.Inventory))
	changedEvent:Fire(player)
end

function InventoryService.add(player: Player, itemId: string, quantity: number, shouldSync: boolean?): boolean
	-- Positive-form guard rejects NaN, infinity, zero, and negatives in one test.
	if not (quantity > 0) or quantity == math.huge then
		return false
	end
	local amount = math.floor(quantity)
	if not (amount > 0) or not ItemsConfig.get(itemId) then
		return false
	end

	local data = DataService.getData(player)
	if not data then
		return false
	end

	data.Inventory[itemId] = (data.Inventory[itemId] or 0) + amount
	if shouldSync ~= false then
		InventoryService.sync(player)
	end
	return true
end

function InventoryService.remove(player: Player, itemId: string, quantity: number, shouldSync: boolean?): boolean
	if not (quantity > 0) or quantity == math.huge then
		return false
	end
	local amount = math.floor(quantity)
	if not (amount > 0) then
		return false
	end

	local data = DataService.getData(player)
	if not data then
		return false
	end

	local current = data.Inventory[itemId] or 0
	if current < amount then
		return false
	end

	local remaining = current - amount
	if remaining <= 0 then
		data.Inventory[itemId] = nil
	else
		data.Inventory[itemId] = remaining
	end

	if shouldSync ~= false then
		InventoryService.sync(player)
	end
	return true
end

return InventoryService
