--!strict
-- Phase 5 atmosphere renderer. The server owns the clock and weather; this
-- controller only blends Lighting, rain particles, and ambience toward the
-- authoritative state. It never sends gameplay intents.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local AtmosphereConfig = require(Config:WaitForChild("AtmosphereConfig"))
local SettingsController = require(script.Parent.SettingsController)
local SoundController = require(script.Parent.SoundController)

local AtmosphereController = {}

local state: Types.AtmosphereState? = nil
local receivedAt = os.clock()
local started = false

local colorCorrection: ColorCorrectionEffect? = nil
local atmosphere: Atmosphere? = nil
local clouds: Clouds? = nil
local rainFolder: Folder? = nil
local rainDrops: { Part } = {}
local rainDropData: { { x: number, y: number, z: number, speed: number } } = {}
local rainSound: Sound? = nil
local windSound: Sound? = nil
local birdSound: Sound? = nil
local cricketSound: Sound? = nil
local thunderSound: Sound? = nil
local thunderCooldown = 8
local lightning = 0
local lightingElapsed = 0
local mistPart: BasePart? = nil
local mistEmitters: { ParticleEmitter } = {}
local mistStrength = 0
local mistLinger = 0
local lastWeatherName = ""
local soundEnabled = true
local weatherEffectsEnabled = true
local graphicsQuality: "High" | "Lite" = "High"
local windFolder: Folder? = nil
local windLeaves: { Part } = {}
local windLeafData: { { x: number, y: number, z: number, phase: number, speed: number, lift: number } } = {}
local WIND_LEAF_COUNT = 20
-- 0..1 outer-sea stormwall fog added by BoatController as the player's own
-- boat approaches OceanConfig.BoatLimit. Server state still owns weather.
local boatEdgeFog = 0

local RAIN_DROP_COUNT = 150
local RAIN_SPREAD = 95
local rainRandom = Random.new(os.time())

local function ensureEffects()
	local existingCorrection = Lighting:FindFirstChild("SaltpineGrade")
	if not existingCorrection or not existingCorrection:IsA("ColorCorrectionEffect") then
		existingCorrection = Lighting:FindFirstChild("SaltpineGrading")
	end
	if existingCorrection and existingCorrection:IsA("ColorCorrectionEffect") then
		colorCorrection = existingCorrection
	else
		local correction = Instance.new("ColorCorrectionEffect")
		correction.Name = "SaltpineGrading"
		correction.Brightness = 0
		correction.Contrast = 0
		correction.Saturation = 0
		correction.TintColor = Color3.fromRGB(255, 255, 255)
		correction.Parent = Lighting
		colorCorrection = correction
	end

	-- Legacy fog and Atmosphere are mutually exclusive: any Atmosphere object
	-- makes Lighting.FogStart/FogEnd inert. The weather presets are tuned for
	-- fog, so keep the view free of Atmosphere objects.
	for _, child in Lighting:GetChildren() do
		if child:IsA("Atmosphere") then
			child:Destroy()
		end
	end
	atmosphere = nil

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

local function makeSound(name: string, id: string, volume: number): Sound
	local group = SoundController.getGroup("Ambience")
	local existing = SoundService:FindFirstChild(name)
	if existing and existing:IsA("Sound") then
		existing.SoundId = id
		existing.Looped = true
		existing.Volume = volume
		existing.SoundGroup = group
		return existing
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = id
	sound.Looped = true
	sound.Volume = volume
	sound.SoundGroup = group
	sound.Parent = SoundService
	sound:Play()
	return sound
end

local function ensureRain()
	local existing = Workspace:FindFirstChild("SaltpineRain")
	if existing and existing:IsA("Folder") then
		rainFolder = existing
	else
		local folder = Instance.new("Folder")
		folder.Name = "SaltpineRain"
		folder.Parent = Workspace
		rainFolder = folder
	end

	rainDrops = {}
	rainDropData = {}
	for index = 1, RAIN_DROP_COUNT do
		local drop = Instance.new("Part")
		drop.Name = `Drop{index}`
		drop.Size = Vector3.new(0.1, 3.0, 0.1)
		drop.Color = Color3.fromRGB(208, 228, 242)
		drop.Material = Enum.Material.SmoothPlastic
		drop.Transparency = 1
		drop.Anchored = true
		drop.CanCollide = false
		drop.CanTouch = false
		drop.CanQuery = false
		drop.CastShadow = false
		drop.Parent = rainFolder
		rainDrops[index] = drop
		rainDropData[index] = {
			x = (rainRandom:NextNumber() - 0.5) * RAIN_SPREAD * 2,
			y = (rainRandom:NextNumber() - 0.5) * 55,
			z = (rainRandom:NextNumber() - 0.5) * RAIN_SPREAD * 2,
			speed = rainRandom:NextNumber(70, 105),
		}
	end
