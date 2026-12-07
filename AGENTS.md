# Skyline agent guide

## Live sync workflow (Rojo)

This project is edited as files and synced into Roblox Studio with Rojo.

1. Edit `.luau` files under `src/`. Do not edit scripts inside Studio.
2. `rojo serve` (run from the repository root) watches `src/` and
   `default.project.json` and pushes changes into the open Studio place.
3. In Studio, open the **Rojo** plugin and press **Connect** (default
   `localhost:34872`). Changes then apply without restarting Studio.
   Press **Play** to run the updated code. Edits made while a play session is
   running apply on the next Play.

Mapping from `default.project.json`:

| Path | Studio location |
| --- | --- |
| `src/shared` | `ReplicatedStorage.Shared` |
| `src/assets` | `ReplicatedStorage.Assets` |
| `src/server` | `ServerScriptService.Server` |
| `src/client` | `StarterPlayer.StarterPlayerScripts.Client` |

Adding a new file under these folders creates the matching instance. New
top-level services or properties belong in `default.project.json`.

Rojo syncs one way, from disk to Studio. Anything created or changed only in
Studio is not written back to disk.

## Checks

Run `./tests/run.sh` after changing code. It uses the plain `luau` CLI
(`.tools/luau`) and does not need Studio.

## Conventions

- Tunable numbers live in `src/shared/Config`.
- The server owns consequences (flight permission, speed cap, ground restore).
- Flight math stays pure and instance-free so it can be tested directly.
