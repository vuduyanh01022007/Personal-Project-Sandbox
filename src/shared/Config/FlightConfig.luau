--!strict
-- Every number that shapes how flight feels lives here. The client controller
-- and the server speed guard both read from this module so they agree on the
-- envelope.
--
-- Speeds are studs per second. The HUD shows miles per hour:
-- 1 mph = StudsPerMph studs/s, from 1 stud = 0.28 m.

local FlightConfig = {}

FlightConfig.StudsPerMph = 1.6

-- Input
FlightConfig.ToggleKey = Enum.KeyCode.F
FlightConfig.ForwardKey = Enum.KeyCode.W
FlightConfig.BackKey = Enum.KeyCode.S
FlightConfig.LeftKey = Enum.KeyCode.A
FlightConfig.RightKey = Enum.KeyCode.D
FlightConfig.ChargeKey = Enum.KeyCode.Space

-- Ground movement, restored whenever the player lands.
FlightConfig.WalkSpeed = 20
FlightConfig.JumpPower = 52

-- Speed envelope.
-- Holding W accelerates to CruiseSpeed (120 mph). Backwards and sideways top
-- out at SideSpeed (60 mph). From FastSpeed (100 mph) the arms go back and A
-- and D stop working.
FlightConfig.CruiseSpeed = 192
FlightConfig.SideSpeed = 96
FlightConfig.FastSpeed = 160
FlightConfig.HardSpeedCap = 1100

-- Server movement guard (FlightService): samples every GuardInterval and
-- accepts displacement up to HardSpeedCap * SpeedTolerance * elapsed + GuardSlack.
FlightConfig.GuardInterval = 0.12
FlightConfig.SpeedTolerance = 1.12
FlightConfig.GuardSlack = 12
-- A server-observed descent faster than this stamps the record for ground
-- crash evidence (DestructionService).
FlightConfig.GuardDescentSpeed = 10
-- Seconds the client waits for a server flight grant before giving up.
FlightConfig.FlightGrantTimeout = 5

-- Exponential approach rates, in 1/seconds. Higher snaps to the target faster.
FlightConfig.Acceleration = 4.6
FlightConfig.BrakeRate = 2.4
-- A boosted speed (above CruiseSpeed) holds while W is held. Without W it
-- decays at BoostDecayRate. Holding S multiplies any slowing by BrakeMultiplier.
FlightConfig.BoostDecayRate = 0.35
FlightConfig.BrakeMultiplier = 3.5

-- Charge. Holding the charge key fills the charge over ChargeTime. A charge
-- started below FastSpeed has a notch at NotchCharge: releasing at or past it
-- dashes to NotchSpeed (150 mph), and holding to full breaks the notch into a
-- sonic boom. From FastSpeed only a full charge does anything.
FlightConfig.ChargeTime = 1.5
FlightConfig.MinCharge = 0.2
FlightConfig.NotchCharge = 0.4
FlightConfig.NotchSpeed = 240
-- Charging slows a normal flight to this speed instead of stopping dead. A
-- boosted speed is kept so the next boom can be charged on top of it.
FlightConfig.ChargeDriftSpeed = 55
-- Charging in the air keeps the body leaned forward by at least this many
-- degrees even though the speed has dropped, so it stays in flight instead of
-- standing up. The arms follow the real speed: folded below 100 mph.
FlightConfig.ChargeAirLean = 40
-- A charge started on the ground stays planted.
FlightConfig.GroundChargeDriftSpeed = 0
-- S only moves the body back below this speed (studs/s); above it, S brakes.
FlightConfig.BackwardSpeedLimit = 8

-- Sonic booms. The first boom reaches BoomSpeedOne (300 mph). A second one,
-- charged at BoomTwoEntrySpeed (270 mph) or more, reaches BoomSpeedTwo
-- (600 mph). Each ramps up over its ramp time (cubic ease-out), so the boom
-- fires on the frame the ramp crosses the sound barrier.
FlightConfig.SonicBoomSpeed = 480
FlightConfig.BoomSpeedOne = 480
FlightConfig.BoomSpeedTwo = 960
FlightConfig.BoomTwoEntrySpeed = 432
FlightConfig.DashRampTime = 0.2
FlightConfig.BoomRampTwo = 0.35
FlightConfig.BoomCrossing = 0.995
FlightConfig.SonicBoomCooldown = 8
-- Normal sonic booms before the next one is enhanced into an area blast.
FlightConfig.BoomStreakToEnhance = 3
-- Extra field of view punched in at the moment of a boom.
FlightConfig.BoomFovPunch = 22
FlightConfig.BoomFovPunchTwo = 30
FlightConfig.BoomFovDuration = 0.45

