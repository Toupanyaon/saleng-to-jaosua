--!strict
-- What each junk pile can drop. Weights in each table add up to 100, so a weight reads as a percent.
-- luckScaled = true on Rare and above: luck boosts those and pity counts them.
-- Pure data so Lune can test and simulate it (tests/BalanceTest.luau).

export type Entry = { id: string, weight: number, luckScaled: boolean? }

export type PileDef = {
	name: string,
	maxCharges: number, -- digs before the pile is empty
	regenSeconds: number, -- seconds to restore one charge while partly dug; 0 = never (event piles)
	respawnSeconds: number, -- an emptied pile vanishes and returns full after this; event piles are destroyed instead
	entries: { Entry },
}

local piles: { [string]: PileDef } = {
	household = {
		name = "กองขยะบ้าน",
		maxCharges = 10,
		regenSeconds = 6,
		respawnSeconds = 30,
		entries = {
			{ id = "plasticBottle", weight = 30 },
			{ id = "can", weight = 25 },
			{ id = "newspaper", weight = 15 },
			{ id = "cardboard", weight = 10 },
			{ id = "copperWire", weight = 8 },
			{ id = "steelBar", weight = 6 },
			{ id = "oldFan", weight = 3, luckScaled = true },
			{ id = "oldBicycle", weight = 2, luckScaled = true },
			{ id = "antiqueClock", weight = 0.7, luckScaled = true },
			{ id = "goldNecklace", weight = 0.15, luckScaled = true },
			{ id = "oldSafe", weight = 0.15, luckScaled = true },
		},
	},
	market = {
		name = "กองขยะตลาด",
		maxCharges = 10,
		regenSeconds = 6,
		respawnSeconds = 30,
		entries = {
			{ id = "can", weight = 20 },
			{ id = "glassBottle", weight = 20 },
			{ id = "cardboard", weight = 25 },
			{ id = "steelBar", weight = 12 },
			{ id = "copperWire", weight = 10 },
			{ id = "oldFan", weight = 4, luckScaled = true },
			{ id = "oldBicycle", weight = 5, luckScaled = true },
			{ id = "celadonVase", weight = 2, luckScaled = true },
			{ id = "antiqueClock", weight = 1.5, luckScaled = true },
			{ id = "goldNecklace", weight = 0.3, luckScaled = true },
			{ id = "oldSafe", weight = 0.2, luckScaled = true },
		},
	},
	electronics = {
		name = "กองซากเครื่องใช้ไฟฟ้า",
		maxCharges = 10,
		regenSeconds = 6,
		respawnSeconds = 30,
		entries = {
			{ id = "plasticBottle", weight = 15 },
			{ id = "can", weight = 15 },
			{ id = "glassBottle", weight = 10 },
			{ id = "copperWire", weight = 22 },
			{ id = "carBattery", weight = 18 },
			{ id = "crtTv", weight = 8, luckScaled = true },
			{ id = "oldFan", weight = 5, luckScaled = true },
			{ id = "antiqueClock", weight = 4, luckScaled = true },
			{ id = "celadonVase", weight = 2, luckScaled = true },
			{ id = "goldNecklace", weight = 0.5, luckScaled = true },
			{ id = "oldSafe", weight = 0.5, luckScaled = true },
		},
	},
	truck = {
		name = "กองจากรถขยะ",
		maxCharges = 40,
		regenSeconds = 0,
		respawnSeconds = 0,
		entries = {
			{ id = "cardboard", weight = 15 },
			{ id = "glassBottle", weight = 15 },
			{ id = "copperWire", weight = 20 },
			{ id = "carBattery", weight = 20 },
			{ id = "crtTv", weight = 10, luckScaled = true },
			{ id = "oldBicycle", weight = 10, luckScaled = true },
			{ id = "antiqueClock", weight = 4, luckScaled = true },
			{ id = "celadonVase", weight = 4, luckScaled = true },
			{ id = "goldNecklace", weight = 1, luckScaled = true },
			{ id = "oldSafe", weight = 1, luckScaled = true },
		},
	},
	nightMarket = {
		name = "กองขยะตลาดกลางคืน",
		maxCharges = 10,
		regenSeconds = 6,
		respawnSeconds = 30,
		entries = {
			{ id = "plasticStool", weight = 15 },
			{ id = "can", weight = 10 },
			{ id = "cardboard", weight = 10 },
			{ id = "aluminumPot", weight = 25 },
			{ id = "glassBottle", weight = 8 },
			{ id = "copperWire", weight = 11 },
			{ id = "neonSign", weight = 12, luckScaled = true },
			{ id = "oldBicycle", weight = 3, luckScaled = true },
			{ id = "arcadeCabinet", weight = 3.5, luckScaled = true },
			{ id = "brassNoodlePot", weight = 2, luckScaled = true },
			{ id = "jukebox", weight = 0.25, luckScaled = true },
			{ id = "goldNecklace", weight = 0.25, luckScaled = true },
		},
	},
	templeDistrict = {
		name = "กองของเก่าย่านวัด",
		maxCharges = 10,
		regenSeconds = 6,
		respawnSeconds = 30,
		entries = {
			{ id = "oldTiffin", weight = 25 },
			{ id = "woodenWindow", weight = 18 },
			{ id = "newspaper", weight = 15 },
			{ id = "cardboard", weight = 15 },
			{ id = "steelBar", weight = 8 },
			{ id = "brassLamp", weight = 9, luckScaled = true },
			{ id = "foodCabinet", weight = 5, luckScaled = true },
			{ id = "teakChest", weight = 2.5, luckScaled = true },
			{ id = "celadonVase", weight = 1.5, luckScaled = true },
			{ id = "lacquerCabinet", weight = 0.5, luckScaled = true },
			{ id = "oldSafe", weight = 0.5, luckScaled = true },
		},
	},
}

