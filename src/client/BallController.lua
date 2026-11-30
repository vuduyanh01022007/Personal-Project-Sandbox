--!nolint
-- Client-side ball simulation for Phase 1 solo practice.
-- Owns the ball model, the landing ring, fixed-timestep physics and collisions.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PhysicsConfig = require(ReplicatedStorage.Config.PhysicsConfig)
local BallPhysics = require(ReplicatedStorage.Core.BallPhysics)

local C = PhysicsConfig.Court
local RADIUS = PhysicsConfig.BallRadius
local HALF_W = C.Width / 2
local HALF_L = C.Length / 2
local NET_TOP = C.FloorY + C.NetHeight
local TAPE_BOTTOM = NET_TOP - C.TapeHeight
local REST_Y = C.FloorY + RADIUS

local BallController = {}
BallController.__index = BallController

local function newPart(props, parent)
	local p = Instance.new("Part")
	p.Name = props.name or "Part"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = props.size or Vector3.new(1, 1, 1)
	p.Color = props.color or Color3.new(1, 1, 1)
	p.Material = props.material or Enum.Material.SmoothPlastic
	p.Transparency = props.transparency or 0
	p.Shape = props.shape or Enum.PartType.Block
	p.CFrame = CFrame.new(0, -100, 0)
	p.Parent = parent
	return p
end

local function createBallModel()
	local model = Instance.new("Model")
	model.Name = "Phase1Ball"

	local root = newPart({
		name = "Root",
		size = Vector3.new(RADIUS * 2, RADIUS * 2, RADIUS * 2),
		color = Color3.fromRGB(250, 250, 250),
		shape = Enum.PartType.Ball,
	}, model)

	newPart({
		name = "Band1",
		size = Vector3.new(RADIUS * 2 + 0.08, 0.28, 0.28),
		color = Color3.fromRGB(60, 150, 240),
	}, model)
	newPart({
		name = "Band2",
		size = Vector3.new(0.28, RADIUS * 2 + 0.08, 0.28),
		color = Color3.fromRGB(255, 140, 70),
	}, model)

	model.PrimaryPart = root
	model.Parent = workspace
	return model
end

local function createMarker()
	local model = Instance.new("Model")
	model.Name = "LandingMarker"

	local ring = newPart({
		name = "Ring",
		size = Vector3.new(0.08, 1, 1),
		color = Color3.fromRGB(120, 240, 220),
		material = Enum.Material.Neon,
		shape = Enum.PartType.Cylinder,
	}, model)

	local dot = newPart({
		name = "Dot",
		size = Vector3.new(0.6, 0.15, 0.6),
		color = Color3.fromRGB(255, 255, 255),
		material = Enum.Material.Neon,
		shape = Enum.PartType.Cylinder,
	}, model)

	model.PrimaryPart = ring
	model.Parent = workspace
	return { model = model, ring = ring, dot = dot }
end

function BallController.new()
	local self = setmetatable({}, BallController)
	self.state = BallPhysics.newState(Vector3.new(0, -100, 0))
	self.active = false
	self.acc = 0
	self.rotation = CFrame.new()
	self.model = createBallModel()
	self.marker = createMarker()
	self.model:PivotTo(CFrame.new(0, -100, 0))
	self.marker.model.Parent = workspace

	RunService.RenderStepped:Connect(function(dt)
		self:update(dt)
	end)
	return self
end

function BallController:spawn(pos, vel, spin, gravityScale)
	self.state = BallPhysics.newState(pos)
	self.state.vel = vel or Vector3.new()
	self.state.spin = spin or Vector3.new()
	self.state.gravityScale = gravityScale or 1
	self.active = true
	self.rotation = CFrame.new()
	self.model:PivotTo(CFrame.new(pos))
	self.marker.model.Visible = true
end

function BallController:park(pos)
	self.state = BallPhysics.newState(pos)
	self.active = false
	self.model:PivotTo(CFrame.new(pos))
	self.marker.model.Visible = false
end

function BallController:getPos()
	return self.state.pos
end

function BallController:getVel()
	return self.state.vel
end

function BallController:getHeight()
	return self.state.pos.Y - REST_Y
end

function BallController:isActive()
	return self.active
end

function BallController:applyHit(vel, spin, gravityScale)
	self.state.vel = vel
	self.state.spin = spin or Vector3.new()
	self.state.gravityScale = gravityScale or 1
	self.state.grounded = false
end

