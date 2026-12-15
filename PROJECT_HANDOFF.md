# Saltpine Cove — Project Handoff

**Repository:** Saltpine Cove (see the remote below for the checkout location)
**Remote:** `https://github.com/vuduyanh01022007/Personal-Project-Sandbox.git`
**Branch:** `main`
**Latest code commit:** see `git log -1`
**Previous milestones:** `30bf0c3` Phase 2, `dfcf9c7` initial handoff
**Status:** Phases 1-5 are implemented, typecheck clean, and build clean. The latest Studio play-test passes with no script errors. Two-player social visits still need a live-server pass.
**Clean test build:** rebuild with `.\scripts\test-latest.ps1`, or `rojo build -o SaltpineCove.rbxlx`.

### Third bug report fixes

- Economy/save integrity: NaN/infinity guards in `MerchantService`, `InventoryService`, and `EconomyService`; `DataService` no longer steals active session locks, retries loads, releases locks on early leave, and skips autosave while leaving.
- Shelter/farm/land: spaced shelter rows and filtered shelter ground raycasts; seats touchable; Brass watering radius 13; deed checks use the sign position; claimed fences hide per client; waiting crops auto-restore when a plot frees; rain keeps the owner's can tier; Serenity refreshes MatureAt; furniture hides Ferryman-only goods.
- Social/fishing: accurate block/unblock state with a Blocked Players list; privacy changes end disallowed visits; walking home ends visits; neighbour guestbook stands open that book; latency-tolerant and synchronized fishing marker; cast always replies; pointer casts; GUI-inset and touch-ray fixes.
- UI/mobile: responsive panel scaling, scrolling satchel, touch/gamepad rotate and pickup buttons, larger travel/workshop panels, stable Ferryman countdown, fixed rare-row overlap, readable weather phase labels, wrapped/non-overlapping toasts.
- World visuals: removed Atmosphere so Lighting fog works, rain hides under roofs, resized koi pond, connected lamp chains, solid house gables, smooth palm trunks, proper stretched canopies, corrected held-tool grips and orchid bloom, grounded expansion platforms and spawn pad, removed Terrain:Clear and duplicate ExpansionZones.

### Expanded valley layout

- Added `shared/Config/WorldLayout.luau` as the single source of truth for the
  farm, market square, shelter neighbourhood, shared trail, terrain extent, and
  scattered-scenery exclusions.
- Baseplate is now **1400x1400** and block terrain reaches **680 studs**. The
  farm, market, and shelter district stay perfectly flat; outside them the
  meadow rises gently and keeps climbing with distance from the settlement.
- Market square moved north to `(0, 0, 180)` on a 96x46 raised plaza with a
  timber gate, avenue of hedges, benches, planters, and a north workshop apron.
- Shelter lots moved to a flat **3x4 neighbourhood** at `x = 250`, `z = -142`,
  with 142-stud spacing, a gate, a sand lane grid, orchard shade, and groves.
  The farm-to-shelter trail now reaches the district.
- Added a cherry/birch orchard east of the farm, a wider farm fence with gates,
  and a market gate sign. The Ferryman boat now berths beside the pier end,
  with a docked-only **FERRYMAN** sign and a new **Ferry Landing** travel point.

### Weather lighting

- Trail, market, and pier lamps now follow `night OR rain`, not night alone.
  Daytime rain uses a softened lamp scale (0.38) so overlapping point lights do
  not wash out the sand plaza; night rain stays at full brightness.
- The client lifts ambient and brightness during daylight rain with a smooth
  dawn/dusk window, so a morning shower reads as bright overcast instead of
  midnight. Fog, clouds, rain, and wet haze still sell the weather.
- `AtmosphereState.IsRaining` and `AtmosphereConfig.lampsActiveAt` keep the
  server and client in agreement.

### Homestead polish

- Farm: gravel cross-path and cobbled spawn landing, plank **SALT PINE FARM**
  sign with a seed bench, scarecrow, water barrel, crates, compost bin, and
  corner flower beds. Plot frames gained a slate apron, corner posts, and a
  `PlanterVersion` attribute so saved plots rebuild cleanly.
- Market: every stall now carries a woven entry mat, scalloped fabric valance,
  stocked counter (seed sacks or produce baskets), chalkboard specials, crates,
  and a warm awning lantern. Stock and mats sit on the raised plaza top.
- Shelter: each yard gets a **HOMESTEAD** entry gate, stepping stones, mailbox,
  split-log bench, flower box, and corner bushes. Landscaping stays outside the
  build pad so the furniture grid is untouched.

- Grew the reference cliff from an ~82×68-stud base to **124×96 studs** and
  raised the six-tier summit from 49 to **81 studs**, keeping the same stepped
  silhouette, east-face stairs, waterfall, pond, and mossy grass ledges.
- Face-block rows/columns, boulder counts, moss, rim rocks, and ledge tufts now
  scale with tier size so the larger walls keep the original chunky density.
- Ledge trees, ferns, base boulders, and the original mountain forage nodes moved
  to the new exposed rings; the nodes sit on tiers 1, 2, 3, 4, and 6.
- Added a small mountain **range**: North Peak (four tiers), South Peak, East
  Peak, and Southeast Peak, all with climbable east-face stairs and ledge trees.
- Added gravel paths from the entrance and farm sign to the main stairs, around
  the basin, and out to every satellite peak. Three new mountain forage nodes
  bring the total to eight.

### Block terrain + naturalized map

- `TerrainBuilder.luau` builds the meadow from randomly sized cubes: ~16-stud
  coarse cells with jittered width/depth, varied heights, a finer detail layer,
  and scattered boulders. Gameplay areas stay flat and the height field ramps
  over a 72-stud blend zone, with a low step band around every flat area.
- Scenery now follows block tops (`surfaceAt`) and spawns across the full map;
  tree/bush/flower counts were raised.
- Baseplate is 768×768, shelter lots use a 3-wide lane grid, and Lighting is set
  to Voxel so Studio no longer prompts for a lighting migration.

### Play-test visual fixes (post code review)

- Shrunk the vendor nameplates (120×30, raised 2.5 studs) so they no longer cover the stall sign or the vendor's head.
- Added a procedural blocky vendor fallback (`shared/Models/VendorModels.luau`); the market and carpentry stall stay populated if `CreateHumanoidModelFromUserIdAsync` fails.
- The satchel panel now auto-sizes on both axes; the bottom slot row is no longer clipped on short viewports.
- Baseplate is 768×768 and shelter lanes wrap into a 3-wide grid (12 lots); scenery exclusion matches the new meadow.

