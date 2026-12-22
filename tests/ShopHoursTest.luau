--!strict
-- Shop hours (R4 V0): every shop, every edge of its hours, and hours that run past midnight.
local Buyers = require("../src/shared/Config/Buyers")
local DayNight = require("../src/shared/Time/DayNight")
local DayNightConfig = require("../src/shared/Config/DayNight")
local ShopHours = require("../src/shared/Shop/ShopHours")
local Shops = require("../src/shared/Config/Shops")
local Zones = require("../src/shared/Config/Zones")

-- Config: ids agree, buyers have prices and sit in the zone Config/Zones says, one keeper per shop.
local keepers: { [string]: boolean } = {}
local count = 0
for _, shopId in Shops.order do
	local shop = Shops.byId[shopId]
	assert(shop and shop.id == shopId, "Shops.order lists unknown shop " .. shopId)
	count += 1
	assert(not keepers[shop.keeperId], shop.keeperId .. " keeps two shops")
	keepers[shop.keeperId] = true
	local zone = Zones.byId[shop.zone]
	assert(zone, shopId .. ": unknown zone " .. shop.zone)
	assert((shop.kind == "buyer") == (Buyers.byId[shopId] ~= nil), shopId .. ": buyers need prices in Config/Buyers")
	assert((shop.kind == "buyer") == (table.find(zone.shops, shopId) ~= nil), shopId .. " is in another zone")
	assert((shop.kind == "seller") == (shop.at ~= nil), shopId .. ": only new shops carry their place")
	assert(#shop.hours > 0, shopId .. ": needs hours")
end
for shopId in Shops.byId do
	count -= 1
	assert(table.find(Shops.order, shopId), shopId .. " is missing from Shops.order")
end
assert(count == 0, "Shops.order lists a shop twice")
for _, buyerId in Buyers.order do
	assert(Shops.byId[buyerId], buyerId .. " has no shop")
end

-- Hour by hour (docs/plan/r4-claude-code-prompt.md 3.5): open from the first hour, closed at the last.
local expected: { [string]: { { number } } } = {
	scrapShop = { { 0, 24 } },
	repairShop = { { 7, 20 } },
	antiqueShop = { { 0, 4 }, { 10, 24 } },
	goldShop = { { 0, 2 }, { 9, 24 } },
	brassShop = { { 6, 19 } },
	factoryBuyer = { { 0, 24 } },
	chickenRice = { { 0, 1 }, { 6, 15 }, { 17, 24 } },
	coffee = { { 5, 13 } },
	grocery = { { 0, 24 } },
	hardware = { { 8, 18 } },
	garage = { { 0, 24 } },
}
for _, shopId in Shops.order do
	local hours = Shops.byId[shopId].hours
	for quarter = 0, 24 * 4 - 1 do
		local hour = quarter / 4
		local want = false
		for _, span in expected[shopId] do
			want = want or (hour >= span[1] and hour < span[2])
		end
		assert(ShopHours.isOpen(hours, hour) == want, string.format("%s at %s", shopId, ShopHours.format(hour)))
	end
	for _, span in expected[shopId] do
		if span[2] < 24 then
			assert(ShopHours.isOpen(hours, span[2] - 0.001), shopId .. ": open until the last minute")
			assert(not ShopHours.isOpen(hours, span[2]), shopId .. ": closed on the hour")
		end
	end
end

-- When it next opens.
local rice = Shops.byId.chickenRice.hours
assert(ShopHours.nextOpen(rice, 15) == 17 and ShopHours.nextOpen(rice, 16.9) == 17, "the afternoon break")
assert(ShopHours.nextOpen(rice, 1) == 6 and ShopHours.nextOpen(rice, 5.5) == 6, "after midnight: the morning")
assert(ShopHours.nextOpen(rice, 12) == 12, "open now: now")
assert(ShopHours.nextOpen(Shops.byId.coffee.hours, 20) == 5, "past midnight to the next morning")
assert(ShopHours.nextOpen(Shops.byId.antiqueShop.hours, 4) == 10, "closed at 4, open at 10")
assert(ShopHours.nextOpen(Shops.byId.scrapShop.hours, 3) == 3, "never closed")

assert(ShopHours.format(7) == "07:00" and ShopHours.format(17.5) == "17:30", "HH:MM")
assert(ShopHours.format(23.9999) == "00:00", "rounds over midnight")

-- Players can always sell something: at night at least one buyer in the night market is open.
for t = 0, DayNightConfig.CYCLE - 1, 10 do
	local hour = DayNight.clockHour(
		t,
		DayNightConfig.CYCLE,
		DayNightConfig.DAY_SECONDS,
		DayNightConfig.DAY_START_CLOCK,
		DayNightConfig.NIGHT_START_CLOCK
	)
	assert(ShopHours.isOpen(Shops.byId.scrapShop.hours, hour), "the first shop never closes")
end

return nil