-- Arm stages by speed: one arm goes forward from Stage2Speed (250 mph) and
-- both from Stage3Speed (500 mph). Each pose is blended in over the last
-- StageBlend share below its speed.
FlightConfig.Stage2Speed = 400
FlightConfig.Stage3Speed = 800
FlightConfig.StageBlend = 0.15

-- Ground launch. Holding the charge key on the ground starts a charge after
-- ChargeTime * MinCharge seconds. Releasing then launches upward along the
-- camera, with this extra lift fading out over GroundLaunchLiftTime.
FlightConfig.GroundLaunchLift = 120
FlightConfig.GroundLaunchLiftTime = 0.9
FlightConfig.GroundLaunchPitch = math.rad(18)
-- A ground charge sinks the hips through a height spring toward the crouch:
-- gain per second, clamped to this many studs/s.
FlightConfig.CrouchSpringGain = 12
FlightConfig.CrouchSpringMax = 20

-- Takeoff impulse.
FlightConfig.LaunchForward = 28
FlightConfig.LaunchUp = 44
-- Pressing F crouches, leaps and leaves a blast cluster behind.
FlightConfig.TakeoffJumpSpeed = 140
FlightConfig.TakeoffJumpDuration = 0.5
FlightConfig.TakeoffJumpCrouchDuration = 0.28
FlightConfig.TakeoffJumpPoseDuration = 0.65
-- Seconds of automatic climb after takeoff, so the landing probe cannot
-- immediately cancel a launch from the ground.
FlightConfig.TakeoffAssist = 0.45
FlightConfig.TakeoffLift = 72
FlightConfig.LandGrace = 0.7

-- Body orientation.
FlightConfig.TurnResponsiveness = 24
-- Lean from upright in level flight, in degrees. Hovering is upright. The
-- lean grows to LeanAtFast at FastSpeed (arms still crossed) and then to the
-- stage lean as the arms go back. Climbing and diving scale it so the body
-- always points along its path. It also leans into acceleration like a runner
-- (degrees per stud/s^2, capped). A ground charge stands upright with a small
-- forward lean.
FlightConfig.LeanAtFast = 28
FlightConfig.LeanStageOne = 68
FlightConfig.LeanStageTwo = 78
FlightConfig.LeanStageThree = 88
FlightConfig.AccelLean = 0.08
FlightConfig.AccelLeanMax = 20
FlightConfig.ChargeLean = 10
-- Seconds over which measured acceleration and turn rate are smoothed.
FlightConfig.SignalSmoothing = 0.08

-- Camera.
FlightConfig.GroundFov = 70
-- Charging widens the view, so holding the key reads as zooming out.
FlightConfig.ChargeFov = 92
-- The view widens with speed to FovAtBoomOne at BoomSpeedOne, then to
-- FovAtBoomTwo at BoomSpeedTwo.
FlightConfig.FovAtBoomOne = 110
FlightConfig.FovAtBoomTwo = 125
FlightConfig.MouseInvertStickiness = 3.2
FlightConfig.MouseUnstickSpeed = 90
FlightConfig.MouseAutoCenterDelay = 1.1
FlightConfig.FovResponse = 4.5
-- Shift-lock style camera offset while flying, in studs to the right.
FlightConfig.CameraOffset = Vector3.new(1.75, 0, 0)
-- Left Shift shift lock: a dedicated third-person orbit. The mouse turns yaw
-- and pitch while the camera stays at this distance behind the avatar, so the
-- view tracks the player instead of parking in one spot.
FlightConfig.ShiftLockDistance = 20
FlightConfig.ShiftLockFocusHeight = 2.5
FlightConfig.ShiftLockSensitivity = 0.0024
FlightConfig.ShiftLockPitchMin = math.rad(-75)
FlightConfig.ShiftLockPitchMax = math.rad(75)
-- The camera banks into a turn: degrees of roll per rad/s of turn rate, up
-- to CameraRollMax, scaled by how close the speed is to FastSpeed.
FlightConfig.CameraRollGain = 8
FlightConfig.CameraRollMax = 15
FlightConfig.CameraRollResponse = 8

