--!strict
-- Shoreline life: gentle ocean swell plus breakers that run up the sand and
-- fade into the swash line. Purely visual; the server owns the water parts and
-- the FishingZone tags.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SettingsController = require(script.Parent.SettingsController)

local ShoreWavesController = {}

type WaveState = {
	Part: BasePart,
	Base: CFrame,
	Phase: number,
	Speed: number,
	Travel: number,
}

type WaterState = { Part: BasePart, Base: CFrame, Index: number }
local waterParts: { WaterState } = {}
local breakers: { WaveState } = {}
type RippleState = { Part: BasePart, Base: CFrame, Phase: number, Speed: number, Travel: number }
local ripples: { RippleState } = {}
local foam: BasePart? = nil
local foamBase: CFrame? = nil
local foamBaseTransparency = 0.55
local wavesEnabled = true
local started = false

local function hideDecorative()
	if foam then
		foam.Transparency = 1
	end
	for _, wave in breakers do
		wave.Part.Transparency = 1
	end
	for _, ripple in ripples do
		ripple.Part.Transparency = 1
	end
end

-- Keep the shoreline readable while waves are off: water stays where the map
-- put it, and only the animated foam, breakers, and ripples disappear.
local function settleWater()
	for _, water in waterParts do
		water.Part.CFrame = water.Base
		water.Part.Transparency = 0.3
	end
	if foam and foamBase then
		foam.CFrame = foamBase
	end
	hideDecorative()
end

local function collect()
	waterParts = {}
	breakers = {}
	ripples = {}
	foam = nil
	foamBase = nil

	for index, part in CollectionService:GetTagged("FishingZone") do
		if
			part:IsA("BasePart")
			and (part.Name:sub(1, 9) == "SeaWater" or part.Name == "CoastlineWater")
		then
			table.insert(waterParts, { Part = part, Base = part.CFrame, Index = index })
		end
	end

	local zones = Workspace:FindFirstChild("ExplorationZones")
	local coast = zones and zones:FindFirstChild("CoastalShore")
	if not coast then
		return
	end

	local shoreFoam = coast:FindFirstChild("ShoreFoam")
	if shoreFoam and shoreFoam:IsA("BasePart") then
		foam = shoreFoam
		foamBase = shoreFoam.CFrame
		local stored = shoreFoam:GetAttribute("WaveBaseTransparency")
		if typeof(stored) == "number" then
			foamBaseTransparency = stored
		end
	end

	for _, child in coast:GetChildren() do
		if child:IsA("BasePart") and child.Name == "ShoreWave" then
			local phase = child:GetAttribute("WavePhase")
			local speed = child:GetAttribute("WaveSpeed")
			local travel = child:GetAttribute("WaveTravel")
			table.insert(breakers, {
				Part = child,
				Base = child.CFrame,
				Phase = if typeof(phase) == "number" then phase else 0,
				Speed = if typeof(speed) == "number" then speed else 1,
				Travel = if typeof(travel) == "number" then travel else 10,
			})
		elseif child:IsA("BasePart") and child.Name == "SeaRipple" then
			local phase = child:GetAttribute("RipplePhase")
			local speed = child:GetAttribute("RippleSpeed")
			local travel = child:GetAttribute("RippleTravel")
			table.insert(ripples, {
				Part = child,
				Base = child.CFrame,
				Phase = if typeof(phase) == "number" then phase else 0,
				Speed = if typeof(speed) == "number" then speed else 1,
				Travel = if typeof(travel) == "number" then travel else 14,
			})
		end
	end

	-- A late collect() must not resurrect foam or breakers while the player has
	-- turned ocean waves off.
	if not wavesEnabled then
		settleWater()
	end
end

local function updateWater(clock: number)
	for _, water in waterParts do
		-- A tiny, slightly staggered bob reads as open-water swell without
		-- opening a seam between the shelf planes.
		local offset = math.sin(clock * 0.55 + water.Index * 0.7) * 0.055
		water.Part.CFrame = water.Base + Vector3.new(0, offset, 0)
		water.Part.Transparency = 0.3 + math.sin(clock * 0.4 + water.Index) * 0.012
	end

	if foam and foamBase then
		local cycle = (math.sin(clock * 0.72) + 1) * 0.5
		local advance = cycle * 2.6
		foam.CFrame = foamBase + Vector3.new(0, 0.02 * cycle, advance)
		foam.Transparency = foamBaseTransparency - cycle * 0.16
	end
end

local function updateBreakers(clock: number)
	for _, wave in breakers do
		local progress = (clock * 0.22 * wave.Speed + wave.Phase) % 1
		local travel = progress * wave.Travel
		local rise = math.sin(progress * math.pi) * 0.35
		wave.Part.CFrame = wave.Base + Vector3.new(0, rise, travel)

		-- Foam brightens as the crest reaches the shallows, then fades out.
		local fade = if progress < 0.15 then progress / 0.15 else math.clamp(1 - (progress - 0.15) / 0.7, 0, 1)
		wave.Part.Transparency = 0.74 - fade * 0.38
	end
end

local function updateRipples(clock: number)
	for _, ripple in ripples do
		local progress = (clock * 0.09 * ripple.Speed + ripple.Phase) % 1
		ripple.Part.CFrame = ripple.Base + Vector3.new(0, 0, progress * ripple.Travel)
		local fade = math.sin(progress * math.pi)
		ripple.Part.Transparency = 0.88 - fade * 0.16
	end
end

function ShoreWavesController.start()
	if started then
		return
	end
	started = true

	wavesEnabled = SettingsController.get("OceanWavesEnabled")
	SettingsController.onChanged("OceanWavesEnabled", function(enabled: boolean)
		wavesEnabled = enabled
		if not enabled then
			settleWater()
		end
		-- On re-enable the next Heartbeat frame restores positions and
		-- transparency from the update loop.
	end)

	task.spawn(function()
		local zones = Workspace:WaitForChild("ExplorationZones", 30)
		if not zones then
			warn("[SaltpineCove][ShoreWaves] exploration zones did not load; waves disabled")
			return
		end
		zones.ChildAdded:Connect(function(child)
			if child.Name == "CoastalShore" then
				task.wait(1)
				collect()
			end
		end)
		collect()

		-- The coast folder may exist before its children are built. Retry a
		-- few times so the breaker anchors are picked up even on a cold load.
		task.spawn(function()
			for _ = 1, 10 do
				if #breakers > 0 then
					break
				end
				task.wait(1)
				collect()
			end
		end)

		RunService.Heartbeat:Connect(function()
			if not wavesEnabled then
				return
			end
			if #waterParts == 0 and #breakers == 0 and #ripples == 0 then
				return
			end
			local clock = os.clock()
			updateWater(clock)
			updateBreakers(clock)
			updateRipples(clock)
		end)
	end)
end

return ShoreWavesController
