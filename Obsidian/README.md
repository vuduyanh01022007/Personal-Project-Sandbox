# Obsidian vault notes

The project's Obsidian vault is the **repository root** (`Personal-Project-Sandbox`), opened with Obsidian Desktop 1.15.1. Documentation notes live in [`docs/`](../docs/) so they stay separate from game code, and `.obsidian/` workspace state is intentionally not committed.

## Vault files

| File | Description |
| --- | --- |
| [`docs/Home.md`](../docs/Home.md) | Vault home / MOC: expansion summary, world map links, audio index, and links to all testing guides. |
| [`docs/PHASE6_TESTING.md`](../docs/PHASE6_TESTING.md) | Phase 6 + expansion + world-map + audio Studio checklists. |
| [`docs/PHASE1_TESTING.md`](../docs/PHASE1_TESTING.md) … [`PHASE5_TESTING.md`](../docs/PHASE5_TESTING.md) | Earlier phase testing notes. |
| [`docs/JAZZ_PLAYLIST.md`](../docs/JAZZ_PLAYLIST.md) / [`.csv`](../docs/JAZZ_PLAYLIST.csv) | Soft jazz BGM playlist and track credits. |
| [`README.md`](../README.md) / [`PROJECT_HANDOFF.md`](../PROJECT_HANDOFF.md) | Repository overview and implementation handoff, readable in Obsidian at the root. |
| [`Obsidian/README.md`](README.md) | This folder guide. |

## World map inside Obsidian

- [`docs/world-map.html`](../docs/world-map.html) — interactive map (open in a browser).
- [`docs/world-map.svg`](../docs/world-map.svg) — printable static poster.
- [`docs/world-map-data.js`](../docs/world-map-data.js) — editable source of truth for locations and build tracker.

## Vault notes

- Obsidian's auto-created `SaltpineCone/` folder (from the first vault attempt) is left untouched and **not** committed.
- `.obsidian/` holds per-machine UI state (workspace layout, core plugins); it is ignored in git so sync does not overwrite another machine's workspace.
- Wikilinks like `[[PHASE6_TESTING]]` resolve across `docs/` automatically.
