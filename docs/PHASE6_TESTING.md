# Phase 6 — Quality of Life, Game Feel, and Polish Testing

Phase 6 keeps the cozy loop intact and adds safety rails, clearer world awareness,
faster building, audio/graphics settings, onboarding, and feel polish. Automated
checks (full `luau-compile`, `luau-lsp analyze`, `rojo build`) are clean;
the items below are the interactive Studio and live-server pass.

## A. Settings, Admin Pass, and persistence

- [ ] Open **Settings** from the Phone menu. Toggle **Music**, **Ambience & SFX**,
      **Weather Effects**, **Ocean Waves**, and **First Person**; each takes
      effect immediately and survives a rejoin.
- [ ] Drag the **Music**, **Ambience**, and **SFX** sliders. Local volume follows
      the slider live; server writes are lightly throttled and persist after
      rejoin (defaults 70% / 75% / 85%).
- [ ] Switch **Graphics Quality** between **Cozy High** and **Lite**. Lite halves
      rain/mist particle rates and disables pop-ins and breeze sway; **High**
      restores them.
- [ ] **Sell All** respects the **Protect Upgrade Materials** toggle and the
      setting persists.
- [ ] Enter the admin passcode in Settings. Coins jump to 1,000,000,000, top up
      automatically when below 900,000,000 (2s floor), and WalkSpeed is 18.
      Admin state is session-only (not persisted) and the passcode never appears
      in client code, remotes, or UI. Re-entering it each session is required.
- [ ] Wrong passcodes are rate-limited (5 attempts / 30s) and never echo the
      entered passcode.

## B. Satchel, selling safety, and farming

- [ ] Satchel filter pills **All / Seeds / Crops / Finds / Tools** filter the
      hotbar; selecting an item and then filtering it out keeps the selection
      valid, and hotkeys `1`–`9` map to visible filtered slots.
- [ ] Continuous planting: with a stack of seeds, plant repeatedly with `E`.
      The same seed stays selected while count > 0 and only clears/switches when
      the stack reaches zero or moves.
- [ ] In the Selling Stand each row has a lock button. Locked rows show the
      locked state when refreshed and individual sells are rejected with the
      unlock message.
- [ ] **Sell All Goods** skips locked items and (with protection on) upgrade
      materials derived from `ToolsConfig`, `LandConfig`, and `ShelterConfig`;
      the summary toast reports the protected count. Turning protection off
      sells non-locked upgrade materials.
- [ ] The **Protect Upgrade Materials** chip in the Selling Stand mirrors the
      Settings value and persists when toggled.
- [ ] Locked items stay locked across a rejoin (`LockedItemsSync` + snapshot).

## C. World awareness HUD and interaction previews

- [ ] While the Ferryman is docked, the amber HUD pill shows
      `Ferryman Docked • mm:ss  [Go]`; clicking it travels to the Ferry Landing.
      It hides when docked time expires and the countdown matches the modal.
- [ ] Mature crops show on the top-right **TRAVEL [T] · n Ready** HUD pill,
      the Phone Travel app subtitle, and a matching `n Ready` pill beside
      **Homestead** in the Travel modal. Badges clear when no plots are mature.
- [ ] Stand within 10 studs of an occupied plot outside Build Mode/modal: the
      inspection card shows crop name, violet **Mutated 2.5×** pill when
      mutated, `Ready to Harvest!` or `Growing • MM:SS`, and watered/needs-water
      state. It fades out when walking away or opening a modal.
- [ ] Select the Tier 3 **Artisan Brass Can** near the farm: a flat sage-blue
      AoE ring (13-stud radius) previews on the nearest plot. It disappears when
      switching tools, entering Build Mode/modal, or leaving the plots.

## D. Build Mode move mode and comfort preview

- [ ] Press `G`, the **MOVE [G]** touch button, or the gamepad move binding while
      in Build Mode: placed furniture highlights soft sky-blue on hover.
