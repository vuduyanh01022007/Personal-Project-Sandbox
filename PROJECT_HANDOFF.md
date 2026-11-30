# Saltpine Cove — Project Handoff

**Repository:** `C:\Users\Admin\Documents\Personal-Project-Sandbox`
**Remote:** `https://github.com/vuduyanh01022007/Personal-Project-Sandbox.git`
**Branch:** `main`
**Latest code commit:** `1854de0` — “Fix tent entrance, rotate carpentry stand with vendor, and use grass build pads”
**Latest repo commit:** `152078d` — “Update handoff and Phase 2 checklist for latest fixes”
**Previous milestones:** `30bf0c3` Phase 2, `dfcf9c7` initial handoff
**Status:** Phase 1 stable; Phase 2 implemented, built, and lightly inspected. A full interactive Phase 2 Studio test pass is still pending. The held harvested-plant visual bug is still open.
**Clean test build:** `SaltpineCove.rbxlx` was rebuilt from source and opened in Studio at session close; press Play (F5) there.

### Last session fixes (`1854de0`)

- **Tent:** removed the black blocking front interior panel; tent now has an open front, a dark back wall, a rolled front flap, and sits on the grass pad.
- **Carpentry stand:** rotated 180° to face the farm/spawn so its physical CARPENTRY signboard and prompt are visible. Added `CarpentryVersion = 2` so old saved stands rebuild automatically.
- **Carpentry vendor:** added **Bram the Carpenter**, public Roblox avatar user ID `156`, with a name tag and R15 idle animation, behind the stand.
- **Build lot:** all shelter pads changed from dark dirt/wood to plain **Grass** matching the baseplate, retaining the stone/Slate border.

These fixes are in code but the new visuals/interactions still need an interactive Play test.

---

## 1. What this game is

Saltpine Cove is a cozy seaside homestead game on Roblox:

- Farm a small plot beside the cove.
- Upgrade from a tent to a cabin to a coastal cottage.
- Furnish a personal build yard.
- Later phases add mountain/sea exploration, fishing, foraging, land expansion, tool tiers, weather, social visits, and serenity.

The game is designed to be **single-player-first**, but the architecture is server-authoritative and per-player where practical.

Project pillars: cozy not idle, a place of your own, exploration rewards curiosity, earned progression.

---

## 2. Current project status

### Phase 1 — implemented and tested by the user

- Rojo project with shared/server/client boundaries.
- Strict Luau (`--!strict`) across all modules.
- Server-authoritative economy, inventory, farming, persistence.
- Versioned DataStore profiles, autosave, save-on-leave, BindToClose fallback.
- Seed shop, selling stand, planting/watering/growth/harvest loop.
- Cozy programmatic UI.
- Raised planter plots with offline-safe timestamp growth.
- Procedural crop visuals.
- Holdable item Tools (seed pouch, harvested plant bundle, copper watering can).
- Shopkeeper and seller NPCs using public Roblox avatars.
- Physical wooden stand signs.
- Number-key hotbar selection.
- Per-crop sell 1 / custom quantity / sell all controls.

### Phase 2 — implemented, built, awaiting full interactive verification

- Three shelter tiers and procedural visuals.
- Grid-snapped furniture placement and pickup.
- Build Mode with a translucent ghost, rotation, grid overlay, and capacity.
- Six furniture items with comfort scores.
- Comfort HUD.
- Carpentry & Shelter Shop with Furniture and Shelter tabs.
- Furniture purchase and shelter tier upgrades.
- Persistent furniture placements, rotations, and campfire/lantern lit states.
- Per-player shelter zones.

### Not implemented yet

- Phase 3: mountain/sea exploration, fishing, foraging, discovery journal.
- Phase 4: tool tiers, land expansion, traveling merchant.
- Phase 5: dynamic weather, day/night, serenity, visiting friends.

---

## 3. Critical open bug

### Held harvested plant still sits awkwardly near the avatar’s head/bouquet

