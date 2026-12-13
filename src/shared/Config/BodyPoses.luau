--!strict
-- Poses, springs and ranges of motion for the flight body.
--
-- Angles are anatomical, in degrees:
--   flex    flexion. Shoulder/hip/elbow: limb forward. Knee: bend. Neck/Waist:
--           curl forward (chin down). Ankle: toes pointing down (plantar).
--           Negative is extension.
--   abduct  limb away from the body's midline. Negative pulls it in.
--   twist   turn to the character's left.
-- BodyMath.toJointAngles turns these into each joint's Transform.

export type Angles = { flex: number, abduct: number, twist: number }
export type Pose = { [string]: Angles }

local function a(flex: number, abduct: number?, twist: number?): Angles
	return { flex = flex, abduct = abduct or 0, twist = twist or 0 }
end

local BodyPoses = {}

BodyPoses.Joints = {
	"Neck",
	"Waist",
	"RightShoulder",
	"LeftShoulder",
	"RightElbow",
	"LeftElbow",
	"RightWrist",
	"LeftWrist",
	"RightHip",
	"LeftHip",
	"RightKnee",
	"LeftKnee",
	"RightAnkle",
	"LeftAnkle",
	"Right Shoulder",
	"Left Shoulder",
	"Right Hip",
	"Left Hip",
}

-- Joint name -> spring group and range-of-motion entry.
BodyPoses.Group = {
	Neck = "Neck",
	Waist = "Torso",
	RightShoulder = "UpperArm",
	LeftShoulder = "UpperArm",
	RightElbow = "Forearm",
	LeftElbow = "Forearm",
	RightWrist = "Forearm",
	LeftWrist = "Forearm",
	RightHip = "Thigh",
	LeftHip = "Thigh",
	RightKnee = "Shin",
	LeftKnee = "Shin",
	RightAnkle = "Shin",
	LeftAnkle = "Shin",
	["Right Shoulder"] = "UpperArm",
	["Left Shoulder"] = "UpperArm",
	["Right Hip"] = "Thigh",
	["Left Hip"] = "Thigh",
}

-- Heavier, longer segments get lower frequencies, so they lag and overshoot
-- more. That ordering is what produces overlapping action.
BodyPoses.Springs = {
	Neck = { frequency = 6, damping = 0.8 },
	Torso = { frequency = 4, damping = 0.9 },
	UpperArm = { frequency = 3.2, damping = 0.6 },
	Thigh = { frequency = 2.4, damping = 0.55 },
	Forearm = { frequency = 3.8, damping = 0.5 },
	Shin = { frequency = 3.8, damping = 0.5 },
	-- Not a body group: the X dash's zigzag sway follows its target through this
	-- spring. Quick enough to alternate once per leg, which takes about 0.16s.
	Zigzag = { frequency = 7, damping = 0.55 },
}

-- Human ranges of motion as { min, max } per channel. Both the targets and the
-- spring results are clamped, so overshoot never bends a joint the wrong way.
BodyPoses.Range = {
	Neck = { flex = { -60, 60 }, abduct = { -30, 30 }, twist = { -70, 70 } },
	Waist = { flex = { -25, 60 }, abduct = { -20, 20 }, twist = { -30, 30 } },
	Shoulder = { flex = { -80, 180 }, abduct = { -75, 180 }, twist = { -90, 90 } },
	Elbow = { flex = { 0, 145 }, abduct = { 0, 0 }, twist = { 0, 0 } },
	Wrist = { flex = { -70, 70 }, abduct = { -20, 30 }, twist = { 0, 0 } },
	Hip = { flex = { -30, 120 }, abduct = { -15, 45 }, twist = { -40, 40 } },
	Knee = { flex = { 0, 140 }, abduct = { 0, 0 }, twist = { 0, 0 } },
	Ankle = { flex = { -20, 50 }, abduct = { -15, 15 }, twist = { 0, 0 } },
}

-- Standing idle: upright and relaxed, arms hanging at the sides with the elbows
-- slightly bent, legs straight and together, feet flat, head and torso neutral.
-- Not the T-pose: an identity Transform would stick the arms straight out, so
-- every joint is set explicitly. Landing and the X start recover toward this.
BodyPoses.Stand = {
	Neck = a(0),
	Waist = a(0),
	RightShoulder = a(0, -72),
	LeftShoulder = a(0, -72),
	RightElbow = a(12),
	LeftElbow = a(12),
	RightWrist = a(0),
	LeftWrist = a(0),
	RightHip = a(2),
	LeftHip = a(2),
	RightKnee = a(2),
	LeftKnee = a(2),
	RightAnkle = a(0),
	LeftAnkle = a(0),
	["Right Shoulder"] = a(2),
	["Left Shoulder"] = a(2),
	["Right Hip"] = a(2),
	["Left Hip"] = a(2),
} :: Pose

