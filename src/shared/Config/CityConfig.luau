--!strict
-- World layout tuning for the procedural skyline. Everything that shapes the
-- generated city lives here so tuning never requires editing the generator.

local CityConfig = {}

CityConfig.BlockSize = 96
CityConfig.StreetWidth = 34
-- Downtown cells from the centre in each direction.
CityConfig.GridExtent = 4
-- The whole city, including the neighbourhoods outside downtown.
CityConfig.NeighborhoodExtent = 10
-- Share of outer blocks that grow a neighbourhood instead of staying empty.
CityConfig.NeighborhoodChance = 0.88
-- The first few rings outside downtown hold low office blocks, then houses.
CityConfig.OfficeRingDepth = 3
CityConfig.OfficeMinHeight = 28
CityConfig.OfficeMaxHeight = 92
CityConfig.HouseMinHeight = 9
CityConfig.HouseMaxHeight = 28
-- Fixed seed: every server generates an identical city.
CityConfig.Seed = 20261207
-- Street trees are placed on this share of eligible corners.
CityConfig.TreeChance = 0.55
-- Some blocks also get a shorter companion tower at this probability.
CityConfig.CompanionChance = 0.34
-- The forest starts just outside the invisible wall and runs far into the
-- distance. Spacing is the grid step between candidate trees.
CityConfig.BarrierHalfExtent = 1500
CityConfig.BarrierHeight = 1600
CityConfig.ForestInnerRadius = 1600
CityConfig.ForestOuterRadius = 2600
CityConfig.ForestSpacing = 64
CityConfig.ForestChance = 0.72

return CityConfig