### Phase 5 play-test fixes (`28ace35`, `727bd59`)

- Widened the market plaza to 64 studs and spaced the three stalls 24 studs apart, so vendor nameplates and prompts no longer overlap.
- Moved the expansion farms away from the coast, made `LandService` honour `LandConfig.PlotSpacing`, and added a stone rim to the Coastal Orchard.
- Rebuilt the farm-to-market fork 24 studs east of the planters, shortened the kerbs around it, and filled the join with a rounded pad so no trail clips a plot frame.
- Added `TravelCameraController` so the camera faces forward after travel, visits, and respawns; corrected the Homestead and Mountain yaws and resolved `Shelter & Guestbook` to the player's own lane.
- Hid the stock avatar nameplate on the carpentry vendor so it no longer overlaps the custom `Bram / Carpenter` board.
- `TravelCameraController` now swings the camera behind the character after travel, visits, and respawns. The server publishes an `ArrivalYaw` hint, so shelter arrivals and visits face the shelter and guestbook rather than the empty meadow.

### Phase 3 session changes

- **Biomes:** `ExplorationService` generates `Workspace.ExplorationZones` with a compact terraced **Mountain Cliff** (6 stacked rock ledges, stepped waterfall, 5 nodes, giant broadleaf trees, palms, pines) and a **Coastal Shore & Pier** (beach, `SeaWater` tagged `FishingZone`, pier, 5 nodes).
- **Mountain cliff:** modelled after the reference — now a **124×96-stud base** with six stacked tiers rising **81 studs**, Cobblestone faces with pale rims, deep grass tops/mossy bands, oversized round broadleaf trees, palms, pines, boulders, and a segmented waterfall into a round pond. The east face, stairs, pond, and waterfall stay on the original approach. Stone stairs reach every ledge. `Workspace.Terrain:Clear()` removes older terrain.
- **Items:** 12 discoverable items across Mountain/Coast forage and Fish, plus the starter **Bamboo Fishing Rod** (`tool_fishing_rod`). Rarities are Common/Uncommon/Rare/Mythic with weighted tables and optional `luckMultiplier`.
- **Journal:** `JournalService` records `{ DiscoveredAt, Count }` per item, syncs to the client, and fires `DiscoveryUnlocked` for first finds. DataService v4 migrates legacy boolean journals and grants the rod to existing players.
- **Fishing:** server-owned `Idle → WaitingForBite → Reeling` state machine with a 2.5–6s bite, plausible-timing checks, distance/anti-exploit monitoring, and a client timing minigame with a local bobber/line.
- **UI:** Journal HUD button + `J` modal (Mountain/Coast/Fish tabs, rarity pills, found counts, mysterious hints), gold first-discovery banner, and a unified Selling Stand for crops/forage/fish/rare finds with “Sell All Goods”.
- **Solid scenery:** lamp bases/posts, tree trunks, bushes, mountain rocks, trail signposts, and pier rails now block movement. Leaves, canopies, wildflowers, forage-node visuals, and furniture remain non-collidable so players cannot snag on decoration or get trapped indoors.
- **Fishing rod hold fixed:** the rod model is shorter, properly scaled, and angled forward via `Tool.Grip` instead of standing straight up through the camera. The stray white "LineGuide" pole was removed.
- **Physical signposts:** the floating `BillboardGui` labels are gone. `MOUNTAIN CLIFF` and `COAST & PIER` are cream lettering panels on the actual timber boards, with the signs turned to face the farm approach.
- **Fishing only on water:** the client raycasts the crosshair against the whole world and requires the first hit to be the `FishingZone` water; sand, pier deck, rails, and props reject the cast. `FishingCast` now sends the bobber point, and the server re-checks its downward surface, reach, and water tag before starting the bite.
- **Smooth coast:** the beach and sea bed now use `SmoothPlastic` instead of the rippled Sand/Slate textures, with a wet-sand strip and a soft foam line at the shore.
- **Organized lanterns:** 14 trail lamps line the beach promenade (8) and both sides of the pier (6). They register with `EnvironmentService.registerNightLamp`, so they share the existing day/night glow.
- **Chill jazz BGM:** `MusicController` shuffles and crossfades a **soft, slow,
  instrumental-only** playlist (`Chill Jazz`, `Piano Bar Jazz`, `Palm Beach`,
  `Smooth Nylons`, `Deep Blue Jazz`, `Hotel Lobby`, `Smooth Elevator Operator`,
  `Smooth Jazz Nights`) through `SoundService`; per-track Gain trims keep the
  level gentle. `M` mutes/unmutes. No funk, swing, vocals, drums-forward, or
  upbeat tracks are used. Full credits and YouTube Music links:
  `docs/JAZZ_PLAYLIST.md` / `.csv`. The bottom-right **now-playing** chip shows a
  spinning record with the title and artist; long names scroll as a slow ticker.
- **First-person view:** `PerspectiveController` toggles `Player.CameraMode`
  between Classic and LockFirstPerson with `P` or the HUD menu's View entry. It is
  client-only and does not affect movement or gameplay.
- **POV mist:** `AtmosphereController` drifts two soft particle layers around the
  camera during rain and storms, with a short lingering haze after the rain ends.
- **Tree variety:** `src/shared/Models/TreeModels.luau` builds round broadleaf, wide/tall broadleaf, spruce, palm, birch, cherry blossom, maple, dead tree, berry bush, and fern models. EnvironmentService scatters them across the meadow, ExplorationService uses them on the cliffs and beach, and palms line the coast.
- **Fast travel:** `TravelConfig` and the new `TravelService` back a `T` HUD panel for Homestead, Market Plaza, Mountain Cliff, and Coast & Pier. The server owns arrival points, enforces a 3s cooldown, and cancels fishing before pivoting the character.
- **Phase 4 progress (this session):**
  - `ToolsConfig` + `ToolService`: 3 tiers x 3 lines, upgrade validation, pure stat
    getters, auto-spawned `Workspace.WorkshopBench`, `U` key + prompt.
  - `LandConfig` + `LandService`: Cliffside Terrace (+6 plots) and Coastal Orchard
    (+8 plots, 1.15x growth), deed signposts, fence barriers removed on claim,
    dynamic plot registration with persistent plot saves.
  - `MerchantConfig` + `MerchantService`: 60s initial delay, then 300s docked / 120s away, procedural
    ferry + Ferryman at the pier, 3 boosted-demand items per visit, rare rotated
    stock with stock limits, live countdown UI.
  - `DataService` schema v5 with `Tools` and `UnlockedZones`; old profiles migrate.
  - Tool effects applied in farming (speed + AoE), fishing (luck + sweet spot),
    and foraging (luck + bonus drops).
