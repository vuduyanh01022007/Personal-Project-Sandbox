-- Plain Luau test for BodyMath. Run with ./tests/run.sh

local BodyMath = require("./BodyMath")
local BodyPoses = require("./BodyPoses")

local passed = 0
local failed = 0

local function check(name: string, condition: boolean, detail: string?)
	if condition then
		passed += 1
	else
		failed += 1
		print(`FAIL  {name}{if detail then ": " .. detail else ""}`)
	end
end

local function near(a: number, b: number, epsilon: number?): boolean
	return math.abs(a - b) <= (epsilon or 1e-6)
end

-- Runs a spring from 0 toward target for seconds at fps, returning the final
-- position and the largest position reached.
local function runSpring(target: number, frequency: number, damping: number, seconds: number, fps: number)
	local position, velocity = 0, 0
	local peak = 0
	for _ = 1, math.floor(seconds * fps + 0.5) do
		position, velocity = BodyMath.springStep(position, velocity, target, frequency, damping, 1 / fps)
		peak = math.max(peak, position)
	end
	return position, peak
end

-- smooth ---------------------------------------------------------------------

check("smooth is 0 at 0", BodyMath.smooth(0) == 0)
check("smooth is 1 at 1", BodyMath.smooth(1) == 1)
check("smooth clamps below", BodyMath.smooth(-3) == 0)
check("smooth clamps above", BodyMath.smooth(4) == 1)
check("smooth is half at half", near(BodyMath.smooth(0.5), 0.5))

-- springs --------------------------------------------------------------------

for _, damping in { 0.5, 0.55, 0.9, 1, 1.4 } do
	local final = runSpring(30, 3, damping, 4, 60)
	check(`spring converges (zeta {damping})`, near(final, 30, 0.05), `got {final}`)
end

local at30 = runSpring(40, 2.4, 0.55, 0.5, 30)
local at240 = runSpring(40, 2.4, 0.55, 0.5, 240)
check("spring matches at 30 and 240 fps", near(at30, at240, 1e-6), `30fps {at30} vs 240fps {at240}`)

local _, peakLow = runSpring(100, 3, 0.5, 3, 60)
check("zeta 0.5 overshoots", peakLow > 100)
check("zeta 0.5 overshoot stays near 16%", peakLow < 117.5, `peak {peakLow}`)

local _, peakHigh = runSpring(100, 4, 0.9, 3, 60)
check("zeta 0.9 barely overshoots", peakHigh < 100.5, `peak {peakHigh}`)

local _, peakCritical = runSpring(100, 4, 1, 3, 60)
check("critical damping never overshoots", peakCritical <= 100 + 1e-9, `peak {peakCritical}`)

check("a spring at rest on its target stays there", (function()
	local position, velocity = BodyMath.springStep(25, 0, 25, 3, 0.6, 1 / 60)
	return near(position, 25) and near(velocity, 0)
end)())

check("a heavier joint (lower frequency) lags behind", (function()
	local thigh = runSpring(60, 2.4, 0.55, 0.1, 60)
	local forearm = runSpring(60, 3.8, 0.5, 0.1, 60)
	return thigh < forearm
end)())

-- range of motion ------------------------------------------------------------

local KNEE = { 0, 140 }
check("knee cannot hyperextend", BodyMath.clampRange(-20, KNEE) == 0)
check("knee stops at full flexion", BodyMath.clampRange(170, KNEE) == 140)
check("values inside the range pass through", BodyMath.clampRange(60, KNEE) == 60)

-- joint signs ----------------------------------------------------------------

check("shoulders flex the same way on both sides", (function()
	local right = BodyMath.toJointAngles("RightShoulder", 30, 0, 0)
	local left = BodyMath.toJointAngles("LeftShoulder", 30, 0, 0)
	return near(right, left) and right > 0
end)())
check("abduction mirrors left and right", (function()
	local _, _, right = BodyMath.toJointAngles("RightShoulder", 0, 20, 0)
	local _, _, left = BodyMath.toJointAngles("LeftShoulder", 0, 20, 0)
	return near(right, -left) and right > 0
end)())
check("hips mirror like shoulders", (function()
	local _, _, right = BodyMath.toJointAngles("RightHip", 0, 15, 0)
	local _, _, left = BodyMath.toJointAngles("LeftHip", 0, 15, 0)
	return near(right, -left)
end)())
check("knee flexion is a negative X rotation", (BodyMath.toJointAngles("RightKnee", 45, 0, 0)) < 0)
check("ankle plantar flexion is a negative X rotation", (BodyMath.toJointAngles("LeftAnkle", 30, 0, 0)) < 0)
check("neck flexion (chin down) is a negative X rotation", (BodyMath.toJointAngles("Neck", 15, 0, 0)) < 0)
check("twist is shared by both sides", (function()
	local _, right = BodyMath.toJointAngles("RightHip", 0, 0, 10)
	local _, left = BodyMath.toJointAngles("LeftHip", 0, 0, 10)
	return near(right, left) and right > 0
end)())
check("R6 limbs mirror on Z", (function()
	local _, _, right = BodyMath.toJointAngles("Right Shoulder", 40, 0, 0)
	local _, _, left = BodyMath.toJointAngles("Left Shoulder", 40, 0, 0)
	return near(right, -left)
end)())
check("unknown joints are left alone", (function()
	local x, y, z = BodyMath.toJointAngles("Root", 50, 50, 50)
	return x == 0 and y == 0 and z == 0
end)())
check("Root is not driven", not BodyMath.isDrivenJoint("Root"))

