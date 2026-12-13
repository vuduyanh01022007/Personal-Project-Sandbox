# 🌲 Saltpine Cove

A cozy seaside homestead on Roblox. Farm a small plot by the water, build and
upgrade a cabin, then wander the pine-covered mountain and the tide line for
forage, fish, and rare finds.

Saltpine Cove is a **single-player-first, server-authoritative** farming and
shelter-building game. Progress is persistent, the economy is earned, and the
world is designed to be a calm place you return to rather than a grind.

> **Status:** Phase 5 implemented — dynamic atmosphere/weather, Serenity buffs,
> neighbour visits, privacy, and the guestbook join the Phase 1–4 homestead.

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
Satchel: 3x Coastal Turnip Seeds, 1x Copper Watering Can, 1x Bamboo Fishing Rod
Farm: 6 soil plots
Shelter: Canvas Camp Tent · 16x16 build grid · 12 furniture slots
Market: Seed Shop, Selling Stand, and Carpentry stand on one plaza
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

### Mutations

Each planted crop has a small mutation chance (14% turnip, 12% mint, 10%
lavender, 8% golden tea). A mutated plant shimmers with a violet aura while it
grows and harvests into a separate item — for example **Mutated Coastal
Turnip** — worth **2.5×** the normal sell price. Mutated harvests get their own
satchel slot and their own row in the Selling Stand.

### Coin safety floor

Every profile is clamped to at least **75 Coins** on load. Furniture purchases
and shelter upgrades can never spend below that reserve, so a player cannot get
locked out of buying seeds. Seeds remain the recovery path and may be bought
down to zero.

---

## Phase 2 — what is in the build

- **Three shelter tiers** with procedural visuals and larger build grids:
  Canvas Camp Tent (16x16, 12 furniture), Pine Mountain Cabin (24x24, 28), and
  Sea-View Coastal Cottage (28x28, 48). Buildings are scaled so an average
  avatar can walk through the doors, and the furniture models are scaled to
  match the 3-stud grid.
- **Solid shelter collision:** walls, floors, decks, roofs, windows, and posts
  are collidable, with a genuine open doorway. The building sits behind a
  10-stud grass gap so the entire build pad stays usable.
- **Shared deterministic grid math** (`GridMath`) used by both the client ghost
  and server validation: 3-stud cells, rotation, footprint occupancy, bounds,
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

The Shelter update bumped the profile schema to **v2**; the world/atmosphere
update adds `Plots.*.IsMutated` and bumps it to **v3**. Old profiles migrate
safely.

---

## World, market & atmosphere

- **Market plaza** at roughly `(36, 0, 96)`: the Seed Shop, Selling Stand, and
  Carpentry & Shelter stand share one dedicated space with vendors. The three
  stalls sit 24 studs apart on a widened 64-stud plaza so their prompts and
  nameplates no longer overlap.
- **The shelter lot moved east** to `x = 116`, leaving a scenic walk from the
  farm. Lane spacing is 92 studs for the larger pads.
- **Day/night cycle:** a 24-minute loop with 8 minutes of morning (06:00–12:00),
  8 minutes of noon (12:00–18:00), and 8 minutes of night (18:00–06:00).
- **Hanging lamps** line the trails and the market. They glow brightly at night
  and go dark at dawn, using fewer fixtures with a wider light range. The
  shelter/build lots intentionally have **no** automatic light sources — players
  buy campfires and lanterns for their own cozy lighting.
- **Trails** form a clean triangle: a straight farm-to-shelter lane plus two
  market branches. The market branch leaves the lane at a rounded fork 24 studs
  east of the farm plots, instead of cutting through the south-east planter
  frame. The shelter-to-market branch runs as one straight lane, and the joins
  are hidden under rounded caps and the plaza lip. Trails, lamps, and scenery are
  placed relative to the measured ground surface, so they sit on top of the
  baseplate instead of inside it.
- **Scenery:** deterministic pines, broadleaf trees, bushes, and wildflower
  clusters are scattered across the map, kept clear of the farm, market, trails,
  and shelter lanes.
- **Ambient music:** a quiet playlist of **soft, slow, instrumental jazz only** from
  public Creator Store tracks — no funk, swing, vocals, drums-forward tracks, or
  upbeat pieces. Tracks shuffle and crossfade through `SoundService`. Press **M**
  to mute or unmute. The annotated track list with YouTube Music links is in
  [`docs/JAZZ_PLAYLIST.md`](docs/JAZZ_PLAYLIST.md).

---

### World terrain

- The playable homestead, market, trails, mountain, and coast stay flat; the
  surrounding meadow is built from **randomly sized cubic blocks** at varied
  heights, widths, and depths (`TerrainBuilder.luau`). Smaller detail blocks and
  rocky boulders carve the slopes, and a distance-blended transition band ramps
  the flat areas smoothly into the hills.
- The world sits on a **768x768** grass baseplate, and shelter lots wrap into a
  3-wide grid so they stay on the plate.

---

## Phase 5 - atmosphere, serenity, and cozy social