- **Phase 5 progress (this session):**
  - `AtmosphereConfig` + `AtmosphereService`: authoritative 24-minute clock,
    five lighting presets, four weighted weather states, rain auto-watering,
    dynamic `Atmosphere` fog/haze, and day/night lamp control.
  - `AtmosphereController`: client lighting, procedural rain streaks, clouds, ambience, thunder,
    weather toasts, and the HUD clock/weather chip.
  - `SerenityConfig` + `SerenityService`: shelter rest detection, still/sit
    charging, decay grace, and three comfort-gated buff tiers. Growth, fishing
    luck, foraging luck, and double drops are applied server-side.
  - `SocialService` + `ShelterService` guestbook stand: neighbour list, privacy
    (`Everyone` / `Friends` / `Nobody`), per-player visits, anti-griefing, and
    persistent guestbook entries.
  - `DataService` schema v6 with `Settings` and `Guestbook`; old profiles
    migrate in place.
- **Docs:** see [`docs/PHASE5_TESTING.md`](docs/PHASE5_TESTING.md) for Phase 5 verification, [`docs/PHASE4_TESTING.md`](docs/PHASE4_TESTING.md) for Phase 4, and [`docs/PHASE3_TESTING.md`](docs/PHASE3_TESTING.md) for Phase 3.

### Session 3 changes (current working tree)

- **Shelter scale + grids:** shelter buildings are scaled 2.05× so an average avatar fits through the doors. Tier grids are now 16×16 / 24×24 / 28×28 with 12 / 28 / 48 furniture caps, and `GridMath.GRID_SIZE` is 3. Furniture models are scaled 1.35× to match.
- **Solid shelter collision:** all shelter walls, floors, decks, roofs, windows, and posts are collidable with an open doorway. The building is repositioned to sit 10 studs behind the pad edge, so porches no longer cover the build grid.
- **Cottage front fixed:** the panoramic window no longer overlaps the doorway; the doorway is a clear 4-stud (8.2-stud scaled) opening.
- **Shelter moved:** first zone is now at `x = 116` with 92-stud lane spacing, connected to the farm by a dirt trail.
- **Coin safety floor:** `EconomyConfig.MinimumCoins = 75`. Profiles are clamped to it on load; furniture and shelter upgrades cannot spend below it. Seeds remain the recovery path.
- **Crop mutations:** each crop rolls a mutation chance at planting, shows a violet aura, and harvests into a separate mutated item (`crop_<name>_mutated`) worth 2.5×. Mutated harvests get their own satchel slot and Selling Stand row.
- **Market plaza:** Seed Shop, Selling Stand, and Carpentry stand moved to a shared plaza around `(36, 0, 96)`, connected by trails from the farm and shelter.
- **EnvironmentService:** procedural pines/broadleaf trees, bushes, wildflowers, trail/market hanging lamps, and a 24-minute day/night cycle (8 min morning, 8 min noon, 8 min night). Lamps glow at night. No automatic lights on the shelter/build lot. Trails and scenery measure the actual ground with a raycast (the Studio surface can report `Y = 1`), so nothing is buried. Ambient music now lives in the client-side jazz `MusicController`.
- **Schema v3 → v4:** `Plots.*.IsMutated` added earlier; Phase 3 changes `Journal` to entries and adds `tool_fishing_rod` to existing inventories.

---

### Last session fixes (`1854de0`)

- **Tent:** removed the black blocking front interior panel; tent now has an open front, a dark back wall, a rolled front flap, and sits on the grass pad.
- **Carpentry stand:** rotated 180° to face the farm/spawn so its physical CARPENTRY signboard and prompt are visible. Added `CarpentryVersion = 2` so old saved stands rebuild automatically.
- **Carpentry vendor:** added **Bram the Carpenter**, public Roblox avatar user ID `156`, with a name tag and R15 idle animation, behind the stand.
- **Build lot:** all shelter pads changed from dark dirt/wood to plain **Grass** matching the baseplate, retaining the stone/Slate border.

These fixes are in code but the new visuals/interactions still need an interactive Play test.

---

## 1. What this game is

Saltpine Cove is a cozy seaside homestead game on Roblox:

- Farm a small plot beside the cove.
- Upgrade from a tent to a cabin to a coastal cottage.
- Furnish a personal build yard.
- Explore the mountain trail and coastal pier for forage, fish, rare finds, and journal discoveries.
- Later phases add land expansion, tool tiers, weather, social visits, and serenity.

The game is designed to be **single-player-first**, but the architecture is server-authoritative and per-player where practical.

Project pillars: cozy not idle, a place of your own, exploration rewards curiosity, earned progression.

---

## 2. Current project status

### Phase 1 — implemented and tested by the user

- Rojo project with shared/server/client boundaries.
- Strict Luau (`--!strict`) across all modules.
- Server-authoritative economy, inventory, farming, persistence.
- Versioned DataStore profiles, autosave, save-on-leave, BindToClose fallback.
- Seed shop, selling stand, planting/watering/growth/harvest loop.
- Cozy programmatic UI.
- Raised planter plots with offline-safe timestamp growth.
- Procedural crop visuals.
- Holdable item Tools (seed pouch, harvested plant bundle, copper watering can).
- Shopkeeper and seller NPCs using public Roblox avatars.
- Physical wooden stand signs.
- Number-key hotbar selection.
- Per-crop sell 1 / custom quantity / sell all controls.

### Phase 2 — implemented, built, awaiting full interactive verification

- Three shelter tiers and procedural visuals.
- Grid-snapped furniture placement and pickup.
- Build Mode with a translucent ghost, rotation, grid overlay, and capacity.
- Six furniture items with comfort scores.
- Comfort HUD.
- Carpentry & Shelter Shop with Furniture and Shelter tabs.
- Furniture purchase and shelter tier upgrades.
- Persistent furniture placements, rotations, and campfire/lantern lit states.
- Per-player shelter zones.

