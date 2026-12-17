# Ferryman Special Stock — Concept Proposal

**Status:** proposal only — **not implemented** in `MerchantConfig`, `ItemsConfig`,
`CropsConfig`, `FurnitureConfig`, `ToolsConfig`, or save data. The live
Ferryman still sells the existing Moonlit Orchid Seed, Bamboo Wind Chime, and
Miniature Koi Pond, now arranged across the 5 / 7.5 / 10-minute roulette tiers.

## Visit tiers these concepts are designed around

| Tier | Dock time | Rarity | Proposed role |
| --- | --- | --- | --- |
| Mythic Cargo | 5 min | Mythic | Premium one-off furniture, rare tools, and collectible finds |
| Rare Cargo | 7.5 min | Rare | Special seeds, useful tools, rare decor |
| Uncommon Cargo | 10 min | Uncommon | Entry-level Ferryman exclusives and utility items |

Suggested rule of thumb: shorter visits can include one higher-rarity
headline item, while longer visits focus on volume, convenience, and
entry-level exclusives.

---

## 1. Special seeds

These would be new `CropsConfig` entries with `MerchantOnly = true`. They need
the normal crop pipeline (stages, harvest, mutation, journal entries) plus any
special rule noted below.

### 1.1 Tideglass Lily Seed (`seed_tideglass_lily`)

- **Category / rarity:** Seed / Rare
- **Proposed visit tier:** Rare Cargo (7.5 min) or Mythic Cargo (5 min)
- **Suggested price / stock:** 180 Coins, stock 3
- **Crop:** Tideglass Lily (`crop_tideglass_lily`), 240s growth, sells for 340,
  yield 1, mutation chance 12%, mutated id `crop_tideglass_lily_mutated`
- **Look:** translucent teal leaf rosette with a pale glassy bloom; grows in a
  wide shallow planter (or a special pond-side planter if we later add one).
- **Concept:** a coastal showpiece crop whose stems shimmer at dawn. Proposed
  passive: **+10% growth speed while the weather is Rain or Storm** (needs a
  weather-aware growth hook in `FarmingService`; if that is too much scope,
  ship it as a high-value plain rare crop).
- **Why the Ferryman:** fits the salt-air/rare-cultivar identity and gives the
  Coast journal tab another premium harvest.

### 1.2 Saltmarsh Samphire Seed (`seed_saltmarsh_samphire`)

- **Category / rarity:** Seed / Uncommon
- **Proposed visit tier:** Uncommon Cargo (10 min)
- **Suggested price / stock:** 90 Coins, stock 5
- **Crop:** Saltmarsh Samphire (`crop_saltmarsh_samphire`), 180s growth, sells
  for 150, yield 2, mutation chance 8%, mutated id
  `crop_saltmarsh_samphire_mutated`
- **Look:** low succulent green spears with tiny amber tips.
- **Concept:** a forgiving coastal crop. Proposed passive: **its first harvest
  always gives one bonus crop** (yield 2 baseline) — simple, readable, and
  low-risk to implement with the existing yield field.
- **Why the Ferryman:** an affordable entry point for players who have not
  bought a Ferryman exclusive yet.

### 1.3 Moonbell Clover Seed (`seed_moonbell_clover`)

- **Category / rarity:** Seed / Rare
- **Proposed visit tier:** Rare Cargo (7.5 min)
- **Suggested price / stock:** 150 Coins, stock 4
- **Crop:** Moonbell Clover (`crop_moonbell_clover`), 210s growth, sells for
  290, yield 1, mutation chance 10%, mutated id `crop_moonbell_clover_mutated`
- **Look:** dark clover leaves with tiny hanging silver bell flowers.
- **Concept:** a pollinator/companion crop. Proposed passive: planted clover
  gives **neighbouring starter plots +5% growth speed** while it is growing
  (would need a small adjacency scan in `FarmingService`). If adjacency is too
  costly, make it a self-contained high-sell crop with a night-growth bonus.
- **Why the Ferryman:** ties into the Moonlit Orchid night-garden theme.

### 1.4 Amber Kelp Seed (`seed_amber_kelp`)

- **Category / rarity:** Seed / Mythic
- **Proposed visit tier:** Mythic Cargo (5 min)
- **Suggested price / stock:** 260 Coins, stock 2
- **Crop:** Amber Kelp (`crop_amber_kelp`), 300s growth, sells for 520, yield 1,
  mutation chance 15%, mutated id `crop_amber_kelp_mutated`
- **Look:** tall amber-gold kelp strands in a deep planter, with a glowing
  golden bulb.
- **Concept:** late-game prestige crop. Proposed passive: **harvesting Amber
  Kelp occasionally drops a Pearl fragment** (a new rare material) or simply
  sells very high. Start simple: high price, low stock, dramatic visual.
- **Why the Ferryman:** gives the 5-minute Mythic tier a seed headline item
  alongside furniture.