- **Living sky:** a server-authoritative 24-minute day (Dawn → Morning → Noon →
  Golden Hour → Night) drives five lighting presets, fog, haze, and trail/market
  lamps.
- **Dynamic weather:** Clear, Sea Mist, Soft Rain, and Coastal Storm rotate with
  weighted timing. Storms bring camera-following rain streaks, dynamic clouds,
  wind, low fog, and occasional lightning/thunder. Rain auto-waters planted crops
  while it falls.
- **Serenity:** rest anywhere on your shelter pad (stand still ~6s or sit) to charge a
  comfort-scaled buff. Tier 1/2/3 boost crop growth, fishing luck, foraging luck,
  and double-drop chance. The HUD chip shows charge and the active benefit.
- **Neighbours & guestbook (`V`):** browse other homesteaders, visit their
  shelter pads, and return home. Privacy supports Everyone / Friends / Nobody,
  visitors cannot farm or build, and every pad has a physical guestbook stand
  with persistent messages.
- See [`docs/PHASE5_TESTING.md`](docs/PHASE5_TESTING.md) for the full checklist.

---

## Phase 4 — progression, land, and the Ferryman

- **Three tool lines** with three tiers each: Watering Can (speed + brass AoE),
  Fishing Rod (luck + wider sweet spot), and Forage Basket (luck + bonus drops).
  Upgrade at the **Workshop Bench** beside the carpentry stand or with **U**.
- **Two expansion zones:** **Cliffside Terrace** (+6 plots, east of the coast at
  `52, -78`) and **Coastal Orchard** (+8 plots, 1.15x growth, west of the coast
  at `-56, -86`). Claim them at their **Land Deed** signposts; plots register
  immediately and persist with normal plot saves. Plots sit in widely spaced
  rows (12/10 and 11/10 studs) with room to walk between planters.
- **Traveling Ferryman:** waits 60s before its first arrival, then docks for
  300s and leaves for 120s. Each visit
  features 3 boosted-demand items (1.5x–2.0x) and rotating rare stock:
  Moonlit Orchid Seed, Bamboo Wind Chime, and Miniature Koi Pond, with per-visit
  stock limits. The modal shows a live departure countdown.
- See [`docs/PHASE4_TESTING.md`](docs/PHASE4_TESTING.md) for the full checklist.

---

## Phase 3 — what is in the build

- **Two generated test biomes** beside the homestead:
  - **Mountain Cliff** — a compact **terraced stone landmark** modelled closely
    after the reference build: six stacked rock ledges (the base ~82×68 studs),
    chunky Cobblestone faces with pale rims, deep green grass tops and mossy
    bands, oversized round broadleaf trees, palms, and pines, plus a stepped
    waterfall and a round pond at the base. Stone stairs climb the east face of
    every tier. The 5 mountain forage nodes sit on exposed grass rings.
  - **Coastal Shore & Pier** — smooth sand beach, smooth `SeaWater`, a wooden
    pier with paired lanterns, rails, 5 coastal forage nodes, and a lantern
    promenade along the beach. The water is tagged `FishingZone`.
- **12 discoverable items** across Mountain Forage, Coastal Forage, and Fish,
  each with a **Common / Uncommon / Rare / Mythic** rarity.
- **Weighted lucky loot:** `rollForage` and `rollFish` accept an optional
  `luckMultiplier` for future tool tiers / Serenity buffs.
- **Server-validated foraging:** node distance, availability, rate limiting,
  item award, journal record, and 30–60s respawns.
- **Relaxing fishing:** server-owned `Idle → Casting → WaitingForBite → Reeling`
  state machine, randomized bite timers, plausible-timing checks, and a cozy
  client timing bar with a local wooden bobber, line, and ripple. Casts only
  succeed on open water; sand, pier decks, and other land reject the line.
- **Fast travel (`T`):** a HUD button and modal for the Homestead, Market Plaza,
  Mountain Cliff, and Coast & Pier. The server owns the safe arrival points and
  cancels any fishing cast when you travel.
- **Discovery Journal (`J`):** Mountain / Coast / Fish tabs, rarity pills, sell
  values, found counts, undiscovered hints, completion indicator, and a gold
  first-discovery banner.
- **Expanded Selling Stand:** sells crops, forage, fish, and rare finds; the
  Sell All button totals every sellable item.
- **Tree variety:** a shared low-poly tree library (`src/shared/Models/TreeModels.luau`)
  grows **round broadleaf**, wide/tall broadleaf, spruce, **palm**, **birch**,
  **cherry blossom**, **maple**, **dead tree**, berry bush, and fern varieties
  across the meadow, mountains, and coast. Trunks are solid; leaves and fronds are
  decorative. Palms line the beach, and cherry/maple/birch mix into the hills.
- **Bamboo Fishing Rod** (`tool_fishing_rod`) is granted to new and existing
  profiles automatically.
- See [`docs/PHASE3_TESTING.md`](docs/PHASE3_TESTING.md) for the verification
  checklist.

---

## Roadmap

### Phase 2 — Modular Shelter Building & Cozy Placement *(implemented)*
- Cabin upgrades and modular wall/roof pieces
- Grid-snapping furniture placement with rotation and validity preview
- Campfires and other functional shelter items

