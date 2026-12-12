--!strict
-- The shared weather layer for sky skills.
--
-- The asteroid turns the sky red; the lightning barrage turns it deep blue.
-- Both use the same Lighting, cloud, atmosphere and colour-correction tweens,
-- so two skills can never fight over the same properties. Storms stack by
-- time: the newest one owns the look, and when it ends the sky falls back to
-- whatever storm is still running, or to the original lighting. Every change
-- uses a long sine-eased fade so the sky never snaps between states.

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

type Base = {
	Ambient: Color3,
	OutdoorAmbient: Color3,
	Brightness: number,
	ClockTime: number,
	FogColor: Color3,
	FogStart: number,
	FogEnd: number,
}

type Profile = {
	Lighting: Base,
	Clouds: { Color: Color3, Cover: number, Density: number },
	Atmosphere: { Color: Color3, Decay: Color3, Density: number, Glare: number, Haze: number },
	Correction: { Brightness: number, Contrast: number, Saturation: number, TintColor: Color3 },
	FlashTint: Color3,
}

type Source = { token: number, profile: Profile, expires: number }

local RED_STORM: Profile = {
	Lighting = {
		Ambient = Color3.fromRGB(108, 42, 32),
		OutdoorAmbient = Color3.fromRGB(128, 52, 40),
		Brightness = 1.3,
		ClockTime = 17.2,
		FogColor = Color3.fromRGB(118, 42, 32),
		FogStart = 140,
		FogEnd = 1400,
	},
	Clouds = {
		Color = Color3.fromRGB(58, 26, 24),
		Cover = 0.86,
		Density = 0.82,
	},
	Atmosphere = {
		Color = Color3.fromRGB(150, 42, 30),
		Decay = Color3.fromRGB(64, 16, 10),
		Density = 0.34,
		Glare = 0.15,
		Haze = 3.2,
	},
	Correction = {
		Brightness = 0.02,
		Contrast = 0.12,
		Saturation = -0.25,
		TintColor = Color3.fromRGB(255, 165, 145),
	},
	FlashTint = Color3.fromRGB(255, 128, 88),
}

-- Heavy blue-grey clouds over a cold, electric sky. The blue is kept dark so
-- the white bolts have something to tear through.
local BLUE_STORM: Profile = {
	Lighting = {
		Ambient = Color3.fromRGB(28, 42, 78),
		OutdoorAmbient = Color3.fromRGB(40, 60, 108),
		Brightness = 1.05,
		ClockTime = 16.6,
		FogColor = Color3.fromRGB(24, 38, 74),
		FogStart = 110,
		FogEnd = 1500,
	},
	Clouds = {
		Color = Color3.fromRGB(30, 42, 78),
		Cover = 0.95,
		Density = 0.92,
	},
	Atmosphere = {
		Color = Color3.fromRGB(64, 92, 164),
		Decay = Color3.fromRGB(16, 26, 54),
		Density = 0.4,
		Glare = 0.08,
		Haze = 4.2,
	},
	Correction = {
		Brightness = -0.02,
		Contrast = 0.16,
		Saturation = -0.12,
		TintColor = Color3.fromRGB(186, 208, 255),
	},
	FlashTint = Color3.fromRGB(190, 220, 255),
}

local PROFILES: { [string]: Profile } = {
	Asteroid = RED_STORM,
	Lightning = BLUE_STORM,
}

local STORM_ATMOSPHERE = "WeatherStormAtmosphere"
local STORM_CORRECTION = "WeatherStormCorrection"
local STORM_FLASH = "WeatherStormFlash"
local NEUTRAL = Color3.fromRGB(255, 255, 255)
-- Long, sine-eased fades: the sky should feel like weather moving in, not a
-- filter being switched on.
local SKY_FADE_IN = 2.4
local SKY_SWITCH = 2.0
local SKY_RESTORE = 6
local FLASH_FADE = 0.45

local StormSky = {}

