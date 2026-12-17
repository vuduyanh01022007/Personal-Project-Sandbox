# Saltpine Cove — Phase 3 Testing Guide

Phase 3 adds the Mountain & Coast biomes, foraging, fishing, the Discovery
Journal, and selling forage/fish/rare finds.

## 1. Start a clean session

```powershell
.\scripts\test-latest.ps1
```

Press **Play (F5)**. The Output should include:

```text
[SaltpineCove][Env] sceneryModels=188 lamps=10 solidParts=228
[SaltpineCove][Env] ambient=day/night cycle with client jazz playlist
[SaltpineCove][Exploration] terraced reference cliff ready with 6 ledges
[SaltpineCove][Exploration] zones ready with 10 forage nodes and 14 trail lamps
[SaltpineCove][Fishing] state machine ready
[SaltpineCove][Travel] fast travel ready
[SaltpineCove][Music] soft chill jazz playlist started
[SaltpineCove] Phase 3 server ready: farm, shelters, exploration, fishing, and the cove are live.
```

## 2. Check the new biomes

- West of the farm, follow the **MOUNTAIN CLIFF** signpost into the blocky **Mountain Cliff** trailhead at `(-70, 20)`. Six connected grassy peaks range from the 18-stud Foothills Gateway through 40-46-stud secondaries to the 72-stud Saltpine Summit, linked by spiral trails, grass-padded base ridges, and two short low plank bridges (longest 9 studs; no jumping required). Every peak has grass terraces, a rounded summit crown, wide foothill skirts, and a small stepped cliff accent with grass lip/scree. The Waterfall Shelf east shoulder carries a five-ledge cascade into a shallow pond with grass banks, stepping stones, and a short low footbridge; 8 mountain forage nodes sit on trail spots and the Quartz Spire summit shelf.
- South of the farm, find the **COAST & PIER** signpost, smooth sand beach,
  smooth `SeaWater`, and wooden pier.
- Both signs letter their physical timber boards (cream panel + dark text); there
  should be no floating label above them.
- The beach and sea should look smooth (no noisy Sand/Slate ripple texture), with
  a wet-sand strip and a soft foam line at the shoreline.
- There should be **8 forage nodes** on the mountain and **5** on the coast/pier.
- Confirm the organized lantern rows: 18 along the beach promenade and 6 on the pier.
  At night they glow and the glass turns warm.
- The zones should be clear of random Phase 1/2 trees.

## 2b. Tree variety

- Around the meadow and biomes, confirm at least these silhouettes appear:
  round broadleaf, wide/tall broadleaf, spruce, **palm** (beach), **birch**,
  **cherry blossom**, **maple**, **dead tree**, berry bush, and fern.
- Palms should line the coast in two rows without covering the pier.
- Walk into a tree trunk: it should block movement. Canopies, fronds, and bushes
  should not trap you.

## 2c. Soft chill jazz BGM

- After entering the world, soft, slow instrumental jazz should fade in after a
  second or two, then crossfade to another mellow track when the current one ends.
- The playlist must stay **soft and chill only**: no funk, swing, vocals,
  drums-forward tracks, or upbeat/energetic pieces. See
  [`JAZZ_PLAYLIST.md`](JAZZ_PLAYLIST.md) for the full track list, credits, and
  YouTube Music links.
- Press **M**: the music fades out and a toast confirms it is muted. Press **M**
  again to fade it back in.
- No audio should restart or stack when the day/night cycle changes.

## 3. Forage

1. Approach a mountain node and press **E**.
2. Confirm you receive a Mountain Forage item and a normal toast, or a gold
   **New Discovery** banner the first time.
3. Open the Journal with **J** → **Mountain** tab. Confirm the card now shows
   the item name, rarity pill, sell value, and found count.
4. Repeat on the coast and confirm the **Coast** tab updates.
5. Wait 30–60 seconds and confirm the node respawns with a new visual/item.

**Anti-exploit check:** rapid-press the node prompt; only one item should be
awarded before it goes on cooldown.

## 4. Fish

1. Select the **Bamboo Fishing Rod** in the hotbar.
2. Walk onto the pier (or near the water). Aim the camera at open water. The
   prompt should read `[E] or Click to Cast`; if the crosshair is on land it
   reads `Aim at open water, then cast`.
3. Cast. Confirm the local wooden bobber and thin line appear on the water.
4. Wait for the bite: the bobber dips, a ripple expands, and the **timing bar**
   appears.
5. Press **Space** or click while the marker is inside the sage sweet spot.
6. Confirm the fish is added to the satchel and a success toast appears.
7. Open **J → Fish** and confirm the catch is recorded.

**Edge cases:**
- Aim at the beach sand, the pier deck, or a prop and press **E**: the cast must
  be refused with `The line needs to land on open water.` and no bobber should
  appear. Repeat while aiming at open water; it should cast normally.
- Open Build Mode (`B`) or the Journal while the prompt is visible; casting must
  be blocked/cancelled.
- Move far from the water mid-cast; the cast should cancel cleanly.
- Switch hotbar items mid-cast; the bobber/line should be destroyed.
- A missed timing-bar press should return a gentle failure message.

## 5. Fast travel

1. Press **T** or click the **TRAVEL [T]** HUD button.
2. Confirm four destination cards: **Homestead**, **Market Plaza**,
   **Mountain Cliff**, and **Coast & Pier**.
3. Travel to each area. Confirm a safe landing on the ground/deck, the expected
   facing direction, and a `Travelled to ...` toast.
4. Immediately press **T** and travel again: the 3-second cooldown should reply
   `You just travelled — give it a moment.`
5. Start a cast, then travel. The line should be cleaned up and the fishing
   session cancelled before you arrive.
6. Confirm **T** does nothing while Build Mode is active.

## 6. Journal and persistence

1. Discover at least one Mountain, one Coast, and one Fish item.
2. Confirm the HUD shows `JOURNAL [J] 3/12` (or the correct count) and the gold
   dot badge appears on a new discovery.
3. Leave the game or wait for autosave, then rejoin.
4. Confirm all Journal counts and discovered cards are restored.
5. Confirm existing Phase 1/2 players automatically receive the Bamboo Fishing
   Rod and keep their coins, crops, shelter, and furniture.

## 7. Selling

1. Open the Selling Stand at the market.
2. Confirm the list shows crops plus any forage, fish, and rare finds you own.
3. Confirm the rarity/category line and per-item Sell 1 / quantity / Sell All.
4. Use **Sell All Goods** and confirm the total covers every sellable category.
5. Confirm rare finds (Quartz Summit Crystal / Sunken Amber Pearl) sell for
   160 / 175 Coins as configured.

## 8. Rarity and luck hooks

- Rarity badges should read **Common / Uncommon / Rare / Mythic** with stone
  gray, sage, teal, and sunset gold accents.
- `ExplorationConfig.rollForage(biome, luckMultiplier)` and
  `FishingConfig.rollFish(luckMultiplier)` accept optional luck values. Phase 4
  rod tiers and Phase 5 Serenity buffs can set `player:SetAttribute("LuckMultiplier", value)`
  to gently boost Rare/Mythic fishing odds.
