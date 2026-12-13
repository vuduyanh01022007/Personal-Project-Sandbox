# Skyline

A Roblox flying game. You have a city, you can fly over it, and you can knock
it down.

This repository used to hold **Saltpine Cove**, a cozy farming and homestead
game. That work is preserved on the `legacy/saltpine-cove` branch and the
`legacy-saltpine-cove` tag. The current `main` branch is Skyline.

> **Status:** flight and crash destruction are implemented and tested. A reset
> button rebuilds the city.

---

## What is here now

- **A procedural city** generated at server start from a fixed seed: a 9×9 grid
  of blocks, roughly 3,800 parts, towers up to 190 studs, and a central
  landmark spire that reaches 254 studs. There is a clear plaza at spawn so
  takeoff is never blocked.
- **Mouse-steered flight** with WASD, a charge with a notch, two sonic booms
  that stack up to 600 mph, and a camera that banks into turns.
- **Shift-lock orbit camera** on `Left Shift`: in flight or on foot, the view
  locks to the avatar at a fixed distance while the mouse orbits it.
- **A plain R15 avatar for everyone**: each player's own skin, clothes and face,
  with every accessory (wheelchair, hats, hair) removed.
- **A body driven by physics** instead of animation clips: every joint
  follows its pose through a spring and reacts to acceleration, turning,
  speed and impact. Works with any avatar.
- **Air and dust effects** for every phase of flight, each starting at the
  speed where its physical cause starts, from dust under a hover to wingtip
  vortices and condensation at high speed.
- **Server authority** over who may fly, the speed cap, and ground movement
  restoration on landing.
- **Boom-only destruction.** During a sonic boom, fly into a tagged tower or
  the landmark and a burst of random small-to-medium burning boxes blows out of
  the side you hit, with a bright blast, layered explosion sound, camera shake,
  and falling debris. The building stays standing.
- **Sonic boom fire.** Every sonic boom leaves a meteor-like fire trail in the
  direction the body is facing. After three booms the next one is **enhanced**:
  a bigger fireball and an area explosion that demolishes nearby buildings.
- **Jump takeoff.** Pressing **F** from the ground first plants the avatar in a
  crouch, then leaps with a custom legs-out jumping animation and leaves a
  cluster of blasts behind with the same fire, smoke, sparks and layered sound
  as an impact explosion.
- **Cratered impacts.** Every hard building or ground hit blows a crater into
  the surface: the surrounding material bursts into chunks, and the impact
  leaves a dark bowl with a broken, tilted rock lip.
- **Asteroid strike.** Pressing **V** calls a randomly sized dark-grey boulder
  out of the sky onto the point you are looking at. The sky turns dark red with
  heavy clouds, a bright spark appears first, then the rock falls with a burning
  trail and flattens every building in its blast radius, carves a crater and
  throws boulders. The HUD shows a skill counter and cooldown.
- **Lightning storm.** Pressing **C** calls a ten-second storm of bolts around
  the point you are looking at. The sky turns deep blue with heavy clouds, bolts
  keep falling one after another from the cloud layer, each one punches the
  camera, and whatever it touches explodes: buildings shed chunks, the ground
  cracks open, and nearby buildings inside the blast take collapse hits too. The
  sky eases back over several seconds. The HUD shows a second skill counter and
  cooldown.
- **Reality break.** Pressing **X** tears the screen into negative colours and
  pins the body to a fast zigzag through the city. Each leg starts slow, eases
  into its top speed, and leaves a spark of light with a thin trail; every angle
  break detonates with a blast while the colour inversion sweeps in from an
  expanding ring. The last hit returns the body to its start and opens a massive
  light explosion that flattens buildings across a wide area. The colours ease
  back after the run, and the dash always hands control back when it ends.
  The body has its own X animation: it coils before the first leg, streams
  through the zigzag with the limbs swaying into each corner, then absorbs the
  landing and stands back up, whether X starts on the ground or in flight.
  Every snap also drops a sub-bass cue built from the impact sample pitched far
  down and stripped to its lows; the final hit is heavier and lower still.
  The HUD shows a skill counter and cooldown.
- **City and forest.** The skyline now spreads through a ring of neighbourhoods
  of mixed houses, offices and low blocks, all at random heights, then gives way
  to a dense forest that runs to the horizon. An invisible wall just past the
  last street keeps flight inside the playable area.
- **Steering trails.** Climbing hard sheds a bright wind ribbon; diving leaves
  a glowing meteor tail with embers and light.
- **Ground impacts.** A fast dive into the road or land blows a crater and
  throws asphalt chunks, with the same blast and camera shake.
- **City reset.** The **RESET CITY** button (or `R`) rebuilds the city and
  returns everyone to the spawn plaza.
