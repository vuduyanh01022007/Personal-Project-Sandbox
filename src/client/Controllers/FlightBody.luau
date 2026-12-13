--!strict
-- The flying body, driven by physics instead of animation clips.
--
-- Every driven joint has three anatomical channels (flex, abduct, twist), and
-- each channel follows its target through a damped spring. The target is a
-- blend of base poses (Hover, Fly, Charge) plus reactions to what the body is
-- actually going through:
--   * inertia: limbs lag opposite to the acceleration across them
--   * drag: at speed the knees straighten and the toes point
--   * turning: the head turns into the turn first, the hips trail
--   * tremor: muscles shake harder the further a charge is held
--   * buffet: the air shakes the limbs near the sound barrier
-- Heavier segments have softer springs, so the body moves with overlap and
-- follow-through instead of all at once.
--
-- Only joint rotations are written, so any avatar's proportions work. Joint
-- Transforms are written in PreSimulation, after the Animator, so the body owns
-- the pose while it is alive. The default Animate script stays enabled: it
-- keeps the rig valid between bodies, and its writes are overridden each frame
-- until the body is destroyed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BodyMath = require(Shared:WaitForChild("Utils"):WaitForChild("BodyMath"))
local BodyPoses = require(Shared:WaitForChild("Config"):WaitForChild("BodyPoses"))

local FlightBody = {}

export type State = "Hover" | "Fly" | "Charge" | "Dash"

export type Signals = {
	state: State,
	speed: number,
	accel: Vector3,
	yawRate: number,
	charge: number,
	mach: number,
	tilt: number,
	cruiseSpeed: number,
	-- Crash recoil weight, 0 to 1. Blends the Crash pose over the flight pose.
	crash: number,
	-- Planted takeoff crouch weight, 0 to 1. Blends the JumpCrouch pose.
	jumpCrouch: number,
	-- Jump takeoff weight, 0 to 1. Blends the tucked Jump pose.
	jump: number,
	-- Legs-out leap weight, 0 to 1. Blends the extended JumpExtend pose.
	jumpExtend: number,
	-- How far each arm stage is in, 0 to 1 (see FlightMath.stageWeights).
	armsBack: number,
	oneForward: number,
	bothForward: number,
	-- True for a charge that started on the ground.
	groundCharge: boolean,
}

-- The X skill's stages, each 0 to 1 (see BodyMath.realityStages). zigzag is
-- -1 or 1 for the side the dash is leaning to; the sway follows it through a
-- spring.
export type RealityWeights = {
	enter: number,
	dash: number,
	exit: number,
	zigzag: number,
}

export type Handle = {
	update: (Signals?) -> (),
	takeoff: () -> (),
	launch: (speed: number) -> (),
	land: (impactSpeed: number) -> (),
	-- Drives the X skill's wind-up, dash and recovery poses. Works with or
	-- without flight.
	reality: (weights: RealityWeights) -> (),
	-- Ends a grounded X body: it stops driving and destroys itself once the
	-- joints have settled back to standing.
	finish: () -> (),
	destroy: () -> (),
}

type Channel = { position: number, velocity: number }

type Joint = {
	-- Motor6D or AnimationConstraint. Both have Transform but share no typed
	-- base class that declares it.
	instance: any,
	name: string,
	kind: string,
	side: number,
	spring: { frequency: number, damping: number },
	range: { flex: { number }, abduct: { number }, twist: { number } },
	-- The pose this body rests at (Stand on the ground, Hover in flight).
	base: BodyPoses.Angles,
	flex: Channel,
	abduct: Channel,
	twist: Channel,
	seed: number,
}

local REST = { flex = 0, abduct = 0, twist = 0 }
local R = BodyPoses.Reaction

-- "RightShoulder" and "Left Shoulder" are both a "Shoulder".
local function jointKind(name: string): string
	local kind = string.gsub(name, "^Right ?", "")
	kind = string.gsub(kind, "^Left ?", "")
	return kind
end

local function poseAngles(pose: BodyPoses.Pose, name: string)
	return pose[name] or REST
