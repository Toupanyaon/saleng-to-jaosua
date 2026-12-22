--!strict
-- Catches config typos before they reach Studio: unknown item ids, broken weights, ladders out of order.
local Items = require("../src/shared/Config/Items")
local LootTables = require("../src/shared/Config/LootTables")
local Upgrades = require("../src/shared/Config/Upgrades")

local function checkEntries(label: string, entries: { LootTables.Entry })
	local total = 0
	for _, entry in entries do
		local item = Items.byId[entry.id]
		assert(item, string.format("%s: unknown item id %q", label, entry.id))
		assert(entry.weight > 0, string.format("%s: %s has weight <= 0", label, entry.id))
		local rareOrBetter = Items.RARITY_ORDER[item.rarity] >= Items.RARITY_ORDER.Rare
		assert(
			(entry.luckScaled == true) == rareOrBetter,
			string.format(
				"%s: %s is %s, so luckScaled must be %s",
				label,
				entry.id,
				item.rarity,
				tostring(rareOrBetter)
			)
		)
		total += entry.weight
	end
	assert(math.abs(total - 100) < 1e-6, string.format("%s: weights add up to %g, expected 100", label, total))
end

for itemId, item in Items.byId do
	assert(item.id == itemId, itemId .. ": id field does not match its key")
	assert(type(item.icon) == "string" and #item.icon > 0, itemId .. ": needs an icon")
end

for itemId, assetId in Items.IMAGE_IDS do
	assert(Items.byId[itemId], "IMAGE_IDS has unknown item " .. itemId)
	assert(
		assetId == "" or string.match(assetId, "^%d+$") or string.match(assetId, "^rbxassetid://%d+$"),
		itemId .. ": image id should be digits or rbxassetid://digits, got " .. assetId
	)
end

for pileType, pile in LootTables.piles do
	checkEntries("pile " .. pileType, pile.entries)
	assert(pile.maxCharges > 0, pileType .. ": maxCharges must be > 0")
	if not LootTables.EVENT_PILES[pileType] then
		assert(pile.respawnSeconds > 0, pileType .. ": a map pile needs respawnSeconds > 0 or it never comes back")
	end
end
checkEntries("safe", LootTables.safe)

for _, list in { LootTables.EVENT_PILES, LootTables.NO_WORKERS, LootTables.NO_NIGHT_ITEMS } do
	for pileType in list do
		assert(LootTables.piles[pileType], pileType .. " is not a pile")
	end
end
for pileType in LootTables.EVENT_PILES do
	local pile = LootTables.piles[pileType]
	assert(pile.regenSeconds == 0 and pile.respawnSeconds == 0, pileType .. ": an event pile never comes back")
	assert(LootTables.NO_WORKERS[pileType], pileType .. ": workers can't go to event piles")
end

assert(Items.byId[LootTables.FIRST_DIG_ITEM], "FIRST_DIG_ITEM is not an item")
assert(LootTables.piles[LootTables.EVENT_PILE_TYPE], "EVENT_PILE_TYPE is not a pile")
assert(LootTables.EARLY_PITY_LIMIT < LootTables.PITY_LIMIT, "early pity should trigger sooner than normal pity")

-- The safe is opened on the spot, so it must never appear inside the safe or as a sellable value.
for _, entry in LootTables.safe do
	assert(entry.id ~= Items.SAFE_ID, "a safe cannot contain a safe")
end

-- Ladders: first tier free, each next tier costs more and is strictly better.
local vehicles = Upgrades.vehicles
assert(vehicles[1].price == 0, "first vehicle must be free")
for i = 2, #vehicles do
	assert(vehicles[i].price > vehicles[i - 1].price, "vehicle prices must increase: " .. vehicles[i].id)
	assert(vehicles[i].capacity > vehicles[i - 1].capacity, "vehicle capacity must increase: " .. vehicles[i].id)
end
for i = 2, #vehicles do
	assert(vehicles[i].maxSpeed > vehicles[i - 1].maxSpeed, "vehicle speed must increase: " .. vehicles[i].id)
end
local Daily = require("../src/shared/Config/Daily")
for _, vehicle in vehicles do
	assert(Daily.TIER_FACTOR[vehicle.id], vehicle.id .. ": needs a Daily.TIER_FACTOR")
end
local bags = Upgrades.bags
assert(bags[1].price == 0, "first bag must be free")
for i = 2, #bags do
	assert(bags[i].price > bags[i - 1].price, "bag prices must increase: " .. bags[i].id)
	assert(bags[i].capacity > bags[i - 1].capacity, "bag capacity must increase: " .. bags[i].id)
end
assert(Upgrades.nextBag("sack").id == "bigSack", "next after sack should be bigSack")
assert(Upgrades.paintIndex(99) == 1 and Upgrades.paintIndex(3) == 3, "paint index must clamp to the palette")
assert(#Upgrades.PAINT_COLORS == 8, "eight free paint colors")

local tools = Upgrades.tools
assert(tools[1].price == 0, "first tool must be free")
for i = 2, #tools do
	assert(tools[i].price > tools[i - 1].price, "tool prices must increase: " .. tools[i].id)
	assert(tools[i].digTime < tools[i - 1].digTime, "tool dig time must decrease: " .. tools[i].id)
	assert(tools[i].luck >= tools[i - 1].luck, "tool luck must not decrease: " .. tools[i].id)
end

-- Lookups fall back safely.
assert(Upgrades.vehicle("doesNotExist").id == "saleng", "unknown vehicle id should fall back to the first tier")
assert(Upgrades.nextVehicle("saleng").id == "motorSaleng", "next after saleng should be motorSaleng")
assert(Upgrades.nextVehicle(vehicles[#vehicles].id) == nil, "top vehicle has no next tier")
assert(Upgrades.nextTool("hands").id == "stick", "next after hands should be stick")

return nil
