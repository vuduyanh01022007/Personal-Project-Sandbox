# Saltpine Cove — Project Home

Cozy, server-authoritative seaside homestead for Roblox. This vault covers the project's planning, world map, testing guides, and expansion notes. Code and the root handoff live one folder up in the repository.

## Workflow & progress

- [[Workflow]] - development loop, decision chain, workstreams, recent chain-of-thought entries, and open items.
- [[Workflow.canvas]] - visual Obsidian canvas of the request -> server -> client -> verify -> ship loop with subsystem cards.
- [[PHASE6_TESTING]] - interactive Studio and live-server checklist.

## World build map

- [Interactive world map](world-map.html) — pan/zoom, layer toggles, click features, search, build tracker, and Studio checklist (open in a browser or serve the `docs/` folder).
- [Static world map poster](world-map.svg) — printable 1800×1200 atlas sheet generated from the same data.
- [World map data](world-map-data.js) — the single human-editable source for coordinates, layers, markers, peaks, and tracker items.
- Rebuild the poster after editing data:

  ```powershell
  node scripts/build-world-map.mjs
  ```

## Expansion pass (uncommitted → verify in Studio)

Implemented in code and awaiting the interactive Studio visual pass (see [[PHASE6_TESTING]] and the map's Tracker tab):

- **Border mountain ring** — tall terrain wall on the west, south, and east land edges only; coast and ocean stay open.
- **Denser shorter interior mountains** — six new 18–24-stud peaks in the mountain basin, all below the 81-stud Main Cliff.
- **Heartwood Forest** — dense mixed forest, Woodcutter's Axe, 105 choppable trees, 60 wild material caches, and the `Heartwood Forest` fast-travel destination at `(0, 500)`.
- **Heartwood Grove** — hidden stone ring and shrine near `(70, 545)` granting the unique `rare_heartwood_bloom` discovery.
- **Furniture crafting** — five Material items, `CraftCost` on every furniture definition, coin + material validation, four new furniture pieces, and Sell All protection.
- **Indoor building** — `BuildInteriorFloor` raycast and region checks for Tent, Cabin, and Cottage interiors plus move mode.
- **Cove Bike** — server-managed transport near the farm, mount/park, speed boost, death/respawn cleanup.
- **Expanded ocean** — larger water/sea-floor sheets and invisible shoreline/pier/ocean barriers with a pier gap.
- **Admin materials** — 9,999+ material top-up alongside coin top-up (passcode remains only in `AdminService.luau`).
- **UI pass** — procedural category pictograms, Materials filter and crafting rows, Craft buttons, live refresh, `pine` travel icon, updated guide copy.

## Testing guides

- [[PHASE1_TESTING]] — core farming loop
- [[PHASE2_TESTING]] — shelter, furniture, Build Mode
- [[PHASE3_TESTING]] — Mountain & Coast, foraging, fishing, journal
- [[PHASE4_TESTING]] — land expansion, tools, Ferryman
- [[PHASE5_TESTING]] — atmosphere, weather, serenity, social
- [[PHASE6_TESTING]] — quality of life, settings, polish, and the expansion Studio checklist

## Audio (SFXMint)

CC0 sound originals and provenance live in `src/assets/Sounds/` with details in `src/assets/Sounds/SOUNDS.md` and `src/assets/Sounds/sfxmint-manifest.json`.

| Asset | Planned use |
| --- | --- |
| `chop-branch-axe-02.wav` | chopping trees |
| `bike-bell-01.wav` | Cove Bike mount bell |
| `soft-add-item-pop-67.wav` | planting seed / material pickup |

Roblox needs these uploaded to Creator Hub first; then swap the returned `rbxassetid://` IDs into `src/shared/Config/SoundConfig.luau`. Do not commit API keys.

## Desktop app folders

| Folder | What it holds |
| --- | --- |
| [Obsidian](../Obsidian/README.md) | Vault guide/index. The live vault is the repo root, with this `docs/` folder holding the notes (`Home.md`, phase checklists, jazz playlist). `.obsidian/` workspace state stays local and ignored. |
| [Figma](../Figma/README.md) | World map SVG/preview, decal & decoration kit (`saltpine-cove-decal-kit.svg` + 9 standalone decals + preview), Figma import screenshot, and re-import workflow. |
| [SFXMint](../SFXMint/README.md) | SFXMint dashboard proof screenshot and audio index. The actual CC0 WAV files and manifest live in `src/assets/Sounds/`. |

## Repository docs

- [README](../README.md) - gameplay, controls, architecture, data schema
- [Project handoff](../PROJECT_HANDOFF.md) - implementation details and status
- [Jazz playlist](JAZZ_PLAYLIST.md)