local sources: { Source } = {}
local nextToken = 0
local generation = 0
local stormActive = false
local baseLighting: Base? = nil
local baseCloudColor = Color3.fromRGB(255, 255, 255)
local baseCloudCover = 0.28
local baseCloudDensity = 0.34
local stormAtmosphere: Atmosphere? = nil
local stormCorrection: ColorCorrectionEffect? = nil
local stormFlash: ColorCorrectionEffect? = nil
-- A restore is a long fade home. A new storm must cancel it, or the tail of
-- the fade would pull the sky back out from under the fresh storm.
local restoreTweens: { Tween } = {}

local function readBase(): Base
	return {
		Ambient = Lighting.Ambient,
		OutdoorAmbient = Lighting.OutdoorAmbient,
		Brightness = Lighting.Brightness,
		ClockTime = Lighting.ClockTime,
		FogColor = Lighting.FogColor,
		FogStart = Lighting.FogStart,
		FogEnd = Lighting.FogEnd,
	}
end

local function ensureClouds(): Clouds?
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if not terrain then
		return nil
	end
	local clouds = terrain:FindFirstChildOfClass("Clouds") :: Clouds?
	if not clouds then
		local created = Instance.new("Clouds")
		created.Parent = terrain
		clouds = created
	end
	return clouds
end

local function captureBaseClouds()
	local clouds = ensureClouds()
	if clouds then
		baseCloudColor = clouds.Color
		baseCloudCover = clouds.Cover
		baseCloudDensity = clouds.Density
	end
end

local function ensureStorm()
	if not stormAtmosphere or not stormAtmosphere.Parent then
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Name = STORM_ATMOSPHERE
		atmosphere.Color = NEUTRAL
		atmosphere.Decay = NEUTRAL
		atmosphere.Density = 0
		atmosphere.Glare = 0
		atmosphere.Haze = 0
		atmosphere.Parent = Lighting
		stormAtmosphere = atmosphere
	end
	if not stormCorrection or not stormCorrection.Parent then
		local correction = Instance.new("ColorCorrectionEffect")
		correction.Name = STORM_CORRECTION
		correction.Brightness = 0
		correction.Contrast = 0
		correction.Saturation = 0
		correction.TintColor = NEUTRAL
		correction.Parent = Lighting
		stormCorrection = correction
	end
	if not stormFlash or not stormFlash.Parent then
		local flash = Instance.new("ColorCorrectionEffect")
		flash.Name = STORM_FLASH
		flash.Brightness = 0
		flash.Contrast = 0
		flash.Saturation = 0
		flash.TintColor = NEUTRAL
		flash.Parent = Lighting
		stormFlash = flash
	end
end

local function clearStorm()
	if stormAtmosphere then
		stormAtmosphere:Destroy()
		stormAtmosphere = nil
	end
	if stormCorrection then
		stormCorrection:Destroy()
		stormCorrection = nil
	end
	if stormFlash then
		stormFlash:Destroy()
		stormFlash = nil
	end
end

local function fadeInfo(duration: number): TweenInfo
	return TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
end

local function applyProfile(profile: Profile, duration: number)
	local info = fadeInfo(duration)
	TweenService:Create(Lighting, info, profile.Lighting):Play()
	local clouds = ensureClouds()
	if clouds then
		TweenService:Create(clouds, info, profile.Clouds):Play()
	end
	if stormAtmosphere then
		TweenService:Create(stormAtmosphere, info, profile.Atmosphere):Play()
	end
	if stormCorrection then
		TweenService:Create(stormCorrection, info, profile.Correction):Play()
	end
end

local function desiredProfile(): Profile?
	local now = os.clock()
	for index = #sources, 1, -1 do
		local source = sources[index]
		if source.expires > now then
			return source.profile
		end
	end
	return nil
end

local function cancelRestore()
	for _, tween in restoreTweens do
		tween:Cancel()
	end
	table.clear(restoreTweens)
end

local function trackRestore(tween: Tween)
	table.insert(restoreTweens, tween)
	tween:Play()
