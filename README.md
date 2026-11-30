# 🏐 Volleyball Legends (Roblox remake)

A fan-made Roblox volleyball game inspired by **Volleyball Legends** — a solo practice
court (no bots) with bump/spike/set/dive/serve, plus the full meta layer: a roster of
styles with signature specials, gacha spins, yen/gems, ranked RP, codes and a lobby
that mirrors the real game's layout.

> Personal project only — not published, not affiliated with the original game or
> Roblox Corporation.

## Controls (matching the real game)

| Action | Input |
| --- | --- |
| Bump / spike | **Left click** (in midair to spike) |
| Set / block | `Q` |
| Dive | `Ctrl` |
| Special | `F` |
| Serve | **Click twice** — first click tosses, second click hits with power |

## What's in it

- **2v2 match mode** — you + an AI teammate vs two AI opponents, using **real Roblox
  avatars** (no custom dummies). Server-authoritative ball, three-touch rule, rally
  scoring to 15, a 3-minute timer, and the HOME/AWAY scoreboard.
- **Practice court** — solo, no opponents, so you can test everything yourself.
  - **Spawn Ball** — drops a ball at spike height to practice hits.
  - **Machine** — auto-feeds a ball every few seconds.
  - **Serve** — two-click toss-then-serve.
  - **Set Target** — toggles an aiming line + `0.5s` marker above the net.
- **Lobby UI** — bottom menu (Play, Abilities, Styles, Inventory, Shop, Career,
  Settings), Yen + level on the left, Daily Tasks on the right, and a season badge.
- **16 styles** — Hinto, ENCHO, Kijo, Ibara, Jinko, Akari, Mamori, Yogan, Mikage,
  Akuto, Kazana, Taichou, Sanju, Timeskip Hinto, The Miya Twins and Koruto — each with
  a rarity and 8 stats (block / bump / dive / jump / serve / set / speed / spike).
- **Signature specials** — Blink Dash, Stretch, Vine Wall, Curve Break, Jetpack, Rage,
  Parry, Super Set, Rainbow Serve, Ghost Arms, Clone Toss, REBOUND, Mode Switch, plus
  universal abilities for the common styles.
- **Progression** — yen, gems, levels/XP, wins/losses, ranked RP (Bronze → Legend).
- **Style Spins** — standard (yen) and lucky (gems) gacha with rarity odds and pity.
- **Codes** — `LEGEND`, `VOLLEYBALL`, `SPIKE`, `AKARI`, `RAINBOW`, `SETTER`, `ACE`.

## Project layout

```text
default.project.json       Rojo project definition
src/shared/Config.lua      styles, rarities, abilities, balance, codes
src/shared/Util.lua        number formatting helpers
src/server/                Main, DataService, MetaService, PracticeService, CourtBuilder
src/client/                Main, Hud
VolleyballLegends.rbxlx    built place file
```

## Running it

```powershell
.tools/rojo/rojo.exe serve                      # live sync to Studio (localhost:34872)
.tools/rojo/rojo.exe build -o VolleyballLegends.rbxlx   # build a standalone place
```

Then in Roblox Studio: install the **Rojo** plugin, open `VolleyballLegends.rbxlx`,
**Plugins → Rojo → Connect**, and press **Play**.

## Notes

- Saves are per-player DataStores (in-memory fallback in Studio Play mode).
- The ball is fully server-authoritative; the client only sends input and draws the
  aim line.
- This is a fan tribute: all code and art are original, and no real-money purchases
  are possible.
