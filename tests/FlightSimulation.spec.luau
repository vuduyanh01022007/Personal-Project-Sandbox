-- Simulation test: drives the same speed math the controller uses and asserts
-- the emergent behaviour a player would actually feel.
--
-- Run with ./tests/run.sh

local FlightMath = require("./FlightMath")
local BodyMath = require("./BodyMath")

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
	StudsPerMph = 1.6,
	CruiseSpeed = 192,
	SideSpeed = 96,
	FastSpeed = 160,
	HardSpeedCap = 1100,
	Acceleration = 4.6,
	BrakeRate = 2.4,
	BoostDecayRate = 0.35,
	BrakeMultiplier = 3.5,
	ChargeTime = 1.5,
	MinCharge = 0.2,
	NotchCharge = 0.4,
	NotchSpeed = 240,
	ChargeDriftSpeed = 55,
	GroundChargeDriftSpeed = 0,
	SonicBoomSpeed = 480,
	BoomSpeedOne = 480,
	BoomSpeedTwo = 960,
	BoomTwoEntrySpeed = 432,
	DashRampTime = 0.2,
	BoomRampTwo = 0.35,
	BoomCrossing = 0.995,
	SonicBoomCooldown = 8,
	BoomFovPunch = 22,
	BoomFovPunchTwo = 30,
	BoomFovDuration = 0.45,
	Stage2Speed = 400,
	Stage3Speed = 800,
	StageBlend = 0.15,
	TakeoffAssist = 0.45,
	LandGrace = 0.7,
	LeanAtFast = 28,
	LeanStageOne = 68,
	LeanStageTwo = 78,
	LeanStageThree = 88,
	FovAtBoomOne = 110,
	FovAtBoomTwo = 125,
	CameraRollMax = 15,
}

local DT = 1 / 60

local HOLD_W = { forward = true, brake = false, charging = false, planted = false }
local IDLE = { forward = false, brake = false, charging = false, planted = false }
local HOLD_S = { forward = false, brake = true, charging = false, planted = false }

-- Runs the forward speed integrator and returns the final speed, the time it
-- took to get within 'within' of 'goal' (nil if it never did), and the history.
local function simulate(startSpeed: number, input: FlightMath.SpeedInput, seconds: number, dt: number, goal: number?, within: number?)
	local speed = startSpeed
	local history = { speed }
	local reached: number? = nil
	for step = 1, math.floor(seconds / dt) do
		speed = FlightMath.stepForwardSpeed(speed, input, CFG, dt)
		table.insert(history, speed)
		if goal and reached == nil and math.abs(speed - goal) <= (within or 1) then
			reached = step * dt
		end
	end
	return speed, reached, history
end

local function isMonotonic(history: { number }, rising: boolean): boolean
	for i = 2, #history do
		local step = history[i] - history[i - 1]
		if (rising and step < -1e-9) or (not rising and step > 1e-9) then
			return false
		end
	end
	return true
end

-- Cruise ---------------------------------------------------------------------
-- Holding W from a standstill settles at 120 mph and passes 100 mph on the way.

local cruise, _, cruiseHistory = simulate(0, HOLD_W, 4, DT)
check("cruise settles near 120 mph", math.abs(cruise - CFG.CruiseSpeed) < 3, `got {cruise}`)
check("speed rises monotonically toward cruise", isMonotonic(cruiseHistory, true))
check("cruise is above the 100 mph arms-back mark", CFG.CruiseSpeed > CFG.FastSpeed)
check("100 mph is reached within a second and a half", (function()
	local _, reached = simulate(0, HOLD_W, 3, DT, CFG.FastSpeed, 1)
	return reached ~= nil and reached < 1.5
end)())
check("sideways speed is lower than cruise", CFG.SideSpeed < CFG.FastSpeed)

-- Hover ----------------------------------------------------------------------
-- Releasing W brakes to a stop.

local stopped, _, stopHistory = simulate(CFG.CruiseSpeed, IDLE, 5, DT)
check("releasing W brakes to a hover", stopped < 1, `got {stopped}`)
check("braking decelerates monotonically", isMonotonic(stopHistory, false))

-- Charge ---------------------------------------------------------------------

check("charge in the air keeps a useful share of cruise", CFG.ChargeDriftSpeed > CFG.CruiseSpeed * 0.2 and CFG.ChargeDriftSpeed < CFG.CruiseSpeed * 0.8)
check("a ground charge stays planted", CFG.GroundChargeDriftSpeed == 0)
check("the notch sits inside the charge bar", CFG.NotchCharge > CFG.MinCharge and CFG.NotchCharge < 1)
check("boom widens the view", CFG.BoomFovPunch > 10 and CFG.BoomFovPunchTwo > CFG.BoomFovPunch and CFG.BoomFovDuration > 0.2)

-- One extra frame absorbs floating-point drift in the accumulated dt.
check("charge fills in ChargeTime", (function()
	local charge = 0
	for _ = 1, math.ceil(CFG.ChargeTime / DT) + 1 do
		charge = math.min(1, charge + DT / CFG.ChargeTime)
	end
	return charge >= 1
end)())

-- Launch ---------------------------------------------------------------------

