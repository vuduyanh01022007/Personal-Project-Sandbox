--!strict
-- Flight effects, each with a physical cause and a speed where it starts. Air
-- and dust are lit by the sun like the rest of the world. The wingtip
-- vortices off the hands and feet are faint and barely glow.
--
--   Ground dust     downwash from the body blows dust off the ground below,
--                   only within GroundDustHeight, in the ground's own colour
--   Wind streaks    the air is still and the body moves through it, so short
--                   streaks appear ahead and slide past, as long as one frame
--                   of motion blur (from 50 mph)
--   Wingtip vortices from 100 mph the arms are back and act as wings, so a
--                   thin ribbon of disturbed air twists off each hand and
--                   foot, like the contrail off a wing
--   Vapour collar   Prandtl-Glauert condensation forms around the shoulders
--                   just below the speed of sound (from 0.85 Mach)
--   Launch backwash the kick pushes air (and dust, near the ground) backward
--   Sonic boom      at Mach 1 the pressure waves pile up into a flat front
--                   that travels with the body and spreads at sound speed;
--                   condensation is left hanging in the air, and the wave
--                   reaches the ground after altitude / sound speed seconds
--   Landing         the impact throws dust (and debris when it is hard)
--   Notch           breaking the charge notch sends a small wave out
--
-- The controller creates one handle when flight starts, calls update every
-- frame, and destroys it on landing. One-shot effects live in the workspace
-- with their own cleanup, so they finish even after the handle is destroyed.

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local FlightVfx = {}

export type Signals = {
	state: "Hover" | "Fly" | "Charge" | "Dash",
	speed: number,
	velocity: Vector3,
	charge: number,
	mach: number,
	altitude: number,
	groundPosition: Vector3?,
	groundColor: Color3,
	cruiseSpeed: number,
	-- Degrees above level the body is steering, negative for a dive.
	climb: number,
	-- Crash recoil weight, 0 to 1 (unused by VFX, kept in the shared signals).
	crash: number,
	-- Jump takeoff weight, 0 to 1 (unused by VFX).
	jump: number,
}

export type Handle = {
	update: (Signals, dt: number) -> (),
	launch: (direction: Vector3, speed: number, grounded: boolean, charge: number, ground: GroundSample?) -> (),
	sonicBoom: (direction: Vector3, stage: number, ground: GroundSample?, enhanced: boolean?) -> (),
	notchBreak: (direction: Vector3) -> (),
	land: (impactSpeed: number) -> (),
	getShake: () -> Vector3,
	destroy: () -> (),
}

export type Config = {
	Vapour: Color3,
	DustGrey: Color3,
	DustGreyMix: number,
	DustTexture: string,
	SmokeTexture: string,
	GroundDustHeight: number,
	GroundDustRate: number,
	StreakMinSpeed: number,
	StreakMaxSpeed: number,
	StreakCount: number,
	StreakRate: number,
	StreakLifetime: number,
	StreakOpacity: number,
	CollarStartMach: number,
	ShockSegments: number,
	SoundSpeed: number,
	ShockLifetime: number,
	BoomGroundHeight: number,
	BoomShake: number,
	BoomShakeDuration: number,
	ChargeShake: number,
	MaxDebris: number,
	TrailColor: Color3,
	TrailMinSpeed: number,
	TrailFadeInSpeed: number,
	TrailFullSpeed: number,
	TrailLifetimeMin: number,
	TrailLifetimeMax: number,
	TrailWidthMin: number,
	TrailWidthMax: number,
	TrailOpacity: number,
	TrailGlow: number,
	TrailTwistRate: number,
	SteerTrailFullSpeed: number,
	ClimbTrailStart: number,
	ClimbTrailFull: number,
	ClimbTrailMinSpeed: number,
	ClimbTrailColor: Color3,
	ClimbTrailGlow: number,
	ClimbTrailRate: number,
	DiveTrailStart: number,
	DiveTrailFull: number,
	DiveTrailMinSpeed: number,
	DiveTrailCore: Color3,
	DiveTrailColor: Color3,
	DiveTrailGlow: number,
	DiveTrailRate: number,
	ExplosionSoundId: string,
	ExplosionWhooshId: string,
	ExplosionSoundVolume: number,
	ExplosionSubVolume: number,
	ExplosionSubSpeed: number,
	ExplosionPunchVolume: number,
	ExplosionCrackVolume: number,
	ExplosionWhooshVolume: number,
	ExplosionRolloffMin: number,
	ExplosionRolloffMax: number,
	ExplosionTailDelay: number,
	ExplosionTailSpeed: number,
	ExplosionTailVolume: number,
	MeteorCallSoundId: string,
	MeteorCallShimmerId: string,
	MeteorCallVolume: number,
	MeteorCallShimmerVolume: number,
	MeteorCallFadeIn: number,
	MeteorCallHold: number,
	MeteorCallFadeOut: number,
	-- Reality break: an all-bass cue built from the heavy impact sample,
	-- pitched far down and filtered so only the sub survives.
	RealityBassSoundId: string,
	RealityBassVolume: number,
	RealityBassSpeed: number,
	RealitySubSpeed: number,
	RealityFinalVolume: number,
	RealityFinalSpeed: number,
	LightningBoltHeight: number,
	LightningBoltSegments: number,
	LightningBoltWidth: number,
	LightningBoltJitter: number,
	LightningBoltBranches: number,
	LightningBoltBranchLength: number,
	LightningBoltColor: Color3,
	LightningBoltCoreColor: Color3,
	LightningBoltLifetime: number,
	LightningFlashColor: Color3,
	LightningFlashBrightness: number,
	LightningFlashRange: number,
	LightningExplosionMagnitude: number,
	LightningMarkColor: Color3,
	LightningMarkLifetime: number,
	LightningShakeNear: number,
	LightningShakeFar: number,
	LightningShakeDistance: number,
	ExplosionFireCount: number,
	ExplosionSmokeCount: number,
	ExplosionSparkCount: number,
	ExplosionFireSize: number,
	ExplosionFlashBrightness: number,
	ExplosionFlashRange: number,
	SonicBoomSoundId: string,
	SonicBoomZipId: string,
	SonicBoomPowerupId: string,
	SonicBoomSoundVolume: number,
	SonicBoomZipVolume: number,
	SonicBoomPowerupVolume: number,
	SonicBoomRolloffMin: number,
	SonicBoomRolloffMax: number,
	BoomFireCount: number,
	BoomFireSpeed: number,
	BoomFireLifetime: number,
	BoomFireSize: number,
	BoomFireColor: Color3,
	BoomFireCore: Color3,
	BoomFireballSize: number,
	BoomFireballDistance: number,
	NotchShake: number,
	NotchShockSpeed: number,
	NotchShockLifetime: number,
}

-- A ground reading taken at the moment an effect fires, so delayed callbacks
-- keep the event's sample instead of a stale or resampled one.
export type GroundSample = {
	altitude: number,
	position: Vector3?,
	color: Color3,
}

-- One ribbon on a hand or a foot. The two attachments sit either side of the
-- limb, so their distance is the ribbon's width.
type Limb = { trail: Trail, left: Attachment, right: Attachment, phase: number }

local TRAIL_PARTS = { "RightHand", "LeftHand", "RightFoot", "LeftFoot", "Right Arm", "Left Arm", "Right Leg", "Left Leg" }

type Streak = { part: Part, born: number, active: boolean, startTransparency: number }

local function smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

local function makePart(parent: Instance, name: string, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Transparency = 1
	part.Parent = parent
	return part
end

local function makeEmitter(parent: Instance, texture: string): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture
	emitter.LightEmission = 0
	emitter.LightInfluence = 1
	emitter.Rate = 0
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-40, 40)
	emitter.Parent = parent
	return emitter
end

local function sizeSequence(from: number, to: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, from),
		NumberSequenceKeypoint.new(1, to),
	})
end

local function fadeSequence(from: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, from),
		NumberSequenceKeypoint.new(1, 1),
	})
end

-- A one-shot emitter host in the workspace that removes itself.
local function burstHost(cframe: CFrame, size: Vector3, lifetime: number): Part
	local host = makePart(workspace, "VfxBurst", size)
	host.CFrame = cframe
	Debris:AddItem(host, lifetime)
	return host