### Phase 3 — Mountain & Sea Exploration *(implemented)*
- Biome spawn nodes on the mountain and along the coast
- Foraging and fishing with rarity tables
- Discovery journal for rare findings

### Phase 4 — Expanded Progression
- Tool tiers: better watering cans, hoes, and fishing rods with `LuckMultiplier`
- Land expansion: unlock coastal and cliffside plots
- Traveling merchant with dynamic prices

### Phase 5 — Atmosphere, Polish & Cozy Social *(implemented)*
- Dynamic weather and five-preset day/night lighting
- Layered ambient soundscapes (birds, crickets, rain, wind, thunder)
- Serenity rest mechanics with comfort-scaled buffs
- Visiting friends' shelters, privacy controls, and a guestbook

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
      CropsConfig.luau             crop growth / prices / stages / mutation
      ShelterConfig.luau           shelter tiers, grids, caps, recipes
      FurnitureConfig.luau         furniture stats, comfort, interactions
      EconomyConfig.luau           starting coins, minimum coin reserve
      EnvironmentConfig.luau       day/night pacing, lamp and scenery tuning
      ExplorationConfig.luau       rarities, forage tables, biome hints, respawns
      FishingConfig.luau           fish species, rarity weights, minigame tuning
      TravelConfig.luau            fast-travel destinations and arrival yaw
      ToolsConfig.luau             three tool lines x three tiers
      LandConfig.luau              expansion zones, costs, plot layouts
      MerchantConfig.luau          Ferryman schedule, demand, rare rotation
      AtmosphereConfig.luau        clock, five lighting presets, four weather states
      SerenityConfig.luau          rest radius, charge/decay, three buff tiers
    Utils/
      GridMath.luau               shared snapping/rotation/bounds/overlap math
    Models/
      FurnitureModels.luau         shared procedural furniture + ghost models
      TreeModels.luau              shared low-poly tree/bush/fern library
  server/
    init.server.luau               bootstrap + snapshot handling
    Services/
      DataService.luau             DataStores, migrations, autosave
      InventoryService.luau        item counts and sync
      EconomyService.luau          coins, seed shop, selling, furniture purchases
      FarmingService.luau          plots, growth, harvesting, visuals
      EquipService.luau            held seed pouches, plant bundles, copper can, rod
      ShelterBuilder.luau          tier/pad/carpentry-stand procedural models
      ShelterService.luau          zones, placement, pickup, upgrades, lights
      EnvironmentService.luau      scenery, trails, hanging lamps, day/night cycle
      TerrainBuilder.luau          blocky hills, transition rim, boulders
      JournalService.luau          discovery records, first-discovery events
      ExplorationService.luau      biomes, forage nodes, respawns, validation
      FishingService.luau          fishing state machine, loot rolls, rewards
      TravelService.luau           validated fast-travel requests
      ToolService.luau             tool tiers, upgrade validation, live stat getters
      LandService.luau             deed signposts, zone barriers, plot registration
      MerchantService.luau         Ferryman cycle, demand sales, rare stock limits
      AtmosphereService.luau       authoritative clock, weather scheduler, rain watering
      SerenityService.luau         rest detector, charge/decay, buff attributes
      SocialService.luau           visits, privacy, anti-griefing, guestbook
  client/
    init.client.luau               client bootstrap
    Controllers/
      UIController.luau            HUD, hotbar, journal, travel, selling, shelter UI
      InteractionController.luau   plot + forage ProximityPrompt intents
      BuildController.luau         ghost preview, rotation, placement, pickup
      FishingController.luau       cast prompt, bobber/line, timing minigame
      MusicController.luau         soft jazz playlist, crossfade, M mute toggle
      AtmosphereController.luau    client lighting, rain, ambience, thunder
  assets/                          future models, sounds, images
```

## Data schema (v6)

```lua
{
    SchemaVersion = 4,
    Coins = 100, -- clamped up to EconomyConfig.MinimumCoins (75) on load
    Inventory = {
        seed_turnip = 3,
        tool_watering_can = 1,
        tool_fishing_rod = 1,
        furn_campfire = 1,
    },
    Plots = {
        -- ["plot_1"] = {
        --     SeedId = "seed_turnip",
        --     PlantedAt = 1760000000,
        --     WateredAt = 1760000005,
        --     IsMutated = false, -- optional rare harvest roll
        -- }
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
    Journal = {
        -- ["forage_sea_glass"] = { DiscoveredAt = 1760000000, Count = 3 },
    },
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
press **Play**. The server prints `[SaltpineCove] Server ready` when the world is live.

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
| Forage a node | `E` near a Mountain/Coast forage node |
| Cast / reel fishing | `E` or click near water with the rod selected; `Space`/click on the timing bar |
| Open Discovery Journal | `J` or the Journal HUD button |
| Open Fast Travel | `T` or the Travel HUD button |
| Open Tool Workshop | `U` or the Workshop HUD button, or `E` at the Workshop Bench |
| Mute / unmute jazz BGM | `M` |
| Select seed or watering can | click a hotbar slot, or press `1`-`9` |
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
