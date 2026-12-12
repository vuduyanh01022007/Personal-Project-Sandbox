--!strict
-- X skill screen state: a true negative-colour pass over the world while the
-- body pinballs through the city. A single ColorCorrectionEffect with a
-- contrast of -2 inverts every colour; tweening it from 0 makes the switch in
-- and out read as a smooth tear instead of a hard cut.

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local RealityBreak = {}

local invert: ColorCorrectionEffect? = nil
local active = false
local baseBrightness = Lighting.Brightness

local function ensureEffect(): ColorCorrectionEffect
	if invert and invert.Parent then
		return invert
	end
	local effect = Instance.new("ColorCorrectionEffect")
	effect.Name = "RealityBreakInvert"
	effect.Contrast = 0
	effect.Saturation = 0
	effect.Brightness = 0
	effect.Enabled = false
	effect.Parent = Lighting
	invert = effect
	return effect
end

local function tweenEffect(effect: ColorCorrectionEffect, contrast: number, brightness: number, duration: number)
	local info = TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	TweenService:Create(effect, info, {
		Contrast = contrast,
		Brightness = brightness,
	}):Play()
end

function RealityBreak.start(duration: number)
	local effect = ensureEffect()
	if not active then
		baseBrightness = Lighting.Brightness
		active = true
	end
	effect.Enabled = true
	-- -2 inverts the whole image, including black and white. The sweep is
	-- timed with the expanding ring so the world flips as the circle passes.
	task.delay(0.06, function()
		tweenEffect(effect, -2, 0.05, 0.32)
	end)
	Lighting.Brightness = baseBrightness + 0.35
	task.delay(math.max(duration, 0.2), function()
		RealityBreak.stop()
	end)
end

function RealityBreak.stop()
	if not active then
		return
	end
	active = false
	local effect = ensureEffect()
	tweenEffect(effect, 0, 0, 0.5)
	Lighting.Brightness = baseBrightness
	task.delay(0.55, function()
		if not active and effect.Parent then
			effect.Enabled = false
		end
	end)
end

function RealityBreak.isActive(): boolean
	return active
end

return RealityBreak