check("a tap is too short to launch", FlightMath.chargeOutcome(0.1, 0, true, CFG) == nil)
check("the 150 mph dash is faster than cruise", CFG.NotchSpeed > CFG.CruiseSpeed)
check("the first boom is 300 mph", CFG.BoomSpeedOne / CFG.StudsPerMph == 300)
check("the second boom is 600 mph", CFG.BoomSpeedTwo / CFG.StudsPerMph == 600)
check("the booms are ordered by speed", CFG.NotchSpeed < CFG.BoomSpeedOne and CFG.BoomSpeedOne < CFG.BoomSpeedTwo)
check("the second boom can be charged from the first", CFG.BoomTwoEntrySpeed < CFG.BoomSpeedOne)
check("the arm stages sit below the boom speeds", CFG.Stage2Speed < CFG.BoomSpeedOne and CFG.Stage3Speed < CFG.BoomSpeedTwo)
-- The server guard allows HardSpeedCap * 1.12, so the cap itself must sit
-- above the fastest boom with room for the takeoff assist.
check("the second boom stays under the server speed cap", CFG.BoomSpeedTwo < CFG.HardSpeedCap)

-- Boom timing ----------------------------------------------------------------

-- Launch ramp: a boom release ramps from the speed it was released at and
-- fires the boom on the frame it crosses the barrier.
local function boomTime(startSpeed: number, targetSpeed: number, rampTime: number, fps: number): number?
	local dt = 1 / fps
	local elapsed = 0
	local previous = startSpeed
	local barrier = targetSpeed * CFG.BoomCrossing
	while elapsed < rampTime + dt do
		elapsed += dt
		local current = BodyMath.launchRamp(startSpeed, targetSpeed, elapsed, rampTime)
		if BodyMath.crossed(previous, current, barrier) then
			return elapsed
		end
		previous = current
	end
	return nil
end

local firstBoomAt = boomTime(CFG.ChargeDriftSpeed, CFG.BoomSpeedOne, CFG.DashRampTime, 60)
check("the first boom fires during its ramp", firstBoomAt ~= nil and firstBoomAt <= CFG.DashRampTime + DT, `at {firstBoomAt}`)
local secondBoomAt = boomTime(CFG.BoomSpeedOne, CFG.BoomSpeedTwo, CFG.BoomRampTwo, 60)
check("the second boom fires during its ramp", secondBoomAt ~= nil and secondBoomAt <= CFG.BoomRampTwo + DT, `at {secondBoomAt}`)
check("the notch dash never reaches the first boom barrier", BodyMath.launchRamp(CFG.ChargeDriftSpeed, CFG.NotchSpeed, 1, CFG.DashRampTime) < CFG.BoomSpeedOne * CFG.BoomCrossing)

-- Boost and braking ------------------------------------------------------------

check("a boost holds while W is held", math.abs(simulate(CFG.BoomSpeedOne, HOLD_W, 8, DT) - CFG.BoomSpeedOne) < 1e-6)
local coasting = simulate(CFG.BoomSpeedOne, IDLE, 2, DT)
check("a boost decays slowly without W", coasting < CFG.BoomSpeedOne and coasting > CFG.BoomSpeedOne * 0.45, `got {coasting}`)
local braking = simulate(CFG.BoomSpeedOne, HOLD_S, 2, DT)
check("S brakes a boost much faster", braking < coasting * 0.6, `S {braking} vs coast {coasting}`)
check("the first boom decays back through the second boom's entry speed in time to recharge", (function()
	-- Coasting from 300 mph must stay above the second boom's entry speed for a
	-- moment, so a quick recharge is possible, but the boom cooldown has to be
	-- longer than the window.
	local _, reached = simulate(CFG.BoomSpeedOne, IDLE, 30, DT, CFG.BoomTwoEntrySpeed, 0.5)
	return reached ~= nil and reached < CFG.SonicBoomCooldown
end)())
check("a boost keeps the second boom reachable while W is held through the cooldown", simulate(CFG.BoomSpeedOne, HOLD_W, CFG.SonicBoomCooldown, DT) >= CFG.BoomTwoEntrySpeed)

-- Landing --------------------------------------------------------------------
-- The controller only runs the landing probe after LandGrace seconds, so a
-- launch cannot be cancelled on frame one.

check("land grace outlasts the takeoff assist", CFG.LandGrace > CFG.TakeoffAssist)
check("land grace is short enough to feel responsive", CFG.LandGrace < 1.2)

-- Frame-rate independence ------------------------------------------------------
-- The same simulation at 30fps and 240fps must land in the same place.

local at30 = simulate(0, HOLD_W, 2, 1 / 30)
local at60 = simulate(0, HOLD_W, 2, 1 / 60)
local at240 = simulate(0, HOLD_W, 2, 1 / 240)
check("speed is stable at 30fps", math.abs(at30 - at60) < 1.5, `30fps {at30} vs 60fps {at60}`)
check("speed is stable at 240fps", math.abs(at240 - at60) < 0.5, `240fps {at240} vs 60fps {at60}`)

local coast30 = simulate(CFG.BoomSpeedTwo, IDLE, 2, 1 / 30)
local coast240 = simulate(CFG.BoomSpeedTwo, IDLE, 2, 1 / 240)
check("boost decay is stable across frame rates", math.abs(coast30 - coast240) < 0.5, `30fps {coast30} vs 240fps {coast240}`)

-- No instability ---------------------------------------------------------------
-- A long flight must never produce a NaN, infinity, or negative speed.

check("long flight stays finite", (function()
	local speed = 0
	for step = 1, 60 * 60 do
		local input = if step % 600 < 300 then HOLD_W elseif step % 600 < 450 then HOLD_S else IDLE
		speed = FlightMath.stepForwardSpeed(speed, input, CFG, DT)
		if step % 900 == 0 then
			speed = CFG.BoomSpeedTwo
		end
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
check("config has the speed envelope", configNumbers.CruiseSpeed ~= nil and configNumbers.BoomSpeedTwo ~= nil)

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
