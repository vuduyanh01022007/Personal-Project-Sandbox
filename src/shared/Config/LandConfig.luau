--!strict
-- Phase 4 land expansion. Two scenic farming zones unlock with coins plus
-- Phase 3 forage materials. Plot positions are generated from a center,
-- column count, and spacing so LandService and the UI stay in sync.

local Types = require(script.Parent.Parent.Types)

local LandConfig = {}

LandConfig.StarterZoneId = "zone_starter_farm"
LandConfig.ZoneOrder = { "zone_cliffside_farm", "zone_coastal_farm" }

LandConfig.Zones = {
	{
		Id = "zone_cliffside_farm",
		DisplayName = "Cliffside Terrace",
		Description = "A wind-warmed stone terrace with a view across the whole cove.",
		Subtitle = "Elevated terraces above the cove",
		PlotCount = 6,
		Cost = 300,
		Materials = { forage_driftwood = 4 },
		GrowthMultiplier = 1.0,
		Center = Vector3.new(52, 6.1, -78),
		PlotSpacing = Vector2.new(12, 10),
		Columns = 3,
		-- Outside the locked rope, centred on the front edge and facing the
		-- approach so the deed reads clearly before the terrace is claimed.
		SignPosition = Vector3.new(52, 0, -58),
		SignYaw = 180,
	},
	{
		Id = "zone_coastal_farm",
		DisplayName = "Coastal Orchard",
		Description = "Salt-air beds beside the shore. Coastal crops grow 15% faster here.",
		Subtitle = "Salt-air beds by the shoreline",
		PlotCount = 8,
		Cost = 650,
		Materials = { forage_moon_shell = 3 },
		GrowthMultiplier = 1.15,
		Center = Vector3.new(-56, 1.8, -86),
		PlotSpacing = Vector2.new(11, 10),
		Columns = 4,
		-- Outside the orchard curb, centred on the front edge and facing the
		-- approach so the deed reads clearly before the beds are claimed.
		SignPosition = Vector3.new(-56, 0, -70),
		SignYaw = 180,
	},
} :: { [number]: Types.LandZoneDef }

function LandConfig.getZone(zoneId: string): Types.LandZoneDef?
	for _, zone in LandConfig.Zones do
		if zone.Id == zoneId then
			return zone
		end
	end
	return nil
end

function LandConfig.plotPositions(zone: Types.LandZoneDef): { Vector3 }
	local positions: { Vector3 } = {}
	local rows = math.ceil(zone.PlotCount / zone.Columns)
	for index = 1, zone.PlotCount do
		local column = (index - 1) % zone.Columns
		local row = math.floor((index - 1) / zone.Columns)
		local offsetX = (column - (zone.Columns - 1) / 2) * zone.PlotSpacing.X
		local offsetZ = (row - (rows - 1) / 2) * zone.PlotSpacing.Y
		table.insert(positions, zone.Center + Vector3.new(offsetX, 0, offsetZ))
	end
	return positions
end

return LandConfig
