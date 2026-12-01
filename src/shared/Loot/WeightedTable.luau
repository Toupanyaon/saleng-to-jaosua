--!strict
-- Weighted random pick for junk piles, crates and eggs. Call pick() only on the server.
-- `rand` returns a number in [0, 1): on the server pass `function() return rng:NextNumber() end`
-- with one Random.new() per server; in Lune tests pass a seeded generator.
--
-- Luck multiplies the weight of entries marked luckScaled (the rare ones), so luck x2 roughly
-- doubles rare chances while common items stay the same weight.
--
-- Pure module (no Roblox APIs) so Lune can test it.

export type Entry = {
	id: string,
	weight: number,
	luckScaled: boolean?,
}

local WeightedTable = {}

local function effectiveWeight(entry: Entry, luck: number): number
	if entry.luckScaled then
		return entry.weight * luck
	end
	return entry.weight
end

local function checkLuck(luck: number?): number
	local value = luck or 1
	assert(value == value and value >= 1 and value ~= math.huge, "luck must be a finite number >= 1")
	return value
end

function WeightedTable.pick(entries: { Entry }, rand: () -> number, luck: number?): Entry
	local l = checkLuck(luck)
	local total = 0
	for _, entry in entries do
		assert(entry.weight >= 0, "negative weight on " .. entry.id)
		total += effectiveWeight(entry, l)
	end
	assert(total > 0, "loot table has no weight")

	local roll = rand() * total
	for _, entry in entries do
		roll -= effectiveWeight(entry, l)
		if roll < 0 then
			return entry
		end
	end
	return entries[#entries] -- float rounding can leave roll at ~0 after the last entry
end

-- Roll with a pity counter. `pityCount` is how many rolls in a row gave no luckScaled entry.
-- When this roll would be number `pityLimit`, only luckScaled entries can come out.
-- Returns the entry and the new counter (0 after any luckScaled drop).
function WeightedTable.rollWithPity(
	entries: { Entry },
	rand: () -> number,
	luck: number?,
	pityCount: number,
	pityLimit: number
): (Entry, number)
	local count = pityCount + 1
	local entry
	if count >= pityLimit then
		local rarePool = {}
		for _, candidate in entries do
			if candidate.luckScaled then
				table.insert(rarePool, candidate)
			end
		end
		entry = WeightedTable.pick(if #rarePool > 0 then rarePool else entries, rand, luck)
	else
		entry = WeightedTable.pick(entries, rand, luck)
	end
	if entry.luckScaled then
		count = 0
	end
	return entry, count
end

-- Percent chance per entry id, for the odds panel that paid random items must show.
function WeightedTable.odds(entries: { Entry }, luck: number?): { [string]: number }
	local l = checkLuck(luck)
	local total = 0
	for _, entry in entries do
		total += effectiveWeight(entry, l)
	end
	local result: { [string]: number } = {}
	for _, entry in entries do
		result[entry.id] = if total > 0 then effectiveWeight(entry, l) / total * 100 else 0
	end
	return result
end

return WeightedTable
