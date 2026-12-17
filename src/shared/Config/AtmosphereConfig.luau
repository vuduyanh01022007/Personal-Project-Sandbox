--!strict
-- Phase 5 atmosphere tuning. The server clock runs a 24-minute day; five
-- lighting presets are blended by clock time so dawn, morning, noon, golden
-- hour, and night all read clearly without hard cuts.
--
-- Weather is chosen by the server and replicated. The client only renders the
-- rain particles, thunder flash, and ambience; fog and grading are applied to
-- Lighting by AtmosphereService for every player.

local Types = require(script.Parent.Parent.Types)

export type LightingPreset = {
	Name: string,
	Anchor: number,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	Brightness: number,
	FogColor: Color3,
	FogStart: number,
	FogEnd: number,
	EnvironmentDiffuseScale: number,
	EnvironmentSpecularScale: number,
	TintColor: Color3,
	Saturation: number,
	Contrast: number,
	AtmosphereDensity: number,
	Haze: number,
	Glare: number,
}

export type WeatherPreset = {
	Name: Types.WeatherKind,
	DisplayName: string,
	Weight: number,
	MinSeconds: number,
	MaxSeconds: number,
	Intensity: number,
	FogColor: Color3,
	FogBlend: number,
	FogStartMultiplier: number,
	FogEndMultiplier: number,
	BrightnessMultiplier: number,
	AmbientMultiplier: number,
	AtmosphereDensity: number,
	Haze: number,
	Glare: number,
	RainParticlesPerSecond: number,
	RainSoundVolume: number,
	WindSoundVolume: number,
	ThunderChance: number,
	CloudCover: number,
	CloudDensity: number,
	CloudColor: Color3,
}

local presets: { LightingPreset } = {
	{
		Name = "Dawn",
		Anchor = 5,
		Ambient = Color3.fromRGB(104, 100, 116),
		OutdoorAmbient = Color3.fromRGB(146, 132, 142),
		Brightness = 1.7,
		FogColor = Color3.fromRGB(214, 184, 173),
		FogStart = 180,
		FogEnd = 780,
		EnvironmentDiffuseScale = 0.42,
		EnvironmentSpecularScale = 0.3,
		TintColor = Color3.fromRGB(255, 226, 214),
		Saturation = -0.04,
		Contrast = 0.03,
		AtmosphereDensity = 0.34,
		Haze = 2.2,
		Glare = 0.2,
	},
	{
		Name = "Morning",
		Anchor = 8.5,
		Ambient = Color3.fromRGB(116, 125, 137),
		OutdoorAmbient = Color3.fromRGB(154, 164, 176),
		Brightness = 2.5,
		FogColor = Color3.fromRGB(197, 211, 216),
		FogStart = 240,
		FogEnd = 1050,
		EnvironmentDiffuseScale = 0.48,
		EnvironmentSpecularScale = 0.34,
		TintColor = Color3.fromRGB(255, 249, 236),
		Saturation = 0.02,
		Contrast = 0.02,
		AtmosphereDensity = 0.28,
		Haze = 1.4,
		Glare = 0.16,
	},
	{
		Name = "Noon",
		Anchor = 12.5,
		Ambient = Color3.fromRGB(132, 141, 151),
		OutdoorAmbient = Color3.fromRGB(172, 181, 190),
		Brightness = 2.8,
		FogColor = Color3.fromRGB(205, 220, 228),
		FogStart = 280,
		FogEnd = 1200,
		EnvironmentDiffuseScale = 0.52,
		EnvironmentSpecularScale = 0.36,
		TintColor = Color3.fromRGB(255, 253, 246),
		Saturation = 0.04,
		Contrast = 0.01,
		AtmosphereDensity = 0.24,
		Haze = 1.0,
		Glare = 0.12,
	},
	{
		Name = "GoldenHour",
		Anchor = 17,
		Ambient = Color3.fromRGB(128, 112, 108),
		OutdoorAmbient = Color3.fromRGB(180, 150, 126),
		Brightness = 2.2,
		FogColor = Color3.fromRGB(228, 178, 138),
		FogStart = 220,
		FogEnd = 920,
		EnvironmentDiffuseScale = 0.46,
		EnvironmentSpecularScale = 0.32,
		TintColor = Color3.fromRGB(255, 216, 178),
		Saturation = 0.08,
		Contrast = 0.03,
		AtmosphereDensity = 0.3,
		Haze = 2.0,
		Glare = 0.3,
	},
	{
		Name = "Night",
		Anchor = 21.5,
		-- Raised from a near-pitch-black night so unlit mainland stays
		-- readable under moonlight; lamps still provide the warm pools.
		-- Weather multipliers still darken rain/storm well below this.
		Ambient = Color3.fromRGB(84, 94, 120),
		OutdoorAmbient = Color3.fromRGB(116, 132, 162),
		Brightness = 1.85,
		FogColor = Color3.fromRGB(60, 72, 98),
		FogStart = 150,
		FogEnd = 1000,
		EnvironmentDiffuseScale = 0.52,
		EnvironmentSpecularScale = 0.3,
		TintColor = Color3.fromRGB(178, 198, 236),
		Saturation = -0.1,
		Contrast = 0.05,
		AtmosphereDensity = 0.4,
		Haze = 1.8,
		Glare = 0.18,
	},
}