-- launch ramp ----------------------------------------------------------------

check("ramp starts at the start speed", BodyMath.launchRamp(55, 330, 0, 0.15) == 55)
check("ramp ends at the launch speed", BodyMath.launchRamp(55, 330, 0.15, 0.15) == 330)
check("ramp holds after it ends", BodyMath.launchRamp(55, 330, 1, 0.15) == 330)
check("ramp is front-loaded", BodyMath.launchRamp(55, 330, 0.075, 0.15) > (55 + 330) / 2)

-- Simulate a full-charge release at 60fps and find when the boom fires.
local function boomTimes(fps: number)
	local dt = 1 / fps
	local elapsed = 0
	local previous = 55
	local fired = {}
	for _ = 1, fps do
		elapsed += dt
		local current = BodyMath.launchRamp(55, 330, elapsed, 0.15)
		if BodyMath.crossed(previous, current, 330 * 0.995) then
			table.insert(fired, elapsed)
		end
		previous = current
	end
	return fired
end

local fired60 = boomTimes(60)
check("the boom fires exactly once", #fired60 == 1, `fired {#fired60} times`)
check("the boom fires about 0.1s after release", fired60[1] ~= nil and fired60[1] > 0.08 and fired60[1] < 0.15, `at {fired60[1]}`)
local fired30 = boomTimes(30)
check("the boom fires once at 30fps too", #fired30 == 1)
check("crossing needs a rise through the threshold", not BodyMath.crossed(330, 331, 328))

-- landing --------------------------------------------------------------------

check("a soft landing still bends the knees", BodyMath.landingKnee(5, 0.9, 15, 85) == 15)
check("a hard landing is capped", BodyMath.landingKnee(500, 0.9, 15, 85) == 85)
check("landing crouch grows with impact speed", (function()
	local previous = -1
	for speed = 0, 120, 5 do
		local knee = BodyMath.landingKnee(speed, 0.9, 15, 85)
		if knee < previous then
			return false
		end
		previous = knee
	end
	return true
end)())
check("a 100 studs/s landing bends the knees past 60 degrees", BodyMath.landingKnee(100, 0.9, 15, 85) >= 60)

-- Poses ----------------------------------------------------------------------

-- "RightShoulder" and "Left Shoulder" are both a "Shoulder".
local function jointKind(name: string): string
	local kind = string.gsub(name, "^Right ?", "")
	kind = string.gsub(kind, "^Left ?", "")
	return kind
end

local function poseInRange(pose: BodyPoses.Pose): (boolean, string)
	for name, angles in pose do
		local range = (BodyPoses.Range :: any)[jointKind(name)]
		if range == nil then
			return false, "no range for " .. name
		end
		for _, channel in { "flex", "abduct", "twist" } do
			local value = (angles :: any)[channel]
			local limits = range[channel]
			if value < limits[1] or value > limits[2] then
				return false, name .. "." .. channel .. " = " .. value
			end
		end
	end
	return true, ""
end

local POSES = { "Stand", "Hover", "Fly", "Reach", "AirCharge", "Charge", "Crouch", "RealityEnter", "RealityDash", "RealityExit" }

for _, poseName in POSES do
	local ok, detail = poseInRange((BodyPoses :: any)[poseName])
	check("the " .. poseName .. " pose stays inside the joint ranges", ok, detail)
end

check("crossed arms turn the shoulders fully inward, mirrored left to right", (function()
	local right = BodyPoses.Hover.RightShoulder
	local left = BodyPoses.Hover.LeftShoulder
	return right.twist >= 80 and near(right.twist, -left.twist) and right.abduct < 0 and left.abduct < 0
end)())
-- The idle must not be the bind pose. An empty Stand leaves every joint at
-- identity, which is the R15 T-pose, so the arms have to come down explicitly.
check("the standing pose is not the T-pose", (function()
	local pose = BodyPoses.Stand
	local core = {
		"Neck", "Waist", "RightShoulder", "LeftShoulder", "RightElbow", "LeftElbow",
		"RightWrist", "LeftWrist", "RightHip", "LeftHip", "RightKnee", "LeftKnee",
		"RightAnkle", "LeftAnkle",
	}
	for _, jointName in core do
		if pose[jointName] == nil then
			return false
		end
	end
	return pose.RightShoulder.abduct <= -60
		and pose.LeftShoulder.abduct <= -60
		and pose.RightElbow.flex > 0
		and pose.LeftElbow.flex > 0
end)())
check("the right forearm lies over the left, so its shoulder is flexed further", BodyPoses.Hover.RightShoulder.flex > BodyPoses.Hover.LeftShoulder.flex)
check("the hover pose has both elbows bent", BodyPoses.Hover.RightElbow.flex > 60 and BodyPoses.Hover.LeftElbow.flex > 60)
check("the arms-back pose swings the arms behind the body", BodyPoses.Fly.RightShoulder.flex < 0 and BodyPoses.Fly.LeftShoulder.flex < 0)
check("the reach pose throws the arms straight ahead", BodyPoses.Reach.RightShoulder.flex > 150 and BodyPoses.Reach.RightElbow.flex == 0)
-- The hover pose is the one exception: crossed arms are not symmetric.
check("every other pose is mirrored left to right in flexion", (function()
	for _, poseName in POSES do
		if poseName == "Hover" then
			continue
		end
		local pose = (BodyPoses :: any)[poseName]
		for name, angles in pose do
			if string.find(name, "^Right") then
				local mirror = string.gsub(name, "^Right", "Left")
				local other = pose[mirror]
				if other == nil or math.abs(other.flex - angles.flex) > 1e-9 then
					return false
				end
			end
		end
	end
	return true
end)())

-- X skill body: every stage pose sets the core joints, so no joint is left
-- to the default animation during the skill.
check("the X skill poses cover the torso, head, arms, hips, knees and ankles", (function()
	local core = {
		"Neck", "Waist", "RightShoulder", "LeftShoulder", "RightElbow", "LeftElbow",
		"RightHip", "LeftHip", "RightKnee", "LeftKnee", "RightAnkle", "LeftAnkle",
	}
	for _, poseName in { "RealityEnter", "RealityDash", "RealityExit" } do
		local pose = (BodyPoses :: any)[poseName]
		for _, jointName in core do
			if pose[jointName] == nil then
				return false, poseName .. " misses " .. jointName
			end
		end
	end
	return true
end)())
check("the X dash pose trails the arms back and points the toes", BodyPoses.RealityDash.RightShoulder.flex < 0 and BodyPoses.RealityDash.RightAnkle.flex > 0)
check("the X recovery pose is a deeper crouch than the wind-up", BodyPoses.RealityExit.RightKnee.flex > BodyPoses.RealityEnter.RightKnee.flex)
check("the X dash pose plus full sway stays inside joint ranges", (function()
	local dash = BodyPoses.RealityDash
	local reaction = BodyPoses.Reaction
	local limits = {
		{ dash.RightShoulder.flex, reaction.RealityZigArm, BodyPoses.Range.Shoulder.flex },
		{ dash.Waist.twist, reaction.RealityZigWaist, BodyPoses.Range.Waist.twist },
		{ dash.Neck.twist, reaction.RealityZigNeck, BodyPoses.Range.Neck.twist },
		{ dash.RightHip.flex, reaction.RealityZigHip, BodyPoses.Range.Hip.flex },
	}
	for _, entry in limits do
		local base, sway, range = entry[1], entry[2], entry[3]
		if base - sway < range[1] - 1e-9 or base + sway > range[2] + 1e-9 then
			return false
		end
	end
	return true
end)())

-- X skill timeline -----------------------------------------------------------

local WIND_UP, DASH, EXIT, FADE = 0.3, 1.0, 1.0, 0.15

local function stagesAt(elapsed: number): (number, number, number)
	return BodyMath.realityStages(elapsed, WIND_UP, DASH, EXIT, FADE)
end

check("the X stages stay between 0 and 1", (function()
	for step = 0, 300 do
		local enter, dash, exit = stagesAt(step / 100)
		for _, weight in { enter, dash, exit } do
			if weight < -1e-9 or weight > 1 + 1e-9 then
				return false
			end
		end
	end
	return true
end)())
check("the X wind-up starts uncoiled", (function()
	local enter, dash, exit = stagesAt(0)
	return near(enter, 0) and near(dash, 0) and near(exit, 0)
end)())
check("the X wind-up coils fully before the dash", near(select(1, stagesAt(WIND_UP)), 1))
check("the X dash holds full strength mid-path", near(select(2, stagesAt(WIND_UP + DASH / 2)), 1))
check("the X dash is off before the recovery begins", near(select(2, stagesAt(WIND_UP + DASH + EXIT * 0.5)), 0))
check("the X recovery is off by the end of the timeline", (function()
	local enter, dash, exit = stagesAt(WIND_UP + DASH + EXIT)
	return near(enter, 0) and near(dash, 0) and near(exit, 0)
end)())
check("the X recovery peaks right after the dash", select(3, stagesAt(WIND_UP + DASH + FADE)) > 0.9)
check("the X coil hands over to the dash as it fades", (function()
	local at = WIND_UP + FADE / 2
	local enter, dash = stagesAt(at)
	return enter > 0 and dash > 0 and enter + dash <= 1 + 1e-9
end)())
check("the X timeline stays finite with no wind-up", (function()
	local enter, dash, exit = BodyMath.realityStages(0, 0, DASH, EXIT, 0)
	return enter == enter and dash == dash and exit == exit and enter >= 0 and enter <= 1
end)())

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	error(`{failed} body math tests failed`, 0)
end
