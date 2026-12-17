--!strict
-- Ocean layout, fishing regions, and movement limits. Coordinate space matches
-- the world: north (open sea) is -Z, the shoreline runs along WaterlineZ.
--
-- Three explicit limits:
--   ShoreWalkLimit  on-foot wading distance offshore of the waterline (studs)
--   BoatLimit       outer boat rectangle (40 studs inside the sea bounds)
--   FishingBounds   water area where fish can be caught (full playable sea)

export type OceanRegion = "Shallows" | "Reef" | "OpenSea" | "DeepTrench"

export type BoundsRect = {
	MinX: number,
	MaxX: number,
	MinZ: number,
	MaxZ: number,
}

export type CircleZone = {
	X: number,
	Z: number,
	Radius: number,
}

local OceanConfig = {}

OceanConfig.WaterlineZ = -163
OceanConfig.ShoreWalkLimit = 16
OceanConfig.ShoreWalkLimitZ = OceanConfig.WaterlineZ - OceanConfig.ShoreWalkLimit -- -179
OceanConfig.BuoyLineZ = OceanConfig.ShoreWalkLimitZ -- docks and signs sit along this line
OceanConfig.WaterTopOffset = 0.45

OceanConfig.SeaBounds = {
	MinX = -600,
	MaxX = 600,
	MinZ = -660,
	MaxZ = OceanConfig.WaterlineZ,
} :: BoundsRect

OceanConfig.FishingBounds = {
	MinX = OceanConfig.SeaBounds.MinX,
	MaxX = OceanConfig.SeaBounds.MaxX,
	MinZ = OceanConfig.SeaBounds.MinZ,
	MaxZ = OceanConfig.SeaBounds.MaxZ,
} :: BoundsRect

local BOAT_MARGIN = 40
OceanConfig.BoatMargin = BOAT_MARGIN
OceanConfig.BoatBounds = {
	MinX = OceanConfig.SeaBounds.MinX + BOAT_MARGIN,
	MaxX = OceanConfig.SeaBounds.MaxX - BOAT_MARGIN,
	MinZ = OceanConfig.SeaBounds.MinZ + BOAT_MARGIN,
	MaxZ = -184, -- shoreward boat edge sits on the buoy line
} :: BoundsRect

-- Top-level boat limit in world terms: outer edges all sit 40 studs inside the
-- map sea rectangle; the inner edge is the wading limit.
OceanConfig.BoatLimit = {
	MinX = OceanConfig.BoatBounds.MinX,
	MaxX = OceanConfig.BoatBounds.MaxX,
	MinZ = OceanConfig.BoatBounds.MinZ,
	MaxZ = OceanConfig.BoatBounds.MaxZ,
} :: BoundsRect

-- Region definitions ------------------------------------------------------

OceanConfig.Regions = {
	Shallows = {
		Name = "Shallows",
		Subtitle = "The wading shelf beside the beach",
		Bounds = { MinX = -600, MaxX = 600, MinZ = -225, MaxZ = OceanConfig.WaterlineZ },
	},
	Reef = {
		Name = "Reef",
		Subtitle = "Coral garden around the sunken grotto",
		Center = { X = 110, Z = -350 },
		Radius = 58,
	},
	OpenSea = {
		Name = "OpenSea",
		Subtitle = "Open water from the buoys to the trench lip",
		Bounds = { MinX = -600, MaxX = 600, MinZ = -430, MaxZ = -225 },
	},
	DeepTrench = {
		Name = "DeepTrench",
		Subtitle = "Cold blue water over the deep trench",
		Bounds = { MinX = -600, MaxX = 600, MinZ = -660, MaxZ = -430 },
	},
}

OceanConfig.RegionOrder = { "Shallows", "Reef", "OpenSea", "DeepTrench" }

OceanConfig.ReefCenter = { X = 110, Z = -350 }
OceanConfig.ReefRadius = 58
OceanConfig.TrenchZ = -430
OceanConfig.ShallowsDepthZ = -225

-- Landmarks and points of interest ----------------------------------------

OceanConfig.PierDeckZMin = -252
OceanConfig.PierDeckZMax = -154
OceanConfig.PierDeckYOffset = 1.1
OceanConfig.PierDeckTopOffset = 1.3
OceanConfig.DockSafePoint = Vector3.new(0, 1.3, -247)
OceanConfig.DockSignPosition = Vector3.new(-6, 1.3, -255.4)
OceanConfig.DockPromptPosition = Vector3.new(-6, 5.4, -255.4)
OceanConfig.DockInteractionRadius = 16
OceanConfig.BoatSpawnPosition = Vector3.new(-26, 0, -236)
OceanConfig.SlipFingerCenter = Vector3.new(-18, 0, -238)
OceanConfig.SlipFingerSize = Vector3.new(8, 0.35, 24)

OceanConfig.Lighthouse = { X = -250, Z = -470, Radius = 22, Height = 34 }
OceanConfig.Islands = {
	{ Name = "Gull Rock", X = 130, Z = -280, Radius = 20, Height = 1.5 },
	{ Name = "Heron Cay", X = -170, Z = -330, Radius = 17, Height = 1.4 },
}
OceanConfig.Shipwreck = { X = 280, Z = -500, Radius = 18 }
OceanConfig.KelpForest = { X = -430, Z = -330, Radius = 36 }
OceanConfig.WhaleSpout = { X = -110, Z = -610 }
OceanConfig.DockWalkwayRect = { MinX = -6, MaxX = 6, MinZ = -252, MaxZ = -154 }
OceanConfig.DockHeadRect = { MinX = -16, MaxX = 16, MinZ = -260, MaxZ = -250 }

