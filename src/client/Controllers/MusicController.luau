--!strict
-- Chill instrumental jazz BGM. Runs entirely on the client, crossfades between
-- licensed Creator Store tracks, and lets the player mute with M.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local EnvironmentConfig = require(Config:WaitForChild("EnvironmentConfig"))

local UIController = require(script.Parent.UIController)
local SettingsController = require(script.Parent.SettingsController)
local SoundController = require(script.Parent.SoundController)

local MusicController = {}

local VOLUME = EnvironmentConfig.JazzVolume
local FADE_IN = 2.8
local FADE_OUT = 2.0
local MIN_TRACK_GAP = 0.6

local sounds: { Sound } = {}
local activeSound: Sound? = nil
local activeGain = 1
local playlistOrder: { number } = {}
local playCursor = 0
local started = false

local advance: (Sound) -> ()
local scheduleFade: (Sound) -> ()

local function rebuildShuffle()
	playlistOrder = {}
	for index = 1, #EnvironmentConfig.JazzPlaylist do
		table.insert(playlistOrder, index)
	end
	local rng = Random.new(os.time() + math.floor(os.clock() * 1000))
	for index = #playlistOrder, 2, -1 do
		local swap = rng:NextInteger(1, index)
		playlistOrder[index], playlistOrder[swap] = playlistOrder[swap], playlistOrder[index]
	end
	playCursor = 0
end

local function nextTrackIndex(): number
	if #playlistOrder == 0 then
		rebuildShuffle()
	end
	playCursor += 1
	if playCursor > #playlistOrder then
		rebuildShuffle()
		playCursor = 1
	end
	return playlistOrder[playCursor]
end

local function fade(sound: Sound, targetVolume: number, duration: number)
	TweenService:Create(
		sound,
		TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ Volume = targetVolume }
	):Play()
end

local function createSound(name: string): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.Looped = false
	sound.Volume = 0
	-- The mixer group owns MusicVolume; per-track gain stays on the Sound.
	sound.SoundGroup = SoundController.getGroup("Music")
	sound.Parent = SoundService
	return sound
end

scheduleFade = function(sound: Sound)
	task.spawn(function()
		local waited = 0
		while sound.TimeLength <= 0 and waited < 20 do
			task.wait(0.5)
			waited += 0.5
			if activeSound ~= sound or not sound.IsPlaying then
				return
			end
		end

		local length = sound.TimeLength
		if length <= 0 then
			-- Track never loaded (asset removed or failed). Skip to the next one
			-- instead of going silent for the rest of the session.
			if activeSound == sound then
				warn("[SaltpineCove][Music] Track failed to load; skipping to the next.")
				advance(sound)
			end
			return
		end

		local remaining = math.max(length - sound.TimePosition - FADE_OUT, MIN_TRACK_GAP)
		task.wait(remaining)
		if activeSound ~= sound then
			return
		end
		advance(sound)
	end)
end

advance = function(fromSound: Sound)
	if fromSound ~= activeSound then
		return
	end

	local nextSound = if fromSound == sounds[1] then sounds[2] else sounds[1]
	local track = EnvironmentConfig.JazzPlaylist[nextTrackIndex()]
	if not track then
		return
	end

	nextSound.SoundId = track.Id
	nextSound.Volume = 0
	nextSound:Play()
	activeSound = nextSound
	activeGain = track.Gain or 1

	if not SettingsController.get("MusicEnabled") then
		fromSound:Stop()
	else
		fade(nextSound, VOLUME * activeGain, FADE_IN)
		fade(fromSound, 0, FADE_OUT)
		task.delay(FADE_OUT + 0.4, function()
			if activeSound ~= fromSound then
				fromSound:Stop()
			end
		end)
	end

	UIController.setNowPlaying(track.Title, track.Artist)
	print(`[SaltpineCove][Music] now playing {track.Title}`)
	scheduleFade(nextSound)
end

-- MusicEnabled is the single source of truth. Fading and the toast both happen
-- here, so the M hotkey and the Settings toggle never announce twice.
local function applyMusicSetting(enabled: boolean)
	local current = activeSound
	if current then
		fade(current, if enabled then VOLUME * activeGain else 0, if enabled then 1.6 else 0.5)
	end
	UIController.toast(
		if enabled then "Jazz is back on." else "Jazz muted. Press M to bring the music back.",
		"info"
	)
end

function MusicController.start()
	if started then
		return
	end
	started = true

	local first = createSound("SaltpineJazzA")
	local second = createSound("SaltpineJazzB")
	sounds = { first, second }

	first.Ended:Connect(function()
		if activeSound == first then
			advance(first)
		end
	end)
	second.Ended:Connect(function()
		if activeSound == second then
			advance(second)
		end
	end)

	rebuildShuffle()
	local track = EnvironmentConfig.JazzPlaylist[nextTrackIndex()]
	if track then
		first.SoundId = track.Id
		first.Volume = 0
		first:Play()
		activeSound = first
		activeGain = track.Gain or 1
		fade(first, if SettingsController.get("MusicEnabled") then VOLUME * activeGain else 0, FADE_IN + 1)
		UIController.setNowPlaying(track.Title, track.Artist)
		print(`[SaltpineCove][Music] now playing {track.Title}`)
		scheduleFade(first)
	end

	SettingsController.onChanged("MusicEnabled", function(enabled: boolean)
		applyMusicSetting(enabled)
	end)

	ContextActionService:BindAction(
		"SaltpineJazzToggle",
		function(_actionName: string, inputState: Enum.UserInputState, _inputObject: InputObject)
			if inputState == Enum.UserInputState.Begin then
				SettingsController.set("MusicEnabled", not SettingsController.get("MusicEnabled"))
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.KeyCode.M
	)

	print("[SaltpineCove][Music] soft chill jazz playlist started")
end

return MusicController
