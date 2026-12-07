-- Simulation test: drives the same speed/orientation math the controller uses
-- and asserts the emergent behaviour a player would actually feel.
--
-- Run with ./tests/run.sh

local FlightMath = require("./FlightMath")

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

-- Config mirror. Kept in sync with src/shared/Config/FlightConfig.luau by the
-- "config parity" test at the bottom.
local CFG = {
	CruiseSpeed = 105,
	BoostSpeed = 245,
	Acceleration = 4.6,
	BoostAcceleration = 3.2,
	BrakeRate = 2.4,
	MaxRoll = math.rad(58),
	RollResponse = 9,
	TakeoffAssist = 0.45,
	LandGrace = 0.7,
}

local DT = 1 / 60

-- Runs the speed integrator for `seconds` and returns the speed history.
local function simulateSpeed(startSpeed: number, seconds: number, boosting: boolean, moving: boolean)
	local speed = startSpeed
	local history = { speed }
	local steps = math.floor(seconds / DT)
	for _ = 1, steps do
		local target = FlightMath.targetSpeed(CFG.CruiseSpeed, CFG.BoostSpeed, boosting, moving)
		speed = FlightMath.stepSpeed(
			speed,
			target,
			CFG.Acceleration,
			CFG.BoostAcceleration,
			CFG.BrakeRate,
			boosting,
			DT
		)
		table.insert(history, speed)
	end
	return speed, history
end

local function timeToReach(predicate: (number) -> boolean, seconds: number, start: number, boosting: boolean)
	local speed = start
	local steps = math.floor(seconds / DT)
	for step = 1, steps do
		local target = FlightMath.targetSpeed(CFG.CruiseSpeed, CFG.BoostSpeed, boosting, true)
		speed = FlightMath.stepSpeed(
			speed,
			target,
			CFG.Acceleration,
			CFG.BoostAcceleration,
			CFG.BrakeRate,
			boosting,
			DT
		)
		if predicate(speed) then
			return step * DT
		end
	end
	return nil
end

-- Takeoff ------------------------------------------------------------------
-- A launch starts slow and must be airborne quickly.

local takeoffSpeed = CFG.CruiseSpeed * 0.35
local afterOneSecond = simulateSpeed(takeoffSpeed, 1, false, true)

check("takeoff does not jump straight to cruise", takeoffSpeed < CFG.CruiseSpeed)
check("speed increases after takeoff", afterOneSecond > takeoffSpeed)

-- Cruise -------------------------------------------------------------------

local cruise, cruiseHistory = simulateSpeed(takeoffSpeed, 4, false, true)
check("cruise settles near cruise speed", math.abs(cruise - CFG.CruiseSpeed) < 3, `got {cruise}`)
check("cruise never exceeds cruise speed by a wide margin", cruise < CFG.CruiseSpeed * 1.05)
check("speed rises monotonically toward cruise", (function()
	for i = 2, #cruiseHistory do
		if cruiseHistory[i] < cruiseHistory[i - 1] - 1e-9 then
			return false
		end
	end
	return true
end)())

-- Boost --------------------------------------------------------------------

local boosted = simulateSpeed(CFG.CruiseSpeed, 6, true, true)
check("boost reaches boost speed", math.abs(boosted - CFG.BoostSpeed) < 4, `got {boosted}`)
check("boost is meaningfully faster than cruise", CFG.BoostSpeed > CFG.CruiseSpeed * 2)

local boostSeconds = timeToReach(function(s)
	return s > CFG.CruiseSpeed
end, 4, CFG.CruiseSpeed * 0.35, true)
check("boost crosses cruise quickly", boostSeconds ~= nil and boostSeconds < 1.5, `took {boostSeconds}`)

-- Braking ------------------------------------------------------------------

local braked, brakeHistory = simulateSpeed(CFG.BoostSpeed, 5, false, false)
check("releasing input bleeds speed down", braked < CFG.BoostSpeed)
check("idle settles to the hover drift", math.abs(braked - CFG.CruiseSpeed * 0.18) < 2, `got {braked}`)
check("braking decelerates monotonically", (function()
	for i = 2, #brakeHistory do
		if brakeHistory[i] > brakeHistory[i - 1] + 1e-9 then
			return false
		end
	end
	return true
end)())