end

-- Dust thrown outward along the ground in a ring.
local function dustRing(config: Config, position: Vector3, color: Color3, count: number, speed: NumberRange, radius: number)
	local host = burstHost(CFrame.new(position + Vector3.new(0, 0.4, 0)), Vector3.new(radius * 2, 0.4, radius * 2), 2)
	local emitter = makeEmitter(host, config.DustTexture)
	emitter.Shape = Enum.ParticleEmitterShape.Cylinder
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	emitter.Lifetime = NumberRange.new(0.7, 1.3)
	emitter.Speed = speed
	emitter.Drag = 3
	emitter.Acceleration = Vector3.new(0, 3, 0)
	emitter.Size = sizeSequence(3, 9)
	emitter.Transparency = fadeSequence(0.5)
	emitter.Color = ColorSequence.new(color)
	emitter:Emit(count)
end

-- Chunks of ground knocked loose by a hard push or impact.
local function debris(config: Config, position: Vector3, color: Color3, count: number, upward: number)
	local chunkColor = color:Lerp(Color3.new(0, 0, 0), 0.25)
	for _ = 1, math.min(count, config.MaxDebris) do
		local size = 0.35 + math.random() * 0.45
		local chunk = makePart(workspace, "Debris", Vector3.new(size, size * 0.8, size))
		chunk.Anchored = false
		chunk.Massless = true
		chunk.Transparency = 0
		chunk.Material = Enum.Material.Slate
		chunk.Color = chunkColor
		local angle = math.random() * math.pi * 2
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		chunk.CFrame = CFrame.new(position + outward * (0.5 + math.random()) + Vector3.new(0, 0.5, 0))
		chunk.AssemblyLinearVelocity = outward * (10 + math.random() * 15) + Vector3.new(0, upward * (0.6 + math.random() * 0.4), 0)
		chunk.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 20
		Debris:AddItem(chunk, 1.6)
	end
end

-- A flat shock front perpendicular to the flight path. At Mach 1 the pressure
-- waves pile up on the body, so the front moves with it while it spreads at
-- sound speed.
local function shockFront(
	config: Config,
	follow: BasePart,
	direction: Vector3,
	color: Color3,
	lifetime: number?,
	waveSpeed: number?
)
	local forward = if direction.Magnitude > 0.001 then direction.Unit else Vector3.new(0, 0, -1)
	local right = forward:Cross(Vector3.new(0, 1, 0))
	right = if right.Magnitude < 0.001 then Vector3.new(1, 0, 0) else right.Unit
	local up = right:Cross(forward).Unit

	local model = Instance.new("Model")
	model.Name = "ShockFront"
	model.Parent = workspace

	local segments: { Part } = {}
	for _ = 1, config.ShockSegments do
		local segment = makePart(model, "Segment", Vector3.new(0.3, 0.3, 1))
		segment.Color = color
		table.insert(segments, segment)
	end

	local start = os.clock()
	local span = lifetime or config.ShockLifetime
	local wave = waveSpeed or config.SoundSpeed
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		local age = os.clock() - start
		if age >= span or not follow.Parent then
			connection:Disconnect()
			model:Destroy()
			return
		end
		local progress = age / span
		local radius = 4 + wave * age
		local centre = follow.Position
		local arc = 2 * math.pi * radius / config.ShockSegments * 0.75
		local thickness = 0.4 * (1 - progress * 0.6)
		for index, segment in segments do
			local angle = (index - 1) / config.ShockSegments * math.pi * 2
			local offset = right * (math.cos(angle) * radius) + up * (math.sin(angle) * radius)
			local tangent = right * -math.sin(angle) + up * math.cos(angle)
			segment.Size = Vector3.new(thickness, thickness, arc)
			segment.CFrame = CFrame.lookAt(centre + offset, centre + offset + tangent)
			segment.Transparency = 0.3 + 0.7 * progress
		end
	end)
end

-- Explosions stack several copies of the same sample, so a compressor and a
-- low shelf glue them into one loud hit instead of a thin, clipped pile.
local explosionGroup: SoundGroup? = nil

local function getExplosionGroup(): SoundGroup
	if explosionGroup and explosionGroup.Parent then
		return explosionGroup
	end
	local existing = SoundService:FindFirstChild("ExplosionMaster")
	if existing and existing:IsA("SoundGroup") then
		explosionGroup = existing
		return existing
	end

	local group = Instance.new("SoundGroup")
	group.Name = "ExplosionMaster"
	group.Volume = 1.25

	local compressor = Instance.new("CompressorSoundEffect")
	compressor.Threshold = -12
	compressor.Ratio = 3
	compressor.Attack = 0.004
	compressor.Release = 0.2
	compressor.GainMakeup = 2
	compressor.Parent = group

	local equalizer = Instance.new("EqualizerSoundEffect")
	equalizer.LowGain = 5
	equalizer.MidGain = 0
	equalizer.HighGain = -2
	equalizer.Parent = group

	group.Parent = SoundService
	explosionGroup = group
	return group
end

local function playExplosionSound(position: Vector3, scale: number, kind: string, config: Config)
	local host = makePart(workspace, "ExplosionSound", Vector3.new(0.1, 0.1, 0.1))
	host.CFrame = CFrame.new(position)
	local group = getExplosionGroup()

	local function layer(id: string, volume: number, speed: number, lowShelf: number?): Sound?
		if id == "" then
			return nil
		end
		local sound = Instance.new("Sound")
		sound.SoundId = id
		-- A big hit can ask for more than the engine plays; clamp so the mix
		-- stays controlled and the compressor does the loudness work.
		sound.Volume = math.clamp(volume * scale, 0, 10)
		sound.PlaybackSpeed = speed
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = config.ExplosionRolloffMin
		sound.RollOffMaxDistance = config.ExplosionRolloffMax
		sound.SoundGroup = group
		sound.Parent = host
		if lowShelf then
			-- Pitched-down copies keep too much of the original's crack; cut
			-- the highs so the layer reads as weight, not slow motion.
			local filter = Instance.new("EqualizerSoundEffect")
			filter.LowGain = lowShelf
			filter.MidGain = -3
			filter.HighGain = -24
			filter.Parent = sound
		end
		sound:Play()
		return sound
	end

	-- Full body, deep sub, mid punch, short crack, then the air whoosh.
	layer(config.ExplosionSoundId, config.ExplosionSoundVolume, 0.72)
	layer(
		config.ExplosionSoundId,
		config.ExplosionSoundVolume * config.ExplosionSubVolume,
		config.ExplosionSubSpeed,
		10
	)
	layer(config.ExplosionSoundId, config.ExplosionSoundVolume * config.ExplosionPunchVolume, 0.95)
	layer(config.ExplosionSoundId, config.ExplosionSoundVolume * config.ExplosionCrackVolume, 1.65)
	layer(config.ExplosionWhooshId, config.ExplosionSoundVolume * config.ExplosionWhooshVolume, 0.8)

	-- The biggest hits roll on after the first crack: a slow, low aftershock
	-- that makes a strike feel like it has mass.
	local big = kind == "enhanced" or kind == "asteroid" or kind == "lightning"
	if big then
		task.delay(config.ExplosionTailDelay, function()
			if host.Parent == nil then
				return
			end
			layer(
				config.ExplosionSoundId,
				config.ExplosionSoundVolume * config.ExplosionTailVolume,
				config.ExplosionTailSpeed,
				12
			)
		end)
	end

	Debris:AddItem(host, if big then 10 else 6)
end

-- One voice of the sonic boom. The host part carries the rolloff, so a boom
-- fired at altitude still reaches the player instead of cutting off.
local function sonicVoice(host: BasePart, id: string, volume: number, speed: number, delay: number, config: Config)
	local function play()
		if host.Parent == nil then
			return
		end
		local sound = Instance.new("Sound")
		sound.SoundId = id
		sound.Volume = volume
		sound.PlaybackSpeed = speed
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = config.SonicBoomRolloffMin
		sound.RollOffMaxDistance = config.SonicBoomRolloffMax
		sound.SoundGroup = getExplosionGroup()
		sound.Parent = host
		sound:Play()
	end
	if delay > 0 then
		task.delay(delay, play)
	else
		play()
	end
