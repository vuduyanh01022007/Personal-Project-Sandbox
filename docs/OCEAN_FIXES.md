# Ocean update (`2d48f98`) bug audit and fixes

Play-test audit performed by code inspection and small deterministic simulations
against `main` at `2d48f98`. No Studio session was run; items marked *verify in
Studio* are interactive follow-ups.

## Confirmed and fixed

### 1. Server bootstrap aborted: `BoatRequest` was not registered (Critical)
- **Where:** `src/shared/Net.luau`, `src/server/Services/BoatService.luau`.
- **Cause:** `EVENTS` contained `BoatStateSync` but not `BoatRequest`.
  `BoatService.init()` called `Net.on(Net.Events.BoatRequest, ...)`, passing
  `nil` to `WaitForChild`, which threw and aborted `src/server/init.server.luau`.
- **Symptoms:** no player snapshot or `GetSnapshot` handler was ever registered
  (client showed an empty satchel/hotbar even though `DataService` preserved
  the inventory); no `BoatService` loops started, so wading limits, boats,
  hotspots, and drifting crates/bottles never ran; all services and the final
  `GetSnapshot` handler after `BoatService` were skipped; no lamps toggled at
  night.
- **Fix:** added `BoatRequest` to `EVENTS` and a guard in `getRemote` that
  raises a clear error for unknown channel names. Raised the `BoatRequest`
  anti-spam budget to `Rate = 2, Burst = 10` so opening the panel (Sync) and
  immediately pressing Summon/Buy/Dock is never dropped.

### 2. Wading pushback could be outrun (High)
- **Where:** `src/server/Services/BoatService.luau` (`nudgeWalkerBack`).
- **Cause:** large overshoots were capped at 4.8 studs per 0.25 s tick
  (19.2 studs/s). The Cove Bike rides at 26 studs/s and could pedal into the
  sea.
- **Fix:** overshoots past 1.2 studs now snap directly back to the wading
  boundary and damp horizontal velocity; inside the soft band the gentle
  sub-stud nudge remains. The Cove Bike also cannot carry a rider offshore.

### 3. Standing on island huts / lighthouse decks triggered pushback (High)
- **Where:** `src/server/Services/BoatService.luau` (`isOnWalkableDeck`),
  `src/server/Services/OceanBuilder.luau` (`HutFloor`).
- **Cause:** the downward deck ray used an Exclude filter and required the
  *first* hit to be tagged `OceanWalkable`. `HutFloor` sat on top of
  `IslandTop` untagged, so standing on/inside a hut failed the deck check.
- **Fix:** the ray now uses an Include filter populated only from
  `OceanWalkable`-tagged parts, and `HutFloor` carries the tag.

### 4. Broken/misplaced pier and dock pieces (High)
- **Where:** `src/server/Services/OceanBuilder.luau`.
- **Bugs fixed:**
  - Mooring ropes floated in mid-water: slip mooring posts were at
    `x = -23`, while the ropes started at `x = -22.2`; ropes now attach to the
    actual `-22.2` slip posts and end in small tagged mooring floats.
  - Floating slip finger was `waterY + 0.35` (hovering above the water);
    lowered to `waterY + 0.02` so it reads as a floating dock.
  - Lighthouse rock blocks were mostly below water; raised the rock cluster so
    the islet reads above the swell and the pad is supported.
  - Coral glow tips floated around the cluster origin rather than the tallest
    branch; they now attach to the computed tallest coral top.
  - `BoatSlipFingerCleat` / `Cleat2` floated above the finger deck; lowered
    onto the floating deck top.

### 5. Shore visuals & ambient animation defects (Medium)
- **Where:** `src/server/Services/OceanBuilder.luau`,
  `src/client/Controllers/ShoreWavesController.luau`.
- **Bugs fixed:**
  - Shore foam slid `-Z` underneath the beach slab instead of washing
    shoreward; foam now advances toward the wet sand with added values and
    never submerges.
  - ShoreFoamInset was static; it now breathes with the foam wash.
  - Added slow `tide` (two superimposed sine waves) applied to every sea tile
    plus foam/breaker height so ebbs and flows are visible along the shore
    even in calm weather.
  - Whale body bobbed independently from its tail model (tail did not move);
    removed the mismatched per-part body bob so the spout and plumes animate
    as one model.

### 6. UI regressions and overlap (Medium)
- **Where:** `src/client/Controllers/PromptUiController.luau`,
  `src/client/Controllers/BoatController.luau`.
