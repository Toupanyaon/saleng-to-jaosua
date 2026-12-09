--!strict
local CargoLogic = require("../src/shared/Cargo/CargoLogic")

local cargo: { string } = {}
assert(CargoLogic.freeSpace(cargo, 3) == 3, "empty cargo should have full space")
assert(CargoLogic.add(cargo, "can", 3), "add 1 should succeed")
assert(CargoLogic.add(cargo, "can", 3), "add 2 should succeed")
assert(CargoLogic.add(cargo, "copperWire", 3), "add 3 should succeed")
assert(not CargoLogic.add(cargo, "can", 3), "add past capacity must fail")
assert(#cargo == 3, "cargo should hold exactly 3 items")
assert(CargoLogic.freeSpace(cargo, 3) == 0, "full cargo has no space")
assert(CargoLogic.freeSpace(cargo, 2) == 0, "free space never goes negative after a downgrade")

local values: { [string]: number } = { can = 3, copperWire = 25 }
local total = CargoLogic.totalValue(cargo, function(id)
	return values[id]
end)
assert(total == 31, "3 + 3 + 25 should be 31, got " .. total)
assert(CargoLogic.totalValue({ "removedItem" }, function()
	return nil
end) == 0, "unknown items are worth 0")

-- takeRandom removes exactly one item and never returns nil while items remain.
local taken = CargoLogic.takeRandom(cargo, function()
	return 0.999
end)
assert(taken ~= nil and #cargo == 2, "takeRandom should remove one item")
CargoLogic.takeRandom(cargo, function()
	return 0
end)
CargoLogic.takeRandom(cargo, function()
	return 0.5
end)
assert(#cargo == 0, "cargo should be empty after three takes")
assert(CargoLogic.takeRandom(cargo, function()
	return 0.5
end) == nil, "taking from empty cargo returns nil")

-- sellAccepted sells only what the buyer takes and keeps the rest in order.
local mixed = { "can", "goldNecklace", "copperWire", "goldNecklace", "can" }
local prices: { [string]: number } = { can = 3, copperWire = 25 }
local soldCount, earned = CargoLogic.sellAccepted(mixed, function(id)
	return prices[id]
end)
assert(soldCount == 3 and earned == 31, string.format("expected 3 sold for 31, got %d for %d", soldCount, earned))
assert(#mixed == 2 and mixed[1] == "goldNecklace" and mixed[2] == "goldNecklace", "refused items stay in cargo")
local none, zero = CargoLogic.sellAccepted(mixed, function()
	return nil
end)
assert(none == 0 and zero == 0 and #mixed == 2, "a buyer that refuses everything sells nothing")

-- sellSelected sells only the chosen amounts of accepted items.
local bag = { "can", "can", "can", "goldBar", "copperWire" }
local shopPrices: { [string]: number } = { can = 3, copperWire = 25 }
local function shopPrice(id: string): number?
	return shopPrices[id]
end
local n, sum = CargoLogic.sellSelected(bag, { can = 2 }, shopPrice)
assert(n == 2 and sum == 6, "should sell exactly 2 cans for 6")
assert(#bag == 3, "one can, the gold bar and the wire should remain")
n, sum = CargoLogic.sellSelected(bag, { goldBar = 1 }, shopPrice)
assert(n == 0 and sum == 0 and #bag == 3, "a refused item is never sold even if chosen")
n, sum = CargoLogic.sellSelected(bag, { can = 99, copperWire = 1 }, shopPrice)
assert(n == 2 and sum == 28, "asking for more than you have sells what you have")
assert(#bag == 1 and bag[1] == "goldBar", "only the refused gold bar remains")
n = CargoLogic.sellSelected(bag, { goldBar = -5 }, function()
	return 1
end)
assert(n == 0, "negative counts sell nothing")

-- Selling across bag then vehicle with soldById + subtract.
local bagItems = { "can", "copperWire" }
local truckItems = { "can", "can", "can" }
local want = { can = 3 }
local fromBag, _, soldFromBag = CargoLogic.sellSelected(bagItems, want, shopPrice)
local stillWanted = CargoLogic.subtract(want, soldFromBag)
local fromTruck = CargoLogic.sellSelected(truckItems, stillWanted, shopPrice)
assert(fromBag == 1 and fromTruck == 2, "one can from the bag, two from the vehicle")
assert(#truckItems == 1 and #bagItems == 1, "one can stays on the vehicle, the wire stays in the bag")
assert(next(CargoLogic.subtract({ can = 1 }, { can = 5 })) == nil, "subtract never goes negative")

-- transfer moves what fits.
local sack = { "a", "b", "c" }
local truck = { "x" }
local moved = CargoLogic.transfer(sack, truck, 3)
assert(moved == 2 and #truck == 3 and #sack == 1 and sack[1] == "c", "only two items fit on the vehicle")
assert(CargoLogic.transfer({}, truck, 10) == 0, "transferring an empty bag moves nothing")

-- takeItems removes only the asked item, at most `count`.
local mixedBag = { "copperWire", "can", "copperWire", "copperWire" }
assert(CargoLogic.takeItems(mixedBag, "copperWire", 2) == 2, "should take two wires")
assert(#mixedBag == 2 and mixedBag[1] == "can" and mixedBag[2] == "copperWire", "the can and one wire stay")
assert(CargoLogic.takeItems(mixedBag, "copperWire", 5) == 1, "only one wire left to take")
assert(CargoLogic.takeItems(mixedBag, "goldBar", 1) == 0, "missing items take nothing")

-- mergeCounts adds per item.
local merged = CargoLogic.mergeCounts({ can = 1, wire = 2 }, { can = 4 })
assert(merged.can == 5 and merged.wire == 2, "merged counts should add up")

-- encode/decode round trip, sorted and stable.
local encoded = CargoLogic.encodeCounts({ "copperWire", "can", "can", "goldBar" })
assert(encoded == "can:2,copperWire:1,goldBar:1", "unexpected encoding: " .. encoded)
local decoded = CargoLogic.decodeCounts(encoded)
assert(decoded.can == 2 and decoded.copperWire == 1 and decoded.goldBar == 1, "decode should restore counts")
assert(CargoLogic.encodeCounts({}) == "", "empty cargo encodes to an empty string")
assert(next(CargoLogic.decodeCounts("")) == nil, "empty string decodes to no items")

return nil
