# Flight stages, avatar and hover pose design

Date: 2026-12-07

## Goal

Every player is a plain R15 body. Standing still is a hover with arms crossed.
Moving fast switches to a flying pose in three stages, with blue trails and a
banking camera.

## Units

100 mph = 160 studs/s (1 mph = 1.6 studs/s, 1 stud = 0.28 m). The HUD shows
mph. All thresholds live in `FlightConfig` in studs/s.

## Avatar

`AvatarService` (server) turns auto-loading off and loads each character from
the player's own HumanoidDescription with every accessory field cleared. Body
colours, clothes and face stay. Leftover `Accessory` instances are destroyed
once the appearance has loaded. When no description can be fetched (Studio
without an account) a blank description with a neutral skin colour is used.
The R6 `Animate` and `RobloxSounds` scripts of the imported package are
unmounted because `Animate` waits forever for a Torso on R15.

## Controls

- F toggles flight. Space only charges.
- W, A, S, D move relative to the camera. W tops out at 120 mph. Backwards and
  sideways top out at 60 mph.
- From 100 mph A and D do nothing. S brakes.
- With W held a boosted speed holds. Without W it decays at 0.35/s above 120
  mph and by the normal brake rate below. S multiplies the decay by 3.5.

## Charge and stages

- Below 100 mph the charge bar has a notch at 0.4. Releasing before it cancels.
  Releasing between the notch and full dashes to 150 mph. Holding to full
  breaks the notch and boosts to 300 mph (sonic boom).
- From 100 mph a full charge with the boom ready boosts to 300 mph, or to 600
  mph when already at 270 mph or more. Releasing earlier changes nothing.
- Stages by speed: 100 mph arms back, 250 mph one arm forward, 500 mph both
  arms forward. Boom cooldown stays 8 s.

## Pose and look

- Hover: arms crossed, upright. Lean grows from 0 to 28 degrees at 100 mph,
  then to 68 with arms back (78 at stage 2, 88 at stage 3).
- Charging in the air keeps the lean, arms drawn back, legs slightly bent,
  trembling with the charge. Charging on the ground still coils upright.
- Blue trails on both hands and feet from 100 mph, longer and wider per stage.
- The camera rolls up to 15 degrees with the turn rate of the mouse, scaled by
  speed. The body never rolls.
- FOV widens with speed to 110 at 300 mph and 125 at 600 mph.

## Server

`HardSpeedCap` rises to 1100 studs/s.

