# 🌲 Saltpine Cove

**A cozy, server-authoritative seaside homestead for Roblox.**

Farm a small plot by the water, build and furnish a cabin, then wander the pine-covered mountain and the tide line for forage, fish, and rare finds. Saltpine Cove is designed to be a calm place you return to — short, satisfying sessions instead of a grind.

> **Status:** Phases 1–5 are implemented. Automated parsing, type analysis, and `rojo build` are clean. The live-server two-player visit pass and the held-harvest cosmetic remain on the polish list.

---

## Contents

- [At a glance](#at-a-glance)
- [Quick start](#quick-start)
- [Controls](#controls)
- [The homestead loop](#the-homestead-loop)
- [Crops & mutations](#crops--mutations)
- [Market & economy](#market--economy)
- [Shelter & Build Mode](#shelter--build-mode)
- [Mountain, coast & fishing](#mountain-coast--fishing)
- [Progression](#progression)
- [Atmosphere, serenity & neighbours](#atmosphere-serenity--neighbours)
- [World layout](#world-layout)
- [Architecture](#architecture)
- [Data schema (v6)](#data-schema-v6)
- [Project structure](#project-structure)
- [Testing & QA](#testing--qa)
- [Troubleshooting](#troubleshooting)
- [Status & roadmap](#status--roadmap)
- [Docs & credits](#docs--credits)

---

## At a glance

| | |
| --- | --- |
| **Genre** | Cozy farming, homestead building, light exploration |
| **Platform** | Roblox (PC, mobile, gamepad) |
| **Players** | Single-player-first; persistent neighbour visits and guestbooks |
| **Persistence** | Versioned DataStore profiles, session-locked, autosaved |
| **Architecture** | Server-authoritative state; clients send validated intents |
| **Language** | Luau with `--!strict` |
| **Project sync** | [Rojo](https://rojo.space/) |
| **Current schema** | **v6** |
| **Starting balance** | **100 Coins**, 3 Coastal Turnip Seeds, three starter tools |
| **World** | 768×768 baseplate, flat gameplay zones, block-built meadow hills |

### Design pillars

- **Cozy, not idle.** Plant, water, harvest, sell, improve — no punishing timers.
- **A place of your own.** Your plot and shelter are yours to shape, from a first campfire to a cliffside homestead.
- **The cove rewards curiosity.** The mountain and sea hide forage, fish, and rare discoveries worth writing down.
- **Earned progression.** Tools, land, and upgrades come from play, not from a shop button.

---

## Quick start

### Requirements

- [Roblox Studio](https://create.roblox.com/)
- [Rojo](https://rojo.space/) (the repo expects the local binary at `.tools/rojo/rojo.exe`)
- The [Rojo Studio plugin](https://rojo.space/docs/) for live sync

### One-click build and play

```powershell
# Rebuild a clean place from source and open it in Studio
.\scripts\test-latest.ps1
```

Then press **Play** in Studio. The server prints:

```text
[SaltpineCove] Server ready: farming, expansion, atmosphere, serenity, and neighbour visits are live.
```

### Live sync

```powershell
# Start Rojo on localhost:34872, then connect the Studio plugin
.\scripts\serve.ps1
```

### Persistence in Studio

Enable **Game Settings → Security → Enable Studio Access to API Services** to use real DataStores. If it is off, the game runs with in-memory profiles for that session and logs a clear warning — farming, building, and selling still work, but nothing persists.

> Always rebuild with `test-latest.ps1` after a saved Play session. A Studio-saved place can contain generated runtime objects that no longer match the source.

---

## Controls

| Action | Input |
| --- | --- |
| Move / look | `WASD` / mouse |
| Jump | `Space` |
| Tend a plot (plant, water, harvest) | `E` near a plot |
| Open Seed Shop | `E` at the seed stand |
| Open Selling Stand | `E` at the sell stand |
| Open Carpentry & Shelter Shop | `E` at the carpentry stand |
| Open the HUD menu | **MENU** button — Build, Journal, Travel, Workshop, Social, and View |
| Open Tool Workshop | `U`, the Workshop entry in the HUD menu, or `E` at the Workshop Bench |
| Forage a node | `E` near a mountain or coast node |
| Cast / reel fishing | `E` or click near water; `Space` or click on the timing bar |
| Open Discovery Journal | `J` or the Journal HUD button |
| Open Fast Travel | `T` or the Travel HUD button |
| Open Neighbours / Guestbook | `V` |
| Mute / unmute jazz | `M` |
| Toggle first-person view | `P` or the View entry in the HUD menu |
| Select a hotbar slot | Click a slot, or press `1`–`9` |
| Toggle Build Mode | `B` or the Build HUD button |
| Place furniture | Left-click / tap with Build Mode active |
| Rotate placement ghost | `R`, the **ROTATE** build-bar button, or gamepad `R1` |
| Toggle pickup mode | `X`, the **PICK UP** build-bar button, or gamepad `Y` |
| Exit Build Mode | `B` (or `Esc` where available) |
| Close a modal | `X` or click outside the panel |

Proximity prompts also map to gamepad **X**.

---

## The homestead loop

```text
clear soil → plant seeds → water & wait → harvest
      → sell at the cove → buy seeds → expand plot & cabin
      → explore mountain/sea for rarer goods
```

### Starting state

```text
Coins:   100
Satchel: 3× Coastal Turnip Seeds, Tin Watering Can, Bamboo Rod, Woven Reed Basket
Farm:    6 raised soil plots
Shelter: Canvas Camp Tent · 16×16 build grid · 12 furniture slots
Market:  Seed Shop, Selling Stand, Carpentry & Shelter, Workshop Bench
Travel:  Homestead, Shelter & Guestbook, Market Plaza, Mountain Cliff, Coast & Pier, Ferry Landing
```

### How farming works

- Six shared raised planters sit around spawn at `x = ±12`, `z = -12 / 0 / 12`.
- A gravel cross-path and cobbled landing connect the beds. The farmyard also has a hand-painted **SALT PINE FARM** sign, scarecrow, seed bench, water barrel, crates, and compost bin.
- The server derives growth from `PlantedAt` / `WateredAt` timestamps, so crops keep growing while you are offline.
- Watering accelerates the remaining growth by the crop's water multiplier.
- Harvests go into the satchel as separate crop items. Mutated harvests get their own slot and their own Selling Stand row.
- The Artisan Brass Can waters adjacent unwatered plots owned by the same player.

### Coin safety floor

Every profile keeps a **75-Coin reserve** for non-recovery purchases. Furniture, shelter upgrades, tool upgrades, land, and Ferryman purchases cannot spend below it. Seeds are the recovery path and may be bought down to zero.

Legacy profiles below schema v3 receive a one-time floor on load; current profiles are never silently refilled.

---

## Crops & mutations

| Crop | Grow time | Seed | Sell | Watered growth | Mutation chance |
| --- | ---: | ---: | ---: | ---: | ---: |
| Coastal Turnip | 30s | 10c | 18c | 1.5× | 14% |
| Mountain Mint | 60s | 25c | 46c | 1.5× | 12% |
| Sea Lavender | 120s | 55c | 110c | 1.6× | 10% |
| Golden Tea Leaf | 240s | 120c | 260c | 1.75× | 8% |
| Moonlit Orchid | 300s | 120c | 280c | 1.8× | 10% |

The **Moonlit Orchid** is sold only by the Ferryman.

A mutated plant shimmers with a violet aura while it grows. It harvests into a separate item — for example **Mutated Coastal Turnip** — worth **2.5×** the normal sell price.

---

## Market & economy

The market is a raised **64×34-stud** plaza centred at roughly `(36, 0, 96)`.

| Stall | Position | Vendor | What it does |
| --- | --- | --- | --- |
| Seed Shop | `(-28, 0, 180)` | Moss · Seed Keeper | Buy seeds and starts |
| Selling Stand | `(0, 0, 180)` | Fern · Cove Seller | Sell crops, forage, fish, and rare finds |
| Carpentry & Shelter | `(28, 0, 180)` | Bram · Carpenter | Buy furniture and upgrade the shelter |
| Workshop Bench | `(0, 0, 208)` | — | Upgrade the three tool lines |

The stalls are spaced 28 studs apart, and the Workshop Bench sits on the north apron behind the row so its prompt never overlaps the Selling Stand or carpentry counter. Vendor names live on the physical timber signboards; there are no duplicate floating nameplates. Each stall has a woven entry mat, scalloped awning valance, warm lantern, chalkboard specials sign, crates, and stocked counter.

### Selling

The Selling Stand buys every sellable category. You can:

- sell one item,
- sell a typed quantity,
- sell all of one item,
- or **Sell All Goods** in one action.

Prices come from the shared item registry, so the shop, satchel, journal, and sell rows cannot drift apart.

### Vendors

Moss and Fern are loaded from public Roblox avatars with an R15 idle. Bram uses avatar ID `156`. If the avatar service fails, a procedural blocky vendor is used as a fallback so the market never empties.

---

## Shelter & Build Mode

Each player gets a personal shelter lane east of the farm. Lanes start at `x = 250`, use **142-stud spacing**, and wrap into a **3x3 neighbourhood** with up to **9 lots** on the flat eastern meadow. A gravel-and-sand lane runs from the farm through a timber gate to the first yard.

The yard outside each build pad has a timber **HOMESTEAD** gate, stepping stones, mailbox, split-log bench, flower box, and corner bushes. All of it sits outside the grid, so Build Mode still has the full pad.

### Shelter tiers

| Tier | Name | Build grid | Furniture cap | Cost to reach |
| --- | --- | --- | ---: | --- |
| 1 | Canvas Camp Tent | 16×16 cells (48×48 studs) | 12 | Starter |
| 2 | Pine Mountain Cabin | 24×24 cells (72×72 studs) | 28 | 250 Coins |
| 3 | Sea-View Coastal Cottage | 28×28 cells (84×84 studs) | 48 | 750 Coins |

Buildings are scaled so an average avatar walks through the doors. The shelter sits behind the pad, leaving the full build grid usable.

### Furniture

| Item | Footprint | Price | Comfort | Interaction |
| --- | --- | ---: | ---: | --- |
| Cozy Campfire | 2×2 | 60 | 15 | Toggle light |
| Warm Paper Lantern | 1×1 | 35 | 8 | Toggle light |
| Cedar Lounge Chair | 1×1 | 45 | 10 | Sit |
| Low Tea Table | 2×1 | 55 | 10 | — |
| Woven Floor Rug | 2×2 | 40 | 12 | — |
| Herb Drying Rack | 2×1 | 75 | 14 | — |
| Bamboo Wind Chime | 1×1 | 140 | 18 | Ferryman only |
| Miniature Koi Pond | 2×2 | 260 | 28 | Ferryman only |

Comfort is the sum of every placed piece's comfort score. It feeds the HUD badge and the Serenity charge rate.

### Build Mode

- Toggle with `B` or the Build HUD button.
- The client ghost and server validation share `GridMath`: **3-stud cells**, rotation, footprint occupancy, bounds, and overlap.
- Sage green means valid; muted coral means blocked.
- `R` rotates 90° clockwise.
- `X` toggles pickup mode; clicking a piece removes it and returns it to the satchel.
- `B` exits and cleans up the ghost, grid, highlights, and render connections.
- Farm prompts are ignored while Build Mode is active.

---

## Mountain, coast & fishing

### Two hand-built biomes

**Mountain Cliff** — a terraced stone range rather than one isolated landmark. The central cliff keeps its six stacked ledges, cobblestone faces, pale rims, grass tops, moss bands, broadleaf trees, palms, pines, stepped waterfall, and round pond. Its base spans **124×96 studs** and the summit rises **81 studs**, while the east face stays at the familiar approach.

Four climbable satellite peaks ring the basin: **North Peak** (four tiers), **South Peak**, **East Peak**, and **Southeast Peak**. Every tier on every peak has stone stairs. Connecting **gravel paths** run from the entrance and farm sign to the main stairs, loop the basin, and branch to each satellite. Eight mountain forage nodes sit on the exposed grass rings.

**Coastal Shore & Pier** — a smooth sand beach, a wooden pier with paired lanterns and rails, five coastal forage nodes, and a lantern promenade. The sea now continues past the map edge as a layered ocean shelf, shoulder, and deep-water plane out to the horizon, so the beach never ends in a pool. **Shore waves** break toward the sand: moving whitecaps, a rolling swash foam line, and distant ripples, all client-side and purely visual. The water is tagged `FishingZone`.

### Rarity and loot

| Rarity | Weight | Example |
| --- | ---: | --- |
| Common | 55 | Wild Pine Cone, Smooth Driftwood |
| Uncommon | 28 | Mountain Chanterelle, Tumbled Sea Glass |
| Rare | 13 | Mist-Kissed Ginseng, Spiral Moon Shell |
| Mythic | 4 | Quartz Summit Crystal, Sunken Amber Pearl |

Twelve discoveries fill the journal: eight forage/rare finds plus four fish. Forage nodes respawn after **38s** on the mountain and **46s** on the coast.

### Fishing

Fishing is a server-owned state machine: `Idle → Casting → WaitingForBite → Reeling`.

- Bites arrive after 2.5–6 seconds.
- The client shows a cozy timing bar with a local bobber, line, and ripple.
- Casts only succeed when the first surface hit is `FishingZone` water; sand, pier decks, and props reject the line.
- Tool luck widens the sweet spot and nudges Rare/Mythic odds.
- Travel and cancellation cleanly abort an active cast.

### Journal and fast travel

- **Discovery Journal (`J`)** — Mountain / Coast / Fish tabs, rarity pills, sell values, found counts, undiscovered hints, completion indicator, and a gold first-discovery banner.
- **Fast Travel (`T`)** — Homestead, Shelter & Guestbook, Market Plaza, Mountain Cliff, Coast & Pier, and Ferry Landing. The server owns arrival points and enforces a **3-second cooldown**.
- `TravelCameraController` swings the camera behind the character after travel, visits, and respawns.

---

## Progression

### Tool tiers

Upgrade at the **Workshop Bench** behind the market or with **U**.

| Line | Tier | Name | Upgrade cost | Effect |
| --- | --- | --- | --- | --- |
| Watering Can | 1 | Tin Watering Can | Starter | 1.5× water speed |
| | 2 | Copper Watering Can | 180c + 3 Driftwood | 2.0× water speed |
| | 3 | Artisan Brass Can | 500c + 2 Quartz Crystal | 2.5× speed, 10-stud AoE |
| Fishing Rod | 1 | Bamboo Rod | Starter | 1.0× luck |
| | 2 | Cedar Fly Rod | 200c + 3 Sea Glass | 1.35× luck, +0.06 sweet spot |
| | 3 | Tideweaver Rod | 550c + 2 Amber Pearl | 1.8× luck, +0.12 sweet spot |
| Forage Basket | 1 | Woven Reed Basket | Starter | 1.0× luck |
| | 2 | Cedar Pack Basket | 160c + 3 Pine Cone | 1.3× luck, 20% double drop |
| | 3 | Summit Explorer Pack | 480c + 2 Ginseng | 1.75× luck, 40% double drop |

### Land expansion

| Zone | Plots | Cost | Growth | Location |
| --- | ---: | --- | ---: | --- |
| Cliffside Terrace | +6 | 300c + 4 Driftwood | 1.0× | `(52, 6.1, -78)` |
| Coastal Orchard | +8 | 650c + 3 Moon Shell | 1.15× | `(-56, 1.8, -86)` |

Claim a zone at its **Land Deed** signpost. Plots register immediately, persist with normal plot saves, and use wide rows with room to walk between planters.

### The Traveling Ferryman

| Setting | Value |
| --- | --- |
| First arrival | 60s after server start |
| Docked | 300s |
| Away | 120s |
| Featured goods | 3 items at 1.5×–2.0× |
| Rare stock | Moonlit Orchid Seed (5), Bamboo Wind Chime (1), Miniature Koi Pond (1) |
| Dock | `(13, 0.4, -194)`, beside the pier end |
| Prompt radius | 18 studs (24 for server trade validation) |

Each visit rolls one featured crop, one featured fish, and one featured forage/rare find. Two exclusives rotate from the rare pool. The modal shows a live departure countdown.

---

## Atmosphere, serenity & neighbours

### Living sky

A **24-minute day** drives five blended lighting presets:

`Dawn → Morning → Noon → Golden Hour → Night`

The server owns the clock and weather; the client renders the smooth blend, fog, haze, rain, clouds, wind, lightning, and thunder. Trail, market, and pier lamps glow at night and during rain, then go dark again when the sky clears. Shelter lots intentionally have no automatic lights — players buy campfires and lanterns for their own cozy lighting.

A small **now-playing** chip sits in the bottom-right corner: a turning record, the current jazz title, and its artist. Long names scroll as a slow ticker instead of stretching across the screen, and the chip narrows on small viewports so it never covers the satchel. Rain and storms also add a faint drifting mist in the player's view, which lingers for a few seconds after the rain stops. Press `P` (or choose **View** in the HUD menu) to switch between the default third-person camera and an optional first-person view; the held tool is hidden locally while you look through the character's eyes.

### Weather

| State | Character |
| --- | --- |
| Clear | Bright, light cloud |
| Sea Mist | Thick low fog, cool light |
| Soft Rain | Rain streaks, drifting POV mist, wet haze, lamps on, auto-waters crops |
| Coastal Storm | Heavy rain, thicker POV mist, dark clouds, wind, lamps on, occasional lightning |

Weather transitions take **8 seconds** and last roughly 80–240 seconds. Fog is real Lighting fog (no Atmosphere object overrides it), and rain fades out while the camera is under a roof so shelters stay dry inside. Rain auto-waters planted crops using the owner's watering-can tier while it falls. Daylight rain keeps a brighter, overcast look instead of dropping to night levels; lamps still switch on, at a softer daytime glow.

### Serenity

Rest anywhere on your shelter pad (stand still for **6 seconds**, or sit) to charge serenity. More comfortable shelters charge faster and unlock better buffs.

| Tier | Name | Charge | Comfort | Growth | Fishing / forage luck | Double drop |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | Calm | 25 | 0 | +5% | +4% | — |
| 2 | Cozy | 55 | 40 | +10% | +10% | +2% |
| 3 | Serene | 85 | 80 | +18% | +20% | +5% |

Charge decays after an **8-second grace** at 2.2 per second. The HUD chip shows the current tier and benefit.

### Neighbours and guestbooks

- Open the social panel with **V**.
- Browse other homesteaders, visit their shelter pads, and return home.
- Privacy supports **Everyone / Friends / Nobody**.
- Visitors cannot farm, build, or change furniture.
- Every pad has a physical guestbook stand with persistent messages; owners can delete entries and block visitors.

Two-player visits still need a live-server pass; local Studio testing is single-player.

---

## World layout

| Area | Approximate location | Notes |
| --- | --- | --- |
| Spawn | `(0, 0, 0)` | Wooden spawn pad on the flat homestead |
| Starter farm | `x = ±12`, `z = -12 / 0 / 12` | Six raised planters |
| Market plaza | `(0, 0, 180)` | 96x46 raised sand plaza, z 157-203 |
| Shelter lanes | Base `(250, 0, -142)` | 142-stud spacing, 3x4 neighbourhood, 12 lots |
| Mountain range | Core `x -233 to -109`, `z -30 to 66` | Main cliff plus four peaks, gravel paths, waterfall, eight nodes |
| Coast & Pier | Around `(0, 0, -160)` | Beach, pier, open sea, shore waves, five nodes |
| Ferryman dock | `(13, 0.4, -194)` | Beside the end of the pier |
| Block meadow | 680-stud extent | Hills, detail cubes, boulders |
| Baseplate | 1400x1400 | Grass plate centred on the world |

### Terrain

The playable homestead, market, trails, mountain, and coast stay flat. Around them, the meadow is built from **randomly sized cubic blocks** at varied heights, widths, and depths:

- 20-stud coarse cells with jittered footprints and a finer detail layer.
- A **92-stud blend band** ramps flat zones into gentle slopes, and hills keep rising with distance from the settlement.
- Smaller blocks and boulders carve the slopes.
- Scenery snaps to the exact top of the block beneath it.
- Terrain and scenery exclude every gameplay rectangle, including both expansion farms.
- A deterministic `Random.new(20261212)` seed keeps the landscape stable between servers.

The world edge sinks over a 110-stud band so the map rolls away instead of ending in a cliff. Terrain blocks use `CastShadow = false` and `CanQuery = false` to keep the larger meadow affordable.

---

## Architecture

### Server-authoritative by design

- The server owns coins, inventory, plots, tools, land, shelter state, weather, serenity, the Ferryman, and social data.
- Clients send intents such as `PlantRequest`, `PlaceFurniture`, or `FishingCast`.
- The server validates proximity, ownership, balances, capacity, bounds, overlap, item IDs, and rate limits before changing state.
- The client only draws previews, prompts, HUD state, and local effects.

### Bootstrap order

Order matters. `src/server/init.server.luau` runs:

```text
1.  Net.init()
2.  DataService.init()
3.  JournalService.init()
4.  EnvironmentService.init()   -- build plaza/trails before stand raycasts
5.  ExplorationService.init()   -- tag water before fishing starts
6.  FishingService.init()
7.  TravelService.init()
8.  EconomyService.init()
9.  FarmingService.init()
10. ToolService.init()
11. LandService.init()
12. MerchantService.init()
13. EquipService.init()
14. ShelterService.init()
15. AtmosphereService.init()
16. SerenityService.init()
17. SocialService.init()
```

Then the server registers the `DataSync` hook, replays the snapshot to already-loaded players, and installs the `GetSnapshot` RemoteFunction.

### Networking

`src/shared/Net.luau` creates one RemoteEvent per channel inside `ReplicatedStorage.SaltpineCoveNet`, plus RemoteFunctions for `GetSnapshot` and `GetAtmosphere`.

- **Server → client:** data sync, coins, inventory, plots, shelter, toasts, journal, tools, zones, merchant stock, fishing, weather, serenity, social, guestbook.
- **Client → server:** planting, watering, harvesting, buying, selling, furniture, shelter upgrades, foraging, fishing, travel, tool upgrades, land claims, merchant trades, visits, privacy, and guestbook actions.
- Heavy channels are rate-limited per player.

### Persistence

- DataStore name: `SaltpineCove_PlayerData`.
- Autosave every **120 seconds**, plus `PlayerRemoving` and `BindToClose` saves.
- Loads and saves retry up to 3 times.
- Profiles use a **session lock** with a 300-second TTL; stale locks can be reclaimed on the final retry.
- Invalid shelter items, rotated furniture, bad plot saves, malformed journal entries, and oversized guestbook data are sanitized instead of resetting the profile.
- If Studio API access is disabled, the service falls back to in-memory profiles and never overwrites real data with defaults.

### Config-driven tuning

Every balance number lives in `src/shared/Config`, not in service code. That includes crops, prices, tool tiers, land, shelter, furniture, weather, serenity, exploration, fishing, travel, and the Ferryman.

---

## Data schema (v6)

```lua
{
    SchemaVersion = 6,
    Coins = 100,
    Inventory = {
        seed_turnip = 3,
        tool_watering_can = 1,
        tool_fishing_rod = 1,
        tool_forage_basket_reed = 1,
        -- furniture and harvested/mutated crop ids appear after play
    },
    Plots = {
        -- ["plot_1"] = {
        --     SeedId = "seed_turnip",
        --     PlantedAt = 1760000000,
        --     WateredAt = 1760000005,
        --     IsMutated = false,
        --     WaterMultiplier = 1.5,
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
        -- ["forage_sea_glass"] = { DiscoveredAt = 1760000000, Count = 3 },
    },
    Tools = {
        WateringCan = 1,
        FishingRod = 1,
        ForageBasket = 1,
    },
    UnlockedZones = {
        -- zone_cliffside_farm = true,
        -- zone_coastal_farm = true,
    },
    Settings = {
        Privacy = "Everyone", -- Everyone | Friends | Nobody
        BlockedVisitors = {},
    },
    Guestbook = {
        -- ["entry_id"] = {
        --     Id = "entry_id",
        --     AuthorUserId = 123456,
        --     AuthorName = "Visitor",
        --     Message = "Lovely campfire.",
        --     CreatedAt = 1760000000,
        -- },
    },
}
```

Notes:

- Older profiles migrate in place; the version is never silently reset.
- `Shelter.PlacedItems` validates item IDs and generates missing UIDs.
- `Settings.Privacy` and `Guestbook` are optional for old profiles and default to an open, friendly cove.
- Guestbooks keep the newest 50 entries and clean message text.

---

## Project structure

```text
default.project.json               Rojo project definition
scripts/
  test-latest.ps1                  clean build + open Studio
  serve.ps1                        Rojo live sync

src/
  shared/
    Types.luau                     shared data and gameplay types
    Net.luau                       remotes, rate limits, helpers
    Config/
      ItemsConfig.luau             master item registry
      CropsConfig.luau             growth, prices, stages, mutations
      ShelterConfig.luau           shelter tiers, grids, caps, recipes
      FurnitureConfig.luau         furniture stats, comfort, interactions
      EconomyConfig.luau           starting coins, minimum reserve
      EnvironmentConfig.luau       day/night pacing, lamps, scenery, jazz
      AtmosphereConfig.luau        clock, five lighting presets, weather
      ExplorationConfig.luau       rarities, forage tables, respawns
      FishingConfig.luau           fish, rarity weights, minigame tuning
      TravelConfig.luau            fast-travel destinations and yaw
      WorldLayout.luau             shared farm/market/shelter anchors and exclusions
      ToolsConfig.luau             three tool lines × three tiers
      LandConfig.luau              expansion zones, costs, plot layouts
      MerchantConfig.luau          Ferryman schedule, demand, rare stock
      SerenityConfig.luau          rest charge, decay, three buff tiers
    Utils/
      GridMath.luau                shared snapping/rotation/bounds/overlap
      Proximity.luau               distance checks for server validation
      Text.luau                    text cleaning/truncation helpers
    Models/
      FurnitureModels.luau         shared furniture and ghost geometry
      TreeModels.luau              low-poly tree/bush/fern library
      VendorModels.luau            procedural vendor fallback

  server/
    init.server.luau               bootstrap, snapshot, ready log
    Services/
      DataService.luau             DataStores, sessions, migrations, autosave
      InventoryService.luau        item counts and sync
      EconomyService.luau          coins, shops, selling, furniture
      FarmingService.luau          plots, growth, mutations, harvesting
      EquipService.luau            held seed pouches, bundles, tools
      ShelterBuilder.luau          tier/pad/carpentry-stand models
      ShelterService.luau          zones, placement, upgrades, lights
      EnvironmentService.luau      trails, lamps, scenery, day/night
      TerrainBuilder.luau          block hills, blend rim, boulders
      JournalService.luau          discovery records and first finds
      ExplorationService.luau      biomes, forage nodes, respawns
      FishingService.luau          fishing state machine and loot
      TravelService.luau           validated fast-travel requests
      ToolService.luau             tool tiers, upgrades, live stats
      LandService.luau             deeds, barriers, plot registration
      MerchantService.luau         Ferryman cycle, demand, rare stock
      AtmosphereService.luau       authoritative clock and weather
      SerenityService.luau         rest detection, charge, buffs
      SocialService.luau           visits, privacy, guestbook

  client/
    init.client.luau               client bootstrap
    Controllers/
      UIController.luau            HUD, satchel, now playing, modals, journal, travel
      InteractionController.luau   plot and forage prompts
      BuildController.luau         ghost, rotation, placement, pickup
      FishingController.luau       cast prompt, bobber, timing bar
      MusicController.luau         jazz playlist, crossfade, M mute
      AtmosphereController.luau    lighting, rain, mist, clouds, ambience
      TravelCameraController.luau  camera reset after travel/visit/respawn
      PerspectiveController.luau   optional first-person camera toggle (P)
      ShoreWavesController.luau    shore foam, breakers, sea ripples

  assets/                          future models, sounds, images
```

---

## Testing & QA

### Automated checks

```powershell
# Parse every Luau file
Get-ChildItem src -Recurse -File -Filter *.luau | ForEach-Object {
    & .\.tools\luau\luau-compile.exe --only-parse $_.FullName
}

# Build a place file
.\.tools\rojo\rojo.exe build default.project.json -o SaltpineCove.rbxlx

# Generate a sourcemap and run the type analyzer
.\.tools\rojo\rojo.exe sourcemap default.project.json -o sourcemap.json
.\.tools\luau-lsp\luau-lsp.exe analyze `
    --platform roblox `
    --definitions "@roblox=.tools/luau-lsp/globalTypes.d.luau" `
    --sourcemap sourcemap.json `
    src
```

Current state: **50 Luau files**, parse clean, type analysis clean, `rojo build` clean.

### Manual checklists

- [Phase 1 — farming, economy, persistence](docs/PHASE1_TESTING.md)
- [Phase 2 — shelter, Build Mode, furniture](docs/PHASE2_TESTING.md)
- [Phase 3 — mountain, coast, fishing, journal](docs/PHASE3_TESTING.md)
- [Phase 4 — tools, land, Ferryman](docs/PHASE4_TESTING.md)
- [Phase 5 — atmosphere, serenity, visits, guestbook](docs/PHASE5_TESTING.md)

### Clean-build rule

`SaltpineCove.rbxlx` and `sourcemap.json` are local artifacts. Rebuild from source instead of trusting a saved Studio Play session; generated stands, vendors, zones, and terrain are recreated at runtime.

---

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Nothing persists | Studio API access disabled | **Game Settings → Security → Enable Studio Access to API Services** |
| Duplicate pads, stands, or terrain | Saved Play session kept runtime objects | Rebuild with `scripts\test-latest.ps1` |
| “Lighting Technology Migration” popup | Old place file | The project sets `Lighting.Technology = "Voxel"`; click **Continue** once on old places |
| Vendors are blocky | Avatar service unavailable | Expected fallback; retry later or check Output for the avatar warning |
| No jazz | Muted or audio unavailable | Press `M`; check `SoundService` and the track list in `docs/JAZZ_PLAYLIST.md` |
| Build Mode refuses placement | Wrong pad, occupied cell, or cap reached | Travel to **Shelter & Guestbook**, check the grid and capacity badge |
| A tool upgrade is refused | Not near the bench, missing coins/materials, or max tier | Use `U` near the Workshop Bench and check the reserve |
| Land deed will not unlock | Missing coins, forage materials, or already owned | Check the deed prompt and the Land tab |
| Ferryman is away | Normal 120s away cycle | Wait for the arrival toast or check the dock countdown |
| Camera faces the wrong way after travel | Travel camera hint failed | Move the mouse once; report with the destination and yaw |

---

## Status & roadmap

| Phase | Scope | Status |
| --- | --- | --- |
| **1** | Farming, economy, inventory, persistence, cozy UI | ✅ Implemented |
| **2** | Shelter tiers, furniture, Build Mode, comfort | ✅ Implemented |
| **3** | Mountain/coast biomes, forage, fishing, journal, travel | ✅ Implemented |
| **4** | Tool tiers, land expansion, traveling Ferryman | ✅ Implemented |
| **5** | Atmosphere, weather, serenity, visits, guestbook | ✅ Implemented |
| **Polish** | Held-harvest grip, two-player live visit pass, mobile/UI pass | 🔄 Ongoing |

### Ideas for later

- More crop varieties and seasonal demand.
- Additional furniture sets and shelter decor slots.
- More mountain/coast foraging routes and rare events.
- Deeper guestbook and visit features.
- Optional accessibility and performance passes.

---

## Known issues

- **Held harvest bundle:** the equipped plant bundle can still sit close to the avatar's head or shoulder on some avatars. It is cosmetic and does not affect planting, harvesting, selling, or placement.
- **Two-player visits:** the visit, privacy, and guestbook flows are implemented but still need a live-server pass with two real players.

---

## Docs & credits

- [Jazz playlist and track credits](docs/JAZZ_PLAYLIST.md) · [CSV](docs/JAZZ_PLAYLIST.csv)
- [Project handoff notes](PROJECT_HANDOFF.md)
- Phase checklists: [1](docs/PHASE1_TESTING.md) · [2](docs/PHASE2_TESTING.md) · [3](docs/PHASE3_TESTING.md) · [4](docs/PHASE4_TESTING.md) · [5](docs/PHASE5_TESTING.md)

Built with **Roblox**, **Luau**, and **Rojo**. The world, furniture, trees, vendors, and UI are generated procedurally in Luau; the only external content is the public Roblox avatar service and the Creator Store music tracks.

The previous project in this repository (a Volleyball Legends prototype) is preserved on the `legacy/volleyball-legends` branch and the `legacy-volleyball-legends` tag. `main` is Saltpine Cove.