---

## 2. Rare items / collectible finds

These would be new `ExplorationConfig` entries (`Category = "RareFind"`,
`Forageable = false`, `MerchantOnly = true`) or a new material type if we want
crafting uses. They appear in the Ferryman's **Rare Goods** tab and the Journal.

### 2.1 Ferryman's Brass Compass (`rare_ferrymans_compass`)

- **Rarity:** Rare
- **Proposed visit tier:** Rare Cargo (7.5 min) or Mythic Cargo (5 min)
- **Suggested price / stock:** 340 Coins, stock 1
- **Journal:** Mountain/Coast shared rare find, sells for 420
- **Concept:** a palm-sized brass compass with a sea-green needle. Proposed
  utility: while held/owned it shows **a small HUD arrow toward the active fish
  hotspot** (if hotspots exist and are within ~200 studs); purely cosmetic if
  we prefer no gameplay effect. The simplest version is a collectible with a
  flavorful description that sells high.
- **Why the Ferryman:** gives the ocean rework a collectible that connects the
  Ferryman, boats, and fishing.

### 2.2 Salt-Crusted Message Roll (`rare_salt_message_roll`)

- **Rarity:** Uncommon
- **Proposed visit tier:** Uncommon Cargo (10 min)
- **Suggested price / stock:** 180 Coins, stock 2
- **Journal:** Coast rare find, sells for 240
- **Concept:** a sealed oilcloth scroll with a hand-drawn fragment of the
  cove's old ferry route. Static flavor item; future hook could reveal one
  undiscovered map marker or unlock a lore entry.
- **Why the Ferryman:** cheap lore-flavored collectible that pads the 10-minute
  visit without competing with Mythic stock.

### 2.3 Moonlit Tide Pearl (`rare_moonlit_tide_pearl`)

- **Rarity:** Mythic
- **Proposed visit tier:** Mythic Cargo (5 min)
- **Suggested price / stock:** 520 Coins, stock 1
- **Journal:** Coast rare find, sells for 700
- **Concept:** an iridescent pearl that glows faintly at night. If a later
  crafting pass needs a prestige material, this could become a key ingredient
  for a Tideglass Lantern or upgraded fishing charm.
- **Why the Ferryman:** gives the 5-minute visit a pure treasure headline item.

### 2.4 Ferryman's Knot Token (`rare_ferry_knot`)

- **Rarity:** Rare
- **Proposed visit tier:** Rare Cargo (7.5 min)
- **Suggested price / stock:** 260 Coins, stock 2
- **Journal:** Coast rare find, sells for 360
- **Concept:** a carved wooden token tied with tarred rope. Proposed utility:
  one token can be consumed later to **waive a single boat rental upgrade
  material cost** or reduce a boat tier's coin cost by 10%; to keep scope
  contained, ship it as a collectible first and wire the discount only if the
  boat economy needs a sink.
- **Why the Ferryman:** ties directly into `BoatConfig` tiers and gives players
  a reason to visit the pier beyond selling featured goods.

---

## 3. Furniture

These would be new `FurnitureConfig` entries available through the Ferryman's
Rare Goods tab (`MerchantOnly = true`). They reuse the existing build-mode,
comfort, and placement rules.

### 3.1 Tideglass Lantern (`furn_tideglass_lantern`)

- **Rarity:** Rare
- **Proposed visit tier:** Rare Cargo (7.5 min)
- **Suggested price / stock:** 220 Coins, stock 1
- **Footprint / comfort:** 1x1, comfort 22, light source (like existing
  lanterns)
- **Concept:** a driftwood-and-teal-glass lamp that gives a soft aqua glow at
  night. Uses the existing lit-furniture path (`DefaultIsLit`/toggle) if
  available; otherwise a static warm-glow lamp.
- **Build note:** `ShelterBuilder` would need a model recipe: short driftwood
  post, teal translucent glass box, dark cap.

### 3.2 Harbor Bell Post (`furn_harbor_bell`)

- **Rarity:** Uncommon
- **Proposed visit tier:** Uncommon Cargo (10 min)
- **Suggested price / stock:** 160 Coins, stock 1
- **Footprint / comfort:** 1x1, comfort 18, decorative
- **Concept:** a weathered wooden post with a small brass ship's bell that
  gently sways. Pure yard decor.
- **Build note:** simple post + crossbeam + bell wedge/cylinder-free block
  assembly; no new systems.

### 3.3 Driftwood Reading Nook (`furn_driftwood_nook`)

- **Rarity:** Rare
- **Proposed visit tier:** Rare Cargo (7.5 min)
- **Suggested price / stock:** 280 Coins, stock 1
- **Footprint / comfort:** 2x1, comfort 30, seat interaction
- **Concept:** a curved driftwood bench with a small built-in side table and a
  folded blanket. Adds comfort and a cozy reading spot.
- **Build note:** reuse the existing chair/seat interaction tags.