end

local function sonicBoomFire(config: Config, rootPart: BasePart, direction: Vector3, stage: number, enhanced: boolean)
	local power = if enhanced then 3 else if stage >= 2 then 1.5 else 1
	local forward = if direction.Magnitude > 0.001 then direction.Unit else Vector3.new(0, 0, -1)
	local origin = rootPart.Position + forward * 4
	local host = burstHost(CFrame.lookAt(origin, origin + forward), Vector3.new(1, 1, 1), 1.2)
	local fire = makeEmitter(host, config.SmokeTexture)
	fire.EmissionDirection = Enum.NormalId.Front
	fire.SpreadAngle = Vector2.new(18, 18)
	fire.Lifetime = NumberRange.new(0.3, config.BoomFireLifetime)
	fire.Speed = NumberRange.new(config.BoomFireSpeed * 0.7 * power, config.BoomFireSpeed * 1.3 * power)
	fire.Drag = 1.5
	fire.Size = sizeSequence(config.BoomFireSize * 0.35 * power, config.BoomFireSize * power)
	fire.Transparency = fadeSequence(0.05)
	fire.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, config.BoomFireCore),
		ColorSequenceKeypoint.new(0.45, config.BoomFireColor),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 20, 0)),
	})
	fire.LightEmission = 1
	fire.LightInfluence = 0
	fire:Emit(math.floor(config.BoomFireCount * power))

	local glow = makePart(workspace, "BoomGlow", Vector3.new(1, 1, 1))
	glow.CFrame = CFrame.new(origin)
	local light = Instance.new("PointLight")
	light.Color = config.BoomFireColor
	light.Range = 45 * power
	light.Brightness = 5 * power
	light.Parent = glow
	TweenService:Create(light, TweenInfo.new(0.5), { Brightness = 0 }):Play()
	Debris:AddItem(glow, 0.6)

	if enhanced then
		local ball = makePart(workspace, "BoomFireball", Vector3.new(1, 1, 1))
		ball.Shape = Enum.PartType.Ball
		ball.Material = Enum.Material.Neon
		ball.Color = config.BoomFireColor
		ball.Transparency = 0.1
		ball.Size = Vector3.new(config.BoomFireballSize, config.BoomFireballSize, config.BoomFireballSize)
		ball.CFrame = CFrame.new(rootPart.Position + forward * 8)
		local trail = makeEmitter(ball, config.SmokeTexture)
		trail.EmissionDirection = Enum.NormalId.Back
		trail.Rate = 160
		trail.Lifetime = NumberRange.new(0.25, 0.55)
		trail.Speed = NumberRange.new(20, 55)
		trail.Drag = 2
		trail.Size = sizeSequence(config.BoomFireSize * 0.5, config.BoomFireSize * 1.4)
		trail.Transparency = fadeSequence(0.2)
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, config.BoomFireCore),
			ColorSequenceKeypoint.new(0.5, config.BoomFireColor),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 20, 0)),
		})
		trail.LightEmission = 1
		trail.LightInfluence = 0
		TweenService:Create(ball, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(rootPart.Position + forward * config.BoomFireballDistance),
			Size = Vector3.new(config.BoomFireballSize * 2.2, config.BoomFireballSize * 2.2, config.BoomFireballSize * 2.2),
			Transparency = 1,
		}):Play()
		Debris:AddItem(ball, 0.7)
	end
end

function FlightVfx.explode(position: Vector3, magnitude: number, kind: string, config: Config)
	local scale = math.clamp(magnitude, 0.6, 4)
	local isLightning = kind == "lightning"
	if kind == "enhanced" then
		scale *= 2.2
	elseif kind == "asteroid" then
		-- A sky asteroid is the biggest effect in the game.
		scale *= 3.2
	end
	playExplosionSound(position, scale, kind, config)

	local flash = makePart(workspace, "ExplosionFlash", Vector3.new(1, 1, 1))
	flash.CFrame = CFrame.new(position)
	local light = Instance.new("PointLight")
	light.Color = if isLightning then config.LightningFlashColor else Color3.fromRGB(255, 170, 80)
	light.Brightness = config.ExplosionFlashBrightness * scale
	light.Range = config.ExplosionFlashRange * scale
	light.Parent = flash
	TweenService:Create(light, TweenInfo.new(0.35), { Brightness = 0 }):Play()
	Debris:AddItem(flash, 0.45)

	local core = makePart(workspace, "ExplosionCore", Vector3.new(1, 1, 1))
	core.Shape = Enum.PartType.Ball
	core.Material = Enum.Material.Neon
	core.Color = if isLightning then config.LightningBoltCoreColor else Color3.fromRGB(255, 190, 90)
	core.Transparency = 0.1
	core.Size = Vector3.new(5, 5, 5) * scale
	core.CFrame = CFrame.new(position)
	TweenService:Create(core, TweenInfo.new(0.3), {
		Size = Vector3.new(22, 22, 22) * scale,
		Transparency = 1,
	}):Play()
	Debris:AddItem(core, 0.35)

	local host = burstHost(CFrame.new(position), Vector3.new(1, 1, 1), 3)
	local fire = makeEmitter(host, config.SmokeTexture)
	fire.Shape = Enum.ParticleEmitterShape.Sphere
	fire.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	fire.Lifetime = NumberRange.new(0.5, 1.1)
	fire.Speed = NumberRange.new(70 * scale, 140 * scale)
	fire.Drag = 2.5
	fire.Size = sizeSequence(config.ExplosionFireSize * 0.35 * scale, config.ExplosionFireSize * scale)
	fire.Transparency = fadeSequence(0.05)
	fire.Color = if isLightning
		then ColorSequence.new({
			ColorSequenceKeypoint.new(0, config.LightningBoltCoreColor),
			ColorSequenceKeypoint.new(0.45, config.LightningBoltColor),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(80, 120, 200)),
		})
		else ColorSequence.new({
			ColorSequenceKeypoint.new(0, config.BoomFireCore),
			ColorSequenceKeypoint.new(0.4, config.BoomFireColor),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 20, 0)),
		})
	fire.LightEmission = 1
	fire.LightInfluence = 0
	fire:Emit(math.floor(config.ExplosionFireCount * scale))

	local smoke = makeEmitter(host, config.SmokeTexture)
	smoke.Shape = Enum.ParticleEmitterShape.Sphere
	smoke.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	smoke.Lifetime = NumberRange.new(1.0, 2.0)
	smoke.Speed = NumberRange.new(20 * scale, 45 * scale)
	smoke.Drag = 4
	smoke.Size = sizeSequence(config.ExplosionFireSize * 0.6 * scale, config.ExplosionFireSize * 1.6 * scale)
	smoke.Transparency = fadeSequence(0.55)
	smoke.Color = ColorSequence.new(
		if isLightning then Color3.fromRGB(42, 54, 84) else Color3.fromRGB(60, 55, 52)
	)
	smoke.LightEmission = 0
	smoke:Emit(math.floor(config.ExplosionSmokeCount * scale))

	local sparks = makeEmitter(host, config.DustTexture)
	sparks.Shape = Enum.ParticleEmitterShape.Sphere
	sparks.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	sparks.Speed = NumberRange.new(90 * scale, 180 * scale)
	sparks.Drag = 1
	sparks.Lifetime = NumberRange.new(0.3, 0.7)
	sparks.Size = sizeSequence(0.4 * scale, 1.2 * scale)
	sparks.Color = ColorSequence.new(if isLightning then config.LightningBoltColor else config.BoomFireCore)
	sparks.LightEmission = 1
	sparks:Emit(math.floor(config.ExplosionSparkCount * scale))

	local ring = makePart(workspace, "ExplosionRing", Vector3.new(0.4, 2, 2))
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = if isLightning then config.LightningBoltColor else Color3.fromRGB(255, 220, 170)
	ring.Transparency = 0.35
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2)
	TweenService:Create(ring, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.4, config.ExplosionFireSize * 2.2 * scale, config.ExplosionFireSize * 2.2 * scale),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.6)
