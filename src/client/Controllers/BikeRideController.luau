--!strict
-- Client-side Cove Bike presentation: a seated/rider pose layered over the
-- default humanoid animation, wheel/crank spin, and the E-to-park key while
-- RidingBike is true. The server still owns mounting, speed boosts, cleanup,
-- and the bike prompt visibility; this controller only reacts to the mirrored
-- RidingBike attribute and sends a ParkBike intent when E is pressed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local STEP_NAME = "SaltpineBikePose"
local WHEEL_RADIUS = 1.05 * 1.35
local CRANK_RATIO = 0.42
local DEFAULT_RIDE_SPEED = 26

local R15_JOINTS = {
	"Waist",
	"Neck",
	"LeftShoulder",
	"RightShoulder",
	"LeftElbow",
	"RightElbow",
	"LeftWrist",
	"RightWrist",
	"LeftHip",
	"RightHip",
	"LeftKnee",
	"RightKnee",
	"LeftAnkle",
	"RightAnkle",
}

local R6_JOINTS = {
	"RootJoint",
	"Neck",
	"Left Shoulder",
	"Right Shoulder",
	"Left Hip",
	"Right Hip",
}

local player = Players.LocalPlayer

local controllerStarted = false
local poseBound = false
local activeCharacter: Model? = nil
local isR15 = false
local joints: { [string]: Motor6D } = {}
local wheelAngle = 0
local poseElapsed = 0

local BikeRideController = {}

local function resetRotorTransforms()
	local bike = Workspace:FindFirstChild("CoveBike")
	if not bike then
		return
	end
	for _, descendant in bike:GetDescendants() do
		if descendant:IsA("Motor6D") then
			descendant.Transform = CFrame.new()
		end
	end
end

local function findSpinJoint(bike: Instance, name: string): Motor6D?
	local node = bike:FindFirstChild(name, true)
	if node and node:IsA("Motor6D") then
		return node
	end
	return nil
end

local function setJoint(name: string, transform: CFrame)
	local joint = joints[name]
	if joint then
		joint.Transform = transform
	end
end

local function applyR15Pose(elapsed: number, pedal: number, pedalAmount: number)
	local rideBob = math.sin(poseElapsed * 2.6) * 0.008
	local lean = math.rad(10) + rideBob

	-- Seated riding pose: hips settle upright on the saddle, arms reach for the
	-- bars, and the head looks down the trail.
	setJoint("Waist", CFrame.Angles(lean, 0, 0))
	setJoint("Neck", CFrame.Angles(math.rad(-7) - rideBob, 0, 0))
	setJoint("LeftShoulder", CFrame.Angles(math.rad(52), 0, math.rad(7)))
	setJoint("RightShoulder", CFrame.Angles(math.rad(52), 0, math.rad(-7)))
	setJoint("LeftElbow", CFrame.Angles(math.rad(24), 0, 0))
	setJoint("RightElbow", CFrame.Angles(math.rad(24), 0, 0))
	setJoint("LeftWrist", CFrame.Angles(math.rad(-6), 0, 0))
	setJoint("RightWrist", CFrame.Angles(math.rad(-6), 0, 0))

	-- Sitting legs: thighs horizontal over the saddle, knees bent down, with a
	-- small alternating pedal swing as the crank turns.
	local swing = pedal * pedalAmount
	setJoint("LeftHip", CFrame.Angles(math.rad(82) + swing * 0.12, 0, math.rad(-8)))
	setJoint("RightHip", CFrame.Angles(math.rad(82) - swing * 0.12, 0, math.rad(8)))
	setJoint("LeftKnee", CFrame.Angles(math.rad(-88) - swing * 0.2, 0, 0))
	setJoint("RightKnee", CFrame.Angles(math.rad(-88) + swing * 0.2, 0, 0))
	setJoint("LeftAnkle", CFrame.Angles(math.rad(12), 0, 0))
	setJoint("RightAnkle", CFrame.Angles(math.rad(12), 0, 0))
end

local function applyR6Pose(elapsed: number)
	local bob = math.sin(elapsed * 2.6) * 0.008
	-- R6 has no knees/elbows, so seat the torso upright with both legs raised
	-- forward into a clear sitting pose over the saddle.
	setJoint("RootJoint", CFrame.Angles(math.rad(3) + bob, 0, 0))
	setJoint("Neck", CFrame.Angles(math.rad(-5), 0, 0))
	setJoint("Left Shoulder", CFrame.Angles(math.rad(52), 0, math.rad(8)))
	setJoint("Right Shoulder", CFrame.Angles(math.rad(52), 0, math.rad(-8)))
	setJoint("Left Hip", CFrame.Angles(math.rad(82), 0, math.rad(-6)))
	setJoint("Right Hip", CFrame.Angles(math.rad(82), 0, math.rad(6)))
