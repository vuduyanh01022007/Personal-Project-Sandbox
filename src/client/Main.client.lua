--!nolint
-- Phase 1 client bootstrap: wires HUD, ball, character, actions and the
-- 1/2/3/R ball dispenser.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DefaultStats = require(ReplicatedStorage.Config.DefaultStats)
local PhysicsConfig = require(ReplicatedStorage.Config.PhysicsConfig)

local Phase1HUD = require(script.Parent.UI.Phase1HUD)
local BallController = require(script.Parent.BallController)
local CharacterController = require(script.Parent.Player.CharacterController)
local ActionController = require(script.Parent.Player.ActionController)
local BallDispenser = require(script.Parent.Debug.BallDispenser)

local player = Players.LocalPlayer
local stats = DefaultStats.new()

local hud = Phase1HUD.new()
local charCtrl = CharacterController.new(stats)
local ball = BallController.new()
local action = ActionController.new(charCtrl, ball, hud)
local dispenser = BallDispenser.new(ball, charCtrl, hud)

local shiftLock = false

-- Initial ball resting in front of the player.
task.spawn(function()
	local char = player.Character or player.CharacterAdded:Wait()
	local hrp = char:WaitForChild("HumanoidRootPart", 10)
	if not hrp then
		return
	end
	task.wait(0.5)
	local look = hrp.CFrame.LookVector
	local f = Vector3.new(look.X, 0, look.Z)
	if f.Magnitude < 0.01 then
		f = Vector3.new(0, 0, 1)
	end
	f = f.Unit
	local pos = hrp.Position + f * 2
	pos = Vector3.new(pos.X, PhysicsConfig.Court.FloorY + PhysicsConfig.BallRadius, pos.Z)
	ball:spawn(pos, Vector3.new(), Vector3.new(), 1)
	hud:feedback("Press 1 / 2 / 3 to spawn a ball")
end)

-- Input.
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		action:onLMBDown()
	elseif input.UserInputType == Enum.UserInputType.Keyboard then
		local k = input.KeyCode
		if k == Enum.KeyCode.Q then
			action:onQ()
		elseif k == Enum.KeyCode.E then
			action:onE()
		elseif k == Enum.KeyCode.LeftControl or k == Enum.KeyCode.RightControl then
			action:onCtrl()
		elseif k == Enum.KeyCode.LeftShift or k == Enum.KeyCode.RightShift then
			shiftLock = charCtrl:toggleShiftLock()
			hud:setShiftLock(shiftLock)
		elseif k == Enum.KeyCode.One then
			dispenser:spawn(1)
		elseif k == Enum.KeyCode.Two then
			dispenser:spawn(2)
		elseif k == Enum.KeyCode.Three then
			dispenser:spawn(3)
		elseif k == Enum.KeyCode.R then
			dispenser:reset()
		elseif k == Enum.KeyCode.F3 then
			hud:toggleDebug()
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		action:onLMBUp()
	end
end)

-- Update loop.
RunService.Heartbeat:Connect(function(dt)
	charCtrl:update(dt)
	action:update(dt)

	if hud.debugVisible then
		local state = charCtrl:isGrounded() and "Grounded" or "Airborne"
		if os.clock() < action.divingUntil then
			state = "Diving"
		end
		local tilt = ""
		if action.keys.W then
			tilt = tilt .. "W"
		end
		if action.keys.A then
			tilt = tilt .. "A"
		end
		if action.keys.S then
			tilt = tilt .. "S"
		end
		if action.keys.D then
			tilt = tilt .. "D"
		end
		hud:setDebugText(string.format(
			"State: %s\nBall speed: %.1f\nBall height: %.2f\nTilt: %s\nShiftLock: %s\nBall active: %s",
			state,
			ball:getVel().Magnitude,
			ball:getHeight(),
			tilt ~= "" and tilt or "-",
			tostring(shiftLock),
			tostring(ball:isActive())
		))
	end
end)

print("[Phase1] Client ready.")
