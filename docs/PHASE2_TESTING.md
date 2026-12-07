# Saltpine Cove — Phase 2 Testing Guide

Phase 2 adds shelter tiers, furniture, Build Mode, Comfort, and the Carpentry
Shop. This checklist verifies the full loop and persistence.

## 1. Start a clean session

From the repository root:

```powershell
.\scripts\test-latest.ps1
```

Press **Play (F5)** after Studio opens. The Output should show:

```text
[SaltpineCove] Phase 2 server ready: farm, carpentry stand, and shelters are live.
```

For live sync:

```powershell
.\scripts\serve.ps1
```

Then connect the Rojo plugin to `localhost:34872` and press Play.

## 2. What should appear

- Existing Phase 1 farm, Seed Shop, Selling Stand, and vendors — now together in
  a **market plaza** reached by a trail from the farm.
- A **shelter clearing east of the farm** at approximately `x = 116`.
  - Tier 1 includes a raised plain-grass 48×48-stud build pad with a stone border and an open-front pitched canvas tent.
  - The building sits **10 studs behind the pad edge**, leaving the whole grass grid free for furniture.
  - Walls, floors, decks, roofs, windows, and posts are solid; the doorway is open and walkable.
  - The **Carpentry & Shelter** stand sits in the market plaza, facing south toward the trails, with its physical signboard and **Bram the Carpenter** vendor behind the counter.
- Dirt trails connect farm → market, farm → shelter, and shelter → market.
- Hanging lamps line the trails and market and glow automatically at night.
- Trees, bushes, and wildflowers fill the map outside the play areas.
- Top-right HUD: **Coins**, **Comfort 0**, and **BUILD [B]**.
- Your shelter zone is personal; additional players get additional lanes.

If you are still at spawn when entering Build Mode, the toast will point you
east to the clearing.

## 3. Buy furniture

1. Walk to the **Carpentry & Shelter** stand and press **E**.
   Confirm the stand faces you, shows its CARPENTRY signboard, and has Bram behind
   the counter.
2. Open the **Furniture** tab.
3. Buy at least:
   - Cozy Campfire — 60 Coins, 2×2, Comfort 15
   - Warm Paper Lantern — 35 Coins, 1×1, Comfort 8
   - Cedar Lounge Chair — 45 Coins, 1×1, Comfort 10
4. Confirm coins decrease and the furniture count/owned label updates.

**Pass:** furniture is added to the inventory and appears in the Build Mode bar.

## 4. Place furniture

1. Press **B** or click **BUILD [B]**.
2. The satchel is replaced by the Build Mode bar showing owned furniture, the
   `Placed: 0 / 12` counter, and the control hints.
3. Select a furniture slot with a click or `1`–`9`.
4. Aim at the shelter pad. A translucent ghost follows the grid.
   - **Sage green** = valid.
   - **Coral red** = outside bounds or overlapping.
5. Press **R** to rotate and click to place.
6. Verify:
   - The item appears at the snapped position.
   - The item count decreases.
   - `Placed` and **Comfort** increase.
   - The item remains after leaving Build Mode.

**Edge cases:**

- Aim outside the pad → red ghost, no placement.
- Aim over an occupied footprint → red ghost, no placement.
- Place until the capacity cap → further placement is rejected.
- Place a 2×1 table and rotate it; its occupancy changes correctly.

## 5. Pick up / move furniture

1. In Build Mode press **X** for pickup mode.
2. Hover existing furniture; it highlights amber.
3. Click the highlighted item.
4. Verify:
   - The world model disappears.
   - The furniture returns to your inventory.
   - `Placed` and Comfort decrease.
   - The occupied cells are freed.
5. Press **X** again to return to placement mode, then place it elsewhere.

## 6. Furniture interactions

- **Campfire:** press **E** near it to light/snuff it. Verify the Fire, light,
  and glow toggle. Toggle again to confirm persistence.
- **Paper Lantern:** press **E** to toggle the amber Neon glass and PointLight.
- **Cedar Lounge Chair:** click the seat to sit; stand up normally.
- **Tea Table / Rug / Herb Rack:** decorative, no prompt.

## 7. Upgrade the shelter

### Tier 1 → Tier 2

1. Collect at least **250 Coins** (sell crops).
2. Open the Carpentry stand → **Shelter** tab.
3. Confirm the next tier is **Pine Mountain Cabin**, 24×24 grid, 28 furniture.
4. Click **Upgrade Shelter**.
5. Verify:
   - Coins decrease by 250.
   - The tent is replaced by the cedar cabin.
   - The build pad grows to 72×72 studs.
   - Existing furniture is still present at the same grid positions.
   - Capacity becomes `Placed: n / 28`.

### Tier 2 → Tier 3

1. Collect **750 Coins**.
2. Open the Shelter tab and upgrade to **Sea-View Coastal Cottage**.
3. Verify the cottage visual, 28×28 grid, 84×84-stud pad, and 48-furniture cap.
4. The Upgrade tab should now show **Max Tier Reached**.

## 8. Persistence

1. Place furniture and toggle a campfire/lantern.
2. Upgrade the shelter if possible.
3. Leave the game or wait for the 120-second autosave, then stop Play.
4. Rejoin or press Play again.
5. Verify:
   - Shelter tier is restored.
   - Furniture is reconstructed at exact grid positions and rotations.
   - Campfire/lantern lit states are restored.
   - Comfort and capacity are correct.
   - Phase 1 coins, inventory, and crops are unchanged.

**Pass:** shelter data survives a full rejoin with no reset or duplication.

## 9. Cleanup and conflict checks

- Exiting Build Mode destroys the ghost, grid lines, and pickup highlight.
- The farm plot prompts are ignored while Build Mode is active.
- The Build Mode `R`, `X`, and `B` keys do not fire while a modal is open or a
  text box is focused.
- Re-entering Build Mode rebuilds the grid cleanly.
- Upgrading while in Build Mode rebuilds the grid against the larger pad.

## 10. Economy, mutation, and atmosphere checks

### Coin reserve

1. Spend coins on furniture until the balance is near **75**.
2. Confirm the next furniture purchase or shelter upgrade is refused with a
   "keep at least 75 Coins in reserve" message.
3. Confirm Coastal Turnip seeds can still be bought and planted.

### Mutations

1. Plant several crops. A mutated plant shows a violet aura while it grows.
2. Harvest it and confirm a separate **Mutated <crop>** item appears in the
   satchel with its own slot.
3. Open the Selling Stand and confirm the mutated harvest has its own row and
   sells for 2.5× the normal price.

### Day/night

1. Watch the clock/lights for a full cycle: 8 minutes morning, 8 minutes noon,
   8 minutes night.
2. Confirm the hanging lamps ignite at night and go dark at dawn.
3. Confirm the shelter/build lot has **no** automatic lights.
4. Confirm **“Relaxed Scene”** is looping as ambient music at a comfortable volume.

## 11. Known issue

The held harvested-plant model can still overlap the avatar's head/bouquet.
This is a known cosmetic issue tracked for a follow-up held-model pass and does
not affect Phase 2 placement, saving, or economy behavior.
