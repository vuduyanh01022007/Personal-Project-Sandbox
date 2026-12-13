--!strict
-- Phase 5 authoritative atmosphere. The server owns the clock, the blended
-- Lighting presets, the weather schedule, and the "is it raining?" answer used
-- by FarmingService. Clients render rain particles, thunder flashes, and
-- ambience from the replicated state; they never decide the weather.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local AtmosphereConfig = require(Config:WaitForChild("AtmosphereConfig"))

local EnvironmentService = require(script.Parent.EnvironmentService)
local DataService = require(script.Parent.DataService)

type WeatherRuntime = {
	Kind: Types.WeatherKind,
	StartedAt: number,
	EndsAt: number,
	Intensity: number,
}

local AtmosphereService = {}

local startedAt = os.clock()
local lastBroadcast = 0
local lastLampsOn: boolean? = nil
local lastLampScale = 1
local lastPhase: string? = nil
local initialised = false
local rng = Random.new(os.time() + math.floor(os.clock() * 1000))

local weatherRuntime: WeatherRuntime = {
	Kind = "Clear",
	StartedAt = os.time(),
	EndsAt = os.time() + 180,
	Intensity = 0,
}

local grade: ColorCorrectionEffect? = nil
local atmosphere: Atmosphere? = nil
local clouds: Clouds? = nil

local function currentClock(): number
	local elapsed = os.clock() - startedAt
	local clock = (AtmosphereConfig.StartClock + elapsed / AtmosphereConfig.DayLengthSeconds * 24) % 24
	return clock
end

local function ensureLightingEffects()
	local existingGrade = Lighting:FindFirstChild("SaltpineGrade")
	if existingGrade and existingGrade:IsA("ColorCorrectionEffect") then
		grade = existingGrade
	else
		if existingGrade then
			existingGrade:Destroy()
		end
		local created = Instance.new("ColorCorrectionEffect")
		created.Name = "SaltpineGrade"
		created.Enabled = true
		created.Parent = Lighting
		grade = created
	end

	local existingAtmosphere = Lighting:FindFirstChild("SaltpineAtmosphere")
	if existingAtmosphere and existingAtmosphere:IsA("Atmosphere") then
		atmosphere = existingAtmosphere
	else
		if existingAtmosphere then
			existingAtmosphere:Destroy()
		end
		local created = Instance.new("Atmosphere")
		created.Name = "SaltpineAtmosphere"
		created.Density = 0.28
		created.Offset = 0.1
		created.Color = Color3.fromRGB(199, 210, 214)
		created.Decay = Color3.fromRGB(106, 112, 125)
		created.Glare = 0.16
		created.Haze = 1.4
		created.Parent = Lighting
		atmosphere = created
	end

	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	local existingClouds = if terrain then terrain:FindFirstChild("SaltpineClouds") else nil
	if not existingClouds then
		existingClouds = Lighting:FindFirstChild("SaltpineClouds")
	end
	if existingClouds and existingClouds:IsA("Clouds") then
		if existingClouds.Parent ~= terrain and terrain then
			existingClouds.Parent = terrain
		end
		existingClouds.Enabled = true
		clouds = existingClouds
	else
		if existingClouds then
			existingClouds:Destroy()
		end
		local createdClouds = Instance.new("Clouds")
		createdClouds.Name = "SaltpineClouds"
		createdClouds.Enabled = true
		createdClouds.Cover = 0.12
		createdClouds.Density = 0.12
		createdClouds.Color = Color3.fromRGB(255, 255, 255)
		createdClouds.Parent = terrain or Workspace
		clouds = createdClouds
	end
end

-- Lighting and post effects are client-owned so weather can blend smoothly.
-- The server only publishes clock/weather state and switches the lamp registry;
-- writing Lighting here would replicate over the client's fade and cause snaps.
local function applyLighting(_clock: number) end

function AtmosphereService.getState(): Types.AtmosphereState
	local clock = currentClock()
	local preset = AtmosphereConfig.samplePreset(clock)
	local weatherName = AtmosphereConfig.WeatherNames[weatherRuntime.Kind]
	return {
		Clock = clock,
		Phase = AtmosphereConfig.phaseAt(clock),
		PresetName = preset.Name,
		Weather = weatherRuntime.Kind,
		WeatherName = weatherName,
		Intensity = weatherRuntime.Intensity,
		WeatherStartedAt = weatherRuntime.StartedAt,
		WeatherEndsAt = weatherRuntime.EndsAt,
		NextWeatherAt = weatherRuntime.EndsAt,
		ServerTime = os.time(),
		DayLengthSeconds = AtmosphereConfig.DayLengthSeconds,
		IsNight = AtmosphereConfig.isNightAt(clock),
		IsRaining = AtmosphereService.isRaining(),
	}