end

-- The meteor call is a global choir swell rather than a positional sound: the
-- sky itself is answering, so every player hears it at the same strength.
local meteorGroup: SoundGroup? = nil
local meteorCallEndsAt = 0

local function getMeteorGroup(): SoundGroup
	if meteorGroup and meteorGroup.Parent then
		return meteorGroup
	end
	local existing = SoundService:FindFirstChild("MeteorCallMaster")
	if existing and existing:IsA("SoundGroup") then
		meteorGroup = existing
		return existing
	end

	local group = Instance.new("SoundGroup")
	group.Name = "MeteorCallMaster"
	group.Volume = 1

	-- A long cathedral tail and an airy top make the choir feel huge.
	local reverb = Instance.new("ReverbSoundEffect")
	reverb.DecayTime = 7
	reverb.Density = 0.92
	reverb.Diffusion = 1
	reverb.DryLevel = -6
	reverb.WetLevel = -2
	reverb.Parent = group

	local equalizer = Instance.new("EqualizerSoundEffect")
	equalizer.LowGain = -2
	equalizer.MidGain = 1
	equalizer.HighGain = 4
	equalizer.Parent = group

	group.Parent = SoundService
	meteorGroup = group
	return group
end

local function meteorVoice(
	id: string,
	volume: number,
	speed: number,
	riseTo: number?,
	fadeIn: number,
	hold: number,
	fadeOut: number,
	group: SoundGroup
)
	if id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = 0
	sound.PlaybackSpeed = speed
	sound.SoundGroup = group
	sound.Parent = SoundService
	sound:Play()

	TweenService:Create(sound, TweenInfo.new(fadeIn, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		Volume = volume,
	}):Play()
	if riseTo then
		-- The shimmer climbs while the rock falls, so the call keeps rising.
		TweenService:Create(sound, TweenInfo.new(fadeIn + hold, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
			PlaybackSpeed = riseTo,
		}):Play()
	end

	task.delay(fadeIn + hold, function()
		if sound.Parent == nil then
			return
		end
		local fade = TweenService:Create(sound, TweenInfo.new(fadeOut, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
			Volume = 0,
		})
		fade:Play()
		fade.Completed:Connect(function()
			sound:Destroy()
		end)
	end)
end

function FlightVfx.asteroidCall(size: number, config: Config)
	-- One call at a time; a second cast while the choir is still ringing would
	-- stack voices into a mush.
	local now = os.clock()
	local length = config.MeteorCallFadeIn + config.MeteorCallHold + config.MeteorCallFadeOut
	if now < meteorCallEndsAt then
		return
	end
	meteorCallEndsAt = now + length

	local group = getMeteorGroup()
	local sizeScale = math.clamp(size / 40, 0.85, 1.3)
	local volume = config.MeteorCallVolume * sizeScale

	-- A pair of high, airy voices that rise through the fall: sparks
	-- gathering in the dark before the blast. The choir pad sits far below
	-- them as a whisper of body only.
	meteorVoice(
		config.MeteorCallShimmerId,
		volume,
		1.15,
		1.6,
		config.MeteorCallFadeIn,
		config.MeteorCallHold,
		config.MeteorCallFadeOut,
		group
	)
	meteorVoice(
		config.MeteorCallShimmerId,
		volume * config.MeteorCallShimmerVolume,
		1.18,
		1.55,
		config.MeteorCallFadeIn + 0.25,
		config.MeteorCallHold,
		config.MeteorCallFadeOut + 0.1,
		group
	)
	meteorVoice(
		config.MeteorCallSoundId,
		volume * 0.3,
		0.9,
		nil,
		config.MeteorCallFadeIn + 0.3,
		config.MeteorCallHold,
		config.MeteorCallFadeOut,
		group
	)
end

-- A soft blue ring marks the area the barrage is about to rake.
function FlightVfx.lightningMark(position: Vector3, radius: number, config: Config)
	local mark = makePart(workspace, "LightningMark", Vector3.new(0.2, radius * 2, radius * 2))
	mark.Shape = Enum.PartType.Cylinder
	mark.Material = Enum.Material.Neon
	mark.Color = config.LightningMarkColor
	mark.Transparency = 0.55
	mark.CFrame = CFrame.new(Vector3.new(position.X, 0.3, position.Z)) * CFrame.Angles(0, 0, math.pi / 2)
	TweenService:Create(
		mark,
		TweenInfo.new(config.LightningMarkLifetime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(0.2, radius * 2.4, radius * 2.4),
			Transparency = 1,
		}
	):Play()
	Debris:AddItem(mark, config.LightningMarkLifetime + 0.1)
end

local function addLightningPath(
	from: Vector3,
	to: Vector3,
	width: number,
	segments: number,
	config: Config,
	rng: Random
)
	local points: { Vector3 } = { from }
	for index = 1, segments - 1 do
		local t = index / segments
		local point = from:Lerp(to, t)
		-- The ends stay put while the middle whips from side to side.
		local taper = math.sin(t * math.pi)
		point += Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1))
			* config.LightningBoltJitter
			* taper
		table.insert(points, point)
	end
	table.insert(points, to)

	for index = 1, #points - 1 do
		local a = points[index]
		local b = points[index + 1]
		local length = (b - a).Magnitude
		if length > 0.1 then
			local segment = makePart(workspace, "LightningBolt", Vector3.new(width, width, length))
			segment.Material = Enum.Material.Neon
			segment.Color = config.LightningBoltColor
			segment.Transparency = 0
			segment.CFrame = CFrame.lookAt((a + b) * 0.5, b)
			Debris:AddItem(segment, config.LightningBoltLifetime)
			TweenService:Create(
				segment,
				TweenInfo.new(config.LightningBoltLifetime, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Transparency = 1 }
			):Play()
		end
	end
	return points
end

-- One bolt. The jagged main path falls from the cloud layer to the point that
-- was actually hit, with a few branches peeling off it. The contact itself is
-- the shared explosion, tinted electric white by explode().
function FlightVfx.lightningStrike(position: Vector3, normal: Vector3, _kind: string, config: Config)
	local rng = Random.new()
	local top = position + Vector3.new(0, config.LightningBoltHeight, 0)
	local points = addLightningPath(top, position, config.LightningBoltWidth, config.LightningBoltSegments, config, rng)

	for _ = 1, config.LightningBoltBranches do
		if #points > 4 then
			local index = rng:NextInteger(2, #points - 2)
			local start = points[index]
			local offset = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1.4, -0.4), rng:NextNumber(-1, 1))
			if offset.Magnitude < 0.01 then
				offset = Vector3.new(0, -1, 0)
			end
			local finish = start
				+ offset.Unit * config.LightningBoltBranchLength * rng:NextNumber(0.6, 1.2)
			if finish.Y < position.Y then
				finish = Vector3.new(finish.X, position.Y + 8, finish.Z)
			end
			addLightningPath(start, finish, config.LightningBoltWidth * 0.65, 5, config, rng)
		end
	end

	local contact = makePart(workspace, "LightningContact", Vector3.new(1, 1, 1))
	contact.Shape = Enum.PartType.Ball
	contact.Material = Enum.Material.Neon
	contact.Color = config.LightningBoltCoreColor
	contact.Transparency = 0
	contact.CFrame = CFrame.new(position + normal * 0.5)
	local light = Instance.new("PointLight")
	light.Color = config.LightningFlashColor
	light.Brightness = config.LightningFlashBrightness
	light.Range = config.LightningFlashRange
	light.Parent = contact
	TweenService:Create(light, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Brightness = 0,
	}):Play()
	TweenService:Create(contact, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(44, 44, 44),
		Transparency = 1,
	}):Play()
	Debris:AddItem(contact, 0.32)

	FlightVfx.explode(position, config.LightningExplosionMagnitude, "lightning", config)
end

