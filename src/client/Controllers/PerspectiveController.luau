--!strict
-- Optional first-person view. The default Roblox camera stays third-person;
-- pressing P (or the HUD menu button) locks it to the character's head. The
-- FirstPerson preference lives in SettingsController so the Settings panel and
-- the P hotkey always agree.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local SettingsController = require(script.Parent.SettingsController)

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

-- Adopt a value coming from the settings store: apply the camera and tell the
-- HUD once, only when it actually changed.
local function notifyListeners()
	for _, listener in listeners do
		listener(firstPerson)
	end
end

local function sync(value: boolean)
	if firstPerson == value then
		return
	end
	firstPerson = value
	applyCameraMode()
	notifyListeners()
end

function PerspectiveController.isFirstPerson(): boolean
	return SettingsController.get("FirstPerson")
end

function PerspectiveController.onChanged(listener: Listener)
	table.insert(listeners, listener)
	listener(SettingsController.get("FirstPerson"))
end

function PerspectiveController.setFirstPerson(value: boolean)
	SettingsController.set("FirstPerson", value)
end

function PerspectiveController.toggle()
	SettingsController.set("FirstPerson", not SettingsController.get("FirstPerson"))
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

	firstPerson = SettingsController.get("FirstPerson")
	applyCameraMode()
	SettingsController.onChanged("FirstPerson", sync)
	-- A snapshot may have landed before this controller started; make sure the
	-- HUD label matches the camera that start() just applied.
	notifyListeners()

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
