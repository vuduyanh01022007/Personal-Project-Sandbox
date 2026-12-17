--!strict
-- Shared world layout. Keeping the main settlement anchors in one place stops
-- the trail, market, shelter, and travel systems from drifting apart.

export type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }

local WorldLayout = {}

WorldLayout.TerrainExtent = 680
WorldLayout.FarmCenter = Vector3.new(0, 0, 0)
WorldLayout.FarmHalfExtent = 55
WorldLayout.FarmEdgeX = 24

WorldLayout.MarketCenter = Vector3.new(0, 0, 180)
WorldLayout.MarketWidth = 96
WorldLayout.MarketDepth = 46
WorldLayout.MarketStallZ = 180
WorldLayout.MarketStallX = { -28, 0, 28 }
WorldLayout.WorkshopPosition = Vector3.new(0, 0, 208)

WorldLayout.ShelterBaseX = 250
WorldLayout.ShelterStartZ = -142
WorldLayout.ShelterSpacing = 142
WorldLayout.ShelterColumns = 3
WorldLayout.ShelterRows = 4
WorldLayout.ShelterHalfExtent = 90
WorldLayout.ShelterTrailEndX = 184

function WorldLayout.shelterLanePosition(lane: number): Vector3
	local column = lane % WorldLayout.ShelterColumns
	local row = lane // WorldLayout.ShelterColumns
	-- Start in the middle row so the first player's yard sits on the lane that
	-- runs straight out from the farm instead of far off to one side.
	local centredRow = (row + 1) % WorldLayout.ShelterRows
	return Vector3.new(
		WorldLayout.ShelterBaseX + column * WorldLayout.ShelterSpacing,
		0,
		WorldLayout.ShelterStartZ + centredRow * WorldLayout.ShelterSpacing
	)
end

function WorldLayout.maxShelterLanes(): number
	return WorldLayout.ShelterColumns * WorldLayout.ShelterRows
end

function WorldLayout.getExclusions(): { Rect }
	local market = WorldLayout.MarketCenter
	local shelterHalf = WorldLayout.ShelterHalfExtent
	local shelterLeft = WorldLayout.ShelterBaseX - shelterHalf
	local shelterRight = WorldLayout.ShelterBaseX
		+ (WorldLayout.ShelterColumns - 1) * WorldLayout.ShelterSpacing
		+ shelterHalf
	local shelterTop = WorldLayout.ShelterStartZ - shelterHalf
	local shelterBottom = WorldLayout.ShelterStartZ
		+ (WorldLayout.ShelterRows - 1) * WorldLayout.ShelterSpacing
		+ shelterHalf

	return {
		-- Farm, spawn, and the surrounding working yard.
		{
			MinX = -WorldLayout.FarmHalfExtent,
			MaxX = WorldLayout.FarmHalfExtent,
			MinZ = -WorldLayout.FarmHalfExtent,
			MaxZ = WorldLayout.FarmHalfExtent,
		},
		-- Market square and its stalls.
		{
			MinX = market.X - WorldLayout.MarketWidth * 0.5,
			MaxX = market.X + WorldLayout.MarketWidth * 0.5,
			MinZ = market.Z - WorldLayout.MarketDepth * 0.5 - 8,
			MaxZ = market.Z + WorldLayout.MarketDepth * 0.5 + 8,
		},
		-- The tree-lined avenue between farm and market.
		{ MinX = -18, MaxX = 18, MinZ = 20, MaxZ = 162 },
		-- Farm to shelter lane.
		{
			MinX = WorldLayout.FarmEdgeX - 4,
			MaxX = WorldLayout.ShelterTrailEndX + 8,
			MinZ = -8,
			MaxZ = 8,
		},
		-- The shelter neighbourhood. It is a flat district with paved lanes;
		-- terrain and groves frame it from outside.
		{ MinX = shelterLeft, MaxX = shelterRight, MinZ = shelterTop, MaxZ = shelterBottom },
		-- Phase 3 expansion farms.
		{ MinX = 28, MaxX = 76, MinZ = -100, MaxZ = -56 },
		{ MinX = -84, MaxX = -28, MinZ = -108, MaxZ = -64 },
		-- Mountain range: blocky connected peaks, trailhead, and expanded west
		-- foothills. Stays clear of Coastal Orchard (x -84..-28) and the coast
		-- exclusions; TerrainBuilder keeps this flat for the hand-built range.
		{ MinX = -430, MaxX = -90, MinZ = -180, MaxZ = 195 },
		-- Coast, beach, pier, sea features, and the open ocean rework. Covers
		-- the full sea footprint plus the scatter margin out to TerrainExtent
		-- so meadow trees and terrain tiles never spawn in the water.
		{ MinX = -680, MaxX = 680, MinZ = -680, MaxZ = -95 },
	}
end

return WorldLayout
