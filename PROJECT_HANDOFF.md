# Saltpine Cove — Project Handoff

**Repository:** Saltpine Cove  
**Remote:** `https://github.com/vuduyanh01022007/Personal-Project-Sandbox.git`  
**Branch:** `main`  
**Latest code commit:** `e05826f` post-Phase 6 polish pass on `main`; the **Expansion Pass** is implemented on top of it in the working tree (uncommitted at the time of writing).
**Clean test build:** `.\scripts\test-latest.ps1`, or `rojo build -o SaltpineCove.rbxlx`  
**Status:** Phases 1-6 plus the **Expansion Pass** (border mountain ring, six-peak connected mountain range, dense Heartwood Forest with axe chopping and caches, Heartwood Grove discovery, material-cost crafting with four new furniture pieces, indoor Build Mode, Cove Bike, ocean rework with walkable beach / boat rentals / four fishing regions with 14 fish / lighthouse, reef, islands, hotspots, collectibles, ambient life, admin material top-up, procedural pictogram/UI pass) are implemented; full `luau-compile`, `luau-lsp analyze`, and `rojo build` are clean. Remaining work is the interactive Studio visual/functional pass (`docs/PHASE6_TESTING.md`, `docs/PHASE6_OCEAN_TESTING.md`), two-player live-server pass, and audio asset upload/wiring.

---

## Expansion Pass (implemented, uncommitted)

### World & server

- **Border mountain ring** (`TerrainBuilder.luau`): 27 sample massifs on the west (x ~ -652), forest/south (z ~ 648), and east (x ~ 664, short west face) land edges only; raw heights 104-142, smoothed terrain tops ~95-130 studs. No peaks over the coast/ocean: heights fade to zero by z = -95. Single non-overlapping tiled heightfield preserved.
- **Soft low-poly highland range** (`MountainBuilder.luau`, remodeled): six deterministic peaks (Foothills Gateway -142,38/18 studs; Waterfall Shelf -196,112/40; Saltpine Summit -252,30/72; Mist Ridge -340,128/46; Saddle Knoll -362,18/40; Quartz Spire -328,-86/46) built only from Block/WedgePart/CornerWedgePart chunks. Terraces rise ~5.7-6.9 studs with ~8-15-stud insets; rounded summit crowns (4 overlapping blocks + 45? chamfer wedges), grass-covered chunky perimeter chunks, core blocks, grass caps, foothill skirts/ramps, meadow saddle hills, scree fields, limited stepped cliff accents (one per peak >=40 studs, 2-3 chunks, grass lip/skree), all-tier grass tones, moss/dry grass/flower patches. Trails: 15 routes (Approach, GatewaySpiral, GatewayArch ridge, WaterfallSpiral, WaterfallDescent, WaterfallBridge, SaltpineSpiral, SaltpineMistRidge, MistSpiral, MistSaddleRidge, SaddleSpiral, SaddleQuartzRidge, SaddleQuartzBridge, QuartzSpiral, SaltpineSaddleLoop) in packed-sand steps with <=1.2-stud rises, <=25? grades, ~25-stud landings, flat edge stones, low rope rails at drops, warm small cairns/benches, 19 lamps, summit markers, and a five-ledge (~1.8-stud drops) cascade into a shallow pond with stepping stones, grass banks, and a 10-stud low footbridge. Validation checks faces >55?, vertical runs >30, trail drops >12 without rails, bridge spans >14, grass coverage <60%, and prints the softened summary (6 peaks, 2244 parts, 85% grass, 45? steepest non-accent slope, 9-stud longest bridge, ~228 trees). Footprint exclusion is `x -432..-80, z -182..198` with a 70-stud TerrainBuilder rim blend; `ExplorationService.init()` calls `MountainBuilder.build()` and creates 8 mountain forage nodes from returned trail spots.
- **Hero forest** (`ForestService.luau`, new): folder `SaltpineForest` with ~410 mixed trees, 105 choppable (`Choppable` attribute + prompt) and 60 wild material caches, respawns (trees 28-50 s, caches 26-45 s), Heartwood Grove at (70, 545) and one-time `rare_heartwood_bloom` discovery + starter bundle (4 Heartwood Plank, 2 Pine Resin). Trees/caches skip clearings (arrival radius 24, grove radius 26), the straight arrival->grove sand path (trees keep 6 studs clear), district exclusions, slopes > 32 studs, and elevation limits. Deterministic seed, random spawn placement with spacing checks; per-player interaction cooldown (`beginInteract`).
- **Materials** (`MaterialConfig.luau`, new): `mat_wood` Cedar Timber, `mat_hardwood` Heartwood Plank, `mat_fiber` Forest Fiber, `mat_resin` Pine Resin, `mat_stone` River Stone - Category `Material`, non-sellable.
- **Woodcutter's Axe** (`ItemsConfig`, `EquipService`, `DataService`): standalone `tool_axe` (`ToolKind = "Axe"`), granted to new/default profiles and sanitized into older ones; chopping requires the axe selected and proximity <= 16 studs; yields Cedar Timber (scale-bonused) plus chance rolls for Heartwood Plank, Forest Fiber, Pine Resin, and River Stone.
- **Furniture crafting** (`FurnitureConfig`, `EconomyService`): every furniture def gains `CraftCost`; `BuyFurniture` validates coins (`Price`) + materials atomically, rolls back partial grants on failure. New items: Pine Bed 2x3, Pantry Cupboard 2x1, Framed Cove Painting 1x1, Pine Dining Table 3x2. Sell All protects `Material` items; `isUpgradeMaterial` also includes `CraftCost` mats.
- **Indoor building** (`ShelterBuilder`, `ShelterService`, `BuildController`, `GridMath`): interior floor marked `BuildInteriorFloor`; `ShelterState` exposes `InteriorMinX/MaxX/MinZ/MaxZ`, `InteriorFloorY`, `HasInterior`; `GridMath.IsWithinRegion` and BuildController accept placements wholly in yard or wholly in interior; move mode crosses regions; existing `BuildController` anti-spam/action guard preserved.
- **Cove Bike** (`TransportService.luau`, `BikeRideController.luau`, new): server-only, no persistence, 1.35x scaled model, welded mount seated over the saddle + WalkSpeed 26/JumpPower 58/JumpHeight 8.6; `RideBike` prompt hides while riding; client `BikeRideController` applies an R6/R15 pedaling pose (seated hips/knees/arms/torso lean) and spins wheels/crank with ground travel, restoring everything on park/death; E parks after 1.5 s arm delay (server `ParkBike` remote + rider-scoped client input), restores previous stats (admin floor 18), death/respawn/leave cleanup and return home to `(32, 26)` (yaw -32 degrees).
- **Axe, chop progress & rider fixes** (`EquipService`, `ForestService`, `TransportService`, `BikeRideController`): rebuilt `buildAxe` into clean non-overlapping haft/grip/eye/bit/edge parts; choppable trees carry `RequiredHits` derived from species/scale and server-authoritative `Hits` with a floating `ChopProgress` BillboardGui (6 s inactivity reset); bike no longer shows the Ride Bike prompt while ridden, is scaled up, and plays a riding animation.
- **Ocean border bug fixed** (was `ExplorationService.buildOceanBarriers`): eight invisible, colliding 16-stud `OceanBarrier` parts (shoreline z=-166 split at the pier gap, pier side/end walls, and outer x +/-690 / z -1100 walls) sealed the beach and blocked wading. They are removed; no walk-blocking ocean walls remain.
- **Ocean configuration** (`src/shared/Config/OceanConfig.luau`, new): `WaterlineZ = -163`, `ShoreWalkLimit = 16` (so `ShoreWalkLimitZ = -179` wading line), `SeaBounds/FishingBounds = x -600..600, z -660..-163`, `BoatLimit/BoatBounds = x -560..560, z -620..-184` (40-stud outer safety margin). Regions: `Shallows` (z > -225), `Reef` (circle at 110,-350 r=58), `OpenSea` (z > -430), `DeepTrench` (z <= -430). `BoatConfig.luau`, new: tiers, handling, tutorial text, cooldown intervals, spawn at `(-26, water, -236)`, dock prompt key C.
- **Ocean builder** (`src/server/Services/OceanBuilder.luau`, new; called from `ExplorationService.init` in place of the old `buildCoast`/`buildSea`/`buildOceanBarriers`): 200 `FishingZone` water slabs in a 20x10 grid named `SeaWater_<col>_<row>` (60x48 each, each carrying `FishingRegion` and tinted turquoise shallows to navy trench), stepped seabed shelves, beach/dressing, extended pier to z -252, 32x10 T-head at z -255 with railings/benches/cleaning counter, 8x24 floating slip finger at `(-18, -238)`, mooring posts/ropes, promenade + pier + T-head lamps (`EnvironmentService.registerNightLamp` alias now wraps `registerLamp`; both new ocean/boat lamps call it), buoy rope line at z -179 with "SHALLOWS END HERE ? BOATS ONLY BEYOND" boards, BOAT DOCK sign + `OpenBoatDock` ProximityPrompt, outer buoys/channel markers, Lighthouse Islet `(-250,-470)` with rotating-beam part and night lamp, Gull Rock `(130,-280)` / Heron Cay `(-170,-330)` fishing islands with palms/huts, shipwreck `(280,-500)`, coral reef, kelp forest, whale spout, seagull/dolphin/turtle props, night plankton specks, and an invisible `BoatBarrier` part (collision group `BoatBarrier`, collides only with boats, not characters) at z -182. Collision groups: `Boat`, `BoatBarrier`, `BoatWorld` (solid ocean geometry) ? boats collide with `BoatWorld`/`BoatBarrier`/boats only; characters still collide with Default/BoatWorld geometry and never with boats or the barrier. Prints `[SaltpineCove][Ocean] sea ready: 4 regions, N parts, 6 landmarks, boat dock online`.
- **Boat service** (`src/server/Services/BoatService.luau`, new): server owns `BoatRequest` (`Sync`/`Summon`/`Dock`/`Dismiss`/`Buy`/`ClearIdea`), one boat per player in `Workspace.SaltpineBoats` with `OwnerUserId` attribute, dock proximity validation, tier upgrades with coins + materials and `EconomyService.canSpend` (75-coin reserve), hull built with `VehicleSeat` + `LinearVelocity` (water level + gentle sine bob) + `AlignOrientation`, hull network ownership to the driver, server clamp of horizontal speed and `BoatBounds` soft turn-back, 4 Hz walker check raycasting own `HumanoidRootPart` with smooth `PivotTo` pushback past the wading line (exempting seated drivers and raised `OceanWalkable` decks), 4 Hz boat bounds check, outer-fog `NearLimit` state, weather speed/bob modifiers (Storm rejects tier-1/2 speed and raises bob; tier-3 sails through), bow lantern registered via `EnvironmentService.registerNightLamp` and unregistered on destroy, 60 s unoccupied despawn, `BoatStateSync` every 0.25 s, cleanup on death/respawn/leave/travel/visit, fish-school hotspots (55-110 s spawn, 120-180 s life, radius 10, models in `Workspace.SaltpineOceanHotspots` with `HotspotX/Z/Radius` attributes used by `FishingService` for 1.3x luck), drifting crates/bottles in `Workspace.SaltpineOceanCollectibles` with ProximityPrompt pickup and config respawns. Prints `[SaltpineCove][Ocean] boat rentals, wading limit, hotspots, and drifting finds ready`.
- **Fishing regions & fish** (`FishingConfig.luau`, `FishingService.luau`, `FishingController.luau`): 10 new fish (Sandbar Goby, Opal Sardine, Coral Clownfish, Coral Pipefish, Kelp Seahorse, Twilight Mackerel, Moonlit Halibut, Angler Lanternfish, Tideglass Marlin, Abyssal Gulper) alongside the original four = 14 total; `RegionPools` per region; `rollFish(luck, region)` uses `ExplorationConfig.Rarity` weights with existing luck adjustment. Server `isWaterPoint` raycast returns `(ok, region, hitPos)` derived from the hit's own position and `OceanConfig.getRegion`; session stores `Region`/`Target`/`FromBoat`. Boat casts require speed < 3 studs/s and cancel when the hull exceeds 4.0 studs/s or the boat is gone (1 Hz monitor + bite-delay and reel checks); hotspot luck multiplies into `getLuckMultiplier`. Boat/collectible folders are excluded from cast rays on server and client; water raycasts use `IgnoreWater = true`. Client `FishingController` speed-gates casts in its own boat, excludes boat parts (aka `BoatPart` tag/folders), and shows the cast prompt as before.
- **Boat client** (`src/client/Controllers/BoatController.luau`, new): Boat & Sea Chart panel (tabs Boat/Chart), Boat HUD pill, C key toggles dock/dock panel (`Dock` while seated), OpenBoatDock prompt listener, `BoatStateSync` state, on-foot proximity pill (*The tide pulls hard past here.* / *A boat will take you further. Rent one at the Pier Dock.*) within 12 studs of z -179 with 20 s dismissal cooldown, pushback toast + soft-blue four-strip edge vignette (peak opacity 0.15, 0.4 s), first-time gold "New Idea: Sail the Cove." banner with dialog arrow and local gold dock beam (10 s, powered by server `IdeaSerial` and persisted `Settings.SailCoveIdeaSeen`), outer fog warning pill + `AtmosphereController.setBoatEdgeFog` lerp for fog colour/start/end, and first-boarding tutorial card. Panel calls `UIController.setBoatPanelHandler`; registered in `client/init.client.luau` after `ShoreWavesController`.
- **Ocean client visuals** (`ShoreWavesController.luau`, `AtmosphereController.luau`, `UIController.luau`): waves/breakers/ripples gathered from `CoastalShore` + `CoastalShore/Water` (names `SeaWater_*`), weather-responsive chop; rain pocks; bobbing floats/buoys; lighthouse beam only at night; night plankton; swaying kelp; seagull/dolphin/whale/turtle/hotspot ring motion; optional SFX only through existing safe cues. `AtmosphereController` keeps its weather blend and adds the `boatEdgeFog` lerp. `UIController` adds `boat` phone icon, Phone app "Boat & Chart" (C hint), guide line, dynamic journal total (removed hard-coded "0 / 12"), and `setBoatPanelHandler`.
- **Data schema v8**: `PlayerData.Boat = { Tier = 1..3 }`, `Settings.SailCoveIdeaSeen = boolean` (default false); `Types.luau` adds `OceanRegion`, `BoatTier`, `BoatData`, `BoatState`, `PanelKind` values `Boat`/`Chart`; `Net.luau` adds `BoatStateSync` (server->client) and `BoatRequest` (client->server, budget Rate 0.5 / Burst 2); `FishingConfig.CancelDistance` stays 30; `TravelService` and `SocialService` call `BoatService.clearForPlayer` on travel/visit/home; `WorldLayout` coast exclusion is now `{ MinX = -680, MaxX = 680, MinZ = -680, MaxZ = -95 }`; `TravelConfig` Coast & Pier subtitle mentions the Boat Dock.
- **Admin materials** (`AdminService`): `ADMIN_MATERIAL_STOCK = 9999`, 2-second top-up alongside coins (sync only when changed); passcode still only in `AdminService.luau`.

