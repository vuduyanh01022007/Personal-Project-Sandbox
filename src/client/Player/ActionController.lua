--!nolint
-- Phase 1 context-sensitive action state machine with input buffering,
-- hitbox checks, tilt spikes and TOO LOW / PERFECT timing evaluation.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local PhysicsConfig = require(ReplicatedStorage.Config.PhysicsConfig)
local BallPhysics = require(ReplicatedStorage.Core.BallPhysics)

local C = PhysicsConfig.Court
local HIT = PhysicsConfig.Hitbox
local NET_TOP = C.FloorY + C.NetHeight
local REST_Y = C.FloorY + PhysicsConfig.BallRadius

local ActionController = {}
ActionController.__index = ActionController

function ActionController.new(charCtrl, ball, hud)
	local self = setmetatable({}, ActionController)
	self.char = charCtrl
	self.ball = ball
	self.hud = hud

	self.charging = false
	self.power = 0
	self.chargeDir = 1
	self.buffered = nil
	self.divingUntil = 0
	self.blockUntil = 0
	self.keys = { W = false, A = false, S = false, D = false }

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.W then
			self.keys.W = true
		elseif k == Enum.KeyCode.A then
			self.keys.A = true
		elseif k == Enum.KeyCode.S then
			self.keys.S = true
		elseif k == Enum.KeyCode.D then
			self.keys.D = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local k = input.KeyCode
		if k == Enum.KeyCode.W then
			self.keys.W = false
		elseif k == Enum.KeyCode.A then
			self.keys.A = false
		elseif k == Enum.KeyCode.S then
			self.keys.S = false
		elseif k == Enum.KeyCode.D then
			self.keys.D = false
		end
	end)

	return self
end

function ActionController:aimFlat()
	local cam = workspace.CurrentCamera
	if cam then
		local look = cam.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.01 then
			return flat.Unit
		end
	end
	if self.char.hrp then
		local look = self.char.hrp.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.01 then
			return flat.Unit
		end
	end
	return Vector3.new(0, 0, 1)
end

-- The character's own facing (this is the camera forward while Shift Locked).
function ActionController:facingFlat()
	local hrp = self.char.hrp
	if hrp then
		local look = hrp.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.01 then
			return flat.Unit
		end
	end
	return Vector3.new(0, 0, 1)
end

function ActionController:vfx(pos, color, scale)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(1, 1, 1)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color or Color3.fromRGB(120, 240, 220)
	p.Transparency = 0.25
	p.CFrame = CFrame.new(pos)
	p.Parent = workspace
	local s = scale or 4
	TweenService:Create(p, TweenInfo.new(0.3), { Size = Vector3.new(s, s, s), Transparency = 1 }):Play()
	task.delay(0.32, function()
		if p then
			p:Destroy()
		end
	end)
end

function ActionController:ballInRange(radius, yOffset)
	if not self.ball:isActive() or not self.char.hrp then
		return false
	end
	local point = self.char.hrp.Position + Vector3.new(0, yOffset or 2, 0)
	return (self.ball:getPos() - point).Magnitude <= radius
end

function ActionController:buffer(kind, power)
	self.buffered = { kind = kind, power = power, time = os.clock() }
end

-- ===== Actions =====

function ActionController:tryBump(power, allowBuffer)
	if not self:ballInRange(HIT.Bump, 1.5) then
		if allowBuffer then
			self:buffer("bump", power)
		end
		return false
	end
	local dir = self:facingFlat()
	local horiz = dir * (power * 22)
	self.ball:applyHit(Vector3.new(horiz.X, 26, horiz.Z), Vector3.new(), 0.9)
	self:vfx(self.ball:getPos(), Color3.fromRGB(120, 240, 220), 3.5)
	self.hud:feedback(power < 0.18 and "SOFT POP" or "NICE RECEIVE")
	return true
end

function ActionController:trySet(allowBuffer)
	if not self:ballInRange(HIT.Set, 1.5) then
		if allowBuffer then
			self:buffer("set")
		end
		return false
	end
	local dir = self:facingFlat()
	local bp = self.ball:getPos()
	local target = Vector3.new(bp.X + dir.X * 6, C.FloorY + 13, bp.Z + dir.Z * 6)
	local vel = BallPhysics.arcVelocity(bp, target, 0.9, 0.8)
	self.ball:applyHit(vel, Vector3.new(), 0.8)
	self:vfx(bp, Color3.fromRGB(140, 200, 255), 3)
	self.hud:feedback("NICE SET")
	return true
end

function ActionController:tryJumpSet(allowBuffer)
	if not self:ballInRange(HIT.JumpSet, 2.5) then
		if allowBuffer then
			self:buffer("jumpset")
		end
		return false
	end
	local facing = self:facingFlat()
	local right = Vector3.new(0, 1, 0):Cross(facing)
	local tiltRight = (self.keys.D and 1 or 0) - (self.keys.A and 1 or 0)
	local tiltForward = (self.keys.W and 1 or 0) - (self.keys.S and 1 or 0)
	local dir = (facing + right * (tiltRight * 0.7) + facing * (tiltForward * 0.3)).Unit
	local bp = self.ball:getPos()
	local target = Vector3.new(bp.X + dir.X * 8, C.FloorY + 12, bp.Z + dir.Z * 8)
	local vel = BallPhysics.arcVelocity(bp, target, 0.85, 0.8)
	self.ball:applyHit(vel, Vector3.new(), 0.8)
	self:vfx(bp, Color3.fromRGB(180, 220, 255), 3)
	self.hud:feedback("SIDESET")
	return true
end