-- The warning spark: a bright point high above the target and a thin pillar
-- of light down to it, so players know exactly where the rock will land.
function FlightVfx.asteroidIncoming(sparkPosition: Vector3, markPosition: Vector3, size: number, config: Config)
	local sparkSize = 12 + size * 0.15

	local spark = makePart(workspace, "AsteroidSpark", Vector3.new(sparkSize, sparkSize, sparkSize))
	spark.Shape = Enum.PartType.Ball
	spark.Material = Enum.Material.Neon
	spark.Color = Color3.fromRGB(255, 252, 240)
	spark.Transparency = 0
	spark.CFrame = CFrame.new(sparkPosition)
	spark.CanCollide = false
	spark.CanQuery = false
	spark.CanTouch = false

	-- A soft outer halo turns the point into a visible bloom in the dark sky.
	local halo = makePart(workspace, "AsteroidSparkHalo", Vector3.new(sparkSize * 1.25, sparkSize * 1.25, sparkSize * 1.25))
	halo.Shape = Enum.PartType.Ball
	halo.Material = Enum.Material.Neon
	halo.Color = Color3.fromRGB(255, 176, 90)
	halo.Transparency = 0.32
	halo.CFrame = CFrame.new(sparkPosition)
	halo.CanCollide = false
	halo.CanQuery = false
	halo.CanTouch = false

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 226, 160)
	light.Brightness = 250
	light.Range = 500 + size * 4
	light.Parent = spark

	-- A screen-space flash makes the spark visible even through buildings.
	local flash = Instance.new("BillboardGui")
	flash.Name = "AsteroidSparkMark"
	flash.Size = UDim2.fromOffset(260, 260)
	flash.AlwaysOnTop = true
	flash.LightInfluence = 0
	flash.MaxDistance = 5000
	flash.Parent = spark
	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromScale(1, 1)
	dot.BackgroundColor3 = Color3.fromRGB(255, 246, 214)
	dot.BackgroundTransparency = 0.04
	dot.BorderSizePixel = 0
	dot.Parent = flash
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = dot
	TweenService:Create(dot, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromScale(2.2, 2.2),
		BackgroundTransparency = 1,
	}):Play()

	TweenService:Create(spark, TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(sparkSize * 1.5, sparkSize * 1.5, sparkSize * 1.5),
		Transparency = 1,
	}):Play()
	TweenService:Create(halo, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(sparkSize * 1.8, sparkSize * 1.8, sparkSize * 1.8),
		Transparency = 1,
	}):Play()
	TweenService:Create(light, TweenInfo.new(1.6), { Brightness = 0 }):Play()
	Debris:AddItem(spark, 1.7)
	Debris:AddItem(halo, 1.7)

	-- A dim pillar marks the ground the rock will hit.
	local markHeight = 280
	local beam = makePart(workspace, "AsteroidMark", Vector3.new(markHeight, 4 + size * 0.1, 4 + size * 0.1))
	beam.Shape = Enum.PartType.Cylinder
	beam.Material = Enum.Material.Neon
	beam.Color = Color3.fromRGB(255, 120, 70)
	beam.Transparency = 0.62
	beam.CFrame = CFrame.new(markPosition + Vector3.new(0, markHeight * 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	TweenService:Create(beam, TweenInfo.new(0.65), { Transparency = 1 }):Play()
	Debris:AddItem(beam, 0.75)

	-- A short shower of embers around the spark.
	local host = burstHost(CFrame.new(sparkPosition), Vector3.new(2, 2, 2), 2)
	local embers = makeEmitter(host, config.SmokeTexture)
	embers.Shape = Enum.ParticleEmitterShape.Sphere
	embers.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	embers.Lifetime = NumberRange.new(0.4, 0.9)
	embers.Speed = NumberRange.new(20, 55)
	embers.Drag = 1.5
	embers.Size = sizeSequence(1, 3 + size * 0.05)
	embers.Transparency = fadeSequence(0.1)
	embers.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 235, 170)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 90, 30)),
	})
	embers.LightEmission = 1
	embers:Emit(28)
end