### Implemented in later phases

- Phase 4: tool tiers, land expansion, traveling merchant.
- Phase 5: dynamic weather, serenity, visiting friends.

---

## 3. Held harvested plant model

### Held harvested plant still sits awkwardly near the avatar’s head/bouquet

The bug was reported multiple times. The bundle now uses an explicit lowered
`Tool.Grip = CFrame.new(0, -0.35, 0)` so it stays clear of the head. Re-verify
in Studio after avatar or tool-pose changes.

**Historical state before the grip fix (commit `b55a3c7`):**

- The held plant is created by `src/server/Services/EquipService.luau` in `buildHarvestBundle`.
- The bundle was lowered to a base around `CFrame.new(0, -0.82, -0.62)` relative to the Handle and given smaller, more open leaves.
- It still visually appears around the character’s head/shoulder when selected in the user’s screenshots.
- The avatar is wearing a large red/black bouquet accessory at the head, which occupies the same screen space and makes the issue more obvious. The user said the bouquet is part of the avatar and should be ignored.

**Likely next fixes to investigate:**

1. The equipped Tool pose raises the right arm; the `Handle` is at the hand. The model may be correct but the hand itself is near the head.
2. Do not keep trying to move geometry only. Inspect `Tool.Grip`; try an explicit grip offset/rotation.
3. Consider bypassing the Tool grip entirely for the held plant:
   - Build the plant as a model with a root part.
   - Weld the root to `Character.RightHand` with a `Weld`/`Motor6D` and an explicit `C0`/`C1`.
   - Store/clean it up on selection change, respawn, and death.
4. Another option is to dramatically offset the tool/handle down/outward or rotate the plant horizontally away from the face.
5. Test while the right arm is in the tool hold animation, and with a large head accessory equipped.

Do not remove the bouquet/normalize the avatar. The problem should be solved in our held model/grip.

---

## 4. Environment and tooling

### Required tools already downloaded under `.tools/` (git-ignored)

- Rojo: `.tools/rojo/rojo.exe` (v7.7.1)
- Luau LSP: `.tools/luau-lsp/luau-lsp.exe` (v1.70.1)
- Roblox API type definitions: `.tools/luau-lsp/globalTypes.d.luau`
- Luau compiler: `.tools/luau/luau-compile.exe`

### Important commands

From the repo root:

```powershell
# Clean rebuild and open the latest place in Studio
.\scripts\test-latest.ps1

# Live-sync source into an open Studio place
.\scripts\serve.ps1
```

Rojo serve endpoint: `localhost:34872`.

### Typecheck command used successfully

```powershell
.\.tools\rojo\rojo.exe sourcemap -o sourcemap.json
$out = .\.tools\luau-lsp\luau-lsp.exe analyze --sourcemap=sourcemap.json --definitions="@roblox=.tools/luau-lsp/globalTypes.d.luau" --platform=roblox src 2>&1 | Out-String
"TypecheckExit=$LASTEXITCODE"
$out
```

At handoff: **TypecheckExit=0**, all **48** Luau files parse, and `rojo build` succeeds.

### Parse check

```powershell
Get-ChildItem -Recurse -File src -Include *.luau | ForEach-Object {
  & .\.tools\luau\luau-compile.exe --only-parse $_.FullName
}
```

### Build

```powershell
.\.tools\rojo\rojo.exe build -o SaltpineCove.rbxlx
```

`SaltpineCove.rbxlx` is a local build artifact and is git-ignored. Always prefer rebuilding from source rather than trusting a saved Studio Play session.

### Studio persistence

Studio → **Game Settings → Security → Enable Studio Access to API Services**.

If disabled, DataService falls back to in-memory profiles and logs a warning. Gameplay still works; persistence does not.

---

## 5. Repository / module map

```text
default.project.json
scripts/
  test-latest.ps1        clean build + open Studio
  serve.ps1              Rojo live sync

src/
  shared/
    Types.luau           PlayerData, PlotState, ShelterState, ItemDef, etc.
    Net.luau             centralized remotes
    Config/
      CropsConfig.luau
      ItemsConfig.luau
      ShelterConfig.luau
      FurnitureConfig.luau
      EconomyConfig.luau
      EnvironmentConfig.luau
      TravelConfig.luau
      ToolsConfig.luau
      LandConfig.luau
      MerchantConfig.luau
    Utils/
      GridMath.luau
    Models/
      FurnitureModels.luau
  server/
    init.server.luau
    Services/
      DataService.luau
      InventoryService.luau
      EconomyService.luau
      FarmingService.luau
      EquipService.luau
      ShelterBuilder.luau
      ShelterService.luau
      EnvironmentService.luau
      JournalService.luau
      ExplorationService.luau
      FishingService.luau
      TravelService.luau
      ToolService.luau
      LandService.luau
      MerchantService.luau
  client/
    init.client.luau
    Controllers/
      UIController.luau
      InteractionController.luau
      BuildController.luau
      FishingController.luau
      MusicController.luau
  assets/
docs/
  PHASE1_TESTING.md
  PHASE2_TESTING.md
  PHASE3_TESTING.md
  PHASE4_TESTING.md
  JAZZ_PLAYLIST.md
  JAZZ_PLAYLIST.csv
README.md
```

### Server bootstrap order (`src/server/init.server.luau`)

1. `Net.init()`
2. `DataService.init()`
3. `JournalService.init()`
4. `EnvironmentService.init()`
5. `ExplorationService.init()`
6. `FishingService.init()`
7. `TravelService.init()`
8. `EconomyService.init()`
9. `FarmingService.init()`
10. `ToolService.init()`
11. `LandService.init()`
12. `MerchantService.init()`
13. `EquipService.init()`
14. `ShelterService.init()`
15. Register `DataSync` after services.
16. Register `GetSnapshot` RemoteFunction.

This order matters: `JournalService` registers its data-loaded sync before the snapshot; `ExplorationService` must build `FishingZone` tags before `FishingService`; `TravelService` needs `FishingService` to cancel casts; `ExplorationService` registers its lanterns with `EnvironmentService` after the day/night arrays exist; `EnvironmentService` builds market/trails before the economy stands. Farming/Shelter callbacks register before the initial snapshot.

