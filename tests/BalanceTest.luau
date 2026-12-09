--!strict
-- Simulates real digging (with pity) for each pile and prints the economy, so balance changes
-- are judged by numbers. Fails only on things that would clearly break the game.
local Items = require("../src/shared/Config/Items")
local LootTables = require("../src/shared/Config/LootTables")
local WeightedTable = require("../src/shared/Loot/WeightedTable")

local function seeded(seed: number): () -> number
	local state = seed
	return function()
		state = (state * 16807) % 2147483647
		return state / 2147483647
	end
end

local function valueOfFind(entryId: string, rand: () -> number): number
	if entryId == Items.SAFE_ID then
		local inner = WeightedTable.pick(LootTables.safe, rand)
		return Items.byId[inner.id].value
	end
	return Items.byId[entryId].value
end

local DIGS = 100000
local pileOrder = { "household", "market", "electronics", "nightMarket", "templeDistrict", "truck" }
for _, pileType in pileOrder do
	local pile = LootTables.piles[pileType]
	local rand = seeded(4242)
	local pity = 0
	local values = table.create(DIGS, 0)
	local rareCount, legendaryCount, longestDry, dry = 0, 0, 0, 0
	for i = 1, DIGS do
		local entry
		entry, pity = WeightedTable.rollWithPity(pile.entries, rand, 1, pity, LootTables.PITY_LIMIT)
		values[i] = valueOfFind(entry.id, rand)
		if entry.luckScaled then
			rareCount += 1
			dry = 0
		else
			dry += 1
			longestDry = math.max(longestDry, dry)
		end
		if Items.byId[entry.id].rarity == "Legendary" then
			legendaryCount += 1
		end
	end

	local sum = 0
	for _, v in values do
		sum += v
	end
	table.sort(values)
	local mean = sum / DIGS
	local median = values[DIGS // 2]

	print(
		string.format(
			"  %-12s mean %7.1f/dig  median %4d  rare+ %5.2f%%  legendary %5.3f%%  longest dry %d",
			pileType,
			mean,
			median,
			rareCount / DIGS * 100,
			legendaryCount / DIGS * 100,
			longestDry
		)
	)

	assert(longestDry < LootTables.PITY_LIMIT, pileType .. ": pity failed to stop a dry streak")
	assert(median > 0, pileType .. ": median dig is worth nothing")
end

return nil