This bug was reported multiple times and is **not fixed yet**. The user explicitly said to keep it in mind and that they will test it after every future patch.

**Current state after commit `b55a3c7` (Phase 2 did not change this system):**

- The held plant is created by `src/server/Services/EquipService.luau` in `buildHarvestBundle`.
- The bundle was lowered to a base around `CFrame.new(0, -0.82, -0.62)` relative to the Handle and given smaller, more open leaves.
- It still visually appears around the character’s head/shoulder when selected in the user’s screenshots.
- The avatar is wearing a large red/black bouquet accessory at the head, which occupies the same screen space and makes the issue more obvious. The user said the bouquet is part of the avatar and should be ignored.

**Likely next fixes to investigate:**

1. The equipped Tool pose raises the right arm; the `Handle` is at the hand. The model may be correct but the hand itself is near the head.
2. Do not keep trying to move geometry only. Inspect `Tool.Grip`; try an explicit grip offset/rotation.
3. Consider bypassing the Tool grip entirely for the held plant:
   - Build the plant as a model with a root part.
   - Weld the root to `Character.RightHand` with a `Weld`/`Motor6D` and an explicit `C0`/`C1`.
   - Store/clean it up on selection change, respawn, and death.
4. Another option is to dramatically offset the tool/handle down/outward or rotate the plant horizontally away from the face.
5. Test while the right arm is in the tool hold animation, and with a large head accessory equipped.

Do not remove the bouquet/normalize the avatar. The problem should be solved in our held model/grip.

---

## 4. Environment and tooling

### Required tools already downloaded under `.tools/` (git-ignored)

- Rojo: `.tools/rojo/rojo.exe` (v7.7.1)
- Luau LSP: `.tools/luau-lsp/luau-lsp.exe` (v1.70.1)
- Roblox API type definitions: `.tools/luau-lsp/globalTypes.d.luau`
- Luau compiler: `.tools/luau/luau-compile.exe`

### Important commands

From the repo root:

```powershell
# Clean rebuild and open the latest place in Studio
.\scripts\test-latest.ps1

# Live-sync source into an open Studio place
.\scripts\serve.ps1
```

Rojo serve endpoint: `localhost:34872`.

### Typecheck command used successfully

```powershell
.\.tools\rojo\rojo.exe sourcemap -o sourcemap.json
$out = .\.tools\luau-lsp\luau-lsp.exe analyze --sourcemap=sourcemap.json --definitions="@roblox=.tools/luau-lsp/globalTypes.d.luau" --platform=roblox src 2>&1 | Out-String
"TypecheckExit=$LASTEXITCODE"
$out
```

At handoff: **TypecheckExit=0**, all **20** Luau files parse, and `rojo build` succeeds.

### Parse check

```powershell
Get-ChildItem -Recurse -File src -Include *.luau | ForEach-Object {
  & .\.tools\luau\luau-compile.exe --only-parse $_.FullName
}
```

### Build

```powershell
.\.tools\rojo\rojo.exe build -o SaltpineCove.rbxlx
```

`SaltpineCove.rbxlx` is a local build artifact and is git-ignored. Always prefer rebuilding from source rather than trusting a saved Studio Play session.

### Studio persistence

Studio → **Game Settings → Security → Enable Studio Access to API Services**.

If disabled, DataService falls back to in-memory profiles and logs a warning. Gameplay still works; persistence does not.

---

## 5. Repository / module map

```text
default.project.json
scripts/
  test-latest.ps1        clean build + open Studio
  serve.ps1              Rojo live sync

src/
  shared/
    Types.luau           PlayerData, PlotState, ShelterState, ItemDef, etc.
    Net.luau             centralized remotes
    Config/
      CropsConfig.luau
      ItemsConfig.luau
      ShelterConfig.luau
      FurnitureConfig.luau
    Utils/
      GridMath.luau
    Models/
      FurnitureModels.luau
  server/
    init.server.luau
    Services/
      DataService.luau
      InventoryService.luau
      EconomyService.luau
      FarmingService.luau
      EquipService.luau
      ShelterBuilder.luau
      ShelterService.luau
  client/
    init.client.luau
    Controllers/
      UIController.luau
      InteractionController.luau
      BuildController.luau
  assets/
docs/
  PHASE1_TESTING.md
  PHASE2_TESTING.md
README.md
```