local weather: { WeatherPreset } = {
	{
		Name = "Clear",
		DisplayName = "Clear",
		Weight = 50,
		MinSeconds = 140,
		MaxSeconds = 260,
		Intensity = 0,
		FogColor = Color3.fromRGB(205, 220, 228),
		FogBlend = 0,
		FogStartMultiplier = 1,
		FogEndMultiplier = 1,
		BrightnessMultiplier = 1,
		AmbientMultiplier = 1,
		AtmosphereDensity = 0,
		Haze = 0,
		Glare = 0,
		RainParticlesPerSecond = 0,
		RainSoundVolume = 0,
		WindSoundVolume = 0.03,
		ThunderChance = 0,
		CloudCover = 0.1,
		CloudDensity = 0.1,
		CloudColor = Color3.fromRGB(255, 255, 255),
	},
	{
		Name = "Cloudy",
		DisplayName = "Drifting Clouds",
		Weight = 20,
		MinSeconds = 100,
		MaxSeconds = 190,
		Intensity = 0.32,
		FogColor = Color3.fromRGB(188, 198, 204),
		FogBlend = 0.34,
		FogStartMultiplier = 0.62,
		FogEndMultiplier = 0.72,
		BrightnessMultiplier = 0.86,
		AmbientMultiplier = 0.9,
		AtmosphereDensity = 0.14,
		Haze = 2.1,
		Glare = 0.05,
		RainParticlesPerSecond = 0,
		RainSoundVolume = 0,
		WindSoundVolume = 0.07,
		ThunderChance = 0,
		CloudCover = 0.68,
		CloudDensity = 0.42,
		CloudColor = Color3.fromRGB(222, 228, 232),
	},
	{
		Name = "Windy",
		DisplayName = "Breezy Coast",
		Weight = 14,
		MinSeconds = 100,
		MaxSeconds = 190,
		Intensity = 0.38,
		FogColor = Color3.fromRGB(196, 212, 218),
		FogBlend = 0.2,
		FogStartMultiplier = 0.82,
		FogEndMultiplier = 0.84,
		BrightnessMultiplier = 0.96,
		AmbientMultiplier = 0.95,
		AtmosphereDensity = 0.08,
		Haze = 1.2,
		Glare = 0.08,
		RainParticlesPerSecond = 0,
		RainSoundVolume = 0,
		WindSoundVolume = 0.34,
		ThunderChance = 0,
		CloudCover = 0.42,
		CloudDensity = 0.24,
		CloudColor = Color3.fromRGB(238, 240, 242),
	},
	{
		Name = "Mist",
		DisplayName = "Sea Mist",
		Weight = 8,
		MinSeconds = 90,
		MaxSeconds = 170,
		Intensity = 0.55,
		FogColor = Color3.fromRGB(203, 214, 214),
		FogBlend = 0.85,
		FogStartMultiplier = 0.18,
		FogEndMultiplier = 0.3,
		BrightnessMultiplier = 0.82,
		AmbientMultiplier = 1.02,
		AtmosphereDensity = 0.3,
		Haze = 4.0,
		Glare = 0.08,
		RainParticlesPerSecond = 0,
		RainSoundVolume = 0,
		WindSoundVolume = 0.08,
		ThunderChance = 0,
		CloudCover = 0.34,
		CloudDensity = 0.22,
		CloudColor = Color3.fromRGB(214, 220, 222),
	},
	{
		Name = "Rain",
		DisplayName = "Soft Rain",
		Weight = 6,
		MinSeconds = 100,
		MaxSeconds = 200,
		Intensity = 0.72,
		FogColor = Color3.fromRGB(138, 154, 163),
		FogBlend = 0.78,
		FogStartMultiplier = 0.14,
		FogEndMultiplier = 0.3,
		BrightnessMultiplier = 0.45,
		AmbientMultiplier = 0.62,
		AtmosphereDensity = 0.46,
		Haze = 4.6,
		Glare = 0.03,
		RainParticlesPerSecond = 320,
		RainSoundVolume = 0.24,
		WindSoundVolume = 0.1,
		ThunderChance = 0,
		CloudCover = 0.78,
		CloudDensity = 0.62,
		CloudColor = Color3.fromRGB(186, 195, 200),
	},
	{
		Name = "Storm",
		DisplayName = "Coastal Storm",
		Weight = 2,
		MinSeconds = 80,
		MaxSeconds = 150,
		Intensity = 1,
		FogColor = Color3.fromRGB(76, 90, 102),
		FogBlend = 0.99,
		FogStartMultiplier = 0.06,
		FogEndMultiplier = 0.14,
		BrightnessMultiplier = 0.22,
		AmbientMultiplier = 0.36,
		AtmosphereDensity = 0.82,
		Haze = 9.0,
		Glare = 0.005,
		RainParticlesPerSecond = 650,
		RainSoundVolume = 0.36,
		WindSoundVolume = 0.2,
		ThunderChance = 0.35,
		CloudCover = 1,
		CloudDensity = 0.86,
		CloudColor = Color3.fromRGB(148, 158, 168),
	},
}

