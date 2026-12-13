-- Plain Luau test for FlightMath. Run with:
--   ./tests/run.sh
-- The runner copies the module next to this file so luau's require can find it,
-- then executes this spec.

local FlightMath = require("./FlightMath")

-- Minimal Vector3 for the path-duration tests. The plain luau CLI has no
-- Roblox datatypes, so this only needs the operations FlightMath touches.
local VecMeta = {}
VecMeta.__sub = function(a, b)
	return setmetatable({ X = a.X - b.X, Y = a.Y - b.Y, Z = a.Z - b.Z }, VecMeta)
end
VecMeta.__index = function(self, key)
	if key == "Magnitude" then
		return math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
	end
	return VecMeta[key]
end
local Vector3 = {
	new = function(x: number, y: number, z: number)
		return setmetatable({ X = x, Y = y, Z = z }, VecMeta)
	end,
}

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

-- smoothing ----------------------------------------------------------------

check("smoothing(0, dt) is 0", near(FlightMath.smoothing(0, 1 / 60), 0))
check("smoothing is within (0,1)", (function()
	local s = FlightMath.smoothing(5, 1 / 60)
	return s > 0 and s < 1
end)())
check("smoothing is larger for a longer frame", FlightMath.smoothing(5, 1 / 30) > FlightMath.smoothing(5, 1 / 60))
-- A huge response saturates to 1 (snap to target) and never overshoots it.
check("smoothing never exceeds 1", FlightMath.smoothing(1000, 1) <= 1)
check("smoothing saturates to 1 at a large response", near(FlightMath.smoothing(1000, 1), 1, 1e-12))

-- approach -----------------------------------------------------------------

check("approach reaches the target", near(FlightMath.approach(0, 100, 100, 1), 100, 1e-3))
check("approach moves toward the target", FlightMath.approach(0, 100, 5, 1 / 60) > 0)
check("approach moves down when target is below", FlightMath.approach(100, 0, 5, 1 / 60) < 100)
check("approach never overshoots", (function()
	local value = 0
	for _ = 1, 600 do
		value = FlightMath.approach(value, 100, 6, 1 / 60)
	end
	return value <= 100 + 1e-9
end)())

-- frame-rate independence --------------------------------------------------
-- One 0.1s step should land close to ten 0.01s steps.

check("approach is frame-rate independent", (function()
	local a = FlightMath.approach(0, 100, 5, 0.1)

	local b = 0
	for _ = 1, 10 do
		b = FlightMath.approach(b, 100, 5, 0.01)
	end

	return near(a, b, 1e-6)
end)())

-- speedResponse ------------------------------------------------------------

check("braking wins when target is lower", FlightMath.speedResponse(5, 2, 200, 100) == 2)
check("acceleration when target is higher", FlightMath.speedResponse(5, 2, 100, 200) == 5)

-- stepSpeed ----------------------------------------------------------------

check("stepSpeed accelerates toward a higher target", (function()
	local s = FlightMath.stepSpeed(0, 100, 5, 2, 1 / 60)
	return s > 0 and s < 100
end)())
check("stepSpeed decelerates toward a lower target", (function()
	local s = FlightMath.stepSpeed(100, 20, 5, 2, 1 / 60)
	return s < 100 and s > 20
end)())
check("stepSpeed converges", (function()
	local s = 0
	for _ = 1, 1200 do
		s = FlightMath.stepSpeed(s, 105, 4.6, 2.4, 1 / 60)
	end
	return near(s, 105, 0.5)
end)())
check("stepSpeed never goes negative", (function()
	local s = 5
	for _ = 1, 200 do
		s = FlightMath.stepSpeed(s, 0, 4.6, 2.4, 1 / 60)
	end
	return s >= 0
end)())

-- Config ---------------------------------------------------------------------

local CFG: FlightMath.Config = {
	StudsPerMph = 1.6,
	CruiseSpeed = 192,
	FastSpeed = 160,
	Acceleration = 4.6,
	BrakeRate = 2.4,
	BoostDecayRate = 0.35,
	BrakeMultiplier = 3.5,
	ChargeDriftSpeed = 55,
	GroundChargeDriftSpeed = 0,
	NotchCharge = 0.4,
	NotchSpeed = 240,
	BoomSpeedOne = 480,
	BoomSpeedTwo = 960,
	BoomTwoEntrySpeed = 432,
	DashRampTime = 0.2,
	BoomRampTwo = 0.35,
	BoomCrossing = 0.995,
	Stage2Speed = 400,
	Stage3Speed = 800,
	StageBlend = 0.15,
	LeanAtFast = 28,
	LeanStageOne = 68,
	LeanStageTwo = 78,
	LeanStageThree = 88,
}

check("100 mph is 160 studs/s", near(FlightMath.mph(160, CFG), 100))
check("300 mph is 480 studs/s", near(FlightMath.mph(480, CFG), 300))

-- chargeOutcome ----------------------------------------------------------------

