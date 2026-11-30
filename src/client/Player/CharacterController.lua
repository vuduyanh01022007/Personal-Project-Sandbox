--!nolint
-- Phase 1 character controller: movement feel, air drift, dive, jump-apex
-- tracking, Shift Lock facing and screen shake.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local DefaultStats = require(ReplicatedStorage.Config.DefaultStats)
local PhysicsConfig = require(ReplicatedStorage.Config.PhysicsConfig)

local CharacterController = {}
CharacterController.__index = CharacterController

function CharacterController.new(stats)
	local self = setmetatable({}, CharacterController)
	self.stats = stats
	self.player = Players.LocalPlayer
	self.shiftLock = false
	self.diving = false
	self.recoverUntil = 0
	self.apexReached = false
	self.wasAirborne = false
	self.shakeUntil = 0
	self.shakeAmp = 0

	self:bindCharacter()
	self.player.CharacterAdded:Connect(function()
		self:bindCharacter()
	end)
	return self
end

function CharacterController:bindCharacter()
	local char = self.player.Character or self.player.CharacterAdded:Wait()
	self.character = char
	self.humanoid = char:WaitForChild("Humanoid", 10)
	self.hrp = char:WaitForChild("HumanoidRootPart", 10)
	if self.humanoid then
		self.humanoid.UseJumpPower = true
		self.humanoid.WalkSpeed = DefaultStats.walkSpeed(self.stats)
		self.humanoid.JumpPower = DefaultStats.jumpPower(self.stats)
	end
end

function CharacterController:isGrounded()
	if not self.humanoid then
		return false
	end
	return self.humanoid.FloorMaterial ~= Enum.Material.Air
end

function CharacterController:isAirborne()
	return not self:isGrounded()
end

function CharacterController:toggleShiftLock()
	self.shiftLock = not self.shiftLock
	if self.humanoid and not self.shiftLock then
		self.humanoid.AutoRotate = true
	end
	return self.shiftLock
end

function CharacterController:shake(intensity)
	self.shakeUntil = os.clock() + 0.25
	self.shakeAmp = intensity or 0.5
end

function CharacterController:dive(dir)
	if self.diving or not self:isGrounded() or not self.hrp then
		return false
	end
	self.diving = true
	local bv = Instance.new("BodyVelocity")
	bv.MaxForce = Vector3.new(1e5, 0, 1e5)
	bv.Velocity = Vector3.new(dir.X * 34, 0, dir.Z * 34)
	bv.Parent = self.hrp

	task.delay(0.32, function()
		if bv then
			bv:Destroy()
		end
		self.diving = false
		self.recoverUntil = os.clock() + 0.22
	end)
	return true
end

function CharacterController:update(dt)
	if not self.humanoid or not self.hrp or self.humanoid.Health <= 0 then
		return
	end

	local vel = self.hrp.AssemblyLinearVelocity
	local grounded = self:isGrounded()

	-- Jump apex tracking.
	if not grounded then
		if not self.wasAirborne then
			self.apexReached = false
		end
		if vel.Y <= 0 then
			self.apexReached = true
		end
	else
		self.apexReached = false
	end
	self.wasAirborne = not grounded
	self.heightAboveGround = self.hrp.Position.Y - PhysicsConfig.Court.FloorY

	-- Speed (slower briefly after a dive).
	if os.clock() < self.recoverUntil then
		self.humanoid.WalkSpeed = DefaultStats.walkSpeed(self.stats) * 0.5
	else
		self.humanoid.WalkSpeed = DefaultStats.walkSpeed(self.stats)
	end

	-- Air drift.
	if not grounded then
		local move = self.humanoid.MoveDirection
		if move.Magnitude > 0.1 then
			local target = move * DefaultStats.walkSpeed(self.stats)
			local horiz = Vector3.new(vel.X, 0, vel.Z)
			local alpha = math.clamp(dt * 4, 0, 1)
			local newHoriz = horiz + (Vector3.new(target.X, 0, target.Z) - horiz) * alpha
			self.hrp.AssemblyLinearVelocity = Vector3.new(newHoriz.X, vel.Y, newHoriz.Z)
		end
	end

	-- Shift Lock: face the camera's horizontal forward.
	if self.shiftLock then
		self.humanoid.AutoRotate = false
		local cam = workspace.CurrentCamera
		if cam then
			local look = cam.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 0.01 then
				flat = flat.Unit
				local p = self.hrp.Position
				self.hrp.CFrame = CFrame.lookAt(p, p + flat)
			end
		end
	end

	-- Screen shake.
	local now = os.clock()
	if now < self.shakeUntil then
		local k = (self.shakeUntil - now) / 0.25
		local amp = self.shakeAmp * k * 0.7
		self.humanoid.CameraOffset = Vector3.new((math.random() - 0.5) * amp, (math.random() - 0.5) * amp, 0)
	elseif self.humanoid.CameraOffset.Magnitude > 0.001 then
		self.humanoid.CameraOffset = Vector3.new()
	end
end

return CharacterController
