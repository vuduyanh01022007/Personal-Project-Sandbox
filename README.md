# 🏐 Volleyball Legends Clone — Phase 1

**Phase 1 only:** core court, custom ball physics, landing shadow, and context-
sensitive controls. No scoring, AI, styles, abilities, lobby or gacha yet.

## Controls

| Action | State | Key |
| --- | --- | --- |
| Move | Ground / Air | `W A S D` |
| Jump | Ground | `Space` |
| Bump (hold to charge, 0% = soft pop) | Ground | `LMB` |
| Spike + `W/A/S/D` tilt | Air | `LMB` |
| Set | Ground | `Q` |
| Block | Air near net | `Q` |
| Jump Set / Sideset (tilt) | Air | `E` |
| Dive | Ground | `Left Ctrl` |
| Shift Lock (camera-relative facing) | Any | `Left Shift` |
| Debug overlay | Any | `F3` |

## Ball dispenser (solo test harness)

| Key | Spawns |
| --- | --- |
| `1` | High set toss in front (jump + spike + tilt practice) |
| `2` | Fast incoming spike over the net (bump / dive / block) |
| `3` | Gentle self-toss (ground set / jump set) |
| `R` | Reset ball to the player |

## Architecture

```text
default.project.json
src/config/PhysicsConfig.lua      gravity, drag, restitution, court, hitboxes
src/config/DefaultStats.lua       base player stats (50% balanced)
src/core/BallPhysics.lua          integrator, Magnus, analytical landing solver
src/server/CourtBuilder.lua       court, net, stadium, centerline player barrier
src/server/Main.server.lua        builds the court
src/client/BallController.lua     ball model + fixed-timestep physics + landing ring
src/client/Player/CharacterController.lua  movement, air drift, dive, Shift Lock, apex
src/client/Player/ActionController.lua     context-sensitive actions, buffering, timing
src/client/UI/Phase1HUD.lua       power bar, reticle, floating feedback, debug
src/client/Debug/BallDispenser.lua 1/2/3/R test harness
src/client/Main.client.lua        wiring
VolleyballLegends.rbxlx           built place file
```

## Notes

- The ball runs **client-side** for Phase 1 (solo) so physics and the landing ring
  are perfectly smooth. It will move server-authoritative in the multiplayer phase.
- A `PlayerStats` struct (`DefaultStats`) already exists so Phase 3 Styles can
  override `speed/jump/spike/bump/set/dive/block/tilt` without refactoring.
- Build: `.tools/rojo/rojo.exe build -o VolleyballLegends.rbxlx`
