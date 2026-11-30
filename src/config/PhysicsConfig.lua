--!nolint
-- Phase 1 physics constants. Tune everything here.

local PhysicsConfig = {}

PhysicsConfig.Gravity = 196.2
PhysicsConfig.BallRadius = 1.0
PhysicsConfig.Drag = 0.0015 -- linear air drag coefficient (per second)
PhysicsConfig.Restitution = 0.65
PhysicsConfig.Friction = 0.7
PhysicsConfig.MagnusK = 0.03 -- Magnus force coefficient (curve/spin)

PhysicsConfig.Court = {
	Length = 60, -- along Z
	Width = 30, -- along X
	NetHeight = 7.5,
	AttackLine = 9, -- distance from net to the 3m line
	FloorY = 0.25,
	NetHalfThickness = 0.22,
	TapeHeight = 0.4,
	ServeZoneDepth = 6,
}

-- Action hit volumes (studs, spherical unless noted).
PhysicsConfig.Hitbox = {
	Bump = 9,
	Set = 8,
	Spike = 7,
	Dive = 5,
	JumpSet = 8,
	BlockX = 6.5,
	BlockZ = 4,
}

PhysicsConfig.InputBuffer = 0.12 -- seconds
PhysicsConfig.FixedDt = 1 / 60
PhysicsConfig.ChargeSpeed = 1.4 -- power bar fill/oscillation speed

return PhysicsConfig