- [ ] Click/tap a placed piece: it hides locally and lifts into a move ghost
      (sky-blue valid style). `R` rotates, invalid tiles stay blocked, and a
      valid click fires `MoveFurniture`; the piece appears at the new cell with
      its UID and lit state preserved and furniture cap unchanged.
- [ ] `Esc`, `B`, right-click, or the cancel path while moving cancels only the
      move and restores the original piece. `Esc`/`B`/right-click when not
      moving exits Build Mode and cleans up ghost/grid/highlights.
- [ ] While placing a new piece, the live pill above the Build Bar shows
      `+N Comfort  (current → next • Serenity Tier N / No Serenity yet)` and
      updates with rotation/selection/state changes; hidden in pickup/move/no
      selection.
- [ ] Placing, moving, removing, and shelter upgrades emit the expected world
      feedback labels and onboarding marks.

## E. Audio, feedback, and UI polish

- [ ] `SoundConfig` cues play through the pooled SFX mixer with slight pitch
      variance, respect the SFX slider, and missing/empty `SoundId`s fail
      silently (no console spam).
- [ ] `DiscoveryChime` and `SerenityActivated` duck the music group by 35% for
      2.2s and restore to the current Music setting, including when sliders
      change during ducking.
- [ ] World feedback popups appear at the event position, drift up 2.2 studs
      over 1.1s and fade; at most 12 are active and the oldest recycles. Micro
      particle bursts are subtle on High and reduced on Lite.
- [ ] On High, newly placed furniture and newly mature crops do a 0.25s
      Back.Out scale pop-in and up to ~24–30 nearby crops/wildflowers sway
      gently. Switching to Lite stops pop-ins/sway and restores any in-progress
      scale.
- [ ] Prompt icons glide smoothly while moving the camera/turning, remain world-anchored at the default prompt position, only appear within activation range, and clamp above the bottom satchel/hotbar instead of overlapping the HUD on foreground plots.
- [ ] Mountain approach from the farm: the west farm fence has a gate opening for the path at z 16, the MOUNTAIN PASS / MOUNTAIN CLIFF signposts sit beside the path, and no base boulder sits on the entrance path, wrapped trail ring, or waterfall pool.
- [ ] Modal open/close motion (scale + slight vertical settle, backdrop fade)
      does not double-scale or fight responsive resize; rapid open/close/app
      switches do not strand a panel or leave input blocked; buttons have
      hover/press scale and click cues.
- [ ] **Phone open motion:** pressing MENU shows a brief centered hamburger icon
      (sage tile, cream bars) that pops in, fades out over ~0.16s, and hands off
      to the Phone sliding down from above the top edge into center with a
      Back Out settle; backdrop dims during the icon beat. The icon is centered
      on every screen size and never leaves a stray icon or layer behind.
- [ ] **Phone close motion:** closing via MENU, X, Esc, or the backdrop first
      collapses the Phone back into the centered hamburger icon, holds briefly,
      fades the icon/screen to black, then slides the black cover off the bottom
      of the screen (about 0.8s total) to reveal the HUD. Build/Camera handoffs
      and a quick MENU re-tap during the close sequence still work cleanly.
- [ ] **Phone close cancellation:** closing during the icon intro, during the
      slide-in, during the black fade, or during the bottom slide never strands
      the modal, backdrop, icon, or curtain; resizing mid-open/close restores
      responsive panel scale.

## F. Controls & Guide and onboarding

- [ ] `H`, the **?** button, or the Phone Guide app opens **Controls & Guide**
      with all keybinds and tips; on touch devices the prompts switch to touch
      instructions. `H`, `Esc`, `X`, or clicking outside closes it.
- [ ] The **Achievements** app (Phone → Achievements; never shown automatically
      as a HUD card) shows the Starter Checklist `n/5` with the five steps and
      rewards (25 / 30 / 40 / 40 / 65 Coins). Watering marks `first_sprouts`,
      selling at the stand marks `market_visit`, placing furniture marks
      `make_it_home`, foraging/fishing marks `explore_the_cove`, and reaching
      Serenity Tier 1+ marks `find_serenity`.