function FlightVfx.attach(character: Model, rootPart: BasePart, config: Config): Handle
	local worldFolder = Instance.new("Folder")
	worldFolder.Name = "FlightVfx"
	worldFolder.Parent = workspace

	local function dustColor(signals: Signals): Color3
		return signals.groundColor:Lerp(config.DustGrey, config.DustGreyMix)
	end

	-- Prefer the event's own ground sample; fall back to the last frame's.
	local function groundOf(ground: GroundSample?, signals: Signals?): (number?, Vector3?, Color3?)
		if ground then
			return ground.altitude, ground.position, ground.color
		end
		if signals then
			return signals.altitude, signals.groundPosition, signals.groundColor
		end
		return nil, nil, nil
	end

	-- Ground dust host, moved to the ground point under the body each frame.
	local dustHost = makePart(worldFolder, "GroundDust", Vector3.new(8, 0.4, 8))
	local groundDust = makeEmitter(dustHost, config.DustTexture)
	groundDust.Shape = Enum.ParticleEmitterShape.Cylinder
	groundDust.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	groundDust.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	groundDust.Lifetime = NumberRange.new(0.6, 1.1)
	groundDust.Speed = NumberRange.new(8, 16)
	groundDust.Drag = 2.5
	groundDust.Acceleration = Vector3.new(0, 2, 0)
	groundDust.Size = sizeSequence(2.5, 7)
	groundDust.Transparency = fadeSequence(0.6)

	-- Vapour collar around the shoulders, welded so it travels with the body.
	local collar = makePart(worldFolder, "VapourCollar", Vector3.new(3.4, 0.5, 3.4))
	collar.Anchored = false
	collar.Massless = true
	collar.CFrame = rootPart.CFrame * CFrame.new(0, 0.8, 0)
	local collarWeld = Instance.new("WeldConstraint")
	collarWeld.Part0 = collar
	collarWeld.Part1 = rootPart
	collarWeld.Parent = collar
	local vapour = makeEmitter(collar, config.SmokeTexture)
	vapour.Shape = Enum.ParticleEmitterShape.Cylinder
	vapour.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	vapour.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	vapour.LockedToPart = true
	vapour.Lifetime = NumberRange.new(0.18, 0.28)
	vapour.Speed = NumberRange.new(1, 2)
	vapour.Size = sizeSequence(1.4, 2.2)
	vapour.Color = ColorSequence.new(config.Vapour)
	vapour.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	vapour.FlipbookMode = Enum.ParticleFlipbookMode.OneShot

	-- Wind streak pool.
	local streaks: { Streak } = {}
	for _ = 1, config.StreakCount do
		local part = makePart(worldFolder, "WindStreak", Vector3.new(0.07, 0.07, 1))
		part.Color = config.Vapour
		table.insert(streaks, { part = part, born = 0, active = false, startTransparency = 1 })
	end
	local streakBudget = 0

	-- Wingtip vortices off the hands and feet.
	local limbs: { Limb } = {}
	for _, partName in TRAIL_PARTS do
		local part = character:FindFirstChild(partName)
		if not part or not part:IsA("BasePart") then
			continue
		end
		local left = Instance.new("Attachment")
		left.Name = "TrailLeft"
		left.Parent = part
		local right = Instance.new("Attachment")
		right.Name = "TrailRight"
		right.Parent = part

		local trail = Instance.new("Trail")
		trail.Name = "SpeedTrail"
		trail.Attachment0 = left
		trail.Attachment1 = right
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(240, 248, 255)),
			ColorSequenceKeypoint.new(1, config.TrailColor),
		})
		trail.Transparency = fadeSequence(1)
		-- The ribbon thins out along its length like a wake, so the old end
		-- that trails past the camera stays a thin line.
		trail.WidthScale = sizeSequence(1, 0.05)
		trail.LightEmission = config.TrailGlow
		trail.LightInfluence = 0.6
		trail.FaceCamera = true
		trail.MinLength = 0.05
		trail.Lifetime = config.TrailLifetimeMin
		trail.Enabled = false
		trail.Parent = part
		table.insert(limbs, { trail = trail, left = left, right = right, phase = #limbs * 1.3 })
	end

	-- Steering trails: a bright wind ribbon while climbing, a burning meteor
	-- tail while diving. Both ride the body, so they are left behind along the
	-- path instead of hanging in the air.
	local steerInstances: { Instance } = {}

	local function makeSteerTrail(name: string, color: ColorSequence, glow: number, width: number): Trail
		local left = Instance.new("Attachment")
		left.Name = name .. "Left"
		left.Position = Vector3.new(-width, 0, 0)
		left.Parent = rootPart
		local right = Instance.new("Attachment")
		right.Name = name .. "Right"
		right.Position = Vector3.new(width, 0, 0)
		right.Parent = rootPart

		local trail = Instance.new("Trail")
		trail.Name = name
		trail.Attachment0 = left
		trail.Attachment1 = right
		trail.Color = color
		trail.Transparency = fadeSequence(1)
		trail.WidthScale = sizeSequence(1, 0.1)
		trail.LightEmission = glow
		trail.LightInfluence = 0.5
		trail.FaceCamera = true
		trail.MinLength = 0.05
		trail.Lifetime = 0.5
		trail.Enabled = false
		trail.Parent = rootPart

		table.insert(steerInstances, left)
		table.insert(steerInstances, right)
		table.insert(steerInstances, trail)
		return trail
	end

	local climbTrail = makeSteerTrail("ClimbTrail", ColorSequence.new(config.ClimbTrailColor), config.ClimbTrailGlow, 1)
	local diveTrail = makeSteerTrail(
		"DiveTrail",
		ColorSequence.new({
			ColorSequenceKeypoint.new(0, config.DiveTrailCore),
			ColorSequenceKeypoint.new(0.35, config.DiveTrailColor),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(110, 26, 0)),
		}),
		config.DiveTrailGlow,
		1.2
	)

	local function makeSteerEmitter(
		name: string,
		texture: string,
		color: ColorSequence,
		lightEmission: number,
		speed: NumberRange,
		size: NumberSequence,
		lifetime: NumberRange
	): ParticleEmitter
		local emitter = makeEmitter(rootPart, texture)
		emitter.Name = name
		emitter.EmissionDirection = Enum.NormalId.Back
		emitter.SpreadAngle = Vector2.new(12, 12)
		emitter.Lifetime = lifetime
		emitter.Speed = speed
		emitter.Drag = 1.5
		emitter.Size = size
		emitter.Transparency = fadeSequence(0.25)
		emitter.Color = color
		emitter.LightEmission = lightEmission
		emitter.LightInfluence = if lightEmission >= 1 then 0 else 1
		emitter.Rate = 0
		table.insert(steerInstances, emitter)
		return emitter
	end

	local climbEmitter = makeSteerEmitter(
		"ClimbWind",
		config.DustTexture,
		ColorSequence.new(config.ClimbTrailColor),
		config.ClimbTrailGlow,
		NumberRange.new(30, 60),
		sizeSequence(0.7, 2),
		NumberRange.new(0.22, 0.42)
	)

	local diveEmitter = makeSteerEmitter(
		"DiveFire",
		config.SmokeTexture,
		ColorSequence.new({
			ColorSequenceKeypoint.new(0, config.DiveTrailCore),
			ColorSequenceKeypoint.new(0.5, config.DiveTrailColor),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 20, 0)),
		}),
		1,
		NumberRange.new(18, 44),
		sizeSequence(1.6, 4.4),
		NumberRange.new(0.35, 0.7)
	)
	diveEmitter.Drag = 2.5
	diveEmitter.Acceleration = Vector3.new(0, 4, 0)

	local emberEmitter = makeSteerEmitter(
		"DiveEmbers",
		config.DustTexture,
		ColorSequence.new(config.DiveTrailCore),
		1,
		NumberRange.new(40, 80),
		sizeSequence(0.25, 0.5),
		NumberRange.new(0.25, 0.5)
	)
	emberEmitter.SpreadAngle = Vector2.new(30, 30)
	emberEmitter.Drag = 0.5
	emberEmitter.LightInfluence = 0

	local diveLight = Instance.new("PointLight")
	diveLight.Name = "DiveGlow"
	diveLight.Color = config.DiveTrailColor
	diveLight.Range = 28
	diveLight.Brightness = 0
	diveLight.Enabled = false
	diveLight.Parent = rootPart
	table.insert(steerInstances, diveLight)

	local function steerStrength(angle: number, startAngle: number, fullAngle: number, minSpeed: number, speed: number): number
		if angle <= startAngle then
			return 0
		end
		local speedFactor = smooth((speed - minSpeed) / (config.SteerTrailFullSpeed - minSpeed))
		local angleFactor = smooth((angle - startAngle) / (fullAngle - startAngle))
		return angleFactor * speedFactor
	end

	local function updateSteerTrails(signals: Signals)
		local climbStrength = steerStrength(
			math.max(signals.climb, 0),
			config.ClimbTrailStart,
			config.ClimbTrailFull,
			config.ClimbTrailMinSpeed,
			signals.speed
		)
		local diveStrength = steerStrength(
			math.max(-signals.climb, 0),
			config.DiveTrailStart,
			config.DiveTrailFull,
			config.DiveTrailMinSpeed,
			signals.speed
		)

		local climbing = climbStrength > 0.03
		climbTrail.Enabled = climbing
		climbEmitter.Rate = config.ClimbTrailRate * climbStrength
		if climbing then
			climbTrail.Transparency = fadeSequence(0.45 + 0.5 * (1 - climbStrength))
		end

		local diving = diveStrength > 0.03
		diveTrail.Enabled = diving
		diveEmitter.Rate = config.DiveTrailRate * diveStrength
		emberEmitter.Rate = config.DiveTrailRate * 0.5 * diveStrength
		if diving then
			diveTrail.Transparency = fadeSequence(0.15 + 0.65 * (1 - diveStrength))
		end

		diveLight.Enabled = diveStrength > 0.08
		diveLight.Brightness = 2.4 * diveStrength
	end

	local function updateTrails(signals: Signals)
		local on = signals.speed >= config.TrailMinSpeed
		local fadeIn = smooth((signals.speed - config.TrailMinSpeed) / config.TrailFadeInSpeed)
		local share = smooth((signals.speed - config.TrailMinSpeed) / (config.TrailFullSpeed - config.TrailMinSpeed))
		local halfWidth = config.TrailWidthMin + (config.TrailWidthMax - config.TrailWidthMin) * share
		local lifetime = config.TrailLifetimeMin + (config.TrailLifetimeMax - config.TrailLifetimeMin) * share
		local transparency = fadeSequence(1 - config.TrailOpacity * fadeIn)
		local now = os.clock()
		for _, limb in limbs do
			limb.trail.Enabled = on
			if on then
				limb.trail.Lifetime = lifetime
				limb.trail.Transparency = transparency
				-- The two ends of the ribbon turn round the limb's long axis.
				local angle = now * config.TrailTwistRate + limb.phase
				local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * halfWidth
				limb.left.Position = -offset
				limb.right.Position = offset
			end
		end
	end

	local latest: Signals? = nil
	local alive = true

	local shakeStart = 0
	local shakeEnd = 0
	local shakeAmplitude = 0

	local function startShake(amplitude: number, duration: number)
		local now = os.clock()
		local remaining = 0
		if now < shakeEnd then
			local left = (shakeEnd - now) / (shakeEnd - shakeStart)
			remaining = shakeAmplitude * left * left
		end
		if amplitude >= remaining then
			shakeStart = now
			shakeEnd = now + duration
			shakeAmplitude = amplitude
		end
	end

	local function spawnStreak(signals: Signals)
		local direction = signals.velocity.Unit
		local right = direction:Cross(Vector3.new(0, 1, 0))
		right = if right.Magnitude < 0.001 then Vector3.new(1, 0, 0) else right.Unit
		local up = right:Cross(direction).Unit
		for _, streak in streaks do
			if streak.active then
				continue
			end
			local angle = math.random() * math.pi * 2
			local radius = 3 + math.random() * 6
			local ahead = 4 + math.random() * 12
			local position = rootPart.Position
				+ direction * ahead
				+ (right * math.cos(angle) + up * math.sin(angle)) * radius
			local intensity = smooth((signals.speed - config.StreakMinSpeed) / (config.StreakMaxSpeed - config.StreakMinSpeed))
			streak.part.Size = Vector3.new(0.05, 0.05, signals.speed / 30)
			streak.part.CFrame = CFrame.lookAt(position, position + direction)
			streak.startTransparency = 1 - config.StreakOpacity * (0.5 + 0.5 * intensity)
			streak.part.Transparency = streak.startTransparency
			streak.born = os.clock()
			streak.active = true
			return true
		end
		return false
	end

	local function updateStreaks(signals: Signals, dt: number)
		local now = os.clock()
		for _, streak in streaks do
			if not streak.active then
				continue
			end
			local age = (now - streak.born) / config.StreakLifetime
			if age >= 1 then
				streak.active = false
				streak.part.Transparency = 1
			else
				streak.part.Transparency = streak.startTransparency + (1 - streak.startTransparency) * age
			end
		end

		if signals.speed <= config.StreakMinSpeed or signals.velocity.Magnitude < 1 then
			return
		end
		local intensity = smooth((signals.speed - config.StreakMinSpeed) / (config.StreakMaxSpeed - config.StreakMinSpeed))
		streakBudget += config.StreakRate * (0.15 + 0.85 * intensity) * dt
		-- A long frame can bank more credits than the pool has slots; the
		-- excess is dropped instead of scanning a full pool every frame.
		local wanted = math.floor(streakBudget)
		streakBudget -= wanted
		for _ = 1, wanted do
			if not spawnStreak(signals) then
				break
			end
		end
	end

	local function updateGroundDust(signals: Signals)
		local ground = signals.groundPosition
		if not ground or signals.altitude >= config.GroundDustHeight then
			groundDust.Rate = 0
			return
		end
		local height = math.max(signals.altitude, 0)
		local closeness = 1 - height / config.GroundDustHeight
		local radius = 4 + 0.4 * height
		dustHost.Size = Vector3.new(radius * 2, 0.4, radius * 2)
		dustHost.CFrame = CFrame.new(ground + Vector3.new(0, 0.4, 0))
		groundDust.Color = ColorSequence.new(dustColor(signals))
		groundDust.Rate = config.GroundDustRate
			* closeness
			* (0.4 + signals.speed / signals.cruiseSpeed)
			* (1 + signals.charge)
	end

	local function updateVapour(signals: Signals)
		local strength = smooth((signals.mach - config.CollarStartMach) / (1 - config.CollarStartMach))
		vapour.Rate = 120 * strength
		vapour.Transparency = fadeSequence(0.35 + 0.6 * (1 - strength))
	end

	return {
		update = function(signals: Signals, dt: number)
			if not alive then
				return
			end
			latest = signals
			updateGroundDust(signals)
			updateVapour(signals)
			updateStreaks(signals, dt)
			updateTrails(signals)
			updateSteerTrails(signals)
		end,

		launch = function(
			direction: Vector3,
			speed: number,
			grounded: boolean,
			charge: number,
			sample: GroundSample?
		)
			if not alive then
				return
			end
			local altitude, gpos, gcolor = groundOf(sample, latest)
			local position = rootPart.Position
			local nearGround = altitude ~= nil and altitude < config.GroundDustHeight
			local color = if nearGround and gcolor then gcolor:Lerp(config.DustGrey, config.DustGreyMix) else config.Vapour

			-- Newton's third law: the kick pushes air backward.
			local host = burstHost(CFrame.lookAt(position, position - direction), Vector3.new(2, 2, 2), 2)
			local backwash = makeEmitter(host, if nearGround then config.DustTexture else config.SmokeTexture)
			backwash.EmissionDirection = Enum.NormalId.Front
			backwash.SpreadAngle = Vector2.new(22, 22)
			backwash.Lifetime = NumberRange.new(0.4, 0.8)
			backwash.Speed = NumberRange.new(25, 55)
			backwash.Drag = 3.5
			backwash.Size = sizeSequence(1.8, 6)
			backwash.Transparency = fadeSequence(0.55)
			backwash.Color = ColorSequence.new(color)
			if not nearGround then
				backwash.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
				backwash.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
			end
			backwash:Emit(math.min(60, math.floor(8 + speed / 10)))

			if grounded and altitude and gpos and gcolor then
				dustRing(config, gpos, gcolor:Lerp(config.DustGrey, config.DustGreyMix), math.floor(10 + 40 * charge), NumberRange.new(18, 38), 2)
				debris(config, gpos, gcolor, math.floor(config.MaxDebris * charge + 0.5), 55)
				startShake(0.25 * charge, 0.25)
			end
		end,

		-- The charge broke through its notch: a short tremor and a small wave.
		notchBreak = function(direction: Vector3)
			if not alive then
				return
			end
			shockFront(config, rootPart, direction, config.Vapour, config.NotchShockLifetime, config.NotchShockSpeed)
			startShake(config.NotchShake, 0.2)
		end,

		-- stage is 1 for the first boom and 2 for the second, which is harder
		-- on every count: a second wave a beat later, more vapour, a bigger
		-- shake.
		sonicBoom = function(direction: Vector3, stage: number, sample: GroundSample?, enhanced: boolean?)
			if not alive then
				return
			end
			local position = rootPart.Position
			-- The boom is heard where it formed: a fast rush, a hard explosion
			-- and, for the enhanced boom, a rising power-up shriek.
			local soundHost = makePart(workspace, "SonicBoomSound", Vector3.new(0.1, 0.1, 0.1))
			soundHost.CFrame = CFrame.new(position)
			local isEnhanced = enhanced == true
			local body = config.SonicBoomSoundVolume * (if isEnhanced then 1.55 elseif stage >= 2 then 1.15 else 1)
			sonicVoice(soundHost, config.SonicBoomSoundId, body, if isEnhanced then 0.85 else 1.15, 0, config)
			sonicVoice(
				soundHost,
				config.SonicBoomZipId,
				config.SonicBoomZipVolume * (if isEnhanced then 1.35 elseif stage >= 2 then 1.15 else 1),
				if isEnhanced then 1 else 1.35,
				0.02,
				config
			)
			sonicVoice(
				soundHost,
				config.ExplosionSoundId,
				config.ExplosionSoundVolume * (if isEnhanced then 1.1 else 0.7),
				if isEnhanced then 0.42 else 0.5,
				0,
				config
			)
			if stage >= 2 then
				sonicVoice(soundHost, config.SonicBoomZipId, config.SonicBoomZipVolume * 0.8, 1.55, 0.12, config)
			end
			if isEnhanced then
				sonicVoice(soundHost, config.SonicBoomPowerupId, config.SonicBoomPowerupVolume, 1, 0.04, config)
				sonicVoice(soundHost, config.SonicBoomSoundId, body * 0.7, 0.62, 0.18, config)
			end
			Debris:AddItem(soundHost, if isEnhanced then 8 else 6)
			shockFront(config, rootPart, direction, config.Vapour)
			sonicBoomFire(config, rootPart, direction, stage, enhanced == true)
			if stage >= 2 then
				task.delay(0.12, function()
					-- The second front belongs to the one-shot effect: flight
					-- teardown must not cancel it, it only needs the body.
					if rootPart.Parent then
						shockFront(config, rootPart, direction, config.Vapour)
					end
				end)
			end

			-- Condensation left hanging in the still air where the wave formed.
			local host = burstHost(CFrame.new(position), Vector3.new(2, 2, 2), 2)
			local puff = makeEmitter(host, config.SmokeTexture)
			puff.Shape = Enum.ParticleEmitterShape.Sphere
			puff.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
			puff.Lifetime = NumberRange.new(0.5, 0.9)
			puff.Speed = NumberRange.new(50, 70)
			puff.Drag = 4
			puff.Size = sizeSequence(3, 9)
			puff.Transparency = fadeSequence(0.45)
			puff.Color = ColorSequence.new(config.Vapour)
			puff.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
			puff.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
			puff:Emit(if stage >= 2 then 75 else 40)

			-- The pressure wave reaches the ground after travelling down at
			-- sound speed. The event's own ground sample is kept for the delay.
			local altitude, gpos, gcolor = groundOf(sample, latest)
			if altitude and gpos and gcolor and altitude < config.BoomGroundHeight then
				local color = gcolor:Lerp(config.DustGrey, config.DustGreyMix)
				task.delay(math.max(altitude, 0) / config.SoundSpeed, function()
					dustRing(config, gpos, color, 30, NumberRange.new(30, 50), 4)
				end)
			end

			startShake(config.BoomShake * (if enhanced then 2.5 elseif stage >= 2 then 1.6 else 1), config.BoomShakeDuration)
		end,

		land = function(impactSpeed: number)
			local signals = latest
			local ground = signals and signals.groundPosition
			if signals and ground then
				local count = math.floor(math.min(60, 10 + 0.4 * impactSpeed))
				local spread = 8 + 0.25 * impactSpeed
				dustRing(config, ground, dustColor(signals), count, NumberRange.new(spread * 0.6, spread), 1.5)
				if impactSpeed > 80 then
					debris(config, ground, signals.groundColor, math.floor((impactSpeed - 80) / 10) + 3, 30)
				end
			end
			startShake(math.min(0.6, 0.004 * impactSpeed), 0.3)
		end,

		getShake = function(): Vector3
			local now = os.clock()
			local shake = Vector3.zero
			if now < shakeEnd then
				local left = (shakeEnd - now) / (shakeEnd - shakeStart)
				local magnitude = shakeAmplitude * left * left
				local t = (now - shakeStart) * 46
				shake = Vector3.new(math.sin(t), math.cos(t * 1.3), math.sin(t * 0.7)) * magnitude
			end
			-- Straining muscles: the view trembles with the body.
			local signals = latest
			if alive and signals and signals.state == "Charge" then
				local strain = config.ChargeShake * signals.charge * signals.charge
				local t = now * 18
				shake += Vector3.new(math.noise(t, 1), math.noise(t, 2), 0) * 2 * strain
			end
			return shake
		end,

		destroy = function()
			if not alive then
				return
			end
			alive = false
			for _, limb in limbs do
				limb.trail:Destroy()
				limb.left:Destroy()
				limb.right:Destroy()
			end
			for _, instance in steerInstances do
				instance:Destroy()
			end
			worldFolder:Destroy()
		end,
	}
