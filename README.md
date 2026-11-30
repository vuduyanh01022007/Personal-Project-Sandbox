# 🌲 Saltpine Cove

A cozy seaside homestead on Roblox. Farm a small plot by the water, build and
upgrade a cabin, then wander the pine-covered mountain and the tide line for
forage, fish, and rare finds.

Saltpine Cove is a **single-player-first, server-authoritative** farming and
shelter-building game. Progress is persistent, the economy is earned, and the
world is designed to be a calm place you return to rather than a grind.

> **Status:** Phase 2 MVP implemented — farming, economy, persistence, shelter
> tiers, Build Mode, furniture placement, Comfort, and the Carpentry shop.

---

## Design pillars

- **Cozy, not idle.** Short, satisfying sessions: plant, water, harvest, sell,
  improve. No punishing timers.
- **A place of your own.** Your plot and cabin are yours to shape, from the
  first campfire to a cliffside homestead.
- **The cove rewards curiosity.** The mountain and the sea hide forage, fish,
  and rare discoveries worth writing down.
- **Earned progression.** Tools, land, and upgrades come from play, not from a
  shop button.

## Core loop

```text
clear soil → plant seeds → water & wait → harvest
      → sell at the cove → buy seeds → expand plot & cabin
      → explore mountain/sea for rarer goods
```

---

## Phase 1 — what is in the build

- **Rojo project** with shared/server/client boundaries and `--!strict` Luau.
- **Central networking** (`Net.luau`) with one RemoteEvent per channel and a
  RemoteFunction for the initial snapshot.
- **Versioned persistence** (`DataService`) with retries, 120s autosave,
  `PlayerRemoving` saves, `BindToClose`, and an in-memory fallback when Studio
  API access is disabled.
- **Unified inventory** (`InventoryService`) and **economy**
  (`EconomyService`): buy seeds, sell one crop, sell a typed quantity, sell all
  of one crop, or sell every crop at once.
- **Farming loop** (`FarmingService`): plot discovery, ownership, planting,
  watering, timestamp-based growth, offline growth, harvesting, and procedural
  crop visuals.
- **Auto-generated test layout** when missing: a 2×3 raised-planter farm grid,
  Seed Shop and Selling Stand with physical wooden signboards, and two vendors
  loaded from public Roblox avatars.
- **Cozy UI built in Luau**: coin HUD, satchel hotbar, seed shop modal, selling
  modal, and toast notifications.
- **Holdable items**: seeded burlap pouches, harvested plant bundles, and a
  copper watering can, equipped as server-owned Roblox Tools.

### Starting state

```text
Coins: 100
Satchel: 3x Coastal Turnip Seeds, 1x Copper Watering Can
Farm: 6 soil plots
Shelter: Canvas Camp Tent · 12x12 build grid · 8 furniture slots
```

### Crops

| Crop | Grow time | Seed | Sell | Watered growth |
| --- | --- | --- | --- | --- |
| Coastal Turnip | 30s | 10c | 18c | 1.5× |
| Mountain Mint | 60s | 25c | 46c | 1.5× |
| Sea Lavender | 120s | 55c | 110c | 1.6× |
| Golden Tea Leaf | 240s | 120c | 260c | 1.75× |

Watering accelerates the remaining growth time. The server derives stage and
ready time from `PlantedAt` / `WateredAt` timestamps, so crops also grow while
the player is offline.

---

## Phase 2 — what is in the build

- **Three shelter tiers** with procedural visuals and larger build grids:
  Canvas Camp Tent (12x12, 8 furniture), Pine Mountain Cabin (16x16, 18), and
  Sea-View Coastal Cottage (20x20, 32).
- **Shared deterministic grid math** (`GridMath`) used by both the client ghost
  and server validation: 2-stud cells, rotation, footprint occupancy, bounds,
  and overlap checks.
- **Six cozy furniture pieces**: campfire, paper lantern, cedar lounge chair
  with a functional Seat, tea table, woven rug, and herb drying rack.
- **Server-authoritative placement and pickup** with inventory checks, furniture
  caps, occupancy validation, and Uid-based save records.
- **Build Mode** (`B`): grid overlay, translucent sage/coral ghost preview,
  `R` rotation, click-to-place, `X` pickup mode, and full cleanup on exit.
- **Interactive furniture**: campfires/lanterns toggle light and fire effects;
  the state persists. Chairs can be sat in.
- **Carpentry & Shelter Shop**: furniture purchases and tier upgrades with
  expandable coin/material recipes.
- **Comfort score** in the HUD, derived from placed furniture.
- **Per-player shelter zones** placed beside the farm, with all progress saved
  through the existing versioned DataStore profile.

The Shelter update bumps the profile schema to **v2** and migrates old Phase 1
shelter data safely.

---

## Roadmap

### Phase 2 — Modular Shelter Building & Cozy Placement *(implemented)*
- Cabin upgrades and modular wall/roof pieces
- Grid-snapping furniture placement with rotation and validity preview
- Campfires and other functional shelter items

### Phase 3 — Mountain & Sea Exploration
- Biome spawn nodes on the mountain and along the coast
- Foraging and fishing with rarity tables
- Discovery journal for rare findings

### Phase 4 — Expanded Progression
- Tool tiers: better watering cans and hoes
- Land expansion: unlock coastal and cliffside plots
- Traveling merchant with dynamic prices