- [ ] **Claim** awards coins exactly once, updates state via `OnboardingSync`,
      and cannot be claimed before completion or twice (including after rejoin).
- [ ] **Dismiss starter goals** persists the Dismissed state and changes the
      chip label; the checklist stays viewable only when the Achievements app
      is explicitly opened again, and never covers the HUD.
- [ ] **Phone menu:** MENU plays the icon → fade → top-slide open hand-off into
      a centered portrait scrollable Phone; all ten apps open the right
      panels/actions; MENU stays labelled `MENU`; Esc/X, backdrop, and the panel
      X close with the collapse-to-icon → black → bottom-slide hand-off; app
      switches crossfade; rapid tapping does not leave a panel, icon, curtain,
      or backdrop stuck.
- [ ] **Phone Build action:** tapping Build closes the Phone completely, enters
      Build Mode once (build bar, DONE [B], satchel hidden), never opens
      Achievements, and does not let the same touch/tap place/exit furniture or
      kick the player out of Build Mode. MENU afterwards reopens the Phone.
- [ ] **Phone Camera action:** closes the Phone, toggles first/third person
      once, and leaves no lingering modal input block.

## F2. Forest axe, prompts, lantern, weather, mountain, collisions

- [ ] Workshop Bench shows the new **Axe** line: Woodcutter's Axe → Reforged Ironwood Axe → Runewood Feller, with costs/materials and stat text. Upgrade, re-equip, and confirm the axe model changes and hits drop.
- [ ] Every non-bush forest tree (all species/scales) is choppable. Tier 1 can chop small/mid trees; large trees show a lock badge, brief "Too big for your axe" popup, and no progress/reward; tier 2 unlocks mid-large, tier 3 unlocks all.
- [ ] Runewood Feller chops the largest trees and yields `mat_ironwood`; Admin materials include Ironwood Core (and grant it).
- [ ] All interactive prompts (market, workshop, plots, bike, land, ferryman, shelter, furniture, forest chop/cache/shrine, forage) render as custom circular icon buttons with no Roblox default `E` pill; E/tap/gamepad X triggers the nearest one; bike prompt hides while riding.
- [ ] Bike: rider sits on saddle in R6 and R15, bike parts are non-colliding, wheels/crank spin, E parks cleanly.
- [ ] Collisions: tree trunks block movement; all leaves/canopy, bushes, and flowers can be walked through.
- [ ] Weather: Cloudy and Windy occur commonly, rain/storm are noticeably rarer, and Cloudy/Windy have visible local effects over mountain/forest/coast.
- [ ] Fast travel to Heartwood Forest lands in the Heartwood Grove clearing at `(57, 537)` facing the Heartwood, not at the old entrance `(0, 500)`; no trees, stones, or shrine parts clip the arrival; rescue still returns to the trailhead.
- [ ] Mountain range: six connected grassy terraced peaks visible (no spheres/cylinders); all tiers are 4-9 studs with 8-18-stud insets, rounded summit crowns, foothill skirts/ramps, meadow saddle hills, limited stepped cliff accents; every trail is walkable without jumping (<=1.25-stud steps, <=25 degree grades, fine horizontal steps), landings flat, bridges short/wide/low (<=14-stud spans), ridge routes connect Gateway-Waterfall, Saltpine-Mist-Saddle-Quartz, and the alternate loop descends to Quartz; packed-sand trail surface, flat edge stones, rope rails at drops (<=12-stud drops), small warm cairns/benches; >60% grass coverage in 2-3 green tones/shore pines/broadleaf/birch/cherry/maple and ferns/bushes/flowers/logs/boulders; five-ledge waterfall into shallow pond with stepping stones/footbridge; server output prints the `mountain softened: ...` summary and validation warnings; 8 mountain forage nodes sit on trail spots/shelves and respawn; fast travel lands cleanly at the trailhead; Mountain Trail sign and lamps visible.
- [ ] Forest lantern: clear day is normal; night/mist/rain inside forest shows countdown (60s if weather turns while inside); entering hazard conditions unlit shows warning; going deep unlit at zero countdown triggers dark-gray "Lost in Heartwood Forest" rescue and teleport to trailhead; `L`/LIGHT button turns lantern on and prevents rescue with visible local glow.
- [ ] Rapid weather transitions, respawn while lantern was on, and leaving forest mid-countdown clear HUD, rescue overlay, and attributes properly.

