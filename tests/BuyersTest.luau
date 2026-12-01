--!strict
-- Every sellable item must have somewhere to sell, and rare goods must need a trip.
local Buyers = require("../src/shared/Config/Buyers")
local Items = require("../src/shared/Config/Items")

-- Order and ids agree.
for _, buyerId in Buyers.order do
	local buyer = Buyers.byId[buyerId]
	assert(buyer and buyer.id == buyerId, "Buyers.order lists unknown buyer " .. buyerId)
	for itemId, factor in buyer.prices do
		assert(Items.byId[itemId], string.format("%s buys unknown item %q", buyerId, itemId))
		assert(factor > 0, string.format("%s: price factor for %s must be > 0", buyerId, itemId))
	end
end
assert(Buyers.byId[Buyers.DEFAULT_ID], "DEFAULT_ID must be a buyer")

-- Every item except the safe (opened on the spot) can be sold somewhere.
for itemId in Items.byId do
	if itemId ~= Items.SAFE_ID then
		local buyerId = Buyers.bestFor(itemId)
		assert(buyerId, "nobody buys " .. itemId)
	end
end

-- Epic and Legendary goods are refused at the shop next to spawn: they need a trip.
for itemId, item in Items.byId do
	if Items.RARITY_ORDER[item.rarity] >= Items.RARITY_ORDER.Epic and itemId ~= Items.SAFE_ID then
		assert(
			Buyers.factor(Buyers.DEFAULT_ID, itemId) == nil,
			itemId .. " is " .. item.rarity .. " and should not sell at the spawn shop"
		)
	end
end

-- bestFor picks the highest factor.
local bestId, bestFactor = Buyers.bestFor("oldBicycle")
assert(bestId == "antiqueShop" and bestFactor == 1.2, "oldBicycle sells best at the antique shop")
assert(Buyers.factor("goldShop", "can") == nil, "the gold shop refuses cans")
assert(Buyers.factor("unknownShop", "can") == nil, "unknown buyer refuses everything")

return nil
