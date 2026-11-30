--!nolint
-- Phase 1 solo test harness bound to 1 / 2 / 3 / R.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsConfig = require(ReplicatedStorage.Config.PhysicsConfig)
local BallPhysics = require(ReplicatedStorage.Core.BallPhysics)

local C = PhysicsConfig.Court

local BallDispenser = {}
BallDispenser.__index = BallDispenser

function BallDispenser.new(ball, charCtrl, hud)
	local self = setmetatable({}, BallDispenser)
	self.ball = ball
	self.char = charCtrl
	self.hud = hud
	return self
end

function BallDispenser:forward()
	local hrp = self.char.hrp
	if not hrp then
		return Vector3.new(0, 0, 1)
	end
	local look = hrp.CFrame.LookVector
	local f = Vector3.new(look.X, 0, look.Z)
	if f.Magnitude < 0.01 then
		return Vector3.new(0, 0, 1)
	end
	return f.Unit
end

function BallDispenser:spawn(kind)
	local hrp = self.char.hrp
	if not hrp then
		return
	end
	local forward = self:forward()
	local side = (hrp.Position.Z < 0) and 1 or -1 -- direction toward the opponent

	if kind == 1 then
		-- Soft high ball in front for Jump + Spike + Tilt practice.
		local pos = hrp.Position + forward * 3 + Vector3.new(0, 7, 0)
		self.ball:spawn(pos, Vector3.new(0, 5, 0), Vector3.new(), 0.9)
		self.hud:feedback("HIGH SET TOSS")
	elseif kind == 2 then
		-- Fast incoming spike from over the net toward the player.
		local from = Vector3.new(0, C.FloorY + 11, side * 15)
		local target = Vector3.new(hrp.Position.X, C.FloorY, hrp.Position.Z)
		local vel = BallPhysics.arcVelocity(from, target, 0.65, 1.2)
		self.ball:spawn(from, vel, Vector3.new(10 * -side, 0, 0), 1.2)
		self.hud:feedback("INCOMING SPIKE")
	elseif kind == 3 then
		-- Gentle self toss in front for ground set / jump set practice.
		local pos = hrp.Position + forward * 2 + Vector3.new(0, 3, 0)
		self.ball:spawn(pos, Vector3.new(0, 18, 0), Vector3.new(), 1)
		self.hud:feedback("SELF TOSS")
	end
end

function BallDispenser:reset()
	local hrp = self.char.hrp
	if not hrp then
		return
	end
	local forward = self:forward()
	local pos = hrp.Position + forward * 2
	pos = Vector3.new(pos.X, C.FloorY + PhysicsConfig.BallRadius, pos.Z)
	self.ball:spawn(pos, Vector3.new(), Vector3.new(), 1)
	self.hud:feedback("BALL RESET")
end

return BallDispenser
