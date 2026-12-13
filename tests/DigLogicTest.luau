--!strict
local Buyers = require("../src/shared/Config/Buyers")
local DigFun = require("../src/shared/Config/DigFun")
local DigLogic = require("../src/shared/Dig/DigLogic")
local WeightedTable = require("../src/shared/Loot/WeightedTable")

-- Config sanity.
assert(DigFun.COMBO_WINDOW > 0 and DigFun.COMBO_EVERY >= 2 and DigFun.COMBO_LUCK >= 1, "combo numbers")
assert(DigFun.DOUBLE_CHANCE > 0 and DigFun.DOUBLE_CHANCE < 1, "double chance")
assert(DigFun.SURPRISE_CHANCE > 0 and DigFun.SURPRISE_CHANCE < 1, "surprise chance")
assert(DigFun.LUCKY_LUCK >= 1 and DigFun.LUCKY_SECONDS < DigFun.LUCKY_INTERVAL, "lucky pile numbers")
assert(Buyers.byId[DigFun.DOUBLE_BUYER], "double-dig buyer exists")
local ids = {}
for _, s in DigFun.surprises do
	ids[s.id] = true
end
assert(ids.cat and ids.banknote and ids.pigeons, "three surprises")

-- Combo: a run of digs 3 s apart. Dig 11 follows the 10th, so it is a big roll; so is dig 21.
local count, last = 0, nil :: number?
local bigAt = {}
for i = 1, 25 do
	local now = i * 3
	local big
	count, big = DigLogic.comboStep(count, last, now, DigFun.COMBO_WINDOW, DigFun.COMBO_EVERY)
	last = now
	assert(count == i, "combo counts up")
	if big then
		table.insert(bigAt, i)
	end
end
assert(#bigAt == 2 and bigAt[1] == 11 and bigAt[2] == 21, "big rolls after digs 10 and 20")

-- A gap longer than the window starts over, and the big roll is lost.
local c, big = DigLogic.comboStep(10, 0, 4.5, 4, 10)
assert(c == 1 and not big, "broken combo starts at 1")
c, big = DigLogic.comboStep(10, 0, 4, 4, 10)
assert(c == 11 and big, "exactly at the window still counts")
c, big = DigLogic.comboStep(0, nil, 100, 4, 10)
assert(c == 1 and not big, "first dig")

-- Loading within the window restarts it; after the window it changes nothing.
assert(DigLogic.keepAlive(10, 13, 4) == 13, "load keeps the combo")
assert(DigLogic.keepAlive(10, 15, 4) == 10, "late load does not revive it")
assert(DigLogic.keepAlive(nil, 15, 4) == nil, "no combo, nothing to keep")
c = DigLogic.comboStep(5, DigLogic.keepAlive(10, 13, 4), 16.5, 4, 10)
assert(c == 6, "dig after a load continues the combo")
assert(DigLogic.expired(10, 14.1, 4) and not DigLogic.expired(10, 14, 4), "expiry")

-- Chance rolls follow rand.
assert(DigLogic.roll(function()
	return 0.049
end, 0.05))
assert(not DigLogic.roll(function()
	return 0.05
end, 0.05))

-- Average pile value.
local avg = DigLogic.averageValue({ { id = "a", weight = 3 }, { id = "b", weight = 1 } }, function(id)
	return if id == "a" then 10 else 50
end)
assert(math.abs(avg - 20) < 1e-9, "weighted average")

-- One lucky pile per zone; empty zones skipped; every candidate reachable.
local seen = {}
local seq = { 0, 0.5, 0.999 }
for _, r in seq do
	local picks = DigLogic.pickPerGroup({ a = { "a1", "a2", "a3" }, b = { "b1" }, c = {} }, function()
		return r
	end)
	assert(#picks == 2, "one pick per non-empty zone")
	for _, p in picks do
		seen[p] = true
	end
end
assert(seen.a1 and seen.a2 and seen.a3 and seen.b1, "all candidates can be picked")

-- Expected extra cash: 5% of an item plus 3% of (cat 5x avg + ฿20 + 0) / 3.
local extra = DigLogic.expectedExtra(100, 40, DigFun)
local want = DigFun.DOUBLE_CHANCE * 100
	+ DigFun.SURPRISE_CHANCE * (DigFun.CAT_PILE_MULT * 40 + DigFun.BANKNOTE_CASH) / 3
assert(math.abs(extra - want) < 1e-9, "expected extra cash")

-- The surprise table works with WeightedTable and gives each about a third.
math.randomseed(7)
local hits = { cat = 0, banknote = 0, pigeons = 0 }
for _ = 1, 30000 do
	local s = WeightedTable.pick(DigFun.surprises :: any, math.random)
	hits[s.id] += 1
end
for id, n in hits do
	assert(math.abs(n / 30000 - 1 / 3) < 0.02, id .. " about a third")
end -- Dig time with the digSpeed multiplier (R3 night: 0.8).
assert(DigLogic.digTime(1.5, 1) == 1.5, "speed 1 keeps the tool time")
assert(math.abs(DigLogic.digTime(1.6, 0.8) - 2) < 1e-9, "night: 1.6 s / 0.8 = 2 s")
assert(DigLogic.digTime(1.5, 0) == 1.5, "a bad speed falls back to the tool time")

return nil
