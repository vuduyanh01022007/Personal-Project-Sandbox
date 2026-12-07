# Flight VFX and animation for the whole loop

## Goal

Give every phase of flight its own sci-fi energy effect and animation:
takeoff, hover, cruise, charge, dash, sonic boom, and landing.

## Design

- `FlightVfx` (new client module) owns every particle, beam, light, and the
  camera shake. It attaches to the character when flight starts and is
  destroyed on landing. Interface: `setState(state, speed, charge)`,
  `sonicBoom(direction)`, `land()`, `getShake()`, `destroy()`.
- `FlightAnimator` gains `playOnce(name)`: fades the base state track out over
  0.08 s, plays a one-shot overlay at Action priority, then fades the base
  back over 0.2 s. The base state keeps updating while the overlay plays.
- `FlightController` drives both from the existing state machine and applies
  `getShake()` in its camera render step after Roblox updates the camera.

## Effects

Colours live in `FlightConfig.Vfx`: core 120/210/255, hot 255/170/90.

| Phase | Effect |
| --- | --- |
| Takeoff | Ground particle burst plus a short upward streak |
| Hover | Feet emitter, rate 6, slow upward drift, point light 0.6 |
| Cruise | Plasma trail plus four wind-streak emitters around the torso |
| Charge | 12 neon spheres spiral from a 2.2 stud ring into the centre, a neon sphere grows 0.5 to 1.4 studs, point light rises to 2.4 and turns hot at full charge |
| Dash | Plasma beam behind the character plus a fast spark emitter |
| Sonic boom | Existing ring, 48-particle shockwave, white light flash for 0.2 s, camera shake of 0.4 studs decaying over 0.25 s |
| Landing | Energy dust ring at the feet, lights fade over 0.4 s |

Budget: at most 10 emitters per character, rate under 120, lifetime under
1.2 s. Everything is client-side and is destroyed on landing.

## Animation

Three new one-shot clips generated with the Studio MCP, published to the
developer's account, IDs stored in `FlightConfig.Animations`:

- Takeoff, 0.7 s: crouch into a launch.
- Land, 0.8 s: brace and settle.
- DashEnd, 0.5 s: lean back and recover.

The animator stays alive for 0.8 s after landing so Land can play. DashEnd
plays when a dash decays back to cruise.

## Textures

Two images made with ImageGen and uploaded with the Studio MCP
`upload_image` tool: a soft horizontal plasma streak and a radial glow orb.
Their asset IDs live in `FlightConfig.Vfx.Textures`. If an upload is rejected,
the effect falls back to a built-in Roblox texture.

## Testing

- `./tests/run.sh` and `luau-lsp analyze` stay clean.
- Studio playtest: screenshots of charge, dash, boom, hover, and landing.
  `execute_luau` checks the VFX folder only exists while flying, emitters match
  the state, the emitter count stays under 10, the correct animation tracks
  play, and the shake ends after 0.25 s.

## Assumptions

- VFX are local to each client. No sound.
- Avatars are R15.