## G. Held-harvest cosmetic fix

- [ ] Selecting a harvested crop equips an invisible Tool and shows the plant
      as a hip-welded cosmetic bundle (not near the head). Switching items,
      deselecting, dying/respawning, and leaving removes the cosmetic cleanly
      with no orphaned parts.
- [ ] Visual placement at the hip should still be eyeballed in Studio, given
      avatar body scaling differences.

## H. Two-player live-server hardening

Run with two real players on a published/live server (or Studio with 2 players
and API access on):

- [ ] **Visit flow:** A sets privacy and B visits; host/guest HUD and zones
      update; guest guestbook prompt names the host.
- [ ] **Host leaves mid-visit:** B receives the host-left toast, teleports home
      facing the correct yaw, fishing is cancelled, `VisitingUserId` clears, and
      any open Social/guestbook modal closes with drafts cleared.
- [ ] **Build Mode during visit end:** if B was in Build Mode when the visit
      ended, Build Mode exits safely with no lingering ghost, grid, highlight, or
      move state.
- [ ] **Guestbook:** B signs A's book with clean text; A sees it after refresh;
      blocked/deleted hosts cannot be signed; message limits hold.
- [ ] **Privacy/block:** switching to Friends/Nobody or blocking a guest ends a
      live visit immediately and clears guestbook targets; unblocking restores
      normal state.
- [ ] **Disconnect cleanup:** A disconnects while B is visiting; B is returned
      home, server tables clear, and neither player leaves orphaned occupancy,
      held cosmetics, or Sound/UI state.
- [ ] **Concurrent actions:** both players can farm/sell/build simultaneously
      without cross-plot or cross-shelter writes; guest placement/toggle/move
      attempts on the host's shelter are rejected.
- [ ] **Onboarding/locks/settings persistence:** both players' independent
      settings, locks, onboarding claim states, and schema v7 profiles save and
      reload without cross-talk.

## I. Data migration

- [ ] Load a pre-v7 profile: it migrates in place to schema v7, preserves
      Coins, Inventory, Plots, Shelter, Journal, Tools, UnlockedZones,
      Settings, Guestbook, and gains defaults for new settings, empty
      `LockedItems`, and default `Onboarding`.
- [ ] Corrupt/malformed new fields (bad volume numbers, unknown graphics
      value, unknown locked item/onboarding step ids) sanitize to safe defaults
      without resetting the profile.

## J. Post-Phase 6 polish pass (recording fixes)

- [ ] **Terrain:** walk the hills around the valley from several angles; the
      ground reads as one continuous tiled surface with no layered slabs,
      overlapping rims, or z-fighting. Flat districts (farm, market, lanes,
      shelter pads, mountain, coast) remain flush and walkable.
- [ ] **Farm vs Homestead travel:** the Travel list shows **Farm** and
      **Homestead** (no separate Shelter destination). Farm lands at the shared
      farmyard; Homestead lands on the open path just outside your own gate,
      facing through the gate at the yard and shelter, clear of gate posts,
      entry stones, bench, flower box, mailbox, and lantern. Visiting a
      neighbour's homestead and returning home use the same outside-gate
      approach and fade.