- **A 167-test suite** that runs without Roblox Studio, including a headless
  world-generation pass over the real city code.

## Controls

Speeds are shown in miles per hour: 100 mph = 160 studs/s.

| Action | Input |
| --- | --- |
| Fly / land | `F` |
| Charge and launch from the ground | Hold `Space` on the ground, release to launch |
| Steer | Mouse (locked to the centre while flying) |
| Fly forward | `W` (toward where the camera looks, so look up to climb), up to 120 mph |
| Back / brake | `S` moves back slowly, and brakes when already fast |
| Strafe | `A` and `D`, only below 100 mph |
| Charge | Hold `Space` while flying |
| Launch | Release `Space` |
| Jump into flight | `F` from the ground, leaving a blast cluster behind |
| Asteroid strike | `V`, aimed with the camera |
| Lightning storm | `C`, aimed with the camera, strikes continuously for 10 seconds |
| Reality break | `X`, zigzag across the city |
| Shift lock | `Left Shift`, in flight or on foot, orbits the camera around the avatar at a fixed distance |
| Enhanced sonic boom | Every fourth boom after three normal booms |
| Reset the city | **RESET CITY** button, or `R` |
| Walk around | normal Roblox controls |

On the ground, a tap of `Space` still jumps. Holding it charges in place, and
releasing launches upward into flight. The charge key is intercepted before
Roblox's default jump, so holding it does not hop first.

The charge (1.5 s) works like this:

- Below 100 mph the bar has a notch at 40%. Releasing before it does nothing.
  Releasing at the notch dashes to 150 mph. Holding to full breaks the notch
  and boosts to 300 mph with a sonic boom.
- From 100 mph only a full charge does anything. With the boom ready it boosts
  to 300 mph, or to 600 mph when already at 270 mph or more.
- A boosted speed holds while `W` is held. Without `W` it decays slowly, and
  `S` slows it much faster. The boom cools down for 8 s.

Standing still the body hovers upright with its arms folded across the chest,
and leans more as it speeds up. Below 100 mph the arms stay folded, charging
included. From 100 mph the arms swing back, at 250 mph one arm reaches
forward, and at 500 mph both do, like Superman. A charge in the air keeps the
body leaned forward instead of standing it up, and a hard boost never tips the
head below the direction of travel.

Flight is an intent from the client; the server grants it, enforces the speed
cap, and restores walking speed when you land.

## Flight feel

The tuning lives in `src/shared/Config/FlightConfig.luau` and nowhere else.

| Quantity | Value |
| --- | --- |
| Top speed holding `W` | 120 mph (192 studs/s) |
| Back and strafe speed | 60 mph (96 studs/s) |
| Arms swing back, A/D stop | 100 mph (160 studs/s) |
| Notch dash | 150 mph (240 studs/s) |
| First sonic boom | 300 mph (480 studs/s) |
| Second sonic boom | 600 mph (960 studs/s), from 270 mph or more |
| Sonic boom cooldown | 8 s |
| Boosted speed without `W` | decays 0.35 per second, 3.5 times faster with `S` |
| Speed while charging in the air | 55 studs/s, or the boosted speed if above cruise |
| Hard cap (server) | 1100 studs/s |
| Camera FOV | 70 hover, 92 charging, 110 at 300 mph, 125 at 600 mph, plus a boom punch |
| Camera bank | 8 degrees per rad/s of turn, up to 15 degrees |

Acceleration is a critically damped approach, so speed changes are smooth at
any frame rate and never overshoot. Takeoff gets a 0.45s assisted climb, and
the landing probe stays off for 0.7s so a launch cannot cancel itself.

## Flight effects

All of it is client-side and lives in `src/client/Controllers/FlightVfx.luau`,
with its constants in `FlightConfig.Vfx`. Air and dust are lit by the sun and
each effect scales with something measured. Each one starts at the speed where
its cause starts:

| Speed | What appears |
| --- | --- |
| Under 50 mph | Only downwash dust, and only near the ground |
| From 50 mph | Wind streaks |
| From 100 mph | Wingtip vortices off the hands and feet, fading in over the next 50 mph |
| From 255 mph (Mach 0.85) | Condensation collar around the shoulders |
| At 300 mph (Mach 1) | The sonic boom shock front |