-- Hovering: upright with the arms folded across the chest and the legs
-- straight and together, the feet hanging a little with the weight of the
-- shoes. Both shoulders turn fully inward (twist 90) and the upper arms stay
-- near the body, so the bent elbows lay the forearms flat across the chest.
-- The right arm sits over the left: its shoulder is flexed further, which
-- lifts that elbow and forearm in front of the other. Tuned on a live R15
-- character, checked from the front and the side.
BodyPoses.Hover = {
	Neck = a(0),
	Waist = a(0),
	RightShoulder = a(32, -22, 90),
	LeftShoulder = a(14, -22, -90),
	RightElbow = a(78),
	LeftElbow = a(88),
	RightHip = a(2, 1),
	LeftHip = a(2, 1),
	RightKnee = a(4),
	LeftKnee = a(4),
	RightAnkle = a(18),
	LeftAnkle = a(18),
	["Right Shoulder"] = a(30),
	["Left Shoulder"] = a(30),
	["Right Hip"] = a(2),
	["Left Hip"] = a(2),
} :: Pose

-- Flying, anime style. The body leans into the travel direction with the arms
-- swept back and out like wings, the legs trailing slightly apart with toes
-- pointed. The head and back extension that keeps the eyes on the path is
-- added at runtime from the body's tilt.
BodyPoses.Fly = {
	Neck = a(0),
	Waist = a(0),
	RightShoulder = a(-55, 58),
	LeftShoulder = a(-55, 58),
	RightElbow = a(12),
	LeftElbow = a(12),
	RightHip = a(-12, 9),
	LeftHip = a(-12, 9),
	RightKnee = a(14),
	LeftKnee = a(14),
	RightAnkle = a(40),
	LeftAnkle = a(40),
	["Right Shoulder"] = a(-55),
	["Left Shoulder"] = a(-55),
	["Right Hip"] = a(-12),
	["Left Hip"] = a(-12),
} :: Pose

-- Crash recoil: the body snaps back from an impact, arms thrown forward and
-- legs forward to brace, so the avatar glides backward before recovering.
BodyPoses.Crash = {
	Neck = a(-10),
	Waist = a(-16),
	RightShoulder = a(72, 18),
	LeftShoulder = a(72, 18),
	RightElbow = a(42),
	LeftElbow = a(42),
	RightHip = a(26, 8),
	LeftHip = a(26, 8),
	RightKnee = a(34),
	LeftKnee = a(34),
	RightAnkle = a(-12),
	LeftAnkle = a(-12),
	["Right Shoulder"] = a(72),
	["Left Shoulder"] = a(72),
	["Right Hip"] = a(26),
	["Left Hip"] = a(26),
} :: Pose

-- F takeoff: planted on the ground, knees deeply bent and arms drawn back,
-- coiling before the leap. This is the anticipation beat, not an airborne pose.
BodyPoses.JumpCrouch = {
	Neck = a(14),
	Waist = a(26),
	RightShoulder = a(34, 10),
	LeftShoulder = a(34, 10),
	RightElbow = a(28),
	LeftElbow = a(28),
	RightHip = a(64, 5),
	LeftHip = a(64, 5),
	RightKnee = a(92),
	LeftKnee = a(92),
	RightAnkle = a(-34),
	LeftAnkle = a(-34),
	["Right Shoulder"] = a(34),
	["Left Shoulder"] = a(34),
	["Right Hip"] = a(64),
	["Left Hip"] = a(64),
} :: Pose

-- The airborne tuck after the leap, knees up and arms swept back, before the
-- body settles into the hover.
BodyPoses.Jump = {
	Neck = a(5),
	Waist = a(9),
	RightShoulder = a(-42, 12),
	LeftShoulder = a(-42, 12),
	RightElbow = a(22),
	LeftElbow = a(22),
	RightHip = a(52, 7),
	LeftHip = a(52, 7),
	RightKnee = a(68),
	LeftKnee = a(68),
	RightAnkle = a(-16),
	LeftAnkle = a(-16),
	["Right Shoulder"] = a(-42),
	["Left Shoulder"] = a(-42),
	["Right Hip"] = a(52),
	["Left Hip"] = a(52),
} :: Pose

