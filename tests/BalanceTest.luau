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

-- Playtime targets (docs/plan/claude-code-prompt.md 4.6) for a free player with no boosts.
local Empire = require("../src/shared/Config/Empire")
local Progression = require("./Progression")
local events = Progression.simulate(40)
local function at(name: string): string
	local hours = Progression.timeOf(events, name)
	if not hours then
		return "ไม่ถึงใน 40 ชม."
	end
	return if hours < 1 then string.format("%.1f นาที", hours * 60) else string.format("%.1f ชม.", hours)
end
print("  playtime targets (free player, model in tests/Progression.luau):")
print(
	string.format(
		"    ไม้เขี่ย          %-14s เป้า <= 2 นาที",
		at("ไม้เขี่ย")
	)
)
print(string.format("    สิบล้อ            %-14s เป้า 6-8 ชม.", at("สิบล้อ")))
local targets = { 10, 18, 30 }
for level = 1, 3 do
	local name = "อาณาจักร " .. Empire.levels[level + 1].name
	print(
		string.format(
			"    อาณาจักร ระดับ %d   %-14s เป้า ~%d ชม.",
			level,
			at(name),
			targets[level]
		)
	)
end
local perWorker = Progression.workerIncomePerHour()
for n = 1, #Empire.WORKER_PRICES do
	local payback = Empire.workerPrice(n) / perWorker
	print(
		string.format(
			"    ลูกน้องคนที่ %d      คืนทุน %.2f ชม. (฿%d/ชม. ขายที่ลาน)",
			n,
			payback,
			perWorker
		)
	)
	assert(payback <= 2, "worker " .. n .. " takes more than 2 hours to pay back")
end

return nil
