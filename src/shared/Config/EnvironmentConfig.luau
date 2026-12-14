--!strict
-- Atmosphere tuning: day/night pacing, torch lighting, and scenery density.
--
-- A full day is 24 real minutes:
--   Morning 6:00 -> 12:00  = 8 minutes
--   Noon   12:00 -> 18:00  = 8 minutes
--   Night  18:00 -> 6:00   = 8 minutes

local EnvironmentConfig = {
	MorningSeconds = 480,
	NoonSeconds = 480,
	NightSeconds = 480,
	StartClock = 8,

	DayBrightness = 2.4,
	NightBrightness = 1.0,
	DayAmbient = Color3.fromRGB(107, 115, 128),
	NightAmbient = Color3.fromRGB(38, 45, 62),
	DayOutdoorAmbient = Color3.fromRGB(143, 153, 168),
	NightOutdoorAmbient = Color3.fromRGB(58, 68, 92),

	TorchLightColor = Color3.fromRGB(255, 168, 86),
	TorchRange = 18,
	TorchBrightness = 1.8,
	TorchFlameSize = 3.2,

	LampLightColor = Color3.fromRGB(255, 188, 112),
	LampRange = 30,
	LampBrightness = 3.4,
	LampOffColor = Color3.fromRGB(118, 94, 62),

	-- Soft, slow, instrumental jazz ONLY. No funk, swing, vocals,
	-- drums-forward tracks, or upbeat/energetic pieces. Each track was checked
	-- for a low tempo and gentle loudness; Gain trims per-track level. The full
	-- annotated track list with YouTube Music links lives in
	-- docs/JAZZ_PLAYLIST.md and docs/JAZZ_PLAYLIST.csv.
	JazzVolume = 0.26,
	JazzPlaylist = {
		{
			Id = "rbxassetid://1845341094",
			Title = "Chill Jazz",
			Artist = "Simon Leonard Thorpe & John Graham Donaldson",
			Gain = 1.0,
		},
		{
			Id = "rbxassetid://1841979451",
			Title = "Piano Bar Jazz (a)",
			Artist = "Christopher Willis",
			Gain = 1.2,
		},
		{
			Id = "rbxassetid://1837196544",
			Title = "Palm Beach",
			Artist = "Andre Charlier & Benoit Sourisse",
			Gain = 0.95,
		},
		{
			Id = "rbxassetid://1845458027",
			Title = "Smooth Nylons",
			Artist = "Kenny Salmon",
			Gain = 0.98,
		},
		{
			Id = "rbxassetid://1835520403",
			Title = "Deep Blue Jazz",
			Artist = "Gilles Cardoni",
			Gain = 1.25,
		},
		{
			Id = "rbxassetid://1843265221",
			Title = "Hotel Lobby",
			Artist = "Serhan Aykac",
			Gain = 1.0,
		},
		{
			Id = "rbxassetid://1841999382",
			Title = "Smooth Elevator Operator (b)",
			Artist = "Mark Allaway & Jeffrey Lardner",
			Gain = 0.92,
		},
		{
			Id = "rbxassetid://140464228692903",
			Title = "Smooth Jazz Nights",
			Artist = "Algaradio",
			Gain = 0.82,
		},
	},

	TreeCount = 190,
	BushCount = 105,
	FlowerCount = 320,
}

return EnvironmentConfig