---

## 6. Networking

`Net.luau` creates a folder `ReplicatedStorage.SaltpineCoveNet` with remotes.

### Server → client

- `DataSync` — initial full snapshot.
- `CoinsChanged`
- `InventoryChanged`
- `PlotUpdated`
- `ShelterStateSync` — full shelter state after load/place/remove/upgrade/toggle.
- `Toast` — `(message, tone)`.
- `OpenPanel` — `"Shop" | "Sell" | "Shelter"`.

### Client → server

- `EquipItem` — selected held item ID or nil.
- `PlantRequest`
- `WaterRequest`
- `HarvestRequest`
- `BuySeed`
- `SellCrop`
- `SellAll`
- `BuyFurniture`
- `PlaceFurniture` — `(itemId, gridX, gridZ, rotation)`.
- `RemoveFurniture` — `(uid)`.
- `UpgradeShelter`.

### RemoteFunction

- `GetSnapshot` — initial snapshot; waits for loaded player data.

The server always validates item ownership, coins, capacity, bounds, overlap, rotation, and plot ownership.

---

## 7. Data schema (v6)

```lua
{
    SchemaVersion = 4,
    Coins = 100, -- clamped up to EconomyConfig.MinimumCoins (75) on load
    Inventory = {
        seed_turnip = 3,
        tool_watering_can = 1,
        tool_fishing_rod = 1,
        -- furniture and mutated harvest ids appear after purchase/harvest
    },
    Plots = {
        -- ["plot_1"] = {
        --     SeedId = "seed_turnip",
        --     PlantedAt = ...,
        --     WateredAt = ...,
        --     IsMutated = false,
        -- },
    },
    Shelter = {
        Tier = 1,
        PlacedItems = {
            -- ["uid"] = {
            --     Uid = "uid",
            --     ItemId = "furn_campfire",
            --     GridX = -2,
            --     GridZ = 1,
            --     Rotation = 0,
            --     State = { IsLit = true },
            -- },
        },
    },
    Journal = {
        -- ["forage_sea_glass"] = { DiscoveredAt = 1760000000, Count = 2 },
    },
}
```

### DataService behavior

- DataStore name: `SaltpineCove_PlayerData`.
- Autosave every 120 seconds.
- Saves on `PlayerRemoving` and `BindToClose`.
- Retries loads/saves.
- Uses in-memory profile fallback if Studio API access is disabled.
- Never overwrites existing data with defaults after a failed load.
- `Shelter.PlacedItems` is sanitized: validates ItemId via `FurnitureConfig`, generates missing Uids, normalizes rotation, floors grid coordinates, preserves optional `State.IsLit`.
- `Plots.*.IsMutated` is preserved through load/save.
- `Coins` is clamped up to `EconomyConfig.MinimumCoins` (75) so an old low balance cannot lock a player out of seeds.
- `SCHEMA_VERSION = 4`; Phase 1/2/3 profiles migrate safely.
- `DataService` APIs: `getData`, `waitForData`, `onPlayerDataLoaded`, `forEachLoadedPlayer`, `saveNow`, `init`.
- Shelter data is exposed through `ShelterService.getState(player)` and included in `ClientSnapshot.Shelter`.

---

## 8. Phase 1 implementation summary

### Crops

| Crop | Grow | Seed | Sell | Water multiplier |
| --- | --- | --- | --- | --- |
| Coastal Turnip | 30s | 10c | 18c | 1.5× |
| Mountain Mint | 60s | 25c | 46c | 1.5× |
| Sea Lavender | 120s | 55c | 110c | 1.6× |
| Golden Tea Leaf | 240s | 120c | 260c | 1.75× |

- Starting coins: 100.
- Starting inventory: 3 turnip seeds + 1 copper watering can.
- Growth derives from `PlantedAt`/`WateredAt` timestamps, so offline growth works.
- Watering accelerates remaining growth; watering at different times produces correct ready times.
- Plot ownership is implicit in the player’s saved `Plots` data, reserved in server sessions.
- Harvests add crops; selling supports 1, typed quantity, sell-all-of-crop, and global sell-all.
- HUD hotbar differentiates SEED / HARVEST / TOOL.
- Number keys 1–9 select hotbar/build slots.
- Default Roblox backpack UI is disabled to avoid duplicate bars.

### World test layout

- Farm: 2×3 raised planter grid around spawn, at roughly `x = ±12`, `z = -12 / 0 / 12`.
- Seed Shop: `(-18, 0, 24)`.
- Selling Stand: `(18, 0, 24)`.
- Vendors:
  - Moss / Seed Keeper behind the Seed Shop.
  - Fern / Cove Seller behind the Selling Stand.
  - Loaded from public Roblox user IDs `1` and `16` via `Players:CreateHumanoidModelFromUserIdAsync`.
  - Compact name tags above them.
- Stands and trail signposts have physical wooden boards with fixed-canvas SurfaceGui text, not floating BillboardGui boards.

### Held item Tools

`EquipService.luau` creates server-owned cosmetic Tools based on hotbar selection:

- Seed → small burlap seed pouch with crop-colored tag.
- Harvested crop → crop-specific plant bundle.
- Copper watering can → procedural copper can with spout and rose.

The client sends `EquipItem` whenever selected item changes; the server validates ownership and equips/rebuilds the Tool. Tools are cleaned up on death/respawn and player removal.

The harvest bundle grip was lowered to keep the plant away from the head.

---

## 9. Phase 2 implementation summary

### Shelter tiers (`ShelterConfig.luau`)

| Tier | Name | Grid | Furniture cap | Cost to reach |
| --- | --- | --- | --- | --- |
| 1 | Canvas Camp Tent | 16×16 cells / 48×48 studs | 12 | default |
| 2 | Pine Mountain Cabin | 24×24 / 72×72 | 28 | 250 Coins |
| 3 | Sea-View Coastal Cottage | 28×28 / 84×84 | 48 | 750 Coins |

`UpgradeCost` is stored on the target tier; Recipes are `{ Coins, Items }` so Phase 3 rare materials can be added.
Shelter visuals are scaled 2.05× at build time so the doors clear a standard avatar; furniture models are scaled 1.35× against the 3-stud grid.

### Shelter zones

