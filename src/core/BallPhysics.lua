--!nolint
-- Server-authoritative ball physics. Single source of truth for how the ball
-- moves, so every hit type and ability drives the SAME code path.
--
-- Trajectory model:
--   * A "launch" sets a ballistic velocity from A to B over a fixed time.
--   * `extraDown`  -> added constant downward acceleration (topspin drop on spikes).
--   * `curve`      -> constant lateral acceleration (bends the ball sideways).
--   * `float`      -> sinusoidal lateral acceleration (no-spin wobble / float serve).
--
-- This keeps each ability a small, tunable set of numbers rather than bespoke code.

local BallPhysics = {}

BallPhysics.Gravity = 196.2
BallPhysics.FIXED_DT = 1 / 60

-- Compute the launch velocity to fly from `from` to `to` in `time` seconds,
-- accounting for a constant extra downward acceleration `extraDown`.
function BallPhysics.arcVelocity(from, to, time, extraDown)
	if time <= 0 then
		time = 0.25
	end
	local g = BallPhysics.Gravity + (extraDown or 0)
	local v = (to - from) / time
	v = v + Vector3.new(0, 0.5 * g * time, 0)
	return v
end

-- opts: {
--   extraDown = number,  -- topspin/drop acceleration (studs/s^2)
--   curve     = number,  -- lateral acceleration (studs/s^2), 0 = straight
--   float     = number,  -- wobble amplitude (studs/s^2), 0 = none
-- }
function BallPhysics.launch(ball, from, to, time, opts)
	opts = opts or {}
	ball.pos = from
	ball.vel = BallPhysics.arcVelocity(from, to, time, opts.extraDown or 0)
	ball.extraDown = opts.extraDown or 0
	ball.curve = opts.curve or 0
	ball.float = opts.float or 0
	ball.floatPhase = 0
	ball.age = 0
end

-- Advance the ball by dt (physics only, no collisions).
function BallPhysics.step(ball, dt)
	ball.age = (ball.age or 0) + dt

	-- Gravity + topspin drop.
	ball.vel = ball.vel - Vector3.new(0, (BallPhysics.Gravity + ball.extraDown) * dt, 0)

	local horizontal = Vector3.new(ball.vel.X, 0, ball.vel.Z)
	local speed = horizontal.Magnitude
	if speed > 1 then
		local perp = Vector3.new(-horizontal.Z, 0, horizontal.X) / speed

		-- Constant lateral curve.
		if ball.curve ~= 0 then
			ball.vel = ball.vel + perp * ball.curve * dt
		end

		-- Float wobble: oscillating lateral acceleration.
		if ball.float ~= 0 then
			ball.floatPhase = ball.floatPhase + dt * 8
			ball.vel = ball.vel + perp * math.sin(ball.floatPhase) * ball.float * dt
		end
	end

	ball.pos = ball.pos + ball.vel * dt
end

-- Park the ball (resting, no motion) at a position.
function BallPhysics.park(ball, pos)
	ball.pos = pos
	ball.vel = Vector3.new(0, 0, 0)
	ball.extraDown = 0
	ball.curve = 0
	ball.float = 0
	ball.floatPhase = 0
	ball.age = 0
end

-- Estimate where the ball will land (horizontal only), for AI interception.
function BallPhysics.predictLanding(ball)
	if ball.vel.Y >= 0 then
		-- Rising or at apex: crude estimate from horizontal velocity.
		local horizontal = Vector3.new(ball.vel.X, 0, ball.vel.Z)
		if horizontal.Magnitude < 0.5 then
			return ball.pos
		end
		local t = math.sqrt((2 * (ball.pos.Y - 1)) / BallPhysics.Gravity) + 0.2
		return ball.pos + horizontal * t
	end

	-- Falling: solve remaining time to the floor.
	local a = 0.5 * BallPhysics.Gravity
	local b = -ball.vel.Y
	local c = 1 - ball.pos.Y
	local disc = b * b - 4 * a * c
	if disc < 0 then
		return ball.pos
	end
	local t = (-b + math.sqrt(disc)) / (2 * a)
	t = math.max(0, t)
	return ball.pos + Vector3.new(ball.vel.X * t, 0, ball.vel.Z * t)
end

return BallPhysics