### UI & audio

- `UIController.util`/pictogram rendering: procedural vector-style category icons for Phone apps, Travel bubbles, Satchel filter pills, and Journal tabs (no letter glyphs); new `pine` semantic Travel icon for **Heartwood Forest** (TravelConfig order 7, position (0, 500), yaw 180).
- Satchel **Materials** filter pill, material labels/tints, Carpentry `CraftCost` owned/needed rows, disabled/flags for missing mats, Craft buttons with live refresh; guide text updated for forest, chopping, caches, crafting, indoor building, Cove Bike.
- **SFXMint CC0 audio staged** in `src/assets/Sounds/`: `chop-branch-axe-02.wav` (axe chop), `bike-bell-01.wav` (Cove Bike bell), `soft-add-item-pop-67.wav` (soft UI pop for PlantSeed/ForagePick), with `sfxmint-manifest.json` provenance and `SOUNDS.md` wiring steps. Needs Creator Hub upload to become `rbxassetid://` IDs before `SoundConfig.luau` changes; `SFXMINT_API_KEY` is a local env var and never committed.

### Map & desktop tooling

- `docs/world-map-data.js` is the editable world-map source (29 areas incl. 12 lots, 16 paths, 33 peaks, 37 markers, 9 exclusions, 19 tracker items + 14 Studio checks) ? *predates the ocean rework and six-peak mountain names; refresh it with `node scripts/build-world-map.mjs` before publishing a new poster*. `scripts/build-world-map.mjs` generates deterministic `docs/world-map.svg`; `docs/world-map.html` + `world-map.js` + `world-map.css` provide the interactive viewer.
- Obsidian vault is the repo root; home note is `docs/Home.md`. `.obsidian/` is local workspace state and not committed.
- Figma Desktop has the poster imported into an editable draft (see `Figma/README.md` and `Figma/figma-import-screenshot.png`).

---

## Phase 6 — Quality of Life, Game Feel, and Polish

### Settings and Admin Pass

- **SettingsController** (client) stores the persisted settings mix: `MusicEnabled`, `SoundEnabled`, `WeatherEffectsEnabled`, `OceanWavesEnabled`, `FirstPerson`, `MusicVolume` (0.7), `AmbienceVolume` (0.75), `SfxVolume` (0.85), `GraphicsQuality` (`High` / `Lite`), `ProtectUpgradeMaterials` (true), `AudioMuted` (false). Local listeners fire immediately; server writes go through `Net.Events.UpdateSetting(key, value)` and slider writes are lightly throttled.
- **Settings panel** in the Phone menu keeps the five boolean toggles, adds Music/Ambience/SFX sliders, a `Cozy High | Lite` segmented control, `Protect Upgrade Materials`, and the Admin Pass entry. Settings persist through `DataService.UpdateSetting`, which allowlists keys and validates/clamps values.
- **AdminService** is server-only and session-only. Passcode is stored only in server code and never sent to clients or UI. Unlock grants 1,000,000,000 Coins, a 2-second top-up loop at the 900,000,000 floor, and `WalkSpeed = 18`; wrong attempts are rate-limited (5 per 30s). `AdminStateSync` and the `AdminMode` attribute drive UI status. State is not persisted, so it must be re-entered each session.