end

-- The final light explosion: a white-gold shell that blooms past the buildings
-- and a point light that lights the whole neighbourhood.
function FlightVfx.lightBurst(position: Vector3, radius: number, config: Config)
	local size = math.max(radius, 40) * 2
	local shell = makePart(workspace, "LightBurst", Vector3.new(12, 12, 12))
	shell.Shape = Enum.PartType.Ball
	shell.Material = Enum.Material.Neon
	shell.Color = Color3.fromRGB(255, 252, 236)
	shell.Transparency = 0.05
	shell.CanCollide = false
	shell.CanQuery = false
	shell.CanTouch = false
	shell.Anchored = true
	shell.CFrame = CFrame.new(position)
	shell.TopSurface = Enum.SurfaceType.Smooth
	shell.BottomSurface = Enum.SurfaceType.Smooth

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 248, 214)
	light.Brightness = 22
	light.Range = math.max(radius * 1.6, 200)
	light.Parent = shell

	TweenService:Create(shell, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(size, size, size),
		Transparency = 1,
	}):Play()
	TweenService:Create(light, TweenInfo.new(0.7), {
		Brightness = 0,
		Range = 0,
	}):Play()
	Debris:AddItem(shell, 0.9)

	local flash = makePart(workspace, "LightBurstFlash", Vector3.new(2, 2, 2))
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.fromRGB(255, 255, 255)
	flash.Transparency = 0
	flash.CanCollide = false
	flash.CanQuery = false
	flash.Anchored = true
	flash.CFrame = CFrame.new(position)
	TweenService:Create(flash, TweenInfo.new(0.22), { Transparency = 1, Size = Vector3.new(40, 40, 40) }):Play()
	Debris:AddItem(flash, 0.3)

	for _ = 1, 3 do
		local ring = makePart(workspace, "LightBurstRing", Vector3.new(8, 1, 8))
		ring.Shape = Enum.PartType.Cylinder
		ring.Material = Enum.Material.Neon
		ring.Color = Color3.fromRGB(255, 250, 228)
		ring.Transparency = 0.15
		ring.CanCollide = false
		ring.CanQuery = false
		ring.Anchored = true
		ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2)
		local target = math.max(radius, 40) * 1.2
		TweenService:Create(ring, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(target, 1, target),
			Transparency = 1,
		}):Play()
		Debris:AddItem(ring, 0.75)
	end