### Server bootstrap order (`src/server/init.server.luau`)

1. `Net.init()`
2. `DataService.init()`
3. `EconomyService.init()`
4. `FarmingService.init()`
5. `EquipService.init()`
6. `ShelterService.init()`
7. Register `DataSync` after services.
8. Register `GetSnapshot` RemoteFunction.

This order matters: `FarmingService` and `ShelterService` register player-data callbacks before the bootstrap sends the initial snapshot.

---

## 6. Networking

`Net.luau` creates a folder `ReplicatedStorage.SaltpineCoveNet` with remotes.

### Server → client

- `DataSync` — initial full snapshot.
- `CoinsChanged`
- `InventoryChanged`
- `PlotUpdated`
- `ShelterStateSync` — full shelter state after load/place/remove/upgrade/toggle.
- `Toast` — `(message, tone)`.
- `OpenPanel` — `"Shop" | "Sell" | "Shelter"`.

### Client → server

- `EquipItem` — selected held item ID or nil.
- `PlantRequest`
- `WaterRequest`
- `HarvestRequest`
- `BuySeed`
- `SellCrop`
- `SellAll`
- `BuyFurniture`
- `PlaceFurniture` — `(itemId, gridX, gridZ, rotation)`.
- `RemoveFurniture` — `(uid)`.
- `UpgradeShelter`.

### RemoteFunction

- `GetSnapshot` — initial snapshot; waits for loaded player data.

The server always validates item ownership, coins, capacity, bounds, overlap, rotation, and plot ownership.

---

## 7. Data schema (v2)

```lua
{
    SchemaVersion = 2,
    Coins = 100,
    Inventory = {
        seed_turnip = 3,
        tool_watering_can = 1,
        -- furniture ids appear after purchase
    },
    Plots = {
        -- ["plot_1"] = { SeedId = "seed_turnip", PlantedAt = ..., WateredAt = ... },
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
    Journal = {}, -- reserved for Phase 3
}
```

### DataService behavior

- DataStore name: `SaltpineCove_PlayerData`.
- Autosave every 120 seconds.
- Saves on `PlayerRemoving` and `BindToClose`.
- Retries loads/saves.
- Uses in-memory profile fallback if Studio API access is disabled.
- Never overwrites existing data with defaults after a failed load.
- `Shelter.PlacedItems` is sanitized: validates ItemId via `FurnitureConfig`, generates missing Uids, normalizes rotation, floors grid coordinates, preserves optional `State.IsLit`.
- `SCHEMA_VERSION = 2`; Phase 1 profiles migrate safely.
- `DataService` APIs: `getData`, `waitForData`, `onPlayerDataLoaded`, `forEachLoadedPlayer`, `saveNow`, `init`.
- Shelter data is exposed through `ShelterService.getState(player)` and included in `ClientSnapshot.Shelter`.

---

## 8. Phase 1 implementation summary

### Crops

| Crop | Grow | Seed | Sell | Water multiplier |
| --- | --- | --- | --- | --- |
| Coastal Turnip | 30s | 10c | 18c | 1.5× |
| Mountain Mint | 60s | 25c | 46c | 1.5× |
| Sea Lavender | 120s | 55c | 110c | 1.6× |
| Golden Tea Leaf | 240s | 120c | 260c | 1.75× |

- Starting coins: 100.
- Starting inventory: 3 turnip seeds + 1 copper watering can.
- Growth derives from `PlantedAt`/`WateredAt` timestamps, so offline growth works.
- Watering accelerates remaining growth; watering at different times produces correct ready times.
- Plot ownership is implicit in the player’s saved `Plots` data, reserved in server sessions.
- Harvests add crops; selling supports 1, typed quantity, sell-all-of-crop, and global sell-all.
- HUD hotbar differentiates SEED / HARVEST / TOOL.
- Number keys 1–9 select hotbar/build slots.
- Default Roblox backpack UI is disabled to avoid duplicate bars.

