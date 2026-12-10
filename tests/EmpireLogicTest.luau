--!strict
local Empire = require("../src/shared/Config/Empire")
local EmpireLogic = require("../src/shared/Empire/EmpireLogic")
local Items = require("../src/shared/Config/Items")
local LootTables = require("../src/shared/Config/LootTables")
local Recipes = require("../src/shared/Config/Recipes")
local Upgrades = require("../src/shared/Config/Upgrades")

local function tierOf(id: string): number?
	for i, vehicle in Upgrades.vehicles do
		if vehicle.id == id then
			return i
		end
	end
	return nil
end

-- Storage never goes past its capacity, and empty entries disappear.
local s: EmpireLogic.Storage = {}
assert(EmpireLogic.add(s, "can", 5, 8) == 5, "fits")
assert(EmpireLogic.add(s, "newspaper", 5, 8) == 3, "only what fits")
assert(EmpireLogic.add(s, "can", 1, 8) == 0 and EmpireLogic.count(s) == 8, "full")
assert(EmpireLogic.add(s, "can", 1, 4) == 0, "over capacity never removes")
assert(EmpireLogic.take(s, "can", 99) == 5 and s.can == nil, "take clamps and clears")
assert(EmpireLogic.take(s, "nothing", 3) == 0 and s.nothing == nil, "unknown item")
assert(EmpireLogic.take(s, "newspaper", -4) == 0 and s.newspaper == 3, "negative take does nothing")

-- Production: one item per worker every interval, leftover carried, same total however it is sliced.
local items, left = EmpireLogic.produce(0, 45, 2, 30, 1)
assert(items == 3 and math.abs(left) < 1e-6, "45 s x 2 workers = 3 items")
assert(EmpireLogic.produce(0.5, 1000, 0, 30, 1) == 0, "no workers")
local total, progress = 0, 0
for _ = 1, 600 do
	local got
	got, progress = EmpireLogic.produce(progress, 1, 5, 30, 1)
	total += got
end
assert(total == 100, "600 one-second ticks x 5 workers = 100 items, got " .. total)
assert(EmpireLogic.produce(0, 30, 1, 30, 2) == 2, "afkIncome multiplier")

-- Offline: capped at 8 hours, half rate, nothing for a new player or a clock that went back.
local cap, rate = Empire.OFFLINE_CAP_SECONDS, Empire.OFFLINE_RATE
assert(EmpireLogic.offlineSeconds(1000, 0, cap, rate) == 0, "never seen")
assert(EmpireLogic.offlineSeconds(1000, 2000, cap, rate) == 0, "clock went back")
assert(EmpireLogic.offlineSeconds(5000, 1400, cap, rate) == 1800, "1 hour away = 30 minutes")
assert(EmpireLogic.offlineSeconds(1e9, 1, cap, rate) == 4 * 3600, "capped at 8 hours")
assert(EmpireLogic.offlineSeconds(5000, 5000, cap, rate) == 0, "rejoining at once gives nothing twice")

-- Moving items conserves them.
local bag = { "can", "can", "copperWire" }
s = {}
assert(EmpireLogic.deposit(bag, s, 2) == 2 and #bag == 1 and EmpireLogic.count(s) == 2, "deposit stops when full")
s = { can = 3, goldBar = 1, copperWire = 2 }
local cargo = { "newspaper" }
local moved = EmpireLogic.withdraw(s, cargo, 4, function(id)
	return Items.byId[id].value
end)
assert(moved == 3 and #cargo == 4, "fills the vehicle")
assert(table.find(cargo, "goldBar") and s.goldBar == nil, "most valuable first")
assert(s.can == 3 and s.copperWire == nil, "cheap items stay")
assert(EmpireLogic.withdraw(s, cargo, 2, function()
	return 1
end) == 0, "an over-full vehicle takes nothing")

-- Yard sale: only what the price function accepts.
s = { can = 10, copperCoil = 2 }
local sold, earned = EmpireLogic.sell(s, function(id)
	return if id == "can" then 1.5 else nil
end)
assert(sold == 10 and earned == 15 and s.copperCoil == 2 and s.can == nil, "refused goods stay")

-- Recipes.
s = { oldFan = 1, copperWire = 1 }
assert(not EmpireLogic.craft(s, Recipes.byId.repairedFan) and s.oldFan == 1, "missing input changes nothing")
s.copperWire = 2
assert(EmpireLogic.craft(s, Recipes.byId.repairedFan), "craft")
assert(s.repairedFan == 1 and s.oldFan == nil and s.copperWire == nil, "inputs used")
for _, id in Recipes.order do
	local recipe = Recipes.byId[id]
	assert(recipe and recipe.id == id and recipe.seconds > 0, "recipe " .. id)
	assert(Items.byId[id].factory, id .. " should be a factory good")
	local used, value = 0, 0
	for _, input in recipe.inputs do
		assert(Items.byId[input.id] and input.count > 0, id .. ": bad input")
		used += input.count
		value += Items.byId[input.id].value * input.count
	end
	assert(used >= 1, id .. " must use at least as many items as it makes")
	assert(Items.byId[id].value > value, id .. " is worth less than its ingredients")
end

-- Upgrades.
local one = Empire.level(1)
assert(EmpireLogic.upgradeBlocker(nil, "tenWheeler", 1e12, tierOf) == "max", "max")
assert(EmpireLogic.upgradeBlocker(one, "sixWheeler", 1e12, tierOf) == "vehicle", "needs the ten-wheeler")
assert(EmpireLogic.upgradeBlocker(one, "tenWheeler", one.cost - 1, tierOf) == "cash", "needs cash")
assert(EmpireLogic.upgradeBlocker(one, "tenWheeler", one.cost, tierOf) == nil, "can upgrade")
for i, level in Empire.levels do
	assert(level.level == i - 1, "levels must be in order")
	if i > 1 then
		assert(level.cost > Empire.levels[i - 1].cost, "level prices must increase")
		assert(level.storage > Empire.levels[i - 1].storage, "storage must increase")
		assert(level.maxWorkers <= #Empire.WORKER_PRICES, "every worker needs a price")
	end
end

-- Worker loot: adds up to 100 and never gives the top prizes.
for name, entries in LootTables.workers do
	local weight = 0
	for _, entry in entries do
		assert(Items.byId[entry.id].rarity ~= "Legendary", name .. ": workers can't find " .. entry.id)
		weight += entry.weight
	end
	assert(math.abs(weight - 100) < 1e-6, name .. ": worker weights add up to " .. weight)
end
for _, level in Empire.levels do
	assert(LootTables.workers[level.workerLoot], level.name .. ": unknown workerLoot")
	assert(level.requiresVehicle == nil or tierOf(level.requiresVehicle), level.name .. ": unknown vehicle")
end
