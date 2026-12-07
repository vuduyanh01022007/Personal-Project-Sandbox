--!strict
-- Pure flight math. No Roblox services and no instances, so this module can be
-- exercised in a plain Luau test harness as well as at runtime.
--
-- The model is a critically-damped approach: each frame the current value moves
-- a fraction of the remaining distance to the target, where the fraction is
-- derived from a response rate and the frame delta. That keeps behaviour stable
-- across frame rates and gives smooth acceleration without overshoot.

local FlightMath = {}

-- Fraction of the remaining gap to close this frame.
function FlightMath.smoothing(response: number, dt: number): number
	return 1 - math.exp(-response * dt)
end

function FlightMath.approach(current: number, target: number, response: number, dt: number): number
	return current + (target - current) * FlightMath.smoothing(response, dt)
end

-- Target speed for the current input state.
function FlightMath.targetSpeed(cruise: number, boost: number, boosting: boolean, moving: boolean): number
	if boosting then
		return boost
	end
	if moving then
		return cruise
	end
	return cruise * 0.18
end

-- Response rate depends on whether we are speeding up or slowing down.
function FlightMath.speedResponse(
	acceleration: number,
	boostAcceleration: number,
	brakeRate: number,
	boosting: boolean,
	currentSpeed: number,
	targetSpeed: number
): number
	if targetSpeed < currentSpeed then
		return brakeRate
	end
	if boosting then
		return boostAcceleration
	end
	return acceleration
end

function FlightMath.stepSpeed(
	currentSpeed: number,
	targetSpeed: number,
	acceleration: number,
	boostAcceleration: number,
	brakeRate: number,
	boosting: boolean,
	dt: number
): number
	local rate = FlightMath.speedResponse(acceleration, boostAcceleration, brakeRate, boosting, currentSpeed, targetSpeed)
	return FlightMath.approach(currentSpeed, targetSpeed, rate, dt)
end

-- Bank angle from lateral input. Negative so that pushing right banks right.
function FlightMath.targetRoll(lateral: number, maxRoll: number): number
	return -math.clamp(lateral, -1, 1) * maxRoll
end

-- Camera field of view for the current state.
function FlightMath.targetFov(groundFov: number, cruiseFov: number, boostFov: number, boosting: boolean, moving: boolean): number
	if boosting then
		return boostFov
	end
	if moving then
		return cruiseFov
	end
	return groundFov
end

-- Clamp a requested speed to the published envelope. Used by the server guard.
function FlightMath.clampSpeed(speed: number, cap: number): number
	if speed ~= speed then -- NaN guard
		return 0
	end
	return math.clamp(speed, 0, cap)
end

return FlightMath
