# Flight body and VFX from real body mechanics

## Goal

Replace the seven AI-generated flight clips and the decorative effects with a
body driven by physics and effects that each have a physical cause. Works with
any avatar because it only rotates joints (Motor6D.Transform).

## Animation

- Each state has a base pose as anatomical joint angles in degrees.
- Every joint follows its target through a damped spring (frequency in Hz and
  damping ratio). Heavier and longer segments are slower, which gives overlap
  and follow-through.

| Group | f (Hz) | zeta |
| --- | --- | --- |
| Neck | 6 | 0.8 |
| Torso | 4 | 0.9 |
| Upper arm | 3.2 | 0.6 |
| Thigh | 2.4 | 0.55 |
| Forearm, shin | 3.8 | 0.5 |

- Range of motion is clamped on both the target and the spring result.
- Poses: Hover (upright, legs hang, breathing), Fly (Invincible: horizontal,
  arms along the body, legs together, toes pointed, head and back extended so
  the eyes look along the travel direction), Charge (coiled: knees to chest,
  arms hugged, chin down).
- Hover and Fly blend by smooth(speed / (0.75 * Cruise)). Charge blends in by
  smooth(charge).
- Reactions on top of the base pose, in body space, never roll:
  inertia (limbs lag opposite to acceleration), drag (knees straighten and arms
  close in with speed), turning (head leads, hips trail), tremor while
  charging (0.4 + 2.2 * charge^2 degrees at 10 to 12 Hz), transonic buffet near
  Mach 1.
- Events: launch springs from the coil toward Fly with an extra impulse,
  takeoff starts from a crouch, landing crouches by the vertical impact speed
  (knees clamp(0.9 * v_y, 15, 85)) and recovers before Animate returns.
- Joints are written in PreSimulation, after the Animator, while Animate is
  disabled.

## Root tilt

tau = angleToVelocity * smooth(speed / (0.75 * Cruise)) + clamp(0.08 * a_f, -20, 20)
degrees. Charging stands upright with a 10 degree forward lean. Roll is always 0.

## Effects

All air and dust, LightEmission 0, LightInfluence 1.

| Effect | Cause | Rule |
| --- | --- | --- |
| Ground dust | Downwash | altitude < 25, at the ray hit, ground colour, rate scales with (1 - h/25)(0.4 + v/Cruise) |
| Wind streaks | Still air passing the body | 24 world parts ahead of the body, length speed/30, fade 0.25 s, speed > 60 |
| Vapour collar | Prandtl-Glauert condensation | opacity smooth((mach - 0.85)/0.15) |

- Launch: speed ramps to the launch speed over 0.15 s. The sonic boom fires
  when speed crosses 0.995 * SonicBoomSpeed, once per dash. Air and dust are
  thrown backward (Newton's third law). A ground launch adds a dust ring and up
  to 12 debris chunks scaled by charge.
- Sonic boom: a 32-segment shock ring perpendicular to the flight direction
  growing at 340 studs/s for 0.35 s, a vapour puff left in the air, and a
  ground dust ring delayed by h/340 s when altitude < 80.
- Landing: dust ring and shake scaled by impact speed, debris above 80 studs/s.
- Charging: shake up to 0.05 * charge^2 studs.
- Camera FOV 70 + 40 * smooth(speed/330), 92 while charging, boom punch kept.

## Fixes

- Charging on the ground does not drift.
- During a ground charge the root lowers by HipHeight * 0.26 * charge so the
  feet stay planted. 0.26 was measured on an R15 body in the Charge pose
  (0.45 pushed the feet 0.39 studs into the ground).
- On touchdown the root is placed at standing height above the landing point,
  because a fast descent can carry it below the ground within the last frame.
- The landing crouch is held for 0.08 + 0.002 * impact seconds (capped at
  0.3), so a harder landing takes longer to absorb. The default animations
  return once the joints settle, at most 0.6 s after the hold.

## Testing

BodyMath.spec covers springs, range clamps, mirroring, the launch ramp and
boom crossing, and landing crouch depth. A Studio calibration on an R15 dummy
confirms the joint sign table before playtesting from chase and side cameras.

## Assumptions

Player avatars stay as they are. No roll. No ground cracks or destruction.
Effects are client-side only.