- **Bugs fixed:**
  - Prompt medallion glyphs drew cream-on-cream (invisible icons, showing as
    blank medallions like the Boat Dock prompt); glyph ink is now dark sage
    against the cream face.
  - Lock badge sat at the top-left overlapping the icon; moved to the top-right
    corner and reduced size.
  - `LockedTreeNotice` text clipped; widened to 416 studs and switched to
    `CanvasGroup` fading so hiding never leaves a stray padlock.
  - Prompts are cleared while a modal is open, and clamps handle tiny viewports.
  - Boarding tutorial card overlapped the weather chip; moved to `y = 190`.
  - The HUD Boat button overlapped a wide bottom satchel; it now lifts above
    the satchel on viewports narrower than 1040 studs and responds to resize.

## Second audit wave (model + client surface audit)

- **Shore/hotspot re-anchor drift (High):** `ShoreWavesController.refreshIfNeeded` used to re-run full collection whenever hotspot tags changed, treating already-animated CFrames as new bases. Static ocean state is now collected once; hotspot refresh rebuilds only hotspot rings/bubbles, and the hotspot ring size is computed from stored base dimensions (no exponential shrink).
- **Kelp sway & leaf attachment:** kelp segments now share a per-plant phase and the leaf is attached to the stem top; client sway pivots each segment around its bottom rather than its centre.
- **Boat panel stacking/input (High):** `SaltpineOceanUI` now has DisplayOrder 30 (above HUD 20, below prompts 75), sets `OceanPanelOpen` so world prompts hide while it is open, closes on Escape, and guards the dock prompt against other modals and Build Mode.
- **Dock prompt range/signage:** dock interaction radius reduced from 22 to 16 studs and the invisible prompt anchor moved beside the sign board instead of directly beneath it.
- **Dock pier geometry:** `PierDeck` butts `PierHeadDeck` at z = -250 (no coplanar z-fight); `BoatSlipGangway` is now a sloped ramp connecting deck top to finger top; mooring ropes anchor to floats with bob attributes; `HorizonSeabed` extends under the side horizon sheets; sandbars, umbrella cap, island/lighthouse rock heights and shipwreck keel/mast/sail/spar were corrected; channel-marker flags align with their poles.
- **Foam/wet sand:** shore foam and inset are raised above the wet-sand slab so the wash stays visible instead of clipping beneath it.
- **Wading boundaries:** `walkerOvershoot` now clamps X to the sea bounds as well as Z; `coast_5` forage node moved from z=-185 (beyond the wading limit) to walkable sand at z=-168.
- **Boat bounds fog:** `boundsTick` only flags `NearLimit` on the three outer edges, not the shoreward buoy line.

## Latent / follow-up items from the model audit
- *Verify in Studio after the bootstrap fix:* boat summon/drive/dock loop,
  VehicleSeat seating fallback, hotspot & collectible spawning, and lamp
  toggle at night.
- Ocean model omissions/polish noted during audit that do not block gameplay:
  ambient seagull/dolphin visibility at night can be tuned further if desired.

## Verification
- All `.luau` files compile with `luau-compile --null` (0 failures).
- `luau-lsp analyze` exit 0, no findings.
- `rojo build default.project.json -o SaltpineCove.rbxlx` succeeds.
- Every `Net.Events.*` / `Net.Functions.*` reference resolves to a registered
  entry in `src/shared/Net.luau`.

## UI overlap remediation (prompt/modal/HUD audit)

- Prompts now hide **synchronously** on modal open via `UIController.onModalChanged`, hide every frame while any modal / `OceanPanelOpen` is active, and the refresh loop is wrapped in `pcall` so an error can never freeze medallions on screen. Prompt inputs ignore E/taps while a modal or boat panel is open.
- Modals moved to their own `SaltpineModalUI` ScreenGui at `DisplayOrder = 76` (above prompts 75, boat panel 30, forest/boat HUD 19) so world prompts, toasts, discovery banners, and HUD cards cannot paint over an open panel. `UIController.isModalOpen()` also stays true while the modal layer is still visible during close animations.
- `LockedTreeNotice` is parented inside `PromptLayer`, width clamps to the viewport, and its hide tween is idempotent (previously re-calling `hideLockNotice` every 0.1s cancelled its own delayed `Visible = false`). Suppression also clears the shown map so guidance returns after closing a modal.
- Boat HUD widgets split from the Boat Deck panel: HUD uses DisplayOrder 19 with safe-area inset and hides its button during modals; the panel has its own DisplayOrder 30 ScreenGui, a full-screen backdrop, click-outside close, and responsive `UIScale` fitting the safe viewport. The HUD Boat button sits clear of the satchel and shrinks on narrow screens; ocean toast moves clear of the shallows hint.
- Forest lantern card uses safe-area inset and DisplayOrder 19 (no longer overlaps the Ferryman pill or open modals).
- Toasts are positioned above the active bottom stack (above the fishing timing panel when visible, above Build bar in Build Mode, otherwise above the cast prompt); fishing timing panel moved clear of the shallows hint/pills, cast prompt raised clear of the satchel, and fishing casts are blocked while the Boat panel is open.
- Now-playing chip hides when the centered satchel/build bar leaves no room and responds immediately to hotbar/build-mode changes.
- Responsive panel scaling accounts for the top-bar GUI inset.