end

local function signedLimit(value: number, limit: number): number
	return math.clamp(value, -limit, limit)
end

local function collectJoints(character: Model, startPose: BodyPoses.Pose): { Joint }
	local joints: { Joint } = {}
	for _, descendant in character:GetDescendants() do
		local isJoint = descendant:IsA("Motor6D") or descendant:IsA("AnimationConstraint")
		if not isJoint or not BodyMath.isDrivenJoint(descendant.Name) then
			continue
		end
		local name = descendant.Name
		local kind = jointKind(name)
		local hover = poseAngles(startPose, name)
		table.insert(joints, {
			instance = descendant,
			name = name,
			kind = kind,
			side = if string.find(name, "^Left") then -1 else 1,
			spring = BodyPoses.Springs[BodyPoses.Group[name]],
			range = BodyPoses.Range[kind],
			base = hover,
			flex = { position = hover.flex, velocity = 0 },
			abduct = { position = hover.abduct, velocity = 0 },
			twist = { position = hover.twist, velocity = 0 },
			seed = #joints * 7.31,
		})
	end
	return joints
end

-- A grounded body (the X skill on the ground) starts from standing instead of
-- the flight hover, so it does not pop into the pose.
function FlightBody.attach(character: Model, grounded: boolean?): Handle
	local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
	local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart
	local joints = collectJoints(character, if grounded then BodyPoses.Stand else BodyPoses.Hover)
	local baseHipHeight = humanoid.HipHeight

	-- The default Animate script stays enabled. Joint Transforms are written in
	-- PreSimulation, after the Animator, so the body still owns the pose while
	-- it is alive; when it is destroyed the default tracks are already running
	-- and take the rig back on the next frame. Disabling Animate was what left
	-- the avatar in its bind pose whenever a body was torn down.
	local animateScript = character:FindFirstChild("Animate")

	local signals: Signals? = nil
	local alive = true
	local clock = 0
	local landing = false
	local landTime = 0
	local landHold = R.LandHold
	local landingPose: BodyPoses.Pose = {}
	local connection: RBXScriptConnection
	local realityWeights: RealityWeights = { enter = 0, dash = 0, exit = 0, zigzag = 0 }
	local realityEngaged = false
	local releasing = false
	local releaseTime = 0
	local zigzag: Channel = { position = 0, velocity = 0 }

	-- The X skill's stages laid over whatever the body is doing: the wind-up
	-- coil, the streamlined dash, then the recovery. The dash sways the limbs
	-- from side to side with the zigzag spring, so each corner swings them
	-- instead of snapping.
	local function realityBlend(joint: Joint, flex: number, abduct: number, twist: number): (number, number, number)
		local enter = poseAngles(BodyPoses.RealityEnter, joint.name)
		local dash = poseAngles(BodyPoses.RealityDash, joint.name)
		local recover = poseAngles(BodyPoses.RealityExit, joint.name)
		local function blend(channel: string, base: number): number
			local value = BodyMath.lerp(base, (enter :: any)[channel], realityWeights.enter)
			value = BodyMath.lerp(value, (dash :: any)[channel], realityWeights.dash)
			return BodyMath.lerp(value, (recover :: any)[channel], realityWeights.exit)
		end

		local sway = zigzag.position * realityWeights.dash
		local kind = joint.kind
		local swayFlex, swayTwist = 0, 0
		if kind == "Waist" then
			swayTwist = R.RealityZigWaist * sway
		elseif kind == "Neck" then
			-- The head turns against the torso so the eyes stay on the path.
			swayTwist = -R.RealityZigNeck * sway
		elseif kind == "Shoulder" then
			-- The arm on the leaning side swings back, the other forward.
			swayFlex = -joint.side * R.RealityZigArm * sway
		elseif kind == "Hip" then
			-- The legs kick the other way from the arms.
			swayFlex = joint.side * R.RealityZigHip * sway
		end
		return blend("flex", flex) + swayFlex, blend("abduct", abduct), blend("twist", twist) + swayTwist
	end

	-- Target angles for one joint while flying.
	local function flightTarget(joint: Joint, current: Signals): (number, number, number)
		local cruise = current.cruiseSpeed
		local charging = current.state == "Charge"
		local coilWeight = if charging and current.groundCharge then BodyMath.smooth(current.charge) else 0
		-- A charge in the air keeps the body flying. It draws in quickly so
		-- even a short hold shows it. The arms only tighten behind the body
		-- once they are back, which is from 100 mph. Slower than that they
		-- stay folded across the chest.
		local airChargeShare = if charging and not current.groundCharge then BodyMath.smooth(current.charge / 0.3) else 0
		local airChargeWeight = airChargeShare * current.armsBack
		local backWeight = current.armsBack
		local hoverWeight = (1 - backWeight) * (1 - coilWeight) * (1 - BodyMath.smooth(current.speed / cruise))
		local dragWeight = BodyMath.smooth(current.speed / cruise) * (1 - coilWeight) * (1 - airChargeWeight)

		local hover = poseAngles(BodyPoses.Hover, joint.name)
		local fly = poseAngles(BodyPoses.Fly, joint.name)
		local reach = poseAngles(BodyPoses.Reach, joint.name)
		local airCharge = poseAngles(BodyPoses.AirCharge, joint.name)
		local coil = poseAngles(BodyPoses.Charge, joint.name)
		local crashPose = poseAngles(BodyPoses.Crash, joint.name)
		local crouchPose = poseAngles(BodyPoses.JumpCrouch, joint.name)
		local jumpPose = poseAngles(BodyPoses.Jump, joint.name)
		local leapPose = poseAngles(BodyPoses.JumpExtend, joint.name)
		-- A crash recoil overrides the flight pose so an impact never shows a
		-- half-blended animation. It fades out over CrashPoseDuration.
		local crashWeight = BodyMath.smooth(math.clamp(current.crash, 0, 1))
		-- The F takeoff crouch, legs-out leap and tuck, which fade out over
		-- TakeoffJumpCrouchDuration and TakeoffJumpPoseDuration.
		local crouchWeight = BodyMath.smooth(math.clamp(current.jumpCrouch, 0, 1)) * (1 - crashWeight)
		local jumpWeight = BodyMath.smooth(math.clamp(current.jump, 0, 1)) * (1 - crashWeight)
		local leapWeight = BodyMath.smooth(math.clamp(current.jumpExtend, 0, 1)) * (1 - crashWeight)

		-- Crossed arms to arms back, then the arms the boom stages throw
		-- forward (the right one first). A charge draws them back again.
		local reachWeight = if joint.side == 1 then current.oneForward else current.bothForward
		reachWeight *= 1 - airChargeWeight
		if joint.kind ~= "Shoulder" and joint.kind ~= "Elbow" then
			reachWeight = 0
		end

		local function blend(channel: string): number
			local value = BodyMath.lerp((hover :: any)[channel], (fly :: any)[channel], backWeight)
			value = BodyMath.lerp(value, (reach :: any)[channel], reachWeight)
			value = BodyMath.lerp(value, (airCharge :: any)[channel], airChargeWeight)
			value = BodyMath.lerp(value, (coil :: any)[channel], coilWeight)
			value = BodyMath.lerp(value, (crouchPose :: any)[channel], crouchWeight)
			value = BodyMath.lerp(value, (jumpPose :: any)[channel], jumpWeight)
			value = BodyMath.lerp(value, (leapPose :: any)[channel], leapWeight)
			return BodyMath.lerp(value, (crashPose :: any)[channel], crashWeight)
		end
		local flex = blend("flex")
		local abduct = blend("abduct")
		local twist = blend("twist")

		-- Acceleration in the body's own frame. Limbs lag opposite to it:
		-- forward acceleration (-Z) swings them back, sideways acceleration
		-- swings them the other way.
		local accel = rootPart.CFrame:VectorToObjectSpace(current.accel)
		local kind = joint.kind
		local flightShare = 1 - coilWeight
		-- Reactions settle out while the crash pose plays, so the recoil reads
		-- cleanly instead of fighting inertia from the sudden stop.
		local reactionScale = 1 - math.max(crashWeight, jumpWeight, leapWeight, crouchWeight)

		if kind == "Neck" then
			-- Lying along the path, the head must lift to keep the eyes on it.
			flex -= reactionScale * flightShare * math.min(R.NeckExtensionShare * current.tilt, R.NeckExtensionMax)
			flex += reactionScale * signedLimit(R.NeckInertia * accel.Z, R.NeckInertiaMax)
			twist += reactionScale * signedLimit(R.NeckTurn * current.yawRate, R.NeckTurnMax)
			flex -= reactionScale * 0.5 * R.Breath * math.sin(2 * math.pi * R.BreathFrequency * clock) * hoverWeight
		elseif kind == "Waist" then
			flex -= reactionScale * flightShare * math.min(R.WaistExtensionShare * current.tilt, R.WaistExtensionMax)
			twist += reactionScale * signedLimit(R.WaistTurn * current.yawRate, R.WaistTurnMax)
			flex += reactionScale * R.Breath * math.sin(2 * math.pi * R.BreathFrequency * clock) * hoverWeight
		elseif kind == "Shoulder" then
			flex += reactionScale * signedLimit(R.ShoulderInertia * accel.Z, R.ShoulderInertiaMax)
			abduct += reactionScale * signedLimit(-joint.side * R.LateralInertia * accel.X, R.LateralInertiaMax)
		elseif kind == "Hip" then
			flex += reactionScale * signedLimit(R.HipInertia * accel.Z, R.HipInertiaMax)
			abduct += reactionScale * signedLimit(-joint.side * R.LateralInertia * accel.X, R.LateralInertiaMax)
			twist += reactionScale * signedLimit(R.HipTurn * current.yawRate, R.HipTurnMax)
		elseif kind == "Knee" then
			flex *= 1 - reactionScale * R.DragKneeStraighten * dragWeight
		elseif kind == "Ankle" then
			flex += reactionScale * R.DragAnklePoint * dragWeight
		end

		-- Muscle tremor under a held charge.
		local tremorWeight = math.max(coilWeight, airChargeShare) * reactionScale
		if tremorWeight > 0 then
			local amplitude = (R.TremorBase + R.TremorCharge * current.charge * current.charge) * tremorWeight
			flex += amplitude * 2 * math.noise(clock * R.TremorFrequency, joint.seed, 0.5)
		end

		-- Transonic buffet on the limbs.
		local isLimb = kind == "Shoulder" or kind == "Elbow" or kind == "Hip" or kind == "Knee"
		if isLimb and current.mach > 0.5 then
			local boost = if current.mach >= 0.85 and current.mach <= 1.05 then R.BuffetTransonicBoost else 1
			local amplitude = reactionScale * R.Buffet * current.mach * current.mach * boost
			flex += amplitude * 2 * math.noise(clock * R.BuffetFrequency, joint.seed, 1.5)
		end

		return realityBlend(joint, flex, abduct, twist)
	end

	local function landingTarget(joint: Joint): (number, number, number)
		local pose = if landTime < landHold then landingPose else BodyPoses.Stand
		local angles = poseAngles(pose, joint.name)
		return angles.flex, angles.abduct, angles.twist
	end

	local function stepChannel(channel: Channel, target: number, range: { number }, joint: Joint, dt: number)
		local clampedTarget = BodyMath.clampRange(target, range)
		local position, velocity = BodyMath.springStep(
			channel.position,
			channel.velocity,
			clampedTarget,
			joint.spring.frequency,
			joint.spring.damping,
			dt
		)
		local clampedPosition = BodyMath.clampRange(position, range)
		if clampedPosition ~= position then
			-- The joint hit its limit, so its motion stops there.
			velocity = 0
		end
		channel.position = clampedPosition
		channel.velocity = velocity
	end

	local function writeJoint(joint: Joint)
		local x, y, z = BodyMath.toJointAngles(joint.name, joint.flex.position, joint.abduct.position, joint.twist.position)
		joint.instance.Transform = CFrame.Angles(x, y, z)
	end

	local function destroy()
		if not alive then
			return
		end
		alive = false
		connection:Disconnect()
		if animateScript and animateScript:IsA("BaseScript") then
			-- Always hand the default animations back. A body that was attached
			-- while Animate was already off must not leave the rig in a T-pose.
			animateScript.Disabled = false
		end
		local animateEnabled = animateScript
			and animateScript:IsA("BaseScript")
			and not animateScript.Disabled
		for _, joint in joints do
			-- With Animate running, the Animator rewrites these on the next
			-- frame. Leaving the last pose avoids a one-frame bind-pose flash;
			-- the identity reset is only the fallback for a rig without Animate.
			if joint.instance.Parent and not animateEnabled then
				joint.instance.Transform = CFrame.identity
			end
		end
		if humanoid.Parent then
			humanoid.HipHeight = baseHipHeight
		end
	end

	-- Landing ends once every joint is back near the standing pose, or after a
	-- time limit. A flight body's base is the hover pose, so the landing target
	-- is compared against Stand explicitly.
	local function landingSettled(): boolean
		for _, joint in joints do
			local rest = poseAngles(BodyPoses.Stand, joint.name)
			local limit = R.LandSettledDegrees
			if
				math.abs(joint.flex.position - rest.flex) > limit
				or math.abs(joint.abduct.position - rest.abduct) > limit
			then
				return false
			end
		end
		return true
	end

	local function averageKneeFlex(): number
		local total, count = 0, 0
		for _, joint in joints do
			if joint.kind == "Knee" then
				total += joint.flex.position
				count += 1
			end
		end
		return if count > 0 then total / count else 0
	end

	connection = RunService.PreSimulation:Connect(function(dt: number)
		if not alive then
			return
		end
		clock += dt
		local current = signals
		if not landing and not current and not realityEngaged then
			return
		end

		if landing then
			landTime += dt
		end
		if releasing then
			releaseTime += dt
		end
		local zigSpring = BodyPoses.Springs.Zigzag
		zigzag.position, zigzag.velocity = BodyMath.springStep(
			zigzag.position,
			zigzag.velocity,
			realityWeights.zigzag,
			zigSpring.frequency,
			zigSpring.damping,
			dt
		)
		-- The spring overshoots its target; cap it so the sway gains cannot
		-- push a joint past its range.
		zigzag.position = math.clamp(zigzag.position, -1, 1)

		for _, joint in joints do
			if joint.instance.Parent == nil then
				continue
			end
			local flex, abduct, twist
			if landing then
				flex, abduct, twist = landingTarget(joint)
			elseif current then
				flex, abduct, twist = flightTarget(joint, current)
			else
				-- A grounded body rests at Stand, not at the R15 bind pose.
				flex, abduct, twist = realityBlend(
					joint,
					joint.base.flex,
					joint.base.abduct,
					joint.base.twist
				)
			end
			stepChannel(joint.flex, flex, joint.range.flex, joint, dt)
			stepChannel(joint.abduct, abduct, joint.range.abduct, joint, dt)
			stepChannel(joint.twist, twist, joint.range.twist, joint, dt)
			writeJoint(joint)
		end

		if landing then
			-- Bent knees lower the hips, so the feet stay on the ground.
			local crouch = math.clamp(averageKneeFlex() / BodyPoses.Charge.RightKnee.flex, 0, 1)
			humanoid.HipHeight = baseHipHeight * (1 - R.CrouchDepth * crouch)
			local settled = landTime > landHold and landingSettled()
			if settled or landTime > landHold + R.LandRecoverMax then
				destroy()
			end
		elseif not current then
			-- A grounded X body coils and crouches like a landing: the hips
			-- sink with the knees so the feet stay on the ground.
			local crouch = math.clamp(averageKneeFlex() / BodyPoses.Charge.RightKnee.flex, 0, 1)
			humanoid.HipHeight = baseHipHeight * (1 - R.CrouchDepth * crouch)
			if releasing and (landingSettled() or releaseTime > R.RealityReleaseMax) then
				destroy()
			end
		end
	end)

	local function setPose(pose: BodyPoses.Pose)
		for _, joint in joints do
			local angles = poseAngles(pose, joint.name)
			joint.flex.position, joint.flex.velocity = angles.flex, 0
			joint.abduct.position, joint.abduct.velocity = angles.abduct, 0
			joint.twist.position, joint.twist.velocity = angles.twist, 0
		end
	end

	return {
		update = function(newSignals: Signals?)
			signals = newSignals
		end,

		-- A takeoff pushes out of a crouch, so the springs start there and
		-- extend on their own.
		takeoff = function()
			setPose(BodyPoses.Crouch)
		end,

		-- Releasing a charge kicks the hips and knees into extension. The
		-- springs carry the body from the coil into the flight pose with a
		-- small overshoot.
		launch = function(speed: number)
			-- The kick stops growing at 330 studs/s, or the fastest boom would
			-- throw the legs far past their range.
			local kickSpeed = math.min(speed, R.LaunchKickMaxSpeed)
			for _, joint in joints do
				if joint.kind == "Hip" then
					joint.flex.velocity -= R.LaunchHipKick * kickSpeed
				elseif joint.kind == "Knee" then
					joint.flex.velocity -= R.LaunchKneeKick * kickSpeed
				end
			end
		end,

		-- The legs absorb the impact: the harder the landing, the deeper the
		-- crouch. Then the body stands back up and the default animations
		-- return.
		land = function(impactSpeed: number)
			if not alive then
				return
			end
			local knee = BodyMath.landingKnee(impactSpeed, R.LandKneeGain, R.LandKneeMin, R.LandKneeMax)
			local hip = knee * R.LandHipShare
			landingPose = {
				Waist = { flex = knee * R.LandWaistShare, abduct = 0, twist = 0 },
				Neck = { flex = -knee * R.LandNeckShare, abduct = 0, twist = 0 },
				RightShoulder = { flex = R.LandArmFlex, abduct = R.LandArmAbduct, twist = 0 },
				LeftShoulder = { flex = R.LandArmFlex, abduct = R.LandArmAbduct, twist = 0 },
				RightElbow = { flex = R.LandElbowFlex, abduct = 0, twist = 0 },
				LeftElbow = { flex = R.LandElbowFlex, abduct = 0, twist = 0 },
				RightHip = { flex = hip, abduct = R.LandHipAbduct, twist = 0 },
				LeftHip = { flex = hip, abduct = R.LandHipAbduct, twist = 0 },
				RightKnee = { flex = knee, abduct = 0, twist = 0 },
				LeftKnee = { flex = knee, abduct = 0, twist = 0 },
				RightAnkle = { flex = -knee * R.LandAnkleShare, abduct = 0, twist = 0 },
				LeftAnkle = { flex = -knee * R.LandAnkleShare, abduct = 0, twist = 0 },
				["Right Shoulder"] = { flex = R.LandArmFlex, abduct = 0, twist = 0 },
				["Left Shoulder"] = { flex = R.LandArmFlex, abduct = 0, twist = 0 },
				["Right Hip"] = { flex = hip, abduct = 0, twist = 0 },
				["Left Hip"] = { flex = hip, abduct = 0, twist = 0 },
			}
			-- The impact itself drives the knees into the bend.
			for _, joint in joints do
				if joint.kind == "Knee" then
					joint.flex.velocity += knee * R.LandKneeImpulseGain
				end
			end
			landing = true
			landTime = 0
			landHold = math.min(R.LandHold + R.LandHoldPerSpeed * impactSpeed, R.LandHoldMax)
		end,

		reality = function(weights: RealityWeights)
			if not alive or releasing then
				return
			end
			realityEngaged = true
			realityWeights = weights
		end,

		finish = function()
			if not alive or releasing then
				return
			end
			releasing = true
			releaseTime = 0
			realityWeights = { enter = 0, dash = 0, exit = 0, zigzag = 0 }
		end,

		destroy = destroy,
	}
end

return FlightBody
