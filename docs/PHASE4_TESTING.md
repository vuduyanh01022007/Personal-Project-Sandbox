# Phase 4 Testing Checklist — Expansion, Tools, Ferryman

Use a clean build (`.\scripts\test-latest.ps1`) and enable DataStore API access
in Studio before testing persistence.

## 1. Land expansion

- [ ] Walk to the Cliffside Terrace deed sign. The claim prompt appears.
- [ ] Try claiming from across the map by firing `LandUnlockRequest` from the
  console: it is rejected with a "walk up to the deed sign" toast.
- [ ] Claim Cliffside with 300 Coins + 4 Driftwood. Coins and materials are
  deducted exactly once and 6 new plots appear on the terrace.
- [ ] The decorative fence no longer blocks movement; planting is still refused
  until the zone is owned.
- [ ] Claim Coastal Orchard with 650 Coins + 3 Moon Shells. Crops planted there
  grow 15% faster than on the starter farm.
- [ ] Save materials for a claim, force a failed inventory removal, and confirm
  the Coins are not lost and no materials disappear.
- [ ] Plant, water, and grow a crop on an expansion plot, leave, and join a
  fresh server: the crop is restored with its progress. Repeat for a mature
  crop and for both zones.

## 2. Tool upgrades

- [ ] Upgrade the watering can at the Workshop Bench. The old tier item is
  removed and the new one appears in the satchel.
- [ ] Place a saved `WorkshopBench` in the place before starting; its prompt
  still opens the Workshop panel.
- [ ] Upgrade a rod and immediately cast: fishing still works on every tier.
- [ ] Rejoin after a rod upgrade. Only the upgraded rod is owned; no tier-1 rod
  is re-granted.
- [ ] Attempt an upgrade that would drop the balance below 75 Coins: rejected.
- [ ] With materials but not enough Coins (and vice versa), nothing is removed.

## 3. Ferryman

- [ ] On server start the boat waits out the initial delay before arriving.
- [ ] Buy a limited stock item (e.g. Koi Pond), leave the server, and rejoin
  during the same visit. The stock limit still counts the first purchase.
- [ ] Sell a featured item from across the map via the remote: rejected.
- [ ] Sell an item you own zero of: a "You have none to sell" toast, no error.
- [ ] Sell-all cannot push Coins past the 1e12 cap.

## 4. Foraging + journal

- [ ] With a high-luck basket and serenity buff, collect a node until the luck
  roll awards a second, different item. Both appear in the journal.
- [ ] A double-drop awards a second copy of the base item (not the lucky roll).

## 5. Persistence

- [ ] Plant, water, and rain-water crops. Rejoin: watered state and growth
  progress are preserved.
- [ ] Rest until a serenity tier is active, then rejoin: crops keep the growth
  speed they were watered at (no backwards jump).
- [ ] Leave the server with owned plots; another player can claim the released
  starter plots. A returning owner is never allowed to overwrite their saved
  crop, and clicking the free plot restores it automatically.
- [ ] Two servers cannot both edit the same profile (session lock rejects the
  second load or takes over cleanly after the lock expires).

## 6. Regression

- [ ] `rojo build` succeeds and Studio reports no script errors.
- [ ] No duplicate atmosphere HUD tick (one clock refresh per second).
- [ ] Guestbook notes are filtered: profanity is replaced with `#`.