| Effect | Cause | Scales with |
| --- | --- | --- |
| Ground dust | Downwash under the body | Height (only below 25 studs), speed and charge, in the ground's colour |
| Wind streaks | Still air sliding past the body | Speed above 50 mph, thin and faint, length = one frame of motion blur |
| Vapour collar | Condensation near the sound barrier | Mach 0.85 to 1 |
| Launch backwash | The kick pushes air backward | Launch speed, plus ground dust and debris for a ground launch |
| Sonic boom | Pressure waves piling up at Mach 1 | Fires when the launch ramp crosses the barrier, the wave reaches the ground after altitude / 340 s. The second boom adds a second wave, more vapour and a bigger shake |
| Notch break | The charge passes its notch | A small wave and a short tremor |
| Wingtip vortices | Disturbed air off the hands and feet, which are the wings once the arms are back | From 100 mph. A thin ribbon that twists round the limb and tapers away, at most 35% opaque, longer and wider up to 600 mph |
| Landing dust | Impact | Vertical impact speed, debris above 80 studs/s |

## Flight body

`src/client/Controllers/FlightBody.luau` writes the joints every frame, with
poses, springs and ranges of motion in `src/shared/Config/BodyPoses.luau` and
the pure math in `src/shared/Utils/BodyMath.luau`.

- **Poses.** Hover (upright, arms folded across the chest with the right over
  the left, legs together),
  Fly (leaning 68 degrees into the path, arms swept back and out like wings,
  legs trailing slightly apart, toes pointed, head lifted to watch the path),
  Reach (an arm thrown straight ahead, for the boom stages), AirCharge
  (still flying, arms drawn tight behind, legs gathered) and Charge (coiled
  like a spring, for a charge on the ground).
- **Springs.** Heavier segments are softer, so thighs lag behind forearms and
  the body moves with overlap and follow-through.
- **Reactions.** Limbs lag opposite to acceleration, knees straighten with
  speed, the head leads into turns, muscles tremble under a held charge, and
  the air buffets the limbs near the sound barrier.
- **Landing.** The knees absorb the impact in proportion to the vertical speed,
  the hips sink so the feet stay planted, then the body stands back up and the
  default animations return.

## Crash destruction and reset

Every tower floor, window band, crown, and the landmark is tagged
`Destructible`, with a `StructureKind` attribute. The spawn plaza, ground, and
sidewalks are explicitly `Destructible = false`.

- **Boom-only explosions.** Only a sonic-boom impact explodes something.
  The boost opens a short window (`SonicBoomImpactWindow`) or, on the first
  frame, qualifies by speed (`BoomImpactSpeed`); a notch dash is far too slow.
  Any other high-speed bump just shakes the screen, bounces the body, and
  leaves the building or ground intact.
- **Boom crash.** A player who touches a tagged building during a sonic boom
  and is above `DestructionConfig.CrashSpeed` (70 studs/s) only blasts a
  cluster out of the struck face. The nearest point on the part is found, a
  disc of random small-to-medium boxes is spawned facing away from the player,
  and the building itself stays standing. Blocks inherit a share of the impact
  velocity, every block catches fire, a scorch mark is left on the wall, and a
  bright visual blast with a short point light sells the hit.
- **Repeated impacts.** Each building counts its sonic-boom hits. After
  `ClusterHitsToCollapse` hits (3 by default) it collapses completely into
  debris, with a bigger blast. A city reset clears the counters.
- **Explosion sound.** Every building, ground or enhanced blast layers the
  same impact sound at low, mid and high pitch through `FlightVfx.explode`, so
  it reads as a deep boom rather than one flat sample. The sound and particle
  tuning lives in `FlightConfig.Vfx`.
- **Sonic boom sound.** Breaking the barrier layers a wind rush and low-end
  impact, a fast zip whoosh, and a deep explosion punch at the body. The second
  boom adds another zip; the enhanced boom adds a rising power-up shriek and a
  heavier, slower body and aftershock. Tuning is in `FlightConfig.Vfx` under
  `SonicBoom*`, so each layer can be balanced without touching the effect code.
- **Sonic boom fire.** Each boom fires a short meteor-like flame burst and a
  point light along the flight direction. From the third stage the burst
  doubles. After `BoomStreakToEnhance` normal booms the next boom is enhanced:
  the client fires a larger fireball that streaks forward, and the server
  detonates a cluster of explosions and demolishes every tagged building
  within `EnhancedBoomRadius` (`DestructionConfig`); if the player is already
  outside the city it reaches for the nearest buildings instead. The HUD reads
  **ENHANCED BOOM READY** when the next boom will be the big one.
- **Burning debris.** Each block carries a `Fire` that goes out after
  `DebrisFireDuration` seconds, so the wreckage burns and then smoulders while
  the pieces finish falling.
- **Crash recovery.** A crash no longer ends flight. The body snaps into a
  recoil pose, glides backward a little, and landing checks pause for
  `FlightConfig.CrashGrace`; control then resumes, including after a ground
  dive. Ground impacts use the same backward recoil as building hits, pushing
  opposite the travel direction rather than away from the hit point.