- `Workspace.ShelterZone` is a **Folder**, not a single pad.
- Each player gets a personal zone model named `Shelter_<UserId>` inside it.
- First lane is at `x = 116`, `z = 0`; lane spacing is 92 studs.
- `ShelterZone` folder is a runtime-generated container.
- On startup, saved runtime zone models in that folder are destroyed; zones are rebuilt from saved data when players load.
- `ShelterBuilder.buildZone` creates:
  - Floor/pad with tier-specific size. **The pad is plain grass** matching the baseplate with a stone border on every tier.
  - Shelter visual behind the pad at `z = halfZ + 4`.
  - `Furniture` folder.
  - `OwnerUserId` and `Tier` attributes.
  - `ShelterZone` CollectionService tag.
- The **Carpentry & Shelter Stand** is a generated model in the market plaza at approximately `(52, 0, 56)`. It faces south toward the farm/trails. It opens the Shelter panel via a ProximityPrompt.
- The stand has a **Carpentry vendor**: avatar user ID `156`, display name **Bram**, role **Carpenter**, behind the counter with a compact name tag. The stand has `CarpentryVersion = 3`; old saved stands are rebuilt.

### Shelter visuals

- Tier 1: pitched canvas tent, wooden stakes, open front, dark back wall, rolled front flap, grass clearing pad. The old black front interior panel has been removed.
- Tier 2: cedar/pine cabin, porch, posts, pitched slate roof, framed windows, chimney.
- Tier 3: whitewashed cottage, wrap-around deck, large panoramic window, overhanging roof, chimney.
- Shelter visual parts are mostly non-collidable; the pad is collidable. Furniture is placed on the pad.

### GridMath

- `GRID_SIZE = 3`.
- `WorldToGrid`, `GridToWorld`, `GetOccupiedCells`, `IsWithinBounds`, `HasOverlap`, `normalizeRotation`, `getRotatedFootprint`.
- Cell coordinates are centered: a 16-cell pad allows indices `-8..7`.
- Positive rotation steps are clockwise visually (`-steps * 90°`).
- Client ghost and server placement use the same module.

### Furniture (`FurnitureConfig.luau`)

| ID | Name | Grid | Price | Comfort | Interaction |
| --- | --- | --- | --- | --- | --- |
| `furn_campfire` | Cozy Campfire | 2×2 | 60 | 15 | ToggleLight |
| `furn_lantern` | Warm Paper Lantern | 1×1 | 35 | 8 | ToggleLight |
| `furn_chair` | Cedar Lounge Chair | 1×1 | 45 | 10 | Sit (Seat part) |
| `furn_tea_table` | Low Tea Table | 2×1 | 55 | 10 | None |
| `furn_rug` | Woven Floor Rug | 2×2 | 40 | 12 | None |
| `furn_herb_rack` | Herb Drying Rack | 2×1 | 75 | 14 | None |

`FurnitureModels.luau` is shared by client and server and builds anchored procedural furniture with an invisible `Root` PrimaryPart. The client uses the same model for the ghost. Server placement adds prompts/effects.

### Build Mode

`BuildController.luau`:

- Toggle with `B` or HUD button.
- Displays grid overlay on the local pad.
- Aim at pad → ghost follows cursor/tap.
- Sage green valid; muted coral invalid.
- `R` rotates 90° clockwise.
- Click/tap places if valid.
- `X` toggles pickup mode; existing furniture is highlighted and clicking removes/refunds it.
- `B`/Esc exits and cleans up ghost, grid, highlight, and RenderStepped connection.
- Farm plot prompts are ignored while Build Mode is active.
- The normal satchel is hidden; Build bar shows owned furniture only, key ticks, capacity, and control hints.
- `UIController.setBuildMode`, `getBuildSelectedItemId`, `getShelterState`, `setBuildToggleHandler` are the integration methods.

### ShelterService

Key functions:

- `getState(player)` → public `ShelterState`.
- `rebuildZone(player, data)` → destroy stale zone, build pad/shelter, respawn furniture.
- `spawnFurniture` → validate occupancy + bounds, build shared model, PivotTo snapped CFrame, add Uid attributes, add lighting/prompt.
- `placeFurniture` → validate item ownership, cap, bounds, overlap; deduct inventory; persist; spawn; sync.
- `removeFurniture` → validate Uid, destroy, remove occupancy, refund inventory, sync.
- `upgradeShelter` → validate next tier/cost/materials, spend coins, increment tier, rebuild zone, sync.
- `toggleFurniture` → prompt-based light toggle, persists `State.IsLit`.
- `ensureCarpentryStand` → creates/reuses stand and prompt.
- `syncState` → pushes full shelter state to client.

Comfort = sum of `ComfortScore` of all placed furniture.

### UI additions

- Comfort badge under Coins HUD.
- `BUILD [B]` button.
- Build Mode bottom bar (furniture-only).
- `Carpentry & Shelter` modal:
  - Furniture tab: name, grid size, comfort, price, owned count, Buy.
  - Shelter tab: current tier, description, grid/capacity/comfort, next tier, cost, Upgrade.
  - Max Tier Reached at tier 3.
- Modal opens from the carpentry stand ProximityPrompt.
- Shelter state updates refresh the modal and build bar.

### Current runtime assumptions / limitations

- One central carpentry stand at `x=60`; player lanes start at `x=126`, step by 84 studs, and wrap into a 3-wide grid (15 lanes) so shelters stay on the baseplate.
- Shelter visuals are mostly non-collidable; furniture is mostly non-collidable except the chair Seat.
- Only the zone owner can toggle their lighted furniture.
- The build pad is east of the farm, not directly beside spawn. Entering Build Mode far away shows a hint toast.
- `Esc` may be consumed by Roblox core UI in some contexts; `B` is the reliable exit.
- Per-player shelter zones are in one server; Phase 5 may extend this to actual visiting.

---

## 10. Engineering decision log

These are the important technical decisions and why they were made.

1. **Single shared GridMath module**
   - Prevents client/server snapping desync.
   - All occupancy and bounds decisions use exact cell keys.
   - Footprints are axis-aligned cell counts; 90/270 swaps width/depth.

2. **Server-authoritative placement**
   - Client sends only `itemId, gridX, gridZ, rotation`.
   - Server recomputes footprint, bounds, overlap, capacity, and ownership.
   - Client ghost is only a preview.