### Selling safety: locks and upgrade-material protection

- `LockedItems` is a top-level persisted map (`Types.LockedItems`). `LockItem(itemId)` toggles it server-side; `LockedItemsSync` pushes the map; the snapshot includes it.
- Selling Stand rows have a lock button; locked rows are rejected by single sells (`EconomyService.sellCrop`, `MerchantService.sellOne`) and skipped by Sell All.
- `ProtectUpgradeMaterials` (Settings + Selling Stand chip) makes Sell All skip upgrade materials. `EconomyService.isUpgradeMaterial` derives them dynamically from `ToolsConfig` tier > 1 `Materials`, `LandConfig` zones `Materials`, and `ShelterConfig` tier `UpgradeCost.Items`.
- Sell All toasts the summary with protected count; feedback `CoinClink` fires; sales mark `market_visit`.

### World awareness and interaction previews

- **Ferryman Docked HUD pill:** amber pill under the weather chip showing `Ferryman Docked ? mm:ss [Go]`; clicking fires `TeleportRequest "ferry"`. Driven by merchant state (`Docked`, `DepartAt` epoch ? countdown, `VisitLabel`/`VisitRarity`).
- **Ready crops:** mature count (`Stage == "Mature"`) shows on the top-right **TRAVEL [T]** HUD pill, the Phone Travel app subtitle, and a ready pill beside Homestead in the Travel modal.
- **Proximity Plot Inspection Card:** reusable billboard above the nearest occupied FarmPlot within 10 studs (outside Build Mode/modal): crop name, violet `Mutated 2.5×` pill, `Ready to Harvest!` or `Growing • MM:SS`, watered/needs-water state; refreshed while visible and faded out of range.
- **Artisan Brass Can AoE ring:** while a Tier 3 WateringCan is selected near plots (outside Build Mode/modal), a flat translucent sage-blue cylinder (radius 13 from `ToolsConfig`) previews the watering area on the nearest plot.

### Build Mode improvements

- **Direct Move mode:** `G`, touch `MOVE [G]` button, or gamepad binding enters move mode. Hover highlights placed furniture sky-blue; clicking lifts it into the ghost and hides the original locally. `R` rotates; a valid placement sends `MoveFurniture(uid, gridX, gridZ, rotation)` which atomically validates bounds/overlap, preserves UID and `State.IsLit`, releases/claims occupancy, pivots the model, syncs, and fires `FurniturePlace "Moved <name>"`. `Esc` / `B` / right-click cancels the move without losing the item.
- **Live Comfort delta pill:** above the build bar while placing new furniture, showing `+N Comfort (current → next • Serenity Tier N / No Serenity yet)` driven by `SerenityConfig.comfortTier`.
- Visit-end/host-leave and zone loss exit Build Mode cleanly (ghost, grid, highlights, move state cleared).

### Audio, feedback, and UI polish

- **Sound groups + mixer:** `SoundController.luau` creates `SaltpineMusic`, `SaltpineAmbience`, `SaltpineSFX` SoundGroups and binds their volumes to settings. `SoundConfig.luau` defines 17 cues (`UiClick`…`ErrorSoft`) with `SoundId`, `BaseVolume`, `PitchRange`; empty/missing IDs fail silently. A small 2D pooled player applies pitch variance. `DiscoveryChime` and `SerenityActivated` duck music by 35% for 2.2s (tween down/hold/up) and restore to the current Music volume even if settings change mid-duck.
- **FeedbackController.luau:** listens to `WorldFeedback` and shows pooled 3D popups (max 12 active, drift 2.2 studs over 1.1s Quad.Out, recycle oldest) plus micro particle bursts by kind (`PlantSeed`, `WaterSplash`, `HarvestPop`, `HarvestMutated`, `FurniturePlace`, `FurniturePickup`, `ShelterUpgrade`, coin/fish/discovery cues). On `GraphicsQuality == "High"` only: 0.25s Back.Out scale pop-in for newly placed furniture and newly mature crops, and gentle breeze sway on up to ~24–30 nearby crops/wildflowers. Lite skips them, halves rain/mist particle rates in `AtmosphereController`, and restores in-progress scales.
- **UI feel:** shared modal open/close tween (`UIScale` 0.94→1.0 Quint.Out + backdrop fade) on existing responsive scale without adding a second UIScale; button hover/press scale and UI sounds; rapid open/close guarded by tokens.
- **Satchel filters:** `All / Seeds / Crops / Finds / Tools` pills above the satchel; `Finds` covers Forage, Fish, RareFind; `1`–`9` map to visible filtered slots; selected item stays selected while still owned even if filtered out.
- **Continuous planting:** selecting a seed keeps it equipped after planting while the stack count remains > 0; selection clears/switches only at zero/removal.
- **Controls & Guide** (`H` or `?`): two-column keybind and tips modal; touch-aware prompts.
- **Starter Checklist / Achievements:** `OnboardingConfig.luau` defines 5 steps — `first_sprouts` (25), `market_visit` (30), `make_it_home` (40), `explore_the_cove` (40), `find_serenity` (65). Server gameplay services mark steps via `OnboardingService.markStep`; the checklist lives inside the Phone **Achievements** app (never a persistent HUD card, only shown when that app is tapped), fires `OnboardingClaim(stepId)` for explicit rewards and `OnboardingDismiss()` for dismissal. `OnboardingSync` / snapshot carries `{ Steps, Claimed, Dismissed }`.

### Held-harvest fix

- Harvested crop items no longer build hand-grip geometry. `EquipService.equipSelected` builds an invisible Tool (tiny transparent handle, `RequiresHandle`, neutral Grip) plus a separate cosmetic Model `HeldHarvest_{itemId}` tagged `HeldHarvestCosmetic` (`ItemId` / `OwnerUserId` attributes), welded via its root to `LowerTorso` (fallback `HumanoidRootPart` / `Torso`) at hip offset, reusing existing crop geometry helpers.
- Cleanup destroys both Tool and cosmetic on deselect/switch, inventory changes that remove the item, `Humanoid.Died`, `CharacterRemoving`, respawn, and `PlayerRemoving`.
- **Pending:** final hip placement is code-complete and typecheck-clean, but should be eyeballed in Studio across avatar scales before closing the historical bug.

### Two-player live-server hardening

- `SocialService.endVisit` always clears `GuestbookTargetUserId`; host-leave clears displaced guests' attributes, cancels fishing, teleports home, and defers `syncAll` + per-guest `syncPlayer` so `VisitingUserId = nil` lands.
- Guestbook prompt/model carry `GuestbookOwnerUserId` and show `<HostDisplayName>'s Guestbook`.
- `ShelterService` adds visitor/owner runtime guards across place/remove/toggle and the new atomic `MoveFurniture`; guest attempts on a host's shelter are rejected.
- Client `UIController` tracks the visit state: when a visit ends (host left), any open Social/guestbook modal closes, guestbook draft clears, and `BuildController` exits safely.
- Blocking a player clears their guestbook target and syncs them; privacy changes end disallowed visits.

### Lighting, terrain, world polish (carried into Phase 6)

- **Expanded beach:** main `Beach` 380×0.6×68 at `(40, baseY+0.3, -129)` plus west notch `BeachWest` 80×0.6×33 at `(-190, baseY+0.3, -146.5)` keeps `z = -163` sea edge and pier/Ferryman alignment while avoiding South Crag; wider wet sand/foam/breakers/ripples, 18 promenade lamps, 24 palms, scrub/shells/driftwood/boulders, mats/parasols/lanterns. `ExplorationService` fires `ForagePick` and marks `explore_the_cove`.
- **Night readability:** `AtmosphereConfig` Night preset Ambient `84,94,120`, OutdoorAmbient `116,132,162`, Brightness `1.85`, FogEnd `1000`; extra registered lamps at farm/avenue/east lane/shelter-market/orchard, per-yard lanterns, expansion-farm lanterns, and one warm interior hanging lantern in tent/cabin/cottage (tent ridge, cabin/cottage ceiling beam; non-colliding decor, PointLight brightness 2.8, range 22–24, registered with `EnvironmentService.registerLamp`).
- **Terrain smoothing:** `TerrainBuilder` uses `TRANSITION_BLEND = 160`, `EDGE_SINK = 150`, lower-frequency/lower-amplitude noise, neighbour-averaged coarse sampling, gentler ragged/rock thresholds. Measured adjacent-cell mean step 2.43→1.40, p90 8.43→4.36.

### Post-Phase 6 polish pass (recording fixes)

