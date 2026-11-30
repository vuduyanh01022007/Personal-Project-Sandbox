--!nolint
-- Custom deterministic ball physics. Pure math so it can run on client (solo)
-- or later on the server (multiplayer) unchanged.
--
-- State: { pos, vel, spin, gravityScale, grounded }
--   * spin is an angular-velocity vector used for the Magnus curve.
--   * gravityScale lets hits be floaty (sets ~0.8) or heavy (spikes ~1.25).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsConfig = require(ReplicatedStorage.Config.PhysicsConfig)

local BallPhysics = {}

local G = PhysicsConfig.Gravity

function BallPhysics.newState(pos)
	return {
		pos = pos or Vector3.new(),
		vel = Vector3.new(),
		spin = Vector3.new(),
		gravityScale = 1,
		grounded = false,
	}
end

-- Ballistic velocity to travel from `from` to `to` in `time` seconds, accounting
-- for gravityScale. (drag/magnus are ignored here; they add small in-flight tweaks)
function BallPhysics.arcVelocity(from, to, time, gravityScale)
	if not time or time <= 0 then
		time = 0.25
	end
	local gs = gravityScale or 1
	local v = (to - from) / time
	v = v + Vector3.new(0, 0.5 * G * gs * time, 0)
	return v
end

function BallPhysics.launch(state, from, to, time, gravityScale)
	state.pos = from
	state.vel = BallPhysics.arcVelocity(from, to, time, gravityScale)
	state.gravityScale = gravityScale or 1
	state.grounded = false
	return state
end

-- Apply an explicit velocity (used for bumps/serves where we want direct control).
function BallPhysics.setVelocity(state, vel, gravityScale)
	state.vel = vel
	state.gravityScale = gravityScale or 1
	state.grounded = false
end

-- Integrate one fixed step.
function BallPhysics.step(state, dt)
	-- Gravity.
	state.vel = state.vel - Vector3.new(0, G * state.gravityScale * dt, 0)

	-- Linear drag (only when fast, so slow balls settle naturally).
	local speed = state.vel.Magnitude
	if speed > 1 then
		local drag = math.clamp(PhysicsConfig.Drag * speed, 0, 0.5)
		state.vel = state.vel * (1 - drag * dt)
	end

	-- Magnus: a = k * (spin x velocity).
	if state.spin.Magnitude > 0.05 and speed > 0.5 then
		local accel = state.spin:Cross(state.vel) * PhysicsConfig.MagnusK
		state.vel = state.vel + accel * dt
	end

	state.pos = state.pos + state.vel * dt
end

-- Analytical solve for where the ball crosses the floor (ignores drag/Magnus,
-- which are small over one flight). O(1), safe to call every frame.
function BallPhysics.predictLanding(state, floorY, maxTime)
	local targetY = floorY + PhysicsConfig.BallRadius
	local y0 = state.pos.Y
	local vy = state.vel.Y
	local gs = state.gravityScale or 1
	local a = 0.5 * G * gs
	local c = targetY - y0
	local limit = maxTime or 6

	local t
	if a < 0.001 then
		t = limit
	else
		local disc = vy * vy - 4 * a * c
		if disc < 0 then
			t = limit
		else
			local root = math.sqrt(disc)
			t = (vy + root) / (2 * a)
			if t < 0 then
				t = (-vy + root) / (2 * a)
			end
			t = math.clamp(t, 0, limit)
		end
	end

	return Vector3.new(state.pos.X + state.vel.X * t, targetY, state.pos.Z + state.vel.Z * t), t
end

return BallPhysics