3. **Shared FurnitureModels builder**
   - Client and server use the same procedural model, so ghost shape matches placement.
   - This avoids importing `.rbxm` assets and keeps Phase 2 self-contained.

4. **Per-player shelter zones**
   - PlayerData already stores per-player shelter data.
   - A single shared pad would cause conflicts between players.
   - Zones are lanes at `x = 116 + 92 * lane`.
   - First lane is beside the farm; one central shop stand is shared.

5. **Shelter visual outside the build pad**
   - Furniture placement uses the entire 12/16/20-cell pad.
   - Placing the building on the pad would require blocking shelter footprint cells.
   - The shelter sits behind the pad with enough gap for porch/cottage decks.

6. **Raised planters**
   - Original flat plots z-fought with the baseplate.
   - New plots raycast the ground and use raised timber beds with rims.
   - Legacy `Plot_N` models are upgraded in place.

7. **SpecialMesh spheres for leaves**
   - Roblox `Ball` parts render at `min(Size)` diameter, which made thin leaves invisible.
   - Leaves and plant roots use `SpecialMesh` spheres stretched by part dimensions.
   - This fixed crops rendering as skin-colored balls.

8. **Fixed-size SurfaceGui signs**
   - `TextScaled`/PixelsPerStud produced tiny text.
   - Physical boards use a fixed 800×143 canvas with 62px title and 25px subtitle.
   - Stands carry `StandBuildVersion` and old generated stands are rebuilt.

9. **Server Tools for held items**
   - Selection is client UI state, but the held visual is a server Tool so other players see it.
   - `EquipItem` is sent only when the hotbar selection changes.
   - Tools are cosmetic and carry no gameplay authority.

10. **DataService migration**
    - Schema bumped to 2.
    - Invalid/legacy shelter items are sanitized or dropped.
    - DataStore failure never overwrites real data with defaults.

11. **Player zone stale-object cleanup**
    - Studio Play sessions can save generated runtime objects.
    - On shelter init, stale zone models are cleared; they are rebuilt from data.
    - This avoids duplicate zones and duplicate furniture.

12. **UI styling**
    - Warm cream panels, sand strokes, sage buttons, charcoal text, rounded corners.
    - Physical world signs use the same palette.
    - Build ghost colors reinforce validity.

---

## 11. Bugs found and fixes made

### Fixed

1. **Farm plots sinking/z-fighting into the baseplate**
   - Replaced flat parts with raised timber planters.
   - Ground raycast determines pad height.
   - Legacy Plot_N upgrades.

2. **Coin HUD showed `,100`**
   - Rewrote comma formatting; correct for 100 / 1,000 / 1,234 / 1,000,000.

3. **Crop leaves invisible / turnip looked like a skin ball**
   - Root cause: Ball parts render at minimum axis.
   - Fixed leaves/root/mounds with `SpecialMesh` sphere scaling.
   - Removed the exposed turnip bulb; turnip is now a leafy rosette.

4. **Floating stand name tags**
   - Replaced large BillboardGui stand signs with physical wood boards.
   - Fixed text scaling using FixedSize SurfaceGui.

5. **NPC names disappeared**
   - Restored compact name tags above Moss/Fern; names/roles also on boards.

6. **Growth timer showed many decimals**
   - Rounded with `math.ceil`; durations are integer seconds/minutes.

7. **Mature crops lacked an indicator**
   - Added crop-colored Highlight plus PointLight when mature.
   - Highlight uses AlwaysOnTop for visibility.

8. **Hotbar seeds vs harvested crops looked identical**
   - Seed slots are packet-shaped, sage-tinted, tagged SEED.
   - Crop slots are circular, warm-tinted, tagged HARVEST.
   - Names use base crop names.

9. **Items not switchable by keyboard**
   - Added 1–9/numpad hotbar and Build bar selection with key hints.

10. **No holdable items**
   - Added server Tools: seed pouch, harvest bundle, copper can.

11. **Selling only one/all**
   - Added sell 1, custom quantity TextBox/stepper, per-crop Sell All and global Sell All Crops.

12. **Floating/incorrect stand text**
   - Fixed-size sign canvas; 62px title.

13. **Mobile taps placing through UI**
   - Touch pointer support and GuiButton hit guard.

14. **Tent had a black blocking front panel**
   - Removed the front `TentInterior` panel.
   - Added a dark back wall and a rolled front flap, leaving the entrance open.

15. **Carpentry stand faced away from the player and had no vendor**
   - Rotated the generated stand 180° so the physical sign/prompt face the farm/spawn.
   - Added `CarpentryVersion = 2` and automatic rebuild of older saved stands.
   - Added **Bram** the Carpenter using public Roblox avatar user ID 156, with name tag and idle animation.

16. **Build pad looked like dark dirt**
   - Changed all shelter pads to plain Grass matching the baseplate.
   - Kept the stone/Slate border on every tier.

### Open

1. **Held harvested plant still sits awkwardly near head/bouquet**
   - Not fixed as of `152078d` / latest code `1854de0`.
   - The tent-stand-pad fixes did not touch `EquipService.luau`.
   - See section 3 for next investigation paths.

---

## 12. Testing status and known risks

### Verified automatically

- Luau LSP analysis: 0 type errors.
- All 48 Luau files parse with `luau-compile --only-parse`.
- `rojo build` succeeds.

### Not yet verified interactively (session 3)

- Larger cabin/cottage doorways and interiors (buildings scaled 2.05×; doors ~6 studs wide and ~6 tall).
- Shelter lot at `x = 116` and the new 92-stud lane spacing.
- Solid shelter walls/decks/roofs and the open doorway; verify the avatar cannot walk through walls and that the build pad is fully clear.
- Market plaza layout, stand/vendor facing, and the farm/shelter/market trails.
- Coin reserve behavior at 75 Coins for furniture and shelter upgrades.
- Mutated planting aura, harvest item, separate satchel slot, and separate sell row.
- 24-minute day/night cycle and automatic lamp toggling.
- Scenery placement not blocking play areas.
- Phase 2 items from the previous checklist (build ghost, pickup, furniture interactions, persistence).

### Known risks to check first when continuing