- **Terrain overlap fix:** `TerrainBuilder` now emits a single non-overlapping tiled heightfield (20-stud cells, subdividing to 10/5 only at flat exclusion edges) instead of layered bed/block/detail/rim slabs. Tiles abut exactly, `surfaceAt` resolves from per-size top maps, and boulders sit flat-bottomed as yaw-only props. Build contract `build(parent, groundY, exclusions)` preserved; verified 2,848 tiles with zero overlaps and zero exclusion crossings.
- **Mountain approach clearances:** the west farm fence has an 11-stud gate opening for the mountain trail, the Mountain Trail sign sits beside the approach, and the new `MountainBuilder` clears chunk detail from every registered trail corridor (including bridge and arch spans).
- **Farm vs Homestead travel:** visible destinations are Farm `(0,0,20)` and Homestead (resolved per player to their own lot via `ShelterService.getTravelPoint`), plus Market, Mountain, Coast, Ferry. Legacy `"shelter"` aliases to `"homestead"`. Homestead arrival lands on the entry path 16 studs outside the front gate (`pad.Z - halfZ - 16`) facing the gate/yard/shelter; `getVisitCFrame` matches. `TravelService` and `SocialService.teleport` cover the pivot with the travel fade and use latest-wins tokens.
- **Smooth teleport transitions:** new `Net.Events.TravelTransition` ("Out"/"In") drives client `TravelTransitionController` (deep-pine full-screen fade, `Out` 0.22s Quint, `In` 0.12s hold + 0.32s Quad, cream destination label and sage ring accent). Server delays pivots 0.20s behind the fade; client falls back to a 0.32s reveal on >35-stud jumps or respawns, with token/tween cancellation and 0.6s/0.8s suppression/debounce windows.
- **Raised, approach-facing signboards:** all readable boards raised and enlarged, panels clear avatar height, and pass-through gates/signposts/deeds/farm sign/stands carry matching text on both faces (SurfaceGui `Front`/`Back`, not mirrored). Heights: Shelter Lane gate panel bottom 7.15, Market gate 7.95, Homestead gate board 6.8 (beam raised to 8.65 for clearance), Farm sign 6.85, signposts ~7.25, stalls/carpentry 7.45, deeds 6.85, ferry 7.25 over deck. `MOUNTAIN PASS` yaw corrected to -135 (faces incoming path), `SOUTH CRAG` 180; other signposts verified. Market/carpentry posts extended to 9.4, panel z-gaps nudged, chalkboard legs moved behind the board, ferry sign centered inside the pier with a thicker board and distinct back GUI. Versions bumped: `STAND_BUILD_VERSION` 6, `CarpentryVersion` 6 (builder + ShelterService reuse check), `ZONE_VERSION` 2.
- **Brighter bought lights:** Cozy Campfire `Glow` PointLight Brightness 1.7→5.0, Range 9→24 (Fire Size 5.2, Heat 11); Warm Paper Lantern `Glow` Brightness 1.2→3.6, Range 18. Lit-state persistence unchanged; models rebuild from ItemId so existing placements brighten automatically and build ghosts still disable lights/fire.
- **Axe tiers & forest rules:** `ToolsConfig` now has an `Axe` line with Woodcutter's Axe (starter), Reforged Ironwood Axe (tier 2, 350 coins + hardwood/resin/stone), and Runewood Feller (tier 3, 900 coins + Ironwood Core/hardwood/resin). `ForestService` derives `RequiredAxeTier` from species + scale, exposes it on the tree model/prompt, and converts every actual forest tree to choppable; smaller trees stay accessible to tier 1. Failed swings fire `TreeLocked` and the client `PromptUiController` shows a lock badge + brief "Too big for your axe" card. `mat_ironwood` was added to `MaterialConfig` (so Admin/Material grants include it).
- **Custom prompt UI:** every server-created `ProximityPrompt` sets `Style = Enum.ProximityPromptStyle.Custom`; `PromptUiController` discovers nearby prompts and draws circular icon buttons with key/tap badges, lock badges for over-tier trees, and invokes `InputHoldBegin/End`. No default Roblox `E` prompt remains.
- **Forest lantern safety:** `ForestConfig` defines the forest region, 68-stud deep radius, and 60-second warning. `ForestSafetyService` tracks `LanternOn` per player, fires `ForestState` payloads, grants a 60s warning when night/mist/rain starts while already inside, rescues unlit players who go deep (anchors briefly, pivots to trailhead, fires `ForestRescue`), and handles `ToggleLantern`. `ForestLightingController` renders the HUD countdown, action button, `L` hotkey, local lantern glow, and dark-gray Lost/Restored overlay. Every profile owns `tool_lantern` (migrated in `DataService`).
- **Weather & mountain & collisions:** `AtmosphereConfig`/`Types` add `Cloudy` and `Windy` with lower rain/storm weights; `AtmosphereController` adds localized cloud cover over the mountain/forest and wind gust leaves/sway; the mountain is fully rebuilt by `MountainBuilder` as six connected blocky peaks with walkable switchback trails. Tree leaves/bushes/flowers are non-colliding; bike parts are always non-colliding and mount offset seats the rider on the saddle.
- **Phone-style menu:** the old top-right dropdown and persistent Starter Checklist card are gone. `MENU` toggles a centered 440×600 cream Phone modal with a speaker notch, 2-column scrollable app grid (Build, Journal, Travel, Workshop, Social, Land Deeds, Achievements, Settings, Camera, Controls & Guide), and unread/claimable dots. The compact top-right `TRAVEL [T]` pill (with `· n Ready`) replaces the old Travel dropdown button. Achievements is a normal modal containing the five starter rows, claim buttons, reward pool, and **Dismiss starter goals** chip.
- **Menu/phone motion:** MENU opens with a brief centered hamburger icon (0.22s Back Out pop, then 0.16s fade) that hands off to the Phone sliding down from above the viewport (0.44s Quint Out + 0.38s Back Out scale from 0.94), while the backdrop fades 0.22s/0.26s. Closing the Phone collapses the panel back into the centered icon (0.22s Quint In), fades the icon/screen to a black curtain (0.16s), then slides that black cover off the bottom edge (0.36s Quint In, 0.80s total) with backdrop input disabled so Build/Camera handoffs stay usable; other panels keep scale 0.94/+14px open and 0.92/+12px close with 0.22s/0.18s backdrop fades, app switches crossfade, and tokens cancel stale tweens/scale completions. Responsive scaling is preserved without a second UIScale.
- **Build action fix:** tapping Phone Build sets a 0.25s `instantActionGuardUntil` so `UIController.isModalOpen()` blocks BuildController's world touch/tap from capturing the same input, closes the Phone first, calls the build toggle exactly once, keeps Build Mode active (build bar/DONE), keeps MENU labelled `MENU`, and never opens Achievements. Camera uses the same guard.

---

## 1. What this game is

Saltpine Cove is a cozy seaside homestead game on Roblox:

- Farm a small plot beside the cove.
- Upgrade from a tent to a cabin to a coastal cottage.
- Furnish a personal build yard.
- Explore the mountain trail and coastal pier for forage, fish, rare finds, and journal discoveries.
- Expand with tool tiers, land deeds, a traveling Ferryman, weather, social visits, serenity, and Phase 6 QoL.

The game is **single-player-first**, but the architecture is server-authoritative and per-player where practical. Project pillars: cozy not idle, a place of your own, exploration rewards curiosity, earned progression.

---

## 2. Current project status

| Phase | Scope | Status |
| --- | --- | --- |
| 1 | Farming, economy, inventory, persistence, UI | Implemented |
| 2 | Shelter tiers, furniture, Build Mode, comfort | Implemented |
| 3 | Mountain/coast, forage, fishing, journal, travel | Implemented |
| 4 | Tool tiers, land expansion, Ferryman | Implemented |
| 5 | Atmosphere, weather, serenity, visits, guestbook | Implemented |
| 6 | QoL, settings/admin, audio/feedback polish, onboarding, move mode, held-harvest fix, 2-player hardening | Implemented; Studio/live checklist pending |

Automated state: all Luau files parse, `luau-lsp analyze` is clean, `rojo build` succeeds. See section 12.

---

## 3. Held harvested plant model

**Current implementation (Phase 6):**

- `src/server/Services/EquipService.luau` no longer builds hand-held geometry for `Category == "Crop"`.
- `equipSelected` equips an invisible Tool (transparent 0.05-ish handle, `RequiresHandle`, neutral Grip) and builds a separate cosmetic Model `HeldHarvest_{itemId}` with `HeldHarvestCosmetic` tag, `ItemId` and `OwnerUserId` attributes, reused stem/leaf/bloom helpers, and mutation light on root.
- The cosmetic root is welded to `LowerTorso` (fallback `HumanoidRootPart` / `Torso`) at a hip offset, all parts massless/non-colliding.
- `heldCosmetics` is tracked and `destroyHeldTool` removes both Tool and cosmetic on switch/deselect, inventory removal, death, character removal, respawn, and player removal.
- **Still to verify visually in Studio:** confirm the bundle sits comfortably at the hip and clears the arm/tool animation and large avatar accessories. The avatar's red/black head bouquet is part of the avatar and is not a bug.
- **Historical note:** prior attempts lowered `Tool.Grip` and head geometry; the repeated "near head/bouquet" appearance came from the Tool hand pose itself, which is why the cosmetic is now welded to the torso instead of the hand.

---

## 4. Environment and tooling

### Required tools under `.tools/` (git-ignored)

- Rojo: `.tools/rojo/rojo.exe` (v7.7.1)
- Luau LSP: `.tools/luau-lsp/luau-lsp.exe` (v1.70.1)
- Roblox API definitions: `.tools/luau-lsp/globalTypes.d.luau`
- Luau compiler: `.tools/luau/luau-compile.exe`