function ActionController:trySpike(allowBuffer)
	if not self:ballInRange(HIT.Spike, 2.5) then
		if allowBuffer then
			self:buffer("spike")
		end
		return false
	end

	local bp = self.ball:getPos()
	local facing = self:facingFlat()
	local right = Vector3.new(0, 1, 0):Cross(facing)
	local tiltRight = (self.keys.D and 1 or 0) - (self.keys.A and 1 or 0)
	local tiltForward = (self.keys.W and 1 or 0) - (self.keys.S and 1 or 0)

	local heightAbove = bp.Y - REST_Y
	local perfect = self.char.apexReached and heightAbove >= C.NetHeight - 2
	local tooLow = heightAbove < 3.5

	if tooLow then
		local weak = (facing + right * (tiltRight * 0.3)).Unit
		self.ball:applyHit(Vector3.new(weak.X * 6, 2, weak.Z * 6), Vector3.new(), 1)
		self:vfx(bp, Color3.fromRGB(255, 150, 90), 2.5)
		self.hud:feedback("TOO LOW")
		return true
	end

	-- Fire along the hitter's facing (tilted left/right by A/D; W steepens, S deepens).
	local dir = (facing + right * (tiltRight * 0.6)).Unit
	local distance = 10 - tiltForward * 3
	local target = Vector3.new(bp.X + dir.X * distance, C.FloorY, bp.Z + dir.Z * distance)
	local time = perfect and 0.26 or 0.30
	local gs = 1.25
	local vel = BallPhysics.arcVelocity(bp, target, time, gs)
	local dirRight = Vector3.new(0, 1, 0):Cross(dir)
	self.ball:applyHit(vel, dirRight * 12, gs)

	if perfect then
		self.char:shake(1.2)
		self:vfx(bp, Color3.fromRGB(255, 240, 160), 6)
		self.hud:feedback("PERFECT")
	else
		self:vfx(bp, Color3.fromRGB(120, 240, 220), 4)
		self.hud:feedback("SPIKE")
	end
	return true
end

function ActionController:doBlock()
	if self.char:isGrounded() then
		return
	end
	local hrp = self.char.hrp
	if math.abs(hrp.Position.Z) > 3.5 then
		return
	end
	self.blockUntil = os.clock() + 0.6
	self.hud:feedback("BLOCK READY")
end

function ActionController:doDive()
	local dir = self:facingFlat()
	local humanoid = self.char.humanoid
	if humanoid and humanoid.MoveDirection.Magnitude > 0.1 then
		local m = humanoid.MoveDirection
		dir = Vector3.new(m.X, 0, m.Z).Unit
	end
	if self.char:dive(dir) then
		self.divingUntil = os.clock() + 0.35
		self.hud:feedback("DIVE")
	end
end

-- ===== Input entry points =====

function ActionController:onLMBDown()
	if self.char:isGrounded() then
		self.charging = true
		self.power = 0
		self.chargeDir = 1
	else
		self:trySpike(true)
	end
end

function ActionController:onLMBUp()
	if self.charging then
		self.charging = false
		local power = self.power
		self.power = 0
		self:tryBump(power, true)
	end
end

function ActionController:onQ()
	if self.char:isGrounded() then
		self:trySet(true)
	else
		self:doBlock()
	end
end

function ActionController:onE()
	self:tryJumpSet(true)
end

function ActionController:onCtrl()
	if self.char:isGrounded() then
		self:doDive()
	end
end

-- ===== Per-frame =====

function ActionController:updateBuffered()
	local b = self.buffered
	if not b then
		return
	end
	if os.clock() - b.time > PhysicsConfig.InputBuffer then
		self.buffered = nil
		return
	end
	local ok = false
	if b.kind == "spike" then
		ok = self:trySpike(false)
	elseif b.kind == "set" then
		ok = self:trySet(false)
	elseif b.kind == "jumpset" then
		ok = self:tryJumpSet(false)
	elseif b.kind == "bump" then
		ok = self:tryBump(b.power, false)
	end
	if ok then
		self.buffered = nil
	end
end

function ActionController:updateBlock()
	if os.clock() >= self.blockUntil or not self.char.hrp then
		return
	end
	local bp = self.ball:getPos()
	local vel = self.ball:getVel()
	local p = self.char.hrp.Position
	local playerSide = (p.Z < 0) and -1 or 1
	local incoming = (playerSide == -1 and vel.Z < 0) or (playerSide == 1 and vel.Z > 0)

	if incoming
		and math.abs(bp.Z) < 2.5
		and math.abs(bp.X - p.X) < HIT.BlockX
		and bp.Y > NET_TOP - 1.5
		and bp.Y < NET_TOP + 6
	then
		self.ball:applyHit(Vector3.new(0, -7, playerSide * -12), Vector3.new(), 1.1)
		self.char:shake(0.8)
		self.hud:feedback("BLOCK!")
		self.blockUntil = 0
	end
end

function ActionController:updateDive()
	if os.clock() >= self.divingUntil or not self.char.hrp then
		return
	end
	local bp = self.ball:getPos()
	local p = self.char.hrp.Position
	if (bp - p).Magnitude <= HIT.Dive and bp.Y < C.FloorY + 4 then
		local netSign = (p.Z < 0) and 1 or -1
		self.ball:applyHit(Vector3.new(0, 30, -netSign * 6), Vector3.new(), 1)
		self.divingUntil = 0
		self.hud:feedback("NICE SAVE")
	end
end

function ActionController:update(dt)
	if self.charging then
		self.power = self.power + PhysicsConfig.ChargeSpeed * dt * self.chargeDir
		if self.power >= 1 then
			self.power = 1
			self.chargeDir = -1
		elseif self.power <= 0 then
			self.power = 0
			self.chargeDir = 1
		end
		self.hud:setPower(self.power, true)
	else
		self.hud:setPower(0, false)
	end

	self:updateBuffered()
	self:updateBlock()
	self:updateDive()
end

return ActionController