local function outcome(charge: number, speed: number, boomReady: boolean)
	return FlightMath.chargeOutcome(charge, speed, boomReady, CFG)
end

check("below 100 mph a release before the notch does nothing", outcome(0.3, 0, true) == nil)
check("below 100 mph a release at the notch dashes to 150 mph", (function()
	local result = outcome(0.4, 100, true)
	return result ~= nil and result.kind == "notch" and near(result.speed, 240) and not result.boom
end)())
check("below 100 mph a release past the notch still dashes to 150 mph", (function()
	local result = outcome(0.95, 100, true)
	return result ~= nil and result.kind == "notch" and near(result.speed, 240)
end)())
check("below 100 mph a full charge breaks the notch into the first boom", (function()
	local result = outcome(1, 100, true)
	return result ~= nil and result.kind == "boomOne" and near(result.speed, 480) and result.boom
end)())
check("below 100 mph a full charge on cooldown is only the 150 mph dash", (function()
	local result = outcome(1, 100, false)
	return result ~= nil and result.kind == "notch" and not result.boom
end)())
check("from 100 mph a partial charge does nothing", outcome(0.9, 170, true) == nil)
check("from 100 mph a full charge on cooldown does nothing", outcome(1, 170, false) == nil)
check("from 100 mph a full charge is the first boom", (function()
	local result = outcome(1, 170, true)
	return result ~= nil and result.kind == "boomOne" and near(result.speed, 480)
end)())
check("a full charge at 270 mph is the second boom", (function()
	local result = outcome(1, 432, true)
	return result ~= nil and result.kind == "boomTwo" and near(result.speed, 960) and result.boom
end)())
check("a full charge just under 270 mph is still the first boom", (function()
	local result = outcome(1, 431, true)
	return result ~= nil and result.kind == "boomOne"
end)())
check("a full charge at 300 mph is the second boom", (function()
	local result = outcome(1, 480, true)
	return result ~= nil and result.kind == "boomTwo"
end)())
check("there is nothing left to boost at 600 mph", outcome(1, 960, true) == nil)
check("the second boom takes longer to ramp up", (function()
	local one = outcome(1, 170, true)
	local two = outcome(1, 480, true)
	return one ~= nil and two ~= nil and two.ramp > one.ramp
end)())
check("every release is faster than where it started", (function()
	local cases = { { 0.4, 100 }, { 1, 100 }, { 1, 170 }, { 1, 480 } }
	for _, case in cases do
		local result = outcome(case[1], case[2], true)
		if result == nil or result.speed <= case[2] then
			return false
		end
	end
	return true
end)())

-- stageWeights and levelLean -----------------------------------------------------

check("hovering has no arm stage", (function()
	local back, one, both = FlightMath.stageWeights(0, CFG)
	return back == 0 and one == 0 and both == 0
end)())
check("below 100 mph the arms are not back", (function()
	local back = FlightMath.stageWeights(159, CFG)
	return back == 0
end)())
check("at cruise the arms are fully back and no arm is forward", (function()
	local back, one, both = FlightMath.stageWeights(192, CFG)
	return near(back, 1) and one == 0 and both == 0
end)())
check("at 300 mph one arm is forward", (function()
	local _, one, both = FlightMath.stageWeights(480, CFG)
	return near(one, 1) and both == 0
end)())
check("at 600 mph both arms are forward", (function()
	local _, one, both = FlightMath.stageWeights(960, CFG)
	return near(one, 1) and near(both, 1)
end)())
check("the forward stages never arrive before their speed less the blend", (function()
	local _, one = FlightMath.stageWeights(340, CFG)
	local _, _, both = FlightMath.stageWeights(680, CFG)
	return one == 0 and both == 0
end)())
check("lean is upright when hovering and grows with speed", (function()
	local last = FlightMath.levelLean(0, CFG)
	if last ~= 0 then
		return false
	end
	for speed = 10, 960, 10 do
		local lean = FlightMath.levelLean(speed, CFG)
		if lean < last - 1e-9 then
			return false
		end
		last = lean
	end
	return true
end)())
check("lean at the 100 mph mark is the crossed-arm lean", near(FlightMath.levelLean(160, CFG), 28))
check("lean per stage matches the config", near(FlightMath.levelLean(192, CFG), 68) and near(FlightMath.levelLean(480, CFG), 78) and near(FlightMath.levelLean(960, CFG), 88))

-- stepForwardSpeed ---------------------------------------------------------------

local DT = 1 / 60

local function run(speed: number, input: FlightMath.SpeedInput, seconds: number): number
	for _ = 1, math.floor(seconds / DT) do
		speed = FlightMath.stepForwardSpeed(speed, input, CFG, DT)
	end
	return speed
end

local HOLD_W = { forward = true, brake = false, charging = false, planted = false }
local IDLE = { forward = false, brake = false, charging = false, planted = false }
local HOLD_S = { forward = false, brake = true, charging = false, planted = false }
local CHARGE_AIR = { forward = true, brake = false, charging = true, planted = false }
local CHARGE_GROUND = { forward = false, brake = false, charging = true, planted = true }