### Commands

```powershell
# Clean rebuild and open in Studio
.\scripts\test-latest.ps1

# Live sync into Studio (localhost:34872)
.\scripts\serve.ps1

# Full verification pipeline (from repo root)
Get-ChildItem src -Recurse -File -Filter *.luau | ForEach-Object {
  & .\.tools\luau\luau-compile.exe $_.FullName
}
.\.tools\rojo\rojo.exe sourcemap default.project.json -o sourcemap.json
.\.tools\luau-lsp\luau-lsp.exe analyze --platform roblox `
  --definitions "@roblox=.tools/luau-lsp/globalTypes.d.luau" `
  --sourcemap sourcemap.json --formatter=plain src
.\.tools\rojo\rojo.exe build default.project.json -o SaltpineCove.rbxlx

# Guard against placeholder corruption
rg -n "opencode-trim" src
```

`SaltpineCove.rbxlx`, `sourcemap.json`, and analyzer logs are local artifacts; remove temp logs and never commit the place file. Do not commit `Skyline/`, `BUG_REPORT.md`, or PDF bug reports unless the user explicitly asks.

### Studio persistence

Studio → **Game Settings → Security → Enable Studio Access to API Services**. If disabled, `DataService` falls back to in-memory profiles and logs a warning.

---

## 5. Repository / module map

```text
default.project.json
scripts/
  test-latest.ps1        clean build + open Studio
  serve.ps1              Rojo live sync
docs/
  PHASE1_TESTING.md … PHASE6_TESTING.md
  JAZZ_PLAYLIST.md / .csv

src/
  shared/
    Types.luau           PlayerData, PlotState, ShelterState, ItemDef, SettingsData, LockedItems, OnboardingState, FeedbackEvent
    Net.luau             centralized remotes, budgets
    Config/
      CropsConfig.luau
      ItemsConfig.luau
      ShelterConfig.luau
      FurnitureConfig.luau
      EconomyConfig.luau
      EnvironmentConfig.luau
      AtmosphereConfig.luau
      ExplorationConfig.luau
      FishingConfig.luau
      TravelConfig.luau
      WorldLayout.luau
      OceanConfig.luau
      BoatConfig.luau
      ToolsConfig.luau
      LandConfig.luau
      MerchantConfig.luau
      SerenityConfig.luau
      OnboardingConfig.luau
      SoundConfig.luau
    Utils/
      GridMath.luau
      Proximity.luau
      Text.luau
    Models/
      FurnitureModels.luau
      TreeModels.luau
      VendorModels.luau
  server/
    init.server.luau
    Services/
      DataService.luau
      InventoryService.luau
      EconomyService.luau
      AdminService.luau
      OnboardingService.luau
      FarmingService.luau
      EquipService.luau
      ShelterBuilder.luau
      ShelterService.luau
      EnvironmentService.luau
      TerrainBuilder.luau
      JournalService.luau
      ExplorationService.luau
      MountainBuilder.luau
      OceanBuilder.luau
      FishingService.luau
      TravelService.luau
      BoatService.luau
      ToolService.luau
      LandService.luau
      MerchantService.luau
      AtmosphereService.luau
      SerenityService.luau
      SocialService.luau
  client/
    init.client.luau
    Controllers/
      SettingsController.luau
      SoundController.luau
      FeedbackController.luau
      UIController.luau
      InteractionController.luau
      BuildController.luau
      FishingController.luau
      MusicController.luau
      AtmosphereController.luau
      TravelCameraController.luau
      PerspectiveController.luau
      ShoreWavesController.luau
      BoatController.luau
  assets/
```

### Server bootstrap order (`src/server/init.server.luau`)

1. `Net.init()`
2. `DataService.init()`
3. `JournalService.init()`
4. `EnvironmentService.init()`
5. `ExplorationService.init()`
6. `FishingService.init()`
7. `TravelService.init()`
8. `BoatService.init()`
9. `EconomyService.init()`
10. `AdminService.init()`
11. `OnboardingService.setEconomyService(EconomyService)` then `OnboardingService.init()`
12. `FarmingService.init()`
13. `ToolService.init()`
14. `LandService.init()`
15. `MerchantService.init()`
16. `EquipService.init()`
17. `ShelterService.init()`
18. `AtmosphereService.init()`
19. `SerenityService.init()`
20. `SocialService.init()`
21. `TransportService.init()`
22. Register `DataSync` snapshot hook (built snapshots include `LockedItems`, `Onboarding`, and all Settings defaults).
23. Register `GetSnapshot` RemoteFunction.

Order matters: `JournalService` registers its data-loaded sync before snapshot; `ExplorationService` must build `FishingZone` tags before `FishingService`; `TravelService` needs `FishingService`; `BoatService` needs `ExplorationService` (water/ocean built) and `EnvironmentService` lamp registry; `ExplorationService` registers lanterns with `EnvironmentService` after lamp arrays exist; `EnvironmentService` builds trails/market before economy stands; `OnboardingService` must have economy injected before any claim; Farming/Shelter callbacks register before the initial snapshot.

**Require-cycle rule:** `EconomyService` top-requires `OnboardingService`, so `OnboardingService` does not require `EconomyService`; `init.server` injects `{ addCoins }` via `OnboardingService.setEconomyService(EconomyService)` and has a direct-credit fallback. Do not invert this.

### Client bootstrap order (`src/client/init.client.luau`)

`SettingsController.start()` → `SoundController.start()` → UI/FX wiring and `FeedbackController.start()` → gameplay controllers (Interaction, Build, Fishing, Music, Atmosphere, TravelCamera, TravelTransition, ShoreWaves, BoatController, Perspective). `MusicController` and `AtmosphereController` obtain lazily created SoundGroups from `SoundController`, so they work even if started independently.

---

## 6. Networking

`Net.luau` creates `ReplicatedStorage.SaltpineCoveNet` with remote events plus `GetSnapshot` and `GetAtmosphere` RemoteFunctions. Heavy channels have per-player rate/burst budgets.

### Server → client (Phase 6 additions marked)

- `DataSync`, `CoinsChanged`, `InventoryChanged`, `PlotUpdated`, `ShelterStateSync`, `Toast`, `OpenPanel`
- `JournalSync`, `JournalDiscovery`, `ToolsSync`, `ZonesSync`, `MerchantStateSync`, `FishingState`, `AtmosphereState`, `SerenitySync`, `SocialSync`, `GuestbookSync`, `SettingsSync` (as existing)
- **New:** `BoatStateSync` (`Types.BoatState`), `LockedItemsSync` (`{ [itemId]: boolean }`), `WorldFeedback` (`{ Position, Kind, Label, ColorHex? }`), `OnboardingSync` (`{ Steps, Claimed, Dismissed }`), `AdminStateSync` (`{ Admin: boolean }`), `TravelTransition` (`"Out"`, destinationName? / `"In"`)

### Client → server

- Existing: `EquipItem`, `PlantRequest`, `WaterRequest`, `HarvestRequest`, `BuySeed`, `SellCrop`, `SellAll`, `BuyFurniture`, `PlaceFurniture`, `RemoveFurniture`, `UpgradeShelter`, `ToggleFurniture`, `ForageRequest`, `FishingCast`, `FishingReel`, `TravelRequest`, `TeleportRequest`, `UpgradeTool`, `ClaimLand`, `MerchantBuy`, `VisitRequest`, `VisitLeave`, `SetPrivacy`, `BlockVisitor`, `UnblockVisitor`, `GuestbookSign`, `UpdateSetting`, etc.
- **New:** `BoatRequest(payload)` with Actions `Sync`/`Summon`/`Dock`/`Dismiss`/`Buy`/`ClearIdea`, plus `LockItem(itemId)`, `MoveFurniture(uid, gridX, gridZ, rotation)`, `OnboardingClaim(stepId)`, `OnboardingDismiss()`
- Budgets: BoatRequest 0.5/s burst 2; LockItem 3/s burst 6; MoveFurniture 6/s burst 12; OnboardingClaim 1/s burst 3; OnboardingDismiss 0.5/s burst 2.

### `UpdateSetting` keys

Booleans: `MusicEnabled`, `SoundEnabled`, `WeatherEffectsEnabled`, `OceanWavesEnabled`, `FirstPerson`, `ProtectUpgradeMaterials`, `AudioMuted`. Numbers (clamped 0..1, rounded 2dp): `MusicVolume`, `AmbienceVolume`, `SfxVolume`. String: `GraphicsQuality` (`"High"` / `"Lite"`). `Privacy` is not writable through `UpdateSetting`; use `SetPrivacy`, which mirrors `PlotPrivacy`.

### `WorldFeedback` kinds

`CoinClink`, `PlantSeed`, `WaterSplash`, `HarvestPop`, `HarvestMutated`, `FurniturePlace`, `FurniturePickup`, `ShelterUpgrade`, `BobberPlop`, `FishCatch`, `DiscoveryChime`, `SerenityActivated`, `ForagePick`.

The server always validates item ownership, coins, capacity, bounds, overlap, rotation, plot/shelter ownership, visitor/owner guards, and onboarding completion/claim state.

---

## 7. Data schema (v8)