### Phase 5 — Atmosphere, Polish & Cozy Social
- Dynamic weather and day/night lighting
- Ambient soundscapes
- Serenity/rest mechanics
- Visiting friends' plots

Phase 1 data already reserves `Shelter` and `Journal` so these phases can extend
the schema without a reset.

---

## Tech stack

| Piece | Choice |
| --- | --- |
| Engine | Roblox |
| Language | Luau (`--!strict`) |
| Project sync | [Rojo](https://rojo.space/) |
| Persistence | `DataStoreService`, versioned profiles, retry + fallback |
| Architecture | Server-authoritative state; client sends validated intents |

## Project structure

```text
default.project.json               Rojo project definition
src/
  shared/
    Types.luau                     PlayerData, PlotState, ShelterState, Defs
    Net.luau                       remote plumbing
    Config/
      ItemsConfig.luau             master item registry (seeds/crops/tools/furniture)
      CropsConfig.luau             crop growth / prices / stages
      ShelterConfig.luau           shelter tiers, grids, caps, recipes
      FurnitureConfig.luau         furniture stats, comfort, interactions
    Utils/
      GridMath.luau               shared snapping/rotation/bounds/overlap math
    Models/
      FurnitureModels.luau         shared procedural furniture + ghost models
  server/
    init.server.luau               bootstrap + snapshot handling
    Services/
      DataService.luau             DataStores, migrations, autosave
      InventoryService.luau        item counts and sync
      EconomyService.luau          coins, seed shop, selling, furniture purchases
      FarmingService.luau          plots, growth, harvesting, visuals
      EquipService.luau            held seed pouches, plant bundles, copper can
      ShelterBuilder.luau          tier/pad/carpentry-stand procedural models
      ShelterService.luau          zones, placement, pickup, upgrades, lights
  client/
    init.client.luau               client bootstrap
    Controllers/
      UIController.luau            HUD, hotbar, build bar, shelter shop
      InteractionController.luau   plot ProximityPrompt intents
      BuildController.luau         ghost preview, rotation, placement, pickup
  assets/                          future models, sounds, images
```

## Data schema (v2)

```lua
{
    SchemaVersion = 2,
    Coins = 100,
    Inventory = { seed_turnip = 3, tool_watering_can = 1, furn_campfire = 1 },
    Plots = {
        -- ["plot_1"] = { SeedId = "seed_turnip", PlantedAt = 1760000000, WateredAt = 1760000005 }
    },
    Shelter = {
        Tier = 1,
        PlacedItems = {
            -- ["uid"] = {
            --     Uid = "uid", ItemId = "furn_campfire",
            --     GridX = -2, GridZ = 1, Rotation = 0,
            --     State = { IsLit = true },
            -- },
        },
    },
    Journal = {}, -- reserved for Phase 3
}
```

---

## Getting started

Requirements: Roblox Studio and the [Rojo Studio plugin](https://rojo.space/docs/).

```powershell
# One-click: rebuild a clean place and open it in Studio
.\scripts\test-latest.ps1

# Live-sync while editing
.\scripts\serve.ps1
```

Manual equivalents:

```powershell
# Build a place file
.tools/rojo/rojo.exe build -o SaltpineCove.rbxlx

# Or live-sync into Studio
.tools/rojo/rojo.exe serve
```

After a saved Play session, use `test-latest.ps1` instead of opening the old
place directly; it rebuilds from source and removes stale runtime objects.

Open the built place (or connect the Studio plugin to the running server) and
press **Play**. The server prints `Phase 2 server ready` when the world is live.

For DataStore persistence in Studio, enable **Game Settings → Security → Enable
Studio Access to API Services**. If it is off, the game runs with in-memory
profiles for that session and logs a clear warning — the farming loop still
works.

See [`docs/PHASE1_TESTING.md`](docs/PHASE1_TESTING.md) and
[`docs/PHASE2_TESTING.md`](docs/PHASE2_TESTING.md) for verification checklists.

## Controls

| Action | Input |
| --- | --- |
| Move / look | `WASD` / mouse |
| Jump | `Space` |
| Tend plot (plant, water, harvest) | `E` near a plot |
| Open Seed Shop | `E` at the seed stand |
| Open Selling Stand | `E` at the sell stand |
| Open Carpentry & Shelter Shop | `E` at the carpentry stand |
| Select seed or watering can | click a hotbar slot, or press `1`–`9` |
| Toggle Build Mode | `B` or the Build HUD button |
| Rotate placement ghost | `R` |
| Toggle Build Mode pickup | `X` |
| Exit Build Mode | `B` (or `Esc`) |
| Close modal | `X` or click outside the panel |

## Conventions

- The server owns coins, inventory, crops, and plot state. Clients request
  actions; the server validates and replicates results.
- Tunable numbers live in `src/shared/Config`, never hard-coded in systems.
- Save schemas are versioned and migrated, never silently reset.
- Build output (`*.rbxlx`), local tooling (`.tools/`), and `sourcemap.json` stay
  out of git.

---

## Known issues

- The held harvested-plant bundle can still sit awkwardly near the avatar's
  head/bouquet. It is tracked for a follow-up held-model/grip pass; it does not
  affect planting, harvesting, selling, or Phase 2 placement.

---

## Legacy

The previous project in this repository (a Volleyball Legends prototype) is
preserved on the `legacy/volleyball-legends` branch and the
`legacy-volleyball-legends` tag. `main` is Saltpine Cove.
