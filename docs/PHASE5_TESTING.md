# Phase 5 Verification — Atmosphere, Weather, Serenity & Social

Phase 5 adds a server-authoritative atmosphere clock, dynamic weather, comfort-scaled
Serenity buffs, neighbour visits, privacy controls, and a physical guestbook.

## 1. Automated checks

- [ ] `rojo sourcemap` succeeds.
- [ ] `luau-lsp analyze` reports 0 `TypeError` / `SyntaxError`.
- [ ] `luau-compile --only-parse` succeeds for every `.luau` file.
- [ ] `rojo build` succeeds.
- [ ] Play logs show both lines:
  - `[SaltpineCove][Atmosphere] clock, five lighting presets, and four weather states ready`
  - `[SaltpineCove][Serenity] rest detector and three comfort-scaled buff tiers ready`
  - `[SaltpineCove][Social] neighbour visits, privacy, and guestbook ready`
  - `[SaltpineCove] Server ready`

## 2. Atmosphere & weather

- [ ] The clock chip (top-left) advances through Dawn → Morning → Noon →
      Golden Hour → Night over 24 real minutes.
- [ ] Lighting changes gradually at each phase. No hard snap.
- [ ] Trail lamps and market lamps turn on at night and off in the morning.
- [ ] Weather changes at least once within ~2–4 minutes and shows a toast.
- [ ] Clear / Sea Mist / Soft Rain / Coastal Storm each look distinct:
      fog, haze, brightness, rain particles, and rain/wind audio.
- [ ] Storms occasionally flash lightning and play thunder.
- [ ] Rain particles follow the camera and do not fall through the ground visibly.
- [ ] Weather and clock survive a rejoin (server owns the cycle).

## 3. Serenity

- [ ] Walking onto your shelter pad shows the Serenity chip charging.
- [ ] Standing still for 6 seconds changes the hint to `Resting...`.
- [ ] Sitting on furniture also counts as resting.
- [ ] Charge fills to Tier 1 in ~12s of stillness; Comfort 40+ unlocks
      Tier 2 and Comfort 80+ unlocks Tier 3.
- [ ] With a tier active, crops grow faster, fishing luck rises, and foraging
      gets extra luck / double-drop chance.
- [ ] Losing the tier immediately removes the multiplier.

## 4. Social visits & privacy

- [ ] `V` or the `SOCIAL [V]` button opens Neighbors & Guestbook.
- [ ] With two players in the server, each appears in the other's Neighbors tab
      with comfort, Serenity tier, and a Visit button.
- [ ] Visiting teleports to the host's shelter pad and the Social panel shows
      `Visiting <name>'s shelter` with a `Return Home` button.
- [ ] Visitors cannot plant, water, harvest, build, place furniture, or upgrade
      their own shelter.
- [ ] Host privacy `Everyone` allows visits; `Friends` requires friendship;
      `Nobody` blocks visits.
- [ ] `Return Home` teleports back to the visitor's own pad.
- [ ] Host leaving returns guests home.

## 5. Guestbook

- [ ] The guestbook stand spawns at the front corner of every shelter pad.
- [ ] Its prompt opens the Social panel on the Guestbook tab.
- [ ] A visitor can leave one 140-character message per host per session.
- [ ] Messages persist after rejoin (schema v6 `Guestbook`).
- [ ] The owner sees entries newest-first, with author name and date.
- [ ] Empty / whitespace-only messages are rejected.
- [ ] Control characters are stripped and long messages are clipped.

## 6. Persistence & migration

- [ ] Old Phase 1–4 profiles load without a reset.
- [ ] `Settings.Privacy` defaults to `Everyone` when missing.
- [ ] `Guestbook` defaults to two welcome notes for new profiles; older
      profiles keep their existing notes.
- [ ] Schema version is now `6`.
- [ ] Tool tiers, land zones, plots, shelter, and journal data still load.

## 7. Regression checks

- [ ] Workshop (`U`), Land Deeds, Ferryman, Travel (`T`), Build (`B`), Journal
      (`J`), Shop, Sell, and Shelter panels still open and close.
- [ ] Fast travel still cancels fishing and lands safely.
- [ ] Planting / watering / harvesting still work at home.
- [ ] Rain auto-watering does not touch unowned or locked plots.
- [ ] No new warnings in the server or client logs besides the expected
      "DataStore disabled in Studio" notice.

## 8. Play-test fixes folded in

- Replaced the sparkle-texture rain particle with camera-following procedural
  rain streaks so storms read clearly.
- Added dynamic `Clouds` under `Terrain` and calibrated clear / mist / rain /
  storm cover, density, and tint.
- Brightened the Night preset and fixed the exposure compensation curve so the
  farm stays readable after dusk.
- Replaced the invalid wind asset with a verified looping wind sound.
- Fixed the guestbook stand prompt so it opens the Social panel.
- Added a `Shelter & Guestbook` fast-travel destination.
- Seeded a welcome guestbook and defaulted the Social panel to the guestbook tab.
- Made the Social panel request fresh neighbour data on every open.
- Cleared visits when using fast travel, and cancelled fishing on every visit
  exit path.
- Kept the Serenity rest radius at 30 studs and lowered Tier 1's comfort gate to
  0 so the first buff is reachable on a fresh profile.
- Widened the market plaza and separated the three stalls so overlapping
  nameplates and prompts no longer hide each other.
- Moved the expansion farms away from the coast path and fixed `LandService`
  ignoring `LandConfig.PlotSpacing`; plots are now 12x10 / 11x10 rows.
- Added a stone rim to the Coastal Orchard so the grass bed reads as a claimed
  plot after the rope fence is removed, and moved the deed sign clear of the
  plot frames.
- Reworked the farm-to-market branch to fork 24 studs east of the planters,
  shortened the kerbs around the fork, and added a rounded fork pad so the three
  trails meet without a hard square edge or a path through the south-east plot.
- Added `TravelCameraController`: after fast travel, visits, or respawns, the
  camera swings behind the character instead of keeping its old yaw. The server
  publishes an `ArrivalYaw` hint so shelter arrivals and visits face the shelter
  instead of looking away from it.
- Made `Shelter & Guestbook` resolve to the traveller's own shelter lane rather
  than a fixed point in lane 0, and oriented the arrival toward the shelter.
- Hides the stock avatar nameplate on the carpentry vendor so it no longer
  overlaps the custom `Bram / Carpenter` board.
