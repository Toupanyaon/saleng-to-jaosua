---
name: economy-multipliers-numbers
description: Use when adding a bonus or boost (game pass, potion, rebirth, vehicle upgrade, rank, event), computing cash or AFK income, showing currency or big numbers in UI, or worrying about numbers growing past millions, trillions, or 1e308 in this Roblox game.
---

# Economy: Multipliers and Big Numbers

## Multipliers: one function

All bonuses combine in `Shared/Economy/Multipliers.compute(sources, stat)`.

- A service builds the player's `{ Source }` list (from profile data, owned game passes, active
  potions, rebirth count) and calls `compute` once per reward.
- **Adding a new bonus = adding a Source**, never editing a reward formula.
- `"add"` sources stack additively (rebirth +25%, vehicle +50%), `"mult"` sources multiply
  (2x Cash pass, event x1.5). Decide which kind deliberately: too many `"mult"` sources compound
  into runaway numbers.
- The UI bonus panel uses `Multipliers.breakdown` so it can never disagree with the server math.

```lua
local sources = BonusService:GetSources(player)          -- { Source }
local cashMult = Multipliers.compute(sources, "cash")
data.Cash += math.floor(item.baseValue * cashMult)
```

## Big numbers: plain Luau numbers first

Luau numbers are doubles: they go up to about 1.79e308 with roughly 15 significant digits.

| Situation | Use |
|---|---|
| Cash, income, prices below ~1e300 | Plain `number` + `NumberFormat.short` for display |
| Exact integer comparisons above 2^53 (~9e15) | Avoid: compare with `>=`, never `==`, never use as table keys |
| Design genuinely needs values past 1e300 | Only then adopt a big-number library, as a deliberate decision with the user |

A big-number library makes every add, compare and save go through library calls and a custom save
format. Design the curve (rebirth costs, multiplier caps) so the endgame stays well under 1e300
instead.

## Display

`NumberFormat.short(value)` gives `1.5K`, `2.3Qa`, and so on. Never `tostring` a currency value in UI.

## Common mistakes

- Multiplying a bonus in two places (shop price and reward), so the same pass counts twice.
- Using `math.floor` on a value above 2^53 and expecting exact results.
- Letting the client compute income "for smooth UI" and then trusting it. The client may predict
  for display; the server value is the real one.
