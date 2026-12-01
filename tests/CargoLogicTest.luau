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

return nil
