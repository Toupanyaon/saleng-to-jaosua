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

-- The two-month path (docs/GAME_DESIGN.md): a free player with no boosts, one hour a day, so hours
-- of play read as days. Fails when a price change moves a milestone far from its target.
local Empire = require("../src/shared/Config/Empire")
local Progression = require("./Progression")
local Upgrades = require("../src/shared/Config/Upgrades")

local events = Progression.simulate(75)
local targets: { { name: string, hours: number } } = {
	{ name = Upgrades.tool("stick").name, hours = 2 / 60 },
	{ name = Upgrades.vehicle("craneTruck").name, hours = 1.5 },
	{ name = Upgrades.vehicle("tenWheeler").name, hours = 8 },
	{ name = "อาณาจักร " .. Empire.level(1).name, hours = 12 },
	{ name = "อาณาจักร " .. Empire.level(2).name, hours = 18 },
	{ name = Upgrades.vehicle("trailerTruck").name, hours = 25 },
	{ name = "อาณาจักร " .. Empire.level(3).name, hours = 32 },
	{ name = "อาณาจักร " .. Empire.level(4).name, hours = 42 },
	{ name = Upgrades.vehicle("jaosuaTruck").name, hours = 51 },
	{ name = "อาณาจักร " .. Empire.level(5).name, hours = 60 },
}
print("  two-month path (hours of play; one hour a day = days):")
for _, target in targets do
	local hours = Progression.timeOf(events, target.name)
	assert(hours, target.name .. ": not reached in 75 hours")
	print(string.format("    %6.2f h  (target %5.2f)  %s", hours, target.hours, target.name))
	assert(
		hours <= target.hours * 1.25 and hours >= target.hours * 0.75,
		string.format("%s: reached at %.1f h, target %.1f h", target.name, hours, target.hours)
	)
end

-- A worker pays for itself within 2 hours of play, at the level that first allows hiring it.
local everywhere = { community = true, nightMarket = true, temple = true }
for n = 1, #Empire.WORKER_PRICES do
	for _, level in Empire.levels do
		if level.maxWorkers >= n then
			local payback = Empire.workerPrice(n) / Progression.workerIncomePerHour(level.level, everywhere)
			assert(payback <= 2, string.format("worker %d takes %.1f hours to pay back", n, payback))
			break
		end
	end
end

-- Every zone's own pile must beat what players could already dig before paying to get in.
local function digValue(pileType: string): number
	return Progression.evPerDig(LootTables.piles[pileType].entries, 1, everywhere)
end
assert(digValue("nightMarket") > digValue("electronics"), "the night market pile must beat the free ones")
assert(digValue("templeDistrict") > digValue("nightMarket"), "the temple pile must beat the night market")

return nil
