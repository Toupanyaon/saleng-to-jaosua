--!strict
local Buyers = require("../src/shared/Config/Buyers")
local Daily = require("../src/shared/Config/Daily")
local DailyLogic = require("../src/shared/Daily/DailyLogic")

-- Known FNV-1a values.
assert(DailyLogic.hash("") == 2166136261, "FNV-1a of empty string")
assert(DailyLogic.hash("a") == 0xE40C292C, "FNV-1a of 'a'")
assert(DailyLogic.hash("foobar") == 0xBF9CF968, "FNV-1a of 'foobar'")

local function accepted(buyerId: string): { string }
	local ids = {}
	for itemId in Buyers.byId[buyerId].prices do
		table.insert(ids, itemId)
	end
	table.sort(ids)
	return ids
end

-- Over 60 days: every factor is in range on a 0.05 grid, each shop has exactly one hot item.
for day = 20400, 20460 do
	for _, buyerId in Buyers.order do
		local list = accepted(buyerId)
		local hot = 0
		for _, itemId in list do
			local f = DailyLogic.priceFactor(day, buyerId, itemId, list, Daily)
			if f == Daily.PRICE_HOT then
				hot += 1
			else
				assert(f >= Daily.PRICE_MIN - 1e-9 and f <= Daily.PRICE_MAX + 1e-9, "factor out of range: " .. f)
				local steps = (f - Daily.PRICE_MIN) / Daily.PRICE_STEP
				assert(math.abs(steps - math.floor(steps + 0.5)) < 1e-6, "factor not on the 0.05 grid: " .. f)
			end
			assert(
				f == DailyLogic.priceFactor(day, buyerId, itemId, list, Daily),
				"same inputs must give the same price"
			)
		end
		assert(hot == 1, string.format("%s should have exactly one hot item on day %d, got %d", buyerId, day, hot))
	end
end

-- Prices change from day to day (not frozen).
local list = accepted("scrapShop")
local changed = false
for _, itemId in list do
	if
		DailyLogic.priceFactor(20400, "scrapShop", itemId, list, Daily)
		~= DailyLogic.priceFactor(20401, "scrapShop", itemId, list, Daily)
	then
		changed = true
	end
end
assert(changed, "at least one price should differ between two days")

-- Login streak.
local can, nextDay = DailyLogic.streakStatus(0, 0, 100, 7)
assert(can and nextDay == 1, "first ever login is streak day 1")
can, nextDay = DailyLogic.streakStatus(3, 99, 100, 7)
assert(can and nextDay == 4, "logging in the next day continues the streak")
can, nextDay = DailyLogic.streakStatus(3, 98, 100, 7)
assert(can and nextDay == 1, "missing a day restarts at day 1")
can, nextDay = DailyLogic.streakStatus(3, 100, 100, 7)
assert(not can and nextDay == 3, "already claimed today")
can, nextDay = DailyLogic.streakStatus(7, 99, 100, 7)
assert(can and nextDay == 1, "after day 7 the streak starts over")

-- Quest picks: deterministic, distinct, eligible only.
local ids = {}
for _, q in Daily.QUESTS do
	table.insert(ids, q.id)
end
local function all(): boolean
	return true
end
local a = DailyLogic.pickQuests(12345, 20400, ids, all, 3)
local b = DailyLogic.pickQuests(12345, 20400, ids, all, 3)
assert(#a == 3, "three quests a day")
assert(a[1] == b[1] and a[2] == b[2] and a[3] == b[3], "same player and day get the same quests")
assert(a[1] ~= a[2] and a[2] ~= a[3] and a[1] ~= a[3], "no duplicate quests")
local noAntique = DailyLogic.pickQuests(12345, 20400, ids, function(id)
	return id ~= "sellAntique"
end, 3)
for _, id in noAntique do
	assert(id ~= "sellAntique", "ineligible quests are never picked")
end
local differs = false
for day = 20400, 20410 do
	local q = DailyLogic.pickQuests(12345, day, ids, all, 3)
	if q[1] ~= a[1] or q[2] ~= a[2] or q[3] ~= a[3] then
		differs = true
	end
end
assert(differs, "quests should change across days")

-- Config sanity.
assert(#Daily.REWARDS == 7, "seven login rewards")
for _, q in Daily.QUESTS do
	assert(Daily.NPCS[q.npc], q.id .. " has an unknown NPC")
	assert(q.target > 0, q.id .. " needs a positive target")
end

return nil