end

local function makeMistEmitter(parent: BasePart, name: string, near: boolean): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(Color3.fromRGB(206, 218, 220))
	emitter.LightEmission = 0
	emitter.LightInfluence = 1
	emitter.Size = if near
		then NumberSequence.new({
			NumberSequenceKeypoint.new(0, 6),
			NumberSequenceKeypoint.new(0.45, 14),
			NumberSequenceKeypoint.new(1, 20),
		})
		else NumberSequence.new({
			NumberSequenceKeypoint.new(0, 16),
			NumberSequenceKeypoint.new(0.5, 30),
			NumberSequenceKeypoint.new(1, 40),
		})
	emitter.Transparency = if near
		then NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.96),
			NumberSequenceKeypoint.new(0.5, 0.93),
			NumberSequenceKeypoint.new(1, 1),
		})
		else NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.985),
			NumberSequenceKeypoint.new(0.5, 0.97),
			NumberSequenceKeypoint.new(1, 1),
		})
	emitter.Lifetime = if near then NumberRange.new(4, 7) else NumberRange.new(7, 11)
	emitter.Rate = 0
	emitter.Speed = if near then NumberRange.new(0.4, 1.2) else NumberRange.new(0.15, 0.55)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-4, 4)
	emitter.Drag = 1.1
	emitter.Acceleration = Vector3.new(0, 0.08, 0)
	emitter.ZOffset = if near then 1 else 2
	emitter.Parent = parent
	return emitter
end

local function ensureMist()
	local existing = Workspace:FindFirstChild("SaltpineMist")
	if existing and existing:IsA("BasePart") then
		mistPart = existing
	else
		local part = Instance.new("Part")
		part.Name = "SaltpineMist"
		part.Size = Vector3.new(1, 1, 1)
		part.Transparency = 1
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Parent = Workspace
		mistPart = part
	end

	local part = mistPart :: BasePart
	mistEmitters = {}
	for _, name in { "MistNear", "MistFar" } do
		local found = part:FindFirstChild(name)
		local emitter: ParticleEmitter
		if found and found:IsA("ParticleEmitter") then
			emitter = found
		else
			emitter = makeMistEmitter(part, name, name == "MistNear")
		end
		table.insert(mistEmitters, emitter)
	end
end

local function updateMist(dt: number, weather: AtmosphereConfig.WeatherPreset, camera: Camera)
	local part = mistPart
	if not part then
		return
	end
	part.CFrame = camera.CFrame * CFrame.new(0, 0, -7)

	if not weatherEffectsEnabled then
		-- Stop emitting and let the existing puffs fade instead of popping.
		mistStrength += (0 - mistStrength) * (1 - math.exp(-dt * 2))
		for _, emitter in mistEmitters do
			emitter.Rate = 0
		end
		return
	end

	local name = weather.Name
	if lastWeatherName ~= "" and lastWeatherName ~= name then
		local wasRain = AtmosphereConfig.isRainKind(lastWeatherName)
		if wasRain and not AtmosphereConfig.isRainKind(name) then
			-- Let the last of the rain hang in the air for a few seconds.
			mistLinger = math.max(mistLinger, 0.5)
		end
	end
	lastWeatherName = name

	mistLinger = math.max(0, mistLinger - dt / 24)
	local target = 0
	if AtmosphereConfig.isRainKind(name) then
		target = math.clamp(0.35 + weather.Intensity * 0.4, 0, 1)
	elseif name == "Mist" then
		target = 0.38
	end
	target = math.max(target, mistLinger)
	mistStrength += (target - mistStrength) * (1 - math.exp(-dt * 0.85))

	for index, emitter in mistEmitters do
		local quality = if graphicsQuality == "Lite" then 0.5 else 1
		emitter.Rate = (if index == 1 then 5 else 2) * mistStrength * quality
	end