- **Build zone location**: first zone is east of the farm at x=116; verify it is visible and reachable by trail.
- **Shelter scale**: verify the 2.05× buildings do not clip the market plaza or lanes and that avatars read correctly inside.
- **Coin reserve**: verify furniture/upgrade purchases stop at 75 Coins and seeds can still be bought.
- **Mutations**: verify the separate item id, slot, sell row, and 2.5× price.
- **Day/night**: verify hanging lamps toggle at 18:00/06:00 and no lamps sit in the shelter lot.
- **UI layout**: Build bar and shelter modal are new; check for clipping/scroll issues.
- **Grid alignment**: verify ghost and server placement align exactly on the 3-stud grid.
- **Rotation**: verify 90/180/270 footprints and furniture orientation.
- **Carpentry modal**: Buy/Upgrade buttons and tabs.
- **Campfire/lantern**: Fire/PointLight/Neon toggles and persistence.
- **Chair Seat**: clicking sits, and pickup still works.
- **Stale Studio saves**: use `.\scripts\test-latest.ps1`; do not trust a saved Play session.
- **DataStore disabled**: warning + session-only; not a bug.
- **Plant bug**: still open.

---

## 13. Controls

| Action | Input |
| --- | --- |
| Move / look | WASD / mouse |
| Jump | Space |
| Tend farm plot | E near plot |
| Seed Shop | E at seed stand |
| Selling Stand | E at sell stand |
| Carpentry & Shelter Shop | E at carpentry stand |
| Select hotbar item | click or 1–9 |
| Toggle Build Mode | B or Build HUD button |
| Rotate ghost | R |
| Toggle pickup | X |
| Place furniture | left-click / tap |
| Exit Build Mode | B (or Esc where available) |
| Close modal | X button / backdrop click |

---

## 14. Recommended next steps

1. **Run the extended verification** using `docs/PHASE2_TESTING.md` (sections 10–11 cover the coin reserve, mutations, and day/night).
2. Fix any runtime errors found in:
   - Zone spawning and scaled shelter visuals.
   - Market plaza/trail/vendor placement.
   - Build bar/modal UI and 3-stud grid alignment.
   - Coin reserve messaging.
   - Mutation visuals and separate sell rows.
   - Lamp timing and scenery placement.
3. **Fix the held harvested-plant bug** as described in section 3.
4. Commit the session-3 working tree once the interactive pass is clean.
5. After Phase 3 is verified, start Phase 4:
   - Add tool-tier LuckMultiplier hooks and better watering cans/rods.
   - Add land expansion and the traveling merchant.
   - Keep server-authoritative inventory/economy.

---

## 15. Important files and APIs for the next session

- `src/server/Services/ShelterService.luau` — shelter zone/placement/upgrade logic.
- `src/server/Services/ShelterBuilder.luau` — tier visuals, pad, carpentry stand.
- `src/server/Services/EnvironmentService.luau` — scenery, trails, hanging lamps, day/night.
- `src/server/Services/TerrainBuilder.luau` — blocky meadow hills, blended transitions, boulders.
- `src/server/Services/FarmingService.luau` — plots, growth, mutations, harvesting.
- `src/shared/Models/FurnitureModels.luau` — shared furniture + ghost geometry.
- `src/shared/Utils/GridMath.luau` — snapping and occupancy (3-stud cells).
- `src/shared/Config/EconomyConfig.luau` — starting coins and 75-coin reserve.
- `src/shared/Config/EnvironmentConfig.luau` — day/night pacing, lamp/scenery tuning, ambient music ID and volume.
- `src/shared/Config/CropsConfig.luau` — crop mutation chance/multiplier ids.
- `src/client/Controllers/BuildController.luau` — Build Mode.
- `src/client/Controllers/UIController.luau` — HUD, satchel, build bar, shelter modal.
- `src/server/Services/EquipService.luau` — held Tools; plant bug lives here.
- `src/server/Services/DataService.luau` — profile persistence and migration.
- `src/server/init.server.luau` — bootstrap/snapshot.
- `src/shared/Types.luau` — all shared types.
- `src/shared/Net.luau` — remote event names.

Useful APIs:

- `DataService.getData`, `waitForData`, `onPlayerDataLoaded`, `forEachLoadedPlayer`.
- `InventoryService.add/remove/count/has/sync`.
- `EconomyService.spendCoins/addCoins/getCoins/canSpend/getMinimumCoins`.
- `ShelterService.getState`.
- `UIController.getShelterState`, `getBuildSelectedItemId`, `isBuildMode`, `setBuildMode`, `setBuildToggleHandler`, `openPanel`.
- `Net.on`, `Net.fireClient`, `Net.fireServer`, `Net.handleFunction`.

---

## 16. Recent commit history

```text
152078d Update handoff and Phase 2 checklist for latest fixes
1854de0 Fix tent entrance, rotate carpentry stand with vendor, and use grass build pads
dfcf9c7 Add detailed project handoff for next session
30bf0c3 Phase 2: shelter tiers, build mode, furniture, comfort, and carpentry shop
b55a3c7 Hold harvested plant bundle low at chest level
8751463 Lower and compact harvested plant bundle away from the avatar's head
f0f1c51 Add one-click clean build/open and live-sync scripts
64540a5 Refine held seed pouch, copper watering can, and plant bundle models
98e4a1e Fix signboard legibility, restore NPC name tags, round growth timer, add harvest glow
7203193 Add sell-one, custom-quantity, per-crop sell-all, and global sell-all
5795664 Add holdable seed pouches, harvested plant bundles, and copper watering can tools
d2ae6aa Clarify hotbar seeds vs harvested crops with packet icons and category tags
42b9f94 Add 1-9 keyboard hotbar selection with slot hints
f427601 Fix crop leaf rendering and turnip model; replace floating stand signs with wooden boards
8b1872a Polish Phase 1: raised planter plots, richer crop models, vendor avatars, coin formatting
bf44038 Phase 1: server-authoritative farming loop, persistence, economy, and cozy UI
702228b Initialize Saltpine Cove: Rojo scaffold and project README
```

Legacy Volleyball project:

- Branch: `legacy/volleyball-legends`
- Tag: `legacy-volleyball-legends`
- `main` starts fresh with Saltpine Cove.

---

## 17. Final cautions

- Always run typecheck + parse + build after edits.
- Do not save a Studio Play session over the place file and then assume it reflects source.
- The clean test path is `.\scripts\test-latest.ps1`.
- Studio DataStore API access must be enabled for persistence testing.
- The held harvest bundle now uses an explicit lowered Grip; re-check it in Studio after any avatar or tool-pose change.
