# Phase 6 — Ocean Rework Manual Test Checklist

Covers the beach-access fix, wading/boat limits, boats, regional fishing, player guidance, new sea features, ambient life, weather/night behaviour, and regression checks. Automated checks (`luau-compile`, `luau-lsp analyze`, `rojo build`) are clean; everything below is the Studio / live-server pass.

## 0. Build & startup

```powershell
rojo sourcemap --output sourcemap.json
rojo build default.project.json -o SaltpineCove.rbxlx
```

Expected server output (counts may vary slightly):

```text
[SaltpineCove][Ocean] sea ready: 4 regions, <N> parts, 6 landmarks, boat dock online
[SaltpineCove][Fishing] state machine ready
[SaltpineCove][Travel] fast travel ready
[SaltpineCove][Ocean] boat rentals, wading limit, hotspots, and drifting finds ready
[SaltpineCove][Env] ambient=day/night cycle with client jazz playlist
```

- [ ] No errors/warnings in Output at startup, on death/respawn, or on rejoin.
- [ ] `Workspace.ExplorationZones.CoastalShore` has `Water` (200 `SeaWater_<col>_<row>` parts, each with `FishingRegion` and the `FishingZone` tag), `Seabed`, `Pier`, `Buoys`, `Landmarks`, `Reef`, `Kelp`, `Ambient`, `ShorelineDetail`, and `BoatBarrier`.
- [ ] There is **no** `OceanBarriers` folder and no old `OceanBarrier` parts anywhere.
- [ ] Client print `[SaltpineCove][Ocean] client boat UI, hints, and sea chart ready` appears.

## 1. Beach access (old bug regression)

- [ ] From the farm’s south gate / trail, walk straight onto the beach; the **COAST & PIER** signpost and sand are reachable with no invisible wall at `z = -166`.
- [ ] Walk the entire promenade (`x -216..216`, `z ≈ -112`), the sand (`z -155..-95`), the wet sand strip (`z -163..-155`), and the west beach notch (`x -230..-150`, `z -163..-130`) without snagging or invisible blockers.
- [ ] Fast-travel **Coast & Pier** (`T`) lands on solid ground at `(0, 0, -160)` and you can immediately walk to the pier and beach.
- [ ] Walk out the entire pier deck (`x -6..6`, `z -154..-252`), onto the 32×10 T-head (`z -260..-250`), and onto the floating slip finger (`x -22..-14`, `z -250..-226`); railings/benches/counter/mooring posts do not trap you.
- [ ] Step off the side of the pier into the water: you can wade, and the current nudges you back once past `z = -179`.
- [ ] `coast_1..5` forage nodes still spawn, prompt, grant items, and respawn; `mountain_1..8` and the mountain approach are unchanged.

## 2. Limits & server enforcement

Limits live in `src/shared/Config/OceanConfig.luau`: waterline `z = -163`, `ShoreWalkLimit = 16` (`ShoreWalkLimitZ = -179`), `BoatBounds = x -560..560, z -620..-184`, `FishingBounds = x -600..600, z -660..-163`.

- [ ] On foot, wade into the shallows up to about `z = -179` (gentle depth). You are never damaged, killed, or violently snapped back.
- [ ] Walk further offshore: every 0.25 s the server nudges you back a few studs toward the line; you cannot outrun it by sprinting/jumping. Stepping onto the pier/T-head/slip/island decks from the water always works (their raised decks are exempt from pushback).
- [ ] Standing on the T-head or slip finger at `z < -179` produces no pushback, no hint nag, and no toast.
- [ ] Diagonal wading at the buoy line is nudged back toward the waterline; ping/latency does not let you cross far beyond the line.
- [ ] No new invisible walls: test by walking through the waterline with collision visuals (should feel like a soft current only). Boats are stopped from beaching by an invisible **boat-only** `BoatBarrier` part plus the 4 Hz `BoatBounds` clamp; characters pass through both.

## 3. Guidance