-- The leap half of the F takeoff: the body stretches out of the crouch with
-- the chest open, arms trailing and legs snapped straight.
BodyPoses.JumpExtend = {
	Neck = a(-8),
	Waist = a(-12),
	RightShoulder = a(-78, 8),
	LeftShoulder = a(-78, 8),
	RightElbow = a(6),
	LeftElbow = a(6),
	RightHip = a(-14, 5),
	LeftHip = a(-14, 5),
	RightKnee = a(8),
	LeftKnee = a(8),
	RightAnkle = a(34),
	LeftAnkle = a(34),
	["Right Shoulder"] = a(-78),
	["Left Shoulder"] = a(-78),
	["Right Hip"] = a(-14),
	["Left Hip"] = a(-14),
} :: Pose

-- An arm thrown straight ahead like Superman: the second and third boom
-- stages. Only the shoulders and elbows are listed.
BodyPoses.Reach = {
	RightShoulder = a(172, 6),
	LeftShoulder = a(172, 6),
	RightElbow = a(0),
	LeftElbow = a(0),
	["Right Shoulder"] = a(172),
	["Left Shoulder"] = a(172),
} :: Pose

-- Charging in the air: the body keeps flying, with the arms drawn tight behind
-- and the legs gathered a little.
BodyPoses.AirCharge = {
	Neck = a(0),
	Waist = a(0),
	RightShoulder = a(-68, 30),
	LeftShoulder = a(-68, 30),
	RightElbow = a(28),
	LeftElbow = a(28),
	RightHip = a(-4, 5),
	LeftHip = a(-4, 5),
	RightKnee = a(32),
	LeftKnee = a(32),
	RightAnkle = a(32),
	LeftAnkle = a(32),
	["Right Shoulder"] = a(-68),
	["Left Shoulder"] = a(-68),
	["Right Hip"] = a(-4),
	["Left Hip"] = a(-4),
} :: Pose

-- Charging: the body coils like a spring. Spine curled, chin down, arms hugged
-- to the chest, knees pulled up.
BodyPoses.Charge = {
	Neck = a(15),
	Waist = a(28),
	RightShoulder = a(35, -15),
	LeftShoulder = a(35, -15),
	RightElbow = a(110),
	LeftElbow = a(110),
	RightHip = a(70),
	LeftHip = a(70),
	RightKnee = a(95),
	LeftKnee = a(95),
	RightAnkle = a(-10),
	LeftAnkle = a(-10),
	["Right Shoulder"] = a(35),
	["Left Shoulder"] = a(35),
	["Right Hip"] = a(70),
	["Left Hip"] = a(70),
} :: Pose

-- The crouch a takeoff pushes out of.
BodyPoses.Crouch = {
	Neck = a(-5),
	Waist = a(10),
	RightShoulder = a(15, 8),
	LeftShoulder = a(15, 8),
	RightElbow = a(30),
	LeftElbow = a(30),
	RightHip = a(35),
	LeftHip = a(35),
	RightKnee = a(40),
	LeftKnee = a(40),
	RightAnkle = a(-15),
	LeftAnkle = a(-15),
	["Right Shoulder"] = a(15),
	["Left Shoulder"] = a(15),
	["Right Hip"] = a(35),
	["Left Hip"] = a(35),
} :: Pose

-- X skill, wind-up: the body coils low before the first leg. Arms are drawn
-- back and out, the chest is folded over and the knees are deeply bent.
BodyPoses.RealityEnter = {
	Neck = a(12),
	Waist = a(24),
	RightShoulder = a(-30, 25),
	LeftShoulder = a(-30, 25),
	RightElbow = a(90),
	LeftElbow = a(90),
	RightHip = a(55, 8),
	LeftHip = a(55, 8),
	RightKnee = a(85),
	LeftKnee = a(85),
	RightAnkle = a(-18),
	LeftAnkle = a(-18),
	["Right Shoulder"] = a(-30),
	["Left Shoulder"] = a(-30),
	["Right Hip"] = a(55),
	["Left Hip"] = a(55),
} :: Pose

-- X skill, dash: a streamlined body with the arms swept back, the legs
-- trailing with toes pointed. The zigzag sway is added on top of this pose at
-- runtime, so the limbs alternate sides at every corner.
BodyPoses.RealityDash = {
	Neck = a(-6),
	Waist = a(-12),
	RightShoulder = a(-70, 22),
	LeftShoulder = a(-70, 22),
	RightElbow = a(16),
	LeftElbow = a(16),
	RightHip = a(-14, 6),
	LeftHip = a(-14, 6),
	RightKnee = a(40),
	LeftKnee = a(40),
	RightAnkle = a(40),
	LeftAnkle = a(40),
	["Right Shoulder"] = a(-70),
	["Left Shoulder"] = a(-70),
	["Right Hip"] = a(-14),
	["Left Hip"] = a(-14),
} :: Pose

