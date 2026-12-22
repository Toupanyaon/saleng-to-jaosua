--!strict
local Cosmetics = require("../src/shared/Config/Cosmetics")
local DevProducts = require("../src/shared/Config/DevProducts")
local GamePasses = require("../src/shared/Config/GamePasses")
local Items = require("../src/shared/Config/Items")
local LootTables = require("../src/shared/Config/LootTables")
local ShopLogic = require("../src/shared/Shop/ShopLogic")
local Sounds = require("../src/shared/Config/Sounds")
local WeightedTable = require("../src/shared/Loot/WeightedTable")

local function total(odds: { [string]: number }): number
	local sum = 0
	for _, percent in odds do
		sum += percent
	end
	return sum
end

-- Premium safe odds: 100% for everyone, and the paint's share goes to the rest once owned.
local fresh = WeightedTable.odds(ShopLogic.available(DevProducts.PREMIUM_SAFE, {}))
assert(math.abs(total(fresh) - 100) < 1e-9, "premium safe odds must add up to 100")
assert(fresh.oldBanknotes == 75 and fresh.goldBar == 23 and fresh.goldLeafPaint == 2, "odds match the spec")
local owner = WeightedTable.odds(ShopLogic.available(DevProducts.PREMIUM_SAFE, { goldLeafPaint = true }))
assert(math.abs(total(owner) - 100) < 1e-9, "odds must still add up to 100 without the paint")
assert(owner.goldLeafPaint == nil, "an owned paint can't come out again")
assert(math.abs(owner.oldBanknotes - 76.5306) < 1e-4, "banknotes 76.5306%")
assert(math.abs(owner.goldBar - 23.4694) < 1e-4, "gold bar 23.4694%")
for _, outcome in DevProducts.PREMIUM_SAFE do
	assert(Items.byId[outcome.id] or Cosmetics.byId[outcome.id], "unknown safe outcome " .. outcome.id)
	assert((outcome :: any).luckScaled == nil, "luck must never change a paid random item")
end

-- Luck: the number shown matches what WeightedTable really rolls.
for pileType, pile in LootTables.piles do
	local odds = WeightedTable.odds(pile.entries, 2)
	local rare = 0
	for _, entry in pile.entries do
		if entry.luckScaled then
			rare += odds[entry.id]
		end
	end
	assert(math.abs(ShopLogic.rareChance(pile.entries, 2) - rare) < 1e-9, pileType .. ": shown luck is wrong")
	assert(
		ShopLogic.rareChance(pile.entries, 2) > ShopLogic.rareChance(pile.entries, 1),
		pileType .. ": luck must help"
	)
end

-- Receipts
local ids: { string } = {}
for i = 1, 120 do
	ShopLogic.rememberPurchase(ids, "p" .. i, 100)
end
assert(#ids == 100 and ids[1] == "p21" and ids[100] == "p120", "keep the latest 100 purchases")

-- Config: every shop entry is complete, and no Robux id is used twice.
local seen: { [number]: string } = {}
local function checkId(id: number?, name: string)
	if id and id ~= 0 then
		assert(not seen[id], name .. " shares its Robux id with " .. tostring(seen[id]))
		seen[id] = name
	end
end
for key, pass in GamePasses do
	assert(pass.price > 0 and #pass.name > 0, key .. ": needs a name and price")
	checkId(pass.id, key)
end
assert(GamePasses.extraRooms.price == 199 and DevProducts.products.workerCoffee.price == 49, "R3 S5 prices")
assert(DevProducts.COFFEE_SECONDS == 20 * 60 and DevProducts.COFFEE_AFK == 2, "coffee: x2 for 20 minutes")
for key, product in DevProducts.products do
	assert(product.price > 0 and #product.name > 0, key .. ": needs a name and price")
	checkId(product.id, key)
end
for id, cosmetic in Cosmetics.byId do
	assert(cosmetic.id == id, id .. ": id field does not match its key")
	assert(table.find(Cosmetics.order, id), id .. ": missing from Cosmetics.order")
	assert(not cosmetic.buyable or cosmetic.price, id .. ": needs a price")
	assert(GamePasses[id] == nil and DevProducts.products[id] == nil, id .. ": name already used by another product")
	assert(cosmetic.kind ~= "paint" or cosmetic.color, id .. ": a paint needs a color")
	assert(cosmetic.kind ~= "smoke" or cosmetic.colors, id .. ": smoke needs colors")
	assert(cosmetic.kind ~= "horn" or Sounds.tracks[id], id .. ": a horn needs a sound track")
	checkId(cosmetic.productId, id)
end

return nil