check("holding W reaches 120 mph", math.abs(run(0, HOLD_W, 4) - 192) < 3)
check("holding W crosses 100 mph", run(0, HOLD_W, 1.2) > 160)
check("a boosted speed holds while W is held", near(run(480, HOLD_W, 5), 480))
check("a boosted speed decays slowly without W", (function()
	local speed = run(480, IDLE, 2)
	return speed < 480 and speed > 480 * 0.45
end)())
check("the slow decay hands over to braking at cruise and ends in a stop", run(480, IDLE, 60) < 3)
check("the slow decay never undershoots cruise on its way down", (function()
	local speed = 480
	while speed > 192 + 1e-6 do
		local next = FlightMath.stepForwardSpeed(speed, IDLE, CFG, DT)
		if next < 192 - 1e-9 then
			return false
		end
		speed = next
	end
	return true
end)())
check("S slows a boosted speed much faster than letting go", run(480, HOLD_S, 2) < run(480, IDLE, 2) * 0.5)
check("S wins over W", run(480, { forward = true, brake = true, charging = false, planted = false }, 2) < 480)
check("S stops normal flight faster than letting go", run(150, HOLD_S, 0.5) < run(150, IDLE, 0.5))
check("letting go from cruise stops the body", run(192, IDLE, 5) < 3)
check("charging in the air eases to a slow drift", math.abs(run(150, CHARGE_AIR, 2.5) - 55) < 5)
check("charging in the air keeps a boosted speed", near(run(480, CHARGE_AIR, 1.5), 480))
check("a ground charge stays planted", run(0, CHARGE_GROUND, 1.5) == 0)
check("forward speed is the same at 30 and 240 fps", (function()
	local function at(rate: number): number
		local speed = 480
		for _ = 1, math.floor(2 * rate) do
			speed = FlightMath.stepForwardSpeed(speed, IDLE, CFG, 1 / rate)
		end
		return speed
	end
	return math.abs(at(30) - at(240)) < 0.5
end)())

-- reality break timing -----------------------------------------------------

check("reality progress starts at zero and ends at one", (function()
	return FlightMath.realityProgress(0, 1.8) == 0 and near(FlightMath.realityProgress(1, 1.8), 1)
end)())
check("reality progress is slow at the start", FlightMath.realityProgress(0.5, 1.8) < 0.5)
check("reality progress is clamped", (function()
	return near(FlightMath.realityProgress(5, 1.8), 1) and FlightMath.realityProgress(-2, 1.8) == 0
end)())
check("a negative ease falls back to linear", near(FlightMath.realityProgress(0.5, 0), 0.5))
check("a reality leg lasts longer with a higher ease", (function()
	local short = FlightMath.realitySegmentDuration(200, 3200, 1.2)
	local long = FlightMath.realitySegmentDuration(200, 3200, 1.8)
	return long > short
end)())
check("a zero-speed reality leg has no duration", FlightMath.realitySegmentDuration(200, 0, 1.8) == 0)
check("the path duration sums every leg", (function()
	local points = { Vector3.new(0, 0, 0), Vector3.new(100, 0, 0), Vector3.new(100, 0, 100) }
	local total = FlightMath.realityPathDuration(points, 3200, 1.8)
	local first = FlightMath.realitySegmentDuration(100, 3200, 1.8)
	return near(total, first * 2)
end)())
check("a single-point path has no duration", (function()
	return FlightMath.realityPathDuration({ Vector3.new(0, 0, 0) }, 3200, 1.8) == 0
end)())
check("a leg arrives at the target speed", (function()
	local length, speed, ease = 210, 3200, 1.8
	local duration = FlightMath.realitySegmentDuration(length, speed, ease)
	return near(length * ease / duration, speed)
end)())
check("tiny legs use the clamped minimum length", (function()
	local tiny = FlightMath.realitySegmentDuration(0.2, 3200, 1.8)
	local unit = FlightMath.realitySegmentDuration(1, 3200, 1.8)
	return near(tiny, unit)
end)())
check("the path duration handles repeated points", (function()
	local points = { Vector3.new(0, 0, 0), Vector3.new(0, 0, 0), Vector3.new(0, 0, 0) }
	local leg = FlightMath.realitySegmentDuration(1, 3200, 1.8)
	return near(FlightMath.realityPathDuration(points, 3200, 1.8), leg * 2)
end)())

-- clampSpeed ---------------------------------------------------------------

check("clampSpeed caps at the envelope", FlightMath.clampSpeed(9999, 285) == 285)
check("clampSpeed rejects negatives", FlightMath.clampSpeed(-40, 285) == 0)
check("clampSpeed keeps valid values", FlightMath.clampSpeed(120, 285) == 120)
check("clampSpeed neutralises NaN", FlightMath.clampSpeed(0 / 0, 285) == 0)

-- summary ------------------------------------------------------------------

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	error(`{failed} flight math tests failed`, 0)
end
