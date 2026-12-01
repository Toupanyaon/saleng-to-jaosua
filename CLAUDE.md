# ซาเล้ง สู่ เจ้าสัว (Saleng to Jaosua) — Roblox game

Thai-market tycoon/simulator: start as a ซาเล้ง (scrap collector), dig through junk piles for loot
(rare finds = clip moments), sell, upgrade the vehicle, end with an AFK recycling empire.

## Stack

- **Rojo** syncs `src/` into Studio. Files in `src/` are the source of truth. Never edit scripts inside
  Studio: the next sync overwrites them.
- **Luau**, `--!strict` at the top of every module.
- **Rokit** pins the tools in `rokit.toml`: rojo, selene, stylua, lune.
- **Roblox Studio MCP** is for building the world (parts, models, lighting) and running playtests,
  not for writing scripts.

## Layout

| Path | Lands in Studio as | Holds |
|---|---|---|
| `src/server/` | `ServerScriptService.Server` | `Main.server.luau` + `Services/` (all game rules) |
| `src/client/` | `StarterPlayerScripts.Client` | `Main.client.luau` + `Controllers/` (input, UI, effects) |
| `src/shared/` | `ReplicatedStorage.Shared` | config + pure logic with no Roblox API calls |
| `tests/` | not synced | Lune tests for `src/shared` pure modules |

Pure modules in `src/shared` must not call Roblox services, so Lune can test them in the terminal.
They also must not `require` each other (Lune and Roblox resolve requires differently): pass what
they need as arguments.

- `src/server/Net.luau` creates every RemoteEvent; add new remotes there.
- Game rules, numbers, map tags and what v0.1 contains: `docs/GAME_DESIGN.md`. Tune numbers in
  `src/shared/Config/`, then check `lune run tests/run` (BalanceTest prints the economy).

## Non-negotiable rules

1. **Server authority.** A client sends only an intent ("dig pile X", "sell cart"). The server checks
   type, existence, ownership, distance, cooldown and rate, then computes every result. Never accept
   an amount, price, item, or position from a client as truth. Skill: `roblox-remote-security`.
2. **Player data only through ProfileStore** (session-locked). Never call DataStoreService directly for
   player data. Skill: `profilestore-player-data`.
3. **All bonuses go through `Shared/Economy/Multipliers`.** Never multiply bonuses inline.
   Skill: `economy-multipliers-numbers`.
4. **Loot is rolled only on the server** with `Shared/Loot/WeightedTable`. Paid random items show
   their odds before purchase. Skill: `loot-rng-gacha`.
5. **Purchases through one `ProcessReceipt` handler**, idempotent by `PurchaseId`.
   Skill: `roblox-receipts-monetization`.
6. **Every reward moment gets feedback** (sound, tween, particles), scaled by rarity.
   Skill: `game-feel-juice`.

## Before saying a change is done

Run these and report any failure verbatim:

```
selene src
stylua --check src tests
lune run tests/run
```

If a tool is not installed yet, say so instead of skipping silently.
