--!strict
-- Collection-book sets (phase R4): every item in exactly one zone set or page, titles exist, and the rules.
local CollectionSets = require("../src/shared/Config/CollectionSets")
local Cosmetics = require("../src/shared/Config/Cosmetics")
local Events = require("../src/shared/Config/Events")
local Items = require("../src/shared/Config/Items")
local Multipliers = require("../src/shared/Economy/Multipliers")
local SetLogic = require("../src/shared/Collection/SetLogic")

assert(CollectionSets.BONUS == 0.1, "finished set: +10%")

local sets = SetLogic.all(CollectionSets, Events.list)
local setOf = SetLogic.setOfItem(sets)

-- Every normal item is in exactly one zone set; no set lists an unknown item.
local seen: { [string]: string } = {}
for _, set in sets do
	assert(#set.items > 0, set.id .. " is empty")
	local title = Cosmetics.byId[set.title]
	assert(title and title.kind == "title" and not title.buyable, set.id .. ": title must be a free title")
	assert(table.find(Cosmetics.order, set.title), set.id .. ": title missing from Cosmetics.order")
	for _, itemId in set.items do
		if set.event then
			assert(Events.itemById[itemId], set.id .. ": unknown event item " .. itemId)
		else
			assert(Items.byId[itemId], set.id .. ": unknown item " .. itemId)
		end
		assert(not seen[itemId], itemId .. " is in " .. tostring(seen[itemId]) .. " and " .. set.id)
		seen[itemId] = set.id
	end
end
for _, page in CollectionSets.pages do
	for _, itemId in page.items do
		assert(Items.byId[itemId], page.id .. ": unknown item " .. itemId)
		assert(not seen[itemId], itemId .. " is in " .. tostring(seen[itemId]) .. " and " .. page.id)
		seen[itemId] = page.id
		assert(setOf[itemId] == nil, itemId .. ": a page gives no sale bonus")
	end
end
for itemId in Items.byId do
	assert(seen[itemId], itemId .. " is in no set")
end
-- Every dated event has a set.
for _, event in Events.list do
	assert(CollectionSets.EVENT_TITLES[event.id], event.id .. " has no set title")
end

-- Progress and completion.
local temple
for _, set in sets do
	if set.id == "temple" then
		temple = set
	end
end
assert(temple, "temple set exists")
local found: { [string]: boolean } = {}
for i = 1, #temple.items - 1 do
	found[temple.items[i]] = true
end
local got, total = SetLogic.progress(temple, found)
assert(got == total - 1, "progress counts found items")
assert(#SetLogic.newlyDone({ temple }, found, {}, {}) == 0, "one missing: not done")
found[temple.items[#temple.items]] = true
local fresh = SetLogic.newlyDone({ temple }, found, {}, {})
assert(#fresh == 1 and fresh[1].id == "temple", "all found: done")
assert(#SetLogic.newlyDone({ temple }, found, {}, { temple = true }) == 0, "already rewarded: not again")

-- Event sets read the event index, not the main one.
local eventSet
for _, set in sets do
	if set.event then
		eventSet = set
	end
end
assert(eventSet, "songkran set exists")
local eventFound: { [string]: boolean } = {}
for _, itemId in eventSet.items do
	eventFound[itemId] = true
end
assert(#SetLogic.newlyDone({ eventSet }, eventFound, {}, {}) == 0, "event set ignores main index")
assert(#SetLogic.newlyDone({ eventSet }, {}, eventFound, {}) == 1, "event set uses event index")

-- Sale bonus: only for items of a done set, +10% through Multipliers.
local none = SetLogic.saleSources("brassLamp", setOf, {}, CollectionSets.BONUS)
assert(#none == 0, "set not done: no bonus")
local lamp = SetLogic.saleSources("brassLamp", setOf, { temple = true }, CollectionSets.BONUS)
assert(#lamp == 1 and lamp[1].id == "set:temple", "set done: one source")
local mult = Multipliers.compute(lamp :: any, "cash")
assert(math.abs(mult - 1.1) < 1e-9, "done set sells x1.1")
assert(#SetLogic.saleSources("can", setOf, { temple = true }, CollectionSets.BONUS) == 0, "other sets: no bonus")
