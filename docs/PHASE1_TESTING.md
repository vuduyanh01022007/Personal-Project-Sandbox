# Saltpine Cove — Phase 1 Testing Guide

This guide verifies every Phase 1 mechanic in Roblox Studio.

## 1. Prerequisites

- Roblox Studio installed.
- [Rojo Studio plugin](https://rojo.space/docs/) installed.
- PowerShell in the repository root.

## 2. Start the project

### Option A — build and open a place

```powershell
.\.tools\rojo\rojo.exe build -o SaltpineCove.rbxlx
```

Open `SaltpineCove.rbxlx` in Studio and press **Play** (`F5`).

### Option B — live sync (recommended while iterating)

```powershell
.\.tools\rojo\rojo.exe serve
```

1. In Studio, open **Plugins → Rojo → Connect**.
2. Use `localhost:34872` if the plugin asks.
3. Press **Play**.

The Output window should show:

```text
[SaltpineCove] Phase 1 server ready: farm, seed shop, and selling stand are live.
```

## 3. Enable persistence (optional but recommended)

Studio → **Game Settings → Security → Enable Studio Access to API Services**.

- **Enabled:** profiles are written to `DataStoreService`.
- **Disabled:** the server logs a warning and uses in-memory profiles. All
  mechanics still work, but progress resets on the next Play session.

## 4. What should appear

- A 2×3 grid of raised timber planter plots around the spawn.
- Seed Shop stand at `(-18, 0, 24)`, Selling Stand at `(18, 0, 24)`.
- Wooden signboards mounted on top of both stands, painted with **SEED SHOP**
  and **SELLING STAND**.
- **Moss** (Seed Keeper) behind the seed shop and **Fern** (Cove Seller) behind
  the selling stand, loaded from public Roblox avatars with compact name tags.
- Top-right coin HUD showing **100** (no leading comma).
- Bottom hotbar with **3 Coastal Turnip Seeds** and **1 Copper Watering Can**.
- Seed slots use packet-shaped icons and a **SEED** tag; harvested crops use
  circular icons, warm backgrounds, and a **HARVEST** tag. Tools show **TOOL**.
- The Coastal Turnip seed is selected by default, and the character holds a
  **burlap seed pouch**.
- Number keys **1–9** select the matching hotbar slot (clicking works too).
- Selecting the watering can holds a **copper watering can** model; selecting a
  harvested crop holds that crop's plant bundle. The default Roblox backpack bar
  is hidden so it does not duplicate the satchel.

If the world already has `Workspace.FarmPlots`, the service uses those plots and
tags them `FarmPlot`. If the folder or stands are missing, it creates them.

## 5. Verification checklist

### 5.1 Plant

1. Walk to an empty plot and press **E**.
2. Expect: leafy green sprout visual, turnip seed count `3 → 2`, toast
   *“Planted Coastal Turnip.”*. The mature turnip is a dense rosette of broad
   green leaves, with no exposed ball or bulb.
3. Repeat on two more plots. After the third, the hotbar should switch to the
   watering can automatically, and the held model should change from the seed
   pouch to the copper can.

**Pass:** seed count decreases server-side; cannot plant a crop without owning
the seed; occupied plots reject a second planting.

### 5.2 Water

1. Select the **Copper Watering Can** slot.
2. Press **E** on an unwatered planted plot.
3. Expect: soil darkens, toast *“Watered Coastal Turnip. Growth accelerated!”*.

**Pass:** watering once only; a second attempt says it has already been watered;
watering without the can selected tells you to select it.

### 5.3 Growth and harvest

1. Wait 30 seconds for an unwatered turnip, or ~20 seconds with watering.
2. The crop moves from **Sprout → Growing → Mature**; a toast announces it is
   ready, and the mature crop gains a colored **harvest glow** (highlight plus
   point light) so it stands out from the garden.
3. Press **E** on the mature plot.
4. Expect: plot clears, a harvested crop appears in the hotbar, toast
   *“Harvested 1x Coastal Turnip.”*.
5. Select the harvested crop slot; the character holds a plant bundle. Selecting
   a seed still plants; holding a crop does not plant it.
5. Press **E** again before replanting: nothing should be harvested.

**Pass:** no early harvest; soil resets; crop item is server-granted.

### 5.4 Selling

1. Go to the **Selling Stand** and press **E**.
2. The modal lists owned crops with unit values.
3. Per crop, test:
   - **Sell 1** for a single item.
   - `-` / `+`, or type a number in the quantity box, then press **Sell N**.
   - **All** to sell the entire stack of that crop.
4. Use **Sell All Crops** for every crop at once.
5. Expect: coin HUD animates upward; inventory counts fall; the row total and
   sale toast report the correct amount.

**Pass:** quantities clamp to the owned count; typed values are validated;
cannot sell items you do not own; empty basket shows the empty state.

### 5.5 Seed Shop

1. Go to the **Seed Shop** and press **E**.
2. Buy **x1** and **x5**.
3. Expect: coins decrease by seed price × quantity; owned count and hotbar
   update; toast reports the purchase.

**Pass:** insufficient coins returns an error toast and changes nothing.

### 5.6 Watering math

1. Plant a turnip and immediately water it.
2. Its total time to mature should be about `30 / 1.5 = 20s`.
3. Repeat but water at roughly 10 seconds: the remaining 20 seconds become
   about 13.3s, for ~23s total.

### 5.7 Persistence and offline growth

1. Plant and water a crop.
2. Leave the game (or wait at least 120 seconds for autosave, then leave).
3. Rejoin after the crop's grow time has elapsed.
4. Expect: the plot is restored in its mature (or later) stage; coins and
   inventory match the previous session.

**Pass:** reconnect does not reset progress when Studio API access is enabled.

### 5.8 Other crops

Buy and grow each crop to confirm config values:

- Coastal Turnip — 30s
- Mountain Mint — 60s
- Sea Lavender — 120s
- Golden Tea Leaf — 240s

### 5.9 Edge cases

- Interact with an empty plot with the watering can selected: it asks for a
  seed.
- Interact with a growing, unwatered crop with a seed selected: it asks for the
  watering can.
- Trigger a prompt while a modal is open: plot actions are ignored.
- Two players: a plot claimed by one player cannot be planted, watered, or
  harvested by the other.

## 6. Troubleshooting

| Symptom | Check |
| --- | --- |
| No plots or stands | Output for `[SaltpineCove]` errors; make sure only the server creates them. |
| No prompts | Rojo sync completed; `Workspace.FarmPlots` exists; tags replicated. |
| “DataStore API access is disabled” warning | Enable Studio Access to API Services, or continue in session-only mode. |
| Data resets every Play | Expected when API access is disabled; enable it and republish/update the place. |
| Rojo plugin cannot connect | Run `rojo serve` in the repo root; use `localhost:34872`. |
| UI missing | Check client Output for a `Net` timeout; reload Play mode after the server starts. |

## 7. Files to tune

- `src/shared/Config/CropsConfig.luau` — grow times, prices, water multipliers,
  stage thresholds, colors.
- `src/shared/Config/ItemsConfig.luau` — item names, categories, seed/crop links,
  tool metadata.
- `src/server/Services/DataService.luau` — schema version, starting coins,
  autosave interval.
- `src/server/Services/FarmingService.luau` — plot grid positions, planter
  dimensions, soil colors, growth loop interval, crop visual proportions.
- `src/server/Services/EconomyService.luau` — stand positions and the two public
  Roblox avatar user IDs used by the vendors.
