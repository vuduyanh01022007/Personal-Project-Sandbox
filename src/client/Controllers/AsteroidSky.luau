--!strict
-- The sky turns dark red and heavy with clouds when an asteroid is called.
--
-- This is a client presentation layer only. The server broadcasts
-- AsteroidIncoming and AsteroidImpact; every client runs its own storm, so the
-- lighting never has to replicate and each player sees it at their own camera
-- distance. Repeated calls extend the current storm instead of stacking tweens.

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

local STORM = {
	Ambient = Color3.fromRGB(108, 42, 32),
	OutdoorAmbient = Color3.fromRGB(128, 52, 40),
	Brightness = 1.3,
	ClockTime = 17.2,
	FogColor = Color3.fromRGB(118, 42, 32),
	FogStart = 140,
	FogEnd = 1400,
} :: Base

local STORM_CLOUD = Color3.fromRGB(58, 26, 24)
local CLEAR_CLOUD = Color3.fromRGB(255, 255, 255)
local STORM_COVER = 0.86
local STORM_DENSITY = 0.82
local CLEAR_COVER = 0.28
local CLEAR_DENSITY = 0.34
local STORM_ATMOSPHERE = "AsteroidStormAtmosphere"
local STORM_CORRECTION = "AsteroidStormCorrection"

local AsteroidSky = {}

local active = 0
local generation = 0
local stormActive = false
local baseLighting: Base? = nil
local stormAtmosphere: Atmosphere? = nil
local stormCorrection: ColorCorrectionEffect? = nil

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

local function ensureStorm()
	if not stormAtmosphere or not stormAtmosphere.Parent then
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Name = STORM_ATMOSPHERE
		atmosphere.Color = Color3.fromRGB(150, 42, 30)
		atmosphere.Decay = Color3.fromRGB(64, 16, 10)
		atmosphere.Density = 0.34
		atmosphere.Glare = 0.15
		atmosphere.Haze = 3.2
		atmosphere.Parent = Lighting
		stormAtmosphere = atmosphere
	end
	if not stormCorrection or not stormCorrection.Parent then
		local correction = Instance.new("ColorCorrectionEffect")
		correction.Name = STORM_CORRECTION
		correction.Brightness = 0.02
		correction.Contrast = 0.12
		correction.Saturation = -0.25
		correction.TintColor = Color3.fromRGB(255, 165, 145)
		correction.Parent = Lighting
		stormCorrection = correction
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
end

local function baseTweenInfo(duration: number): TweenInfo
	return TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
end

function AsteroidSky.warn(duration: number)
	active += 1
	generation += 1
	local token = generation
	if not stormActive then
		stormActive = true
		baseLighting = readBase()
	end
	ensureStorm()

	local clouds = ensureClouds()
	local cloudColor = if clouds then clouds.Color else CLEAR_CLOUD
	local cloudCover = if clouds then clouds.Cover else CLEAR_COVER
	local cloudDensity = if clouds then clouds.Density else CLEAR_DENSITY
	if clouds then
		TweenService:Create(clouds, baseTweenInfo(0.6), {
			Color = STORM_CLOUD,
			Cover = STORM_COVER,
			Density = STORM_DENSITY,
		}):Play()
	end

	TweenService:Create(Lighting, baseTweenInfo(0.7), STORM):Play()

	local restore: Base = baseLighting or STORM
	-- After the rock has fallen and the storm has lingered, restore the sky.
	task.delay(math.max(duration, 0.5), function()
		active -= 1
		if active > 0 or token ~= generation then
			return
		end
		TweenService:Create(Lighting, baseTweenInfo(1.6), restore):Play()
		if clouds and clouds.Parent then
			TweenService:Create(clouds, baseTweenInfo(1.6), {
				Color = cloudColor,
				Cover = cloudCover,
				Density = cloudDensity,
			}):Play()
		end
		task.delay(1.7, function()
			if token ~= generation then
				return
			end
			clearStorm()
			stormActive = false
			baseLighting = nil
		end)
	end)
end

-- The frame the rock lands: one red-hot flash to sell the hit.
function AsteroidSky.impact()
	if stormCorrection and stormCorrection.Parent then
		stormCorrection.Brightness = 0.22
		stormCorrection.TintColor = Color3.fromRGB(255, 128, 88)
	end
end

function AsteroidSky.reset()
	local restore: Base = baseLighting or readBase()
	active = 0
	generation += 1
	stormActive = false
	baseLighting = nil
	clearStorm()
	TweenService:Create(Lighting, baseTweenInfo(1.2), restore):Play()
end

return AsteroidSky
