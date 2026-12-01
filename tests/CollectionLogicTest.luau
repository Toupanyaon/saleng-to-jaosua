--!strict
local CollectionLogic = require("../src/shared/Collection/CollectionLogic")
local Items = require("../src/shared/Config/Items")

-- encode/decode round trip, sorted, ignores false entries.
local encoded = CollectionLogic.encode({ goldBar = true, can = true, oldFan = false })
assert(encoded == "can,goldBar", "unexpected encoding: " .. encoded)
local decoded = CollectionLogic.decode(encoded)
assert(decoded.can and decoded.goldBar and not decoded.oldFan, "decode should restore the found set")
assert(next(CollectionLogic.decode("")) == nil, "empty text means nothing found")

-- Sections over the real item list.
local order = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local sections, found, total = CollectionLogic.sections(Items.byId, order, { can = true, goldBar = true })
local itemCount = 0
for _ in Items.byId do
	itemCount += 1
end
assert(total == itemCount, string.format("total should be every item (%d), got %d", itemCount, total))
assert(found == 2, "two items were found")
assert(#sections == 5, "one section per rarity")
assert(sections[1].rarity == "Common" and sections[5].rarity == "Legendary", "sections follow the given order")
assert(sections[1].found == 1 and sections[5].found == 1, "found counts land in the right sections")
-- Within a section, cheapest first.
local commons = sections[1].ids
for i = 2, #commons do
	assert(Items.byId[commons[i - 1]].value <= Items.byId[commons[i]].value, "common items should be sorted by value")
end

return nil
