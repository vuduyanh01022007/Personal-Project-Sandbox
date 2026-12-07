--!strict
-- Turns plot ProximityPrompts into server intents. The server remains the
-- authority on plot ownership, seed ownership, growth stage, and harvests.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))

local UIController = require(script.Parent.UIController)

local player = Players.LocalPlayer
local started = false
local InteractionController = {}

local function formatDuration(seconds: number): string
	local total = math.max(0, math.ceil(seconds))
	if total <= 0 then
		return "a moment"
	end
	if total < 60 then
		return `{total}s`
	end
	local minutes = math.floor(total / 60)
	local rest = total % 60
	if rest == 0 then
		return `{minutes}m`
	end
	return `{minutes}m {rest}s`
end

local function selectedItem(): Types.ItemDef?
	local selectedId = UIController.getSelectedItemId()
	if not selectedId then
		return nil
	end
	return ItemsConfig.get(selectedId)
end

local function handlePlotPrompt(prompt: ProximityPrompt)
	if UIController.isModalOpen() or UIController.isBuildMode() then
		return
	end

	local plotPart = prompt.Parent
	if not plotPart or not plotPart:IsA("BasePart") then
		return
	end

	-- Phase 3: forage nodes are collected through the server-authoritative
	-- ForageRequest remote. The server owns the rolled item and respawn timer.
	local nodeModel = plotPart.Parent
	if nodeModel and nodeModel:IsA("Model") and CollectionService:HasTag(nodeModel, "ForageNode") then
		if nodeModel:GetAttribute("Available") == false then
			return
		end
		local nodeId = nodeModel:GetAttribute("NodeId")
		if typeof(nodeId) == "string" and nodeId ~= "" then
			Net.fireServer(Net.Events.ForageRequest, nodeId)
		end
		return
	end

	if not CollectionService:HasTag(plotPart, "FarmPlot") then
		return
	end

	local plotId = plotPart:GetAttribute("PlotId")
	if typeof(plotId) ~= "string" or plotId == "" then
		return
	end

	local plot = UIController.getPlot(plotId)
	local item = selectedItem()

	if plot and plot.Stage == "Mature" then
		Net.fireServer(Net.Events.HarvestRequest, plotId)
		return
	end

	if not plot or plot.Stage == "Empty" then
		if item and item.Category == "Seed" then
			Net.fireServer(Net.Events.PlantRequest, plotId, item.Id)
		else
			UIController.toast("Select a seed in your satchel, then tend the plot.", "info")
		end
		return
	end

	if not plot.IsWatered then
		if item and item.ToolKind == "WateringCan" then
			Net.fireServer(Net.Events.WaterRequest, plotId, item.Id)
		else
			UIController.toast("Select your watering can to water this crop.", "info")
		end
		return
	end

	local remaining = if plot.MatureAt then math.max(0, plot.MatureAt - os.time()) else plot.RemainingSeconds
	UIController.toast(`Still growing — ready in about {formatDuration(math.ceil(remaining))}.`, "info")
end

function InteractionController.start()
	if started then
		return
	end
	started = true

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, triggeredBy: Player)
		if triggeredBy ~= player then
			return
		end
		handlePlotPrompt(prompt)
	end)
end

return InteractionController
