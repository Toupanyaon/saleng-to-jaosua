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
}

return {
	piles = piles,

	-- What is inside an old safe, rolled the moment one is found.
	safe = {
		{ id = "emptyPaper", weight = 60 },
		{ id = "oldBanknotes", weight = 35, luckScaled = true },
		{ id = "goldBar", weight = 5, luckScaled = true },
	} :: { Entry },

	FIRST_DIG_ITEM = "copperWire", -- a player's first dig ever
	PITY_LIMIT = 150, -- digs without a luckScaled drop before one is guaranteed
	EARLY_PITY_LIMIT = 40, -- same, until the player has found their first Rare+

	EVENT_PILE_TYPE = "truck",
	EVENT_INTERVAL = 600, -- seconds between garbage-truck events
	EVENT_INTERVAL_STUDIO = 120,
	EVENT_LIFETIME = 180, -- seconds before an untouched event pile disappears
}