- **Ground.** A sonic-boom dive into the road or land above `GroundCrashSpeed`
  with at least `GroundCrashDownSpeed` downward speed blows a crater decal,
  throws ground-coloured chunks, and fires the same visual blast. Without a
  boom the same dive only bumps. The impact is detected from `Touched` and
  from a per-frame altitude check, so a very fast dive cannot tunnel through
  the ground unseen.
- **Steering trails.** The client draws a wind ribbon and white-blue spray
  while climbing, and a burning trail with embers and an orange light while
  diving. Both fade in past `ClimbTrailStart` / `DiveTrailStart` degrees and
  scale with speed.
- **Debris.** Pieces are server-owned, non-query, and removed after 12 s. A
  global cap of 320 active blocks culls the oldest so a long session cannot
  flood the server.
- **Reset.** **RESET CITY** or `R` asks the server to rebuild the deterministic
  city, clear debris, craters and crash cooldowns, stop every player's flight,
  and put everyone back on the spawn plaza. Reset requests have a 5 s cooldown.
- Tuning lives in `src/shared/Config/DestructionConfig.luau` and the trail
  settings in `src/shared/Config/FlightConfig.luau` (`FlightConfig.Vfx`).

## Invincible flight package

`Extra_source/InvicibleSystemDivine4.2.rbxm` is imported unchanged into
`src/imported/`, split by service and mounted by `default.project.json`:
`ReplicatedStorage` (Boost, lift, Modules, Dash Wind, VoxBreaker, Resources),
`StarterPlayerScripts` (XV:4.2) and `Workspace` (Effects, Visuals). Its flight
toggles with `X`. Its animation and sound assets are private to their uploader
and do not load until the IDs are replaced.

Its R6 `Animate` and `RobloxSounds` scripts (files in `src/imported/StarterCharacterScripts/`)
are not mounted. `Animate` waits forever for a `Torso` that R15 does not have,
which would take away every player's walking animation. To mount them anyway,
add them under `StarterCharacterScripts` in `default.project.json`.

## Project structure

```text
default.project.json              Rojo project definition
src/
  shared/
    Config/FlightConfig.luau      all flight tuning
    Config/BodyPoses.luau         poses, springs, ranges of motion
    Config/DestructionConfig.luau crash, debris, and reset tuning
    Utils/FlightMath.luau         pure flight math (unit tested)
    Utils/BodyMath.luau           springs and joint maths (unit tested)
    Models/TreeModels.luau        low-poly street trees
    Net.luau                      remote plumbing
    Types.luau                    shared types
  server/
    Services/FlightService.luau   flight authority and speed guard
    Services/AvatarService.luau   plain R15 avatars without accessories
    Services/CityBuilder.luau     procedural city
    Services/DestructionService.luau crash shatter, debris, city reset
    init.server.luau              bootstrap
  client/
    Controllers/FlightController.luau  input, physics rig, camera, HUD, VFX
    Controllers/FlightBody.luau        physics-driven flying body
    Controllers/FlightVfx.luau         air and dust effects
    init.client.luau              bootstrap
  imported/                     Invincible flight package, split by service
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

For live sync while editing (recommended), run this from the repository root:

```sh
rojo plugin install   # one time, installs the Rojo plugin into Studio
rojo serve
```

Then open Studio with any place (for example `Skyline.rbxlx`), open the Rojo
plugin, press **Connect**, and press **Play**. Edits to `.luau` files under
`src/` sync into the open place without restarting Studio. Sync is one way,
from disk to Studio. See `AGENTS.md` for the workflow used by coding agents.

## Tests

The suite runs on the plain `luau` CLI with no Roblox runtime:

```sh
./tests/run.sh
```

It covers three areas:

| Spec | What it checks |
| --- | --- |
| `FlightMath.spec.luau` | The pure math: smoothing, approach, charge outcomes, arm stages, lean, forward speed (hold, decay, brake), mph |
| `BodyMath.spec.luau` | Springs, ranges of motion, joint signs, launch ramp and boom timing, landing crouch, pose limits and mirroring |
| `FlightSimulation.spec.luau` | Emergent feel: cruise, boost and braking, both booms, frame-rate independence, stability, and config parity |
| `WorldGeneration.spec.luau` | The real city generator: part counts, finite positions, vertical scale, clear spawn, destructible tagging |

The world test runs the actual `CityBuilder` and `TreeModels` code against a
stubbed Roblox API, so a broken generator fails here rather than in Studio.

## Conventions

- Tunable numbers live in `src/shared/Config`, never hard-coded in systems.
- The server owns consequences: flight permission, speed cap, ground restore.
- Flight math stays pure and instance-free so it can be tested directly.

## Roadmap

Destruction is in: crashes shatter tagged buildings, and the reset button
rebuilds the city. Next steps could be structural collapse (floors above the
impact falling), scoring for demolition, and debris that can be swept up.
