--!strict
-- Rotating server events (phase R3): config, item categories and the pure rules.
local Buyers = require("../src/shared/Config/Buyers")
local Items = require("../src/shared/Config/Items")
local ServerEventLogic = require("../src/shared/Events/ServerEventLogic")
local ServerEvents = require("../src/shared/Config/ServerEvents")

-- Config matches the plan.
assert(ServerEvents.INTERVAL == 600 and ServerEvents.INTERVAL_STUDIO == 120, "event every 10 min (Studio 2)")
assert(#ServerEvents.kinds == 3, "three kinds of event")
assert(ServerEvents.DEALER_SECONDS == 180 and ServerEvents.RAIN_SECONDS == 180, "dealer and rain last 3 min")
assert(ServerEvents.DEALER_MULT == 2, "dealer pays x2")
assert(ServerEvents.RAIN_LUCK == 1.3 and ServerEvents.RAIN_SPEED == 0.85, "rain: luck x1.3, vehicles 15% slower")

-- The dealer is a live buyer outside the regular shop list.
local dealer = Buyers.byId[ServerEvents.DEALER_BUYER]
assert(dealer and dealer.live, "dealer van buyer exists and is live")
for _, buyerId in Buyers.order do
	assert(buyerId ~= ServerEvents.DEALER_BUYER, "dealer must not be a regular shop")
end

-- Every item has a known category, and each dealer category has items some shop buys.
for itemId, item in Items.byId do
	assert(item.category, itemId .. " has no category")
	assert(ServerEvents.CATEGORY_NAMES[item.category], itemId .. ": unknown category " .. tostring(item.category))
end
for _, category in ServerEvents.DEALER_CATEGORIES do
	local count = 0
	for itemId, item in Items.byId do
		if item.category == category and not item.factory and Buyers.bestFor(itemId) then
			count += 1
		end
	end
	assert(count >= 3, category .. " should have at least 3 sellable items, has " .. count)
end

-- pickNext never repeats the last kind and reaches every other kind.
math.randomseed(11)
local last: string? = nil
local seen: { [string]: number } = {}
for _ = 1, 3000 do
	local kind = ServerEventLogic.pickNext(ServerEvents.kinds, last, math.random)
	assert(kind ~= last, "same event twice in a row: " .. kind)
	seen[kind] = (seen[kind] or 0) + 1
	last = kind
end
for _, kind in ServerEvents.kinds do
	assert((seen[kind] or 0) > 800, kind .. " picked too rarely: " .. tostring(seen[kind]))
end
assert(ServerEventLogic.pickNext({ "a" }, "a", math.random) == "a", "single kind still runs")
assert(ServerEventLogic.pickNext({ "a", "b" }, "a", function()
	return 0.999999
end) == "b", "rand near 1 stays in range")

-- Dealer prices: only the chosen category, best factor x mult, no factory goods, nothing nobody buys.
local fakeItems = {
	fan = { category = "electronics" },
	tv = { category = "electronics" },
	coil = { category = "electronics", factory = true },
	clock = { category = "antique" },
	junk = { category = "electronics" },
}
local best = { fan = 0.25, tv = 1, coil = 1, clock = 1 }
local prices = ServerEventLogic.dealerPrices("electronics", fakeItems, function(id)
	return best[id]
end, 2)
assert(prices.fan == 0.5 and prices.tv == 2, "x2 of the best factor")
assert(prices.coil == nil, "factory goods left out")
assert(prices.clock == nil, "other categories left out")
assert(prices.junk == nil, "items nobody buys left out")

-- active()
assert(ServerEventLogic.active(10, 5) and not ServerEventLogic.active(10, 10), "ends at endsAt")
assert(not ServerEventLogic.active(nil, 0) and not ServerEventLogic.active("x", 0), "non-number is off")

print("ServerEventTest: ok")
