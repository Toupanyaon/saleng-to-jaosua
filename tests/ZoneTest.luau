--!strict
-- Zones: config consistency and unlock rules (Phase 2).
local Buyers = require("../src/shared/Config/Buyers")
local Items = require("../src/shared/Config/Items")
local LootTables = require("../src/shared/Config/LootTables")
local Upgrades = require("../src/shared/Config/Upgrades")
local ZoneLogic = require("../src/shared/Zones/ZoneLogic")
local Zones = require("../src/shared/Config/Zones")

local function tierOf(vehicleId: string): number?
	for i, vehicle in Upgrades.vehicles do
		if vehicle.id == vehicleId then
			return i
		end
	end
	return nil
end

-- Every shop sits in exactly one zone, and so does every map pile except those that follow a kind of
-- place found in two zones (R4): restaurants and the canal.
local SHARED_PILES = { restaurantBack = 2, canalSide = 2 }
local pileCount: { [string]: number } = {}
local shopZone: { [string]: string } = {}
local pileZone: { [string]: string } = {}
for _, zoneId in Zones.order do
	local zone = Zones.byId[zoneId]
	assert(zone and zone.id == zoneId, "zone order names unknown zone " .. zoneId)
	for _, shopId in zone.shops do
		assert(Buyers.byId[shopId], zoneId .. ": unknown shop " .. shopId)
		assert(not shopZone[shopId], shopId .. " is in two zones")
		shopZone[shopId] = zoneId
	end
	for _, pileType in zone.piles do
		assert(LootTables.piles[pileType], zoneId .. ": unknown pile " .. pileType)
		pileCount[pileType] = (pileCount[pileType] or 0) + 1
		assert(pileCount[pileType] <= (SHARED_PILES[pileType] or 1), pileType .. " is in too many zones")
		pileZone[pileType] = zoneId
		assert(not LootTables.NO_WORKERS[pileType], pileType .. " is not a normal map pile")
	end
	if zone.requiresVehicle then
		assert(tierOf(zone.requiresVehicle), zoneId .. ": unknown vehicle " .. zone.requiresVehicle)
	end
end
for _, buyerId in Buyers.order do
	assert(shopZone[buyerId], buyerId .. " is not in any zone")
end
for pileType in LootTables.piles do
	assert(LootTables.NO_WORKERS[pileType] or pileZone[pileType], pileType .. " is not in any zone")
end
assert(Zones.byId[Zones.DEFAULT_ID].cost == 0, "the default zone must be free")
for i = 2, #Zones.order do
	assert(
		Zones.byId[Zones.order[i]].cost > Zones.byId[Zones.order[i - 1]].cost,
		"zone prices must increase: " .. Zones.order[i]
	)
end

-- Factory goods: never dug up, sold only at the factory buyer, fixed price.
local inPiles: { [string]: boolean } = {}
for _, pile in LootTables.piles do
	for _, entry in pile.entries do
		inPiles[entry.id] = true
	end
end
for _, entry in LootTables.safe do
	inPiles[entry.id] = true
end
for itemId, item in Items.byId do
	if item.factory then
		assert(not inPiles[itemId], itemId .. " is a factory good but drops from a pile")
		assert(Items.isFixedPrice(itemId), itemId .. " should have a fixed price")
		for buyerId, buyer in Buyers.byId do
			assert(
				(buyer.prices[itemId] ~= nil) == (buyerId == "factoryBuyer"),
				itemId .. " must sell only at factoryBuyer (found at " .. buyerId .. ")"
			)
		end
	elseif itemId ~= Items.SAFE_ID then
		assert(Buyers.bestFor(itemId), itemId .. " has no shop that buys it")
	end
end

-- Unlock rules.
local nightMarket = Zones.byId.nightMarket
local temple = Zones.byId.temple
local none = {}
assert(ZoneLogic.blocker(nil, none, "saleng", 0, tierOf) == "unknown", "unknown zone")
assert(ZoneLogic.blocker(Zones.byId.community, none, "saleng", 0, tierOf) == "owned", "community is free")
assert(ZoneLogic.blocker(nightMarket, none, "saleng", 1e9, tierOf) == "vehicle", "needs a motor saleng")
local nightCost, templeCost = nightMarket.cost, temple.cost
assert(ZoneLogic.blocker(nightMarket, none, "motorSaleng", nightCost - 1, tierOf) == "cash", "needs the cost")
assert(ZoneLogic.blocker(nightMarket, none, "motorSaleng", nightCost, tierOf) == nil, "motor saleng + cost unlocks")
assert(ZoneLogic.blocker(nightMarket, none, "tenWheeler", nightCost, tierOf) == nil, "bigger vehicles count too")
assert(ZoneLogic.blocker(nightMarket, { nightMarket = true }, "pickup", 1e9, tierOf) == "owned", "already owned")
assert(ZoneLogic.blocker(temple, none, "motorSaleng", 1e9, tierOf) == "vehicle", "temple needs a pickup")
assert(ZoneLogic.blocker(temple, none, "pickup", templeCost, tierOf) == nil, "pickup + cost unlocks the temple")

assert(ZoneLogic.canEnter(nil, none), "outside every zone is always fine")
assert(ZoneLogic.canEnter(Zones.byId.community, none), "community is open to everyone")
assert(not ZoneLogic.canEnter(nightMarket, none), "locked zone")
assert(ZoneLogic.canEnter(nightMarket, { nightMarket = true }), "unlocked zone")
assert(ZoneLogic.encode({ temple = true, community = true, nightMarket = false }) == "community,temple", "encode")
