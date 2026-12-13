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
local Achievements = require("../src/shared/Config/Achievements")
local Empire = require("../src/shared/Config/Empire")
local Progression = require("./Progression")
local Upgrades = require("../src/shared/Config/Upgrades")

local Zones = require("../src/shared/Config/Zones")

local events = Progression.simulate(75)
local function minutes(m: number): number
	return m / 60
end
-- docs/plan/fun-plan-r2.md R1: the first hours spread out, hour 8 onward unchanged.
local targets: { { name: string, hours: number } } = {
	{ name = Upgrades.vehicle("motorSaleng").name, hours = minutes(6) },
	{ name = Upgrades.tool("tongs").name, hours = minutes(10) },
	{ name = "โซน" .. Zones.byId.nightMarket.name, hours = minutes(15) },
	{ name = Upgrades.bag("bigSack").name, hours = minutes(20) },
	{ name = Upgrades.vehicle("pickup").name, hours = minutes(30) },
	{ name = "โซน" .. Zones.byId.temple.name, hours = minutes(45) },
	{ name = Upgrades.bag("giantSack").name, hours = minutes(55) },
	{ name = Upgrades.vehicle("sixWheeler").name, hours = minutes(75) },
	{ name = Upgrades.vehicle("craneTruck").name, hours = 2.5 },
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
local stickHours = Progression.timeOf(events, Upgrades.tool("stick").name)
assert(stickHours and stickHours <= minutes(2), "the first tool must come within 2 minutes")
-- R3 (docs/plan/r3-claude-code-prompt.md 4.1): night makes the first hours faster, so only the
-- crane truck onward must stay within 25% of the target; earlier rows are printed for reference
-- (the "something new every 20 minutes" rule below still holds them together).
local strictFrom = Upgrades.vehicle("craneTruck").name
local strict = false
for _, target in targets do
	local hours = Progression.timeOf(events, target.name)
	assert(hours, target.name .. ": not reached in 75 hours")
	strict = strict or target.name == strictFrom
	print(
		string.format(
			"    %6.2f h  (target %5.2f)%s  %s",
			hours,
			target.hours,
			if strict then "" else " ~",
			target.name
		)
	)
	assert(
		not strict or (hours <= target.hours * 1.25 and hours >= target.hours * 0.75),
		string.format("%s: reached at %.1f h, target %.1f h", target.name, hours, target.hours)
	)
end

-- Something new (an upgrade, a zone, an empire level or an achievement) at least every 20 minutes
-- in the first 3 hours and every 45 minutes up to hour 12. Workers don't count, and neither do the
-- first epic and legendary finds: those depend on luck.
local luckBased = {
	["🏆 " .. Achievements.byId.firstEpic.name] = true,
	["🏆 " .. Achievements.byId.firstLegend.name] = true,
}
print("  new things, first 12 hours (minutes):")
local last = 0
for _, event in events do
	local t = event.hours * 60
	if last >= 12 * 60 then
		break
	end
	if not string.find(event.name, "ลูกน้อง", 1, true) and not luckBased[event.name] then
		-- The 20-minute rule covers windows inside the first 3 hours, the 45-minute rule the rest.
		local deadline = if last + 20 <= 180 then last + 20 else math.max(last, 180) + 45
		print(string.format("    %6.1f  +%5.1f  %s", t, t - last, event.name))
		assert(t <= deadline, string.format("nothing new between %.1f and %.1f minutes (%s)", last, t, event.name))
		last = t
	end
end
assert(#Achievements.list >= 25, "about 30 achievements")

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