### World test layout

- Farm: 2×3 raised planter grid around spawn, at roughly `x = ±12`, `z = -12 / 0 / 12`.
- Seed Shop: `(-18, 0, 24)`.
- Selling Stand: `(18, 0, 24)`.
- Vendors:
  - Moss / Seed Keeper behind the Seed Shop.
  - Fern / Cove Seller behind the Selling Stand.
  - Loaded from public Roblox user IDs `1` and `16` via `Players:CreateHumanoidModelFromUserIdAsync`.
  - Compact name tags above them.
- Stands have physical wooden signboards with fixed-canvas SurfaceGui text, not floating BillboardGui boards.

### Held item Tools

`EquipService.luau` creates server-owned cosmetic Tools based on hotbar selection:

- Seed → small burlap seed pouch with crop-colored tag.
- Harvested crop → crop-specific plant bundle.
- Copper watering can → procedural copper can with spout and rose.

The client sends `EquipItem` whenever selected item changes; the server validates ownership and equips/rebuilds the Tool. Tools are cleaned up on death/respawn and player removal.

**Known bug:** harvested plant bundle placement/grip is still awkward.

---

## 9. Phase 2 implementation summary

### Shelter tiers (`ShelterConfig.luau`)

| Tier | Name | Grid | Furniture cap | Cost to reach |
| --- | --- | --- | --- | --- |
| 1 | Canvas Camp Tent | 12×12 cells / 24×24 studs | 8 | default |
| 2 | Pine Mountain Cabin | 16×16 / 32×32 | 18 | 250 Coins |
| 3 | Sea-View Coastal Cottage | 20×20 / 40×40 | 32 | 750 Coins |

`UpgradeCost` is stored on the target tier; Recipes are `{ Coins, Items }` so Phase 3 rare materials can be added.

### Shelter zones

- `Workspace.ShelterZone` is a **Folder**, not a single pad.
- Each player gets a personal zone model named `Shelter_<UserId>` inside it.
- First lane is at `x = 44`, `z = 0`; lane spacing is 64 studs.
- `ShelterZone` folder is a runtime-generated container.
- On startup, saved runtime zone models in that folder are destroyed; zones are rebuilt from saved data when players load.
- `ShelterBuilder.buildZone` creates:
  - Floor/pad with tier-specific size. **The pad is now plain grass** matching the baseplate with a stone border on every tier.
  - Shelter visual behind the pad at `z = halfZ + 4`.
  - `Furniture` folder.
  - `OwnerUserId` and `Tier` attributes.
  - `ShelterZone` CollectionService tag.
- The **Carpentry & Shelter Stand** is a separate generated model named `CarpentryStand` at approximately `(44, 0, -28)`. It is rotated to face the farm/spawn (positive Z), so its physical sign and prompt face the player. It opens the Shelter panel via a ProximityPrompt.
- The stand has a **Carpentry vendor**: avatar user ID `156`, display name **Bram**, role **Carpenter**, behind the counter with a compact name tag. The stand has `CarpentryVersion = 2`; old saved stands are rebuilt.

### Shelter visuals

- Tier 1: pitched canvas tent, wooden stakes, open front, dark back wall, rolled front flap, grass clearing pad. The old black front interior panel has been removed.
- Tier 2: cedar/pine cabin, porch, posts, pitched slate roof, framed windows, chimney.
- Tier 3: whitewashed cottage, wrap-around deck, large panoramic window, overhanging roof, chimney.
- Shelter visual parts are mostly non-collidable; the pad is collidable. Furniture is placed on the pad.

### GridMath