- [ ] **Teleport fades:** fast travel, visits, host-leave returns, and respawns
      play the deep-pine full-screen fade: fade out (~0.22s) with the
      `Traveling to <place>...` label, brief hold, fade in (~0.32s), then the
      screen hides and never blocks clicks. Rapid/repeated travel requests do
      not leave the screen dark or stuck; camera still faces `ArrivalYaw`.
- [ ] **Signboards:** walk up to every sign — SHELTER LANE, SALT PINE MARKET,
      yard HOMESTEAD gates, SALT PINE FARM, CARPENTRY, all market stalls, both
      expansion deeds, all four exploration signposts, and the Ferryman sign.
      Every board clears a standing avatar's head (gates/high boards well
      above), text is legible from the approach path, gates/signposts/deeds/
      stalls read from both sides, and no board clips its posts/beam or pier.
- [ ] **Bought shop lights:** place/light a Cozy Campfire and a Warm Paper
      Lantern at night; both cast clearly visible warm pools over the yard
      (campfire brighter and wider than lantern). Snuffing turns the light and
      flame off; relighting and rejoining keep the saved lit state.
- [ ] **Shop light performance:** several lit campfires/lanterns in one yard
      stay smooth, especially on Graphics Quality Lite.

## K. Expansion pass

Automated checks are clean (full Luau compile, `luau-lsp analyze`, `rojo build`). The
world map tracker (`docs/world-map.html` → Tracker tab) mirrors these 14 checks
and saves your progress locally in the browser.

### Terrain, coast & mountains
- [ ] **Border mountain ring:** walk the west, south (forest), and east land
      edges; ridges read as tall continuous walls (~95–130 studs) on those three
      sides only. The coast and open ocean at −Z remain completely free of
      mountains. Watch frame rate on a full walkthrough.
- [ ] **Soft low-poly highland range:** six connected grassy peaks (Foothills Gateway 18, Waterfall Shelf 40, Saltpine Summit 72, Mist Ridge 46, Saddle Knoll 40, Quartz Spire 46) with terrace insets, rounded summit crowns, foothill skirts, meadow saddle hills, limited stepped cliff accents, spiral/basin ridge trails, two short low bridges, summit markers, small warm cairns/benches/lamps, and a five-ledge cascade pond; ~2244 parts, ~85% grass surface, 45 deg steepest non-accent slope, 9-stud longest bridge, 8 mountain forage nodes; server validation + softened summary are clean.



- [ ] **Ocean rework (superseded barriers test):** the old invisible `OceanBarrier` shoreline walls are gone (that was the beach-access bug). Ocean tiles look seamless to the horizon, every part of the beach/wet sand/promenade/pier/T-head/slip is walkable, and the sea uses the new region water and boat limits. Run the full checklist in [`PHASE6_OCEAN_TESTING.md`](PHASE6_OCEAN_TESTING.md).

### Heartwood Forest, Grove, axe & caches
- [ ] **Forest:** dense mixed species and heights fill the land outside the
      flat districts, with no trees inside farms, market, lots, roads, water, or
      travel clearings; tree positions sit on the hills. Check performance.
- [ ] **Heartwood Forest travel:** Travel app shows **Heartwood Forest** with the new pine icon (order 7); arrival lands in the Heartwood Grove clearing at `(57, 537)` facing the Heartwood and the fades complete normally.
- [ ] **Heartwood Grove:** follow the straight sandy path to `(70, 545)`; the
      HEARTWOOD GROVE signpost and standing-stone ring around the glowing
      Whispering Heartwood are visible. First E inspection grants
      `rare_heartwood_bloom` (Heartwood Bloom) + 4 Heartwood Plank + 2 Pine
      Resin and writes the Journal entry; repeat inspections give only a
      gentle toast with no duplicate; discovery survives rejoin.
