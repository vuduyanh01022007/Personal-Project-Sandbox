# Saltpine Cove - Development Workflow

A living view of how work moves through the project, where decisions come from, and what is still open. Use this note alongside the visual canvas [[Workflow.canvas]] and the vault [[Home]].

## Loop at a glance

```mermaid
flowchart LR
    A["1. Request<br/>player feedback / expansion brief"] --> B["2. Guardrails<br/>strict Luau, server authority, old saves"]
    B --> C["3. Server truth<br/>configs, services, save schema"]
    C --> D["4. Client presentation<br/>controllers, UI, feedback, animations"]
    D --> E["5. Automated checks<br/>full luau-compile, luau-lsp, rojo build"]
    E --> F{"6. Studio / live pass<br/>visual + functional"}
    F -- "bug or rough edge" --> G["7. Root-cause & fix<br/>log -> smallest safe change"]
    G --> C
    F -- "verified" --> H["8. Document & ship<br/>docs, map tracker, commit, push"]
    H --> A
```

> **Why the loop starts at the server:** economy, inventory, shelter state, tree progress, and bike mounting are all server-authoritative. The client only renders state and sends intent, so both players always agree on what happened.

## Decision chain (how a change is thought through)

```mermaid
flowchart TD
    Q["Observed symptom<br/>e.g. 'all UI disappeared'"] --> L["Read the real signal<br/>Studio log, compile error, video frame"]
    L --> R["Isolate root cause<br/>not the symptom's surface"]
    R --> S["Pick the smallest contract-safe fix<br/>keep exports, saves, authority"]
    S --> T["Implement server + client + docs together"]
    T --> V["Verify with full compile<br/>plus type analysis and build"]
    V --> W["Write it down<br/>README, handoff, PHASE6 checklist, map"]
    W --> P["Commit and push, then watch player feedback"]
```

### Recent chain-of-thought entries

| Date | Signal | Root cause | Decision | Result |
| --- | --- | --- | --- | --- |
| 2026-12-16 | Expansion UI never appeared | `UIController.luau` exceeded Luau's 200-local limit (`Out of local registers ... refreshOnboarding`) | Grouped palette and icon factories into tables; switched docs to full `luau-compile` | UI restored; 193 top-level locals |
| 2026-12-16 | Toast spam / "Unable to cast Font to int" | `TextService:GetTextSize` called with `(text, font, size)` instead of `(text, size, font)` in `boundedTextWidth` | Corrected argument order; kept marquee call unchanged | Toast and banner measurement works |
| 2026-12-16 | Axe held by the head, clipped blade | Old tool geometry was offset far above the tool origin and used a wedge that clipped | Rebuilt `buildAxe` around a centred haft with compact forged head/bit/edge | Clean hand-held silhouette |
| 2026-12-16 | Bike showed "E Ride Bike" while ridden, static pose, small frame | Server never disabled prompt on mount; no ride controller; model authored at 1x | Hid prompt while ridden, added `BikeRideController` R6/R15 pedaling pose + wheel/crank spin, added `ParkBike` remote, scaled bike 1.35x | Prompt hidden, bike animated and larger |
| 2026-12-16 | Chopping felled trees in one press | `handleChop` immediately consumed the tree and granted rewards | Server tracks `RequiredHits` (species/size scaled) and `Hits`; floating `ChopProgress` BillboardGui; 6 s inactivity resets progress | Multi-swing chopping with visible/decaying bar |
| 2026-12-16 | Satchel icons overlapped filter text; items still used letters | Filter pills used text button + overlapping glyph; item bubbles rendered `item.Icon` letters | Dedicated icon + label children per filter pill; procedural `IconKit` item pictograms dispatched by item id/category with shared fallback | Readable filters, visual item icons across satchel/shop/selling/crafting/journal |
| 2026-12-17 | Forest needs progression, safe exploration, and cleaner feel | Every tree was one-press/choppable-only-for-some, stock E prompts, leaves/bushes had collision, bike parts colliding, old mountain read as temple, weather never went dark enough for a lantern rule, rain too common | Added 3-tier Axe upgrades + lock badge/denial notice; Custom prompt icon controller; lantern + 60s warning + deep-forest lost/rescue; Cloudy/Windy local weather with lower rain weights; short blocky chunk mountain rebuild with horizontal hiking trail, waterfall, and smooth RenderStepped prompt icons; trunks collide/foliage non-collides; bike non-colliding + seated pose | Implemented with full compile/build/analyze + checklist section F2 (Studio pass pending) |
| 2026-12-16 | Need world visual detail beyond map poster | Figma reference only had the world poster | Generated decal & decoration kit via `scripts/build-figma-decals.mjs` (crest, awning, bunting, wayfinding boards, stamps, motifs) ready to import as Figma frames or Roblox decals | Editable vector source in `Figma/` plus rendered kit preview |
| 2026-12-17 | Menu open/close felt like a plain popup instead of a phone | Phone reused the generic scale/settle tween and close just shrank away | Added `PhoneFx`: centered hamburger icon beat -> fade -> panel slides down from top; close collapses to icon -> black curtain fade -> curtain slides off bottom. Added `PhoneTransitionLayer` in modal, token-guarded `task.delay` beats, and backdrop pass-through during close for instant apps | Distinct phone hand-off motion with safe rapid-toggle cancellation |

