--!strict
-- Client settings store. Controllers read and write through here so one change
-- updates music, ambience, weather, waves, and camera together, and the server
-- stays in sync for persisted preferences.
--
-- Values are mixed: booleans for toggles, numbers (0..1) for the audio mixer,
-- and strings for the graphics quality. Listeners receive the raw value.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local SettingsController = {}

export type SettingValue = boolean | number | string

export type SettingKey =
	"MusicEnabled"
	| "SoundEnabled"
	| "WeatherEffectsEnabled"
	| "OceanWavesEnabled"
	| "FirstPerson"
	| "AudioMuted"
	| "MusicVolume"
	| "AmbienceVolume"
	| "SfxVolume"
	| "GraphicsQuality"
	| "ProtectUpgradeMaterials"

export type Listener = (value: any) -> ()

local DEFAULTS: { [string]: SettingValue } = {
	MusicEnabled = true,
	SoundEnabled = true,
	WeatherEffectsEnabled = true,
	OceanWavesEnabled = true,
	FirstPerson = false,
	AudioMuted = false,
	MusicVolume = 0.7,
	AmbienceVolume = 0.75,
	SfxVolume = 0.85,
	GraphicsQuality = "High",
	ProtectUpgradeMaterials = true,
}

-- Keys whose server writes are throttled while a slider is dragged.
local THROTTLED_KEYS: { [string]: boolean } = {
	MusicVolume = true,
	AmbienceVolume = true,
	SfxVolume = true,
}
local WRITE_INTERVAL = 0.1

local values: { [string]: SettingValue } = {}
for key, value in DEFAULTS do
	values[key] = value
end

-- Plain callback lists instead of BindableEvents: deterministic ordering,
-- synchronous delivery, and no instance lifetime to manage.
local listeners: { [string]: { Listener } } = {}
local started = false

-- Pending throttled writes; the latest value per key always wins.
local pendingWrites: { [string]: SettingValue } = {}
local flushScheduled = false
local lastWriteAt = 0

local function notify(key: string, value: SettingValue)
	local callbacks = listeners[key]
	if not callbacks then
		return
	end
	for _, callback in callbacks do
		local ok = pcall(callback, value)
		if not ok then
			warn(`[SaltpineCove][Settings] listener for {key} failed`)
		end
	end
end

local function flushPending()
	flushScheduled = false
	local now = os.clock()
	local wait = WRITE_INTERVAL - (now - lastWriteAt)
	if wait > 0 then
		flushScheduled = true
		task.delay(wait, flushPending)
		return
	end
	lastWriteAt = now
	local keys: { string } = {}
	for key in pendingWrites do
		table.insert(keys, key)
	end
	for _, key in keys do
		local value = pendingWrites[key]
		pendingWrites[key] = nil
		if value ~= nil then
			Net.fireServer(Net.Events.UpdateSetting, key, value)
		end
	end
end

local function sendToServer(key: string, value: SettingValue)
	if THROTTLED_KEYS[key] then
		pendingWrites[key] = value
		if not flushScheduled then
			flushScheduled = true
			task.spawn(flushPending)
		end
		return
	end
	Net.fireServer(Net.Events.UpdateSetting, key, value)
end

-- Validates and normalises an incoming value. Returns nil when the value does
-- not fit the setting's declared type.
local function coerce(key: string, value: any): SettingValue?
	local default = DEFAULTS[key]
	if default == nil then
		return nil
	end
	if typeof(default) == "boolean" then
		return if typeof(value) == "boolean" then value else nil
	elseif typeof(default) == "number" then
		if typeof(value) ~= "number" then
			return nil
		end
		local numeric = value :: number
		if numeric ~= numeric or numeric == math.huge or numeric == -math.huge then
			return nil
		end
		return math.clamp(numeric, 0, 1)
	end
	-- The only string setting today is GraphicsQuality.
	if key == "GraphicsQuality" then
		if value == "High" or value == "Lite" then
			return value :: string
		end
		return nil
	end
	return nil
end

function SettingsController.start()
	if started then
		return
	end
	started = true
end

-- Generic read. Boolean callers can keep using this in a condition; typed
-- helpers below exist for controllers that want a checked value.
function SettingsController.get(key: string): any
	local value = values[key]
	if value == nil then
		return DEFAULTS[key]
	end
	return value
end

function SettingsController.getBoolean(key: string): boolean
	return SettingsController.get(key) == true
end

function SettingsController.getNumber(key: string): number
	local value = SettingsController.get(key)
	return if typeof(value) == "number" then value else 0
end

function SettingsController.getString(key: string): string
	local value = SettingsController.get(key)
	return if typeof(value) == "string" then value else ""
end

function SettingsController.set(key: string, value: any)
	local nextValue = coerce(key, value)
	if nextValue == nil then
		if DEFAULTS[key] == nil then
			warn(`[SaltpineCove][Settings] ignored unknown setting "{key}"`)
		else
			warn(`[SaltpineCove][Settings] ignored invalid value for "{key}"`)
		end
		return
	end
	if values[key] == nextValue then
		return
	end
	values[key] = nextValue
	-- Local listeners run immediately, even for throttled slider writes; only
	-- the network echo is rate-limited.
	notify(key, nextValue)
	sendToServer(key, nextValue)
end

function SettingsController.onChanged(key: string, callback: Listener)
	local callbacks = listeners[key]
	if not callbacks then
		callbacks = {}
		listeners[key] = callbacks
	end
	table.insert(callbacks, callback)
end

-- Snapshot path: adopt server values without echoing them back to the server.
-- Missing keys (Privacy, BlockedVisitors, older saves) are ignored and keep the
-- current defaults. Unknown keys never enter the store.
function SettingsController.apply(settingsTable: any)
	if typeof(settingsTable) ~= "table" then
		return
	end
	for key in DEFAULTS do
		local incoming = settingsTable[key]
		local nextValue = coerce(key, incoming)
		if nextValue ~= nil and values[key] ~= nextValue then
			values[key] = nextValue
			notify(key, nextValue)
		end
	end
end

return SettingsController