- `GRID_SIZE = 2`.
- `WorldToGrid`, `GridToWorld`, `GetOccupiedCells`, `IsWithinBounds`, `HasOverlap`, `normalizeRotation`, `getRotatedFootprint`.
- Cell coordinates are centered: 12-cell pad allows indices `-6..5`.
- Positive rotation steps are clockwise visually (`-steps * 90°`).
- Client ghost and server placement use the same module.

### Furniture (`FurnitureConfig.luau`)

| ID | Name | Grid | Price | Comfort | Interaction |
| --- | --- | --- | --- | --- | --- |
| `furn_campfire` | Cozy Campfire | 2×2 | 60 | 15 | ToggleLight |
| `furn_lantern` | Warm Paper Lantern | 1×1 | 35 | 8 | ToggleLight |
| `furn_chair` | Cedar Lounge Chair | 1×1 | 45 | 10 | Sit (Seat part) |
| `furn_tea_table` | Low Tea Table | 2×1 | 55 | 10 | None |
| `furn_rug` | Woven Floor Rug | 2×2 | 40 | 12 | None |
| `furn_herb_rack` | Herb Drying Rack | 2×1 | 75 | 14 | None |

`FurnitureModels.luau` is shared by client and server and builds anchored procedural furniture with an invisible `Root` PrimaryPart. The client uses the same model for the ghost. Server placement adds prompts/effects.

### Build Mode

`BuildController.luau`:

- Toggle with `B` or HUD button.
- Displays grid overlay on the local pad.
- Aim at pad → ghost follows cursor/tap.
- Sage green valid; muted coral invalid.
- `R` rotates 90° clockwise.
- Click/tap places if valid.
- `X` toggles pickup mode; existing furniture is highlighted and clicking removes/refunds it.
- `B`/Esc exits and cleans up ghost, grid, highlight, and RenderStepped connection.
- Farm plot prompts are ignored while Build Mode is active.
- The normal satchel is hidden; Build bar shows owned furniture only, key ticks, capacity, and control hints.
- `UIController.setBuildMode`, `getBuildSelectedItemId`, `getShelterState`, `setBuildToggleHandler` are the integration methods.

### ShelterService

Key functions:

- `getState(player)` → public `ShelterState`.
- `rebuildZone(player, data)` → destroy stale zone, build pad/shelter, respawn furniture.
- `spawnFurniture` → validate occupancy + bounds, build shared model, PivotTo snapped CFrame, add Uid attributes, add lighting/prompt.
- `placeFurniture` → validate item ownership, cap, bounds, overlap; deduct inventory; persist; spawn; sync.
- `removeFurniture` → validate Uid, destroy, remove occupancy, refund inventory, sync.
- `upgradeShelter` → validate next tier/cost/materials, spend coins, increment tier, rebuild zone, sync.
- `toggleFurniture` → prompt-based light toggle, persists `State.IsLit`.
- `ensureCarpentryStand` → creates/reuses stand and prompt.
- `syncState` → pushes full shelter state to client.

Comfort = sum of `ComfortScore` of all placed furniture.

### UI additions

- Comfort badge under Coins HUD.
- `BUILD [B]` button.
- Build Mode bottom bar (furniture-only).
- `Carpentry & Shelter` modal:
  - Furniture tab: name, grid size, comfort, price, owned count, Buy.
  - Shelter tab: current tier, description, grid/capacity/comfort, next tier, cost, Upgrade.
  - Max Tier Reached at tier 3.
- Modal opens from the carpentry stand ProximityPrompt.
- Shelter state updates refresh the modal and build bar.

### Current runtime assumptions / limitations

- One central carpentry stand at `x=44`; later player lanes at x=108, 172, etc. must walk back to it.
- Shelter visuals are mostly non-collidable; furniture is mostly non-collidable except the chair Seat.
- Only the zone owner can toggle their lighted furniture.
- The build pad is east of the farm, not directly beside spawn. Entering Build Mode far away shows a hint toast.
- `Esc` may be consumed by Roblox core UI in some contexts; `B` is the reliable exit.
- Per-player shelter zones are in one server; Phase 5 may extend this to actual visiting.

