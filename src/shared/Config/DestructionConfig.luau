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
DestructionConfig.DebrisShrinkDuration = 1.4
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

-- Building crash cluster. A normal crash only knocks a burst of chunks out of
-- the side that was hit; the building itself stays standing.
DestructionConfig.ClusterMinChunks = 28
DestructionConfig.ClusterMaxChunks = 52
DestructionConfig.ClusterRadius = 9
DestructionConfig.ClusterSpread = 46
DestructionConfig.ClusterUp = 22
DestructionConfig.ClusterExplosionRadius = 20
DestructionConfig.ClusterScorchRadius = 9
DestructionConfig.ClusterScorchLifetime = 24
DestructionConfig.ClusterCooldown = 1.2
-- Repeated sonic-boom hits needed before the whole building collapses.
DestructionConfig.ClusterHitsToCollapse = 3
DestructionConfig.ClusterCollapseDelay = 0.35
-- F takeoff leaves a cluster of blasts trailing behind the player.
DestructionConfig.TakeoffBlastCount = 4
DestructionConfig.TakeoffBlastRadius = 16
DestructionConfig.TakeoffBlastSpread = 20
DestructionConfig.TakeoffBlastBehind = 6
DestructionConfig.TakeoffBlastCooldown = 1
DestructionConfig.ClusterDebrisSmallShare = 0.7
DestructionConfig.ClusterDebrisSmallMin = 1.2
DestructionConfig.ClusterDebrisSmallMax = 3.2
DestructionConfig.ClusterDebrisMediumMin = 3.2
DestructionConfig.ClusterDebrisMediumMax = 5.5
-- Explosion flash used by every blast.
DestructionConfig.ExplosionFlashBrightness = 12
DestructionConfig.ExplosionFlashRange = 90
DestructionConfig.ExplosionFlashLifetime = 0.35
-- Enhanced sonic boom after this many normal booms.
DestructionConfig.BoomStreakToEnhance = 3
DestructionConfig.EnhancedBoomRadius = 600
DestructionConfig.EnhancedBoomExplosionRadius = 70
DestructionConfig.EnhancedBoomExplosionLift = 8
DestructionConfig.EnhancedBoomCooldown = 2
DestructionConfig.SonicBoomCooldown = 0.8
-- Impacts only explode during a sonic boom. The window starts when the boom
-- event arrives; the speed fallback covers the frame the event is still in
-- flight, and a notch dash (about 240 studs/s) never reaches it.
DestructionConfig.SonicBoomImpactWindow = 1.4
DestructionConfig.BoomImpactSpeed = 400
-- Boom events arrive after replication lag; at 600 mph the server's copy of
-- the root can trail the client by well over 40 studs.
DestructionConfig.SonicBoomMaxPositionError = 220
DestructionConfig.EnhancedBoomMaxBuildings = 20
DestructionConfig.EnhancedBoomMaxDelay = 0.8
-- If the player is already outside the city when the enhanced boom fires,
-- demolish the nearest buildings instead of doing nothing.
DestructionConfig.EnhancedBoomFallbackCount = 6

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
-- Every impact crater is built from a dark floor, sloped walls and a broken
-- rim, so it reads as a bowl from any angle.
DestructionConfig.CraterDepthScale = 0.22
DestructionConfig.CraterMaxDepth = 26
DestructionConfig.CraterSegments = 18
DestructionConfig.CraterRimChunks = 12

