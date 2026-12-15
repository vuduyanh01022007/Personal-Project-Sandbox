# Phase 6 — Quality of Life, Game Feel, and Polish Testing

Phase 6 keeps the cozy loop intact and adds safety rails, clearer world awareness,
faster building, audio/graphics settings, onboarding, and feel polish. Automated
checks (`luau-compile --only-parse`, `luau-lsp analyze`, `rojo build`) are clean;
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
- [ ] Modal open/close motion (scale + slight vertical settle, backdrop fade,
      Phone stronger 0.88/+22px Back Out open and 0.18s Quint In close) does
      not double-scale or fight responsive resize; rapid open/close/app switches
      do not strand a panel or leave input blocked; buttons have hover/press
      scale and click cues.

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
- [ ] **Phone menu:** MENU opens a centered portrait scrollable Phone; all ten
      apps open the right panels/actions; MENU stays labelled `MENU`; Esc/X,
      backdrop, and the panel X close smoothly; app switches crossfade; rapid
      tapping does not leave a panel or backdrop stuck.
- [ ] **Phone Build action:** tapping Build closes the Phone completely, enters
      Build Mode once (build bar, DONE [B], satchel hidden), never opens
      Achievements, and does not let the same touch/tap place/exit furniture or
      kick the player out of Build Mode. MENU afterwards reopens the Phone.
- [ ] **Phone Camera action:** closes the Phone, toggles first/third person
      once, and leaves no lingering modal input block.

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