- [ ] **Woodcutter's Axe & choppable trees:** `tool_axe` appears in Satchel
      (new and migrated saves), renders cleanly in hand when equipped (no
      intersecting blade/handle geometry), and gates prompts ("Equip your
      Woodcutter's Axe"). Chopping from within 16 studs takes several swings
      based on tree species and scale; each swing advances a floating progress
      bar over the tree, leaving it untouched for 6 s resets the bar to empty,
      and the final swing grants Cedar Timber + possible Heartwood Plank /
      Forest Fiber / Pine Resin / River Stone before the tree respawns after
      28-50 s.
- [ ] **Wild Material Caches:** visually distinct cache props scatter through
      the forest and near districts; E gathers within 14 studs, grants weighted
      materials, respects the interaction cooldown, and respawns after 26–45 s.

### Crafting, indoor building, bike & admin
- [ ] **Materials & Carpentry:** Satchel Materials pill shows the five
      non-sellable materials; Selling Stand Sell All skips them. Carpentry rows
      show coin fee + owned/needed craft costs; missing materials flag/disable;
      Craft deducts coins + materials exactly once with a success toast; failed
      validation rolls back without partial grants or charges.
- [ ] **New furniture:** Pine Bed (2×3), Pantry Cupboard (2×1), Framed Cove
      Painting (1×1), and Pine Dining Table (3×2) craft, place, persist across
      rejoin, and render with the right footprint in yard and interior.
- [ ] **Indoor Build Mode:** on Tent, Cabin, and Cottage, the interior grid
      aligns to `InteriorFloorY`; ghost snaps to interior floor and cannot
      straddle walls/yard/interior. Yard placement still works, and move mode
      (`G`) moves pieces between yard and interior without dupes/loss; `Esc`
      cancels without losing the piece.
- [ ] **Cove Bike:** scaled-up bike is parked near the farm `(32, 26)`. Ride
      Bike (E) welds the bike under the rider, hides the Ride Bike prompt while
      riding, boosts WalkSpeed to 26 / JumpPower 58, and plays a pedaling ride
      pose (seated, knees pumping, arms reaching the handlebar, slight lean;
      wheels and crank spin with travel). Pressing E after the arm delay parks
      it upright, restores prior speeds/pose, and re-enables the prompt. Death,
      respawn, and leaving return it home with no stuck weld.
- [ ] **Admin materials:** unlock Admin Mode and verify coins and all five
      materials stay topped up (9,999+ for materials) without chat/toast spam;
      exit still restores normal behavior; passcode never appears client-side.

### UI & audio
- [ ] **Pictograms & layout:** Phone apps, Travel bubbles, Satchel pills, and
      Journal tabs show procedural icons (no letter fallbacks); Materials filter
      and craft rows fit desktop and mobile widths; new guide entries are
      readable. Travel Forest uses the pine icon.
- [ ] **SFXMint audio wiring (after Creator Hub upload):** upload the three WAV
      files in `src/assets/Sounds/` per `src/assets/Sounds/SOUNDS.md`, fill
      `SoundConfig.PlantSeed` (currently silent), and optionally add `ChopWood`
      and `BikeBell` cues. Confirm cues play at gentle volumes and obey the
      SFX toggle. Never commit the SFXMint API key.

## L. World map & tooling checks

- [ ] Open `docs/world-map.html` in a browser: pan/zoom/fit, hover tooltip,
      click feature card, search, layer toggles persist on reload, Tracker tab
      refs jump to features, Studio checklist persists, and `#feature=<id>` deep
      links work. Check desktop and narrow mobile widths.
- [ ] Re-run `node scripts/build-world-map.mjs`; confirm `docs/world-map.svg`
      is valid XML and renders cleanly (no clipped labels/glyphs). Fix any label
      collisions via the offset maps at the top of the generator.
- [ ] Keep `docs/world-map-data.js` updated when coordinates, furniture, or
      tracker statuses change; the poster and interactive viewer share it.
- [ ] Update the Figma draft if desired (`Figma/README.md`); Obsidian opens
      the repo root vault with `docs/Home.md` as home note.