```lua
{
    SchemaVersion = 8,
    Coins = 100,
    Inventory = { seed_turnip = 3, tool_watering_can = 1, tool_fishing_rod = 1, tool_forage_basket_reed = 1 },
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
    Tools = { WateringCan = 1, FishingRod = 1, ForageBasket = 1 },
    UnlockedZones = {},
    Boat = { Tier = 1 }, -- 1 Rowboat (free), 2 Cedar Skiff, 3 Tideglass Sailboat
    Settings = {
        Privacy = "Everyone",
        PlotPrivacy = "Everyone", -- mirrored with Privacy
        BlockedVisitors = {},
        MusicEnabled = true,
        SoundEnabled = true,
        WeatherEffectsEnabled = true,
        OceanWavesEnabled = true,
        FirstPerson = false,
        AudioMuted = false,
        MusicVolume = 0.7,
        AmbienceVolume = 0.75,
        SfxVolume = 0.85,
        GraphicsQuality = "High",
        ProtectUpgradeMaterials = true,
        SailCoveIdeaSeen = false, -- once-per-profile "Sail the Cove" banner
    },
    LockedItems = { -- [[itemId]] = true },
    Onboarding = {
        Steps = { -- [[stepId]] = true },
        Claimed = { -- [[stepId]] = true },
        Dismissed = false,
    },
    Guestbook = {
        -- ["entry_id"] = { Id, AuthorUserId, AuthorName, Message, CreatedAt }
    },
}
```

### DataService behavior

- DataStore `SaltpineCove_PlayerData`; autosave every 120s; save on `PlayerRemoving` and `BindToClose`; retries loads/saves; session lock 300s TTL with stale-lock reclaim on final retry; skips autosave while leaving; in-memory fallback when Studio API access is off; never overwrites real data with defaults.
- Migration is in-place; `SCHEMA_VERSION = 8`. Legacy v1-v7 profiles keep Coins, Inventory, Plots, Shelter, Journal, Tools, UnlockedZones, Settings, Guestbook and gain defaults for new fields (`Boat.Tier = 1`, `Settings.SailCoveIdeaSeen = false`).
- Sanitation: `Boat.Tier` clamps 1..3; `Settings.SailCoveIdeaSeen` is boolean; `Shelter.PlacedItems` validates ItemId, generates missing Uids, normalizes rotation, floors grid coords, preserves `State.IsLit`; plots preserve `IsMutated`; Coins clamp up to the 75 reserve; NaN/Infinity guards in economy/inventory/merchant; `LockedItems` accepts only literal `true` for known `ItemsConfig` ids; `Onboarding` accepts only known step ids; volumes clamp 0..1 without flooring; GraphicsQuality whitelist; `Privacy`/`PlotPrivacy` mirrored both ways (valid `PlotPrivacy` wins, else `Privacy`); guestbook keeps newest 50 cleaned entries.
- APIs: `getData`, `waitForData`, `onPlayerDataLoaded`, `forEachLoadedPlayer`, `saveNow`, `UpdateSetting`, `init`.

---

## 8. Phase 1–5 implementation summary

### Farming and economy (Phase 1)

- Crops: Coastal Turnip (30s, 10c→18c, 1.5×), Mountain Mint (60s, 25c→46c, 1.5×), Sea Lavender (120s, 55c→110c, 1.6×), Golden Tea Leaf (240s, 120c→260c, 1.75×), Moonlit Orchid (300s, 120c→280c, 1.8×, Ferryman only). Mutations roll at planting and sell at 2.5×.
- Starting state: 100 Coins, 3 Coastal Turnip Seeds, Tin Watering Can, Bamboo Rod, Woven Reed Basket; 75-Coin reserve for non-seed purchases; six starter plots at `x = ±12`, `z = -12/0/12`; offline-safe growth from timestamps; watering accelerates remaining growth; sell 1 / quantity / per-item / Sell All.
- Seed pouch, watering can, rod, basket Tools are server-owned cosmetic Tools; harvested crops now use the Phase 6 hip-welded cosmetic.

### Shelter and Build Mode (Phase 2)

- Three tiers: Canvas Camp Tent 16×16 / 12 cap; Pine Mountain Cabin 24×24 / 28 cap (250c); Sea-View Coastal Cottage 28×28 / 48 cap (750c). Visual scale 2.05×, furniture scale 1.35×, `GridMath.GRID_SIZE = 3`, pad cells centered `-N/2 .. N/2-1`.
- Furniture: Cozy Campfire (2×2, 60c, 15 comfort), Warm Paper Lantern (1×1, 35c, 8), Cedar Lounge Chair (1×1, 45c, 10, seat), Low Tea Table (2×1, 55c, 10), Woven Floor Rug (2×2, 40c, 12), Herb Drying Rack (2×1, 75c, 14), Ferryman-only Bamboo Wind Chime (1×1, 140c, 18) and Miniature Koi Pond (2×2, 260c, 28).
- Shared `FurnitureModels` for ghost/placement; server placement/pickup/upgrade; comfort HUD; Carpentry & Shelter modal; lit-state persistence; `Workspace.ShelterZone` holds `Shelter_<UserId>` zones rebuilt from data. Bought campfires and paper lanterns cast bright warm pools (campfire 5.0/24, lantern 3.6/18) toggled by lit state.
- Phase 6 adds move mode, comfort delta pill, and interior/yard lanterns.

### Mountain, coast, fishing, journal, travel (Phase 3)

- Central Mountain Cliff 124×96 base, 81-stud summit, six tiers, waterfall/pond, plus North/South/East/Southeast satellite peaks, gravel loop paths, stairs, and 8 mountain forage nodes. 5 coast forage nodes. 12 journal discoveries (8 forage/rare + 4 fish), rarities Common/Uncommon/Rare/Mythic with weights 55/28/13/4.
- 460-stud sand beach with seaward west notch, pier extended to `z -252` with a 32x10 T-head and floating 8x24 slip finger, promenade/pier/dock lamps (18 promenade + pier pairs + T-head), layered seabed; animated shore waves, breakers, ripples and rain pocks on client; `FishingZone` + `FishingRegion` on 200 water slabs, 4 regions (Shallows/Reef/OpenSea/DeepTrench).
- Ocean rework: no walk-blocking walls; server soft wading pushback past `z = -179`; free rowboat + 2 paid tiers (`Driftwood Rowboat`, `Cedar Skiff`, `Tideglass Sailboat`); fish-school hotspots (1.3x luck); drifting crates (Coins) + message bottles (forage/rare items); Lighthouse Islet with night beam, Gull Rock/Heron Cay fishing islands with palms and huts, Shipwreck, coral reef, kelp forest, outer buoys/channel markers, seagulls/dolphins/whale spout/night plankton/reef turtles.
- Fishing state machine `Idle -> WaitingForBite -> Reeling`; bite 2.5-6s; server-derived region from the water hit (`OceanConfig.getRegion`); region-weighted `rollFish(luck, region)` over **14 fish** (original 4 + 10 new) using `ExplorationConfig.Rarity` weights (deeper pools hold rarer fish) with rod x Serenity luck stacking; crosshair raycast requires first hit `FishingZone` inside `FishingBounds`; cast ray ignores boats/collectibles/hotspots; boat casts require speed < 3 studs/s and cancel > 4.0; timing bar minigame; tool luck effects.
- Journal (`J`) tabs and discovery banner; Fast Travel (`T`) with server-owned positions/yaw and 3s cooldown; `TravelCameraController` aligns camera on arrivals/visits/respawns; `TravelTransitionController` adds the cozy full-screen travel fade with respawn/jump fallback. Destinations are Farm, Homestead (own gate approach), Market Plaza, Mountain Cliff, Coast & Pier, and Ferry Landing; `"shelter"` remains a server alias for `"homestead"`.

### Tools, land, Ferryman (Phase 4)

- Three tool lines × three tiers (`ToolsConfig`): Watering Can 1.5×/2.0×/2.5× with Tier 3 radius 13 AoE; Fishing Rod 1.0×/1.35×/1.8× luck + sweet-spot bonuses; Forage Basket 1.0×/1.3×/1.75× luck with 20%/40% double drops.
- Land zones: Cliffside Terrace (+6 plots, 300c + 4 Driftwood, `(52, 6.1, -78)`), Coastal Orchard (+8 plots, 650c + 3 Moon Shell, 1.15× growth, `(-56, 1.8, -86)`), deed signposts, fences hidden on claim, dynamic persistent plots.
- Ferryman: **minute roulette** ? every 60s while away a 25% roll summons him (first spin 60s after start); while docked the roulette pauses until departure (5/7.5/10 min). Visit tiers: Mythic 5 min (20%, 1.8??2.25?, Koi Pond + Moonlit Orchid), Rare 7.5 min (35%, 1.6??2.0?, Koi Pond + Wind Chime), Uncommon 10 min (45%, 1.4??1.8?, Moonlit Orchid + Wind Chime). 3 featured goods per visit, rare stock with rarity pills, dock `(13, 0.4, -194)`, prompt radius 18 (24 trade), live countdown modal, docked HUD pill (Phase 6). Special stock concepts (not implemented) live in `docs/FERRYMAN_SPECIAL_STOCK_CONCEPTS.md`.
- Schema v5 for Tools/UnlockedZones.
- Schema v7 added LockedItems + Onboarding; schema v8 (ocean rework) adds `Boat.Tier` and `Settings.SailCoveIdeaSeen`.