-- X skill, recovery: the body absorbs the landing in a deep crouch with the
-- arms out for balance. It then stands back up as the stage fades.
BodyPoses.RealityExit = {
	Neck = a(16),
	Waist = a(30),
	RightShoulder = a(40, 30),
	LeftShoulder = a(40, 30),
	RightElbow = a(50),
	LeftElbow = a(50),
	RightHip = a(70, 6),
	LeftHip = a(70, 6),
	RightKnee = a(100),
	LeftKnee = a(100),
	RightAnkle = a(-18),
	LeftAnkle = a(-18),
	["Right Shoulder"] = a(40),
	["Left Shoulder"] = a(40),
	["Right Hip"] = a(70),
	["Left Hip"] = a(70),
} :: Pose

-- Reaction gains. Units are noted per value.
BodyPoses.Reaction = {
	-- Degrees per stud/s^2 of acceleration across the limb.
	HipInertia = 0.06,
	HipInertiaMax = 35,
	ShoulderInertia = 0.04,
	ShoulderInertiaMax = 30,
	NeckInertia = 0.02,
	NeckInertiaMax = 10,
	LateralInertia = 0.03,
	LateralInertiaMax = 20,
	-- Head and back extension while flying, as a share of the body's tilt.
	NeckExtensionShare = 0.6,
	NeckExtensionMax = 55,
	WaistExtensionShare = 0.25,
	WaistExtensionMax = 20,
	-- Degrees per rad/s of heading turn.
	NeckTurn = 14,
	NeckTurnMax = 35,
	WaistTurn = 6,
	WaistTurnMax = 15,
	HipTurn = -4,
	HipTurnMax = 10,
	-- Drag at speed: knees straighten, toes point further.
	DragKneeStraighten = 0.8,
	DragAnklePoint = 15,
	-- Muscle tremor while charging, degrees and Hz.
	TremorBase = 0.4,
	TremorCharge = 2.2,
	TremorFrequency = 11,
	-- Transonic buffet, degrees at the sonic boom speed, and Hz.
	Buffet = 0.6,
	BuffetTransonicBoost = 3,
	BuffetFrequency = 6,
	-- Breathing while hovering, degrees and Hz.
	Breath = 2,
	BreathFrequency = 0.25,
	-- X dash zigzag sway at full strength, degrees. Each side is mirrored: the
	-- torso and head turn one way, the arms swing opposite each other and the
	-- hips kick across the body.
	RealityZigWaist = 18,
	RealityZigNeck = 10,
	RealityZigArm = 10,
	RealityZigHip = 14,
	-- Longest a grounded X body waits for its joints to settle before it lets
	-- the default animations back in.
	RealityReleaseMax = 1.5,
	-- Launch kick, degrees/s of joint extension per stud/s of launch speed.
	LaunchHipKick = 1.6,
	LaunchKneeKick = 2,
	LaunchKickMaxSpeed = 330,
	-- Landing: knee flexion per stud/s of impact, its range, and how the hips,
	-- back and arms follow it.
	LandKneeGain = 0.9,
	LandKneeMin = 15,
	LandKneeMax = 85,
	LandHipShare = 0.8,
	LandWaistShare = 0.35,
	LandArmAbduct = 25,
	-- Landing pose shaping: shoulder and elbow flex in degrees, hip abduction
	-- in degrees, and how neck and ankle follow the knee flexion. The impact
	-- impulse drives the knees with this gain.
	LandArmFlex = 20,
	LandElbowFlex = 30,
	LandHipAbduct = 4,
	LandNeckShare = 0.15,
	LandAnkleShare = 0.3,
	LandKneeImpulseGain = 8,
	-- Seconds the crouch is held before standing back up: a harder landing
	-- takes longer to absorb (LandHold + LandHoldPerSpeed * impact, capped).
	-- Then the body has up to LandRecoverMax to stand before the default
	-- animations return.
	LandHold = 0.08,
	LandHoldPerSpeed = 0.002,
	LandHoldMax = 0.3,
	LandRecoverMax = 0.6,
	LandSettledDegrees = 2,
	-- How much a full crouch lowers the hips, as a share of HipHeight. Measured
	-- on an R15 body in the Charge pose: the folded legs reach 0.26 HipHeight
	-- higher, so lowering by that keeps the feet on the ground.
	CrouchDepth = 0.26,
}

return BodyPoses