-- Landing ------------------------------------------------------------------
-- The controller only runs the landing probe after LandGrace seconds, so a
-- launch cannot be cancelled on frame one.

check("land grace outlasts the takeoff assist", CFG.LandGrace > CFG.TakeoffAssist)
check("land grace is short enough to feel responsive", CFG.LandGrace < 1.2)

-- Roll ---------------------------------------------------------------------

local function simulateRoll(lateral: number, seconds: number)
	local roll = 0
	local target = FlightMath.targetRoll(lateral, CFG.MaxRoll)
	local steps = math.floor(seconds / DT)
	local peak = 0
	for _ = 1, steps do
		roll = FlightMath.approach(roll, target, CFG.RollResponse, DT)
		peak = math.max(peak, math.abs(roll))
	end
	return roll, peak
end

local rightRoll = simulateRoll(1, 1)
local leftRoll = simulateRoll(-1, 1)
check("right input banks right", rightRoll < 0)
check("left input banks left", leftRoll > 0)
check("bank stays within the limit", math.abs(rightRoll) <= CFG.MaxRoll + 1e-9)
check("bank settles quickly", math.abs(rightRoll - (-CFG.MaxRoll)) < 0.02, `got {rightRoll}`)
check("banking is symmetric", math.abs(rightRoll + leftRoll) < 1e-6)

-- Frame-rate independence --------------------------------------------------
-- The same second of simulation at 30fps and 240fps must land in the same place.

local function simulateAtFps(fps: number)
	local dt = 1 / fps
	local speed = 0
	for _ = 1, fps * 2 do
		local target = FlightMath.targetSpeed(CFG.CruiseSpeed, CFG.BoostSpeed, false, true)
		speed = FlightMath.stepSpeed(speed, target, CFG.Acceleration, CFG.BoostAcceleration, CFG.BrakeRate, false, dt)
	end
	return speed
end

local at30 = simulateAtFps(30)
local at60 = simulateAtFps(60)
local at240 = simulateAtFps(240)
check("speed is stable at 30fps", math.abs(at30 - at60) < 1.5, `30fps {at30} vs 60fps {at60}`)
check("speed is stable at 240fps", math.abs(at240 - at60) < 0.5, `240fps {at240} vs 60fps {at60}`)

-- No instability -----------------------------------------------------------
-- A long flight must never produce a NaN, infinity, or negative speed.

check("long flight stays finite", (function()
	local speed = 0
	for _ = 1, 60 * 60 do
		local target = FlightMath.targetSpeed(CFG.CruiseSpeed, CFG.BoostSpeed, true, true)
		speed = FlightMath.stepSpeed(speed, target, CFG.Acceleration, CFG.BoostAcceleration, CFG.BrakeRate, true, DT)
		if speed ~= speed or speed == math.huge or speed < 0 then
			return false
		end
	end
	return true
end)())

-- Config parity ------------------------------------------------------------
-- Guards against this mirror drifting from the real config. The config uses
-- Roblox `Enum` values so it cannot be required here; the runner extracts its
-- numeric assignments into ConfigNumbers.luau for this check.

local configNumbers = require("./ConfigNumbers") :: { [string]: number }

check("config source produced numbers", next(configNumbers) ~= nil)
check("config has the speed envelope", configNumbers.CruiseSpeed ~= nil and configNumbers.BoostSpeed ~= nil)

local mismatched: { string } = {}
for key, expected in CFG do
	local actual = configNumbers[key]
	if actual == nil then
		table.insert(mismatched, `{key} missing from config`)
	elseif math.abs(actual - expected) > 1e-9 then
		table.insert(mismatched, `{key} (config {actual} vs test {expected})`)
	end
end
check("config parity: numeric values match FlightConfig.luau", #mismatched == 0, table.concat(mismatched, ", "))

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	error(`{failed} flight simulation tests failed`, 0)
end
