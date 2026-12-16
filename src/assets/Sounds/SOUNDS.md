# Saltpine Cove sound assets

Three CC0 library sounds were downloaded from [SFXMint](https://sfxmint.com) for the expansion's new feedback cues. They are local WAV originals; see `sfxmint-manifest.json` for exact titles, source pages, byte sizes, SHA-256 hashes, and suggested cue settings.

| Local file | Source slug | Length | Planned cue |
| --- | --- | --- | --- |
| `chop-branch-axe-02.wav` | `axe-chopping-wood-02` | 0.79 s | `ChopWood` (or override `HarvestPop`) for chopping a tree |
| `bike-bell-01.wav` | `bicycle-01` | 1.42 s | `BikeBell` when mounting/parking the Cove Bike |
| `soft-add-item-pop-67.wav` | `ui-pop-67` | 0.27 s | `PlantSeed` (currently silent) or `ForagePick` for caches |

## Wiring in Roblox

Roblox cannot play repository files directly. `rbxasset://sounds/...` built-ins and uploaded `rbxassetid://...` IDs are used instead.

1. In Roblox Studio, open **Window → Asset Manager → Bulk Import** (or Creator Hub → Creations → Audio) and upload the three WAV files from this folder to the experience.
2. Copy each uploaded asset ID and put it into `src/shared/Config/SoundConfig.luau`:
   - Fill `PlantSeed.SoundId` with the uploaded `soft-add-item-pop-67.wav` ID (it is currently `""` and silently skipped).
   - Optionally add `ChopWood` and `BikeBell` cues using the suggested volume/pitch values from `sfxmint-manifest.json`.
3. If adding dedicated `ChopWood` / `BikeBell` cues, route `ForestService`'s chop `fireWorldFeedback` kind and the `TransportService` mount toast to those cue names (or keep sharing `HarvestPop` / `PlantSeed` until then).
4. Re-run the Luau checks and a Rojo build after editing `SoundConfig.luau`.

License: CC0 1.0 Universal — public domain, no attribution required. Provenance and hashes are kept in `sfxmint-manifest.json`.
