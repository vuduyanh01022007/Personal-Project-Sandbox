--!strict
-- Pure body math for the flight body. No Roblox services and no instances, so
-- it runs in the plain Luau test harness as well as at runtime.
--
-- Angles are anatomical and in degrees: flexion, abduction and twist. The
-- conversion to a joint's Transform axes and signs lives in toJointAngles.

local BodyMath = {}

-- Hermite smoothstep on 0..1.
function BodyMath.smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

function BodyMath.lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Clamps an angle to a range of motion given as { min, max }.
function BodyMath.clampRange(value: number, range: { number }): number
	return math.clamp(value, range[1], range[2])
end

-- Advances a damped spring toward a fixed target by dt using the exact
-- solution of x'' = -w^2 (x - target) - 2 zeta w x'. Exact means the result
-- does not depend on how dt is split into frames.
-- frequency is in Hz, damping is the damping ratio zeta.
function BodyMath.springStep(
	position: number,
	velocity: number,
	target: number,
	frequency: number,
	damping: number,
	dt: number
): (number, number)
	local omega = 2 * math.pi * frequency
	local offset = position - target

	if damping < 1 then
		local dampedOmega = omega * math.sqrt(1 - damping * damping)
		local decay = math.exp(-damping * omega * dt)
		local cosine = math.cos(dampedOmega * dt)
		local sine = math.sin(dampedOmega * dt)
		local newOffset = decay * (offset * cosine + (velocity + damping * omega * offset) / dampedOmega * sine)
		local newVelocity = decay
			* (velocity * cosine - (omega * omega * offset + damping * omega * velocity) / dampedOmega * sine)
		return target + newOffset, newVelocity
	elseif damping == 1 then
		local decay = math.exp(-omega * dt)
		local slope = velocity + omega * offset
		local newOffset = (offset + slope * dt) * decay
		local newVelocity = (velocity - omega * slope * dt) * decay
		return target + newOffset, newVelocity
	end

	local root = math.sqrt(damping * damping - 1)
	local fastRate = -omega * (damping + root)
	local slowRate = -omega * (damping - root)
	local fastWeight = (velocity - slowRate * offset) / (fastRate - slowRate)
	local slowWeight = offset - fastWeight
	local fastDecay = math.exp(fastRate * dt)
	local slowDecay = math.exp(slowRate * dt)
	local newOffset = slowWeight * slowDecay + fastWeight * fastDecay
	local newVelocity = slowWeight * slowRate * slowDecay + fastWeight * fastRate * fastDecay
	return target + newOffset, newVelocity
end

-- Speed during the launch ramp: a cubic ease-out from startSpeed to
-- targetSpeed over rampTime seconds. The body pushes hardest at the start.
function BodyMath.launchRamp(startSpeed: number, targetSpeed: number, elapsed: number, rampTime: number): number
	local progress = math.clamp(elapsed / rampTime, 0, 1)
	local eased = 1 - (1 - progress) ^ 3
	return startSpeed + (targetSpeed - startSpeed) * eased
end

-- True on the frame a value rises through threshold.
function BodyMath.crossed(previous: number, current: number, threshold: number): boolean
	return previous < threshold and current >= threshold
end

-- Knee flexion in degrees for a landing at impactSpeed studs/s downward. The
-- legs absorb more of a harder landing, within the knee's working range.
function BodyMath.landingKnee(impactSpeed: number, gain: number, minimum: number, maximum: number): number
	return math.clamp(impactSpeed * gain, minimum, maximum)
end

-- The X skill's body stages at elapsed seconds after the cast, each 0 to 1:
-- the wind-up coil (enter), the dash (dash) and the recovery (exit). The dash
-- starts at windUp and runs for dashTime. Enter fades out and dash fades in
-- over fade seconds, and the recovery rises the same way at the end of the
-- dash, then eases out over exitTime. The timeline is over at
-- windUp + dashTime + exitTime.
function BodyMath.realityStages(
	elapsed: number,
	windUp: number,
	dashTime: number,
	exitTime: number,
	fade: number
): (number, number, number)
	local blend = math.max(fade, 1e-3)
	local dashEnd = windUp + dashTime
	local enter = BodyMath.smooth(elapsed / math.max(windUp, 1e-3))
		* (1 - BodyMath.smooth((elapsed - windUp) / blend))
	local dash = BodyMath.smooth((elapsed - windUp) / blend)
		* (1 - BodyMath.smooth((elapsed - dashEnd) / blend))
	local exit = BodyMath.smooth((elapsed - dashEnd) / blend)
		* (1 - BodyMath.smooth((elapsed - dashEnd) / math.max(exitTime, 1e-3)))
	return enter, dash, exit
end

-- Transform axis signs for each joint, derived from the R15 and R6 joint
-- frames. R15 flexes about X, abducts about Z and twists about Y. R6 limbs
-- swing about their motor's Z axis, mirrored left to right, and are driven
-- for flexion only.
--
-- flex: +1 when positive flexion is a positive X rotation.
-- side: +1 for the right side and centre joints, -1 for the left side.
type JointAxes = { flex: number, side: number, r6: boolean? }

local AXES: { [string]: JointAxes } = {
	Neck = { flex = -1, side = 1 },
	Waist = { flex = -1, side = 1 },
	RightShoulder = { flex = 1, side = 1 },
	LeftShoulder = { flex = 1, side = -1 },
	RightElbow = { flex = 1, side = 1 },
	LeftElbow = { flex = 1, side = -1 },
	RightWrist = { flex = 1, side = 1 },
	LeftWrist = { flex = 1, side = -1 },
	RightHip = { flex = 1, side = 1 },
	LeftHip = { flex = 1, side = -1 },
	RightKnee = { flex = -1, side = 1 },
	LeftKnee = { flex = -1, side = -1 },
	-- Ankle "flexion" here is plantar flexion (toes pointing down).
	RightAnkle = { flex = -1, side = 1 },
	LeftAnkle = { flex = -1, side = -1 },
	["Right Shoulder"] = { flex = -1, side = 1, r6 = true },
	["Left Shoulder"] = { flex = 1, side = -1, r6 = true },
	["Right Hip"] = { flex = -1, side = 1, r6 = true },
	["Left Hip"] = { flex = 1, side = -1, r6 = true },
}

function BodyMath.isDrivenJoint(jointName: string): boolean
	return AXES[jointName] ~= nil
end

-- Converts anatomical degrees to Transform rotations (radians) about X, Y, Z.
function BodyMath.toJointAngles(jointName: string, flex: number, abduct: number, twist: number): (number, number, number)
	local axes = AXES[jointName]
	if not axes then
		return 0, 0, 0
	end
	if axes.r6 then
		return 0, 0, math.rad(flex * axes.flex)
	end
	return math.rad(flex * axes.flex), math.rad(twist), math.rad(abduct * axes.side)
end

return BodyMath
