# Saltpine Cove

**A cozy, server-authoritative seaside homestead for Roblox.**

Farm a small plot by the water, build and furnish a cabin, then wander the pine-covered mountain and the tide line for forage, fish, and rare finds. Saltpine Cove is designed to be a calm place you return to — short, satisfying sessions instead of a grind.

> **Status:** Phases 1-6 plus the **Expansion Pass** (border mountain ring, denser interior peaks, dense mixed Heartwood Forest with choppable trees, Woodcutter's Axe and wild caches, Heartwood Grove discovery, material-cost furniture crafting, indoor homestead building, Cove Bike, ocean rework with a walkable beach, boat rentals, four fishing regions, 14 fish, lighthouse/reef/islands/hotspots/collectibles/ambient life, admin materials, and the procedural pictogram/UI pass) are implemented in code. Automated parsing, type analysis, and `rojo build` are clean. Studio visual/functional checklists live in [`docs/PHASE6_TESTING.md`](docs/PHASE6_TESTING.md#k-expansion-pass) and [`docs/PHASE6_OCEAN_TESTING.md`](docs/PHASE6_OCEAN_TESTING.md). A visual build tracker and interactive world map live in [`docs/world-map.html`](docs/world-map.html) and [`docs/world-map.svg`](docs/world-map.svg).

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
- [Quality of life & settings](#quality-of-life--settings)
- [World layout](#world-layout)
- [World map & expansion pass](#world-map--expansion-pass)
- [Architecture](#architecture)
- [Data schema (v7)](#data-schema-v7)
- [Project structure](#project-structure)
- [Testing & QA](#testing--qa)
- [Troubleshooting](#troubleshooting)
- [Status & roadmap](#status--roadmap)
- [Docs & credits](#docs--credits)

---

## At a glance

| | | |
| --- | --- | --- |
| **Genre** | Cozy farming, homestead building, light exploration |
| **Platform** | Roblox (PC, mobile, gamepad) |
| **Players** | Single-player-first; persistent neighbour visits and guestbooks |
| **Persistence** | Versioned DataStore profiles, session-locked, autosaved |
| **Architecture** | Server-authoritative state; clients send validated intents |
| **Language** | Luau with `--!strict` |
| **Project sync** | [Rojo](https://rojo.space/) |
| **Current schema** | **v7** |
| **Starting balance** | **100 Coins**, 3 Coastal Turnip Seeds, three starter tools |
| **World** | 1400×1400 baseplate, 680-stud block terrain, flat gameplay districts |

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
| Open Seed Shop / Selling Stand / Carpentry & Shelter | `E` at the stand |
| Open the Phone menu | **MENU** button — centered scrollable Phone with apps: Build, Journal, Travel, Workshop, Social, Land Deeds, Achievements, Settings, Camera, Controls & Guide |
| Open Tool Workshop | `U`, the Phone Workshop app, or `E` at the Workshop Bench |
| Forage a node | `E` near a mountain or coast node |
| Cast / reel fishing | `E` or click near water; `Space` or click on the timing bar |
| Open Discovery Journal | `J` or the Phone Journal app |
| Open Fast Travel | `T`, the top-right **TRAVEL [T]** pill, or the Phone Travel app |
| Open Neighbours / Guestbook | `V` or the Phone Social app |
| Toggle jazz mute | `M` |
| Toggle first-person view | `P` or the Phone Camera app |
| Open Controls & Guide | `H`, the **?** HUD button, or the Phone Guide app |
| Select a hotbar slot | Click a slot, press `1`–`9`, or use the satchel filter pills |
| Toggle Build Mode | `B`, the Phone Build app, or **DONE [B]** in the build bar |
| Place furniture | Left-click / tap with Build Mode active |
| Rotate placement ghost | `R`, the **ROTATE** build-bar button, or gamepad `R1` |
| Enter direct Move mode | `G`, the **MOVE [G]** build-bar button, or the gamepad move binding |
| Toggle pickup mode | `X`, the **PICK UP** build-bar button, or gamepad `Y` |
| Cancel a move / exit Build Mode | `Esc`, `B`, or right-click |
| Lock / unlock a sell row | Lock button on the row in the Selling Stand |
| Close a modal | `X` or click outside the panel |

Proximity prompts also map to gamepad **X**. On touch devices the build bar exposes
touch controls for rotate, pickup, and move, and the Guide swaps keyboard hints
for touch instructions.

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
Travel:  Farm, Homestead, Market Plaza, Mountain Cliff, Coast & Pier, Ferry Landing, Heartwood Forest
```

### How farming works

- Six shared raised planters sit around spawn at `x = ±12`, `z = -12 / 0 / 12`.
- A gravel cross-path and cobbled landing connect the beds. The farmyard also has a hand-painted **SALT PINE FARM** sign, scarecrow, seed bench, water barrel, crates, and compost bin.
- The server derives growth from `PlantedAt` / `WateredAt` timestamps, so crops keep growing while you are offline.
- Watering accelerates the remaining growth by the crop's water multiplier.
- Harvests go into the satchel as separate crop items. Mutated harvests get their own slot and their own Selling Stand row.
- The Artisan Brass Can waters adjacent unwatered plots owned by the same player (13-stud radius).
- Selecting a seed keeps it equipped after planting while the stack still has seeds, so you can plant a whole stack without re-selecting.
- Standing near a planted plot shows a proximity inspection card with the crop name, mutation state, live grow/ready timer, and watered status.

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

The market is a raised **96×46-stud** plaza centred at `(0, 0, 180)`.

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

**Locking and protection:**

- Every sell row has a lock button. Locked items are rejected by both single sells and Sell All and persist in the profile (`LockedItems`).
- **Protect Upgrade Materials** (on by default) makes **Sell All Goods** skip items used in any tool tier, land-expansion deed, or shelter upgrade. The list is derived dynamically from `ToolsConfig`, `LandConfig`, and `ShelterConfig`, not hard-coded. The chip sits beside Sell All and mirrors the Settings toggle.

### Vendors

Moss and Fern are loaded from public Roblox avatars with an R15 idle. Bram uses avatar ID `156`. If the avatar service fails, a procedural blocky vendor is used as a fallback so the market never empties.

---

## Shelter & Build Mode

Each player gets a personal shelter lane east of the farm. The neighbourhood is a flat **3×4 grid** of up to **12 lots** at `x = 250`, starting at `z = -142` with **142-stud spacing**. Lane order starts in the middle row so the first yard sits on the lane running straight from the farm. A sand lane grid, timber gate, orchard shade, and framing groves connect the district.

The yard outside each build pad has a timber **HOMESTEAD** gate, stepping stones, mailbox, split-log bench, flower box, corner bushes, and a warm yard lantern. All of it sits outside the grid, so Build Mode still has the full pad. Each shelter tier also has one warm interior hanging lantern with a registered night glow, and the Night lighting preset has raised ambient/brightness plus extra farm, avenue, lane, orchard, and expansion-farm lamps.

### Shelter tiers

| Tier | Name | Build grid | Furniture cap | Cost to reach |
| --- | --- | --- | ---: | --- |
| 1 | Canvas Camp Tent | 16×16 cells (48×48 studs) | 12 | Starter |
| 2 | Pine Mountain Cabin | 24×24 cells (72×72 studs) | 28 | 250 Coins |
| 3 | Sea-View Coastal Cottage | 28×28 cells (84×84 studs) | 48 | 750 Coins |

Buildings are scaled 2.05× so an average avatar walks through the doors. The shelter sits behind the pad, leaving the full build grid usable.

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

- Toggle with `B`, the Build app in the Phone menu, or **DONE [B]** in the build bar.
- The client ghost and server validation share `GridMath`: **3-stud cells**, rotation, footprint occupancy, bounds, and overlap.
- Sage green means valid; muted coral means blocked.
- `R` rotates 90° clockwise.
- `X` toggles pickup mode; clicking a piece removes it and returns it to the satchel.
- **Move mode (`G`, touch button, or gamepad):** placed furniture highlights sky-blue on hover. Clicking a piece lifts it into the ghost and hides the original locally; `R` rotates, valid placement sends an atomic `MoveFurniture` to the server (UID and lit state preserved), and `Esc` / `B` / right-click cancels the move without losing the item.
- Placing a new piece shows a live comfort delta pill above the build bar (current → next comfort and resulting Serenity tier).
- Entering Build Mode pauses the proximity plot card and Brass Can AoE preview.
- `B` / `Esc` / right-click exits and cleans up the ghost, grid, highlights, and render connections; leaving a visit or the build zone also exits safely.
- Farm prompts are ignored while Build Mode is active.

---

## Mountain, coast & fishing

### Two hand-built biomes

**Mountain Cliff** ? **soft, mossy low-poly highlands** rebuilt in `MountainBuilder.luau` from **Block / WedgePart / CornerWedgePart** chunks only (no spheres or cylinders): six broad terraced peaks (**Foothills Gateway** `(-142, 38)` 18 studs, **Waterfall Shelf** `(-196, 112)` 40 studs, **Saltpine Summit** `(-252, 30)` 72 studs, **Mist Ridge** `(-340, 128)` 46 studs, **Saddle Knoll** `(-362, 18)` 40 studs, **Quartz Spire** `(-328, -86)` 46 studs). Tiers rise 4?9 studs with 8?18-stud insets, rounded overlapping summit crowns with 45? chamfer wedges, chunky varied blocks (horizontal aspect ?3:1, height ?1.5x width, random yaw, small tilts), wide grassy foothill skirts/ramps, scree and mossy boulder fields, and low green meadow hills filling saddles. Rock uses warm mid-tone Slate/Concrete in `(126..160)` greys with occasional tan; grass covers **~85%** of the visible surface in 2?3 greens plus moss, dry grass, mossy rock, and flower patches. Limited cliff accents (one stepped 2?3 chunk outcrop per tall peak, ~10?13 studs, grass lip and scree skirt) keep faces gentle; validation warns on faces >55?, vertical runs >30 studs, trail drops >12 without rails, bridges >14, or grass coverage <60%. The range spans roughly **x -420 to -82, z -150 to 188** including skirts; terrain exclusion is `-432..-80, -182..198` with a 70-stud terrain rim blend.

A **gentle hiking trail network** connects every peak without jumping: grassy spiral trails climb all six peaks, ridge saddles/grass-padded arcs link Gateway ? Waterfall, Saltpine ? Mist ? Saddle, and Saddle ? Quartz, and an alternative meadow loop descends from Saltpine's SW foot to Quartz. Trails are 6.4?8 studs wide warm packed-sand (`Sand`) steps with ?1.2-stud rises, ?25? grades, landings roughly every 25 studs, flat edge stones (no tall curbs), low rope rails only where a trail borders a real drop, small warm cairns, compact benches, and night-lit lamp posts; every summit has a carved name board and flag marker. Remaining bridges are short, wide, and low (**longest 9 studs**, wider than 14-limit): a plank bridge between Waterfall South base and Saltpine's north foot, and a low bridge from Saddle's ridge arc to Quartz's base. **Foothill groves** add 200+ pines, broadleaf, birch, cherry, maple, ferns, bushes, flower patches, fallen logs, and mossy boulders on lower/mid slopes (sparse windswept trees near summits). The **Waterfall Shelf** east shoulder carries a **five-ledge cascading waterfall** (each drop ~1.8 studs) into a shallow smooth-plastic pond with grass banks, flat stepping stones, and a short low footbridge.

**Coastal Shore & Pier** ? an expanded **460-stud** smooth sand beach along `z = -163..-95` with a seaward west notch around South Crag, five coastal forage nodes, a lantern promenade (18 promenade lamps, 24 palms, scrub, shells, driftwood, boulders, mats, parasols), and a longer wooden pier ending in a **32?10 T-head** with a **27?10 floating boat-slip finger**, benches, mooring posts, fish-cleaning counter, paired pier lanterns, and the **BOAT DOCK** sign. There are **no invisible walk-blocking walls**: the beach, wet sand, promenade, pier, dock, and slip are all walkable.

**Ocean rework (OceanConfig / OceanBuilder / BoatService / BoatController / ShoreWavesController):**
- **Three explicit limits** (`src/shared/Config/OceanConfig.luau`): waterline at `z = -163`, **ShoreWalkLimit** = **16 studs offshore** (`z = -179`, wading depth only); **BoatLimit/BoatBounds** `x -560..560, z -620..-184` (40 studs inside the sea); **FishingBounds** = full fishable sea `x -600..600, z -660..-163`. The server applies a gentle 4 Hz pushback past the wading line and a soft turn-back/fog wall at the boat limit ? no damage, kills, teleport spikes, or giant walls. Raised OceanWalkable decks (pier, T-head, slip finger, islands, lighthouse pad) are always allowed.
- **Fishing regions** (attribute `FishingRegion` on 200 tiled water slabs, 20?10 grid of 60?48 slabs, tinted turquoise?deep navy with a stepped seabed): **Shallows** (`z > -225`), **Reef** (circle at `(110, -350)`, r=58), **OpenSea** (`z > -430`), **DeepTrench** (`z ? -430`). The server derives the region from its own downward water raycast and stores it on the session; the client never sends a region.
- **Boats**: **BOAT DOCK** prompt/sign at the T-head `(-6, 1.3, -255.4)`, C key or Phone **Boat & Chart** app. One boat per player at the slip `(-26, water, -236)`, `VehicleSeat` hull held at water level by server `LinearVelocity` + `AlignOrientation` with a gentle bob, client hull network ownership, server speed/bounds validation. Free **Driftwood Rowboat** (tier 1), **Cedar Skiff** (tier 2, 180c + 4 Cedar Timber), **Tideglass Sailboat** (tier 3, 520c + 3 Heartwood Plank + 2 Pine Resin, storm-capable). Boats despawn on dismiss/dock, death/respawn, leave, fast travel, visit, or 60 s empty; the bow lantern registers with `EnvironmentService.registerNightLamp`. Fishing from a boat requires speed < 3 studs/s; moving over 4 studs/s cancels the line. Boat parts are `CanQuery = false` and excluded from both cast raycasts.
- **Guidance**: buoy rope line with **SHALLOWS END HERE ? BOATS ONLY BEYOND / Rent a boat at the Pier Dock** boards along `z = -179`; **BOAT DOCK** board with boat glyph; on-foot proximity pill (*The tide pulls hard past here. / A boat will take you further. Rent one at the Pier Dock.*) with 20 s dismissal cooldown; one friendly pushback toast + ?0.15-opacity blue edge vignette; once-per-profile gold **New Idea: Sail the Cove.** banner with dialog arrow + dock beam; outer fog warning (*Thick fog ahead. The cove's edge. Turn back.*) plus client `Lighting.FogEnd`/fog-color lerp in `AtmosphereController`; first-boarding tutorial card; Sea Chart tab.
- **Ocean life & landmarks**: **Lighthouse Islet** `(-250, -470)` (night-registered lamp + sweeping neon beam), **Gull Rock** `(130, -280)` and **Heron Cay** `(-170, -330)` fishing islands with palms and thatch huts, **Shipwreck** `(280, -500)`, **Coral Reef** `(110, -350)` with glowing tips, **Kelp Forest** `(-430, -330)`, **Whale Spout** `(-110, -610)`, floating outer buoys + channel markers, sandbars, tide pools, seagull flocks, leaping dolphins, reef turtles, and night-only glowing plankton.
- **Hotspots & collectibles**: server-spawned **fish-school hotspots** every 55-110 s (lasting 120-180 s, `HotspotRadius = 10`, **1.3? luck** on casts landing inside, toast e.g. *Fish are jumping near the reef.*); drifting **floating crates** (24-64 Coins) and **message bottles** (Coast forage/rare item recorded in the Journal), respawning 75-120 s / 90-150 s, picked up from a boat via ProximityPrompt.
- **Weather & waves**: `ShoreWavesController` drives coherent swell, storm-chopped breakers, rain pocks, night plankton, rotating lighthouse beam, swaying kelp, buoys, gulls, dolphins, whale spout, turtles, and hotspot ripples. Storm increases bob amplitude and slows tier 1-2 boats; Mist keeps its horizon fog. All client-side visual only.

### Rarity and loot

| Rarity | Weight | Example |
| --- | ---: | --- |
| Common | 55 | Wild Pine Cone, Smooth Driftwood |
| Uncommon | 28 | Mountain Chanterelle, Tumbled Sea Glass |
| Rare | 13 | Mist-Kissed Ginseng, Spiral Moon Shell |
| Mythic | 4 | Quartz Summit Crystal, Sunken Amber Pearl |

Twenty-two discoveries fill the journal: eight forage/rare finds plus fourteen fish across the four regional tables. Forage nodes respawn after **38s** on the mountain and **46s** on the coast.

### Fishing

Fishing is a server-owned state machine: `Idle ? WaitingForBite ? Reeling` (the cast validation is the "Casting" check).

- **14 fish** in `FishingConfig`: the original four plus Sandbar Goby, Opal Sardine, Coral Clownfish, Coral Pipefish, Kelp Seahorse, Twilight Mackerel, Moonlit Halibut, Angler Lanternfish, Tideglass Marlin, and Abyssal Gulper. Each region has its own weighted pool (`Shallows`, `Reef`, `OpenSea`, `DeepTrench`); rarity weights still come from `ExplorationConfig.Rarity`, so deep water naturally yields Rarer/Mythic catches while `getLuckMultiplier` (rod tier ? Serenity) stacks as before. Deeper fish have smaller sweet spots and faster markers.
- Bites arrive after 2.5-6 seconds; a server-checked timing bar decides the reel.
- Casts only succeed when the server's downward raycast hits `FishingZone` water inside `FishingBounds`; sand, pier decks, props, boats, collectibles, and hotspot rings are ignored or rejected. The client preview uses the same exclusions.
- Beach, pier, and shallows casts use the **Shallows** pool and work exactly as before. From a boat, the same `CastDistance/CancelDistance` rules apply plus a speed gate (< 3 studs/s to cast; moving over 4 studs/s cancels the line with a friendly message).
- A cast landing inside an active fish-school hotspot gets a **1.3? luck** multiplier (server-computed from the hotspot model's own coordinates).
- Tool luck widens the sweet spot and nudges Rare/Mythic odds.
- Travel, visits, and cancellation cleanly abort an active cast.

### Boats and the outer sea

- **Dock `C` key / BOAT pill / Phone ? Boat & Chart**: summon the free boat at the slip, buy tier 2/3 upgrades (at the dock, coins respect the 75-Coin reserve), or dock/return. WASD steers; speed is a cozy 23 / 31 / 40 studs/s.
- **Tutorial card** on first boarding names the controls; the **Sea Chart** tab lists every region, fish discovered there, and the boat's live position.
- Cross the buoy line and the bay opens: Reef fish around the coral, open-sea mackerel/seahorse, trench marlins and gulpers. Approach the outer rectangle and the fog thickens, the boat slows and nudges back, and *Thick fog ahead. The cove's edge. Turn back.* appears.
- Fast travel, visits, respawn, and death clear the boat state and return the character to safe ground; the Ferryman, coastal forage nodes, serenity, day/night lamps, and fast travel are untouched.

### Journal and fast travel

- **Discovery Journal (`J`)** — Mountain / Coast / Fish tabs, rarity pills, sell values, found counts, undiscovered hints, completion indicator, and a gold first-discovery banner.
- **Fast Travel (`T`)** — **Farm** (shared spawn/farmyard), **Homestead** (your own shelter gate), Market Plaza, Mountain Cliff, Coast & Pier, and Ferry Landing. The server owns arrival points and enforces a **3-second cooldown**; legacy `shelter` requests alias to `homestead`. Homestead arrivals land on the entry path just outside your gate, facing the yard and shelter. Mature crops add a **Ready** badge on the HUD Travel shortcut, phone Travel app, and Travel panel Homestead row.
- `TravelCameraController` swings the camera behind the character after travel, visits, and respawns.
- **Travel fade:** `TravelTransitionController` draws a warm deep-pine full-screen fade (`Out` 0.22s Quint, `In` 0.12s hold + 0.32s Quad) while the server delays the pivot 0.20s behind it; an unexplained jump (>35 studs/frame) or respawn falls back to a quick fade-in reveal.

---

## Progression

### Tool tiers

Upgrade at the **Workshop Bench** behind the market or with **U**.

| Line | Tier | Name | Upgrade cost | Effect |
| --- | --- | --- | --- | --- |
| Watering Can | 1 | Tin Watering Can | Starter | 1.5× water speed |
| | 2 | Copper Watering Can | 180c + 3 Driftwood | 2.0× water speed |
| | 3 | Artisan Brass Can | 500c + 2 Quartz Crystal | 2.5× speed, 13-stud AoE + ground ring preview |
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

Claim a zone at its **Land Deed** signpost. Plots register immediately, persist with normal plot saves, and use wide rows with room to walk between planters. Expansion platforms are lit with lanterns at night.

### The Traveling Ferryman

| Setting | Value |
| --- | --- |
| Arrival roulette | **25% chance each 60s** while away (first spin 60s after server start) |
| Roulette pause | Paused for the whole docked visit; resumes after departure |
| Visit tiers (short = rarer) | **5 min Mythic** (20%): 1.8??2.25? featured, Koi Pond + Moonlit Orchid; **7.5 min Rare** (35%): 1.6??2.0?, Koi Pond + Wind Chime; **10 min Uncommon** (45%): 1.4??1.8?, Moonlit Orchid + Wind Chime |
| Featured goods | 3 items (1 crop, 1 fish, 1 forage/rare find) at the visit tier's multiplier |
| Dock | `(13, 0.4, -194)`, beside the pier end |
| Prompt radius | 18 studs (24 for server trade validation) |

While the ferryman is away the server spins a minute roulette: a **25% chance per 60 seconds** (average ~4 minutes between arrivals, ~76% chance within 5 minutes). When it hits, the visit tier is rolled (Uncommon 45%, Rare 35%, Mythic 20%), the boat arrives for 5 / 7.5 / 10 minutes, and the roulette pauses for the entire visit to prevent overlap. Shorter visits carry higher-rarity cargo and stronger featured multipliers. The modal shows the visit label + live departure countdown, and while docked an amber HUD pill shows `Ferryman Docked ? mm:ss [Go]` that fast-travels to the Ferry Landing.

Proposed future Ferryman special stock (seeds, rare finds, furniture, special tools) is written up as a review-only concept list in [`docs/FERRYMAN_SPECIAL_STOCK_CONCEPTS.md`](docs/FERRYMAN_SPECIAL_STOCK_CONCEPTS.md) ? none of those items are implemented yet.

---

## Atmosphere, serenity & neighbours

### Living sky

A **24-minute day** drives five blended lighting presets:

`Dawn → Morning → Noon → Golden Hour → Night`

The server owns the clock and weather; the client renders the smooth blend, fog, haze, rain, clouds, wind, lightning, and thunder. Trail, market, pier, promenade, farm, avenue, lane, orchard, expansion-farm, and per-yard lamps glow at night and during rain, then go dark again when the sky clears. Each shelter tent/cabin/cottage also carries a warm interior hanging lantern registered with the night-lamp system. The Night preset uses a lifted cool-blue ambient/outdoor-ambient and brightness so the valley stays readable at night. Bought light furniture casts a proper warm pool: the **Cozy Campfire** glow is brightness 5.0 / range 24 (flame size 5.2, heat 11) and the **Warm Paper Lantern** glow is brightness 3.6 / range 18, both toggled by lit state and rebuilt from their item IDs so existing saves pick up the brighter values.

A small **now-playing** chip sits in the bottom-right corner: a spinning record, the current jazz title, and its artist. Long names scroll as a slow ticker instead of stretching across the screen, and the chip narrows on small viewports.

### Weather

Four weighted weather states cycle on the server (`Clear`, `Overcast`, `Rain`, `Coastal Storm`) with smooth transitions. Rain waters owned plots; storms add lightning, thunder, stronger rain, and camera mist. Lamps follow `night OR rain` at a softened daytime scale. Turning **Weather Effects** off in Settings disables weather visuals locally, and **Graphics Quality: Lite** halves rain/mist particle output.

### Serenity

Rest quietly at your own shelter (near your shelter pad, still for a few seconds) to build Serenity charge. Comfort speeds the charge; leaving decays it after a short grace period. Three tiers unlock server-side buffs to crop growth, fishing luck, foraging luck, and double drops:

| Tier | Name | Min charge | Min comfort |
| --- | --- | ---: | ---: |
| 1 | Calm | 25 | 0 |
| 2 | Cozy | 55 | 40 |
| 3 | Serene | 85 | 80 |

### Neighbours and guestbooks

- Open **Social (`V`)** to manage privacy (`Everyone` / `Friends` / `Nobody`), blocked players, the neighbour list, and visits.
- Visiting a neighbour teleports you to their lane and lets you browse their shelter and sign their guestbook; the guestbook prompt names the host (`<Name>'s Guestbook`).
- Privacy changes and blocks end disallowed visits immediately. Walking home ends a visit. If a host leaves, guests are returned home, fishing is cancelled, target attributes are cleared, and the client closes any open Social/guestbook modal and exits Build Mode.
- Guestbooks persist with the newest 50 entries, cleaned and length-limited text.

---

## Quality of life & settings

Phase 6 adds a server-authoritative settings store and a batch of client polish:

- **Phone menu:** **MENU** briefly pops a centered hamburger icon, fades it into the Phone sliding down from the top edge, and shows a centered, scrollable portrait Phone window with app tiles (Build, Journal, Travel, Workshop, Social, Land Deeds, Achievements, Settings, Camera, Controls & Guide). Closing reverses the motion: the Phone collapses back into the icon, the screen turns black, and the black cover slides off the bottom edge. Instant apps like Build/Camera close the Phone first, fire their action once, and never auto-open another panel; the MENU button always resets to `MENU`. A compact **TRAVEL [T]** HUD pill carries the mature-crop ready count beside the top-right HUD row.
- **Settings panel** in the Phone Settings app: five boolean toggles (Music, Ambience & SFX, Weather Effects, Ocean Waves, First Person), three audio volume sliders (Music 70%, Ambience 75%, SFX 85%), a **Cozy High / Lite** graphics segmented toggle, **Protect Upgrade Materials**, and the **Admin Pass** entry. All settings persist through `DataService.UpdateSetting`; slider writes are lightly throttled while the local mix updates live.
- **Admin Pass** (session-only): grants 1,000,000,000 Coins with a 2-second top-up floor at 900,000,000 and WalkSpeed 18. The passcode exists only in server code and is never sent to clients; attempts are rate-limited.
- **Pooled audio mixer** (`SoundConfig` cues): `SaltpineMusic`, `SaltpineAmbience`, and `SaltpineSFX` SoundGroups; SFX cues play through a small 2D pool with pitch variance and respect the SFX volume. Missing or empty SoundIds fail silently. `DiscoveryChime` and `SerenityActivated` duck music by 35% for 2.2s and restore to the current Music setting.
- **World feedback:** server-validated 3D floating popups (pooled, max 12, 2.2-stud drift over 1.1s) and micro particle bursts for planting, watering, harvesting (normal/mutated), furniture place/pickup/upgrade, foraging, bobber plop, fish catches, discoveries, serenity tier-ups, and coin clinks.
- **Cozy motion (High quality only):** 0.25s Back.Out scale pop-in for newly placed furniture and newly mature crops, plus gentle breeze sway on up to ~24–30 nearby crops/wildflowers. Lite skips pop-ins/sway, halves rain/mist particles, and restores in-progress scales.
- **UI feel:** smooth modal open and close — other panels use scale + slight vertical settle (Quint/Back Out open, Quint In close), the Phone uses the centered menu-icon hand-off, top slide-in, collapse-to-icon, black fade, and bottom slide-out curtain described above, with backdrop fades and app-switch crossfades, guarded by tokens so rapid taps cannot strand a panel; buttons have hover/press scaling and UI click/open/close cues.
- **Satchel filters:** `All / Seeds / Crops / Finds / Tools`; hotkeys map to visible slots, and a filtered-out selection stays selected while still owned.
- **Smooth prompt icons:** world-anchored prompt medallions are projected and eased every frame (`RenderStepped`) so walking/turning glides instead of stepping at 10 Hz.
- **Upgraded axe & custom prompts:** the Woodcutter's Axe now upgrades at the Workshop Bench to **Reforged Ironwood Axe** (fewer hits, higher tree scale) and **Runewood Feller** (all trees, best yield); every forest tree is choppable, but trees beyond the current axe show a lock badge and brief "Too big for your axe" notice instead of chopping. All `ProximityPrompt`s use `Style.Custom`, replaced by the client `PromptUiController` circular icon buttons (tap/E/gamepad X) instead of Roblox's default `E` pill.
- **Forest lantern & rescue:** every player owns a **Storm Lantern** (`L` or the on-screen `LIGHT / SNUFF` button). At night, sea mist, or rain the deep forest is dark: arriving in the forest under those conditions grants a 60-second warning; entering unlit or staying past the warning and going deep triggers a **Lost in Heartwood Forest** dark-gray rescue screen and teleport back to the trailhead. A lit lantern pushes the dark back with a warm local glow.
- **Weather & collisions:** weather now includes common **Drifting Clouds** (localized shade over the mountain/forest) and **Breezy Coast** (wind gusts, drifting leaves, sway), with rain and storm weights reduced (6 / 2) and the old stormy weather mix softened. Bike parts are always non-colliding while riding and seated on the saddle; tree trunks collide while leaves, bushes, and flowers are non-colliding.
- **Controls & Guide** (`H` or `?`): keybind reference and tips, touch-aware.
- **Achievements / Starter Checklist:** five server-marked onboarding steps (First Sprouts 25, Market Visit 30, Make It Home 40, Explore the Cove 40, Find Serenity 65) live inside the Phone **Achievements** app and appear only when that app is tapped (never as a persistent HUD card). Claim buttons fire `OnboardingClaim`; **Dismiss starter goals** fires `OnboardingDismiss`; state syncs through `OnboardingSync` and is stored in `Onboarding`.
- **Held-harvest fix:** harvested crop items now equip an invisible Tool plus a separate hip-welded cosmetic model (`HeldHarvest_{id}` welded to `LowerTorso`, fallback root/torso) that is destroyed on deselect, switch, death, respawn, or leave. Final placement is pending a Studio visual check.

---

## World layout

- **Baseplate / terrain:** 1400×1400 baseplate; `TerrainBuilder` builds a single clean, non-overlapping tiled heightfield out to `WorldLayout.TerrainExtent = 680` with a 160-stud transition blend and smoothed height function. 20-stud cells subdivide to 10/5 studs only where they meet flat exclusions, tiles abut exactly with no layered slabs or z-fighting, and `surfaceAt` resolves from per-size top maps. The farm, market, avenue, lanes, shelter district, expansion farms, mountain range, and coast stay flat or custom-built.
- **Farm & spawn:** centre `(0, 0, 0)` with six planters, farmyard dressing, and the **SALT PINE FARM** sign.
- **Market:** raised plaza at `(0, 0, 180)`, 96×46, stalls at `x = -28 / 0 / 28`, workshop at `z = 208`.
- **Shelter district:** 3 columns × 4 rows, base `x = 250`, start `z = -142`, spacing 142, flat paved lanes and framing groves.
- **Mountain:** six connected blocky peaks (Saltpine Summit 130 studs, Mist Ridge 95, Quartz Spire 104, Saddle Knoll 75, Waterfall Shelf 65, Foothills Gateway 27) spanning x -390 to -94, z -140 to 170; 8 mountain forage nodes on trail landings/shelves; exclusion rect updated to `{ MinX = -430, MaxX = -90, MinZ = -180, MaxZ = 195 }`.
- **Coast:** 460-stud sand beach along `z -163..-95` with a seaward west notch around South Crag, pier to `z -252` plus a 32?10 T-head at `-255` and a floating slip finger at `(-18, -238)`; buoy line at `z -179`; ocean footprint `x -600..600, z -660..-163` with exclusion `{ MinX = -680, MaxX = 680, MinZ = -680, MaxZ = -95 }`; Boat Dock at the T-head and boat slip spawn `(-26, -236)`.
- **Shared anchors:** `src/shared/Config/WorldLayout.luau` is the single source of truth for flat areas, exclusion rectangles, and shelter lane positions.

---

## World map & expansion pass

### World build map (visual tracker)

- **Interactive viewer:** open `docs/world-map.html` (served with the `docs/` folder; no dependencies). Pan/zoom, hover tooltips, click-to-select feature cards, search, layer toggles persisted in localStorage, Explore/Tracker/Layers & Legend tabs, per-feature links (`#feature=<id>`), and a 14-item Studio checklist saved locally.
- **Static poster:** `docs/world-map.svg` is a standalone 1800x1200 printable atlas generated from the same data. **Editable source of truth:** `docs/world-map-data.js` (coordinates in studs, +X east, +Z down/forest, ocean at top). Rebuild the poster with `node scripts/build-world-map.mjs`.
- Coordinates/labels use the game's own axes rather than compass north: the ocean is at -Z (top), Heartwood Forest and the border ring are at +Z (bottom).
- **Shared app folders:** [`Obsidian/README.md`](Obsidian/README.md) (vault home note `docs/Home.md`), [`Figma/README.md`](Figma/README.md) (Figma Desktop import preview and update workflow), [`SFXMint/README.md`](SFXMint/README.md) (CC0 audio provenance in `src/assets/Sounds/`).

### Expansion Pass systems (code-complete, Studio pass pending)

| System | Implementation |
| --- | --- |
| **Border mountain ring** | `TerrainBuilder` adds 27 broad border massifs on the west, south, and east land sides (~95-130 stud tops, raw 104-142), with foothill aprons and zero heights on the coast/ocean side (`z < -95`). |
| **Denser interior peaks** | `MountainBuilder` builds six connected blocky peaks (27-130 studs) with ridges, saddle trails, a stone arch, two timber bridges, summit markers, benches/lamps, and a three-drop waterfall; `ExplorationService` places 8 mountain forage nodes on trail landings/shelves. |
| **Heartwood Forest** | `ForestService` spawns ~410 mixed-species trees (all non-bush trees choppable), 60 wild material caches, and the Heartwood Grove near `(70, 545)`; new travel destination **Heartwood Forest** lands in the Heartwood Grove clearing at `(57, 537)`, order 7, yaw 238, icon key `pine` (the old `(0, 500)` trailhead remains the forest rescue return point). |
| **Woodcutter's Axe & chopping** | Standalone `tool_axe` (`ToolKind = "Axe"`, granted/sanitized, not a tool tier). Equip it near a choppable tree; each swing (species/size-scaled required hits) advances a floating progress bar, idle swings reset after 6 s, and the final hit grants Cedar Timber plus chance rolls of Heartwood Plank, Forest Fiber, Pine Resin, or River Stone; trees respawn (28-50 s). |
| **Wild Material Caches** | Distinct world props gathered by proximity with cooldown/respawn and weighted material yields (x10 for admins). |
| **Heartwood Grove discovery** | Inspect the Whispering Heartwood shrine for the unique Mythic `rare_heartwood_bloom` (Heartwood Bloom, sell 250) and a one-time starter bundle (4 Heartwood Plank + 2 Pine Resin); recorded in the Journal, never duplicated on re-inspect. |
| **Materials & crafting** | `MaterialConfig` defines five non-sellable Material items (Cedar Timber, Heartwood Plank, Forest Fiber, Pine Resin, River Stone). Every furniture definition has `CraftCost`; Carpenter validates coins + materials atomically (rollback on failure). Adds Pine Bed (2x3), Pantry Cupboard (2x1), Framed Cove Painting (1x1), Pine Dining Table (3x2). Sell All protects craft materials. |
| **Indoor building** | `ShelterBuilder` marks interior floor parts `BuildInteriorFloor`; `ShelterState` syncs `InteriorMinX/MaxX/MinZ/MaxZ`, `InteriorFloorY`, `HasInterior`. `BuildController` raycasts yard + interior floors and accepts furniture only wholly in the yard or wholly in the interior; move mode spans both. |
| **Cove Bike** | Server-only `TransportService.luau` parks the scaled-up (1.35x) low-poly Cove Bike near the farm `(32, 26)`. Ride prompt mounts/welds it under the root (WalkSpeed 26, JumpPower 58, JumpHeight 8.6), the prompt hides while riding, `BikeRideController` plays a seated pedaling pose plus spinning wheels/crank, E parks it upright and restores prior stats/pose; death, respawn, and leave clean up and send it home. |
| **Ocean rework & boats** | `OceanConfig` + `OceanBuilder` replace the old invisible `OceanBarriers` (the bug that sealed the beach) with a 20?10 grid of region-tinted `FishingZone` water slabs (Shallows/Reef/OpenSea/DeepTrench), stepped seabed, extended pier + 32?10 T-head + floating boat slip, buoy rope line and "SHALLOWS END HERE" boards, BOAT DOCK sign/prompt, lighthouse islet with night beam, two fishing islands with palms/huts, shipwreck, coral reef, kelp forest, outer buoys/channel markers, sandbars, tide pools, and closed-loop ambient life (gulls, dolphins, whale spout, reef turtles, night plankton). _No walk-blocking ocean walls remain._ |
| **Boats, fishing regions & life** | `BoatService` owns boat rental/upgrades (Rowboat free, Cedar Skiff 180c+4 Cedar Timber, Tideglass Sailboat 520c+3 Heartwood+Pine Resin), one boat per player, seat/bounds/speed validation, 4 Hz soft wading pushback past `ShoreWalkLimitZ = -179`, outer fog limit `x -560..560, z -620..-184`, once-per-profile "Sail the Cove" idea, fish-school hotspots (1.3? luck), and drifting crates/message bottles. `FishingService`/client use server-derived regions and 14 fish across four pools; boat parts never block casts. `BoatController` renders Boat & Sea Chart panels, proximity pill, pushback toast/vignette, idea banner/arrow/beam, fog warning, tutorial card, edge-fog lerp. `ShoreWavesController` adds weather-reactive waves, rain pocks, and ambient motion. |
| **Admin materials** | `AdminService` tops up every MaterialConfig item to 9,999 every 2 seconds for admins (sync only when changed); passcode remains only in `AdminService.luau`. |
| **UI / audio pass** | Procedural pictograms replace letter glyphs on Phone apps, Travel bubbles, Satchel filter pills (including Materials), and Journal tabs; material tints, CraftCost owned/needed rows + Craft buttons with live refresh; `pine` travel icon; updated guide copy. Three CC0 SFXMint sounds are staged in `src/assets/Sounds/` for Creator Hub upload and `SoundConfig` wiring. |

---

## Architecture

### Server-authoritative by design

- Clients request actions; the server validates proximity, ownership, costs, cooldowns, rate limits, and bounds before mutating profile data.
- Profiles load through `DataService` into a session-locked in-memory table; all services mutate that profile and sync snapshots/events.
- Every new Phase 6 feature follows this pattern: lock toggles, move-furniture, onboarding claims/dismiss, settings updates, and world-feedback events are all server-validated.

### Bootstrap order

Server (`src/server/init.server.luau`): DataService → Inventory → Economy → AdminService → OnboardingService (with `OnboardingService.setEconomyService(EconomyService)` injected to avoid a require cycle) → Farming/Tool/Land/Merchant/Equip/Shelter/Atmosphere/Serenity/Social → snapshots include `LockedItems` and `Onboarding` → ready log.

Client (`src/client/init.client.luau`): `SettingsController.start()` → `SoundController.start()` → UI and `FeedbackController` → gameplay controllers/controllers in their existing order (Interaction, Build, Fishing, Music, Atmosphere, TravelCamera, TravelTransition, ShoreWaves, Perspective).

### Networking

`src/shared/Net.luau` creates one RemoteEvent per channel inside `ReplicatedStorage.SaltpineCoveNet`, plus RemoteFunctions for `GetSnapshot` and `GetAtmosphere`.

- **Server → client:** data sync, coins, inventory, plots, shelter, toasts, journal, tools, zones, merchant stock, fishing, weather, serenity, social, guestbook, plus Phase 6 `LockedItemsSync`, `WorldFeedback`, `OnboardingSync`, admin state sync, and the polish-pass `TravelTransition` fade event.
- **Client → server:** planting, watering, harvesting, buying, selling, furniture, shelter upgrades, foraging, fishing, travel, tool upgrades, land claims, merchant trades, visits, privacy, guestbook actions, settings updates, plus Phase 6 `LockItem`, `MoveFurniture`, `OnboardingClaim`, and `OnboardingDismiss`.
- Heavy channels are rate-limited per player (including the new lock/move/onboarding channels).

### Persistence

- DataStore name: `SaltpineCove_PlayerData`.
- Autosave every **120 seconds**, plus `PlayerRemoving` and `BindToClose` saves.
- Loads and saves retry up to 3 times.
- Profiles use a **session lock** with a 300-second TTL; stale locks can be reclaimed on the final retry.
- Invalid shelter items, rotated furniture, bad plot saves, malformed journal entries, oversized guestbook data, and invalid Phase 6 locked-item/onboarding/setting values are sanitized instead of resetting the profile.
- If Studio API access is disabled, the service falls back to in-memory profiles and never overwrites real data with defaults.

### Config-driven tuning

Every balance number lives in `src/shared/Config`, not in service code. That includes crops, prices, tool tiers, land, shelter, furniture, weather, serenity, exploration, fishing, travel, the Ferryman, SFX cues, and onboarding steps.

---

## Data schema (v7)

```lua
{
    SchemaVersion = 7,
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
        GraphicsQuality = "High", -- High | Lite
        ProtectUpgradeMaterials = true,
    },
    LockedItems = {
        -- ["crop_turnip"] = true,
    },
    Onboarding = {
        Steps = { --[[ ["first_sprouts"] = true ]] },
        Claimed = { --[[ ["first_sprouts"] = true ]] },
        Dismissed = false,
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

- Older profiles migrate in place; the version is never silently reset. Schema v7 adds the new setting fields, `LockedItems`, and `Onboarding`.
- `Shelter.PlacedItems` validates item IDs and generates missing UIDs.
- `Settings.Privacy` and `Guestbook` are optional for old profiles and default to an open, friendly cove; valid `PlotPrivacy` and `Privacy` are mirrored both ways.
- `LockedItems` only accepts literal `true` for known `ItemsConfig` ids; `Onboarding` only accepts known step ids.
- Guestbooks keep the newest 50 entries and clean message text.

---

## Project structure

```text
default.project.json               Rojo project definition
scripts/
  test-latest.ps1                  clean build + open Studio
  serve.ps1                        Rojo live sync
docs/                              phase testing checklists, jazz credits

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
      OnboardingConfig.luau        five-step starter checklist and rewards
      SoundConfig.luau             17-cue SFX registry (IDs, volume, pitch range)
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
      EconomyService.luau          coins, shops, selling, lock/protect, feedback
      AdminService.luau            server-only admin pass, top-up, walk speed
      OnboardingService.luau       starter checklist state, mark/claim/dismiss
      FarmingService.luau          plots, growth, mutations, harvesting
      EquipService.luau            held seed pouches, tools, hip-welded harvest cosmetic
      ShelterBuilder.luau          tier/pad/carpentry-stand models, yard + interior lanterns
      ShelterService.luau          zones, placement, pickup, atomic move, upgrades
      EnvironmentService.luau      trails, lamps, scenery, day/night
      TerrainBuilder.luau          single non-overlapping tiled heightfield, boulders
      JournalService.luau          discovery records and first finds
      ExplorationService.luau      biomes, expanded beach, forage nodes, respawns
      FishingService.luau          fishing state machine and loot
      TravelService.luau           validated fast-travel requests
      ToolService.luau             tool tiers, upgrades, live stats
      LandService.luau             deeds, barriers, plot registration, lanterns
      MerchantService.luau         Ferryman cycle, demand, rare stock
      AtmosphereService.luau       authoritative clock and weather
      SerenityService.luau         rest detection, charge, buffs
      SocialService.luau           visits, privacy, guestbook, clean host-leave teardown

  client/
    init.client.luau               client bootstrap
    Controllers/
      SettingsController.luau      persisted settings store + throttled server writes
      SoundController.luau         pooled SFX mixer, sound groups, volume ducking
      FeedbackController.luau      pooled 3D popups, bursts, pop-ins, breeze sway
      UIController.luau            HUD, phone menu, achievements, satchel, now playing, modals, journal, travel, settings, guide
      InteractionController.luau   plot/forage prompts, plot card, Brass Can AoE ring
      BuildController.luau         ghost, rotate, placement, pickup, direct move mode, comfort preview
      FishingController.luau       cast prompt, bobber, timing bar
      MusicController.luau         jazz playlist, crossfade, M mute
      AtmosphereController.luau    lighting, rain, mist, clouds, ambience
      TravelCameraController.luau  camera reset after travel/visit/respawn
      TravelTransitionController.luau  cozy screen fade for travel/visit/respawn
      PerspectiveController.luau   optional first-person camera toggle (P)
      ShoreWavesController.luau    shore foam, breakers, sea ripples

  assets/                          future models, sounds, images
```

---

## Testing & QA

### Automated checks

```powershell
# Compile every Luau file (full compile also catches register-limit errors)
Get-ChildItem src -Recurse -File -Filter *.luau | ForEach-Object {
    & .\.tools\luau\luau-compile.exe $_.FullName
}

# Build a place file
.\.tools\rojo\rojo.exe build default.project.json -o SaltpineCove.rbxlx

# Generate a sourcemap and run the type analyzer
.\.tools\rojo\rojo.exe sourcemap default.project.json -o sourcemap.json
.\.tools\luau-lsp\luau-lsp.exe analyze `
    --platform roblox `
    --definitions "@roblox=.tools/luau-lsp/globalTypes.d.luau" `
    --sourcemap sourcemap.json `
    --formatter=plain `
    src
```

Current state: parse clean, type analysis clean, `rojo build` clean.

### Manual checklists

- [Phase 1 — farming, economy, persistence](docs/PHASE1_TESTING.md)
- [Phase 2 — shelter, Build Mode, furniture](docs/PHASE2_TESTING.md)
- [Phase 3 — mountain, coast, fishing, journal](docs/PHASE3_TESTING.md)
- [Phase 4 — tools, land, Ferryman](docs/PHASE4_TESTING.md)
- [Phase 5 — atmosphere, serenity, visits, guestbook](docs/PHASE5_TESTING.md)
- [Phase 6 — QoL, game feel, polish, and two-player live-server checks](docs/PHASE6_TESTING.md)

### Clean-build rule

`SaltpineCove.rbxlx` and `sourcemap.json` are local artifacts. Rebuild from source instead of trusting a saved Studio Play session; generated stands, vendors, zones, and terrain are recreated at runtime.

---

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Nothing persists | Studio API access disabled | **Game Settings → Security → Enable Studio Access to API Services** |
| Duplicate pads, stands, or terrain | Saved Play session kept runtime objects | Rebuild with `scripts\test-latest.ps1` |
| "Lighting Technology Migration" popup | Old place file | The project sets `Lighting.Technology = "Voxel"`; click **Continue** once on old places |
| Vendors are blocky | Avatar service unavailable | Expected fallback; retry later or check Output for the avatar warning |
| No jazz | Muted, SFX/volume slider low, or audio unavailable | Press `M`; check Settings audio sliders and `SoundService`; track list in `docs/JAZZ_PLAYLIST.md` |
| Build Mode refuses placement | Wrong pad, occupied cell, or cap reached | Travel to **Homestead**, check the grid and capacity badge |
| A tool upgrade is refused | Not near the bench, missing coins/materials, or max tier | Use `U` near the Workshop Bench and check the reserve |
| Land deed will not unlock | Missing coins, forage materials, or already owned | Check the deed prompt and the Land tab |
| Ferryman is away | Roulette missed its 25% minute roll | Wait for the arrival toast or check the docked HUD pill; next spin happens each minute |
| Sell All keeps items | Item is locked or protected upgrade material | Unlock the row or turn off **Protect Upgrade Materials** |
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
| **6** | QoL, settings/admin, audio/feedback polish, onboarding, move mode, held-harvest fix, 2-player hardening, phone menu, terrain/travel/transition/sign polish | ✅ Implemented — Studio/live checklist pending |
| **Expansion** | Border ring, denser interior peaks, Heartwood Forest + axe/chop + caches, Heartwood Grove, material crafting + 4 furniture pieces, indoor Build Mode, Cove Bike, ocean rework + boats + regions + 14 fish, admin materials, procedural pictograms/UI, world map | Implemented in code; Studio checklist in `docs/PHASE6_OCEAN_TESTING.md` pending |

### Ideas for later

- More crop varieties and seasonal demand.
- Additional furniture sets and shelter decor slots.
- More mountain/coast foraging routes and rare events.
- Deeper guestbook and visit features.
- Optional accessibility and performance passes.

---

## Known issues

- **Held-harvest hip cosmetic:** code-complete (invisible Tool + hip-welded cosmetic cleaned up on deselect/switch/death/leave); final visual placement should be eyeballed in Studio across avatar body scales.
- **Two-player visits:** visit, privacy, disconnect, guestbook, and Build Mode cleanup paths are hardened and ready for a live-server pass with two real players; see the Phase 6 checklist.

---

## Docs & credits

- [Jazz playlist and track credits](docs/JAZZ_PLAYLIST.md) · [CSV](docs/JAZZ_PLAYLIST.csv)
- [Project handoff notes](PROJECT_HANDOFF.md)
- World map: [interactive](docs/world-map.html) · [static poster](docs/world-map.svg) · [data](docs/world-map-data.js)
- App folders: [Obsidian](Obsidian/README.md) · [Figma](Figma/README.md) · [SFXMint](SFXMint/README.md)
- Phase checklists: [1](docs/PHASE1_TESTING.md) · [2](docs/PHASE2_TESTING.md) · [3](docs/PHASE3_TESTING.md) · [4](docs/PHASE4_TESTING.md) · [5](docs/PHASE5_TESTING.md) · [6, including expansion](docs/PHASE6_TESTING.md)

Built with **Roblox**, **Luau**, and **Rojo**. The world, furniture, trees, vendors, and UI are generated procedurally in Luau; the only external content is the public Roblox avatar service and the Creator Store music tracks.

The previous project in this repository (a Volleyball Legends prototype) is preserved on the `legacy/volleyball-legends` branch and the `legacy-volleyball-legends` tag. `main` is Saltpine Cove.
