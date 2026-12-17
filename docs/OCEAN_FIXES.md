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