### Atmosphere, serenity, social (Phase 5)

- 24-minute day (`AtmosphereConfig.DayLengthSeconds = 1440`), five presets (`Dawn/Morning/Noon/Golden Hour/Night`), four weather states (`Clear/Overcast/Rain/Coastal Storm`), server clock; client lighting/fog/haze/rain/clouds/wind/lightning/thunder; rain waters plots; lamps follow `night OR rain` with softened daytime-rain scale.
- Serenity: rest near own shelter still 6s, base 4.5 charge/s + 0.07 per comfort (cap 220), decay 2.2/s after 8s grace; tiers Calm (charge 25, comfort 0), Cozy (55, 40), Serene (85, 80) with growth/luck/double-drop buffs applied server-side.
- Social: visits, privacy Everyone/Friends/Nobody, blocked visitors, neighbour list, guestbook with 50-entry cap; Phase 6 hardens host-leave/disconnect cleanup and owner/visitor guards.
- Schema v6 for Settings/Guestbook.

---

## 9. Engineering decision log

1. **Shared GridMath** prevents client/server snapping desync; axis-aligned cell footprints; 90/270 swaps width/depth; positive steps clockwise.
2. **Server-authoritative placement/move** — client previews only; server recomputes footprint, bounds, overlap, capacity, ownership; `MoveFurniture` updates grid/rotation atomically preserving UID/lit state.
3. **Shared FurnitureModels** keep ghost and world geometry identical.
4. **Per-player shelter zones** in one shared server lane grid (`WorldLayout` 3×4, x=250, z start -142, spacing 142); `WorldLayout` owns exclusions/anchors.
5. **Shelter behind the pad** so the full build grid stays usable; shelter scale 2.05× for avatar doorway clearance.
6. **Raised timber planters** avoid z-fighting and support ground raycasting.
7. **SpecialMesh spheres** for leaves/roots because Roblox Ball parts render at min-axis diameter.
8. **Fixed-size SurfaceGui signs** on physical timber boards, raised clear of avatar height, facing their approach paths (double-sided on pass-through gates/signposts/deeds/farm/stands); version attributes rebuild stale generated models at runtime.
9. **Server Tools for held items** so other players see them; cosmetic only; harvested crops use a hip-welded model for the Phase 6 fix.
10. **DataService in-place migration**; sanitize instead of reset; in-memory fallback without clobbering DataStore data.
11. **Runtime-object cleanup** on init/rebuild to avoid duplicates from saved Studio Play sessions.
12. **Warm palette** (cream panels, sand strokes, sage buttons, charcoal text, gold accents, violet mutation, sky-blue move highlight).
13. **Onboarding economy injection** breaks the EconomyService ↔ OnboardingService require cycle while keeping coin awards through EconomyService.
14. **Settings allowlist + throttled client writes** keep persistence server-authoritative while sliders feel instant locally.
15. **Pooled FX/sound** with hard caps (12 popups, fixed particle anchors, SFX pool) and silent asset failures keep frame/console cost low.
16. **Lite vs High** is client-only visual scaling (particles, pop-ins, sway); gameplay authority and persistence never depend on it.
17. **Admin pass** is session-only and server-only; passcode is never replicated, logged, or documented in client/UI code.

---

## 10. Bugs found and fixes made

### Historical fixed (summary)

- Farm plots sinking/z-fighting → raised timber planters + ground raycast; crop leaves invisible → SpecialMesh; coin HUD formatting; floating stand signs → fixed-size SurfaceGui physical boards; vendor names/fallback; growth timer rounding; mature crop highlight/glow; hotbar seed/crop icons; number-key selection; holdable item Tools; sell quantity/sell-all; mobile tap through UI; tent front panel; carpentry stand facing/vendor Bram; grass build pads.
- Phase 3–5 fixes: larger doorway-safe shelter scale, solid shelter walls with open doorway, panoramic window/door collision fix, coin reserve, mutations, market plaza layout, stair/pathway geometry, signposts outside expansion fences, deed checks at sign position, brass can radius, rain keeps can tier, serenity refreshes `MatureAt`, fishing latency/pointer casts, accurate block list/privacy end-visit, responsive UI scaling, touch/gamepad build controls, stable Ferryman countdown, rare-row overlap, readable weather labels, wrapped toasts, lighting/fog compatibility, rain under roofs, lamp chains, gables, palm trunks, canopies, held-tool grips, grounded expansion platforms, removed `Terrain:Clear`/duplicate zones.
- Third bug report (`413f7b4`): NaN/Infinity guards, DataService session-lock/retry fixes, spaced shelter rows, ground raycast filtering, touchable seats, expanded beach/terrain/night lighting groundwork, social privacy/guestbook fixes, responsive/mobile UI fixes, world visual cleanup.

### Phase 6 fixes

- **Held harvest near head** → replaced hand Tool geometry with invisible Tool + hip-welded `HeldHarvestCosmetic` model and full lifecycle cleanup (visual check pending).
- **Thin ClientSnapshot/default snapshot** after schema v7 → default snapshot and `applySnapshot` include `LockedItems` and `Onboarding`; SettingsController extends to mixed types.
- **Require cycle** EconomyService ↔ OnboardingService resolved via injected economy service and direct-credit fallback.
- **Duplicate `local Utils` shadow** in `ShelterService` removed.
- **Guestbook prompt** now names host and carries owner attributes; guestbook target cleared on visit end/host leave/block.
- **Host-leave stale visiting state** fixed with deferred syncs; open Social/guestbook modal and Build Mode exit on client.
- **Dark night shelter interiors** fixed with interior hanging lanterns in all tiers plus brighter Night preset and extra registered lamps.
- **Rough terrain transitions** smoothed (step 2.43→1.40 mean, p90 8.43→4.36).
- **Expanded beach vs South Crag** preserved via west seaward notch around the crag trail.
- **Post-Phase 6 recording pass:** replaced overlapping terrain layers with a clean non-overlapping tiled heightfield; split Farm and Homestead travel with own-gate arrival; added full-screen travel fade and respawn/jump fallback; raised/reoriented/double-sided every signboard and gate board (audit-verified facing, fixed Homestead beam clip, deed/farm clearance, stall posts, ferry thickness/centering); brightened bought campfires (5.0/24) and paper lanterns (3.6/18); phone-style menu/Achievements app details below.

### Open

1. **Held-harvest visual placement** — code complete; needs Studio eyeball across avatar scales (hip offset may need a small tweak).
2. **Two-player live-server pass** — visit/disconnect/guestbook/Build Mode cleanup hardened; needs two real players on a live server.
3. Visual QA items in section 12 (interior lantern light spill, night lamp balance, beach/notch framing, terrain look, modal/boarding card layout on small screens, popups/sound feel).

---

## 11. Controls

| Action | Input |
| --- | --- |
| Move / look | WASD / mouse |
| Jump | Space |
| Tend plot / forage node / stands | E near target |
| Cast / reel fishing | E or click near water/from a still boat; Space/click timing bar |
| Boat dock / summon / dock boat | C, BOAT HUD pill, BOAT DOCK prompt, or Phone Boat & Chart app |
| Select hotbar item | click, 1–9, satchel filter pills |
| Open Phone menu | MENU button |
| Journal / Travel / Social / Workshop / First person / Mute | J / T / V / U / P / M (or Phone apps) |
| Controls & Guide | H, ? button, or Phone Guide app |
| Toggle Build Mode | B, Phone Build app, or DONE [B] in build bar |
| Place furniture | left-click / tap |
| Rotate ghost | R, ROTATE button, gamepad R1 |
| Move mode | G, MOVE button, gamepad move binding |
| Pickup mode | X, PICK UP button, gamepad Y |
| Cancel move / exit Build Mode | Esc / B / right-click |
| Close modal | X, Esc, or click outside |
| Guide close / open | H toggles; Esc/X/outside closes |

Proximity prompts map to gamepad X. Build bar provides touch controls on mobile; Guide swaps to touch instructions when `TouchEnabled`.

---

## 12. Testing status and known risks

### Verified automatically

- `luau-compile` (full bytecode compile): all `.luau` files compile with no register-limit errors.
- `luau-lsp analyze` with Roblox definitions + sourcemap: 0 errors/warnings.
- `rojo sourcemap` and `rojo build default.project.json -o SaltpineCove.rbxlx`: succeed.
- `rg "opencode-trim" src`: no matches.

### Needs interactive Studio verification (`docs/PHASE6_TESTING.md`)

