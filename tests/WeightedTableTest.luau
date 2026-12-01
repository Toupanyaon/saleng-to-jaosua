--!strict
local WeightedTable = require("../src/shared/Loot/WeightedTable")

-- Park-Miller generator: deterministic, and every intermediate stays below 2^53.
local function seeded(seed: number): () -> number
	local state = seed
	return function()
		state = (state * 16807) % 2147483647
		return state / 2147483647
	end
end

local pile: { WeightedTable.Entry } = {
	{ id = "bottle", weight = 90 },
	{ id = "copperWire", weight = 9 },
	{ id = "goldNecklace", weight = 1, luckScaled = true },
}

-- Odds: 90 / 9 / 1 percent without luck.
local odds = WeightedTable.odds(pile)
assert(math.abs(odds.goldNecklace - 1) < 1e-9, "gold odds should be 1%")

-- Luck x2 doubles only the luck-scaled weight: 2 / 101.
local lucky = WeightedTable.odds(pile, 2)
assert(math.abs(lucky.goldNecklace - 200 / 101) < 1e-9, "gold odds with luck x2 should be 2/101")
assert(math.abs(lucky.bottle - 9000 / 101) < 1e-9, "bottle odds with luck x2 should be 90/101")

-- 200k rolls should land within 0.15 percentage points of the stated odds.
local rand = seeded(12345)
local counts: { [string]: number } = { bottle = 0, copperWire = 0, goldNecklace = 0 }
local rolls = 200000
for _ = 1, rolls do
	local entry = WeightedTable.pick(pile, rand)
	counts[entry.id] += 1
end
for id, percent in odds do
	local observed = counts[id] / rolls * 100
	assert(
		math.abs(observed - percent) < 0.15,
		string.format("%s: observed %.3f%%, expected %.3f%%", id, observed, percent)
	)
end

-- Pity: a roll that reaches the limit can only give luck-scaled entries, and resets the counter.
local alwaysCommon = function()
	return 0 -- always lands on the first entry (bottle) unless pity filters it out
end
local entry, count = WeightedTable.rollWithPity(pile, alwaysCommon, 1, 10, 50)
assert(entry.id == "bottle" and count == 11, "below the limit the counter should go up")
entry, count = WeightedTable.rollWithPity(pile, alwaysCommon, 1, 49, 50)
assert(entry.id == "goldNecklace", "at the limit pity must force a luck-scaled entry, got " .. entry.id)
assert(count == 0, "pity counter should reset after a luck-scaled drop")

-- Bad input fails loudly instead of silently giving loot.
assert(not pcall(WeightedTable.pick, {}, rand), "empty table must error")
assert(not pcall(WeightedTable.pick, pile, rand, 0.5), "luck below 1 must error")

return nil
