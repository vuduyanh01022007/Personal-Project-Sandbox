# SFXMint audio assets

CC0 sound effects downloaded from [SFXMint](https://sfxmint.com) for Saltpine Cove's expansion feedback pass. The canonical game assets live in [`src/assets/Sounds/`](../src/assets/Sounds/) so Rojo packages them under `ReplicatedStorage.Assets.Sounds`; this folder holds the dashboard proof and this index.

## Files in `src/assets/Sounds/`

| File | Bytes | Description / planned use |
| --- | ---: | --- |
| `chop-branch-axe-02.wav` | 139,838 | SFXMint `axe-chopping-wood-02` (Branch Axe Chopping Wood 02, 0.79 s). Axe chopping through a branch; planned for `ChopWood` / tree chopping feedback. |
| `bike-bell-01.wav` | 249,658 | SFXMint `bicycle-01` (Bell Bicycle 01, 1.42 s). Bicycle bell; planned for mounting the Cove Bike (`BikeBell`). |
| `soft-add-item-pop-67.wav` | 48,330 | SFXMint `ui-pop-67` (Soft Add Item Pop 67, 0.27 s). Soft UI pop; planned for `PlantSeed` (currently silent) or `ForagePick`. |
| `sfxmint-manifest.json` | — | Machine-readable provenance: slug, source page, duration, byte size, SHA-256, license, intended cue, suggested volume/pitch. No API keys. |
| `SOUNDS.md` | — | How to upload the WAVs to Creator Hub and swap `rbxassetid://` IDs into `SoundConfig.luau`. |

## Files in `SFXMint/`

| File | Description |
| --- | --- |
| `README.md` | This index and access setup notes. |
| `sfxmint-dashboard-screenshot.png` | Screenshot of the signed-in Firefox SFXMint dashboard (`API keys` page, masked keys only). |

## Access setup

- Windows user environment variable `SFXMINT_API_KEY` is set from the local key file the user added; the temporary key file was removed after validation and is ignored by `.gitignore`.
- API search and WAV downloads were validated on 2026-12-16; all three files matched SFXMint's published SHA-256 and byte counts.
- **Never commit the key.** API downloads do not appear in SFXMint's "My sounds" dashboard list, which is why the screenshot is from the API keys page.
- To wire audio in-game: upload the WAVs in Creator Hub, then edit `src/shared/Config/SoundConfig.luau` with the returned `rbxassetid://` values. See `src/assets/Sounds/SOUNDS.md`.
