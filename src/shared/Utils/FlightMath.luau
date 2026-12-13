--!strict
-- Pure flight math. No Roblox services and no instances, so this module can be
-- exercised in a plain Luau test harness as well as at runtime.
--
-- The model is a critically-damped approach: each frame the current value moves
-- a fraction of the remaining distance to the target, where the fraction is
-- derived from a response rate and the frame delta. That keeps behaviour stable
-- across frame rates and gives smooth acceleration without overshoot.

local FlightMath = {}

-- The numbers the functions below read. FlightConfig has all of them.
export type Config = {
	StudsPerMph: number,
	CruiseSpeed: number,
	FastSpeed: number,
	Acceleration: number,
	BrakeRate: number,
	BoostDecayRate: number,
	BrakeMultiplier: number,
	ChargeDriftSpeed: number,
	GroundChargeDriftSpeed: number,
	NotchCharge: number,
	NotchSpeed: number,
	BoomSpeedOne: number,
	BoomSpeedTwo: number,
	BoomTwoEntrySpeed: number,
	DashRampTime: number,
	BoomRampTwo: number,
	BoomCrossing: number,
	Stage2Speed: number,
	Stage3Speed: number,
	StageBlend: number,
	LeanAtFast: number,
	LeanStageOne: number,
	LeanStageTwo: number,
	LeanStageThree: number,
}

export type Outcome = {
	-- The speed the release ramps up to.
	speed: number,
	-- Seconds the ramp takes.
	ramp: number,
	-- Which release this is: the 150 mph dash or the first or second boom.
	kind: "notch" | "boomOne" | "boomTwo",
	boom: boolean,
}

-- What a player is asking of the forward speed this frame.
export type SpeedInput = {
	forward: boolean,
	brake: boolean,
	charging: boolean,
	planted: boolean,
}

