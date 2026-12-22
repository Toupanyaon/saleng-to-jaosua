--!strict
-- Who buys what. Each shop in the map has a BuyerId attribute pointing at one of these.
-- prices[itemId] is a factor of the item's base value (1 = full price). An item missing from a
-- buyer's list is refused there and stays in the cargo.
-- Rarer goods sell only at shops farther from spawn, so carrying them is a risk (stealing).
-- Pure data + helpers (no Roblox APIs, no requires) so Lune can test it.

export type Buyer = {
	id: string,
	name: string,
	prices: { [string]: number },
	-- Prices set while the game runs (the dealer van event): exact factors, no daily change.
	-- Not in `order`, so it is never "the best shop" for an item.
	live: boolean?,
}

local byId: { [string]: Buyer } = {
	scrapShop = {
		id = "scrapShop",
		name = "ร้านรับซื้อของเก่า",
		prices = {
			plasticBottle = 1,
			can = 1,
			newspaper = 1,
			cardboard = 1,
			glassBottle = 1,
			emptyPaper = 1,
			copperWire = 1,
			steelBar = 1,
			carBattery = 1,
			-- Electronics only as scrap metal: sells here, but for a quarter of the price.
			oldFan = 0.25,
			crtTv = 0.25,
			oldBicycle = 0.25,
			plasticStool = 1,
			aluminumPot = 1,
			oldTiffin = 0.5,
			fanMotor = 1,
			iceChest = 0.5,
			candyJar = 0.5,
			kiteOld = 0.5,
		},
	},
	dealerVan = {
		id = "dealerVan",
		name = "🚐 เซียนเหมาของ",
		prices = {}, -- filled by ServerEventService (server) and from Workspace "DealerPrices" (client)
		live = true,
	},
	repairShop = {
		id = "repairShop",
		name = "ร้านซ่อมเครื่องใช้ไฟฟ้า",
		prices = {
			oldFan = 1.2,
			crtTv = 1.2,
			carBattery = 1.2,
			copperWire = 1.1,
			neonSign = 1.2,
			arcadeCabinet = 1.1,
			transistorRadio = 1.2,
			filmCamera = 1,
			fanMotor = 1.2,
		},
	},
	antiqueShop = {
		id = "antiqueShop",
		name = "ร้านของเก่าโบราณ",
		prices = {
			antiqueClock = 1,
			celadonVase = 1,
			oldBanknotes = 1,
			oldBicycle = 1.2,
			oldFan = 0.8,
			neonSign = 1,
			arcadeCabinet = 1,
			jukebox = 1,
			teakChest = 0.8,
			transistorRadio = 1,
			filmCamera = 1.1,
			stormLantern = 1.1,
			candyJar = 1,
			kiteOld = 1,
			longtailModel = 1,
			musicBox = 1,
			movieTicket = 1,
			stampSet = 1.1,
			iceChest = 0.8,
			brassBell = 1,
		},
	},
	goldShop = {
		id = "goldShop",
		name = "ร้านทอง",
		prices = {
			goldNecklace = 1,
			goldBar = 1,
			goldPocketWatch = 1,
			oldCoins = 1,
			brassLighter = 0.8,
		},
	},
	brassShop = {
		id = "brassShop",
		name = "ร้านเครื่องทองเหลืองและไม้เก่า",
		prices = {
			oldTiffin = 1,
			woodenWindow = 1,
			brassLamp = 1.2,
			foodCabinet = 1.1,
			teakChest = 1,
			lacquerCabinet = 1,
			brassNoodlePot = 1.2,
			stormLantern = 1,
			iceChest = 1,
			brassBell = 1.2,
			brassLighter = 1,
			longtailModel = 0.9,
		},
	},
	-- The far end of the community zone, outside the safe zone: factory goods have to be hauled here.
	factoryBuyer = {
		id = "factoryBuyer",
		name = "จุดรับซื้อโรงงานปลายทาง",
		prices = {
			copperCoil = 1,
			repairedFan = 1,
			aluminumBlock = 1,
			plasticPellets = 1,
		},
	},
}

local Buyers = {
	byId = byId,
	order = { "scrapShop", "repairShop", "antiqueShop", "goldShop", "brassShop", "factoryBuyer" },
	DEFAULT_ID = "scrapShop", -- shops without a BuyerId attribute, and the auto-sell pass
}

-- Price factor at this buyer, or nil if the buyer refuses the item.
function Buyers.factor(buyerId: string, itemId: string): number?
	local buyer = byId[buyerId]
	return buyer and buyer.prices[itemId]
end

-- The buyer that pays the most for this item, and its factor. Ties go to the earlier shop in `order`.
function Buyers.bestFor(itemId: string): (string?, number?)
	local bestId, bestFactor = nil, nil
	for _, buyerId in Buyers.order do
		local factor = byId[buyerId].prices[itemId]
		if factor and (bestFactor == nil or factor > bestFactor) then
			bestId, bestFactor = buyerId, factor
		end
	end
	return bestId, bestFactor
end

return Buyers
