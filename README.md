# 🌲 Saltpine Cove

A cozy seaside homestead on Roblox. Farm a small plot by the water, build and
upgrade a cabin, then wander the pine-covered mountain and the tide line for
forage, fish, and rare finds.

Saltpine Cove is a **single-player-first, server-authoritative** farming and
shelter-building game. Progress is persistent, the economy is earned (no
pay-to-win shortcuts), and the world is designed to be a calm place you return
to rather than a grind.

> **Status:** Pre-Phase 1 — project scaffold only. Phase 1 (core architecture,
> persistence, economy, and the first farming loop) is next.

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

## Core loop (target)

```text
clear soil → plant seeds → water & wait → harvest
      → sell at the cove → buy seeds/tools → expand plot & cabin
      → explore mountain/sea for rarer goods
```

---

## Roadmap

### Phase 1 — Core Architecture & Farming MVP *(current focus)*
- Rojo project structure, shared config, server/client boundaries
- Player data persistence with schema versioning, autosave, and safe shutdown
- Basic economy: coins, transactions, and a sell loop
- First farming loop: plots, soil states, seeds, growth, watering, harvest
- Minimal HUD for coins, inventory, and plot interaction

### Phase 2 — Modular Shelter Building & Cozy Placement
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

---

## Tech stack

| Piece | Choice |
| --- | --- |
| Engine | Roblox |
| Language | Luau |
| Project sync | [Rojo](https://rojo.space/) |
| Persistence | `DataStoreService` with session locking and versioned profiles |
| Architecture | Server-authoritative state; client sends intents, server validates |

## Project structure

```text
default.project.json        Rojo project definition
src/
  shared/                   ReplicatedStorage.Shared — config, types, utilities
    Config/                 crops, economy tuning, item definitions
    Types/                  shared Luau type definitions
    Util/                   pure helpers
  server/                   ServerScriptService.Server
    Services/               data, economy, farming, plot lifecycle
    Systems/                growth ticks, save scheduling, world setup
  client/                   StarterPlayerScripts.Client
    Controllers/            input, HUD, plot interaction
    UI/                     screens and reusable components
  assets/                   ReplicatedStorage.Assets — models, sounds, images
```

Only folders and the Rojo project exist today; modules land in Phase 1.

## Getting started

Requirements: Roblox Studio and the [Rojo Studio plugin](https://rojo.space/docs/).

```powershell
# Build a place file
.tools/rojo/rojo.exe build -o SaltpineCove.rbxlx

# Or live-sync into Studio
.tools/rojo/rojo.exe serve
```

Open the built place (or connect the Studio plugin to the running server) and
press **Play**.

## Conventions

- The server owns coins, inventory, crops, and plot state. Clients request
  actions; the server validates and replicates results.
- Tunable numbers live in `src/shared/Config`, never hard-coded in systems.
- Save schemas are versioned and migrated, never silently reset.
- Build output (`*.rbxlx`) and local tooling (`.tools/`) stay out of git.

---

## Legacy

The previous project in this repository (a Volleyball Legends prototype) is
preserved on the `legacy/volleyball-legends` branch and the
`legacy-volleyball-legends` tag. `main` starts fresh with Saltpine Cove.