end

local function applyBikePose(deltaTime: number)
	local character = activeCharacter
	if not character or not character.Parent or player:GetAttribute("RidingBike") ~= true then
		return
	end

	poseElapsed += deltaTime

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local forwardSpeed = 0
	if root and root:IsA("BasePart") then
		local localVelocity = root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
		forwardSpeed = -localVelocity.Z
		if math.abs(forwardSpeed) < 0.75 and humanoid and root.CFrame.LookVector then
			local moveForward = humanoid.MoveDirection:Dot(root.CFrame.LookVector)
			if math.abs(moveForward) > 0.05 then
				forwardSpeed = moveForward * humanoid.WalkSpeed
			end
		end
		-- Ignore vertical launch/fall noise so the wheels only roll on travel.
		if math.abs(forwardSpeed) > 80 then
			forwardSpeed = math.clamp(forwardSpeed, -80, 80)
		end
	end

	wheelAngle -= (forwardSpeed / WHEEL_RADIUS) * deltaTime
	local pedalAmount = math.clamp(math.abs(forwardSpeed) / DEFAULT_RIDE_SPEED, 0, 1)
	local pedal = math.sin(wheelAngle * CRANK_RATIO * 2)

	-- Clear every captured joint each frame, then apply the seat pose. This
	-- runs after the default character Animator so walk/run swings never leak
	-- through the riding silhouette.
	for _, joint in joints do
		joint.Transform = CFrame.new()
	end
	if isR15 then
		applyR15Pose(poseElapsed, pedal, pedalAmount)
	else
		applyR6Pose(poseElapsed)
	end

	local bike = Workspace:FindFirstChild("CoveBike")
	if bike then
		local front = findSpinJoint(bike, "FrontWheelJoint")
		if front then
			front.Transform = CFrame.Angles(wheelAngle, 0, 0)
		end
		local rear = findSpinJoint(bike, "RearWheelJoint")
		if rear then
			rear.Transform = CFrame.Angles(wheelAngle, 0, 0)
		end
		local crank = findSpinJoint(bike, "CrankJoint")
		if crank then
			crank.Transform = CFrame.Angles(wheelAngle * CRANK_RATIO, 0, 0)
		end
	end
end

local function clearJointTransforms()
	for _, joint in joints do
		if joint.Parent then
			joint.Transform = CFrame.new()
		end
	end
	joints = {}
end

local function stopPose()
	if poseBound then
		RunService:UnbindFromRenderStep(STEP_NAME)
		poseBound = false
	end
	clearJointTransforms()
	activeCharacter = nil
	resetRotorTransforms()
end

local function startPose(character: Model)
	stopPose()
	activeCharacter = character
	isR15 = character:FindFirstChild("UpperTorso") ~= nil or character:FindFirstChild("LowerTorso") ~= nil

	local wanted: { string } = if isR15 then R15_JOINTS else R6_JOINTS
	local wantedSet: { [string]: boolean } = {}
	for _, name in wanted do
		wantedSet[name] = true
	end
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Motor6D") and wantedSet[descendant.Name] then
			joints[descendant.Name] = descendant
		end
	end
	if next(joints) == nil then
		activeCharacter = nil
		return
	end
	poseElapsed = 0
	if not poseBound then
		poseBound = true
		RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Character.Value + 1, applyBikePose)
	end
end

local function syncRidingState()
	local riding = player:GetAttribute("RidingBike") == true
	local character = player.Character
	if riding and character then
		if activeCharacter ~= character then
			startPose(character)
		end
	else
		stopPose()
	end
end

function BikeRideController.start()
	if controllerStarted then
		return
	end
	controllerStarted = true

	player:GetAttributeChangedSignal("RidingBike"):Connect(syncRidingState)
	player.CharacterAdded:Connect(function(character: Model)
		if player:GetAttribute("RidingBike") == true then
			task.defer(function()
				if player.Character == character then
					startPose(character)
				end
			end)
		end
	end)
	player.CharacterRemoving:Connect(function()
		stopPose()
	end)

	-- E is the ride prompt key while parked and the park key while riding.
	-- The server hides the ProximityPrompt during a ride, so this remote is
	-- the only E interaction available on the bike until it parks.
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessedEvent: boolean)
		if gameProcessedEvent then
			return
		end
		if input.KeyCode == Enum.KeyCode.E and player:GetAttribute("RidingBike") == true then
			Net.fireServer(Net.Events.ParkBike)
		end
	end)

	syncRidingState()
end

return BikeRideController
