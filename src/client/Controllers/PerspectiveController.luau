--!strict
-- Optional first-person view. The default Roblox camera stays third-person;
-- pressing P (or the HUD menu button) locks it to the character's head. The
-- setting is client-side only and never touches gameplay state.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local PerspectiveController = {}

type Listener = (firstPerson: boolean) -> ()

local listeners: { Listener } = {}
local firstPerson = false
local started = false

-- Held seed bags, baskets, and rods sit right against the first-person lens
-- and swallow a quarter of the screen. Hide them locally while the camera is
-- at the head, then restore them on the way back to third-person.
local function applyToolVisibility()
	local player = Players.LocalPlayer
	local character = player and player.Character
	if not character then
		return
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") then
			for _, part in child:GetDescendants() do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = if firstPerson then 1 else 0
				end
			end
		end
	end
end

local function watchCharacter(character: Model)
	applyToolVisibility()
	character.DescendantAdded:Connect(function(descendant: Instance)
		if not firstPerson then
			return
		end
		if descendant:IsA("BasePart") and descendant:FindFirstAncestorOfClass("Tool") then
			descendant.LocalTransparencyModifier = 1
		end
	end)
end

local function applyCameraMode()
	local player = Players.LocalPlayer
	if player then
		player.CameraMode = if firstPerson
			then Enum.CameraMode.LockFirstPerson
			else Enum.CameraMode.Classic
	end
	applyToolVisibility()
end

function PerspectiveController.isFirstPerson(): boolean
	return firstPerson
end

function PerspectiveController.onChanged(listener: Listener)
	table.insert(listeners, listener)
	listener(firstPerson)
end

function PerspectiveController.setFirstPerson(value: boolean)
	if firstPerson == value then
		return
	end
	firstPerson = value
	applyCameraMode()
	for _, listener in listeners do
		listener(firstPerson)
	end
end

function PerspectiveController.toggle()
	PerspectiveController.setFirstPerson(not firstPerson)
end

function PerspectiveController.start()
	if started then
		return
	end
	started = true

	local player = Players.LocalPlayer
	local character = player.Character
	if character then
		watchCharacter(character)
	end
	player.CharacterAdded:Connect(watchCharacter)

	applyCameraMode()

	ContextActionService:BindAction(
		"SaltpineFirstPersonToggle",
		function(_actionName: string, inputState: Enum.UserInputState, _inputObject: InputObject)
			if inputState ~= Enum.UserInputState.Begin then
				return Enum.ContextActionResult.Pass
			end
			if UserInputService:GetFocusedTextBox() then
				return Enum.ContextActionResult.Pass
			end
			PerspectiveController.toggle()
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.KeyCode.P
	)

	print("[SaltpineCove][Perspective] first-person toggle ready on P")
end

return PerspectiveController