end

local function zoneFalloff(x: number, z: number, cx: number, cz: number, radius: number): number
	local dx = x - cx
	local dz = z - cz
	local distance = math.sqrt(dx * dx + dz * dz)
	return math.clamp(1 - distance / radius, 0, 1)
end

-- Cloudy weather pools thicker cloud/fog in specific regions: the mountain,
-- Heartwood Forest, and the coast, while the farm/market stay brighter.
local function localCloudAmount(position: Vector3): number
	local mountain = zoneFalloff(position.X, position.Z, -140, 0, 190)
	local forest = zoneFalloff(position.X, position.Z, 0, 500, 210)
	local coast = zoneFalloff(position.X, position.Z, 0, -170, 170)
	return math.clamp(math.max(mountain, forest, coast), 0, 1)
end

local function ensureWindLeaves()
	if windFolder and windFolder.Parent then
		return
	end
	local existing = Workspace:FindFirstChild("SaltpineWindLeaves")
	if existing and existing:IsA("Folder") then
		windFolder = existing
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "SaltpineWindLeaves"
	folder.Parent = Workspace
	windFolder = folder
	windLeaves = {}
	windLeafData = {}
	local colors = {
		Color3.fromRGB(136, 162, 92),
		Color3.fromRGB(176, 156, 84),
		Color3.fromRGB(196, 132, 82),
		Color3.fromRGB(112, 140, 86),
	}
	for index = 1, WIND_LEAF_COUNT do
		local leaf = Instance.new("Part")
		leaf.Name = `WindLeaf{index}`
		leaf.Size = Vector3.new(0.55, 0.08, 0.34)
		leaf.Color = colors[(index - 1) % #colors + 1]
		leaf.Material = Enum.Material.Grass
		leaf.Transparency = 1
		leaf.Anchored = true
		leaf.CanCollide = false
		leaf.CanTouch = false
		leaf.CanQuery = false
		leaf.CastShadow = false
		leaf.Parent = folder
		windLeaves[index] = leaf
		windLeafData[index] = {
			x = (rainRandom:NextNumber() - 0.5) * 70,
			y = rainRandom:NextNumber(1, 18),
			z = (rainRandom:NextNumber() - 0.5) * 70,
			phase = rainRandom:NextNumber() * math.pi * 2,
			speed = rainRandom:NextNumber(5, 10),
			lift = rainRandom:NextNumber(0, 1),
		}
	end
end

local function updateWind(dt: number, weather: AtmosphereConfig.WeatherPreset, camera: Camera)
	ensureWindLeaves()
	local cameraPosition = camera.CFrame.Position
	local active = weatherEffectsEnabled and weather.Name == "Windy"
		and localCloudAmount(cameraPosition) > 0.05
	if not active then
		for _, leaf in windLeaves do
			leaf.Transparency = 1
		end
		return
	end
	local qualityScale = if graphicsQuality == "Lite" then 0.5 else 1
	local activeCount = math.max(4, math.floor(#windLeaves * qualityScale))
	for index, leaf in windLeaves do
		local data = windLeafData[index]
		if index > activeCount then
			leaf.Transparency = 1
		else
			data.x += data.speed * dt
			data.y += math.sin(data.phase + os.clock() * 2.2) * dt * 1.4
			if data.x > 36 then
				data.x = -36
				data.z = (rainRandom:NextNumber() - 0.5) * 70
				data.y = rainRandom:NextNumber(1, 16)
			end
			leaf.Transparency = 0.15
			leaf.CFrame = CFrame.new(
				cameraPosition.X + data.x,
				cameraPosition.Y - 3 + data.y + math.sin(data.phase + os.clock() * 3) * 1.5 * data.lift,
				cameraPosition.Z + data.z
			) * CFrame.Angles(
				math.rad(25 + math.sin(data.phase + os.clock() * 4) * 20),
				math.rad(os.clock() * 80 + data.phase * 40),
				math.rad(20 + math.cos(data.phase + os.clock() * 3) * 18)
			)
		end
	end
end

local function updateRain(dt: number, weather: AtmosphereConfig.WeatherPreset, camera: Camera)
	if not weatherEffectsEnabled then
		for _, drop in rainDrops do
			drop.Transparency = 1
		end
		return
	end

	local active = math.clamp(math.floor(weather.RainParticlesPerSecond / 5), 0, RAIN_DROP_COUNT)
	if graphicsQuality == "Lite" then
		active = math.floor(active * 0.5)
	end
	local cameraPosition = camera.CFrame.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	if rainFolder then
		table.insert(ignore, rainFolder)
	end
	params.FilterDescendantsInstances = ignore

	-- One overhead ray from the camera tells us whether the player is under a
	-- roof. Indoors the streaks fade right out instead of falling through tents
	-- and cottages.
	local sheltered = false
	if active > 0 then
		local hit = Workspace:Raycast(cameraPosition, Vector3.new(0, 45, 0), params)
		sheltered = hit ~= nil
	end
	local targetAlpha = if active <= 0 then 1 else if sheltered then 1 else 0.32

	for index, drop in rainDrops do
		local data = rainDropData[index]
		if index > active then
			drop.Transparency = 1
		else
			drop.Transparency = targetAlpha
			data.y -= data.speed * dt
			data.x += dt * 7
			if data.y < -27 then
				data.y = 27 + rainRandom:NextNumber() * 10
				data.x = (rainRandom:NextNumber() - 0.5) * RAIN_SPREAD * 2
				data.z = (rainRandom:NextNumber() - 0.5) * RAIN_SPREAD * 2
			end
			drop.CFrame = CFrame.new(
				cameraPosition.X + data.x,
				cameraPosition.Y + data.y,
				cameraPosition.Z + data.z
			) * CFrame.Angles(0, 0, math.rad(8))
		end
	end
end

local function currentClock(): number
	local current = state
	if not current then
		return AtmosphereConfig.StartClock
	end
	local elapsed = os.clock() - receivedAt
	return (current.Clock + elapsed * (24 / AtmosphereConfig.DayLengthSeconds)) % 24
end

local function currentWeather(): AtmosphereConfig.WeatherPreset
	local current = state
	local kind = if current then current.Weather else "Clear"
	return AtmosphereConfig.getWeather(kind) or AtmosphereConfig.Weather[1]
end

local function lerp(current: number, target: number, alpha: number): number
	return current + (target - current) * alpha
end

local function scaleColor(color: Color3, scale: number): Color3
	return Color3.new(
		math.clamp(color.R * scale, 0, 1),
		math.clamp(color.G * scale, 0, 1),
		math.clamp(color.B * scale, 0, 1)
	)
end

local function smoothstep(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Rain dims the scene heavily at any hour. During daylight that reads as a
-- gloomy midnight, especially in the morning, so lift brightness and ambient
-- back toward the clear-sky preset while keeping the rain's fog and clouds.
local function rainDaylightLift(clock: number, weather: AtmosphereConfig.WeatherPreset): number
	if not AtmosphereConfig.isRainKind(weather.Name) then
		return 0
	end
	local dawn = smoothstep((clock - 5.2) / 2.2)
	local dusk = 1 - smoothstep((clock - 17.2) / 2.0)
	return dawn * dusk * 0.65
end

local function applyLighting(dt: number)
	local weather = currentWeather()
	local camera = Workspace.CurrentCamera
	local localCloud = 0
	if camera then
		updateRain(dt, weather, camera)
		updateMist(dt, weather, camera)
		updateWind(dt, weather, camera)
		if weather.Name == "Cloudy" then
			localCloud = localCloudAmount(camera.CFrame.Position)
		end
	end

	lightingElapsed += dt
	if lightingElapsed < 0.12 then
		return
	end
	dt = lightingElapsed
	lightingElapsed = 0

	local clock = currentClock()
	local preset = AtmosphereConfig.samplePreset(clock)
	local alpha = 1 - math.exp(-dt * 1.8)
	local rainLift = rainDaylightLift(clock, weather)

	local ambientScale = lerp(weather.AmbientMultiplier, 0.9, rainLift)
	local targetAmbient = scaleColor(preset.Ambient, ambientScale)
	local targetOutdoor = scaleColor(preset.OutdoorAmbient, ambientScale)
	local targetBrightness = lerp(
		preset.Brightness * weather.BrightnessMultiplier,
		preset.Brightness * 0.72,
		rainLift
	)
	local targetFogColor = preset.FogColor:Lerp(weather.FogColor, weather.FogBlend)
	local targetFogStart = preset.FogStart * weather.FogStartMultiplier
	local targetFogEnd = preset.FogEnd * weather.FogEndMultiplier
	if localCloud > 0 then
		-- Localized cloud banks: mountain, forest, and coast dim and thicken
		-- while the farm/market keep their lighter base under the same sky.
		local bankFogColor = Color3.fromRGB(176, 184, 188)
		targetFogColor = targetFogColor:Lerp(bankFogColor, localCloud * 0.7)
		targetFogStart *= 1 - localCloud * 0.55
		targetFogEnd *= 1 - localCloud * 0.5
		targetAmbient = targetAmbient:Lerp(scaleColor(preset.Ambient, 0.72), localCloud * 0.55)
		targetOutdoor = targetOutdoor:Lerp(scaleColor(preset.OutdoorAmbient, 0.74), localCloud * 0.55)
		targetBrightness *= 1 - localCloud * 0.22
	end

	if boatEdgeFog > 0.001 then
		-- Outer-sea fog wall: the cove's edge fades into pale sea-mist.
		local edgeFogColor = Color3.fromRGB(176, 192, 198)
		targetFogColor = targetFogColor:Lerp(edgeFogColor, boatEdgeFog * 0.85)
		targetFogStart *= 1 - boatEdgeFog * 0.62
		targetFogEnd *= 1 - boatEdgeFog * 0.72
	end

	Lighting.ClockTime = clock
	Lighting.Ambient = Lighting.Ambient:Lerp(targetAmbient, alpha)
	Lighting.OutdoorAmbient = Lighting.OutdoorAmbient:Lerp(targetOutdoor, alpha)
	Lighting.Brightness = lerp(Lighting.Brightness, targetBrightness, alpha)
	Lighting.FogColor = Lighting.FogColor:Lerp(targetFogColor, alpha)
	Lighting.FogStart = lerp(Lighting.FogStart, targetFogStart, alpha)
	Lighting.FogEnd = lerp(Lighting.FogEnd, targetFogEnd, alpha)
	Lighting.ExposureCompensation = lerp(
		Lighting.ExposureCompensation,
		-0.18 * weather.Intensity * (1 - rainLift * 0.85),
		alpha
	)
	Lighting.EnvironmentDiffuseScale = lerp(
		Lighting.EnvironmentDiffuseScale,
		preset.EnvironmentDiffuseScale,
		alpha
	)
	Lighting.EnvironmentSpecularScale = lerp(
		Lighting.EnvironmentSpecularScale,
		preset.EnvironmentSpecularScale,
		alpha
	)

	local correction = colorCorrection
	if correction then
		lightning = math.max(0, lightning - dt * 2.6)
		correction.TintColor = correction.TintColor:Lerp(preset.TintColor:Lerp(weather.FogColor, weather.Intensity * 0.2), alpha)
		correction.Brightness = lerp(
			correction.Brightness,
			-weather.Intensity * 0.12 * (1 - rainLift * 0.85),
			alpha
		) + lightning
		correction.Saturation = lerp(correction.Saturation, preset.Saturation - weather.Intensity * 0.3, alpha)
		correction.Contrast = lerp(correction.Contrast, preset.Contrast + weather.Intensity * 0.06, alpha)
	end

	local air = atmosphere
	if air then
		air.Density = lerp(
			air.Density,
			math.clamp(preset.AtmosphereDensity + weather.AtmosphereDensity, 0, 1),
			alpha
		)
		air.Haze = lerp(air.Haze, preset.Haze + weather.Haze, alpha)
		air.Glare = lerp(air.Glare, preset.Glare + weather.Glare, alpha)
		air.Color = air.Color:Lerp(targetFogColor, alpha * 0.5)
	end

	local cloudLayer = clouds
	if cloudLayer then
		cloudLayer.Cover = lerp(cloudLayer.Cover, math.clamp(weather.CloudCover + localCloud * 0.2, 0, 1), alpha)
		cloudLayer.Density = lerp(cloudLayer.Density, math.clamp(weather.CloudDensity + localCloud * 0.3, 0, 1), alpha)
		cloudLayer.Color = cloudLayer.Color:Lerp(weather.CloudColor, alpha)
	end
end

local function applyAmbience(dt: number)
	local clock = currentClock()
	local isNight = AtmosphereConfig.isNightAt(clock)
	local weather = currentWeather()
	local alpha = 1 - math.exp(-dt * 1.2)
	-- SoundEnabled scales every ambience target to silence; the weather mix
	-- itself keeps running so re-enabling fades back to the right levels.
	local scale = if soundEnabled then 1 else 0
	local birdTarget = if isNight then 0 else 0.045 * (1 - weather.Intensity * 0.85)
	local cricketTarget = if isNight and weather.Intensity < 0.5 then 0.05 else 0

	if rainSound then
		rainSound.Volume = lerp(rainSound.Volume, weather.RainSoundVolume * weather.Intensity * scale, alpha)
	end
	if windSound then
		windSound.Volume = lerp(windSound.Volume, (0.025 + weather.WindSoundVolume) * scale, alpha)
	end
	if birdSound then
		birdSound.Volume = lerp(birdSound.Volume, birdTarget * scale, alpha)
	end
	if cricketSound then
		cricketSound.Volume = lerp(cricketSound.Volume, cricketTarget * scale, alpha)
	end
end

local function flashLightning()
	lightning = 0.85
end

local function weatherTick(dt: number)
	local weather = currentWeather()
	if weather.ThunderChance <= 0 then
		thunderCooldown = 6
		return
	end
	thunderCooldown -= dt
	if thunderCooldown <= 0 then
		thunderCooldown = math.random(6, 18)
		if math.random() < weather.ThunderChance then
			flashLightning()
			if thunderSound and soundEnabled then
				thunderSound:Play()
			end
		end
	end
end

function AtmosphereController.getState(): Types.AtmosphereState?
	return state
end

function AtmosphereController.getClock(): number
	return currentClock()
end

function AtmosphereController.setBoatEdgeFog(strength: number)
	boatEdgeFog = math.clamp(strength, 0, 1)
end

function AtmosphereController.getBoatEdgeFog(): number
	return boatEdgeFog
end

function AtmosphereController.start()
	if started then
		return
	end
	started = true

	soundEnabled = SettingsController.get("SoundEnabled")
	weatherEffectsEnabled = SettingsController.get("WeatherEffectsEnabled")
	graphicsQuality = if SettingsController.getString("GraphicsQuality") == "Lite" then "Lite" else "High"

	ensureEffects()
	ensureRain()
	ensureMist()

	local audio = AtmosphereConfig.Audio
	rainSound = makeSound("WeatherRain", audio.Rain, 0)
	windSound = makeSound("WeatherWind", audio.Wind, if soundEnabled then 0.03 else 0)
	birdSound = makeSound("AmbientBirds", audio.DayBirds, 0)
	cricketSound = makeSound("AmbientCrickets", audio.NightCrickets, 0)
	thunderSound = makeSound("WeatherThunder", audio.Thunder, 0.32)
	local thunder = thunderSound :: Sound
	thunder.Looped = false
	thunder:Stop()

	SettingsController.onChanged("SoundEnabled", function(enabled: boolean)
		soundEnabled = enabled
		if enabled then
			return
		end
		for _, ambient in { rainSound, windSound, birdSound, cricketSound } do
			if ambient then
				ambient.Volume = 0
			end
		end
		if thunderSound then
			thunderSound:Stop()
		end
	end)

	SettingsController.onChanged("WeatherEffectsEnabled", function(enabled: boolean)
		weatherEffectsEnabled = enabled
	end)

	SettingsController.onChanged("GraphicsQuality", function(value: any)
		graphicsQuality = if value == "Lite" then "Lite" else "High"
	end)

	Net.on(Net.Events.AtmosphereSync, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		local nextState = payload :: Types.AtmosphereState
		state = nextState
		receivedAt = os.clock()
	end)

	Net.on(Net.Events.WeatherChanged, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		local nextState = payload :: Types.AtmosphereState
		state = nextState
		receivedAt = os.clock()
	end)

	task.spawn(function()
		local ok, initial = pcall(function()
			return Net.invokeServer(Net.Functions.GetAtmosphere)
		end)
		if ok and typeof(initial) == "table" and not state then
			state = initial :: Types.AtmosphereState
			receivedAt = os.clock()
		end
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		if not state then
			return
		end
		applyLighting(dt)
		applyAmbience(dt)
		weatherTick(dt)
	end)

	print("[SaltpineCove][Atmosphere] client lighting and weather renderer ready")
end

return AtmosphereController
