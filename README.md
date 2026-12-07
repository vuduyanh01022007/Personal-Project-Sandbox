# Skyline

A Roblox flying game. You have a city, you can fly over it, and soon you will be
able to knock it down.

This repository used to hold **Saltpine Cove**, a cozy farming and homestead
game. That work is preserved on the `legacy/saltpine-cove` branch and the
`legacy-saltpine-cove` tag. The current `main` branch is Skyline.

> **Status:** flight is implemented and tested. Destruction is not built yet.

---

## What is here now

- **A procedural city** generated at server start from a fixed seed: a 9×9 grid
  of blocks, roughly 3,800 parts, towers up to 190 studs, and a central
  landmark spire that reaches 254 studs. There is a clear plaza at spawn so
  takeoff is never blocked.
- **Flight controls** with a speed envelope, banking, camera punch, a speed
  trail, and a sonic-boom ring when you cross the sound barrier.
- **Server authority** over who may fly, the speed cap, and ground movement
  restoration on landing.
- **A 72-test suite** that runs without Roblox Studio, including a headless
  world-generation pass over the real city code.

## Controls

| Action | Input |
| --- | --- |
| Fly / land | `F` |
| Steer | `W` `A` `S` `D` (relative to the camera) |
| Climb | `Space` |
| Descend | `LeftControl` |
| Boost | `Shift` |
| Walk around | normal Roblox controls |

Flight is an intent from the client; the server grants it, enforces the speed
cap, and restores walking speed when you land.

## Flight feel

The tuning lives in `src/shared/Config/FlightConfig.luau` and nowhere else.

| Quantity | Value |
| --- | --- |
| Cruise speed | 105 studs/s |
| Boost speed | 245 studs/s |
| Hard cap (server) | 285 studs/s |
| Ascend / descend | 72 / 96 studs/s |
| Max bank | 58° |
| Camera FOV | 70 ground, 78 cruise, 104 boost |

Acceleration is a critically damped approach, so speed changes are smooth at
any frame rate and never overshoot. Takeoff gets a 0.45s assisted climb, and
the landing probe stays off for 0.7s so a launch cannot cancel itself.

## Project structure

```text
default.project.json              Rojo project definition
src/
  shared/
    Config/FlightConfig.luau      all flight tuning
    Utils/FlightMath.luau         pure flight math (unit tested)
    Models/TreeModels.luau        low-poly street trees
    Net.luau                      remote plumbing
    Types.luau                    shared types
  server/
    Services/FlightService.luau   flight authority and speed guard
    Services/CityBuilder.luau     procedural city
    init.server.luau              bootstrap
  client/
    Controllers/FlightController.luau  input, physics rig, camera, HUD, VFX
    init.client.luau              bootstrap
tests/
  run.sh                          test runner
  wrap_modules.py                 makes Roblox modules runnable under luau CLI
  *.spec.luau                     the suite
```

## Running it

Requirements: Roblox Studio and [Rojo](https://rojo.space/).

```sh
rojo build -o Skyline.rbxlx   # build a place file
open -a RobloxStudio Skyline.rbxlx
```

For live sync while editing:

```sh
rojo serve
```

Then connect the Rojo plugin in Studio and press **Play**.

## Tests

The suite runs on the plain `luau` CLI with no Roblox runtime:

```sh
./tests/run.sh
```

It covers three areas:

| Spec | What it checks |
| --- | --- |
| `FlightMath.spec.luau` | The pure math: smoothing, approach, frame-rate independence, clamping |
| `FlightSimulation.spec.luau` | Emergent feel: takeoff, cruise, boost, braking, banking, stability, and config parity |
| `WorldGeneration.spec.luau` | The real city generator: part counts, finite positions, vertical scale, clear spawn, destructible tagging |

The world test runs the actual `CityBuilder` and `TreeModels` code against a
stubbed Roblox API, so a broken generator fails here rather than in Studio.

## Conventions

- Tunable numbers live in `src/shared/Config`, never hard-coded in systems.
- The server owns consequences: flight permission, speed cap, ground restore.
- Flight math stays pure and instance-free so it can be tested directly.

## Roadmap

Destruction is the next phase. The city is already tagged: every tower floor,
window band, crown, and the landmark are marked `Destructible`, with a
`StructureKind` attribute to tell them apart. The spawn plaza, ground, and
sidewalks are explicitly marked `Destructible = false`.