- [ ] **Buoy rope line** at `z ≈ -179` spans the shore with floats/posts bobbing slightly; four timber boards (facing the beach and water) read **“SHALLOWS END HERE · BOATS ONLY BEYOND”** with **“Rent a boat at the Pier Dock”** in smaller text; no floating billboard labels.
- [ ] **BOAT DOCK** board at the T-head (`(-6, ~1.3, -255.4)`) has a boat glyph and cream SurfaceGui faces; its ProximityPrompt/GUI medallion opens the Boat panel.
- [ ] **On-foot proximity pill:** standing on the beach within ~12 studs of the buoy line (not on a raised deck) fades in a cream pill above the satchel: **“The tide pulls hard past here.”** / **“A boat will take you further. Rent one at the Pier Dock.”** in 0.2 s; it fades out when leaving. Tapping **hide** or pressing the pill dismissal keeps it quiet for 20 s.
- [ ] **Pushback feedback:** being nudged past the line shows one friendly toast **“The current nudges you back to shore. Try a boat!”** and a subtle soft-blue edge vignette (≤ 0.15 opacity, ~0.4 s); no harsh error sound. It does not spam while you keep pushing (one toast per pushback episode, reset once you are back inside the wading line).
- [ ] **First-time idea banner:** the first time you trip the wading limit on a profile, a gold-edged banner appears: **“New Idea: Sail the Cove.”** / **“The Boat Dock is at the end of the pier.”** with a moving on-screen arrow and a local gold beam over the dock for ~10 s. Rejoining on the same profile does not show it again (`Settings.SailCoveIdeaSeen = true`); a fresh profile does.
- [ ] **Outer fog:** sail toward the outer edges of `BoatBounds` (`x ±560`, `z -620`): fog thickens smoothly via `Lighting.FogEnd`/fog colour, the boat slows and drifts back inside, and the pill **“Thick fog ahead. The cove's edge. Turn back.”** appears. The fog clears on the way back. The shoreward edge (`z -184`) does not trigger the outer fog warning.
- [ ] **Tutorial card:** first time you board a boat, a small card lists WASD steering, aiming at water + E to cast, holding still to fish, and pressing **C** to dock; **Got it** dismisses it and it stays dismissed for the session.

## 4. Boats (`BoatService`, `BoatController`)

- [ ] At the T-head, press **C** or use the HUD **BOAT** pill or Phone → **Boat & Chart** → **Boat** tab. The boat panel shows three tiers, your current tier, **Summon boat** (tier 1 is free), and Sea Chart tab.
- [ ] **Summon** near the dock spawns one hull at `(-26, water, -236)` in the slip, seats you in the `DriverSeat`, and closes the panel. Pressing **C** while ashore opens the panel; the dock prompt or the Boat HUD pill opens the same panel.
- [ ] Pressing **C** while seated docks the boat at the pier and places you safely on the T-head; the boat disappears; toast confirms. `BOAT`/`BOAT [C]` HUD text returns to normal.
- [ ] While ashore with a boat out (after jumping out), the panel shows **Return boat to dock**; returning within the dock radius despawns it. Leaving the boat unoccupied for 60 s despawns it automatically.
- [ ] Only one boat exists per player; trying to summon while already seated says you already have a boat.
- [ ] **Handling:** W accelerates, S reverses/brakes, A/D turns with a small-boat radius. Speed tops out around 23 studs/s in the free rowboat (31 for Cedar Skiff, 40 for Tideglass Sailboat). Acceleration feels gentle, not snappy.
- [ ] **Collision:** steer into the pier posts, an island rock, Gull Rock, the lighthouse islet, the shipwreck, or the boat-only shore barrier — the hull stops/slides instead of passing through or beaching on the sand. Characters walking in the water are not blocked by boats or the barrier.
- [ ] The hull stays at water level with a gentle sine bob; it never sinks below the seabed or flips/traps you in Storm or Rain. Storm raises bob and slows the rowboat/skiff; the sailboat is unaffected.
- [ ] **Bow lantern:** at night/rain the boat’s lantern glass glows neon and the point light lights the deck; during clear day it is dark. Docking/destroying the boat does not break the day/night lamp cycle (`Env` lamps still toggle on other boats/lamps without errors).
- [ ] **Cleanup:** die/respawn, fast-travel (any destination), start/accept a visit, leave the server, or leave a visit — the boat is removed and any fishing line cancelled, with no orphan `SaltpineBoat` models left in `Workspace.SaltpineBoats`.
- [ ] **Upgrades:** buy **Cedar Skiff** at the dock (180 Coins + 4 Cedar Timber, keeping the 75-Coin reserve); with insufficient materials/coins the toast explains why and nothing is deducted. Buy **Tideglass Sailboat** next (520 Coins + 3 Heartwood Plank + 2 Pine Resin). Tier text/owned/active states update; the new hull appears on next summon.
- [ ] **Boat & Chart UI:** Boat tab lists costs/descriptions; *Sea Chart* tab lists the four regions with fish-found counts and live boat position; opening `MENU` → **Boat & Chart** closes the phone and opens the panel; `C`/Escape close it; the panel does not block HUD when closed.

