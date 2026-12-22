--!strict
-- Collection-book sets (round 2, phase R4): the book is grouped by zone, plus one set per dated
-- event (Config/Events). Finishing a set: a scene, a server-wide announcement, a free title, and
-- the set's items sell for BONUS more forever (a "set:<id>" cash Source in Multipliers, used only
-- when that item is sold). Event items are paid when found and never sold, so an event set gives
-- the scene, the announcement and the title.
-- Rules: docs/GAME_DESIGN.md "สมุดสะสมมีรางวัล R4". Pure data (no Roblox APIs, no requires).

export type SetDef = {
	id: string,
	name: string,
	icon: string,
	title: string, -- Config/Cosmetics title id
	items: { string }, -- Config/Items ids
}

return {
	BONUS = 0.1, -- +10% sale price for the items of a finished set

	-- Every item that is not an event item belongs to exactly one zone set or page (below). A zone
	-- set has what is first found there (items shared with later zones stay in the community set).
	-- Safe contents come from safes in community piles.
	sets = {
		{
			id = "community",
			name = "ชุมชน",
			icon = "🏘️",
			title = "titleSetCommunity",
			items = {
				"plasticBottle",
				"can",
				"newspaper",
				"cardboard",
				"glassBottle",
				"copperWire",
				"steelBar",
				"carBattery",
				"oldFan",
				"oldBicycle",
				"crtTv",
				"antiqueClock",
				"celadonVase",
				"goldNecklace",
				"oldSafe",
				"emptyPaper",
				"oldBanknotes",
				"goldBar",
			},
		},
		{
			id = "nightMarket",
			name = "ตลาดกลางคืน",
			icon = "🏮",
			title = "titleSetNightMarket",
			items = { "plasticStool", "aluminumPot", "neonSign", "arcadeCabinet", "brassNoodlePot", "jukebox" },
		},
		{
			id = "temple",
			name = "ย่านวัด",
			icon = "🛕",
			title = "titleSetTemple",
			items = { "oldTiffin", "woodenWindow", "brassLamp", "foodCabinet", "teakChest", "lacquerCabinet" },
		},
		{
			id = "night",
			name = "กลางคืน",
			icon = "🌙",
			title = "titleSetNight",
			items = { "stormLantern", "transistorRadio", "filmCamera", "goldPocketWatch" },
		},
		{
			id = "factory",
			name = "โรงงาน",
			icon = "🏭",
			title = "titleSetFactory",
			items = { "copperCoil", "repairedFan", "aluminumBlock", "plasticPellets" },
		},
	} :: { SetDef },

	-- Pages in the book that are not sets (R4): no title, no scene, no sale bonus.
	pages = {
		{
			id = "places",
			name = "ของตามที่",
			icon = "📍",
			items = { "kiteOld", "candyJar", "longtailModel", "iceChest", "fanMotor", "brassBell" },
		},
		{
			id = "secrets",
			name = "ของจากที่ลับ",
			icon = "✨",
			items = { "movieTicket", "stampSet", "oldCoins", "musicBox", "brassLighter" },
		},
	} :: { { id: string, name: string, icon: string, items: { string } } },

	-- One title per dated event (Config/Events id -> title id). The set's items are the event's.
	EVENT_TITLES = {
		songkran2027 = "titleSetSongkran2027",
	} :: { [string]: string },
}