-- V skill: call a massive asteroid down from the sky. Every strike picks a
-- random size, and the size drives both the visible rock and the area it
-- flattens.
DestructionConfig.AsteroidCooldown = 12
DestructionConfig.AsteroidMinSize = 24
DestructionConfig.AsteroidMaxSize = 64
-- Dark grey rock, built from a core and several lumpy welded chunks.
DestructionConfig.AsteroidColor = Color3.fromRGB(68, 71, 76)
DestructionConfig.AsteroidLumpCount = 9
-- How high above the target the rock appears, how far past the target it
-- starts so it arcs into view from the sky, and how long it takes to fall.
DestructionConfig.AsteroidSpawnHeight = 430
DestructionConfig.AsteroidSpawnAhead = 320
DestructionConfig.AsteroidDrift = 80
DestructionConfig.AsteroidFallTime = 1.7
-- A bright spark and the red sky appear this long before the rock drops.
DestructionConfig.AsteroidTelegraphTime = 1.6
-- The storm lingers this long after the impact before it clears.
DestructionConfig.AsteroidSkyLinger = 2.6
DestructionConfig.AsteroidCraterLifetime = 90
-- The target must stay within this distance of the caster.
DestructionConfig.AsteroidMaxTargetDistance = 1000
-- No more than this many rocks may be falling at once on a server.
DestructionConfig.AsteroidMaxActive = 3
-- Destruction radius is the rock size times this scale.
DestructionConfig.AsteroidDestroyRadiusScale = 4
DestructionConfig.AsteroidMaxBuildings = 20
DestructionConfig.AsteroidMaxDelay = 1.1
DestructionConfig.AsteroidExplosionScale = 5
-- Boulders thrown from the crater use the same random box shapes as debris.
DestructionConfig.AsteroidDebrisCount = 130
DestructionConfig.AsteroidDebrisSmallShare = 0.55
DestructionConfig.AsteroidDebrisSmallMin = 2
DestructionConfig.AsteroidDebrisSmallMax = 5
DestructionConfig.AsteroidDebrisMediumMin = 5
DestructionConfig.AsteroidDebrisMediumMax = 10
DestructionConfig.AsteroidCraterRadiusScale = 2
DestructionConfig.AsteroidMaxCraterRadius = 160

-- C skill: a ten-second lightning storm. Bolts keep falling from above the
-- target area, connect with whatever is under them, and detonate on contact.
-- The sky turns deep blue and heavy with clouds for the duration.
DestructionConfig.LightningCooldown = 22
DestructionConfig.LightningMaxTargetDistance = 2400
-- The storm rakes the area continuously for this long. Bolts keep falling at
-- an irregular interval, rather than landing as one quick volley.
DestructionConfig.LightningBarrageDuration = 10
DestructionConfig.LightningBarrageRadius = 220
DestructionConfig.LightningStrikeIntervalMin = 0.4
DestructionConfig.LightningStrikeIntervalMax = 0.8
-- The sky has already darkened by the time the first bolt lands.
DestructionConfig.LightningTelegraphTime = 1.1
-- The blue sky holds this long after the last bolt before it clears.
DestructionConfig.LightningSkyLinger = 4
DestructionConfig.LightningMaxActive = 2
-- Bolts are raycast down from this height so they always fall from the sky.
DestructionConfig.LightningStrikeHeight = 520
DestructionConfig.LightningBlastRadius = 72
DestructionConfig.LightningExplosionScale = 3.2
DestructionConfig.LightningCraterRadius = 38
-- A sustained storm makes many craters, so they clear sooner than a one-shot.
DestructionConfig.LightningCraterLifetime = 30
-- Kept lower than the one-shot value: one storm now makes many strikes, and
-- this keeps the shared debris budget from culling chunks mid-air.
DestructionConfig.LightningDebrisCount = 20
-- A bolt also registers on the nearest buildings inside its blast.
DestructionConfig.LightningMaxSideBuildings = 5

-- X skill: reality break. The caster pinballs across the city in a zigzag,
-- exploding at every corner and ending in a wide light blast.
DestructionConfig.RealityBreakCooldown = 18
-- Top speed at the end of each leg. The dash eases in, so a higher ease makes
-- the start slower and the leg longer without raising the arrival speed.
DestructionConfig.RealityBreakSpeed = 3200
DestructionConfig.RealityBreakEase = 1.8
DestructionConfig.RealityBreakStep = 210
DestructionConfig.RealityBreakMinPoints = 8
DestructionConfig.RealityBreakMaxPoints = 12
DestructionConfig.RealityBreakMaxDistance = 2400
DestructionConfig.RealityBreakBlastRadius = 70
DestructionConfig.RealityBreakFinalRadius = 700
DestructionConfig.RealityBreakExplosionScale = 3.2
DestructionConfig.RealityBreakFinalScale = 16
DestructionConfig.RealityBreakCraterRadius = 28
DestructionConfig.RealityBreakFinalCraterRadius = 220
DestructionConfig.RealityBreakCraterLifetime = 45
DestructionConfig.RealityBreakMaxBuildings = 18
DestructionConfig.RealityBreakFinalMaxBuildings = 45
DestructionConfig.RealityBreakInvertDuration = 1.6
DestructionConfig.RealityBreakMaxActive = 1
-- Body timeline around the dash: the coil before the first leg, the recovery
-- after the last one, and how long the stages cross-fade. The server adds the
-- wind-up to every impact time, so the client's path starts after it.
DestructionConfig.RealityBreakWindUp = 0.3
DestructionConfig.RealityBreakExit = 1
DestructionConfig.RealityBreakFade = 0.15

return DestructionConfig