## 5. Fishing from beach, pier, shallows, and boat

- [ ] Select the Bamboo Fishing Rod. From the beach, wet sand, promenade edge, or pier, aim at open water: the cast prompt still appears at the same range as before, bobber/line render, bite timing bar works, catches are awarded and recorded.
- [ ] Shore casts near the beach land in the **Shallows** pool (tide minnow, sandbar goby, opal sardine, kelp perch, reef snapper, lantern koi; rare shimmers possible at higher rod/Serenity luck).
- [ ] Aim at sand, pier deck, rocks, a boat hull/lantern, a collectible crate/bottle, or a hotspot ring: no bobber and a friendly refusal (**“The line needs to land on open water.”**). A boat part must never intercept the cast ray or the server’s water raycast.
- [ ] Sail to the coral reef (around `(110, -350)`): catches come from the Reef pool (clownfish, pipefish, reef snapper, tideglass marlin) and the Journal shows the fish under the Fish tab.
- [ ] Sail to OpenSea (`-225 > z > -430`) and DeepTrench (`z <= -430`): pools differ; trench should feel rarer (angler lanternfish, abyssal gulper, marlin, halibut, koi).
- [ ] **Speed gate:** cast while coasting/drifting faster than 3 studs/s → **“Hold still to fish from the boat.”** Cast while still, then accelerate above ~4 studs/s during the wait/bite/reel → line cancels with **“The boat is moving - hold still to fish.”** and the minigame/bobber clean up.
- [ ] Jump out/dock mid-cast → line cancels cleanly; visiting/travelling mid-cast cancels with the existing messages.
- [ ] **Hotspot luck:** when a fish-school hotspot is active (toast e.g. “Fish are jumping near the reef.”), casting into its ripple rings gives visibly better rare/mythic odds than casting outside? At minimum, verify the hotspot ring animates, lasts ~2–3 min, and disappears; server applies 1.3× luck in `FishingService` via the hotspot model’s own coordinates.
- [ ] **Journal UI:** Fish tab lists 14 fish in a 2-column grid; completion text is dynamic (`0 / 22 discovered`, not hard-coded `0 / 12`); Phone Journal subtitle uses the same dynamic total; new fish appear in the Selling Stand and Ferryman featured pool. Old saves still open and keep prior counts.

## 6. Hotspots & collectibles

- [ ] Within ~1–2 min of play, a fish-school hotspot spawns in open water (not inside islands/wreck/lighthouse/slip); outer/inner ripple rings pulse and bubbles bob; it expires after 120–180 s and a new one appears 55–110 s later. Toast announces the region.
- [ ] Floating **crates** (up to 4) and **message bottles** (up to 3) drift slowly in the outer sea (`x ±470`, `z -570..-245`), bobbing; they do not enter the beach or dock area.
- [ ] Sailing close shows the custom ProximityPrompt medallions (crate/bottle icons). Opening a crate gives 24–64 Coins and a success toast; reading a bottle gives a Coast forage item (Sea Glass / Driftwood / Moon Shell / rare Amber Pearl) through Inventory + Journal, with the first discovery banner when new. A full satchel keeps the bottle and shows the friendly message.
- [ ] Double-triggering cannot award twice; each object respawns on its configured timer (crates 75–120 s, bottles 90–150 s) up to its cap.
- [ ] Collectibles never block fishing casts.