---

## 10. Engineering decision log

These are the important technical decisions and why they were made.

1. **Single shared GridMath module**
   - Prevents client/server snapping desync.
   - All occupancy and bounds decisions use exact cell keys.
   - Footprints are axis-aligned cell counts; 90/270 swaps width/depth.

2. **Server-authoritative placement**
   - Client sends only `itemId, gridX, gridZ, rotation`.
   - Server recomputes footprint, bounds, overlap, capacity, and ownership.
   - Client ghost is only a preview.

3. **Shared FurnitureModels builder**
   - Client and server use the same procedural model, so ghost shape matches placement.
   - This avoids importing `.rbxm` assets and keeps Phase 2 self-contained.

4. **Per-player shelter zones**
   - PlayerData already stores per-player shelter data.
   - A single shared pad would cause conflicts between players.
   - Zones are lanes at `x = 44 + 64 * lane`.
   - First lane is beside the farm; one central shop stand is shared.

5. **Shelter visual outside the build pad**
   - Furniture placement uses the entire 12/16/20-cell pad.
   - Placing the building on the pad would require blocking shelter footprint cells.
   - The shelter sits behind the pad with enough gap for porch/cottage decks.

6. **Raised planters**
   - Original flat plots z-fought with the baseplate.
   - New plots raycast the ground and use raised timber beds with rims.
   - Legacy `Plot_N` models are upgraded in place.

7. **SpecialMesh spheres for leaves**
   - Roblox `Ball` parts render at `min(Size)` diameter, which made thin leaves invisible.
   - Leaves and plant roots use `SpecialMesh` spheres stretched by part dimensions.
   - This fixed crops rendering as skin-colored balls.

8. **Fixed-size SurfaceGui signs**
   - `TextScaled`/PixelsPerStud produced tiny text.
   - Physical boards use a fixed 800×143 canvas with 62px title and 25px subtitle.
   - Stands carry `StandBuildVersion` and old generated stands are rebuilt.

9. **Server Tools for held items**
   - Selection is client UI state, but the held visual is a server Tool so other players see it.
   - `EquipItem` is sent only when the hotbar selection changes.
   - Tools are cosmetic and carry no gameplay authority.

10. **DataService migration**
    - Schema bumped to 2.
    - Invalid/legacy shelter items are sanitized or dropped.
    - DataStore failure never overwrites real data with defaults.

11. **Player zone stale-object cleanup**
    - Studio Play sessions can save generated runtime objects.
    - On shelter init, stale zone models are cleared; they are rebuilt from data.
    - This avoids duplicate zones and duplicate furniture.

12. **UI styling**
    - Warm cream panels, sand strokes, sage buttons, charcoal text, rounded corners.
    - Physical world signs use the same palette.
    - Build ghost colors reinforce validity.

---

## 11. Bugs found and fixes made

### Fixed

1. **Farm plots sinking/z-fighting into the baseplate**
   - Replaced flat parts with raised timber planters.
   - Ground raycast determines pad height.
   - Legacy Plot_N upgrades.

2. **Coin HUD showed `,100`**
   - Rewrote comma formatting; correct for 100 / 1,000 / 1,234 / 1,000,000.

3. **Crop leaves invisible / turnip looked like a skin ball**
   - Root cause: Ball parts render at minimum axis.
   - Fixed leaves/root/mounds with `SpecialMesh` sphere scaling.
   - Removed the exposed turnip bulb; turnip is now a leafy rosette.

4. **Floating stand name tags**
   - Replaced large BillboardGui stand signs with physical wood boards.
   - Fixed text scaling using FixedSize SurfaceGui.

5. **NPC names disappeared**
   - Restored compact name tags above Moss/Fern; names/roles also on boards.

6. **Growth timer showed many decimals**
   - Rounded with `math.ceil`; durations are integer seconds/minutes.

7. **Mature crops lacked an indicator**
   - Added crop-colored Highlight plus PointLight when mature.
   - Highlight uses AlwaysOnTop for visibility.

