# Flight rework: mouse steering, charged dash, sonic boom cooldown

## Goal

Flight in Skyline should be steered with the mouse, drop the left/right bank,
replace Shift boost with a charge-and-release dash on Space, give the sonic
boom a visible cooldown, and replace the code-driven limb pose with real R15
animations.

## Controls while flying

| Input | Effect |
| --- | --- |
| `F` | Take off / land |
| Mouse | Turns the camera (mouse locked to the centre, shift-lock style offset) |
| `W` | Fly toward where the camera looks, at cruise speed |
| Hold `Space` | Charge a dash. The character slows to a drift and curls up |
| Release `Space` | Dash toward where the camera looks |

A, S, D, Ctrl, and Shift do nothing in flight. On the ground, Space jumps.
Looking up or down while holding W climbs or dives. There is no roll.

## States

- **Hover**: no W. Speed eases to 0 with `BrakeRate`. Body upright.
- **Fly**: W held. Speed eases to `CruiseSpeed` (105). Body lies along the
  flight direction.
- **Charge**: Space held. `charge` fills from 0 to 1 over `ChargeTime`
  (1.5 s). Speed eases to `ChargeDriftSpeed` (6).
- **Dash**: after release. Speed comes from `FlightMath.launchSpeed`, then
  decays toward cruise with `DashDecayRate`. Direction follows the camera
  even without W. When speed is within 2 of cruise, the state becomes Fly or
  Hover depending on W. Holding Space during a dash starts a new charge.

## Launch speed

- `charge < MinCharge` (0.2): the dash is cancelled.
- Partial charge: linear from `DashMinSpeed` (140) at `MinCharge` to
  `DashMaxSpeed` (245) at full charge.
- Full charge with the sonic boom ready: `SonicBoomSpeed` (330), spawns the
  boom ring perpendicular to the dash direction and starts
  `SonicBoomCooldown` (8 s).
- Full charge during cooldown: `DashMaxSpeed`, no boom.

`DashDecayRate` is 0.95/s so a sonic boom dash returns to cruise in about
5 seconds.

## Camera and HUD

- FOV: 70 hovering, 66 charging, 78 cruising, and 78 to 110 by speed while
  dashing (cruise to sonic boom speed).
- The HUD card shows speed and HOVER / CRUISE / CHARGING / DASH, with the hint
  "HOLD SPACE".
- A charge bar above the card shows while charging and turns orange when a
  full charge would trigger the sonic boom.
- A line above the card shows "SONIC BOOM READY" or the remaining cooldown,
  for example "SONIC BOOM 5.3s".

## Animation

Four R15 clips generated with the Roblox Studio MCP `generate_animation` tool
and stored in `FlightConfig.Animations`: Hover (loop), Fly (loop), Charge
(loop), Dash (one shot, hands over to Fly when it ends). `FlightAnimator`
loads them on the character's Animator at `Action` priority, crossfades over
0.2 s, and disables the default `Animate` script while flying.

## Server

The client sends `BoostRequest(true)` when a dash starts and
`BoostRequest(false)` when it ends. `HardSpeedCap` rises to 360 so the
330 dash is not pulled back by the speed guard.

## Testing

- `tests/FlightMath.spec.luau` and `tests/FlightSimulation.spec.luau` cover
  launch speed, dash decay time, charge fill time, braking, and config parity.
- Studio playtest through the MCP covers mouse steering, cruise, charge and
  dash, the boom ring and cooldown, a second full charge during cooldown, and
  landing.

## Assumptions

- Avatars are R15. R6 avatars fly without the custom animations.
- The animations are owned by the developer's account. A group-owned
  published game needs them re-uploaded under the group.
