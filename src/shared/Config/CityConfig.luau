--!strict
-- World layout tuning for the procedural skyline. Everything that shapes the
-- generated city lives here so tuning never requires editing the generator.

local CityConfig = {}

CityConfig.BlockSize = 96
CityConfig.StreetWidth = 34
-- Cells from the centre in each direction.
CityConfig.GridExtent = 4
-- Fixed seed: every server generates an identical city.
CityConfig.Seed = 20261207
-- Street trees are placed on this share of eligible corners.
CityConfig.TreeChance = 0.55
-- Some blocks also get a shorter companion tower at this probability.
CityConfig.CompanionChance = 0.34

return CityConfig