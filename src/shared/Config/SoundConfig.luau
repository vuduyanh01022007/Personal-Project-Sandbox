--!strict
-- Cozy SFX cue registry. The client SoundController looks cues up by name,
-- plays them through a pooled Sound at BaseVolume with a randomised pitch in
-- PitchRange, and silently skips cues whose SoundId is "" (no reliable
-- built-in exists for those yet). Only safe built-in rbxasset://sounds/...
-- ids are used here, and every volume stays gentle.

export type Cue = {
	SoundId: string,
	BaseVolume: number,
	PitchRange: { Min: number, Max: number },
}

local CUES: { [string]: Cue } = {
	UiClick = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		BaseVolume = 0.3,
		PitchRange = { Min = 0.98, Max = 1.04 },
	},
	UiOpen = {
		SoundId = "rbxasset://sounds/switch3.wav",
		BaseVolume = 0.3,
		PitchRange = { Min = 0.97, Max = 1.03 },
	},
	UiClose = {
		SoundId = "rbxasset://sounds/switch3.wav",
		BaseVolume = 0.26,
		PitchRange = { Min = 0.94, Max = 1.0 },
	},
	PlantSeed = {
		SoundId = "",
		BaseVolume = 0.35,
		PitchRange = { Min = 0.96, Max = 1.04 },
	},
	WaterSplash = {
		SoundId = "rbxasset://sounds/impact_water.mp3",
		BaseVolume = 0.38,
		PitchRange = { Min = 0.96, Max = 1.04 },
	},
	HarvestPop = {
		SoundId = "rbxasset://sounds/sound.mp3",
		BaseVolume = 0.34,
		PitchRange = { Min = 0.98, Max = 1.06 },
	},
	HarvestMutated = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		BaseVolume = 0.4,
		PitchRange = { Min = 1.0, Max = 1.06 },
	},
	CoinClink = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		BaseVolume = 0.34,
		PitchRange = { Min = 1.02, Max = 1.06 },
	},
	FurniturePlace = {
		SoundId = "rbxasset://sounds/sound.mp3",
		BaseVolume = 0.34,
		PitchRange = { Min = 0.95, Max = 1.02 },
	},
	FurniturePickup = {
		SoundId = "rbxasset://sounds/switch3.wav",
		BaseVolume = 0.28,
		PitchRange = { Min = 0.96, Max = 1.03 },
	},
	ShelterUpgrade = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		BaseVolume = 0.42,
		PitchRange = { Min = 0.97, Max = 1.04 },
	},
	ForagePick = {
		SoundId = "rbxasset://sounds/sound.mp3",
		BaseVolume = 0.3,
		PitchRange = { Min = 0.97, Max = 1.05 },
	},
	BobberPlop = {
		SoundId = "rbxasset://sounds/impact_water.mp3",
		BaseVolume = 0.34,
		PitchRange = { Min = 0.94, Max = 1.0 },
	},
	FishCatch = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		BaseVolume = 0.38,
		PitchRange = { Min = 0.99, Max = 1.06 },
	},
	DiscoveryChime = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		BaseVolume = 0.4,
		PitchRange = { Min = 1.0, Max = 1.06 },
	},
	SerenityActivated = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		BaseVolume = 0.34,
		PitchRange = { Min = 0.94, Max = 1.0 },
	},
	ErrorSoft = {
		SoundId = "rbxasset://sounds/switch3.wav",
		BaseVolume = 0.24,
		PitchRange = { Min = 0.94, Max = 0.99 },
	},
}

local SoundConfig = {}

SoundConfig.Cues = CUES

function SoundConfig.get(name: string): Cue?
	return CUES[name]
end

return SoundConfig