local function smoothstep(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Fraction of the remaining gap to close this frame.
function FlightMath.smoothing(response: number, dt: number): number
	return 1 - math.exp(-response * dt)
end

function FlightMath.approach(current: number, target: number, response: number, dt: number): number
	return current + (target - current) * FlightMath.smoothing(response, dt)
end

-- Response rate depends on whether we are speeding up or slowing down.
function FlightMath.speedResponse(acceleration: number, brakeRate: number, currentSpeed: number, targetSpeed: number): number
	if targetSpeed < currentSpeed then
		return brakeRate
	end
	return acceleration
end

function FlightMath.stepSpeed(
	currentSpeed: number,
	targetSpeed: number,
	acceleration: number,
	brakeRate: number,
	dt: number
): number
	local rate = FlightMath.speedResponse(acceleration, brakeRate, currentSpeed, targetSpeed)
	return FlightMath.approach(currentSpeed, targetSpeed, rate, dt)
end

function FlightMath.mph(speed: number, config: Config): number
	return speed / config.StudsPerMph
end

-- One frame of forward speed.
--   normal   Holding W accelerates to cruise and letting go brakes to a stop.
--            Charging in the air eases down to a slow drift, and a charge on
--            the ground holds the body still.
--   boosted  Above cruise the speed holds while W is held and decays slowly
--            without it, so a boom can be charged on top of a boom.
--   S        Multiplies any slowing and wins over W.
function FlightMath.stepForwardSpeed(speed: number, input: SpeedInput, config: Config, dt: number): number
	local brakeMultiplier = if input.brake then config.BrakeMultiplier else 1

	if speed > config.CruiseSpeed and not input.planted then
		if input.forward and not input.brake then
			return speed
		end
		local decayed = speed * math.exp(-config.BoostDecayRate * brakeMultiplier * dt)
		return math.max(decayed, config.CruiseSpeed)
	end

	local target = 0
	if input.planted and input.charging then
		target = config.GroundChargeDriftSpeed
	elseif input.charging then
		target = config.ChargeDriftSpeed
	elseif input.forward and not input.brake then
		target = config.CruiseSpeed
	end
	return FlightMath.stepSpeed(speed, target, config.Acceleration, config.BrakeRate * brakeMultiplier, dt)
end

-- What releasing the charge key does. charge runs 0 to 1, speed is the speed
-- at the moment of release.
--   Below FastSpeed, before the notch: nothing. From the notch up to a full
--   charge: a dash to NotchSpeed. A full charge with the boom ready: the first
--   boom.
--   From FastSpeed, anything short of a full charge, or a full charge while the
--   boom is cooling down: nothing. A full charge with the boom ready: the
--   first boom, or the second when already at BoomTwoEntrySpeed or more. Once
--   at the second boom's speed there is nothing left to boost.
function FlightMath.chargeOutcome(charge: number, speed: number, boomReady: boolean, config: Config): Outcome?
	local full = charge >= 1
	local boomOne: Outcome = { speed = config.BoomSpeedOne, ramp = config.DashRampTime, kind = "boomOne", boom = true }
	local boomTwo: Outcome = { speed = config.BoomSpeedTwo, ramp = config.BoomRampTwo, kind = "boomTwo", boom = true }

	if speed < config.FastSpeed then
		if charge < config.NotchCharge then
			return nil
		end
		if full and boomReady then
			return boomOne
		end
		return { speed = config.NotchSpeed, ramp = config.DashRampTime, kind = "notch", boom = false }
	end

	if not full or not boomReady then
		return nil
	end
	if speed >= config.BoomSpeedTwo * config.BoomCrossing then
		return nil
	end
	if speed >= config.BoomTwoEntrySpeed then
		return boomTwo
	end
	return boomOne
end

-- How far each arm stage is in, 0 to 1, for a speed. Arms go back from
-- FastSpeed and are fully back at cruise. The forward stages ease in over the
-- last StageBlend share below their speed.
function FlightMath.stageWeights(speed: number, config: Config): (number, number, number)
	local armsBack = smoothstep((speed - config.FastSpeed) / (config.CruiseSpeed - config.FastSpeed))
	local twoStart = config.Stage2Speed * (1 - config.StageBlend)
	local threeStart = config.Stage3Speed * (1 - config.StageBlend)
	local oneForward = smoothstep((speed - twoStart) / (config.Stage2Speed - twoStart))
	local bothForward = smoothstep((speed - threeStart) / (config.Stage3Speed - threeStart))
	return armsBack, oneForward, bothForward
end

-- Lean from upright in degrees for level flight at a speed.
function FlightMath.levelLean(speed: number, config: Config): number
	local armsBack, oneForward, bothForward = FlightMath.stageWeights(speed, config)
	local lean = config.LeanAtFast * smoothstep(speed / config.FastSpeed)
	lean += (config.LeanStageOne - lean) * armsBack
	lean += (config.LeanStageTwo - lean) * oneForward
	lean += (config.LeanStageThree - lean) * bothForward
	return lean
end

-- Reality break timing. The dash eases in, so each leg starts slow and
-- accelerates into the next corner. A leg's duration is stretched by the same
-- exponent so the top speed at arrival is still RealityBreakSpeed instead of
-- multiplying it.
function FlightMath.realitySegmentDuration(length: number, speed: number, ease: number): number
	local exponent = if ease > 0 then ease else 1
	if speed <= 0.001 then
		return 0
	end
	return math.max(length, 1) * exponent / speed
end

-- Progress along one leg, 0 to 1. Raising raw time to the exponent makes the
-- first part of the leg slow and the last part fast.
function FlightMath.realityProgress(raw: number, ease: number): number
	local exponent = if ease > 0 then ease else 1
	return math.clamp(raw, 0, 1) ^ exponent
end

-- Total dash time for a path, using the same per-leg timing as the client so
-- the server can land its hits when the body actually arrives.
function FlightMath.realityPathDuration(points: { Vector3 }, speed: number, ease: number): number
	local total = 0
	for index = 2, #points do
		local length = (points[index] - points[index - 1]).Magnitude
		total += FlightMath.realitySegmentDuration(length, speed, ease)
	end
	return total
end

-- Clamp a requested speed to the published envelope. Used by the server guard.
function FlightMath.clampSpeed(speed: number, cap: number): number
	if speed ~= speed then -- NaN guard
		return 0
	end
	return math.clamp(speed, 0, cap)
end

return FlightMath
