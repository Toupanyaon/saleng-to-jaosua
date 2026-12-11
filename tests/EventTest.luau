--!strict
local EventLogic = require("../src/shared/Events/EventLogic")
local Events = require("../src/shared/Config/Events")
local GameDay = require("../src/shared/Time/GameDay")
local Items = require("../src/shared/Config/Items")
local WeightedTable = require("../src/shared/Loot/WeightedTable")

local songkran = Events.list[1]
assert(songkran.id == "songkran2027", "Songkran is the first event")

-- Midnight Thai time is 17:00 UTC the day before. 2027-04-10 00:00 +07 = 1807290000.
local START = 1807290000
local DAY = 86400
assert(GameDay.index(START) == GameDay.fromDate(2027, 4, 10), "start date matches the clock")

local function statusAt(time: number): (string, number)
	return EventLogic.status(songkran, GameDay.index(time), GameDay.fromDate)
end
assert(statusAt(START - 1) == "soon", "one second before 10 April (Thai) it has not started")
local on, left = statusAt(START)
assert(on == "on" and left == 10, "10 April: running, 10 more days")
on, left = statusAt(START + 11 * DAY - 1)
assert(on == "on" and left == 0, "the last second of 20 April still counts")
assert(statusAt(START + 11 * DAY) == "over", "over at midnight on 21 April")
assert(EventLogic.current(Events.list, GameDay.index(START - 1), GameDay.fromDate) == nil, "no event yet")
assert(EventLogic.current(Events.list, GameDay.index(START), GameDay.fromDate) == songkran, "Songkran is on")

-- 3% of digs, split 60/30/10.
local state = 12345
local function rand(): number
	state = (state * 16807) % 2147483647
	return state / 2147483647
end
local counts: { [string]: number } = {}
local DIGS = 200_000
local found = 0
for _ = 1, DIGS do
	local item = EventLogic.roll(songkran.items, songkran.pileBonus, rand, WeightedTable.pick :: any)
	if item then
		found += 1
		counts[item.id] = (counts[item.id] or 0) + 1
	end
end
assert(math.abs(found / DIGS - 0.03) < 0.003, "about 3% of digs give an event item")
assert(math.abs(counts.silverBowl / found - 0.6) < 0.03, "silver bowl about 60%")
assert(math.abs(counts.bigWaterGun / found - 0.3) < 0.03, "water gun about 30%")
assert(math.abs(counts.jasmineGarland / found - 0.1) < 0.03, "garland about 10%")

-- Config: unique ids, and no clash with normal items.
local seen: { [string]: boolean } = {}
for _, event in Events.list do
	local first = GameDay.fromDate(event.startDate[1], event.startDate[2], event.startDate[3])
	local last = GameDay.fromDate(event.endDate[1], event.endDate[2], event.endDate[3])
	assert(first <= last, event.id .. " ends before it starts")
	for _, item in event.items do
		assert(not seen[item.id] and not Items.byId[item.id], item.id .. " is already an item")
		seen[item.id] = true
		assert(Events.itemById[item.id] == item, item.id .. " lookup")
	end
end

return nil