8. **Hotbar seeds vs harvested crops looked identical**
   - Seed slots are packet-shaped, sage-tinted, tagged SEED.
   - Crop slots are circular, warm-tinted, tagged HARVEST.
   - Names use base crop names.

9. **Items not switchable by keyboard**
   - Added 1–9/numpad hotbar and Build bar selection with key hints.

10. **No holdable items**
   - Added server Tools: seed pouch, harvest bundle, copper can.

11. **Selling only one/all**
   - Added sell 1, custom quantity TextBox/stepper, per-crop Sell All and global Sell All Crops.

12. **Floating/incorrect stand text**
   - Fixed-size sign canvas; 62px title.

13. **Mobile taps placing through UI**
   - Touch pointer support and GuiButton hit guard.

14. **Tent had a black blocking front panel**
   - Removed the front `TentInterior` panel.
   - Added a dark back wall and a rolled front flap, leaving the entrance open.

15. **Carpentry stand faced away from the player and had no vendor**
   - Rotated the generated stand 180° so the physical sign/prompt face the farm/spawn.
   - Added `CarpentryVersion = 2` and automatic rebuild of older saved stands.
   - Added **Bram** the Carpenter using public Roblox avatar user ID 156, with name tag and idle animation.

16. **Build pad looked like dark dirt**
   - Changed all shelter pads to plain Grass matching the baseplate.
   - Kept the stone/Slate border on every tier.

### Open

1. **Held harvested plant still sits awkwardly near head/bouquet**
   - Not fixed as of `152078d` / latest code `1854de0`.
   - The tent-stand-pad fixes did not touch `EquipService.luau`.
   - See section 3 for next investigation paths.

---

## 12. Testing status and known risks

### Verified automatically

- Luau LSP analysis: 0 type errors.
- All 20 Luau files parse with `luau-compile --only-parse`.
- `rojo build` succeeds.
- Clean place was rebuilt and opened in Studio at handoff.

### Not yet verified interactively (Phase 2)

- Shelter zone/tent appearance and exact placement (the black front panel and dirt pad were fixed in `1854de0`; rebuild the place to see them).
- Carpentry stand prompt/modal, rotated physical sign, and Bram the Carpenter (added in `1854de0`).
- Grass pad + stone border appearance across tiers.
- Buying furniture.
- Build ghost/grid alignment.
- Placement bounds/overlap/rotation.
- Furniture pickup/refund.
- Campfire/lantern toggle.
- Chair sitting.
- Tier upgrades and furniture preservation.
- Persistence of furniture/light state/tier across rejoin.

### Known risks to check first when continuing

- **Build zone location**: first zone is east of the farm at x=44; verify it is visible and reachable.
- **UI layout**: Build bar and shelter modal are new; check for clipping/scroll issues.
- **Grid alignment**: verify ghost and server placement align exactly.
- **Rotation**: verify 90/180/270 footprints and furniture orientation.
- **Carpentry modal**: Buy/Upgrade buttons and tabs.
- **Campfire/lantern**: Fire/PointLight/Neon toggles and persistence.
- **Chair Seat**: clicking sits, and pickup still works.
- **Stale Studio saves**: use `.\scripts\test-latest.ps1`; do not trust a saved Play session.
- **DataStore disabled**: warning + session-only; not a bug.
- **Plant bug**: still open.

---

## 13. Controls

| Action | Input |
| --- | --- |
| Move / look | WASD / mouse |
| Jump | Space |
| Tend farm plot | E near plot |
| Seed Shop | E at seed stand |
| Selling Stand | E at sell stand |
| Carpentry & Shelter Shop | E at carpentry stand |
| Select hotbar item | click or 1–9 |
| Toggle Build Mode | B or Build HUD button |
| Rotate ghost | R |
| Toggle pickup | X |
| Place furniture | left-click / tap |
| Exit Build Mode | B (or Esc where available) |
| Close modal | X button / backdrop click |

---

## 14. Recommended next steps

