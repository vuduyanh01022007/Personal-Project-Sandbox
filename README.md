# 🏐 Volleyball Legends (Roblox remake)

A fan-made Roblox volleyball game inspired by **Volleyball Legends**: 2v2 rallies, a
roster of unlockable styles with signature specials, gacha spins, yen/gems, ranked RP
and codes. Built with **Rojo + Luau**, server-authoritative, DataStore saves, no
external assets.

> Personal project only — not published, not affiliated with the original game or
> Roblox Corporation.

## What's in it

- **2v2 matches** — you + an AI teammate against two AI opponents.
- **Real volleyball rules** — three-touch limit, rally scoring to 15 (win by 2),
  serving, aces, blocks, digs, sets and spikes.
- **14 styles** — Hinto, ENCHO, Ibara, Jinko, Roketto, Akari, Mamori, Yogan,
  Timeskip Kyamo, Timeskip Okazu, Mikage, Hakka, Riku and The Twins — each with
  rarity, a stat spread (spike / set / block / speed / jump) and a color.
- **Signature specials** — Blink Dash, Stretch, Vine Wall, Curve Break, Jetpack, Rage,
  Parry, Super Set, Rainbow Serve, Ghost Arms, Clone Toss, REBOUND, Mode Switch, plus
  universal abilities for the common styles.
- **Progression** — yen, gems, levels/XP, wins/losses, ranked RP (Bronze → Legend).
- **Style Spins** — standard (yen) and lucky (gems) gacha with rarity odds, pity and
  duplicate-to-XP conversion.
- **Codes** — `LEGEND`, `VOLLEYBALL`, `SPIKE`, `AKARI`, `RAINBOW`, `SETTER`, `ACE`.
- **HUD** — lobby (currency, roster, spins, codes) and a match overlay (scoreboard,
  serve power meter, feed, special cooldown, results).

## Controls

| Action | Input |
| --- | --- |
| Move / jump | `WASD` + `Space` |
| Hit (bump / spike) | **Left click** |
| Set | `E` |
| Dive (lunge) | `Q` |
| Special | `F` |
| Serve | **Left click** during the serve power meter |

The hit type is chosen automatically from the ball height and your jump — low balls
become bumps, high balls become sets, and high balls near the net while jumping become
spikes. Left-click near the net while the opponent is hitting sets up a block.

## Project layout

```text
default.project.json       Rojo project definition
src/shared/Config.lua      styles, rarities, abilities, balance, codes
src/shared/Util.lua        number formatting helpers
src/server/                Main, DataService, MetaService, MatchService, CourtBuilder
src/client/                Main, Hud
VolleyballLegends.rbxlx    built place file
```

## Running it

```powershell
# Serve the project to Studio (live sync on localhost:34872)
.tools/rojo/rojo.exe serve

# Build a standalone place file
.tools/rojo/rojo.exe build -o VolleyballLegends.rbxlx
```

Then in Roblox Studio: install the **Rojo** plugin, open `VolleyballLegends.rbxlx`,
**Plugins → Rojo → Connect**, and press **Play**.

## Notes

- Saves are per-player DataStores (in-memory fallback in Studio Play mode).
- The ball, AI and scoring are fully server-authoritative.
- This is a fan tribute: all code and art are original, and no real-money purchases
  are possible.