-- Landing.
FlightConfig.LandProbeDistance = 4.5
FlightConfig.LandSpeed = 24
-- Touchdown needs a descent faster than this (studs/s), or the humanoid in
-- the Landed state.
FlightConfig.LandDescentSpeed = 6
-- How far down the ground is probed for altitude and ground colour.
FlightConfig.GroundProbeDistance = 60
-- How far above the caster the X dash's final point is probed for ground.
FlightConfig.RealityLandProbe = 420
-- Crash recovery. Hitting a building or the ground at speed keeps flight
-- alive: the body snaps into a recoil pose, glides backward a little, and
-- landing checks pause for CrashGrace.
FlightConfig.CrashGrace = 1.2
-- Seconds the Crash pose takes to fade back into normal flight.
FlightConfig.CrashPoseDuration = 0.7
FlightConfig.CrashBounceDuration = 0.4
-- Backward/upward glide after an impact, and how much forward motion is kept.
FlightConfig.CrashBounceAway = 80
FlightConfig.CrashBounceUp = 35
FlightConfig.CrashBounceKeep = 0.08
FlightConfig.CrashBounceMax = 180
FlightConfig.CrashBounceRadius = 120

-- Flight effects. Everything is air and dust, each starting at the speed where
-- its physical cause starts. In mph (1.6 studs/s each):
--   under 50    only downwash dust, when near the ground
--   from 50     wind streaks: air shearing past the body (StreakMinSpeed)
--   from 100    wingtip vortices: faint twisting ribbons off the hands and
--               feet, which are the wings once the arms go back (TrailMinSpeed)
--   from 255    condensation collar round the shoulders, 0.85 Mach
--               (CollarStartMach)
--   at 300      Mach 1: the sonic boom shock front
FlightConfig.Vfx = {
	Vapour = Color3.fromRGB(245, 245, 245),
	-- Dust takes the ground's colour, greyed by this share.
	DustGrey = Color3.fromRGB(128, 128, 128),
	DustGreyMix = 0.3,
	-- Public textures from the open-source effects library.
	DustTexture = "rbxassetid://7216851093",
	SmokeTexture = "rbxassetid://11871320339",
	-- Downwash raises dust within this height (studs), at up to this rate.
	GroundDustHeight = 25,
	GroundDustRate = 70,
	-- Wind streaks between these speeds (studs/s), from a pool of StreakCount,
	-- at up to StreakRate per second, each fading over StreakLifetime. They are
	-- thin and faint, at most StreakOpacity, so they read as air, not light.
	StreakMinSpeed = 80,
	StreakMaxSpeed = 960,
	StreakCount = 24,
	StreakRate = 45,
	StreakLifetime = 0.25,
	StreakOpacity = 0.2,
	-- Condensation starts forming at this Mach number, where Mach 1 is
	-- SonicBoomSpeed.
	CollarStartMach = 0.85,
	-- Shock front: segments, sound speed (studs/s), lifetime (s).
	ShockSegments = 32,
	SoundSpeed = 340,
	ShockLifetime = 0.35,
	-- The boom raises ground dust only below this altitude.
	BoomGroundHeight = 80,
	BoomShake = 0.9,
	BoomShakeDuration = 0.4,
	-- Explosion audio and visuals. The sound is layered by FlightVfx.explode.
	ExplosionSoundId = "rbxassetid://9118617342",
	-- Layered under the main hit at a higher pitch. Same asset keeps both
	-- layers on a sound the place is allowed to use.
	ExplosionWhooshId = "rbxassetid://9118617342",
	-- The main hit plus a deep sub layer, a mid punch, a short crack and a
	-- whoosh. Volumes are relative to this base; the layer volumes are clamped
	-- so a huge hit stays loud without turning into noise.
	ExplosionSoundVolume = 4.5,
	ExplosionSubVolume = 1.25,
	ExplosionSubSpeed = 0.38,
	ExplosionPunchVolume = 0.55,
	ExplosionCrackVolume = 0.25,
	ExplosionWhooshVolume = 0.55,
	-- Near explosions hold full volume further out, and distant ones carry.
	ExplosionRolloffMin = 60,
	ExplosionRolloffMax = 1800,
	-- Enhanced booms and asteroid strikes get a delayed rolling aftershock.
	ExplosionTailDelay = 0.22,
	ExplosionTailSpeed = 0.3,
	ExplosionTailVolume = 0.85,
	-- The meteor call is a quiet sparkle in the dark sky, not a fanfare: high
	-- voices gather and rise just before the impact takes over.
	MeteorCallSoundId = "rbxassetid://9114791989",
	MeteorCallShimmerId = "rbxassetid://9125601556",
	MeteorCallVolume = 0.9,
	MeteorCallShimmerVolume = 0.45,
	MeteorCallFadeIn = 0.5,
	MeteorCallHold = 1.3,
	MeteorCallFadeOut = 1.4,
	-- Reality break audio: the explosion sample dragged far down and filtered
	-- to a sub-bass swell. The final hit is heavier and even lower.
	RealityBassSoundId = "rbxassetid://9118617342",
	RealityBassVolume = 6.5,
	RealityBassSpeed = 0.22,
	RealitySubSpeed = 0.1,
	RealityFinalVolume = 8.5,
	RealityFinalSpeed = 0.14,
	-- The C lightning storm. Bolts are jagged neon paths that fall from the
	-- cloud layer, flash, and leave a short-lived mark on the ground.
	LightningBoltHeight = 900,
	LightningBoltSegments = 18,
	LightningBoltWidth = 5.2,
	LightningBoltJitter = 30,
	LightningBoltBranches = 6,
	LightningBoltBranchLength = 320,
	LightningBoltColor = Color3.fromRGB(190, 220, 255),
	LightningBoltCoreColor = Color3.fromRGB(255, 255, 255),
	LightningBoltLifetime = 0.5,
	LightningFlashColor = Color3.fromRGB(200, 225, 255),
	LightningFlashBrightness = 30,
	LightningFlashRange = 600,
	LightningExplosionMagnitude = 3.4,
	LightningMarkColor = Color3.fromRGB(130, 180, 255),
	LightningMarkLifetime = 2.4,
	-- Each strike punches the camera once. Near hits get the full shake and
	-- distant ones still get a small jolt so the storm never lands silently.
	LightningShakeNear = 2.8,
	LightningShakeFar = 1.3,
	LightningShakeDistance = 600,
	ExplosionFireCount = 80,
	ExplosionSmokeCount = 28,
	ExplosionSparkCount = 90,
	ExplosionFireSize = 22,
	ExplosionFlashBrightness = 12,
	ExplosionFlashRange = 90,
	-- Sonic boom audio. The rush carries the speed, the explosion carries the
	-- punch, and the enhanced boom adds a rising power-up shriek and a heavier
	-- body. Flying fast should sound like a jet tearing past and cracking the air.
	SonicBoomSoundId = "rbxassetid://9120769331",
	SonicBoomZipId = "rbxassetid://9125985764",
	SonicBoomPowerupId = "rbxassetid://9125805579",
	SonicBoomSoundVolume = 2.7,
	SonicBoomZipVolume = 1.35,
	SonicBoomPowerupVolume = 1.3,
	SonicBoomRolloffMin = 45,
	SonicBoomRolloffMax = 1600,
	-- Sonic boom fire, fired along the flight direction.
	BoomFireCount = 70,
	BoomFireSpeed = 120,
	BoomFireLifetime = 0.7,
	BoomFireSize = 11,
	BoomFireColor = Color3.fromRGB(255, 132, 34),
	BoomFireCore = Color3.fromRGB(255, 236, 160),
	BoomFireballSize = 10,
	BoomFireballDistance = 90,
	-- Camera tremor at full charge, studs.
	ChargeShake = 0.05,
	MaxDebris = 12,
	-- Wingtip vortices off the hands and feet from TrailMinSpeed, fading in
	-- over TrailFadeInSpeed and growing to TrailFullSpeed: lifetime in seconds
	-- and half width in studs. The ribbon twists round the limb at
	-- TrailTwistRate rad/s, like the spiral a vortex leaves in the air. It is
	-- never more opaque than TrailOpacity and barely glows.
	TrailColor = Color3.fromRGB(165, 210, 245),
	TrailMinSpeed = 160,
	TrailFadeInSpeed = 80,
	TrailFullSpeed = 960,
	TrailLifetimeMin = 0.25,
	TrailLifetimeMax = 0.5,
	TrailWidthMin = 0.1,
	TrailWidthMax = 0.3,
	TrailOpacity = 0.35,
	TrailGlow = 0.15,
	TrailTwistRate = 12,
	-- Steering trails. Climbing sheds a bright wind ribbon; diving leaves a
	-- burning meteor tail. Each fades in past its start angle (degrees from
	-- level) and scales with speed, so a level cruise stays clean.
	SteerTrailFullSpeed = 480,
	ClimbTrailStart = 8,
	ClimbTrailFull = 52,
	ClimbTrailMinSpeed = 50,
	ClimbTrailColor = Color3.fromRGB(205, 238, 255),
	ClimbTrailGlow = 0.35,
	ClimbTrailRate = 150,
	DiveTrailStart = 8,
	DiveTrailFull = 52,
	DiveTrailMinSpeed = 55,
	DiveTrailCore = Color3.fromRGB(255, 236, 160),
	DiveTrailColor = Color3.fromRGB(255, 132, 34),
	DiveTrailGlow = 1,
	DiveTrailRate = 170,
	-- Breaking the charge notch: camera shake in studs.
	NotchShake = 0.25,
	-- Breaking the charge notch sends a smaller, shorter-lived wave than a boom.
	NotchShockSpeed = 160,
	NotchShockLifetime = 0.2,
}

return FlightConfig