-- Handle the ball touching the net plane at z = 0 (swept between oldPos/newPos).
function BallController:resolveNet(oldPos)
	local s = self.state
	if (oldPos.Z < 0) == (s.pos.Z < 0) then
		return
	end
	local denom = s.pos.Z - oldPos.Z
	local t = denom ~= 0 and (-oldPos.Z / denom) or 0
	local cross = oldPos + (s.pos - oldPos) * t

	if math.abs(cross.X) > HALF_W + 0.5 then
		return
	end
	if cross.Y > NET_TOP then
		return -- clears the tape
	end
	if cross.Y < C.FloorY - 0.5 then
		return -- under the net (shouldn't normally happen)
	end

	if cross.Y >= TAPE_BOTTOM then
		-- Tape graze: slow down and pop up (net-cord roll).
		s.pos = Vector3.new(cross.X, NET_TOP + 0.15, cross.Z)
		s.vel = Vector3.new(s.vel.X * 0.5, math.abs(s.vel.Y) * 0.4 + 5, s.vel.Z * 0.3)
	else
		-- Mesh hit: deaden horizontal, drop on the hitter's side.
		local sign = oldPos.Z < 0 and -1 or 1
		s.pos = Vector3.new(cross.X, math.max(cross.Y, REST_Y), sign * (C.NetHalfThickness + RADIUS + 0.05))
		s.vel = Vector3.new(s.vel.X * 0.15, -2, sign * 2)
	end
end

function BallController:step(dt)
	if not self.active then
		return
	end
	local s = self.state
	local oldPos = s.pos
	BallPhysics.step(s, dt)

	-- Net.
	self:resolveNet(oldPos)

	-- Floor.
	if s.pos.Y <= REST_Y and s.vel.Y < 0 then
		s.pos = Vector3.new(s.pos.X, REST_Y, s.pos.Z)
		local e = PhysicsConfig.Restitution
		local f = PhysicsConfig.Friction
		s.vel = Vector3.new(s.vel.X * f, -s.vel.Y * e, s.vel.Z * f)
		s.spin = s.spin * 0.6
		if math.abs(s.vel.Y) < 2.5 then
			s.vel = Vector3.new(s.vel.X, 0, s.vel.Z)
		end
		if s.vel.Magnitude < 1 then
			s.vel = Vector3.new()
			s.grounded = true
		end
		if self.onFloor then
			local inBounds = math.abs(s.pos.X) <= HALF_W and math.abs(s.pos.Z) <= HALF_L
			self.onFloor(s.pos, inBounds)
		end
	end

	-- Stadium walls.
	local wallX = 23.5
	local wallZ = 39.5
	if math.abs(s.pos.X) > wallX then
		s.pos = Vector3.new(math.sign(s.pos.X) * wallX, s.pos.Y, s.pos.Z)
		s.vel = Vector3.new(-s.vel.X * 0.45, s.vel.Y, s.vel.Z)
	end
	if math.abs(s.pos.Z) > wallZ then
		s.pos = Vector3.new(s.pos.X, s.pos.Y, math.sign(s.pos.Z) * wallZ)
		s.vel = Vector3.new(s.vel.X, s.vel.Y, -s.vel.Z * 0.45)
	end
end

function BallController:update(dt)
	dt = math.min(dt, 0.1)

	if self.active then
		self.acc = self.acc + dt
		local steps = 0
		while self.acc >= PhysicsConfig.FixedDt and steps < 5 do
			self.acc = self.acc - PhysicsConfig.FixedDt
			self:step(PhysicsConfig.FixedDt)
			steps = steps + 1
		end

		-- Visual spin.
		local s = self.state
		local spin = s.spin
		if spin.Magnitude > 0.05 then
			self.rotation = self.rotation * CFrame.Angles(spin.X * dt, spin.Y * dt, spin.Z * dt)
		end
		self.model:PivotTo(CFrame.new(s.pos) * self.rotation)
	end

	self:updateMarker()
end

function BallController:updateMarker()
	local marker = self.marker
	if not self.active then
		marker.model.Visible = false
		return
	end
	marker.model.Visible = true

	local landing = BallPhysics.predictLanding(self.state, C.FloorY)
	local height = math.max(0, self.state.pos.Y - REST_Y)

	local diameter = 1.2 + math.clamp(height, 0, 30) * 0.12
	local alpha = math.clamp(0.15 + height * 0.02, 0.12, 0.82)

	local inBounds = math.abs(landing.X) <= HALF_W and math.abs(landing.Z) <= HALF_L
	local color = inBounds and Color3.fromRGB(120, 240, 220) or Color3.fromRGB(255, 90, 90)

	marker.ring.Size = Vector3.new(0.08, diameter, diameter)
	marker.ring.CFrame = CFrame.new(landing.X, C.FloorY + 0.04, landing.Z) * CFrame.Angles(0, 0, math.rad(90))
	marker.ring.Transparency = alpha
	marker.ring.Color = color

	marker.dot.CFrame = CFrame.new(landing.X, C.FloorY + 0.06, landing.Z) * CFrame.Angles(0, 0, math.rad(90))
	marker.dot.Transparency = math.clamp(alpha * 0.5, 0.05, 0.6)
	marker.dot.Color = color
end

return BallController
