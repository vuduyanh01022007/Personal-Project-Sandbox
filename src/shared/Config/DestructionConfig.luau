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
-- A tall shaft is split into chunks no taller than this.
DestructionConfig.ChunkHeight = 10
-- Hard cap on new debris per building, so a crash cannot flood the server.
DestructionConfig.MaxChunks = 72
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
DestructionConfig.GroundDebrisMinSize = 1.6
DestructionConfig.GroundDebrisMaxSize = 5.5
DestructionConfig.GroundExplosionRadius = 26

return DestructionConfig