local AtmosphereConfig = {}

AtmosphereConfig.DayLengthSeconds = 1440 -- 24 real minutes for a full day.
AtmosphereConfig.StartClock = 8
AtmosphereConfig.NightStart = 18.8
AtmosphereConfig.NightEnd = 5.6
AtmosphereConfig.WeatherTransitionSeconds = 8
AtmosphereConfig.RainAutoWaterInterval = 6
AtmosphereConfig.SyncInterval = 6

-- Exactly five blended Lighting presets.
AtmosphereConfig.Presets = presets
-- Six weather presets. Rain and storm are intentionally rare; cloudy and windy
-- are common dry states with localized effects on the mountain, forest, and coast.
AtmosphereConfig.Weather = weather

AtmosphereConfig.Audio = {
	DayBirds = "rbxassetid://9112781510",
	NightCrickets = "rbxassetid://138089070",
	Wind = "rbxassetid://687874741",
	Rain = "rbxassetid://9064263922",
	Thunder = "rbxassetid://131300621",
}

AtmosphereConfig.WeatherNames = {
	Clear = "Clear",
	Cloudy = "Drifting Clouds",
	Windy = "Breezy Coast",
	Mist = "Sea Mist",
	Rain = "Soft Rain",
	Storm = "Coastal Storm",
} :: { [Types.WeatherKind]: string }

-- Fog, rain, and storms darken the deep forest enough to require a lantern.
function AtmosphereConfig.isForestHazard(weatherKind: string, isNight: boolean): boolean
	return isNight or weatherKind == "Mist" or AtmosphereConfig.isRainKind(weatherKind)
end

local function lerpNumber(a: number, b: number, alpha: number): number
	return a + (b - a) * alpha
end

