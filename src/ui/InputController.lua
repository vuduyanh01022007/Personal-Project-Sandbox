--!nolint
-- Context-sensitive input: ground vs air changes what each key does.
--   Ground:  LMB = bump,  Q = set,   Ctrl = dive
--   Air:     LMB = spike, Q = block (near net), E = jump-set
--   Always:  F = ability, WASD = move (Roblox default), Space = jump.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local InputController = {}
InputController.__index = InputController

local AIR_THRESHOLD = 3.2 -- HRP height that counts as "airborne"

function InputController.new()
	local self = setmetatable({}, InputController)
	local player = Players.LocalPlayer
	self.player = player
	self.remotes = ReplicatedStorage:WaitForChild("Remotes", 30) or {}
	self.state = { mode = "practice", ballState = "idle", servePhase = false, yourServe = false }
	self.shiftLock = false

	if self.remotes.MatchState then
		self.remotes.MatchState.OnClientEvent:Connect(function(s)
			self.state = s or self.state
		end)
	end

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		self:onInput(input, gameProcessed)
	end)

	return self
end

function InputController:fire(name, ...)
	local remote = self.remotes[name]
	if remote then
		remote:FireServer(...)
	end
end

function InputController:isAirborne()
	local char = self.player.Character
	if char and char:FindFirstChild("HumanoidRootPart") then
		return char.HumanoidRootPart.Position.Y > AIR_THRESHOLD
	end
	return false
end

function InputController:onInput(input, gameProcessed)
	if gameProcessed then
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		self:onClick()
	elseif input.UserInputType == Enum.UserInputType.Keyboard then
		if UserInputService:GetFocusedTextBox() then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Q then
			self:onSetBlock()
		elseif key == Enum.KeyCode.E then
			self:fire("Hit", "jumpset")
		elseif key == Enum.KeyCode.F then
			self:fire("Special")
		elseif key == Enum.KeyCode.LeftControl or key == Enum.KeyCode.RightControl then
			self:fire("Dive")
		elseif key == Enum.KeyCode.LeftShift or key == Enum.KeyCode.RightShift then
			self.shiftLock = not self.shiftLock
		end
	end
end

function InputController:onClick()
	local s = self.state

	if s.mode == "2v2" then
		if s.servePhase and s.yourServe then
			self:fire("Serve")
		elseif s.active then
			if self:isAirborne() then
				self:fire("Hit", "spike")
			else
				self:fire("Hit", "bump")
			end
		end
	else
		if s.ballState == "idle" or s.ballState == "tossed" then
			self:fire("Serve")
		elseif self:isAirborne() then
			self:fire("Hit", "spike")
		else
			self:fire("Hit", "bump")
		end
	end
end

function InputController:onSetBlock()
	if self:isAirborne() then
		self:fire("Hit", "block")
	else
		self:fire("Hit", "set")
	end
end

return InputController