end

function AtmosphereService.isRaining(): boolean
	return AtmosphereConfig.isRainKind(weatherRuntime.Kind)
end

function AtmosphereService.getRainIntensity(): number
	return if AtmosphereService.isRaining() then weatherRuntime.Intensity else 0
end

function AtmosphereService.getWeather(): Types.WeatherKind
	return weatherRuntime.Kind
end

local function broadcast()
	Net.fireAll(Net.Events.AtmosphereSync, AtmosphereService.getState())
end

local function syncPlayer(player: Player)
	Net.fireClient(player, Net.Events.AtmosphereSync, AtmosphereService.getState())
end

local function announceWeather(kind: Types.WeatherKind)
	local message: string? = nil
	local tone: Types.ToastTone = "info"
	if kind == "Rain" then
		message = "A soft rain drifts over the cove. Your crops are being watered."
		tone = "success"
	elseif kind == "Storm" then
		message = "A coastal storm rolls in. Rain is watering every growing crop."
		tone = "info"
	elseif kind == "Mist" then
		message = "Sea mist curls through the pines. A quiet afternoon."
	elseif kind == "Clear" then
		message = "The sky clears. Sunlight returns to the cove."
	end
	if message then
		Net.fireAll(Net.Events.Toast, message, tone)
	end
end

-- Trail, market, and pier lamps come on at night and stay on through rain, so
-- the cove remains readable when the sky greys over.
local function updateLamps(clock: number)
	local isNight = AtmosphereConfig.isNightAt(clock)
	local raining = AtmosphereConfig.isRainKind(weatherRuntime.Kind)
	local active = AtmosphereConfig.lampsActiveAt(clock, weatherRuntime.Kind)
	-- Full strength at night; a softer daytime glow during rain so the plaza
	-- does not wash out under overlapping warm point lights.
	local scale = if isNight then 1 elseif raining then 0.38 else 1
	if lastLampsOn == active and lastLampScale == scale then
		return
	end
	lastLampsOn = active
	lastLampScale = scale
	EnvironmentService.setLampsActive(active, scale)
end

local function chooseWeather(first: boolean)
	local preset = AtmosphereConfig.rollWeather(rng, if first then nil else weatherRuntime.Kind)
	local now = os.time()
	local duration = rng:NextInteger(preset.MinSeconds, preset.MaxSeconds)
	weatherRuntime = {
		Kind = preset.Name,
		StartedAt = now,
		EndsAt = now + duration,
		Intensity = preset.Intensity,
	}
	Net.fireAll(Net.Events.WeatherChanged, AtmosphereService.getState())
	if not first then
		announceWeather(preset.Name)
	end
	updateLamps(currentClock())
	applyLighting(currentClock())
end

local function clockLoop()
	ensureLightingEffects()
	local clock = currentClock()
	applyLighting(clock)
	updateLamps(clock)
	lastPhase = AtmosphereConfig.phaseAt(clock)
	broadcast()

	while true do
		task.wait(0.5)
		local nowClock = currentClock()
		applyLighting(nowClock)
		updateLamps(nowClock)

		local phase = AtmosphereConfig.phaseAt(nowClock)
		local shouldSync = phase ~= lastPhase or os.clock() - lastBroadcast >= AtmosphereConfig.SyncInterval
		if shouldSync then
			lastPhase = phase
			lastBroadcast = os.clock()
			broadcast()
		end
	end
end

local function weatherLoop()
	while true do
		task.wait(1)
		if os.time() >= weatherRuntime.EndsAt then
			chooseWeather(false)
		end
	end
end

function AtmosphereService.init()
	if initialised then
		return
	end
	initialised = true

	ensureLightingEffects()
	chooseWeather(true)

	Net.handleFunction(Net.Functions.GetAtmosphere, function(_player: Player): Types.AtmosphereState
		return AtmosphereService.getState()
	end)

	Players.PlayerAdded:Connect(function(player: Player)
		task.delay(2, function()
			if player:IsDescendantOf(Players) then
				syncPlayer(player)
			end
		end)
	end)

	DataService.onPlayerDataLoaded(function(player: Player)
		syncPlayer(player)
	end)
	DataService.forEachLoadedPlayer(function(player: Player)
		syncPlayer(player)
	end)

	task.spawn(clockLoop)
	task.spawn(weatherLoop)
	print("[SaltpineCove][Atmosphere] clock, five lighting presets, and four weather states ready")
end

return AtmosphereService