-- Small walkable boxes used by the server-side soft pushback check so boats
-- and walkable planks can stay usable past the wading limit.
OceanConfig.WalkableRects = {
	{ MinX = -6, MaxX = 6, MinZ = -252, MaxZ = -154 },
	{ MinX = -16, MaxX = 16, MinZ = -260, MaxZ = -250 },
	{ MinX = -22, MaxX = -14, MinZ = -250, MaxZ = -226 },
	-- Short gangway from the pier deck onto the floating slip finger.
	{ MinX = -14, MaxX = -6, MinZ = -240, MaxZ = -236 },
}
OceanConfig.WalkableCircles = {
	{ X = 130, Z = -280, Radius = 12 },
	{ X = -170, Z = -330, Radius = 10 },
	{ X = -250, Z = -470, Radius = 7 },
}

-- Hotspot / collectible tuning --------------------------------------------

OceanConfig.HotspotMinSeconds = 55
OceanConfig.HotspotMaxSeconds = 110
OceanConfig.HotspotDurationMin = 120
OceanConfig.HotspotDurationMax = 180
OceanConfig.HotspotRadius = 10
OceanConfig.HotspotLuckMultiplier = 1.3

OceanConfig.CollectibleCrateRespawnMin = 75
OceanConfig.CollectibleCrateRespawnMax = 120
OceanConfig.CollectibleBottleRespawnMin = 90
OceanConfig.CollectibleBottleRespawnMax = 150
OceanConfig.CollectibleCrateMax = 4
OceanConfig.CollectibleBottleMax = 3
OceanConfig.CollectiblePickupRadius = 16
OceanConfig.CollectibleDriftSpeed = 0.45

OceanConfig.BottleLoot = {
	{ ItemId = "forage_sea_glass", Weight = 40 },
	{ ItemId = "forage_driftwood", Weight = 25 },
	{ ItemId = "forage_moon_shell", Weight = 15 },
	{ ItemId = "rare_amber_pearl", Weight = 8 },
}

-- Helpers -----------------------------------------------------------------

function OceanConfig.inRect(x: number, z: number, rect: BoundsRect): boolean
	return x >= rect.MinX and x <= rect.MaxX and z >= rect.MinZ and z <= rect.MaxZ
end

function OceanConfig.isInFishingBounds(x: number, z: number): boolean
	return OceanConfig.inRect(x, z, OceanConfig.FishingBounds)
end

function OceanConfig.isInReef(x: number, z: number): boolean
	local dx = x - OceanConfig.ReefCenter.X
	local dz = z - OceanConfig.ReefCenter.Z
	return dx * dx + dz * dz <= OceanConfig.ReefRadius * OceanConfig.ReefRadius
end

function OceanConfig.getRegion(x: number, z: number): OceanRegion
	if OceanConfig.isInReef(x, z) then
		return "Reef"
	end
	if z <= OceanConfig.TrenchZ then
		return "DeepTrench"
	end
	if z <= OceanConfig.ShallowsDepthZ then
		return "OpenSea"
	end
	return "Shallows"
end

function OceanConfig.isWalkableRect(x: number, z: number): boolean?
	for _, rect in OceanConfig.WalkableRects do
		if OceanConfig.inRect(x, z, rect) then
			return true
		end
	end
	return nil
end

function OceanConfig.isWalkableCircle(x: number, z: number): boolean?
	for _, circle in OceanConfig.WalkableCircles do
		local dx = x - circle.X
		local dz = z - circle.Z
		if dx * dx + dz * dz <= circle.Radius * circle.Radius then
			return true
		end
	end
	return nil
end

-- Returns (distance past the allowed foot zone, nearest allowed point X, Z).
-- Distance 0 means the position is already allowed.
function OceanConfig.walkerOvershoot(x: number, z: number): (number, number, number)
	-- Allowed on-foot band: the wading strip inside SeaBounds (with a small
	-- margin from the world edge) and shoreward of ShoreWalkLimitZ+0.25.
	local minX = OceanConfig.SeaBounds.MinX + 8
	local maxX = OceanConfig.SeaBounds.MaxX - 8
	local bestX = math.clamp(x, minX, maxX)
	local bestZ = math.max(z, OceanConfig.ShoreWalkLimitZ + 0.25)
	if x == bestX and z == bestZ then
		return 0, x, z
	end
	local dx = bestX - x
	local dz = bestZ - z
	local overshoot = math.sqrt(dx * dx + dz * dz)
	-- Standing on a raised walkable (pier, dock, islands) is exempted
	-- separately by BoatService.
	return overshoot, bestX, bestZ
end

function OceanConfig.findCoastSafePoint(x: number, z: number): Vector3
	local px = math.clamp(x, -220, 220)
	local pz = math.min(math.max(z, OceanConfig.ShoreWalkLimitZ + 1.5), -156)
	return Vector3.new(px, 0, pz)
end

return OceanConfig
