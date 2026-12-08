--!strict
-- Crash destruction tuning. A fast flying player who hits a tagged building
-- shatters it into physics debris; the reset remote rebuilds the city.
--
-- Speeds are studs per second, the same unit FlightConfig uses. 70 studs/s is
-- about 44 mph, comfortably above a normal walking bump.

local DestructionConfig = {}

DestructionConfig.CrashSpeed = 70
-- A single player cannot demolish two buildings in the same instant.
DestructionConfig.CrashCooldown = 0.6
-- How long pieces stay in the world before the engine cleans them up.
DestructionConfig.DebrisLifetime = 12
-- Target edge length for a debris cell. A part is divided into a grid of
-- cells about this size, then each cell spawns one random box.
DestructionConfig.ChunkSize = 8
-- No axis is split into more than this many cells.
DestructionConfig.MaxChunkDivisions = 16
-- Hard cap on new debris per building, so a crash cannot flood the server.
DestructionConfig.MaxChunks = 180
-- Share of the blocks that are small rather than medium.
DestructionConfig.ChunkSmallShare = 0.7
-- Block dimensions are a random fraction of the cell edge, picked per axis so
-- the result is a rectangular box. Small is 4-6 studs on an 8-stud cell;
-- medium is 6-10.
DestructionConfig.ChunkSmallScaleMin = 0.5
DestructionConfig.ChunkSmallScaleMax = 0.8
DestructionConfig.ChunkMediumScaleMin = 0.8
DestructionConfig.ChunkMediumScaleMax = 1.25
-- Never spawn a sliver, and jitter blocks inside their cell so the grid does
-- not read as a pattern.
DestructionConfig.ChunkMinEdge = 1.2
DestructionConfig.ChunkJitter = 0.22
-- Random tilt in radians, so boxes tumble instead of staying axis-aligned.
DestructionConfig.ChunkTiltMax = 0.35
-- Every debris block burns for this many seconds, then the fire goes out.
DestructionConfig.DebrisFireDuration = 5
-- Fire size is derived from the block's largest edge, scaled and clamped here.
DestructionConfig.DebrisFireSizeScale = 0.9
DestructionConfig.DebrisFireSizeMin = 3
DestructionConfig.DebrisFireSizeMax = 16
DestructionConfig.DebrisFireHeat = 9
DestructionConfig.DebrisFireColor = Color3.fromRGB(255, 132, 34)
DestructionConfig.DebrisFireSecondary = Color3.fromRGB(255, 224, 120)
-- Visual-only blast (no pressure, no damage).
DestructionConfig.ExplosionRadius = 22
DestructionConfig.ExplosionPositionLift = 2
-- Seconds between accepted reset requests.
DestructionConfig.ResetCooldown = 5
-- Players are returned to the spawn plaza on reset.
DestructionConfig.ResetSpawn = Vector3.new(0, 10, 0)
-- Random debris impulse, studs/s.
DestructionConfig.DebrisOutwardMin = 16
DestructionConfig.DebrisOutwardMax = 36
DestructionConfig.DebrisUpMin = 12
DestructionConfig.DebrisUpMax = 28
-- Share of the crashing player's velocity the pieces inherit.
DestructionConfig.DebrisInherit = 0.18

-- Ground impacts. A fast dive into the road or land throws up a crater,
-- asphalt chunks, and a blast. GroundCrashDownSpeed requires the body to be
-- actually descending, so a level skim or a slow landing does not count.
DestructionConfig.GroundCrashSpeed = 70
DestructionConfig.GroundCrashDownSpeed = 12
DestructionConfig.GroundCrashCooldown = 0.6
DestructionConfig.GroundCraterRadius = 16
DestructionConfig.GroundCraterLifetime = 24
DestructionConfig.GroundDebrisCount = 44
-- Ground chunks use the same 70% small / 30% medium split, but are measured
-- in absolute studs. Each axis is independent, so they are random boxes.
DestructionConfig.GroundDebrisSmallShare = 0.7
DestructionConfig.GroundDebrisSmallMin = 1.2
DestructionConfig.GroundDebrisSmallMax = 3.2
DestructionConfig.GroundDebrisMediumMin = 3.2
DestructionConfig.GroundDebrisMediumMax = 5.5
DestructionConfig.GroundExplosionRadius = 26

return DestructionConfig
