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
| Hover | Feet haze drifting up |
| Cruise | Thin white vapour wake plus two wind-streak emitters at the shoulders |
| Charge | 12 thin air streaks spiral from a 2.4 stud ring into a compressed air shell, with no emission |
| Dash | A fast white air burst behind the body |
| Sonic boom | Two segment-built shockwave rings (4 to 22 studs), a dust burst and outward streaks at the blast point, camera shake of 0.9 studs over 0.4 s, and a 22 degree view punch |
| Landing | A dust burst at the feet |

Everything is air: near-white, no light emission, no point lights. Holding the
charge key slows the character to 55 studs/s instead of stopping, and widens
the view to 92 degrees so the charge reads as a zoom out.

Textures are public Roblox asset ids from the open-source pro effects library:
8030734851 (streak), 109440284900004 (wind swirl flipbook), 11871320339
(smoke flipbook), 7216851093 (dust). The shockwave ring is geometry, because
the ring textures render as soft discs rather than rings.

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
