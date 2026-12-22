--!strict
local DayNight = require("../src/shared/Time/DayNight")
local DayNightConfig = require("../src/shared/Config/DayNight")
local DevProducts = require("../src/shared/Config/DevProducts")
local House = require("../src/shared/Config/House")
local LootTables = require("../src/shared/Config/LootTables")
local Multipliers = require("../src/shared/Economy/Multipliers")
local WeightedTable = require("../src/shared/Loot/WeightedTable")
local WorkerLogic = require("../src/shared/House/WorkerLogic")
local Zones = require("../src/shared/Config/Zones")

-- Config: every zone has a work speed, every worker slot a price, levels grow.
for zoneId in Zones.byId do
	assert(House.SECONDS_PER_ITEM[zoneId], zoneId .. ": no SECONDS_PER_ITEM")
end
assert(House.SECONDS_PER_ITEM.community == 20, "community 20 s")
assert(House.SECONDS_PER_ITEM.nightMarket == 26, "night market 26 s")
assert(House.SECONDS_PER_ITEM.temple == 32, "temple 32 s")
assert(House.WORKER_LUCK == 0.5, "workers have half luck")
local top = House.levels[#House.levels]
assert(#House.WORKER_PRICES == top.rooms + House.EXTRA_ROOMS, "a price for every room, extra rooms too")
-- R3 S5: the extra-rooms pass and worker coffee.
assert(WorkerLogic.maxWorkers(1, true, House.EXTRA_ROOMS, #House.WORKER_PRICES) == 3, "shack + pass = 3 workers")
assert(WorkerLogic.maxWorkers(top.rooms, true, House.EXTRA_ROOMS, #House.WORKER_PRICES) == 12, "mansion + pass = 12")
local coffee: Multipliers.Source =
	{ id = "product:workerCoffee", stat = "afkIncome", kind = "mult", value = DevProducts.COFFEE_AFK }
local lek: Multipliers.Source = { id = "villager:uncleLek", stat = "afkIncome", kind = "add", value = 0.25 }
assert(Multipliers.compute({ coffee, lek }, "afkIncome") == 2.5, "coffee doubles what friendship gives")
assert(Multipliers.compute({ coffee, lek }, "cash") == 1, "coffee changes nothing else")
assert(WorkerLogic.working(true, 1) and not WorkerLogic.working(true, 0), "coffee keeps workers up at night")
for i, level in House.levels do
	assert(level.level == i - 1, "levels in order")
	if i > 1 then
		local before = House.levels[i - 1]
		assert(
			level.cost > before.cost and level.rooms > before.rooms and level.storage > before.storage,
			"levels grow"
		)
	end
end
for i = 2, #House.WORKER_PRICES do
	assert(House.WORKER_PRICES[i] > House.WORKER_PRICES[i - 1], "worker prices rise")
end
assert(WorkerLogic.maxWorkers(10, false, 2, 12) == 10, "mansion holds 10")
assert(WorkerLogic.maxWorkers(10, true, 2, 12) == 12, "extra rooms: 12")
assert(WorkerLogic.maxWorkers(1, true, 2, 12) == 3, "extra rooms work in the shack too")

-- Rate: one item every 20 s in the community, faster with afkIncome.
local made, left = 0, 0
for _ = 1, 600 do
	local got
	got, left = WorkerLogic.produce(left, 1, 20, 1)
	made += got
end
assert(made == 30, "10 minutes in the community = 30 items, got " .. made)
assert(WorkerLogic.produce(0, 26, 26, 1) == 1, "night market: one per 26 s")
assert(WorkerLogic.produce(0, 16, 32, 2) == 1, "afkIncome x2 halves the time")
assert(WorkerLogic.produce(0.5, 0, 20, 1) == 0, "no time, no items")
local _, kept = WorkerLogic.produce(0.25, 0, 20, 1)
assert(kept == 0.25, "progress is kept")

-- Luck 0.5: Rare+ weights halve, common weights stay.
local pile = {
	{ id = "bottle", weight = 90 },
	{ id = "fan", weight = 10, luckScaled = true },
}
local half = WorkerLogic.withLuck(pile, House.WORKER_LUCK)
assert(half[1].weight == 90 and half[2].weight == 5, "rare weight halves")
assert(pile[2].weight == 10, "the original table is unchanged")
local odds = WeightedTable.odds(half)
assert(math.abs(odds.fan - 500 / 95) < 1e-9, "rare chance 5/95")
local fans = 0
local seed = 7
local function rand(): number
	seed = (seed * 16807) % 2147483647
	return seed / 2147483647
end
for _ = 1, 20000 do
	if WeightedTable.pick(half, rand).id == "fan" then
		fans += 1
	end
end
assert(math.abs(fans / 20000 - 5 / 95) < 0.01, "rolled rare rate about 5.3%, got " .. fans / 200 .. "%")
-- Every real pile still has something left to find at luck 0.5.
for pileType, def in LootTables.piles do
	local total = 0
	for _, entry in WorkerLogic.withLuck(def.entries, House.WORKER_LUCK) do
		total += entry.weight
	end
	assert(total > 0, pileType .. ": no weight")
end

-- Choosing piles and zones.
local ev = { household = 5, electronics = 9, market = 20, nightMarket = 30, templeDistrict = 60 }
local function evOf(pileType: string): number
	return ev[pileType] or 0
end
assert(WorkerLogic.bestPileType({ "household", "electronics" }, evOf) == "electronics", "best pile in the zone")
assert(WorkerLogic.evPerDig(pile, 1, function(id)
	return if id == "fan" then 100 else 1
end) == (90 + 1000) / 100, "value per dig")
local unlocked = { community = true, nightMarket = true }
local perSecond = function(zoneId: string): number
	local best = WorkerLogic.bestPileType(Zones.byId[zoneId].piles, evOf) :: string
	return evOf(best) / House.SECONDS_PER_ITEM[zoneId]
end
assert(WorkerLogic.autoZone(Zones.order, unlocked, perSecond) == "nightMarket", "auto: night market (30/26 > 9/20)")
assert(WorkerLogic.autoZone(Zones.order, { community = true }, perSecond) == "community", "auto: only community")
unlocked.temple = true
assert(WorkerLogic.autoZone(Zones.order, unlocked, perSecond) == "temple", "auto: temple (60/32)")
assert(WorkerLogic.zoneOf("", unlocked, "temple") == "temple", "empty choice = auto")
assert(WorkerLogic.zoneOf("community", unlocked, "temple") == "community", "player's choice")
assert(WorkerLogic.zoneOf("nightMarket", { community = true }, "community") == "community", "locked choice = auto")

local spots = {
	community = {
		{ id = "h1", pileType = "household" },
		{ id = "e2", pileType = "electronics" },
		{ id = "e1", pileType = "electronics" },
	},
}
local piles = WorkerLogic.assignPiles({ "community", "community", "community", "community" }, spots, evOf)
assert(piles[1] == "e1" and piles[2] == "e2", "best pile type first, one worker per pile")
assert(piles[3] == "h1", "then the next pile")
assert(piles[4] == "e1", "all taken: share the best")
piles = WorkerLogic.assignPiles({ "community", "temple" }, spots, evOf, { e1 = true })
assert(piles[1] == "e2", "no path to e1: next one")
assert(piles[2] == nil, "no piles known in that zone")

-- Where finds go, and sleeping.
assert(WorkerLogic.destination(0) == "house" and WorkerLogic.destination(1) == "empire", "house until the yard")
assert(not WorkerLogic.working(true, 0), "workers sleep at night")
assert(WorkerLogic.working(true, 30), "coffee keeps them awake")
assert(WorkerLogic.working(false, 0), "they work by day")

-- Offline: half rate, at most 8 hours back, daytime only.
local C, D = DayNightConfig.CYCLE, DayNightConfig.DAY_SECONDS
local function days(from: number, to: number): number
	return DayNight.daySecondsBetween(from, to, C, D)
end
local cap, rate = House.OFFLINE_CAP_SECONDS, House.OFFLINE_RATE
local base = 1_700_000_400 -- start of a day
assert(WorkerLogic.offlineSeconds(base, 0, cap, rate, days) == 0, "never seen")
assert(WorkerLogic.offlineSeconds(base, base + 10, cap, rate, days) == 0, "clock went back")
assert(WorkerLogic.offlineSeconds(base + 600, base, cap, rate, days) == 300, "10 minutes of day = 5 minutes")
assert(WorkerLogic.offlineSeconds(base + 1200, base, cap, rate, days) == 420, "a full cycle: 14 min day / 2")
assert(WorkerLogic.offlineSeconds(base + 1200, base + 840, cap, rate, days) == 0, "away only at night: nothing")
local week = WorkerLogic.offlineSeconds(base + 7 * 86400, base, cap, rate, days)
assert(week == 24 * 840 * 0.5, "capped at 8 hours (24 cycles) of which daytime counts, got " .. week)
assert(WorkerLogic.offlineItems(420, 20) == 21, "items = floor(seconds / per item)")
assert(WorkerLogic.offlineItems(419, 20) == 20, "rounded down")
-- 8 hours away in the community: 24 x 840 x 0.5 / 20 = 504 items per worker.
assert(WorkerLogic.offlineItems(week, House.SECONDS_PER_ITEM.community) == 504, "8 hours = 504 items")

return nil
