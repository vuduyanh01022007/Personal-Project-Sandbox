# Saltpine Cove - Project Handoff

**Repository:** Saltpine Cove
**Remote:** `https://github.com/vuduyanh01022007/Personal-Project-Sandbox.git`
**Branch:** `main`
**Latest commit:** `20a0a2d` — Ferryman minute roulette and 5/7.5/10-minute rarity visit tiers
**Clean test build:** `.\scripts\test-latest.ps1`, or `.\.tools\rojo\rojo.exe build default.project.json -o SaltpineCove.rbxlx`
**Status:** Phases 1-6 + Expansion Pass + ocean rework + mountain remodel + UI layering fixes + shoreline fixes + Ferryman roulette are all committed on `main`, tracked working tree clean, and pushed to `origin/main`. Automated checks (full `luau-compile`, `luau-lsp analyze`, `rojo build`) are clean. Remaining work is interactive Studio visual/functional QA, the two-player live-server pass, audio asset upload/wiring, and reviewing the proposed Ferryman special-stock concepts.

---

## 0. Table of contents

1. [Quick start - how to get around the repo](#1-quick-start---how-to-get-around-the-repo)
2. [Repository and directory map](#2-repository-and-directory-map)
3. [Current feature inventory / status](#3-current-feature-inventory--status)
4. [Recent work and bug fixes (Dec 17-18)](#4-recent-work-and-bug-fixes-dec-17-18)
5. [Architecture: bootstraps, data flow, collision groups](#5-architecture-bootstraps-data-flow-collision-groups)
6. [Networking (exact event list) and data schema (v8)](#6-networking-exact-event-list-and-data-schema-v8)
7. [System deep dives](#7-system-deep-dives)
8. [Historical bug-fix log](#8-historical-bug-fix-log)
9. [Controls](#9-controls)
10. [Testing status, known risks, and pending verification](#10-testing-status-known-risks-and-pending-verification)
11. [Recommended next steps](#11-recommended-next-steps)
12. [Important files and APIs](#12-important-files-and-apis)
13. [Commit history and git hygiene](#13-commit-history-and-git-hygiene)
14. [Final cautions](#14-final-cautions)

---

## 1. Quick start - how to get around the repo

### Tools under `.tools/` (git-ignored local binaries)

- Rojo: `.tools/rojo/rojo.exe` (v7.7.1)
- Luau LSP: `.tools/luau-lsp/luau-lsp.exe` (v1.70.1)
- Roblox API definitions: `.tools/luau-lsp/globalTypes.d.luau`
- Luau compiler: `.tools/luau/luau-compile.exe` and `.tools/luau/luau.exe`
- Boilerplate/helper scripts: `.tools/heights_check.luau`, `.tools/terrain_check.luau`, `.tools/terrain_sim.luau`, `.tools/test.luau`
- Local animation/asset capture folders: `.tools/frames`, `.tools/phoneanim`, `.tools/mountainanim`, `.tools/avatars`, `.tools/ffmpeg`

### Everyday commands (run from repo root)

```powershell
# Clean rebuild and open in Studio
.\scripts\test-latest.ps1

# Rojo live sync into Studio (localhost:34872)
.\scripts\serve.ps1

# Full compile check (catches register-limit errors, unlike luau-analyze alone)
Get-ChildItem src -Recurse -File -Filter *.luau | ForEach-Object {
  & .\.tools\luau\luau-compile.exe --null $_.FullName
}

# Sourcemap + typecheck
.\.tools\rojo\rojo.exe sourcemap --output sourcemap.json
.\.tools\luau-lsp\luau-lsp.exe analyze --platform roblox `
  --definitions ".tools/luau-lsp/globalTypes.d.luau" `
  --sourcemap sourcemap.json src

# Build place file
.\.tools\rojo\rojo.exe build default.project.json -o SaltpineCove.rbxlx

# Guard against accidentally committed placeholder artifacts
Select-String -Path (Get-ChildItem src -Recurse -Filter *.luau) -Pattern "opencode-trim"
```

### Ways to navigate the codebase

- **Data and balance values** always live in `src/shared/Config/*.luau`; services read config, client reads config only for display text.
- **Server authority** lives in `src/server/Services/*.luau`. Each service is a module with `init()` called from `src/server/init.server.luau`.
- **Client presentation** lives in `src/client/Controllers/*.luau`. Each controller has `start()` called from `src/client/init.client.luau`.
- **Wire protocol**: `src/shared/Net.luau` (EVENTS / FUNCTIONS / CHANNEL_BUDGETS) and `src/shared/Types.luau`.
- **World generation**: `EnvironmentService.init()` → `TerrainBuilder` + `EnvironmentService` scenery; `ExplorationService.init()` → `MountainBuilder` + `OceanBuilder`; `DataService.init()` before everything else.
- **Docs / testing checklists**: `docs/PHASE1..6_TESTING.md`, `docs/PHASE6_OCEAN_TESTING.md`, `docs/OCEAN_FIXES.md`, `docs/Workflow.md`, `docs/FERRYMAN_SPECIAL_STOCK_CONCEPTS.md`.
- **Design references**: `Figma/` (world map SVG + 9 decal SVGs + preview PNG + README), `Obsidian/` and `.obsidian/` (vault config), `SFXMint/` (audio provenance), `docs/world-map-*` (interactive map viewer + static SVG).

### Studio setup

- Studio → **Game Settings → Security → Enable Studio Access to API Services**, or `DataService` falls back to in-memory profiles and logs a warning.
- Studio can report `Baseplate` top at `Y=1`; all builders measure `groundY` and build relative to it. Do not assume `BASE_Y = 0` in raw world code beyond `MountainBuilder`/`OceanBuilder`'s passed `baseY`.

---

## 2. Repository and directory map

```text
default.project.json               Rojo project: ReplicatedStorage.Shared/Assets, ServerScriptService.Server, StarterPlayerScripts.Client, Lighting, Workspace Baseplate/Spawn
scripts/
  test-latest.ps1                  clean build + open Studio
  serve.ps1                        Rojo live sync server
  build-world-map.mjs              generates docs/world-map.svg from docs/world-map-data.js
  build-figma-decals.mjs           generates Figma/saltpine-cove-decal-kit.svg + decals/*.svg + preview PNG

src/shared/
  Types.luau                       all shared types (PlayerData, ClientSnapshot, ItemDef, BoatState, MerchantState, etc.)
  Net.luau                         EVENTS/FUNCTIONS, per-player rate/burst budgets, getRemote guard
  Config/
    AtmosphereConfig.luau          day length, clock, 5 presets, 6 weather states, rain/cloud/wind settings
    BoatConfig.luau                boat tiers/handling, dock constants, tutorial text, intervals
    CropsConfig.luau               5 crops (Turnip, Mint, Lavender, Tea, Moonlit Orchid)
    EconomyConfig.luau             starting coins 100, minimum reserve 75
    EnvironmentConfig.luau         lamp colors/brightness/range, music playlist
    ExplorationConfig.luau         rarities + weights/colors/order, mountain/coast forage + rare finds
    FishingConfig.luau             14 fish, 4 region pools, bite timings, boat speed gates
    ForestConfig.luau              Heartwood Forest bounds (center 0,500; region r170, deep r68), warning 60s
    FurnitureConfig.luau           12 furniture defs with footprint/price/CraftCost/comfort/merchant flags
    ItemsConfig.luau               master item registry synthesized from the configs above
    LandConfig.luau                Cliffside Terrace + Coastal Orchard expansion zones
    MaterialConfig.luau            Cedar Timber, Heartwood Plank, Forest Fiber, Pine Resin, River Stone, Ironwood Core
    MerchantConfig.luau            Ferryman roulette, visit tiers (5/7.5/10 min), rare pool, positions
    OceanConfig.luau               sea/wading/boat bounds, 4 regions, landmarks, hotspots, collectibles, bottles
    OnboardingConfig.luau          5 starter goals + rewards
    SerenityConfig.luau            charge tiers and comfort scaling
    ShelterConfig.luau             3 shelter tiers
    SoundConfig.luau               17 SFX cues (built-in or uploaded rbxassetid IDs)
    ToolsConfig.luau               4 lines x 3 tiers (WateringCan/FishingRod/ForageBasket/Axe)
    TravelConfig.luau              7 fast-travel destinations (farm, homestead, market, mountain, coast, ferry, forest)
    WorldLayout.luau               shared anchor positions + getExclusions() rects (TerrainBuilder/scenery)
  Models/
    FurnitureModels.luau           shared ghost/world furniture geometry
    TreeModels.luau                low-poly tree/fern/bush generator (pines, broadleaf, birch, cherry, maple, palms, dead)
    VendorModels.luau              vendor NPC builder with avatar/fallback
  Utils/
    GridMath.luau                  3-stud grid snapping/footprints/rotation
    Proximity.luau                 distance helpers for prompts/trade
    Text.luau                      clean/truncate helpers

src/server/
  init.server.luau                 bootstrap order + snapshot hooks
  Services/
    DataService.luau               DataStore profiles, schema v8 sanitize/migrate, UpdateSetting, session lock, autosave
    InventoryService.luau          inventory add/remove/count/has/sync; stack helpers
    EconomyService.luau            shops, selling stand, crafting costs, coin reserve, locks, world feedback
    AdminService.luau              server-only passcode unlock, coin top-up, material top-up (9999), WalkSpeed 18
    OnboardingService.luau         starter checklist steps, claims, dismiss, economy injection
    FarmingService.luau            plots, planting/watering/growth/harvest, mutations, expansion plot registration
    EquipService.luau              held tools/cosmetics per player, axe/tool hold models, crop hip cosmetic
    ShelterBuilder.luau            shelter zone geometry, tent/cabin/cottage, interior lanterns, gable fill
    ShelterService.luau            per-player shelter zones, placement/removal/upgrade/move, visitor guards, travel point
    EnvironmentService.luau        terrain/scenery lamps, farm/market/shelter/forest dressing, lamp registry
    TerrainBuilder.luau            single non-overlapping tiled heightfield (20/10/5 stud tiles), border mountain ring, rim blend
    JournalService.luau            discovery records + sync
    ExplorationService.luau        zones folder, signposts, MountainBuilder + OceanBuilder calls, forage nodes (8 mountain + 5 coast)
    MountainBuilder.luau           soft mossy low-poly mountain range, trails, waterfall
    OceanBuilder.luau              sea tiles, seabed, beach, pier, dock, buoys, lighthouse, islands, wreck, reef, kelp, ambient life
    FishingService.luau            cast/reel state machine, region raycast, boat speed gate, hotspot luck
    TravelService.luau             teleport request validation, arrival positions, cooldown
    BoatService.luau               boat ownership/spawn/drive/bounds, wading pushback, hotspots, drifting collectibles
    ToolService.luau               workshop bench upgrades, tool stats (water radius/chop/luck)
    LandService.luau               expansion zone deeds, terraces/orchard, plot spawning, fences
    MerchantService.luau           Ferryman minute roulette, visit tiers, featured/rare stock, buying/selling, boat NPC
    AtmosphereService.luau         server clock/weather state + sync; client applies lighting
    ForestSafetyService.luau       lantern state, 60s warning, deep-forest rescue
    SerenityService.luau           rest detection, charge/decay, tier buffs
    SocialService.luau             visits, privacy/block, guestbook, host-leave cleanup
    ForestService.luau             Heartwood Forest trees, choppable trunks, caches, Grove, shrine
    TransportService.luau          Cove Bike spawn/mount/park
    InventoryService / JournalService / DataService / etc. as above

src/client/
  init.client.luau                 settings -> sound -> UI -> all controllers in fixed order
  Controllers/
    SettingsController.luau        mixed boolean/number/string settings, listeners, server writes
    SoundController.luau           SoundGroups, pooled SFX, cue pitch variance
    FeedbackController.luau        WorldFeedback popups, particle bursts, High-only pop-ins/sway
    UIController.luau              HUD, Phone menu, modals, satchel/hotbar, journal, shop, selling, travel, ferryman, boost/comfort
    InteractionController.luau     plot card / brass can ring / tap routing prompts
    BuildController.luau           build mode, yard+interior placement, move mode, ghost/grid
    FishingController.luau         cast prompt, bobber/line, timing bar, modal/AFK/boat guards
    MusicController.luau           jazz playlist, now-playing marquee
    AtmosphereController.luau      client lighting/fog/clouds/rain/wind/lightning, boat edge fog
    TravelCameraController.luau    aligns camera after arrivals/respawn/visits
    TravelTransitionController.luau full-screen travel fade with token/cancel safety
    ShoreWavesController.luau      sea tile swell/tide, foam, breakers, ripples, rain pocks, ambient ocean life
    BoatController.luau            Boat & Sea Chart panel, HUD button, hints, first-sail banner, fog vignette, tutorial
    PerspectiveController.luau     first/third person toggle
    BikeRideController.luau        pedaling pose, wheel/crank spin, E park input
    PromptUiController.luau        custom ProximityPrompt medallions/lock badge/axe notice
    ForestLightingController.luau  forest lantern HUD card, glow, Lost/Restored overlay

src/assets/
  Images/.gitkeep, Models/.gitkeep
  Sounds/                        SFXMint WAVs (staged), SOUNDS.md, sfxmint-manifest.json

docs/
  PHASE1_TESTING.md .. PHASE6_TESTING.md  per-phase checklists
  PHASE6_OCEAN_TESTING.md         ocean/boat checklist (manual)
  OCEAN_FIXES.md                  ocean bug audit + fixes (updated through c808938)
  FERRYMAN_SPECIAL_STOCK_CONCEPTS.md  review-only special seeds/finds/furniture/tools proposal
  Home.md                         Obsidian vault home note
  Workflow.md / Workflow.canvas   development loop/decision log
  JAZZ_PLAYLIST.md / .csv         music credits/IDs
  world-map-data.js/.html/.js/.css/.svg  interactive world map + poster (data predates latest ocean/mountain remap)

Figma/
  README.md, saltpine-cove-world-map.svg, figma-import-screenshot.png,
  saltpine-cove-decal-kit.svg, saltpine-cove-decal-kit-preview.png,
  decals/{bunting-flags, crate-stamps, flower-box-motif, heartwood-repeat,
          market-awning-stripe, saltpine-cove-crest, sign-cove-bike,
          sign-heartwood-forest, wave-border}.svg
  NOTE: reference/vector files only; not wired into Roblox (no rbxassetid uploads/decals yet).

Local-only untracked (never commit unless user explicitly asks):
  BUG_REPORT.md, Saltpine-Cove-Bug-Report.pdf, Saltpine_Cove_Bug_Report_second.pdf,
  Saltpine_Cove_Bug_Report_third.pdf, SaltpineCone/, Skyline/, analyze.log,
  SaltpineCove.rbxlx, sourcemap.json, .tools/, .obsidian/
```

---

## 3. Current feature inventory / status

| Phase / area | Scope | Status |
| --- | --- | --- |
| 1 | Farming, economy, inventory, persistence, UI | Implemented |
| 2 | Shelter tiers, furniture, Build Mode, comfort | Implemented |
| 3 | Mountain/coast, forage, fishing, journal, travel | Implemented; ocean reworked and mountain softened |
| 4 | Tool tiers (4 lines incl. Axe), land expansions, Ferryman roulette | Implemented; special stock concepts pending review |
| 5 | Atmosphere/weather, serenity, visits, guestbook | Implemented |
| 6 | QoL, settings/admin, audio/feedback polish, onboarding, move mode, held-harvest fix, 2-player hardening, Phone menu motion, custom prompt UI, forest lantern rescue | Implemented; Studio/live QA pending |
| Expansion | Border mountain ring, six-peak range, dense choppable Heartwood Forest + caches + Grove, material crafting + 4 furniture, indoor building, Cove Bike | Implemented |
| Ocean rework | Walkable beach/no barriers, pier/T-head/dock/sign, 4 regions, 14 fish, 3 boat tiers, hotspots, collectibles, landmarks, ambient life, shoreline waves/tides, boat panel | Implemented; audit fixes applied |
| Mountain remodel | Soft mossy low-poly highlands, 6 peaks, terraced grass, rounded crowns, skirts/meadows, short low bridges, packed-sand trails, 5-ledge cascade pond | Implemented; validation clean |
| UI hardening | Prompt/modal layering, prompt hide sync, lock notice fix, Boat/Forest HUD split, toast/timing/now-playing layout | Implemented |

**Automated state:** every `.luau` parses and compiles (`luau-compile` full bytecode, including register-limit checks); `luau-lsp analyze` exits 0 with no findings; `rojo sourcemap` and `rojo build` succeed.

---

## 4. Recent work and bug fixes (Dec 17-18)

This section covers the newest commits in detail. Earlier history is in section 8.

### `2d48f98` — Ocean rework (base feature commit)

- Removed old colliding invisible `OceanBarrier` walls (`ExplorationService.buildOceanBarriers`).
- Added `OceanConfig`, `BoatConfig`, `OceanBuilder`, `BoatService`, `BoatController`; reworked `ShoreWavesController`, `FishingConfig/FishingService/FishingController`, `UIController`, `AtmosphereController`, `DataService` (schema v8), `Net` events, `SocialService`/`TravelService` boat cleanup, `WorldLayout` coast exclusion `-680..680, -680..-95`.
- 200 `SeaWater_<col>_<row>` FishingZone tiles, 4 regions, 14 fish, boat rental tiers, hotspots, drifting crates/bottles, landmarks, ambient ocean life, dock UI & new idea banner, sea chart.

### `17f0744` — Ocean audit fix wave 1 (CRITICAL bootstrap fix)

Root causes fixed (full detail in `docs/OCEAN_FIXES.md`):

1. **`BoatRequest` was missing from `Net.EVENTS`** — `BoatService.init()` threw on `Net.on(nil, ...)`, aborting the server bootstrap. This caused **all hotbar items to appear missing** (no `DataSync`/`GetSnapshot` ever registered; inventory data was never erased) and prevented wading pushback/boats/lamps/etc. from starting. Added `BoatRequest` to EVENTS, added a `getRemote` guard (`[Net] Unknown remote "<name>"`), raised budget to `Rate = 2, Burst = 10` so Sync + Summon/Buy/Dock isn't dropped.
2. **Wading pushback outrun by speed** — `nudgeWalkerBack` capped large overshoot at 4.8 studs / 0.25s (19.2 studs/s), slower than the 26 studs/s Cove Bike. Now snaps straight back to boundary past 1.2 overshoot and damps velocity.
3. **Deck exemption shadowed by props** — `isOnWalkableDeck` used Exclude raycast and checked only the first hit, so `HutFloor` above `IslandTop` failed. Now Include-filter raycast over `OceanWalkable` tags only; `HutFloor` tagged.
4. **Dock/pier geometry** — slip mooring ropes started off posts (`x -22.2` vs posts `-23`); now attach to actual posts with small bobbed floats; floating slip finger lowered to `waterY + 0.02`; cleats moved onto finger; lighthouse/island rocks raised/settled under pads; coral glow tips anchored to tallest branch; kelp shortened; shore foam direction flipped to wash shoreward + `ShoreFoamInset` animated; slow dual-sine tide added to all water/foam/breakers; whale body/tail no longer separate when bobbing.
5. **Prompt/UI fixes** — medallion glyphs were cream-on-cream (invisible icons); changed to `SAGE_DARK` ink, lock badge moved to top-right, `LockedTreeNotice` widened/CanvasGroup-faded, prompts cleared while modal open, boarding tutorial moved to y190, HUD boat button lifted on narrow screens.
6. **Wading/world bugs** — `walkerOvershoot` now also clamps X to sea bounds; `coast_5` moved from z -185 to walkable z -168.

### `101f490` — Ocean audit fix wave 2 (models, waves, panel, wading)

- **ShoreWaves re-anchor drift:** `refreshIfNeeded` used to re-run full collection on hotspot tag changes, rebasing live animated positions (foam/ripples ratcheting ashore, dolphins sinking 9 studs per reset). Static ocean lists now collect once (`collected` guard); hotspot refresh only rebuilds hotspot rings/bubbles from server data. Hotspot ring size uses stored base `SizeX/SizeZ` (no exponential shrink).
- **Kelp:** shared per-plant sway phase; leaf attached to stem top; client sway pivots around bottom instead of segment center.
- **Boat panel layering/input:** Boat panel moved to DisplayOrder 30, sets `OceanPanelOpen` attribute so prompts hide, Esc closes, dock prompt guarded against other modals/Build Mode; dock interaction radius reduced 22→16 and prompt anchor moved beside the dock sign.
- **More geometry:** `PierDeck` shortens to z -250 so it butts `PierHeadDeck` (no z-fighting); `BoatSlipGangway` is a sloped ramp connecting deck top to finger top; horizon seabed extended under side horizon sheets; sandbars/umbrella cap/island+lighthouse rock heights/shipwreck keel gaps/mast/sail/spar/channel-marker flag alignment corrected; foam/inset raised above wet sand; `boundsTick` only flags `NearLimit` on outer 3 edges (not shoreward buoy line); `walkerOvershoot` X clamp + `coast_5` fix.
- **UI modal hygiene:** `BoatDeckPanel`, `LockedTreeNotice`, etc. documented in `docs/OCEAN_FIXES.md`.

### `3eb42da` — UI layering: fixes overlapping prompt medallions over modals

Screenshot symptom: Traveling Ferryman modal + world prompt medallions (`Trade with Ferryman`, `Forage`) + red padlock notice drawn on top of the panel.

Root causes & fixes:

- **Prompts only hidden by 10Hz poll; loop unguarded** → `PromptUiController` now hides synchronously via new `UIController.onModalChanged`, hides every frame while modal/`OceanPanelOpen`, wraps refresh loop in `pcall`, guards prompt clicks/E while suppressed, hides on `OceanPanelOpen` attribute change.
- **Layer order structurally wrong** — PromptUi DisplayOrder 75, Boat 30, Forest HUD 46 were above main modals (DisplayOrder 20). Modals moved to a dedicated **`SaltpineModalUI` ScreenGui at DisplayOrder 76** with backdrop + panels; `UIController.isModalOpen()` also true while `refs.modal.Visible` through close animations.
- **`LockedTreeNotice` Visible bug** — repeated `hideLockNotice()` calls cancelled their own delayed callbacks; now idempotent (`lockNoticeHiding`), parented inside `PromptLayer`, width clamped to viewport, shown map cleared on suppression.
- **Boat HUD split** — HUD widgets back to DisplayOrder 19 safe-area; only Boat Deck panel lives in `SaltpineOceanPanelUI` at DisplayOrder 30 with full-screen backdrop, click-outside close, responsive `UIScale` fitted to safe viewport; boat button clear of satchel & shrinks under 560px; ocean toast offset.
- **Forest lantern card** — `IgnoreGuiInset = false`, DisplayOrder 19, width clamped to avoid right HUD; no longer overlaps Ferryman pill or modals.
- **Toast/timing stack** — `syncToastPosition` puts toasts above fishing timing panel (`-504`), above Build bar (`-202`), or above cast prompt (`-238`); fishing timing panel moved to `-368`; cast prompt to `-188`; fishing casts blocked while Boat panel open (`OceanPanelOpen`).
- **Now-playing chip** — hides when satchel/build bar leaves <150px; updates on hotbar/build-mode changes.
- **Responsive modal scale** — accounts for `GuiService:GetGuiInset().Y`.

### `cbbda9a` — Mountain remodel: soft, mossy, low-poly highlands

`MountainBuilder.luau` rewritten (still only Block/WedgePart/CornerWedgePart, `--!strict`, deterministic `Random.new(seed)`):

- **Peaks (lower, wider):** Foothills Gateway `(-142,38)` Rx48/Rz42 H18; Waterfall Shelf `(-196,112)` Rx64/Rz56 H40 (yaw 10°); Saltpine Summit `(-252,30)` Rx108/Rz94 H72 (yaw 12°); Mist Ridge `(-340,128)` Rx74/Rz62 H46 (yaw -8°); Saddle Knoll `(-362,18)` Rx58/Rz52 H40 (yaw 5°); Quartz Spire `(-328,-86)` Rx72/Rz58 H46 (yaw -8°).
- **Scale/tier profile:** `peakScale(t) = 1 - 0.94t`; tiers = `clamp(round(H/6.9),3,11)` → tier height ~4-9 studs (actually ~5.7-6.9), inset per side ~8-15 studs; footprint ≥~2.8× height.
- **Shapes:** chunky perimeter blocks with varied yaw/tilt, ≤~3:1 horizontal aspect and ≤1.5 height:width, 2-4 block cores, 4-layer `buildRoundedSummit` overlapping crown + 45° chamfer wedges (plus Quartz quartz outcrops), `buildCliffAccent` (1 per peak ≥40 studs; 3 stepped chunks 10.5-12.5 studs total, grass lip, grass/scree skirt), `buildFoothillSkirt` (two grass rings + 5 wedge ramps), `buildMeadowSaddle` hills filling valleys, `buildScreeField` boulders.
- **Palette:** rock `(150,146,136)`, `(138,134,126)`, `(160,155,143)`, `(126,124,116)` + tan `(168,152,128)`; grass `(112,150,84)`, `(98,138,74)`, `(126,160,92)`, `(86,124,66)`, moss `(94,122,70)`, dry grass, flower patches; materials Grass/Slate/Concrete (+Cobblestone only on small accents); ±4% variation. No spheres/cylinders/SpecialMesh in mountain; trees use `TreeModels`.
- **Trails:** 15 routes all packed-sand `Sand` steps ≤~1.2 rise, ≤~25% grade, landings every ~25 studs, flat edge stones (no tall curbs), rope rails only where drops >~4.5 (near bridges >1.2), small warm cairns/benches, 19 lamps via `EnvironmentService.registerLamp`. Routes: Approach, GatewaySpiral, GatewayArch (ridge), WaterfallSpiral, WaterfallDescent, WaterfallBridge (9.3 studs), SaltpineSpiral, SaltpineMistRidge, MistSpiral, MistSaddleRidge, SaddleSpiral, SaddleQuartzRidge, SaddleQuartzBridge (3.6 studs), QuartzSpiral, SaltpineSaddleLoop. Bridge max span 9 studs (limit 14).
- **Waterfall:** 5 low shelves near `x -145.5..-131.5, z 112` (~1.8 stud drops) with transparent SmoothPlastic basins/sheets, shallow pond at `(-127.5,112)`, grass banks, rim stones, stepping stones, outlet stream + low footbridge (x -119.8..-109.4), grass-lined banks.
- **Dressing:** ~228 trees (pines, broadleaf, birch, cherry, maple, tall/wide) concentrated in groves on lower/mid slopes, sparse windswept pines/dead near summits, ferns/bushes, flower patches, mossy boulders, fallen logs.
- **Validation & output:** build-time scan warns for faces >55° outside accents, vertical runs >30, trail drops >12 without barrier, bridge spans >14, grass coverage <60%. Harness output (0 warnings): `[SaltpineCove][Exploration] mountain softened: 6 peaks, 2244 parts, grass coverage 85%, steepest slope 45°, longest bridge 9 studs, connectivity OK`.
- **Boundary:** exclusion rect in `WorldLayout.getExclusions` expanded to `{ MinX = -432, MaxX = -80, MinZ = -182, MaxZ = 198 }`; `TerrainBuilder.rawHeight` applies a 70-stud rim blend around `(-432,-80,-182,198)` so tiles ramp down to foothill skirts.

### `c808938` — Shoreline/seabed overlap + floating wave strips

Symptoms reported: bright diagonal "floating stripes" over the meadow and sea, and sea overlapping the beach.

- **Root cause of sea on land:** `HorizonSeabed` (`3200 × 0.1 × 2000` at `z -1090`) reached from `z -2090` to `z -90` at `baseY + 0.015`, covering inland meadow and beach under terrain/ground. Fixed: `HorizonSeabed` now `z -2061` (size 1400, covers -2761..-661) plus `HorizonSeabedSide` slabs (`1000 × 0.1 × 498` at `x ±1100, z -412`) matching side horizon sheets; nothing extends inland of `WaterlineZ -163`. `SeaHorizon` moved out to `z -2061`.
- **Root cause of floating stripes:** `SeaRipple` parts were `13.5 × 0.04 × 0.55` pale strips hovering at `waterY + 0.02` in fog; `ShoreWave` breakers similar. Reduced SeaRipple to `5.5 × 0.015 × 0.22`, y below surface, transparency 0.9, slight random yaw, fewer per row (`x -210..210 step 30`); ShoreWave to `8.5 × 0.08 × 0.55` at waterline, transparency 0.84.
- **Mountain foothill in sea:** Quartz Spire's south radius `Rz` reduced 70→58; `MountainBuilder.addBlock` now hides (tucks below ground) any Mountain-tagged block whose footprint would reach south of z ≈ -152 at x < -200 (`willEnterSea`), keeping skirts/outcrops out of the water; `trackTerrain` skips hidden blocks.

### `20a0a2d` — Ferryman minute roulette + 5/7.5/10-minute rarity tiers

- **Roulette:** `MerchantConfig.RouletteIntervalSeconds = 60`, `RouletteChancePerMinute = 0.25`, `InitialDelaySeconds = 60` (first spin 60s after server start; 25%/min ≈ 4 min average wait, ~76% chance within 5 min). `MerchantService.runRoulette`: while docked, waits on `dockEndsAtClock`; when departed, spins once per 60s. On a hit, rolls a visit tier and arrives; no overlap possible because roulette pauses during arrival.
- **Visit tiers (`MerchantConfig.VisitTiers`, weights sum 1):**
  - `mythic` — **5 min**, weight 0.20, featured multiplier 1.8-2.25x, rare items `furn_koi_pond` + `seed_moon_orchid`, toast "rare Mythic cargo".
  - `rare` — **7.5 min**, weight 0.35, 1.6-2.0x, `furn_koi_pond` + `furn_wind_chime`.
  - `uncommon` — **10 min**, weight 0.45, 1.4-1.8x, `seed_moon_orchid` + `furn_wind_chime`.
- Shorter visits = higher rarity and richer featured multiplier. Rare pool carries per-item rarity (`Moonlit Orchid Seed` Rare, `Bamboo Wind Chime` Uncommon, `Miniature Koi Pond` Mythic).
- `MerchantService` payload adds `DurationSeconds`, `VisitLabel`, `VisitRarity`; `Types.MerchantState`/`MerchantOffer` updated; rare offers include rarity. Departure toast says roulette resumes each minute.
- `UIController` merchant subtitle shows `Departing in ... · <VisitLabel>` and away text mentions minute roulette; rare goods rows show rarity pills; guide tip updated.
- **`docs/FERRYMAN_SPECIAL_STOCK_CONCEPTS.md` created** — review-only proposals for special seeds (Tideglass Lily, Saltmarsh Samphire, Moonbell Clover, Amber Kelp), rare finds (Brass Compass, Salt-Crusted Message Roll, Moonlit Tide Pearl, Ferryman's Knot Token), furniture (Tideglass Lantern, Harbor Bell Post, Driftwood Reading Nook, Moonlit Koi Fountain), and special tools (Tidecaller's Rod, Mistcutter Axe, Lanternwright's Staff, Raincatcher Can) with IDs/rarities/prices/passives/hooks/open questions. **Not implemented** in `ItemsConfig`/`CropsConfig`/`FurnitureConfig`/`ToolsConfig`.

---

## 5. Architecture: bootstraps, data flow, collision groups

### Server bootstrap (`src/server/init.server.luau`)

Exact order:

1. `Net.init()` — creates `ReplicatedStorage.SaltpineCoveNet` folder with all RemoteEvents + `GetSnapshot`/`GetAtmosphere` RemoteFunctions.
2. `DataService.init()` — loads profiles, callbacks, settings updates, autosave, session lock.
3. `JournalService.init()`
4. `EnvironmentService.init()` — measures ground, builds market plaza/trails/lamp registry (before scenery uses ground).
5. `ExplorationService.init()` — builds `ExplorationZones` (`MountainTrail` via `MountainBuilder`, `CoastalShore` via `OceanBuilder`, signposts, forage nodes).
6. `FishingService.init()`
7. `TravelService.init()`
8. `BoatService.init()` — needs ocean tiles + lamp registry.
9. `EconomyService.init()`
10. `AdminService.init()`
11. `OnboardingService.setEconomyService(EconomyService)` then `OnboardingService.init()`
12. `FarmingService.init()`
13. `ToolService.init()`
14. `LandService.init()`
15. `MerchantService.init()`
16. `EquipService.init()`
17. `ShelterService.init()`
18. `ForestService.init()` — needs Admin/Equip/terrain.
19. `AtmosphereService.init()`
20. `ForestSafetyService.init()`
21. `SerenityService.init()`
22. `SocialService.init()`
23. `TransportService.init()`
24. Register `DataService.onPlayerDataLoaded` → `Net.fireClient(DataSync, buildSnapshot(player))`; `forEachLoadedPlayer` sends initial snapshot.
25. Register `Net.handleFunction(GetSnapshot, ...)`.

**Order constraints:** `JournalService`/`FarmingService` data callbacks register before snapshot; `ExplorationService` must create FishingZone tags and lamp registry entries before `FishingService`/`BoatService`; `EnvironmentService` builds shops' ground before Economy; `OnboardingService` receives Economy injection before claims; avoid require cycle `EconomyService -> OnboardingService` (Onboarding must not require Economy).

### Client bootstrap (`src/client/init.client.luau`)

Exact order:

1. `SettingsController.start()` (must be first — all controllers read settings)
2. `SoundController.start()` (creates SoundGroups before UI/music/atmosphere)
3. `UIController.start()` (builds HUD, modal ScreenGui, phone UI, remote listeners)
4. `FeedbackController.start()` (listens to WorldFeedback before gameplay controllers)
5. `InteractionController.start()`
6. `BuildController.start()`
7. `FishingController.start()`
8. `MusicController.start()`
9. `AtmosphereController.start()`
10. `TravelCameraController.start()`
11. `TravelTransitionController.start()` (topmost fade, DisplayOrder 120)
12. `ShoreWavesController.start()`
13. `BoatController.start()` (registers `UIController.setBoatPanelHandler`)
14. `PerspectiveController.start()`
15. `BikeRideController.start()`
16. `PromptUiController.start()` (registers `UIController.onModalChanged`)
17. `ForestLightingController.start()`

### Client ScreenGui layers (DisplayOrder)

| Order | ScreenGui(s) | Contents |
| --- | --- | --- |
| 18 | `SaltpineFishingUI` | cast prompt, timing panel (below HUD) |
| 19 | `SaltpineCoveUI` HUD, `SaltpineOceanUI` (Boat HUD hints/toast/banner/tutorial/boat pill), `SaltpineForestHud` | gameplay HUD; covered by modals |
| 20 | `SaltpineCoveUI` (main, also holds Satchel/Build bar/Toasts) | main HUD ScreenGui; modal moved out of it |
| 30 | `SaltpineOceanPanelUI` | Boat Deck / Sea Chart panel + backdrop, responsive scale |
| 75 | `SaltpinePromptUi` | world prompt medallions + axe lock notice (hidden while any modal open) |
| 76 | `SaltpineModalUI` | main modal layer (Phone, Shop, Selling, Ferryman, Travel, Journal, Workshop, Land, Social, Settings, Guide, Achievements, Shelter) |
| 110 | `SaltpineForestOverlay` | Lost in Heartwood Forest rescue overlay |
| 120 | `SaltpineTravelTransition` | full-screen travel fade |

Important layering rule: screen-level DisplayOrder wins across ScreenGuis; inside `SaltpineCoveUI` with `ZIndexBehavior.Sibling`, parent ZIndex controls subtree ordering. Toasts/discovery banners are children of main HUD layer; modals are in their own higher layer, so they cannot draw over open panels. `UIController.isModalOpen()` returns `modalOpen or refs.modal.Visible or os.clock() < instantActionGuardUntil`.

### Collision groups

`OceanBuilder.setupCollisionGroups()` registers `Boat`, `BoatBarrier`, `BoatWorld`:

- `Boat` collides with `BoatWorld`, `BoatBarrier`, `Boat`; **not** with `Default` (characters walk freely / boats don't hit characters).
- `BoatWorld` collides with `Default` and `Boat`; **not** with `BoatBarrier`.
- `BoatBarrier` (invisible `BoatShoreBarrier` at z -181.5, also tagged `BoatBarrier`) collides with `Boat` only; **never** with characters.
- Solid ocean props (`CanCollide=true`) are assigned group `BoatWorld` automatically by `OceanBuilder.addPart` unless Group overridden.
- Raised decks/walkable tops carry `OceanWalkable` tag so the server wading check exempts them (raycast Include-filter over tagged parts; includes pier deck, T-head, finger, gangway, beach, wet sand, island tops/hut floors, lighthouse pad).

### Server-authority model

- Client only renders state and sends intents (`Net.fireServer`); server validates ownership, proximity, coin/reserve, materials, plot/shelter/visitor permissions, bounds, collisions, fishing speed, and boat state.
- `DataService` persists per-player; runtime world objects (shelters, expansion zones, merchants, boats, collectibles, hotspots, forest trees/caches) are rebuilt on server start and cleaned up on travel/visit/death/leave.
- Shared `Types.luau` is the contract for snapshot/payloads; shared configs are the balance source of truth.

---

## 6. Networking (exact event list) and data schema (v8)

`Net.luau` creates `ReplicatedStorage.SaltpineCoveNet` folder. `getRemote(name, className)` asserts the channel exists in `EVENTS`/`FUNCTIONS` before `WaitForChild` (clear error on missing names like the old `BoatRequest` bug). Calls are rate-limited per player via `CHANNEL_BUDGETS` (`Rate` tokens/s, `Burst` bucket) — default `Rate = 12, Burst = 24`.

### Server -> client RemoteEvents (30)

`DataSync`, `CoinsChanged`, `InventoryChanged`, `PlotUpdated`, `ShelterStateSync`, `Toast`, `OpenPanel`, `JournalSync`, `DiscoveryUnlocked`, `ToolsSync`, `ZonesSync`, `MerchantStateSync`, `MerchantStockSync`, `FishingBite`, `FishingResult`, `FishingCancelled`, `AtmosphereSync`, `WeatherChanged`, `SerenitySync`, `SocialSync`, `GuestbookSync`, `AdminStateSync`, `LockedItemsSync`, `WorldFeedback`, `OnboardingSync`, `TravelTransition`, `ForestState`, `ForestRescue`, `TreeLocked`, `BoatStateSync`.

### Client -> server RemoteEvents (39)

`EquipItem`, `ParkBike`, `PlantRequest`, `WaterRequest`, `HarvestRequest`, `BuySeed`, `SellCrop`, `SellAll`, `BuyFurniture`, `PlaceFurniture`, `RemoveFurniture`, `UpgradeShelter`, `ForageRequest`, `FishingCast`, `FishingReelResult`, `FishingCancel`, `TeleportRequest`, `ToolUpgradeRequest`, `LandUnlockRequest`, `MerchantBuy`, `MerchantSell`, `MerchantSellAll`, `MerchantOpenRequest`, `SocialRequest`, `VisitRequest`, `LeaveVisit`, `SetPrivacy`, `GuestbookSign`, `GuestbookRequest`, `GuestbookDelete`, `GuestbookBlock`, `UpdateSetting`, `AdminUnlock`, `LockItem`, `MoveFurniture`, `OnboardingClaim`, `OnboardingDismiss`, `ToggleLantern`, `BoatRequest`.

`BoatRequest(payload)` Actions: `Sync`, `Summon`, `Dock`, `Dismiss`, `Buy` (`Tier`), `ClearIdea`.

### RemoteFunctions (2)

`GetSnapshot`, `GetAtmosphere`.

### Explicit channel budgets

`SocialRequest 1/3`, `GuestbookRequest 1/3`, `GuestbookSign 0.4/2`, `GuestbookDelete 0.5/3`, `GuestbookBlock 0.5/3`, `VisitRequest 0.5/2`, `LeaveVisit 0.5/2`, `SetPrivacy 0.5/2`, `LockItem 3/6`, `MoveFurniture 6/12`, `OnboardingClaim 1/3`, `OnboardingDismiss 0.5/2`, `ToggleLantern 4/8`, `BoatRequest 2/10`.

### `UpdateSetting` allowlist

`DataService` validates writes from client:

- Booleans: `MusicEnabled`, `SoundEnabled`, `WeatherEffectsEnabled`, `OceanWavesEnabled`, `FirstPerson`, `ProtectUpgradeMaterials`, `AudioMuted`, `SailCoveIdeaSeen`.
- Numbers clamped 0..1 (2dp): `MusicVolume`, `AmbienceVolume`, `SfxVolume`.
- String: `GraphicsQuality` (`"High"`/`"Lite"`).
- `Privacy` is not writable via UpdateSetting; use `SetPrivacy` (mirrors `PlotPrivacy`).

### `WorldFeedback` kinds

`CoinClink`, `PlantSeed`, `WaterSplash`, `HarvestPop`, `HarvestMutated`, `FurniturePlace`, `FurniturePickup`, `ShelterUpgrade`, `BobberPlop`, `FishCatch`, `DiscoveryChime`, `SerenityActivated`, `ForagePick`.

### Data schema v8 (`DataService.SCHEMA_VERSION = 8`)

```lua
{
    SchemaVersion = 8,
    Coins = 100,
    Inventory = {
        seed_turnip = 3,
        tool_watering_can = 1,
        tool_fishing_rod = 1,
        tool_forage_basket_reed = 1,
        tool_axe = 1,
        tool_lantern = 1,
    },
    Plots = {
        -- ["plot_1"] = { SeedId, PlantedAt, WateredAt, IsMutated, WaterMultiplier }
    },
    Shelter = {
        Tier = 1,
        PlacedItems = {
            -- ["uid"] = { Uid, ItemId, GridX, GridZ, Rotation, State = { IsLit = true } }
        },
    },
    Journal = { -- [[id]] = { DiscoveredAt, Count } },
    Tools = { WateringCan = 1, FishingRod = 1, ForageBasket = 1, Axe = 1 },
    UnlockedZones = {},
    Boat = { Tier = 1 }, -- 1 Rowboat, 2 Cedar Skiff, 3 Tideglass Sailboat
    Settings = {
        Privacy = "Everyone", PlotPrivacy = "Everyone", BlockedVisitors = {},
        MusicEnabled = true, SoundEnabled = true, WeatherEffectsEnabled = true,
        OceanWavesEnabled = true, FirstPerson = false, AudioMuted = false,
        MusicVolume = 0.7, AmbienceVolume = 0.75, SfxVolume = 0.85,
        GraphicsQuality = "High", ProtectUpgradeMaterials = true,
        SailCoveIdeaSeen = false,
    },
    LockedItems = { -- [[itemId]] = true },
    Onboarding = { Steps = { --[[id]] = true }, Claimed = { --[[id]] = true }, Dismissed = false },
    Guestbook = { --["entry_id"] = { Id, AuthorUserId, AuthorName, Message, CreatedAt } }
}
```

- DataStore name `SaltpineCove_PlayerData`; autosave every 120s, save on `PlayerRemoving`/`BindToClose`, retries, 300s session lock with stale-lock reclaim, in-memory fallback if Studio/API access disabled, never overwrites real data with defaults.
- Sanitization preserves unknown positive inventory counts (so old/new item IDs survive), removes non-positive entries; clamps `Boat.Tier` 1..3; validates `SailCoveIdeaSeen` boolean; validates `PlacedItems` item IDs, generates missing UIDs, normalizes rotation/floor grid coords, preserves `IsLit`; preserves plot `IsMutated`; NaN/Infinity guards; locks only literal `true` for known items; onboarding only known step IDs; volumes 0..1; privacy mirrors both fields (PlotPrivacy wins else Privacy); guestbook keeps newest 50 cleaned entries.
- APIs: `getData`, `waitForData`, `onPlayerDataLoaded`, `forEachLoadedPlayer`, `saveNow`, `UpdateSetting`, `init`.

---

## 7. System deep dives

### 7.1 World layout and exclusions (`WorldLayout.luau`)

- `TerrainExtent = 680`; farm center `(0,0,0)` half 55; market center `(0,0,180)` 96x46; workshop at `(0,0,208)`; shelter district starts x=250, z start -142, 3 columns x 4 rows, spacing 142, half extent 90; farm→shelter lane end x=184.
- `getExclusions()` rects: farm (-55..55, -55..55); market; farm-market avenue (-18..18, 20..162); farm-shelter lane (x 20..192, z -8..8); shelter district; expansion farms (28..76, -100..-56) and (-84..-28, -108..-64); **mountain range `(-432..-80, -182..198)`**; **coast/sea `(-680..680, -680..-95)`**.
- `TerrainBuilder` emits one non-overlapping tiled heightfield (20-stud coarse cells, subdivided to 10/5 near exclusion borders), with 150-stud edge sink, 160-stud transition blend, and a **70-stud rim blend around the mountain rect** (`distanceOutside(-432..-80,-182..198)`) so meadow tiles ramp down near foothill skirts. `rawHeight` caps at 44 studs, sinks toward coast via `oceanFade = 1 - smoothstep((-95 - z)/80)`, and has border ring peaks (27 massifs) on west/south/east land edges only (`~95-130` stud heights), zero over ocean.

### 7.2 Mountain (`MountainBuilder.luau`) - current design

**Peaks:**

| Name | X | Z | Rx | Rz | Height | Yaw | Special |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Foothills Gateway | -142 | 38 | 48 | 42 | 18 | -15° | |
| Waterfall Shelf | -196 | 112 | 64 | 56 | 40 | 10° | 5-ledge cascade + pond on east shoulder |
| Saltpine Summit | -252 | 30 | 108 | 94 | 72 | 12° | tallest |
| Mist Ridge | -340 | 128 | 74 | 62 | 46 | -8° | |
| Saddle Knoll | -362 | 18 | 58 | 52 | 40 | 5° | |
| Quartz Spire | -328 | -86 | 72 | 58 | 46 | -8° | `QuartzSpires=true` crown outcrops |

**Geometry rules:** `peakScale(t)=1-0.94t`; tiers `clamp(round(H/6.9),3,11)`; blocks/wedges only (no spheres/cylinders); palette constants at top (`ROCK_COLORS`, `ROCK_TAN`, `GRASS_COLORS`, `MOSS_GREEN`, `DRY_GRASS`, `FLOWER_COLORS`, `PATH_COLOR`, `ARCH_STONE`, `BRIDGE_WOOD`, `ROPE_COLOR`, `WATER_COLOR`, `QUARTZ_*`). `addBlock` has a sea guard for blocks near south shore (`willEnterSea`), tracks grass/rock surface area, steepest slope, vertical run.

**Trail network** (`TrailSpec` list, dense 4.2-spacing, `registerMountainTrail` adds segments used by `segmentBlocked` to keep chunks off trails):

- Gateway approach: `Approach` (trailhead → gatewayBase), `GatewaySpiral` (base → summit).
- Gateway → Waterfall: `GatewayArch` (descending Gateway spiral + base arc around Waterfall + midpoint to base).
- Waterfall: `WaterfallSpiral` (west base → summit), `WaterfallDescent` (summit → south base), `WaterfallBridge` (bridge, 9.3 studs → Saltpine north base).
- Saltpine: `SaltpineSpiral` (north base → summit), `SaltpineMistRidge` (base-to-base connector via midpoint).
- Mist/Saddle: `MistSpiral`, `MistSaddleRidge` (Mist base arc angles 15..250 → Saddle base), `SaddleSpiral`, `SaddleQuartzRidge` (Saddle base arc 105..250 → quartzApproach), `SaddleQuartzBridge` (3.6 studs → Quartz base).
- Quartz: `QuartzSpiral`.
- Alt loop: `SaltpineSaddleLoop` (Saltpine SW descent + 5 valley points → Quartz base).

**Forage spots (8, ids `mountain_1..mountain_8` via `ExplorationService`):** sampled from Approach 0.72, GatewaySpiral 0.48, GatewayArch 0.55, WaterfallSpiral 0.34, SaltpineSpiral 0.30 & 0.74, MistSaddleRidge 0.44, and Quartz summit +1.5/+2.5. Coast nodes `coast_1..coast_5` at `(-60,-125)`, `(55,-120)`, `(-20,-140)`, `(22,-150)`, `(0,-168)`.

**Lamp spots (10 sampled):** Approach .5, GatewaySpiral .55, WaterfallSpiral .25, SaltpineSpiral .38 & .86, MistSpiral .32, MistSaddleRidge .3, SaddleSpiral .38, SaltpineSaddleLoop .3, QuartzSpiral .78, plus per-spec lamp fractions; total lamps ~19.

**Validation/summary prints:**

```text
[SaltpineCove][Exploration] mountain validation OK: grass 85%, steepest non-accent slope 45°, longest vertical run 7 studs
[SaltpineCove][Exploration] mountain softened: 6 peaks, 2244 parts, grass coverage 85%, steepest slope 45°, longest bridge 9 studs, connectivity OK
[SaltpineCove][Exploration] mountain trails: 332 dense trail links, 579 terrain chunks, 85.3% grass surface area
```

### 7.3 Ocean (`OceanConfig`, `OceanBuilder`, `BoatService`, `BoatController`, `ShoreWavesController`)

**Limits (`OceanConfig.luau`):**

- `WaterlineZ = -163`; `ShoreWalkLimit = 16` → `ShoreWalkLimitZ = -179`; `BuoyLineZ = -179`; `WaterTopOffset = 0.45`.
- `SeaBounds/FishingBounds`: x -600..600, z -660..-163.
- `BoatBounds/BoatLimit`: x -560..560, z -620..-184 (40 margin from sea bounds).
- Regions: `Shallows` (z > -225), `Reef` (center 110,-350 radius 58), `OpenSea` (z > -430), `DeepTrench` (z <= -430). `RegionOrder = { "Shallows","Reef","OpenSea","DeepTrench" }`.
- Dock: T-head deck z -252..-154 and 32×10 head at z -255; `DockSignPosition (-6,1.3,-255.4)`; `DockInteractionRadius = 16`; `DockSafePoint (0,1.3,-247)`; boat slip spawn `(-26,water,-236)`; slip finger center `(-18,-238)` size `8x0.35x24`; sloped gangway at x -6.2..-14, z -238.
- Landmarks: Lighthouse `(-250,-470)` r22 h34; Islands Gull Rock `(130,-280)` r20 h1.5, Heron Cay `(-170,-330)` r17 h1.4; Shipwreck `(280,-500)` r18; Kelp Forest `(-430,-330)` r36; Whale Spout `(-110,-610)`.
- Hotspot: spawn 55-110s, duration 120-180s, radius 10, luck 1.3x. Collectibles: crate max 4, respawn 75-120s; bottle max 3, respawn 90-150s; drift speed 0.45; pickup radius 16; bottle loot weighted `forage_sea_glass(40)`, `forage_driftwood(25)`, `forage_moon_shell(15)`, `rare_amber_pearl(8)`.
- Walkable rects (server documented): pier walkway/head, slip finger, gangway, island circles, lighthouse circle.

**OceanBuilder:** `buildWater` (20×10 tiles `SeaWater_<col>_<row>`, size 60×48, `FishingRegion` attribute, `FishingZone` tag, color gradient shallow turquoise→deep navy, reef tint, trench tint; horizon sheets), `buildSeabed` (`ShallowSandShelf`, `MidShelf`, `ReefTerrace`, `DeepShelf`, `TrenchShelf`, `HorizonSeabed` z -2761..-661 + `HorizonSeabedSide` ±1100, island shoals, lighthouse shoal), `buildShoreline` (Beach 380×0.6×68 at (40,-129), BeachWest 80×0.6×33 at (-190,-146.5), WetSand 460×0.03×9 at y0.615 z -158.5, ShoreFoam/Inset raised to waterY+0.21/0.22, ShoreWave breakers, SeaRipple marks, sandbars at baseY+0.32, tide pools, beach dressing), `buildPier` (pier deck 12×0.4×96 z -202 → spans -250..-154; head 32×0.4×10 z -255; finger; sloped gangway; cleats; pier posts; mooring posts/ropes/floats; rails; benches; cleaning counter; dock sign with glyph + `OpenBoatDock` prompt on `DockPromptAnchor` at (3.8, deckTop+2.4, -254.6); promenade/pier/head lamps), `buildBuoyLine` (posts/floats/ropes at z -179, 4 shore boards, outer buoys, channel markers with aligned flags), `buildLighthouse` (rocks + pad + tapered tower + gallery + lamp + roof wedge + rotating beam + night lamp), `buildIsland` (rocks, pad, palms, hut w/ floor, crate, lantern), `buildShipwreck`, `buildReef`, `buildKelp`, `buildAmbient` (seagulls, dolphins, whale spout, sea turtles, plankton), `buildHotspotVisual`, invisible `BoatShoreBarrier` at z -181.5. Prints `[SaltpineCove][Ocean] sea ready: 4 regions, N parts, 6 landmarks, boat dock online`.

**Boats (`BoatConfig`):**

| Tier | Name | Cost | MaxSpeed | Notes |
| --- | --- | --- | --- | --- |
| 1 | Driftwood Rowboat | Free | 23 | default; calm-water |
| 2 | Cedar Skiff | 180c + 4 Cedar Timber (`mat_wood`) | 31 | |
| 3 | Tideglass Sailboat | 520c + 3 Heartwood Plank (`mat_hardwood`) + 2 Pine Resin (`mat_resin`) | 40 | storm-capable |

Hull size 5.2×1.2×9.5, seat offset (0,0.92,1.2), `VehicleSeat` named `DriverSeat`, spawn `(-26,0,-236)` yaw 0, unoccupied despawn 60s, fish speed threshold 3.0 / cancel 4.0 studs/s, near-limit distance 28, outer fog distance 38, walker check 0.25s, sync 0.25s, bob amplitude 0.09 (storm 0.24), storm/rain speed penalty 0.82/0.9.

**BoatService:** actions in `handleBoatRequest`, one boat per player in `Workspace.SaltpineBoats` (`OwnerUserId` attribute), proximity check at dock, `buildBoatModel` (hull/trim/deck/bow wedge/stern/oars or mast-sail-boom, seat, seat base/back, lantern post/glass/cap + PointLight), `spawnBoatFor` sets attachments `LinearVelocity` (velocity mode Vector, world) + `AlignOrientation` + `hull:SetNetworkOwner(player)`, `seatPlayer` tries `Seat:Sit(humanoid)` then fallback `humanoid.Sit`, physics loop updates throttle/steer (with WASD fallback from `Humanoid.MoveDirection`), speed clamp, bounds, bob/weather, wall/clamp; `walkerTick` every 0.25s: exempts own boat occupant or `isOnWalkableDeck`, else `OceanConfig.walkerOvershoot` → `nudgeWalkerBack` (snap if >1.2 overshoot; sub-stud nudge near line; damp velocity; one toast serial per episode; first-time `triggerIdea`); `boundsTick` 4Hz clamps hull and sets `NearLimit` only when outer 3 edges within distance; hotspots spawn/prune every 5s loop; collectibles spawn/prune at 0.25s loop with ProximityPrompt award & inventory/coins; sync 4Hz; cleanup on death/leave/travel/visit; lamp register/unregister.

**BoatController:** own `SaltpineOceanUI` (DisplayOrder 19 HUD pieces: boat pill, shallows hint pill, pushback toast, 4 edge vignette strips, idea banner + dock arrow + local gold beam `SaltpineOceanLocal/DockGuideBeam`, outer fog warning, boarding tutorial card at safe-area y190) + `SaltpineOceanPanelUI` (DisplayOrder 30 Boat Deck panel 560×560 with backdrop, Boat Rentals/Sea Chart tabs, tier cards, buy buttons, chart region cards, summon/dock button, responsive UIScale). C key/dock prompt opens panel, C/Esc/backdrop closes, C while seated sends Dock. State synced by `BoatStateSync`.

**ShoreWavesController:** collects `CoastalShore` direct parts (`ShoreFoam`, `ShoreFoamInset`, `ShoreWave`, `SeaRipple`) and `CoastalShore/Water/SeaWater_*` once; hotspot-only refresh; update water tide/swell + transparency, foam wash, breakers travel/rise/scale/fade, ripples; rain pocks; ambient bobbing floats/buoys, night plankton/reef glow, rotating lighthouse beam at night, kelp sway (bottom pivot), gull/dolphin/whale/turtle/hotspot animations. `OceanWavesEnabled` setting disables animated layers and settles water. Safe `WaterSplash` sound cue on dolphin leap.

**Fishing regions & fish (`FishingConfig`):** 14 fish: `fish_tide_minnow` Silver Tide Minnow (C,18), `fish_kelp_perch` Kelp Forest Perch (U,38), `fish_reef_snapper` Azure Reef Snapper (R,85), `fish_lantern_koi` Golden Lantern Koi (M,210), `fish_sandbar_goby` Sandbar Goby (C,22), `fish_opal_sardine` Opal Sardine (C,26), `fish_reef_clownfish` Coral Clownfish (U,46), `fish_coral_pipefish` Coral Pipefish (U,54), `fish_kelp_seahorse` Kelp Seahorse (U,62), `fish_twilight_mackerel` Twilight Mackerel (U,58), `fish_moonlit_halibut` Moonlit Halibut (R,132), `fish_angler_lanternfish` Angler Lanternfish (R,148), `fish_tideglass_marlin` Tideglass Marlin (M,246), `fish_abyssal_gulper` Abyssal Gulper (M,285). `RegionPools` maps each region to subset; `rollFish(luck, region)` uses rarity weights 55/28/13/4 (Common/Uncommon/Rare/Mythic) with luck adjustment. `FishingService` raycasts down to `FishingZone` in `FishingBounds`, derives region from hit, excludes boats/collectibles/hotspots; boat casts require speed < `FishingConfig.BoatCastSpeed` (3.0), cancel > `BoatCancelSpeed` (4.0), boat gone cancels; hotspot 1.3x luck; `FishingController` mirrors speed gate and modal/OceanPanel guards; bobber/line local visuals + timing bar.

### 7.4 Ferryman (`MerchantConfig`, `MerchantService`, `UIController` merchant panel)

- Boat position `(13, 0.4, -194)`, NPC `(3.2, 3.3, -193)`, prompt radius 18 (validation uses radius+6 = 24). Sign at `(3.0, 1.3, -186)` board center `+8.2`, "FERRYMAN / TRADING AT THE PIER END"; prompt `TradeWithFerryman`.
- Minute roulette: `RouletteIntervalSeconds = 60`, `RouletteChancePerMinute = 0.25`, `InitialDelaySeconds = 60`; `runRoulette` spins while away, pauses while docked (`dockEndsAtClock`), departs after tier duration, then next loop rolls again. `Toasts`: arrival uses tier message; departure says roulette resumes each minute.
- Visit tier roll weights: Mythic 20% (5m, 1.8-2.25x), Rare 35% (7.5m, 1.6-2.0x), Uncommon 45% (10m, 1.4-1.8x); `pickVisitTier()` weighted. `rollFeatured(tier)` picks 1 crop + 1 fish + 1 forage/rare find (non-MerchantOnly pools) with multiplier rounded 2dp; `rollRare(tier)` takes tier `RareItems` from `RarePool`: `seed_moon_orchid` stock 5 price 120 (Rare), `furn_wind_chime` stock 1 price 140 (Uncommon), `furn_koi_pond` stock 1 price 260 (Mythic).
- Purchases tracked per player per visit (`PurchaseRecord {Visit, Items}`) so rejoining cannot reset stock limits; `MerchantBuy` validates docked, near, stock remaining, 75-coin reserve (`EconomyConfig.MinimumCoins`), satchel capacity; delivers then charges with rollback. `MerchantSell/SellAll` validate docked, near, locked/protected materials; `MerchantSellAll` respects `ProtectUpgradeMaterials` and `isUpgradeMaterial`.
- Client modal: subtitle `Departing in Xm · <VisitLabel>` (or away text mentioning minute roulette), tabs High Demand / Rare Goods, featured rows with base price/multiplier/sell 1, rare rows with description/price/stock/rarity pill/buy button, sell-all featured button. Docked HUD pill shows countdown + `[Go]` (teleports to "ferry"). Docked HUD pill lives in `SaltpineCoveUI` (safe-area) and was moved below Ferryman card layering fixes.
- Future special stock (seeds/finds/furniture/tools) is in `docs/FERRYMAN_SPECIAL_STOCK_CONCEPTS.md` — **not implemented**.

### 7.5 Heartwood Forest (`ForestConfig`, `ForestService`, `ForestSafetyService`, `ForestLightingController`, `TreeModels`)

- Forest center `(0,500)`, region radius 170, deep radius 68, arrival `(0,3.2,500)`, warning 60s, rescue cooldown 8s. Travel destination `forest` at `(57,0,537)` yaw 238°, Heartwood Grove at `(70,545)`.
- `ForestService`: ~410 mixed trees, 105 choppable (`Choppable` + prompt) and 60 wild material caches in `Workspace.SaltpineForest`; skips clearings (arrival radius 24, grove 26), straight arrival→grove path (trees keep 6 studs clear), exclusions, slope > 32, elevation limits; deterministic seed. Every non-bush tree is choppable once axe tier matches; `RequiredHits` from species/scale/chop power; `Hits` server state + floating `ChopProgress` BillboardGui; 6s inactivity reset; locked trees fire `TreeLocked` and client shows lock badge + notice. Rewards: Cedar Timber (`mat_wood`) guaranteed + chance Heartwood Plank/Fiber/Resin, Ironwood Core (`mat_ironwood`) from large/refined trees; caches give random materials with respawns 26-45s; one-time Grove discovery gives `rare_heartwood_bloom` + starter bundle 4 Heartwood Plank + 2 Pine Resin.
- `ForestSafetyService` + `ForestLightingController`: lantern toggle `F`/`L`/HUD button; `LanternOn` attribute; `ForestState` countdown/status payload; when night/Mist/Rain/Storm inside forest (or deep) grants 60s grace if unlit; unlit deep forest at zero triggers "Lost in Heartwood Forest" rescue: anchors briefly, teleports to `ForestConfig.Arrival`, fires `ForestRescue`; lit lantern prevents rescue and shows local glow; HUD card at safe y132 (DisplayOrder 19), Lost/Restored overlay DisplayOrder 110.

### 7.6 Farming / economy / tools / land / shelter / crafting

- **Crops (5):** Coastal Turnip (30s, seed 10, sell 18), Mountain Mint (60s, 25, 46), Sea Lavender (120s, 55, 110), Golden Tea Leaf (240s, 120, 260), Moonlit Orchid (300s, 120, 280, Ferryman-only). Mutations rolled at planting (per-crop MutationChance), `crop_*_mutated` sells at MutationMultiplier (2.5x by default). Growth: timestamps offline-safe; watering accelerates remaining growth; `WaterMultiplier` from tool tier (1.5x/2.0x/2.5x) stored on plot; `FarmingService` raycaster/ground plots; 6 starter plots at x ±12, z -12/0/12; expansion plots registered via `LandConfig.plotPositions`.
- **Economy (`EconomyService`):** starting Coins 100, 75-coin minimum reserve for non-seed purchases; crops/forage/fish/rare finds/furniture prices; Seed Shop (all non-MerchantOnly seeds), Selling Stand with per-row lock buttons, Sell 1, quantity, Sell All + protection; crafting at Carpentry (`CraftCost` atomic coin+materials with rollback); `isUpgradeMaterial` dynamically derived from Tools tier > 1 materials, Land zone materials, Shelter upgrade materials (and CraftCost mats); world feedback `CoinClink`; `LockedItems` persisted.
- **Inventory:** counts by item id; `add/remove/count/has/sync`; no negative/NaN counts; inventory preserved on schema migration.
- **Tools (`ToolsConfig`, 4 lines × 3 tiers):**
  - WateringCan: Tin (1.5x, radius 0), Copper (180c + 3 driftwood, 2.0x), Artisan Brass (500c + 2 quartz crystal, 2.5x, radius 13 AoE ring).
  - FishingRod: Bamboo (1.0x), Cedar Fly (200c + 3 sea glass, 1.35x), Tideweaver (550c + 2 amber pearl, 1.8x).
  - ForageBasket: Woven Reed (1.0x), Cedar Pack (160c + 3 pine cone, 1.3x), Summit Explorer (480c + 2 ginseng, 1.75x).
  - Axe: Woodcutter's (starter), Reforged Ironwood (350c + 6 Heartwood Plank + 4 Pine Resin + 3 River Stone), Runewood Feller (900c + 4 Ironwood Core + 10 Heartwood Plank + 6 Pine Resin).
  - ToolService handles workshop bench upgrades; `GetChopStats` / `EquipService` apply tiers; `tool_lantern` is granted to all profiles, toggled F.
- **Materials (6):** `mat_wood` Cedar Timber, `mat_hardwood` Heartwood Plank, `mat_fiber` Forest Fiber, `mat_resin` Pine Resin, `mat_stone` River Stone, `mat_ironwood` Ironwood Core.
- **Furniture (12):** Cozy Campfire (2x2, 60c, 15 comfort, fire light 5.0/24), Warm Paper Lantern (1x1, 35c, 8, light 3.6/18), Cedar Lounge Chair (1x1, 45c, 10, seat), Low Tea Table (2x1, 55c, 10), Woven Floor Rug (2x2, 40c, 12), Herb Drying Rack (2x1, 75c, 14), Bamboo Wind Chime (1x1, 140c, 18, Ferryman-only), Miniature Koi Pond (2x2, 260c, 28, Ferryman-only), Pine Bed (2x3, 45c, 22, craftable: 8 wood/2 hardwood/6 fiber), Pantry Cupboard (2x1, 30c, 12, craftable), Framed Cove Painting (1x1, 20c, 8, craftable), Pine Dining Table (3x2, 40c, 20, craftable). `FurnitureConfig` includes `CraftCost`; `FurnitureModels` shared geometry.
- **Shelter (`ShelterConfig`/`ShelterBuilder`/`ShelterService`):** Canvas Camp Tent (16x16, 12 cap), Pine Mountain Cabin (24x24, 28 cap, 250c), Sea-View Coastal Cottage (28x28, 48 cap, 750c); grids 3-stud cells; placement/remove/move/upgrade server-validated; yard + interior surfaces (`BuildInteriorFloor`, `ShelterState.Interior*`); shelter scale 2.05x for doorway clearance; per-player zones in `Workspace.ShelterZone/Shelter_<UserId>`; visitor/owner guards; `getState`, `getTravelPoint`, `getVisitCFrame`; shelter pads include lanterns and interior hanging lantern registered with EnvironmentService.
- **Land (`LandConfig`/`LandService`):** Cliffside Terrace (+6 plots, 300c + 4 driftwood, `(52,6.1,-78)`, 1.0x), Coastal Orchard (+8 plots, 650c + 3 moon shell, `(-56,1.8,-86)`, 1.15x growth). Deed signs with prompts open Land panel; fences rope-only and hidden when claimed; plots persist with `plot_<zoneId>_<index>` ids; expansion restoration hook re-runs after LandService spawns plots.
- **Onboarding:** 5 steps: `first_sprouts` (+25), `market_visit` (+30), `make_it_home` (+40), `explore_the_cove` (+40), `find_serenity` (+65). Server marks steps; claim only when done/unclaimed; persisted `Steps/Claimed/Dismissed`; UI in Phone Achievements app.

### 7.7 Atmosphere / serenity / social / transport / travel

- **Atmosphere:** 24-minute day (`DayLengthSeconds=1440`, start clock 8), five presets (Dawn/Morning/Noon/Golden Hour/Night), six weather presets (Clear, Cloudy "Drifting Clouds", Windy "Breezy Coast", Mist "Sea Mist", Rain "Soft Rain", Storm "Coastal Storm"); server owns clock/weather/state sync, client applies lighting/fog/clouds/rain/wind/lightning/thunder and `boatEdgeFog` lerp; rain auto-waters plots every 6s; lamps on when night OR rain/storm; Cloudy/Windy localized over mountain/forest + wind gusts/leaf drift; `OceanWavesEnabled` setting; GraphicsQuality Lite halves rain/mist rates. `AtmosphereService.init` must not overwrite client lighting (client owns blends).
- **Serenity:** rest near own shelter 6s; charge rate 4.5/s + 0.07*comfort (cap 220); decay 2.2/s after 8s grace; tiers Calm (charge 25, comfort 0), Cozy (55, 40), Serene (85, 80) with growth/luck/double-drop buffs applied server-side.
- **Social:** privacy Everyone/Friends/Nobody, visits (host/guest teleport, HUD attributes, guestbook prompt naming host + owner attributes), guestbook 50-entry cap with text filtering, block list; host leave/disconnect clears guest's visiting state, cancels fishing/boat, teleports home, exits Build Mode, closes Social modal, clears guestbook draft; guest cannot edit host's shelter.
- **Transport (Cove Bike):** spawned by farm at `(32, 26)` (yaw -32°), server-only no persistence, scaled 1.35x, prompt `RideBike`; mount welds rider to bike root with `BikeMountWeld` and walk speed 26/jump 58/jump height 8.6; `ParkBike` remote + E after 1.5s arm delay; death/respawn/leave resets and returns bike home; client `BikeRideController` plays R6/R15 pedaling pose (seated hips/knees/arms/torso lean) and spins wheels/crank; bike parts non-colliding; prompt hidden while riding.
- **Travel:** destinations in `TravelConfig`: farm `(0,0,20)`, homestead (resolved to player lot, approach 16 studs outside gate, facing gate), market `(0,0,150)`, mountain `(-70,0,20)`, coast `(0,0,-160)`, ferry `(0,0,-188)`, forest `(57,0,537)` yaw 238°; `"shelter"` aliases `"homestead"`; 3s cooldown; server-owned arrival + yaw; `TravelTransition` fade (`Out`/`In`, TravelTransitionController DisplayOrder 120) with 0.20s delayed pivot, jump/respawn fallback animation, token cancellation; `TravelCameraController` aligns camera; travel clears active fishing/boat; Ferryman docked pill click sends `TeleportRequest "ferry"`.
- **Pets?** none. **Weather/lamp registry:** `EnvironmentService.registerLamp(glass, light)` / `registerNightLamp` alias / `unregisterLamp`; night/rain toggles cores & lights; forest HUD/boat lantern/etc register.

### 7.8 UI systems (`UIController` + Prompt/Fishing/Boat/Forest controllers)

- **Main `SaltpineCoveUI`** DisplayOrder 20, safe-area `IgnoreGuiInset=false`. HUD: weather chip top-left (22,20 188x62), FerryPill top-left (22,90 200x34, visible while `Docked`; label `Ferryman Docked · mm:ss [Go]`), CoinHud top-right (anchor 1,0 offset -22,20 176x60), ComfortHud (-22,88 176x40), SerenityHud (-22,136 176x58), MENU (-22,202 176x38), Guide `?` (-242,202 38x38), TRAVEL [T] (-22,246 176x32), Satchel bottom-center 160 high, Build bar 172 high, toasts (dynamic y), NowPlaying chip bottom-right (shrinks/hides when bottom bar leaves <150px). Responsive panels `ResponsiveScale` computed from viewport minus `GuiService:GetGuiInset().Y`.
- **Satchel / hotbar:** filter pills ALL/SEEDS/CROPS/MATS/FINDS/TOOLS, horizontal ScrollingFrame capped to viewport-64, slots 70x82 with item pictograms/amount/category/keys 1-9, continuous planting selection, hotkeys 1-9, selected label.
- **Phone menu:** MENU toggles centered 440x600 `PhonePanel`; 11 apps: Build, Journal, Travel, Workshop, Social, Land Deeds, Achievements, Settings, Camera, Boat & Chart, Controls & Guide. `PhoneFx` open: centered hamburger icon pop (0.24s) → fade (0.16s) → panel slides down from y -0.72 to 0.5 (0.46s Quint Out + scale 0.94→1 Back/Quint), backdrop fade. Close: collapse panel to icon → fade to black curtain → slide curtain off bottom (~0.8s), backdrop input off; tokens cancel stale tweens. Build/Camera app closes Phone then toggles; `instantActionGuardUntil` 0.25s blocks BuildController world tap from reusing same touch.
- **Modals** (in `SaltpineModalUI` DisplayOrder 76): makePanel 520x560 with responsive scale, phone 440x600; open/close scale+position tween; backdrop 0.45→0.22 transparency; `animatePanelOut` 0.18s; `PhoneFx`; all panels managed by `UIController.openPanel/closePanel`; `onModalChanged(listener)` callbacks.
- **Journal:** tabs Mountain/Coast/Fish, cards with rarity pill/sell/count, completion text dynamic `{discovered}/{ItemsConfig.getAllJournalItems()}`; discovery banner top center ZIndex 70.
- **Prompt UI (`PromptUiController`):** ScreenGui `SaltpinePromptUi` DisplayOrder 75, IgnoreGuiInset=true; registers all Workspace ProximityPrompts via GetDescendants/DescendantAdded; custom circular medallion (160x132 root, halo 88px gold/coral pulse, button 66px cream, icon 38px `SAGE_DARK` glyphs, key badge, action label, lock badge 22px coral `!` top-right); finds up to 3 nearest within `MaxActivationDistance`; logs -> entries every 0.1s wrapped in pcall; `updatePromptPositions` every RenderStepped eases projected screen pos with clamp (96 top, bottomReserve viewport.Y*0.3 clamp 220..340, 88 sides, min half-viewport guard); hides all entries + lock notice immediately on `onModalChanged(true)`, `OceanPanelOpen` true, or every frame while suppressed; E/Gamepad X triggers nearest (guarded against modal/bike). `LockedTreeNotice`: `CanvasGroup` 416x68 top y88, coral padlock icon + cream title "Upgrade your axe - this tree needs Axe Tier N" + sub "Open MENU > Workshop and reforge a stronger axe at the bench."; persistent while near locked tree; hide idempotent (`lockNoticeHiding`), clears `lockNoticeShownFor` on suppression so it re-shows after modal closes; parented inside PromptLayer.
- **Fishing UI:** screenGui `SaltpineFishingUI` DisplayOrder 18, `IgnoreGuiInset=false`: cast prompt TextButton bottom center `-188` 270x42 (visible when canCast), timing panel `-368` 410x116 with title "Something is biting... (Rarity)", bar 370x22, sweet spot frame, marker frame; reel button; bobber/line/ripple cloned from `SaltpineFishingLocal`; sets `player` attribute `FishingTimingVisible` so `UIController` moves toasts above timing panel; E/click/Space handling; cancels on modal/build/OceanPanel/distance/character removal; hasVisiblePrompt prevents E cast while prompt medallions exist; `isGuiButtonAt` uses `GuiService:GetGuiInset` coordinate adjustment.
- **Boat UI (`SaltpineOceanUI` DisplayOrder 19 + `SaltpineOceanPanelUI` DisplayOrder 30):** HUD boat button (`BOAT [C]` / `DOCK [C]` when seated) at x16 y bottom-194 (82x30 at width<560), shallows hint pill bottom-250 (<900 width) else -232, pushback toast bottom-320 (<900) else -304, edge vignette strips, idea banner at top y82 with dock arrow, fog warning y116, tutorial card 280x168 at safe x22/y190; panel 560x560 in `SaltpineOceanPanelUI` with backdrop (click closes), `OceanPanelOpen` attribute, Esc closes, tabs Boat/Sea Chart, responsive UIScale from safe viewport, button text Summon/Return/Dock, tier cards, region chart.
- **Forest HUD (`ForestLightingController`):** `SaltpineForestHud` DisplayOrder 19 safe-area (`IgnoreGuiInset=false`), card at (22,132) 248x58, shows lantern status/countdown/toggle; anti-rescue overlay `SaltpineForestOverlay` DisplayOrder 110 dark "+ Lost in Heartwood Forest" with Restored overlay.
- **Travel transition:** `SaltpineTravelTransition` DisplayOrder 120, deep pine fade, destination label, ring accent; listens `TravelTransition` and detects >35-stud jumps/respawns with 0.32s reveal fallback.
- **Prompt/modals overlap history:** all fixed in `3eb42da` — see section 4.

### 7.9 Audio / feedback / SFX

- `SoundController`: creates `SaltpineMusic`, `SaltpineAmbience`, `SaltpineSFX` SoundGroups; `SoundConfig` 17 cues (`UiClick`, `UiOpen`, `UiClose`, `Plant`, `Water`, `Harvest`, `Coin`, `FishCast`, `FishBite`, `FishCatch`, `Chop`, `Forage`, `ErrorSoft`, `DiscoveryChime`, `SerenityActivated`, `BikeBell`, `WaterSplash` etc.; uses safe built-in `rbxasset://sounds/...` IDs); pooled 2D playback with `PitchRange`; music ducking 35% for 2.2s on `DiscoveryChime`/`SerenityActivated` restoring live music volume; missing IDs no-op silently.
- Staged SFXMint assets in `src/assets/Sounds`: `chop-branch-axe-02.wav`, `bike-bell-01.wav`, `soft-add-item-pop-67.wav` + manifest/README; not wired because Roblox can't read repo files — upload to Creator Hub and put returned `rbxassetid://` in `SoundConfig.luau`.
- `FeedbackController`: listens `WorldFeedback`, pooled 3D popups max 12 (drift 2.2 studs over 1.1s, recycle oldest), micro particle bursts per kind; High-only 0.25s Back.Out pop-in for new furniture/mature crops and gentle breeze sway on up to ~24-30 nearby crops/wildflowers; Lite skips pop-ins/sway, halves rain/mist particle rates, restores scales.

### 7.10 Data / config files worth knowing

- `ItemsConfig` synthesizes all item defs from `CropsConfig` (seeds+crops+mutated), `ToolsConfig` tiers, `MaterialConfig`, `ExplorationConfig.Items`, `FishingConfig.Fish`, `FurnitureConfig.All`, plus `tool_lantern` and `tool_forage_basket_reed`. `MerchantOnly` flags inherited (Moonlit Orchid seed/crop, Wind Chime, Koi Pond); `ToolsConfig` etc. give `ToolKind`.
- `ExplorationConfig.Items`: Mountain `forage_pine_cone` Common 12, `forage_chanterelle` Uncommon 28, `forage_ginseng` Rare 65, `rare_heartwood_bloom` Mythic 250 (not forageable), `rare_quartz_crystal` Mythic 160; Coast `forage_driftwood` Common 14, `forage_sea_glass` Uncommon 32, `forage_moon_shell` Rare 70, `rare_amber_pearl` Mythic 175. Rarity weights 55/28/13/4 with colors/order.
- `FishingConfig.RegionPools`: check file when tuning; region roll derives from raycast hit.
- `FurnitureModels`, `TreeModels`, `VendorModels` are shared visual generators; trees have trunks colliding, leaves/bushes/flowers non-colliding.

---

## 8. Historical bug-fix log

### Earlier phases (condensed, still valid)

- Farm plots sinking/z-fighting → raised timber planters + ground raycast; crop leaves invisible → SpecialMesh; coin HUD formatting; floating stand signs → fixed-size SurfaceGui timber boards; vendor names/fallback; growth timer rounding; mature crop highlight; hotbar seed/crop icons; number-key selection; holdable item Tools; sell quantity/sell-all; mobile tap-through UI; tent front panel; carpentry stand facing/vendor Bram; grass build pads.
- Phase 3-5 fixes: doorway-safe shelter scale, solid shelter walls with open doorway, panoramic window/door collision fix, coin reserve, mutations, market plaza layout, stair/pathway geometry, signposts outside expansion fences, deed checks at sign position, brass can radius, rain keeps can tier, serenity refreshes MatureAt, fishing latency/pointer casts, accurate block list/privacy end-visit, responsive UI scaling, touch/gamepad build controls, stable Ferryman countdown, rare-row overlap, readable weather labels, wrapped toasts, lighting/fog compatibility, rain under roofs, lamp chains, gables, palm trunks, canopies, held-tool grips, grounded expansion platforms, removed Terrain:Clear/duplicate zones.
- Third bug report (`413f7b4`): NaN/Infinity guards, DataService session lock/retry fixes, spaced shelter rows, ground raycast filtering, touchable seats, expanded beach/terrain/night lighting groundwork, social privacy/guestbook fixes, responsive/mobile UI fixes.
- Phase 6: held-harvest near head → invisible Tool + hip-welded `HeldHarvestCosmetic` Model with cleanup; thin snapshot after v7 → LockedItems/Onboarding in defaults/apply + mixed SettingsController; EconomyService↔OnboardingService require cycle → injected economy + fallback; duplicate `local Utils` in ShelterService removed; guestbook prompt names host + owner attrs; host-leave stale visiting state fixed with deferred syncs + client modal/build teardown; dark shelter interiors → interior lanterns + brighter Night preset + extra lamps; rough terrain transitions smoothed (mean step 2.43→1.40, p90 8.43→4.36); expanded beach/west notch; replaced overlapping terrain layers with single non-overlapping tiled heightfield; split Farm/Homestead travel; added full-screen travel fade + jump/respawn fallback; raised/reoriented/double-sided all signboards/gates/deeds; brightened bought campfires/paper lanterns; Phone menu/motion/Achievements app; Build app input guard; custom prompt UI; forest lantern safety; Cloudy/Windy weather; axe tiers and every-tree choppability + lock notice; TreeModels foliage non-collision; bike prompt/pose/scale/non-colliding fixes; Furniture crafting atomic + rollback; indoor build mode; Cove Bike; material/mutations; etc.

### Ocean / shoreline / UI / mountain / ferryman fixes (details in section 4)

- `17f0744`: BoatRequest missing from EVENTS (server bootstrap abort → hotbar empty, no limits/boats), getRemote guard, BoatRequest budget; wading pushback outrun by bike; deck raycast shadowing (Include filter + HutFloor tag); ropes/finger/cleats/foam/tide/kelp/whale/lighthouse/island rocks/coral tips; prompt glyph contrast/lock badge/lock notice wrap; tutorial y; boat button lift; coast_5 move; wading X clamp.
- `101f490`: ShoreWaves re-anchor drift (static collect once, hotspot-only refresh, ring base sizes); kelp phase/leaf/bottom-pivot sway; Boat panel DisplayOrder 30 + OceanPanelOpen + Esc + guards + radius 16 + prompt anchor; pier deck butt/gangway slope/horizon side seabed/sandbars/umbrella/island+lighthouse rock heights/shipwreck keel+mast+sail+spar/channel flags; foam above wet sand; boundsTick fog only outer 3 edges; walker X clamp + coast_5.
- `3eb42da`: modal ScreenGui 76; onModalChanged immediate prompt hide; per-frame prompt hide + refresh pcall; LockedTreeNotice inside PromptLayer + idempotent hide; Boat HUD split 19/panel 30 backdrop+responsive scale; Forest card safe-area 19; toast sync positions/timing panel reposition/cast prompt raise/fishing OceanPanel guard; now-playing hide; responsive scale uses top inset.
- `c808938`: HorizonSeabed no longer inland (moved behind horizon + side slabs), SeaRipple/ShoreWave thin low, Quartz Rz 58 + sea guard hides south mountain blocks.
- `cbbda9a`: mountain remodel details in section 4 (lower wider peaks, 5.7-6.9 tiers, rounded crowns, grass 85%, skirts/meadows/scree, cliff accents, short bridges, packed sand trails, 5-ledge waterfall, 228 trees, validation).
- `20a0a2d`: Ferryman minute roulette + 25%/min, paused while docked, 5/7.5/10-min tiers with 20/35/45% weights and per-tier multipliers/rare stock, labels/rarity UI, concepts doc.

### Open / pending risks

1. Held-harvest hip cosmetic placement needs Studio eyeball across avatar sizes; offset may need tweak.
2. Two-player live-server verification still pending.
3. Ferryman special stock concepts are only a proposal (`docs/FERRYMAN_SPECIAL_STOCK_CONCEPTS.md`) — no items/recipes added.
4. Figma decal/decoration kit is vector reference only — not uploaded/wired into world/signs; signs still procedural SurfaceGui boards.
5. Staged SFXMint WAVs need Creator Hub upload + SoundConfig IDs; otherwise built-in cues used.
6. `docs/world-map-data.js` predates ocean rework/mountain remap; refresh with `node scripts/build-world-map.mjs` before relying on the poster.
7. Interactive Studio QA pending for: ocean visual/layout (pier/T-head/gangway/slip, lighthouse/islands/wreck/reef/kelp/ambient), mountain look on trailhead/summit, shore foam/ripples/ebbs, boat summon/drive/dock loop, wall/deck pushback, UI layering on small/touch screens, forest lantern/weather/lighting, Phone motion, Build app, interiors/night lamps, terrain/mountain boundary blend.
8. Existing note: interior PointLight range 22-24 with shadows off may spill slightly through walls; watch with ScaleTo(2.05) and Studio PointLight range scaling behavior.
9. Ferryman tier weights/timing and future special stock are design-review items.

---

## 9. Controls

| Action | Input |
| --- | --- |
| Move / look | WASD / mouse |
| Jump | Space |
| Tend plot / forage node / stands / Lighthouse area prompts | E near target (custom circular prompt UI) |
| Cast / reel fishing | E or click near water / from a still boat; Space/click timing bar |
| Boat dock / summon / dock boat / close boat panel | C, BOAT/DOCK HUD pill, BOAT DOCK prompt, Phone Boat & Chart app; Esc closes boat panel |
| Lantern toggle | F or HUD button |
| Select hotbar item | click, 1-9, satchel filter pills |
| Open Phone menu | MENU button |
| Journal / Travel / Social / Workshop / First person / Mute | J / T / V / U / P / M (or Phone apps) |
| Controls & Guide | H, ? button, or Phone Guide app |
| Toggle Build Mode | B, Phone Build app, or DONE [B] in build bar |
| Place furniture | left-click / tap |
| Rotate ghost | R, ROTATE button, gamepad R1 |
| Move mode | G, MOVE button, gamepad move binding |
| Pickup mode | X, PICK UP button, gamepad Y |
| Cancel move / exit Build Mode | Esc / B / right-click |
| Close modal / panel | X, Esc, click outside |
| Bike mount/park | E at bike / E while riding (after 1.5s arm delay) |
| Forest lantern | F / HUD card toggle |
| Guide close | H toggles; Esc/X/outside closes |

Proximity prompts map to gamepad X. Build bar shows touch controls on mobile; Guide switches to touch instructions when `TouchEnabled`.

---

## 10. Testing status, known risks, and pending verification

### Verified automatically (after latest commit)

- `luau-compile --null` on every `.luau` under `src`: 0 failures (catches >200 local register limits).
- `rojo sourcemap --output sourcemap.json`: succeeded.
- `luau-lsp analyze --platform roblox --definitions .tools/luau-lsp/globalTypes.d.luau --sourcemap sourcemap.json src`: exit 0, no findings.
- `rojo build default.project.json -o SaltpineCove.rbxlx`: succeeded.
- Deterministic mountain harness (mock Luau runtime): 0 validation warnings, 2244 parts, 85% grass, 45° non-accent steepest, 9-stud longest bridge, connectivity OK, 228 trees, 19 lamps.
- Ferryman `MerchantConfig`/`MerchantService` compile clean; no runtime simulation yet beyond compile/analyze.

### Needs interactive Studio verification (manual checklists)

- `docs/PHASE6_TESTING.md` — settings/admin, selling locks/protection, move mode, held harvest, Phone menu/motion, Build app, Achievements claims, sound/feel, etc.
- `docs/PHASE6_OCEAN_TESTING.md` — ocean/boats/fishing regions/shoreline wave checks.
- `docs/PHASE4_TESTING.md` — land/tools/Ferryman roulette and tiers.
- `docs/PHASE3_TESTING.md` — mountain/coast/forage/fishing/journal/fast travel (mountain/coast details updated for new range/ocean).
- Ocean audit items: pier/T-head/gangway/slip mating, lighthouse/island/wreck/reef/kelp/ambient visual review; boat summon/drive/dock loop, VehicleSeat seating fallback, hotspots/collectibles, lamp toggles at night.
- UI checks: prompts never draw over modals/boat panel; modals above all HUD; no overlap on 480x720, 700x500, 1005x682; toasts/timing/cast prompt/hint pill/boat button now-playing; Forest card vs Ferryman pill; Boat panel backdrop/Esc; Phone close curtain.
- Mountain checks: soft green silhouette from trailhead and summit, no sheer faces >15 outside accents, all tiers green, grass 60-75%+ (actual ~85%), short wide low bridges, trail drops ≤12 with rails, no deep canyons, terrain boundary no step >~6, waterfall cascade/pond/footbridge, 8 mountain forage nodes reachable, validation summary printed.
- Two-player live-server pass: visit/privacy/block, guestbook, host-leave/disconnect cleanup, Build Mode end, concurrent actions, independent persistence.
- Schema v7→v8 and malformed fields (Boat tier clamp, SailCoveIdeaSeen boolean).

### Known risks to watch

- Interior PointLight range/spill; `ScaleTo(2.05)` behavior.
- Held-harvest hip offset on tiny/tall/R15 avatars.
- Boat physics: `VehicleSeat` throttle/steer fallback via `Humanoid.MoveDirection`; `SetNetworkOwner(player)` + anchored/unanchored hull constraints under lag; dock/gangway collision; wading snapback threshold 1.2 might feel abrupt if WalkSpeed buffs exist.
- `ShoreWavesController` collects static ocean lists once; if a Studio hot-reload destroys/reparents `CoastalShore`, restart server rather than expecting live re-collect (hotspot-only refresh is intentional).
- Mountain sea guard uses simplified `x < -200 and z - half < -152`; if mountain bounds change, revisit guard and `TerrainBuilder` rim rect (`-432..-80,-182..198`).
- Ferryman timers use `os.clock()` for dock end and `os.time()` for `DepartAt`; client countdown uses epoch. Roulette RNG fixed seed `927451` (deterministic per server start); tier roll uses same RNG stream.
- `MerchantState`/`MerchantOffer` optional new fields (`DurationSeconds`, `VisitLabel`, `VisitRarity`, `Rarity`) are optional for compatibility; client falls back gracefully.
- Settings slider throttling; GraphicsQuality Lite is visual-only; onboarding claims server-validated; Build app 0.25s guard.
- World map data stale until regenerated; Figma decals not wired; SFX WAVs not uploaded.

---

## 11. Recommended next steps

1. Rebuild with `.\scripts\test-latest.ps1`, run Studio with output visible, and verify the new ocean/UI/mountain/Ferryman work against the checklists.
2. Specifically test Ferryman: wait 1-3 minutes for roulette hits, observe tiers (5/7.5/10m), counts, featured multipliers, rare pills, pause while docked, post-departure resume, buy limits across rejoin.
3. Eyeball ocean geometry and boats: pier/T-head/gangway/slip, dock sign/prompt anchor, mooring ropes/floats, lighthouse/rocks, islands/huts, shipwreck, reef/kelp, ramps/cliffs, waves/foam/tide/ripples; verify water no longer overlaps meadow/beach.
4. Walk the full mountain trail network: all 15 routes, connectivity, drops/rails, landings, bridges, waterfall ledges/pond/footbridge, forage nodes, lamps/cairns/benches, boundary blend, green coverage.
5. Run the two-player live-server pass and held-harvest avatar-scale check.
6. Review `docs/FERRYMAN_SPECIAL_STOCK_CONCEPTS.md` and decide which items to implement (and whether passives are wanted or pure collectibles first).
7. If desired, upload SFXMint WAVs and Figma decal PNGs to Creator Hub and wire `rbxassetid://` IDs/configs (not started).
8. Refresh `docs/world-map-data.js` for the new mountain/ocean layout via `node scripts/build-world-map.mjs` if publishing the map poster.
9. After any changes, rerun full compile/analyze/build, update relevant docs, commit only source/docs (never untracked local artifacts).

---

## 12. Important files and APIs

- **Server:** `DataService` (`getData`, `waitForData`, `onPlayerDataLoaded`, `forEachLoadedPlayer`, `saveNow`, `UpdateSetting`, schema v8), `InventoryService` (`add/remove/count/has/sync`), `EconomyService` (`spendCoins/addCoins/canSpend/getMinimumCoins/isItemLocked/isUpgradeMaterial/fireWorldFeedback`), `AdminService`, `OnboardingService` (`markStep/getState/sync/setEconomyService`), `FarmingService` (`registerExpansionPlot`, `getPlotsForPlayer`, `refreshPlotForOwner`), `EquipService`, `ShelterBuilder/Service` (`getState/getTravelPoint/getVisitCFrame`), `EnvironmentService` (`registerLamp`, `registerNightLamp` alias, `unregisterLamp`), `TerrainBuilder`, `ExplorationService` (prints zones ready), `MountainBuilder.build(parent)`, `OceanBuilder.build(parent, groundY)` + `setupCollisionGroups()`, `FishingService` (`cancelForPlayer`), `BoatService` (`isSeatedInBoat`, `getBoatSpeed`, `getState`, `clearForPlayer`, `clearHotspots`, `clearCollectibles`), `TravelService` (`clearForPlayer`), `MerchantService` (`sync`), `AtmosphereService` (`getWeather`), `ForestService`, `ForestSafetyService`, `SocialService`, `TransportService`, `SerenityService`, `LandService`, `ToolService`, `JournalService`.
- **Shared:** `Types.luau` (`PlayerData`, `ClientSnapshot`, `ItemDef`, `MerchantState`, `MerchantOffer`, `BoatState`, `BoatTier`, `OceanRegion`, `WeatherKind`, etc.), `Net.luau` (`Events`, `Functions`, `on`, `fireClient`, `fireServer`, `fireAll`, `handleFunction`, `invokeServer`), configs listed in section 2.
- **Client:** `UIController` (`openPanel`, `closePanel`, `isModalOpen`, `isBuildMode`, `setBuildToggleHandler`, `onModalChanged`, `setBoatPanelHandler`, `setBuildComfortPreview`, `setBuildMoveActive`, `getShelterState`, `getBuildSelectedItemId`, `getPlot`, `getToolTier`), `SettingsController` (`get/getBoolean/getNumber/getString/set/onChanged/apply`), `SoundController` (`start/play/getGroup`), `FeedbackController`, `BuildController`, `FishingController`, `ShoreWavesController`, `BoatController`, `PromptUiController` (`start`, `promptForButton`), `ForestLightingController`, `BikeRideController`, `TravelTransitionController`, `TravelCameraController`, `PerspectiveController`, `AtmosphereController` (`getState/getClock/setBoatEdgeFog`), `MusicController`, `InteractionController`.

---

## 13. Commit history and git hygiene

Current recent commits (newest first):

```text
20a0a2d Ferryman minute roulette and 5/7.5/10-minute rarity visit tiers
c808938 Fix shoreline horizon seabed overlap, calm wave strips, and clip mountain foothills from sea
3eb42da Fix UI layering: keep prompts, HUD, and panels from overlapping modals
cbbda9a Soften Saltpine mountain into mossy low-poly highlands
101f490 Harden ocean models, shore animation, boat panel, and wading bounds
17f0744 Fix ocean bootstrap: register BoatRequest, restore limits and shore visuals
2d48f98 Rework ocean: fix beach access, add boats, fishing regions, and sea life
04b6a3e Rebuild mountain cliff as connected blocky range with hiking trails
e15049d Clear mountain approach path and clamp prompt icons above HUD
5045832 Smooth prompt icons and refine blocky mountains with hiking trail and waterfall
65a4017 Land forest fast travel deep in Heartwood Grove
e170b10 Rebuild mountain cliffs with blocky chunks and a wrapping stepped trail
a8228b9 Show persistent axe upgrade prompt near locked trees
3a28ec7 Restyle forest lantern HUD as timer-style toggle card
2720f43 Anchor prompt icons to world prompts and make them bolder
f7e65dd Fix phone menu open and close animation sequencing
327c6ba Add axe upgrades, custom prompts, forest lantern rescue, and weather polish
8daf3c9 Animate phone menu open and close hand-off
4771961 Fix axe, chopping progress, bike riding, and item icons
fb74445 Fix UI module register overflow that hid the client interface
Earlier: see `git log --oneline` for full Phase 1-4 history (413f7b4, 7906dd8, etc.)
```

- Branch `main` is Saltpine Cove. Legacy Volleyball project lives on branch `legacy/volleyball-legends` / tag `legacy-volleyball-legends`.
- Commit only tracked source/docs changes. Never stage `SaltpineCove.rbxlx`, `sourcemap.json`, `analyze.log`, `.tools/`, `.obsidian/`, `BUG_REPORT.md`, PDFs, `SaltpineCone/`, `Skyline/` (local/unrequested).
- Untracked local files currently present: `BUG_REPORT.md`, `Saltpine-Cove-Bug-Report.pdf`, `SaltpineCove_Bug_Report_second.pdf`, `SaltpineCove_Bug_Report_third.pdf`, `SaltpineCone/`, `Skyline/`, `analyze.log` (leave them alone).

---

## 14. Final cautions

- Always run full parse (`luau-compile`) + `luau-lsp analyze` + `rojo build` after edits; `luau-analyze` alone does not catch the 200-local register limit.
- Never commit `opencode-trim` placeholders or leave them in `src/`.
- Keep the Admin passcode server-only (never in shared/client/docs/comments).
- Do not save a Studio Play session over `SaltpineCove.rbxlx` and assume it matches source; rebuild with `scripts/test-latest.ps1` or `rojo build`.
- Maintain bootstrap order constraints: `SettingsController`/`SoundController` before UI; `DataService` first; `EnvironmentService`/`ExplorationService` before consumers; `OnboardingService.setEconomyService` before claims; `Net.init` before events.
- Any new `Net.Events.*` entry must be added to BOTH `Net.EVENTS` (or `FUNCTIONS`) and referenced with a valid channel name; `getRemote` now fails loudly otherwise.
- New mountain geometry must stay in Block/WedgePart/CornerWedgePart, avoid the sea-guard/shoreline (`z < -152` near x<-200), and preserve trail corridor clearance via `segmentBlocked`.
- New UI layers above `SaltpineModalUI` (DisplayOrder 76) must be true full-screen overlays only (e.g. TravelTransition 120, Lost overlay 110); gameplay HUD/prompts must stay below 76 and hide while `UIController.isModalOpen()`.
- Keep `FerrymanSpecial` concepts unimplemented until reviewed; update `docs/FERRYMAN_SPECIAL_STOCK_CONCEPTS.md` if design changes.
- If adding new items/tools/seeds, update the relevant config (`ItemsConfig` synthesizes most) and consider Journal/satchel filters/sell/protect hooks, plus claim/onboarding/land/shelter material derivations.