## Workstreams

| Workstream | Owner files | Status | Notes |
| --- | --- | --- | --- |
| World terrain, coast, mountains | `TerrainBuilder.luau`, `MountainBuilder.luau`, `OceanBuilder.luau`, `ExplorationService.luau` | Built, Studio pass pending | Border ring, six-peak connected range, ocean rework (walkable beach, boats, 4 fishing regions, 14 fish, lighthouse/reef/islands/hotspots/collectibles/ambient life) |
| Farming, economy, crafting | `FarmingService.luau`, `EconomyService.luau`, `FurnitureConfig.luau` | Built, Studio pass pending | Atomic craft rollback and Sell All protection |
| Heartwood Forest & chopping | `ForestService.luau`, `EquipService.luau` | Built, Studio pass pending | Multi-hit progress bar, 6 s reset, axe model refreshed |
| Cove Bike | `TransportService.luau`, `BikeRideController.luau` | Built, Studio pass pending | Scale 1.35x, hidden ride prompt, pedaling pose, wheel/crank spin |
| UI & item icons | `UIController.luau` | Built, Studio pass pending | Below the 200-local limit; pictograms for app/travel/satchel/journal and all items; Phone `PhoneFx` open/close hand-off |
| Figma decals & decorations | `scripts/build-figma-decals.mjs`, `Figma/` | Kit generated, Figma import pending | 9 standalone decals plus 1800x1200 presentation sheet |
| Obsidian workflow | `docs/Home.md`, `docs/Workflow.md`, `docs/Workflow.canvas`, `Obsidian/` | Live | MOC, visual canvas, progress checklists, handoff |
| World map | `docs/world-map-data.js`, `docs/world-map.html`, `docs/world-map.svg` | Live | Interactive viewer + static poster + tracker tab |
| SFXMint audio | `src/assets/Sounds/`, `SoundConfig.luau` | Staged | Three CC0 WAVs ready; upload to Creator Hub before wiring `rbxassetid://` IDs |
| Studio verification | `docs/PHASE6_TESTING.md` sections K/L, `docs/PHASE6_OCEAN_TESTING.md` | Pending | Manual visual/perf pass, ocean checklist, and two-player live-server pass |

## Progress tracker

- [x] Expansion code implemented and type/build clean
- [x] UI restored from register overflow
- [x] Full compile catches register-limit errors in verification pipeline
- [x] Axe model, multi-hit chopping progress bar, and reset behavior
- [x] Cove Bike hidden ride prompt, scale-up, riding pose, wheel/crank spin
- [x] Satchel filter layout and procedural item icons
- [x] Phone open/close hand-off animation (icon -> top slide, icon -> black -> bottom slide)
- [x] Axe upgrade tiers, every tree choppable with lock notice for over-tier trees
- [x] Custom icon prompt UI replacing all default Roblox prompts
- [x] Bike seated pose and non-colliding bike; trunk-only tree collision, foliage/bush/flower non-colliding
- [x] Cloudy/Windy weather, reduced rain chance, natural border-style mountain rebuild
- [x] Forest lantern + 60s weather warning + lost-in-forest dark screen rescue
- [x] Figma decal & decoration kit generated
- [ ] Manual Studio visual/functional pass (map Tracker tab + `PHASE6_TESTING.md` K/L + `PHASE6_OCEAN_TESTING.md`)
- [ ] Upload three WAVs to Creator Hub and wire SoundIds
- [ ] Two-player live-server pass

## Open questions / watch list

- Verify the 1.35x bike seats the rider's hips cleanly over the saddle across Roblox avatar body scales.
- Confirm the chopping progress bar clears the tree canopy and remains legible at 11-stud prompt range.
- Confirm all 33+ items resolve to a recognizable pictogram in the satchel, shop, selling stand, carpentry rows, and journal.
- Paste `Figma/saltpine-cove-decal-kit.svg` into Figma as an editable frame and rename the draft; export individual decals as PNGs only when Roblox image uploads are ready.
- Keep `.obsidian/` local; only notes and `Workflow.canvas` are committed.