- Settings toggles/sliders/graphics/protect persistence across rejoin; Admin pass (coins/top-up/walk speed/rate limit/session reset/no passcode exposure).
- Selling Stand lock buttons, individual-sell rejection, upgrade-material protection, Sell All summaries; lock persistence.
- Ferryman docked pill click/countdown, Travel ready badges, plot inspection card (mutated/ready/growing/watered), Brass Can AoE ring.
- Build move mode (hover highlight, ghost lift, rotate, atomic move, cancel/restore, UID/lit preserved), comfort delta pill, visit-end/build-zone exit cleanup.
- SFX mix/pitch/ducking, popups/particles caps, High pop-ins/sway, Lite reductions, modal/button tweens.
- Satchel filters + continuous planting; Controls & Guide keyboard/touch; Phone menu open/apps/scroll/transitions; Build app closes Phone, fires once, keeps Build Mode active, never reopens Achievements; Achievements app mark/claim/dismiss/persistence; TRAVEL [T] ready pill.
- Held-harvest hip placement and cleanup.
- Night interior lanterns/light spill and roof/window look; extra lamps; expanded beach/west notch vs South Crag; terrain smoothing feel; Shelter Lane sign/chat overlap.
- Schema v7->v8 migration (real old profile or simulated save) and malformed-field sanitation.
- **Two-player live-server pass:** visit, privacy/block, guestbook, host leave/disconnect mid-visit, Build Mode during visit end, concurrent farming/selling/building, independent saves/settings/locks/onboarding.

### Known risks to watch

- Interior PointLight `Shadows=false` with range 22–24 spills through walls/roof slightly; confirm it reads cozy rather than washed out, and confirm `ScaleTo(2.05)` does not scale PointLight Range on your Studio version.
- Held-harvest hip offset may need a small tweak for very small/tall avatars or R15 packages.
- Move mode hides the original locally via client transparency/parenting; confirm it restores correctly on failed/cancelled moves and after server rejection.
- `MerchantStateSync` payload fields are `Docked`, `DepartAt` (epoch), `Visit`, `Featured`, `Rare`; keep UI countdown aligned with epoch time.
- Settings slider throttling must flush the latest value on release/leave so fast drags persist.
- `GraphicsQuality` Lite changes only visuals; ensure rain/mist half-rate changes restore cleanly on High.
- Onboarding reward claims are server-validated; if future services add `markStep`, require `OnboardingService` carefully to avoid cycles.
- UI layout on small/touch screens: Phone panel and its app grid must scale/scroll cleanly; Settings panel must scroll with new sections; satchel filter row must not clip slots; travel fade must never remain opaque or block input after a rapid sequence.
- Build Mode entry from Phone Build relies on the 0.25s input guard; confirm touch taps do not immediately place/exit furniture on the same tap.
- Dismissing starter goals now only flips the persisted Dismissed flag/chip text; the Achievements panel remains viewable when explicitly opened.

---

## 13. Recommended next steps

1. Rebuild clean with `.\scripts\test-latest.ps1` and run the **Phase 6 & two-player checklist** (`docs/PHASE6_TESTING.md`).
2. In Studio, check the held-harvest hip cosmetic across avatar sizes and adjust the weld offset if needed.
3. Run a live 2-player pass for visit, guestbook, host leave/disconnect, Build Mode teardown, and independent persistence.
4. Eyeball night shelter interiors/roof lighting, extra lamps, expanded beach notch, terrain tiling, Travel fades, and every raised sign from both approaches.
5. Eyeball Phone menu layout/scroll/app switches, Build app handoff, Achievements claims/dismiss, and brighter shop campfire/lantern pools at night.
6. Fix any runtime/visual findings, rerun parse/typecheck/build, then commit/push `main` excluding local artifacts and unrequested deliverables.

---

## 14. Important files and APIs

- Server: `AdminService`, `OnboardingService`, `DataService` (schema v8/UpdateSetting), `BoatService`, `OceanBuilder`, `EconomyService` (`isUpgradeMaterial`, lock/protect, feedback), `ShelterService` (`MoveFurniture`, visitor guards), `ShelterBuilder` (yard + interior lanterns), `EquipService` (held-harvest cosmetic), `SocialService` (host-leave cleanup), `init.server.luau`.
- Shared: `Types.luau`, `Net.luau`, `OnboardingConfig.luau`, `SoundConfig.luau`, `AtmosphereConfig.luau`, `WorldLayout.luau`, `ToolsConfig.luau`, `LandConfig.luau`, `ShelterConfig.luau`.
- Client: `SettingsController`, `SoundController`, `FeedbackController`, `UIController` (Phone menu + Achievements), `TravelTransitionController`, `InteractionController`, `BuildController`, `AtmosphereController`, `MusicController`, `init.client.luau`.
- Useful APIs: `DataService.getData/waitForData/onPlayerDataLoaded/forEachLoadedPlayer/UpdateSetting`; `InventoryService.add/remove/count/has/sync`; `EconomyService.spendCoins/addCoins/getCoins/canSpend/getMinimumCoins/isUpgradeMaterial/fireWorldFeedback`; `OnboardingService.markStep/getState/sync/setEconomyService`; `ShelterService.getState/MoveFurniture` via remote; `UIController.getShelterState/getBuildSelectedItemId/isBuildMode/setBuildMode/setBuildToggleHandler/openPanel/closePanel/setBuildComfortPreview/setBuildMoveActive/setBuildMoveHandler/getPlot/getToolTier`; `SoundController.start/play/getGroup`; `SettingsController.get/set/onChanged/apply`; `Net.on/fireClient/fireServer/handleFunction`.

---

## 15. Recent commit history

```text
413f7b4 Fix third bug report: economy, social, mobile UI, and world polish
7906dd8 Expand the valley and move the settlement areas apart
c46768c Add rain mist, now-playing ticker, and first-person view
a6fd7f1 Open the south shore into a sea with animated breakers
7e2645d Expand the mountain into a populated, walkable range
871020e Turn lamps on in rain and brighten daytime showers
c109d76 Polish the farmyard, market stalls, and shelter yards
98c6f55 Clarify expansion deed signs and move them outside the fence
31bd336 Collapse HUD actions into a dropdown menu
1acd167 Expand and heighten the mountain cliff
6596602 Refine README and clear market layout overlaps
ebd0f23 Harden block terrain coverage and layout per audit
e6ca054 Restore a saved crop when its free plot is reused
cebe400 Soften terrain edges with an organic exclusion boundary
5682544 Add natural block terrain and smooth area transitions
aab0c19 Fix play-test visual bugs: vendor nameplates, vendor fallback, shelter layout, satchel sizing
c31e8fd Fix code-review findings across fishing, persistence, economy, and social
727bd59 Face arrivals toward their destination
```

Earlier Phase 1–4 commits: see `git log --oneline` or the legacy summary in prior handoffs.

Legacy Volleyball project: branch `legacy/volleyball-legends`, tag `legacy-volleyball-legends`; `main` is Saltpine Cove.

---

## 16. Phase 6 & two-player verification checklist (quick reference)

Full detail with per-feature checks is in [`docs/PHASE6_TESTING.md`](docs/PHASE6_TESTING.md).

- [ ] Settings toggles, sliders, Graphics Quality, Protect Upgrade Materials persist and take effect live.
- [ ] Admin Pass grants/refills/walk speed, rate-limits wrong entries, stays session-only, and never exposes the passcode to clients.
- [ ] Locked items reject single sells and Sell All; upgrade materials protected dynamically; summaries accurate; locks persist.
- [ ] Ferryman docked pill, Travel ready badges, plot card (mutation/timer/watered), Brass Can AoE ring.
- [ ] Build Move mode (`G`/touch/gamepad): highlight, lift, rotate, atomic move, cancel/restore, comfort preview pill, clean exit.
- [ ] Sound mixer/pitch/ducking, missing-SoundId silence, popups/particles caps, High-only pop-ins/sway, Lite reductions, modal/button tweens.
- [ ] Satchel filters/hotkeys, continuous planting, Controls & Guide (`H`/`?`, touch-aware), Phone menu apps/scroll/transitions, Build app handoff, Achievements mark/claim/dismiss/persist, TRAVEL [T] ready pill.
- [ ] Terrain tiling looks seamless; Farm vs Homestead travel and outside-gate arrival; full-screen travel fades + respawn fallback; all signboards raised/facing correctly; brighter shop campfire and paper lantern glow.
- [ ] Held-harvest hip cosmetic visible on select and fully cleaned on switch/deselect/death/respawn/leave.
- [ ] Schema v7->v8 migration preserves data and sanitizes malformed new fields (Boat tier clamp, SailCoveIdeaSeen boolean).
- [ ] **Two-player live server:** visit/privacy/block, guestbook, host leave/disconnect mid-visit (toast, teleport home, modal/draft clear, Build Mode exit, fishing cancel), independent concurrent farming/selling/building, no guest edits to host shelter, independent persistence.

---

## 17. Final cautions

- Always run parse + typecheck + build after edits; never commit `opencode-trim` placeholders.
- Do not commit `Skyline/`, `BUG_REPORT.md`, PDF bug reports, `SaltpineCove.rbxlx`, `sourcemap.json`, or analyzer logs unless the user explicitly asks.
- Keep the admin passcode only in server code; never place it in client/shared config, comments, docs, or remotes.
- Do not save a Studio Play session over the place file and assume it matches source; rebuild with `.\scripts\test-latest.ps1`.
- If you change bootstrap order, keep `OnboardingService.setEconomyService(EconomyService)` before any onboarding claim and initialize `SettingsController`/`SoundController` before UI/FX.
- Re-check held-harvest placement and night interior lantern lighting in Studio after any avatar, tool-pose, or shelter-scale change.
