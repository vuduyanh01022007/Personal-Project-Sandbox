--!strict
-- Client audio mixer. Owns three SoundGroups (music, ambience, SFX), a small
-- pooled set of 2D SFX players, and music ducking for discovery/serenity cues.
-- Never requires UIController so UI, feedback, music, and atmosphere can all
-- depend on it without a require cycle.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local SoundConfig = require(Config:WaitForChild("SoundConfig"))

local SettingsController = require(script.Parent.SettingsController)

export type GroupKind = "Music" | "Ambience" | "SFX"

export type PlayOptions = {
	Pitch: number?,
	VolumeScale: number?,
}

local GROUP_NAMES: { [GroupKind]: string } = {
	Music = "SaltpineMusic",
	Ambience = "SaltpineAmbience",
	SFX = "SaltpineSFX",
}

local POOL_SIZE = 12
local DUCK_FACTOR = 0.65
local DUCK_DOWN = 0.2
local DUCK_HOLD = 2.2
local DUCK_UP = 0.5

local SoundController = {}

local groups: { [GroupKind]: SoundGroup? } = {}
local pool: { Sound } = {}
local poolCursor = 0
local started = false
local pitchRandom = Random.new(os.time())

local duckToken = 0
local ducked = false
local musicTween: Tween? = nil

local function ensureGroup(kind: GroupKind): SoundGroup
	local cached = groups[kind]
	if cached and cached.Parent then
		return cached
	end
	local name = GROUP_NAMES[kind]
	local existing = SoundService:FindFirstChild(name)
	if existing and existing:IsA("SoundGroup") then
		groups[kind] = existing
		return existing
	end
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = 1
	group.Parent = SoundService
	groups[kind] = group
	return group
end

local function musicTargetVolume(): number
	if SettingsController.getBoolean("AudioMuted") then
		return 0
	end
	return math.clamp(SettingsController.getNumber("MusicVolume"), 0, 1)
end

local function tweenMusic(target: number, duration: number)
	local music = ensureGroup("Music")
	if musicTween then
		musicTween:Cancel()
		musicTween = nil
	end
	if duration <= 0 then
		music.Volume = target
		return
	end
	local tween = TweenService:Create(
		music,
		TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
		{ Volume = target }
	)
	musicTween = tween
	tween:Play()
end

local function duckMusic()
	duckToken += 1
	local token = duckToken
	ducked = true
	tweenMusic(musicTargetVolume() * DUCK_FACTOR, DUCK_DOWN)
	task.delay(DUCK_HOLD, function()
		if token ~= duckToken then
			return
		end
		ducked = false
		-- Restore to the *current* setting, which may have changed while the
		-- music was ducked.
		tweenMusic(musicTargetVolume(), DUCK_UP)
	end)
end

local function refreshVolumes()
	if not started then
		return
	end
	local muted = SettingsController.getBoolean("AudioMuted")
	local music = ensureGroup("Music")
	local ambience = ensureGroup("Ambience")
	local sfx = ensureGroup("SFX")
	if not ducked then
		music.Volume = if muted then 0 else math.clamp(SettingsController.getNumber("MusicVolume"), 0, 1)
	elseif muted then
		music.Volume = 0
	end
	ambience.Volume = if muted then 0 else math.clamp(SettingsController.getNumber("AmbienceVolume"), 0, 1)
	sfx.Volume = if muted then 0 else math.clamp(SettingsController.getNumber("SfxVolume"), 0, 1)
end

local function nextSound(): Sound
	if #pool < POOL_SIZE then
		local sound = Instance.new("Sound")
		sound.Name = `SaltpineCue{#pool + 1}`
		sound.Looped = false
		sound.Volume = 0
		sound.SoundGroup = ensureGroup("SFX")
		sound.Parent = SoundService
		table.insert(pool, sound)
		return sound
	end
	poolCursor = (poolCursor % #pool) + 1
	return pool[poolCursor]
end

-- Silently no-ops for unknown cues or cues without a reliable asset id.
function SoundController.play(cueName: string, options: PlayOptions?)
	if not started then
		SoundController.start()
	end
	if cueName == "DiscoveryChime" or cueName == "SerenityActivated" then
		duckMusic()
	end
	local cue = SoundConfig.get(cueName)
	if not cue or cue.SoundId == "" then
		return
	end

	local sound = nextSound()
	pcall(function()
		sound:Stop()
		sound.SoundId = cue.SoundId
		sound.SoundGroup = ensureGroup("SFX")
		sound.Volume = cue.BaseVolume * (if options and options.VolumeScale then options.VolumeScale else 1)
		local pitch = options and options.Pitch
		if not pitch then
			local minPitch = cue.PitchRange.Min
			local maxPitch = cue.PitchRange.Max
			pitch = if maxPitch > minPitch then pitchRandom:NextNumber(minPitch, maxPitch) else minPitch
		end
		sound.PlaybackSpeed = pitch or 1
		sound:Play()
	end)
end

-- Lazily creates a group so MusicController/AtmosphereController can call this
-- even before start() runs.
function SoundController.getGroup(kind: GroupKind): SoundGroup
	return ensureGroup(kind)
end

function SoundController.start()
	if started then
		return
	end
	started = true

	for _, kind in { "Music", "Ambience", "SFX" } do
		ensureGroup(kind :: GroupKind)
	end
	refreshVolumes()

	for _, key in { "MusicVolume", "AmbienceVolume", "SfxVolume", "AudioMuted" } do
		SettingsController.onChanged(key, function()
			refreshVolumes()
		end)
	end

	print("[SaltpineCove][Sound] mixer groups, SFX pool, and ducking ready")
end

return SoundController