### 3.4 Moonlit Koi Fountain (`furn_moonlit_koi_fountain`)

- **Rarity:** Mythic
- **Proposed visit tier:** Mythic Cargo (5 min)
- **Suggested price / stock:** 450 Coins, stock 1
- **Footprint / comfort:** 2x2, comfort 40, decorative animated glow
- **Concept:** a larger sibling to the Miniature Koi Pond: tiered stone basin,
  two koi, lily pads, and a faint moonlit glow. The centerpiece of the Mythic
  visit tier.
- **Build note:** reuse the Koi Pond builder with a taller two-tier basin and a
  subtle `PointLight` or neon rim at night.

---

## 4. Special tools

These are the most invasive concepts because current tools are tier lines in
`ToolsConfig` with `ToolKind` behavior wired into `EquipService`, `Farming`,
`Fishing`, `ForestService`, and `ForestSafetyService`. Recommendation: treat
these as **side-grade tools** that do not replace the 3-tier upgrade lines, or
introduce a separate `SpecialTools` config and inventory path. All are
concept-only for now.

### 4.1 Tidecaller's Rod (`tool_rod_tidecaller`)

- **Category / rarity:** Tool / Mythic
- **Proposed visit tier:** Mythic Cargo (5 min)
- **Suggested price / stock:** 600 Coins, stock 1
- **Concept:** a pale driftwood rod with a glowing tide-glass tip. Proposed
  passive: **casts stay valid while the boat is moving up to 5.5 studs/s**
  instead of cancelling at 4.0 (changes `FishingConfig.BoatSpeedCancel`/session
  checks for this rod only), or extends cast distance by ~15%. Choose one —
  speed tolerance is more distinctive.
- **Hooks:** `FishingController`, `FishingService` session speed checks,
  `EquipService` held-tool visual, `ItemsConfig` tool entry.
- **Risk:** needs per-tool config lookup so it does not globally loosen boat
  fishing.

### 4.2 Mistcutter Axe (`tool_axe_mistcutter`)

- **Category / rarity:** Tool / Rare
- **Proposed visit tier:** Rare Cargo (7.5 min)
- **Suggested price / stock:** 380 Coins, stock 1
- **Concept:** a shorter, wide-bit axe with a pale rune band. Proposed passive:
  **chop progress gains +15% on all trees** or **one extra required-hit
  discount per chop**, without unlocking tree tiers (locked trees still show
  the tier notice). Side-grade, not a replacement for the Runewood Feller.
- **Hooks:** `ForestService` chop hit calculation, `EquipService` held-tool
  visual, `ToolsConfig`/`ItemsConfig` non-line registration.
- **Risk:** the tier line already grants speed multipliers; keep this clearly
  inferior to Tier 3 for raw speed or make it cosmetic-plus-small bonus.

### 4.3 Lanternwright's Staff (`tool_lantern_staff`)

- **Category / rarity:** Tool / Rare
- **Proposed visit tier:** Rare Cargo (7.5 min)
- **Suggested price / stock:** 340 Coins, stock 1
- **Concept:** a tall wooden staff with a hanging storm lantern. Proposed
  passive: **forest lantern light radius +35% and rescue grace +10 seconds**
  while it is selected/held (stacks with the existing Storm Lantern toggle
  rules but does not replace them).
- **Hooks:** `ForestSafetyService` grace/radius values, `ForestLighting`
  client glow radius, held-tool model, `ItemsConfig`.
- **Risk:** must not let it bypass the lit-lantern rule; it should be an
  upgrade to comfort, not immunity.

### 4.4 Raincatcher Can (`tool_can_raincatcher`)

- **Category / rarity:** Tool / Uncommon
- **Proposed visit tier:** Uncommon Cargo (10 min)
- **Suggested price / stock:** 240 Coins, stock 1
- **Concept:** a wide copper-grey can with a gutter lip. Proposed passive:
  **watering a plot also gives one extra free watering charge** (shortens the
  next watering cooldown by one cycle) or **rain waters one additional plot**
  per shower. Keep it a small convenience side-grade.
- **Hooks:** `FarmingService` watering/cooldown logic, `EquipService`, tool
  model, `ItemsConfig`.
- **Risk:** overlaps Tier 2/3 watering can multipliers; needs a clear cap so
  it does not outclass the upgrade line.

---

## Open design questions before implementation

1. Should special tools be **side-grades** (recommended) or a fourth tier line?
2. Do we want gameplay passives at all, or pure collectible/high-value items
   first so the Ferryman can ship without touching farming/fishing balance?
3. Should new rare finds be journal entries (recommended for discoverability)
   and sellable at the Selling Stand?
4. How should the roulette tier weights feel in play — current proposal is
   Uncommon 45%, Rare 35%, Mythic 20% per successful arrival.
5. Do special seeds need new crop visuals/models, or can they reuse existing
   crop builder shapes with new colors for the first pass?