## 7. Landmarks, ambient life, weather & night

- [ ] **Lighthouse Islet** `(-250, -470)`: rocky islet, striped tower, pad (walkable if you boat alongside), PointLight glass registered as a night lamp, and a neon beam that is invisible by day and sweeps a circle at night.
- [ ] **Gull Rock** `(130, -280)` and **Heron Cay** `(-170, -330)`: sandy tops, angular rocks, palms, thatch huts; walkable tops (no pushback) and visible from the water.
- [ ] **Coral Reef** `(110, -350)`: coloured block coral clusters, neon tips, starfish, reef base rocks; **Kelp Forest** `(-430, -330)` sways with wind/storm; **Shipwreck** `(280, -500)` has broken ribs, bow, tilted mast, sail and debris.
- [ ] **Buoys/channel markers:** outer buoys bob; red/sage channel flags mark rings around the lighthouse, reef, wreck, and both islands.
- [ ] **Shoreline & water:** tiled sea grades turquoise in the shallows to deep navy past the trench; `Transparency ≈ 0.3` so the stepped seabed and island shoals show through; foam line rolls; breakers groom toward the sand; two sandbars and four tide-pool rock rings sit on the beach/shallows; distant ripples drift.
- [ ] **Ambient life:** gulls circle their beach spots with a gentle flap/bob; dolphins surface and leap on a ~19 s cycle (splash cue at the arc’s peak); the distant whale’s back/tail appears offshore and its three spout plumes puff every ~17 s; two turtles orbit the reef; at night (and on High graphics) neon plankton specks twinkle over reef/kelp/open water.
- [ ] **Weather:** in Rain, rain-pock rings appear on the water near the camera and wave chop increases slightly; in Storm, waves get bigger and choppier and the boat bob increases; Mist thickens horizon fog (existing). Toggling **Ocean Waves** off in Settings settles water/foam/breakers/ripples flat; **Weather Effects** off hides pocks; **Cozy High/Lite** halves pocks and hides plankton on Lite.
- [ ] **Performance:** walk the pier and sail a full loop of the sea; frame time stays smooth (new ocean parts ≈ under 3,000, small details `CanQuery=false`, `CanTouch=false`, `CastShadow=false`).

## 8. Regressions

- [ ] Ferryman still docks at `(13, 0.4, -194)` with his NPC and **FERRYMAN** sign near the pier (`MerchantService`), and the Ferryman pill/travel flow works. The player boat slip `(-26, -236)` never overlaps his berth.
- [ ] Fast travel destinations still work (Farm, Homestead, Market Plaza, Mountain Cliff, Coast & Pier, Ferry Landing, Heartwood Forest); boat state clears on travel; Coast & Pier subtitle mentions the Boat Dock.
- [ ] Mountain range, mountain trails, waterfall, 8 mountain forage nodes, Heartwood Forest/Grove/Axe/caches, shelter building, farming, serenity, visits, guestbook, onboarding, and bike are unaffected.
- [ ] Old saves (schema ≤7) load without losing coins, crops, shelter items, journal, tools, zones, settings, guestbook, or onboarding; they gain `Boat = { Tier = 1 }` and `SailCoveIdeaSeen = false`.
- [ ] No `opencode-trim` placeholders, no forbidden local files staged, no secrets/API keys in code or docs.

## 9. Known follow-ups (not blockers)

- `WorldLayout` coastline exclusion is now `{ MinX = -680, MaxX = 680, MinZ = -680, MaxZ = -95 }`; terrain tiles and meadow scatter stay out of the sea. Verify no distant meadow trees appear in the ocean past the waterline.
- The static world-map poster (`docs/world-map-data.js` / `docs/world-map.svg`) predates this ocean rework and the six-peak names; refresh it with `node scripts/build-world-map.mjs` before regenerating the poster.
- Optional ambient ocean audio is limited to the existing safe `WaterSplash` cue for dolphin leaps; no new SoundIds were added until Creator Hub assets are wired.