## Horizon/seabed and wave-strip fix

- `HorizonSeabed` previously covered x ?1600, z -2090..-590 at `baseY + 0.015`; the inland portion (z > -163) formed a dark navy “sea” strip across the meadow and under the dry beach. It now sits only behind the far horizon (z -2061..-661), with dedicated `HorizonSeabedSide` slabs matching the side horizon sheets (x ?600..1600, z -661..-163) and nothing inland of `WaterlineZ`.
- `SeaRipple` strips were long (13.5?0.55) pale bars hovering above the water and reading as floating planks in fog; they are now short, thin, low (5.5?0.22, y just below the surface, transparency 0.9) and slightly angled. `ShoreWave` breakers were thinned/lowered/softened (8.5?0.55, y at the waterline, transparency 0.84).

## Mountain foot cleanup

- Shrunk Quartz Spire's south radius (`Rz` 70 ? 58) and added a sea guard in `MountainBuilder.addBlock`: any mountain block whose footprint would reach south of z ? -152 at x < -200 is tucked away below ground, so foothill skirts/outcrops can no longer poke through the ocean surface off the western shore.

## Tide / floating dock follow-up

- **Floating dock pushback:** The lowered `BoatSlipFinger` (top about `waterY + 0.195`) and the low end of `BoatSlipGangway` failed the old `isOnWalkableDeck` height gate (`hit.Y > waterY + 0.4`) and the client `nearShoreLimit` gate (`hit.Y > 0.8`), so walking onto the slip finger triggered "The tide pulls hard past here" and server pushback. Both raycasts now Include-filter `OceanWalkable` parts only, extend 30 studs downward so jumping on a deck still counts, and accept any tagged deck above the water line. Standing on the finger, gangway, pier, island pads, or lighthouse pad is always exempt.
- **Tide decals no longer float or submerge:** Moving water tiles used one surface height while breakers/ripples/foam used fixed Y bases; at low tide the strips hovered above the sea and at high tide they were buried. `ShoreWavesController` now drives water tiles, horizon sheets, breakers, ripples, and foam from one shared `seaOffsetAt` height function.
- **Shore foam clipping:** Foam and foam inset now blend their height from the animated water surface to the wet-sand top as they wash ashore, stay slightly above the surface, wash within the waterline, and no longer clip under `WetSand` or hover 0.2 studs over water. Water transparency variation is spatially continuous instead of per-tile index flicker, and breakers stop at the waterline and fade instead of hopping onto the beach.
- **Shore wash creeping inland (High):** The cold-load retry loop called `collect()` every second while the water tiles had not finished replicating; each retry re-captured foam/breaker/ripple CFrames after animation had moved them, so the bases ratcheted inland every second and the tide strips ended up deep on the beach. Fix: `OceanBuilder` now stores authoring anchors (`WaveBaseX/Y/Z` on foam, breakers; `RippleBaseX/Y/Z/RippleYaw` on ripples; `TileCount` on `Water`), the controller builds bases from those attributes, animations stay frozen until the full static shore + all 200 tiles are collected (`shoreReady`), and the retry loop just waits for completeness.
- **Bounded, smoother wash:** Foam now washes a fixed band only (`FOAM_LAND_REACH = 2.6` studs past `WaterlineZ`; inset `1.6`), with hard absolute clamps on center Z so no base can push it further. Breakers stop at `WaterlineZ - 0.35`, ripples at `WaterlineZ - 4`. Travel uses smoothstep easing, foam/inset use slower sine cycles, breaker/ripple transparency dissolves fully to 1 at both ends of the loop, and global tide/swell amplitude and speed were reduced for a gentler shoreline.
