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
	-- Piles where they belong (R4, docs/plan/r4-claude-code-prompt.md 5.3): behind restaurants and
	-- repair shops, along the canal, after wind and floods, and one in each secret spot.
	restaurantBack = {
		name = "กองหลังร้านอาหาร",
		maxCharges = 10,
		regenSeconds = 6,
		respawnSeconds = 30,
		entries = {
			{ id = "glassBottle", weight = 22 },
			{ id = "can", weight = 20 },
			{ id = "aluminumPot", weight = 18 },
			{ id = "cardboard", weight = 13 },
			{ id = "plasticStool", weight = 12 },
			{ id = "oldTiffin", weight = 6 },
			{ id = "iceChest", weight = 5, luckScaled = true },
			{ id = "brassNoodlePot", weight = 2, luckScaled = true },
			{ id = "foodCabinet", weight = 1.7, luckScaled = true },
			{ id = "jukebox", weight = 0.15, luckScaled = true },
			{ id = "oldSafe", weight = 0.15, luckScaled = true },
		},
	},
	repairBack = {
		name = "กองหลังร้านซ่อม",
		maxCharges = 10,
		regenSeconds = 6,
		respawnSeconds = 30,
		entries = {
			{ id = "copperWire", weight = 25 },
			{ id = "fanMotor", weight = 22 },
			{ id = "carBattery", weight = 18 },
			{ id = "steelBar", weight = 12 },
			{ id = "can", weight = 8 },
			{ id = "crtTv", weight = 7, luckScaled = true },
			{ id = "oldFan", weight = 5, luckScaled = true },
			{ id = "neonSign", weight = 1.5, luckScaled = true },
			{ id = "arcadeCabinet", weight = 1, luckScaled = true },
			{ id = "oldSafe", weight = 0.5, luckScaled = true },
		},
	},
	canalSide = {
		name = "กองริมคลอง",
		maxCharges = 10,
		regenSeconds = 6,
		respawnSeconds = 30,
		entries = {
			{ id = "plasticBottle", weight = 28 },
			{ id = "glassBottle", weight = 18 },
			{ id = "woodenWindow", weight = 14 },
			{ id = "newspaper", weight = 10 },
			{ id = "plasticStool", weight = 10 },
			{ id = "candyJar", weight = 8, luckScaled = true },
			{ id = "brassBell", weight = 6, luckScaled = true },
			{ id = "celadonVase", weight = 3, luckScaled = true },
			{ id = "longtailModel", weight = 2.5, luckScaled = true },
			{ id = "lacquerCabinet", weight = 0.3, luckScaled = true },
			{ id = "oldSafe", weight = 0.2, luckScaled = true },
		},
	},
	windBlown = {
		name = "กองที่ลมพัดมารวม",
		maxCharges = 15,
		regenSeconds = 0,
		respawnSeconds = 0,
		entries = {
			{ id = "plasticBottle", weight = 30 },
			{ id = "newspaper", weight = 25 },
			{ id = "cardboard", weight = 20 },
			{ id = "emptyPaper", weight = 10 },
			{ id = "plasticStool", weight = 5 },
			{ id = "kiteOld", weight = 8, luckScaled = true },
			{ id = "neonSign", weight = 1.8, luckScaled = true },
			{ id = "goldNecklace", weight = 0.2, luckScaled = true },
		},
	},
	floodDebris = {
		name = "กองของลอยน้ำ",
		maxCharges = 15,
		regenSeconds = 0,
		respawnSeconds = 0,
		entries = {
			{ id = "plasticBottle", weight = 25 },
			{ id = "glassBottle", weight = 20 },
			{ id = "can", weight = 12 },
			{ id = "aluminumPot", weight = 12 },
			{ id = "plasticStool", weight = 10 },
			{ id = "candyJar", weight = 12, luckScaled = true },
			{ id = "foodCabinet", weight = 5, luckScaled = true },
			{ id = "longtailModel", weight = 3.5, luckScaled = true },
			{ id = "jukebox", weight = 0.3, luckScaled = true },
			{ id = "oldSafe", weight = 0.2, luckScaled = true },
		},
	},
	hiddenStash = {
		name = "กองลับ",
		maxCharges = 5,
		regenSeconds = 0,
		respawnSeconds = 900,
		entries = {
			{ id = "movieTicket", weight = 20, luckScaled = true },
			{ id = "newspaper", weight = 15 },
			{ id = "oldTiffin", weight = 15 },
			{ id = "copperWire", weight = 15 },
			{ id = "woodenWindow", weight = 10 },
			{ id = "brassLamp", weight = 9, luckScaled = true },
			{ id = "stampSet", weight = 6, luckScaled = true },
			{ id = "musicBox", weight = 5, luckScaled = true },
			{ id = "oldCoins", weight = 3.5, luckScaled = true },
			{ id = "brassLighter", weight = 0.8, luckScaled = true },
			{ id = "oldSafe", weight = 0.7, luckScaled = true },
		},
	},
}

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

	FIRST_DIG_ITEM = "copperWire", -- a player's first dig ever
	PITY_LIMIT = 150, -- digs without a luckScaled drop before one is guaranteed
	EARLY_PITY_LIMIT = 25, -- same, until the player has found their first Rare+

	EVENT_PILE_TYPE = "truck",
	-- Piles that appear for a while and are gone once emptied (never placed in the map).
	EVENT_PILES = { truck = true, windBlown = true, floodDebris = true } :: { [string]: boolean },
	-- Workers never go to these, and night items never come from these.
	NO_WORKERS = { truck = true, windBlown = true, floodDebris = true, hiddenStash = true } :: { [string]: boolean },
	NO_NIGHT_ITEMS = { truck = true, hiddenStash = true } :: { [string]: boolean },
	EVENT_LIFETIME = 180, -- seconds before an untouched event pile disappears
}
