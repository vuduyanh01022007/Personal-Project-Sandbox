--!strict
-- Boat rental tiers, handling, and dock coordinates. All values are shared so
-- the client can render cost text while the server owns every check and roll.

local OceanConfig = require(script.Parent.OceanConfig)

export type BoatTierDef = {
	Tier: number,
	Name: string,
	Description: string,
	MaxSpeed: number,
	ReverseSpeed: number,
	Acceleration: number,
	Deceleration: number,
	TurnRate: number,
	Radius: number,
	Coins: number,
	Materials: { [string]: number },
	HullColor: Color3,
	TrimColor: Color3,
	HasSail: boolean,
	StormCapable: boolean,
}

local Tiers: { BoatTierDef } = {
	{
		Tier = 1,
		Name = "Driftwood Rowboat",
		Description = "A humble free rowboat. Cozy steering, gentle pace, and all you need to reach the cove's quiet corners.",
		MaxSpeed = 23,
		ReverseSpeed = 9,
		Acceleration = 11,
		Deceleration = 16,
		TurnRate = 1.15,
		Radius = 3.6,
		Coins = 0,
		Materials = {},
		HullColor = Color3.fromRGB(150, 112, 76),
		TrimColor = Color3.fromRGB(108, 78, 52),
		HasSail = false,
		StormCapable = false,
	},
	{
		Tier = 2,
		Name = "Cedar Skiff",
		Description = "A sturdier cedar skiff with quicker oars. Cut through chop with less fuss.",
		MaxSpeed = 31,
		ReverseSpeed = 11,
		Acceleration = 13,
		Deceleration = 17,
		TurnRate = 1.32,
		Radius = 3.6,
		Coins = 180,
		Materials = { mat_wood = 4 },
		HullColor = Color3.fromRGB(166, 122, 78),
		TrimColor = Color3.fromRGB(121, 92, 62),
		HasSail = false,
		StormCapable = false,
	},
	{
		Tier = 3,
		Name = "Tideglass Sailboat",
		Description = "A swift sailboat that rides storms comfortably. The fastest way to the trench.",
		MaxSpeed = 40,
		ReverseSpeed = 12,
		Acceleration = 14,
		Deceleration = 19,
		TurnRate = 1.48,
		Radius = 3.8,
		Coins = 520,
		Materials = { mat_hardwood = 3, mat_resin = 2 },
		HullColor = Color3.fromRGB(94, 136, 150),
		TrimColor = Color3.fromRGB(236, 224, 198),
		HasSail = true,
		StormCapable = true,
	},
}

local BoatConfig = {}

BoatConfig.MaxTier = #Tiers
BoatConfig.Tiers = Tiers
BoatConfig.DefaultTier = 1

-- Dock and handling -------------------------------------------------------

BoatConfig.DockMarkerPosition = OceanConfig.DockSignPosition
BoatConfig.DockPromptRadius = OceanConfig.DockInteractionRadius
BoatConfig.DockSafePoint = OceanConfig.DockSafePoint
BoatConfig.SpawnX = OceanConfig.BoatSpawnPosition.X
BoatConfig.SpawnZ = OceanConfig.BoatSpawnPosition.Z
BoatConfig.SpawnYaw = 0
BoatConfig.SlipCenterX = OceanConfig.BoatSpawnPosition.X
BoatConfig.SlipCenterZ = OceanConfig.BoatSpawnPosition.Z

BoatConfig.HullSize = Vector3.new(5.2, 1.2, 9.5)
BoatConfig.SeatOffset = Vector3.new(0, 0.92, 1.2)
BoatConfig.SeatSize = Vector3.new(1.9, 0.55, 1.9)
BoatConfig.SeatName = "DriverSeat"
BoatConfig.ModelFolderName = "SaltpineBoats"

BoatConfig.DockKey = "C"
BoatConfig.FishSpeedThreshold = 3.0
BoatConfig.FishSpeedCancel = 4.0
BoatConfig.UnoccupiedDespawnSeconds = 60
BoatConfig.IdleCleanupSeconds = 60
BoatConfig.BoatLimitNearDistance = 28
BoatConfig.OuterFogDistance = 38
BoatConfig.PushbackCooldownSeconds = 5
BoatConfig.IdeaProximity = 1.5

-- Server tick rates. The physics loop runs on Heartbeat for smooth boat
-- control; the bounds and collectible loop runs at 4 Hz as specified.
BoatConfig.WalkerCheckInterval = 0.25
BoatConfig.BoatNearCheckInterval = 0.25
BoatConfig.SyncInterval = 0.25
BoatConfig.BobAmplitude = 0.09
BoatConfig.StormBobAmplitude = 0.24
BoatConfig.StormSpeedPenalty = 0.82
BoatConfig.RainSpeedPenalty = 0.9

BoatConfig.MinimumCoinsReserve = 75

BoatConfig.TutorialLines = {
	"WASD to steer",
	"Aim at water and press E to cast",
	"Hold still to fish",
	"Press [C] to dock",
}

BoatConfig.IdeaTitle = "New Idea: Sail the Cove."
BoatConfig.IdeaBody = "The Boat Dock is at the end of the pier."
BoatConfig.PushbackToast = "The current nudges you back to shore. Try a boat!"
BoatConfig.FogWarning = "Thick fog ahead. The cove's edge. Turn back."

function BoatConfig.getTier(tier: number): BoatTierDef
	for _, def in Tiers do
		if def.Tier == tier then
			return def
		end
	end
	return Tiers[1]
end

function BoatConfig.describeCost(tier: number): string
	local def = BoatConfig.getTier(tier)
	if def.Coins <= 0 and next(def.Materials) == nil then
		return "Free"
	end
	local parts = { `{def.Coins}c` }
	for itemId, count in def.Materials do
		table.insert(parts, `{count}× {itemId}`)
	end
	return table.concat(parts, " + ")
end

return BoatConfig
