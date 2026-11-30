---
name: loot-rng-gacha
description: Use when building junk-pile digging loot, crates, eggs, gacha, random rewards, luck boosts, pity or guaranteed drops, rarity tiers, or an odds display in this Roblox game.
---

# Loot, Luck and Pity

## Core principle

Every random outcome is rolled **on the server** with `Shared/Loot/WeightedTable.pick`, using one
`Random.new()` per server. The client only plays the reveal animation for the id the server sends.

## Pieces

| Piece | Where | Notes |
|---|---|---|
| Loot tables | `src/shared/Config/LootTables.luau` | Plain data: `{ id, weight, luckScaled? }`. Shared so the UI can show odds |
| Roll | `WeightedTable.pick(entries, rand, luck)` | Server only. `rand = function() return rng:NextNumber() end` |
| Luck | `Multipliers.compute(sources, "luck")` | Never compute luck inline; see economy-multipliers-numbers |
| Pity counter | `profile.Data.Pity[tableId]` | Server-side, saved, see profilestore-player-data |
| Odds panel | `WeightedTable.odds(entries, luck)` | Required before any purchase of a random item |

## Pity pattern

```lua
local PITY_LIMIT = 200 -- guarantee one rare+ within 200 digs

local function rollWithPity(data, tableId: string, entries, rareEntries, luck: number)
	local count = (data.Pity[tableId] or 0) + 1
	local entry
	if count >= PITY_LIMIT then
		entry = WeightedTable.pick(rareEntries, rand, luck)  -- guaranteed rare pool
	else
		entry = WeightedTable.pick(entries, rand, luck)
	end
	if entry.luckScaled then count = 0 end  -- any rare resets pity
	data.Pity[tableId] = count
	return entry
end
```

## Balancing with Lune, not by feel

Before shipping a table, add a Lune test that rolls it 100k+ times with a seeded generator
(see `tests/WeightedTableTest.luau`) and asserts the rare rates and the average value per dig.
Change weights, re-run, compare.

## Rules

- Paid random items (Robux crates, eggs bought with Robux) must show odds before purchase
  (Roblox policy). Use `WeightedTable.odds` so the shown numbers are the real ones.
- Never seed `Random` with anything a player controls (UserId, time they clicked).
- Rarity tiers drive feedback size: see game-feel-juice.
- Announce legendary finds server-wide from the server, never because a client said so.