end

local function restoreBase(duration: number)
	cancelRestore()
	local restore = baseLighting or readBase()
	local token = generation
	local info = fadeInfo(duration)
	trackRestore(TweenService:Create(Lighting, info, restore))
	local clouds = ensureClouds()
	if clouds then
		trackRestore(TweenService:Create(clouds, info, {
			Color = baseCloudColor,
			Cover = baseCloudCover,
			Density = baseCloudDensity,
		}))
	end
	if stormAtmosphere then
		trackRestore(TweenService:Create(stormAtmosphere, info, {
			Color = NEUTRAL,
			Decay = NEUTRAL,
			Density = 0,
			Glare = 0,
			Haze = 0,
		}))
	end
	if stormCorrection then
		trackRestore(TweenService:Create(stormCorrection, info, {
			Brightness = 0,
			Contrast = 0,
			Saturation = 0,
			TintColor = NEUTRAL,
		}))
	end
	if stormFlash then
		trackRestore(TweenService:Create(stormFlash, info, {
			Brightness = 0,
			Contrast = 0,
			Saturation = 0,
			TintColor = NEUTRAL,
		}))
	end

	task.delay(duration + 0.1, function()
		if token ~= generation or not stormActive then
			return
		end
		if desiredProfile() ~= nil then
			return
		end
		clearStorm()
		stormActive = false
		baseLighting = nil
	end)
end

local function refresh(duration: number)
	local profile = desiredProfile()
	if profile then
		if not stormActive then
			stormActive = true
			baseLighting = readBase()
			captureBaseClouds()
		end
		-- A fresh storm owns the sky: drop any restore that is still fading.
		cancelRestore()
		ensureStorm()
		applyProfile(profile, duration)
	elseif stormActive then
		restoreBase(duration)
	end
end

local function start(name: string, duration: number)
	local profile = PROFILES[name]
	if not profile then
		return
	end
	generation += 1
	nextToken += 1
	local token = nextToken
	table.insert(sources, {
		token = token,
		profile = profile,
		expires = os.clock() + math.max(duration, 0.5),
	})

	-- Starting clear is a slow fade-in; changing between storms is a quicker
	-- crossfade so the newest skill still reads immediately.
	refresh(if stormActive then SKY_SWITCH else SKY_FADE_IN)

	task.delay(math.max(duration, 0.5), function()
		for index = #sources, 1, -1 do
			if sources[index].token == token then
				table.remove(sources, index)
				break
			end
		end
		if desiredProfile() then
			refresh(SKY_SWITCH)
		else
			refresh(SKY_RESTORE)
		end
	end)
end

-- The asteroid lands: one red-hot flash over the running storm.
function StormSky.impact()
	if not stormActive then
		return
	end
	ensureStorm()
	if stormFlash and stormFlash.Parent then
		stormFlash.Brightness = 0.22
		stormFlash.TintColor = RED_STORM.FlashTint
		TweenService:Create(
			stormFlash,
			TweenInfo.new(FLASH_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Brightness = 0, TintColor = NEUTRAL }
		):Play()
	end
end

-- A bolt connects: a short electric-white flash through the storm.
function StormSky.strike(strength: number?)
	if not stormActive then
		return
	end
	ensureStorm()
	if stormFlash and stormFlash.Parent then
		stormFlash.Brightness = if typeof(strength) == "number" then strength else 0.3
		stormFlash.TintColor = BLUE_STORM.FlashTint
		TweenService:Create(
			stormFlash,
			TweenInfo.new(FLASH_FADE * 0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Brightness = 0, TintColor = NEUTRAL }
		):Play()
	end
end

function StormSky.asteroid(duration: number)
	start("Asteroid", duration)
end

function StormSky.lightning(duration: number)
	start("Lightning", duration)
end

function StormSky.reset()
	sources = {}
	generation += 1
	if not stormActive then
		return
	end
	restoreBase(SKY_RESTORE)
end

return StormSky