-- A pile's drops without its legendary prizes, scaled back up to 100.
local JACKPOTS = { goldNecklace = true, oldSafe = true, jukebox = true, lacquerCabinet = true }

local function withoutJackpots(entries: { Entry }): { Entry }
	local total = 0
	for _, entry in entries do
		if not JACKPOTS[entry.id] then
			total += entry.weight
		end
	end
	local kept: { Entry } = {}
	for _, entry in entries do
		if not JACKPOTS[entry.id] then
			table.insert(kept, { id = entry.id, weight = entry.weight * 100 / total, luckScaled = entry.luckScaled })
		end
	end
	return kept
end

return {
	piles = piles,

	-- Night items (R3): at night a normal pile's dig has Config/DayNight NIGHT_ITEM_CHANCE to give
	-- one of these instead. Counted for pity like any Rare+ find.
	night = {
		{ id = "stormLantern", weight = 60, luckScaled = true },
		{ id = "transistorRadio", weight = 25, luckScaled = true },
		{ id = "filmCamera", weight = 13, luckScaled = true },
		{ id = "goldPocketWatch", weight = 2, luckScaled = true },
	} :: { Entry },

	-- What is inside an old safe, rolled the moment one is found.
	safe = {
		{ id = "emptyPaper", weight = 60 },
		{ id = "oldBanknotes", weight = 35, luckScaled = true },
		{ id = "goldBar", weight = 5, luckScaled = true },
	} :: { Entry },

	-- What empire workers bring, by Config/Empire workerLoot. No pity, not added to the collection
	-- book, never announced.
	workers = {
		household = withoutJackpots(piles.household.entries),
		market = withoutJackpots(piles.market.entries),
		electronics = withoutJackpots(piles.electronics.entries),
	} :: { [string]: { Entry } },

	FIRST_DIG_ITEM = "copperWire", -- a player's first dig ever
	PITY_LIMIT = 150, -- digs without a luckScaled drop before one is guaranteed
	EARLY_PITY_LIMIT = 25, -- same, until the player has found their first Rare+

	EVENT_PILE_TYPE = "truck",
	EVENT_LIFETIME = 180, -- seconds before an untouched event pile disappears
}
