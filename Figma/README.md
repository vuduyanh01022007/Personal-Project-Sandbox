# Figma design reference

The Saltpine Cove world build map poster was imported into Figma Desktop (`126.13.5`) as an editable vector frame. The cloud draft is **Untitled** in **Drafts** on the Vũ Duy Anh team (Figma file menu → File name → rename to `Saltpine Cove – World Build Map`). The generated `docs/world-map.svg` remains the source of truth; re-import after map data changes.

## Files

| File | Description |
| --- | --- |
| `saltpine-cove-world-map.svg` | Copy of `docs/world-map.svg` at the time of Figma import (1800×1200 standalone vector poster with text layers). |
| `saltpine-cove-world-map-preview.png` | Rendered 1800×1200 preview of the poster for quick viewing and for dropping into Figma slides. |
| `figma-import-screenshot.png` | Screenshot of the Figma Desktop canvas after pasting the SVG: the map is an editable `Frame` with editable text layers and vector layers. |
| `README.md` | This description and update workflow. |

## Updating

1. Edit `docs/world-map-data.js` and regenerate the poster:

   ```powershell
   node scripts/build-world-map.mjs
   ```

2. Open `docs/world-map.svg` in a browser or Figma Desktop and paste it onto a Figma page as a new frame (or paste over the old frame).
3. Copy `docs/world-map.svg` back to `Figma/saltpine-cove-world-map.svg` and regenerate `saltpine-cove-world-map-preview.png` if you want the repo snapshot to match.

No Figma account tokens or secrets are stored in this repository.