end

function FlightVfx.realityBass(position: Vector3, final: boolean, config: Config)
	local host = makePart(workspace, "RealityBass", Vector3.new(0.1, 0.1, 0.1))
	local group = getMeteorGroup()

	local function layer(speed: number, volume: number, heavy: boolean)
		local sound = Instance.new("Sound")
		sound.SoundId = config.RealityBassSoundId
		sound.Volume = math.clamp(volume, 0, 10)
		sound.PlaybackSpeed = speed
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 30
		sound.RollOffMaxDistance = 1800
		sound.SoundGroup = group

		-- Strip the mids and highs and push the lows hard, so the cue lands as
		-- a sub-bass thump rather than a normal explosion.
		local eq = Instance.new("EqualizerSoundEffect")
		eq.LowGain = if heavy then 14 else 9
		eq.MidGain = if heavy then -28 else -18
		eq.HighGain = if heavy then -80 else -48
		eq.Parent = sound

		sound.Parent = host
		sound:Play()
		-- Fade the sub out so the slow playback does not turn into a drone.
		local fadeTime = if heavy then 4.2 else 2.4
		TweenService:Create(sound, TweenInfo.new(fadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Volume = 0,
		}):Play()
		Debris:AddItem(sound, fadeTime + 0.4)
	end

	layer(config.RealityBassSpeed, config.RealityBassVolume, false)
	layer(config.RealitySubSpeed, config.RealityBassVolume * 0.85, true)
	if final then
		layer(config.RealityFinalSpeed, config.RealityFinalVolume, true)
	end

	Debris:AddItem(host, 14)
end

function FlightVfx.realitySpark(position: Vector3, previous: Vector3?, config: Config)
	-- A small point of light left behind the body. The old afterimage was a
	-- body-sized block at the avatar's own position, which hid the character
	-- during the dash. Sitting the spark a little behind the travel direction
	-- keeps the avatar visible.
	local sparkPosition = position
	if previous then
		local direction = position - previous
		if direction.Magnitude > 0.1 then
			sparkPosition = position - direction.Unit * 3.2
		end
	end

	local spark = makePart(workspace, "RealitySpark", Vector3.new(1.4, 1.4, 1.4))
	spark.Shape = Enum.PartType.Ball
	spark.Material = Enum.Material.Neon
	spark.Color = Color3.fromRGB(255, 251, 224)
	spark.Transparency = 0.05
	spark.CFrame = CFrame.new(sparkPosition)

	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 244, 210)
	glow.Brightness = 3.5
	glow.Range = 22
	glow.Shadows = false
	glow.Parent = spark

	TweenService:Create(spark, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(4.2, 4.2, 4.2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(spark, 0.4)

	if previous then
		local delta = position - previous
		local length = delta.Magnitude
		if length > 1 then
			local beam = makePart(workspace, "RealityTrail", Vector3.new(0.45, 0.45, length))
			beam.Material = Enum.Material.Neon
			beam.Color = Color3.fromRGB(220, 246, 255)
			beam.Transparency = 0.3
			beam.CFrame = CFrame.lookAt(previous + delta * 0.5, position)
			TweenService:Create(beam, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			Debris:AddItem(beam, 0.34)
		end
	end
end

function FlightVfx.realityRing(position: Vector3)
	local ring = makePart(workspace, "RealityRing", Vector3.new(0.4, 6, 6))
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(230, 250, 255)
	ring.Transparency = 0.2
	ring.CanCollide = false
	ring.CanQuery = false
	ring.Anchored = true
	ring.CFrame = CFrame.lookAt(position, position + workspace.CurrentCamera.CFrame.LookVector)
		* CFrame.Angles(0, math.pi / 2, 0)
	TweenService:Create(ring, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.4, 2400, 2400),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 1)
end

return FlightVfx
