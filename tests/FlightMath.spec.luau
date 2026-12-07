-- Plain Luau test for FlightMath. Run with:
--   ./tests/run.sh
-- The runner copies the module next to this file so luau's require can find it,
-- then executes this spec.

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

-- targetSpeed --------------------------------------------------------------

check("boost overrides cruise", FlightMath.targetSpeed(100, 250, true, true) == 250)
check("boost applies while idle", FlightMath.targetSpeed(100, 250, true, false) == 250)
check("cruise when moving", FlightMath.targetSpeed(100, 250, false, true) == 100)
check("idle settles to a slow drift", FlightMath.targetSpeed(100, 250, false, false) == 18)
check("drift is a fraction of cruise", FlightMath.targetSpeed(100, 250, false, false) < 100)

-- speedResponse ------------------------------------------------------------

check("braking wins when target is lower", FlightMath.speedResponse(5, 3, 2, true, 200, 100) == 2)
check("boost response when accelerating", FlightMath.speedResponse(5, 3, 2, true, 100, 200) == 3)
check("normal response when accelerating", FlightMath.speedResponse(5, 3, 2, false, 100, 200) == 5)

-- stepSpeed ----------------------------------------------------------------

check("stepSpeed accelerates toward a higher target", (function()
	local s = FlightMath.stepSpeed(0, 100, 5, 3, 2, false, 1 / 60)
	return s > 0 and s < 100
end)())
check("stepSpeed decelerates toward a lower target", (function()
	local s = FlightMath.stepSpeed(100, 20, 5, 3, 2, false, 1 / 60)
	return s < 100 and s > 20
end)())
check("stepSpeed converges", (function()
	local s = 0
	for _ = 1, 1200 do
		s = FlightMath.stepSpeed(s, 105, 4.6, 3.2, 2.4, false, 1 / 60)
	end
	return near(s, 105, 0.5)
end)())
check("boost converges above cruise", (function()
	local s = 0
	for _ = 1, 1200 do
		s = FlightMath.stepSpeed(s, 245, 4.6, 3.2, 2.4, true, 1 / 60)
	end
	return near(s, 245, 0.5)
end)())
check("stepSpeed never goes negative", (function()
	local s = 5
	for _ = 1, 200 do
		s = FlightMath.stepSpeed(s, 0, 4.6, 3.2, 2.4, false, 1 / 60)
	end
	return s >= 0
end)())

-- roll ---------------------------------------------------------------------

check("targetRoll banks left when lateral is negative", FlightMath.targetRoll(-1, 1) > 0)
check("targetRoll banks right when lateral is positive", FlightMath.targetRoll(1, 1) < 0)
check("targetRoll is zero with no input", FlightMath.targetRoll(0, 1) == 0)
check("targetRoll respects max roll", near(math.abs(FlightMath.targetRoll(-5, 0.5)), 0.5))
check("targetRoll is antisymmetric", near(FlightMath.targetRoll(0.4, 1), -FlightMath.targetRoll(-0.4, 1)))

-- fov ----------------------------------------------------------------------

check("boost fov wins", FlightMath.targetFov(70, 78, 104, true, true) == 104)
check("cruise fov when moving", FlightMath.targetFov(70, 78, 104, false, true) == 78)
check("ground fov when idle", FlightMath.targetFov(70, 78, 104, false, false) == 70)
check("fov increases monotonically", (function()
	local ground = FlightMath.targetFov(70, 78, 104, false, false)
	local cruise = FlightMath.targetFov(70, 78, 104, false, true)
	local boost = FlightMath.targetFov(70, 78, 104, true, true)
	return ground < cruise and cruise < boost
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