1. **Run Phase 2 verification** using `docs/PHASE2_TESTING.md`.
2. Fix any runtime errors found in:
   - Zone spawning.
   - Build bar/modal UI.
   - Grid alignment.
   - Carpentry shop.
   - Furniture interactions.
   - Tier upgrades/persistence.
3. **Fix the held harvested-plant bug** as described in section 3.
4. After Phase 2 is stable, start Phase 3:
   - Add biome/forage/fishing configs.
   - Use `Journal` in PlayerData.
   - Reuse rarity/loot tables.
   - Keep server-authoritative inventory/economy.

---

## 15. Important files and APIs for the next session

- `src/server/Services/ShelterService.luau` — shelter zone/placement/upgrade logic.
- `src/server/Services/ShelterBuilder.luau` — tier visuals, pad, carpentry stand.
- `src/shared/Models/FurnitureModels.luau` — shared furniture + ghost geometry.
- `src/shared/Utils/GridMath.luau` — snapping and occupancy.
- `src/client/Controllers/BuildController.luau` — Build Mode.
- `src/client/Controllers/UIController.luau` — HUD, satchel, build bar, shelter modal.
- `src/server/Services/EquipService.luau` — held Tools; plant bug lives here.
- `src/server/Services/DataService.luau` — profile persistence and migration.
- `src/server/init.server.luau` — bootstrap/snapshot.
- `src/shared/Types.luau` — all shared types.
- `src/shared/Net.luau` — remote event names.

Useful APIs:

- `DataService.getData`, `waitForData`, `onPlayerDataLoaded`, `forEachLoadedPlayer`.
- `InventoryService.add/remove/count/has/sync`.
- `EconomyService.spendCoins/addCoins/getCoins`.
- `ShelterService.getState`.
- `UIController.getShelterState`, `getBuildSelectedItemId`, `isBuildMode`, `setBuildMode`, `setBuildToggleHandler`, `openPanel`.
- `Net.on`, `Net.fireClient`, `Net.fireServer`, `Net.handleFunction`.

---

## 16. Recent commit history

```text
152078d Update handoff and Phase 2 checklist for latest fixes
1854de0 Fix tent entrance, rotate carpentry stand with vendor, and use grass build pads
dfcf9c7 Add detailed project handoff for next session
30bf0c3 Phase 2: shelter tiers, build mode, furniture, comfort, and carpentry shop
b55a3c7 Hold harvested plant bundle low at chest level
8751463 Lower and compact harvested plant bundle away from the avatar's head
f0f1c51 Add one-click clean build/open and live-sync scripts
64540a5 Refine held seed pouch, copper watering can, and plant bundle models
98e4a1e Fix signboard legibility, restore NPC name tags, round growth timer, add harvest glow
7203193 Add sell-one, custom-quantity, per-crop sell-all, and global sell-all
5795664 Add holdable seed pouches, harvested plant bundles, and copper watering can tools
d2ae6aa Clarify hotbar seeds vs harvested crops with packet icons and category tags
42b9f94 Add 1-9 keyboard hotbar selection with slot hints
f427601 Fix crop leaf rendering and turnip model; replace floating stand signs with wooden boards
8b1872a Polish Phase 1: raised planter plots, richer crop models, vendor avatars, coin formatting
bf44038 Phase 1: server-authoritative farming loop, persistence, economy, and cozy UI
702228b Initialize Saltpine Cove: Rojo scaffold and project README
```

Legacy Volleyball project:

- Branch: `legacy/volleyball-legends`
- Tag: `legacy-volleyball-legends`
- `main` starts fresh with Saltpine Cove.

---

## 17. Final cautions

- Always run typecheck + parse + build after edits.
- Do not save a Studio Play session over the place file and then assume it reflects source.
- The clean test path is `.\scripts\test-latest.ps1`.
- Studio DataStore API access must be enabled for persistence testing.
- The plant held-model bug is the only known unresolved user-facing bug. Fix after every future patch if the user reports it still exists.