local function blend(a: LightingPreset, b: LightingPreset, alpha: number): LightingPreset
	return {
		Name = a.Name,
		Anchor = lerpNumber(a.Anchor, b.Anchor, alpha),
		Ambient = a.Ambient:Lerp(b.Ambient, alpha),
		OutdoorAmbient = a.OutdoorAmbient:Lerp(b.OutdoorAmbient, alpha),
		Brightness = lerpNumber(a.Brightness, b.Brightness, alpha),
		FogColor = a.FogColor:Lerp(b.FogColor, alpha),
		FogStart = lerpNumber(a.FogStart, b.FogStart, alpha),
		FogEnd = lerpNumber(a.FogEnd, b.FogEnd, alpha),
		EnvironmentDiffuseScale = lerpNumber(a.EnvironmentDiffuseScale, b.EnvironmentDiffuseScale, alpha),
		EnvironmentSpecularScale = lerpNumber(
			a.EnvironmentSpecularScale,
			b.EnvironmentSpecularScale,
			alpha
		),
		TintColor = a.TintColor:Lerp(b.TintColor, alpha),
		Saturation = lerpNumber(a.Saturation, b.Saturation, alpha),
		Contrast = lerpNumber(a.Contrast, b.Contrast, alpha),
		AtmosphereDensity = lerpNumber(a.AtmosphereDensity, b.AtmosphereDensity, alpha),
		Haze = lerpNumber(a.Haze, b.Haze, alpha),
		Glare = lerpNumber(a.Glare, b.Glare, alpha),
	}
end

-- Blend the two nearest presets for a clock value in [0, 24). The first and
-- last presets wrap across midnight so night eases back into dawn.
function AtmosphereConfig.samplePreset(clock: number): LightingPreset
	local wrapped = clock % 24
	local count = #presets
	for index = 1, count - 1 do
		local current = presets[index]
		local nextPreset = presets[index + 1]
		if wrapped >= current.Anchor and wrapped < nextPreset.Anchor then
			local span = nextPreset.Anchor - current.Anchor
			local alpha = if span <= 0 then 0 else (wrapped - current.Anchor) / span
			return blend(current, nextPreset, alpha)
		end
	end

	local first = presets[1]
	local last = presets[count]
	local span = 24 + first.Anchor - last.Anchor
	local relative = if wrapped >= last.Anchor then wrapped - last.Anchor else wrapped + 24 - last.Anchor
	local alpha = if span <= 0 then 0 else relative / span
	return blend(last, first, alpha)
end

function AtmosphereConfig.phaseAt(clock: number): Types.DayPhase
	local wrapped = clock % 24
	if wrapped >= 4.5 and wrapped < 7 then
		return "Dawn"
	elseif wrapped >= 7 and wrapped < 11 then
		return "Morning"
	elseif wrapped >= 11 and wrapped < 16 then
		return "Noon"
	elseif wrapped >= 16 and wrapped < 19 then
		return "GoldenHour"
	end
	return "Night"
end

function AtmosphereConfig.isNightAt(clock: number): boolean
	local wrapped = clock % 24
	return wrapped >= AtmosphereConfig.NightStart or wrapped < AtmosphereConfig.NightEnd
end

function AtmosphereConfig.isRainKind(kind: string): boolean
	return kind == "Rain" or kind == "Storm"
end

-- Lamps are useful whenever the world is genuinely dim: at night and in rain.
function AtmosphereConfig.lampsActiveAt(clock: number, weatherKind: string): boolean
	return AtmosphereConfig.isNightAt(clock) or AtmosphereConfig.isRainKind(weatherKind)
end

function AtmosphereConfig.getWeather(kind: string): WeatherPreset?
	for _, preset in weather do
		if preset.Name == kind then
			return preset
		end
	end
	return nil
end

function AtmosphereConfig.rollWeather(rng: Random, current: string?): WeatherPreset
	local total = 0
	for _, preset in weather do
		if preset.Name ~= current then
			total += preset.Weight
		end
	end

	local roll = rng:NextNumber() * total
	local lastChoice = weather[1]
	for _, preset in weather do
		if preset.Name ~= current then
			lastChoice = preset
			roll -= preset.Weight
			if roll <= 0 then
				return preset
			end
		end
	end
	return lastChoice
end

return AtmosphereConfig
