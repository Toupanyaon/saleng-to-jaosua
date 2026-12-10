--!strict
-- Numbers for the daily systems: prices, login streak rewards, quests, potions.
-- Pure data (no Roblox APIs, no requires).

export type DailyReward = {
	kind: "cash" | "luckPotion" | "cashPotion" | "safeAndPaint",
	amount: number?, -- cash: base amount, multiplied by the tier factor; potions: seconds
	paint: string?, -- safeAndPaint: cosmetic paint id
	fallbackCash: number?, -- safeAndPaint: base cash if the paint is already owned
}

export type QuestDef = {
	id: string,
	text: string, -- shown to the player; %d is replaced by the target
	npc: string, -- key into NPCS
	target: number,
	requiresZone: string?, -- not offered until this zone is unlocked
	deliverItem: string?, -- delivery quests: item taken from the bag (and vehicle when near)
}

return {
	-- Daily buy prices (Shared/Economy/DailyPrices)
	PRICE_MIN = 0.8,
	PRICE_MAX = 1.3,
	PRICE_STEP = 0.05,
	PRICE_HOT = 1.4, -- one "hot item" per shop each day

	-- Vehicle tier -> reward multiplier for daily cash rewards (quests, login streak, referrals)
	TIER_FACTOR = {
		saleng = 1,
		motorSaleng = 3,
		pickup = 10,
		sixWheeler = 40,
		craneTruck = 80,
		tenWheeler = 150,
		trailerTruck = 250,
		jaosuaTruck = 400,
	} :: { [string]: number },

	-- 7-day login streak, index = streak day
	REWARDS = {
		{ kind = "cash", amount = 200 },
		{ kind = "cash", amount = 300 },
		{ kind = "luckPotion", amount = 900 },
		{ kind = "cash", amount = 500 },
		{ kind = "cashPotion", amount = 900 },
		{ kind = "cash", amount = 800 },
		{ kind = "safeAndPaint", paint = "silverPaint", fallbackCash = 1000 },
	} :: { DailyReward },

	-- Daily quests
	QUESTS_PER_DAY = 3,
	QUEST_BASE_REWARD = 150,
	DELIVER_VEHICLE_RANGE = 30, -- studs: delivery quests take from the vehicle only this close

	NPCS = {
		auntie = { name = "ป้าแจ่ม ร้านรับซื้อ", icon = "👵" },
		mechanic = { name = "ช่างร้านซ่อม", icon = "🔧" },
		goldBro = { name = "เฮียร้านทอง", icon = "💰" },
	} :: { [string]: { name: string, icon: string } },

	QUESTS = {
		{ id = "dig", text = "คุ้ยขยะ %d ครั้ง", npc = "auntie", target = 40 },
		{
			id = "findGood",
			text = 'หาของระดับ "ดี" ขึ้นไป %d ชิ้น',
			npc = "auntie",
			target = 6,
		},
		{
			id = "deliverWire",
			text = "ส่งสายไฟทองแดง %d เส้น",
			npc = "mechanic",
			target = 10,
			deliverItem = "copperWire",
		},
		{
			id = "sellRepair",
			text = "ขายของที่ร้านซ่อมให้ได้ ฿%d",
			npc = "mechanic",
			target = 1500,
		},
		{
			id = "truckPile",
			text = "คุ้ยกองรถขยะ %d ครั้ง",
			npc = "auntie",
			target = 3,
		},
		{
			id = "sellAntique",
			text = "ขายของที่ร้านของเก่าโบราณ %d ชิ้น",
			npc = "goldBro",
			target = 3,
			requiresZone = "nightMarket",
		},
		{
			id = "findRare",
			text = 'หาของระดับ "หายาก" ขึ้นไป %d ชิ้น',
			npc = "goldBro",
			target = 1,
		},
	} :: { QuestDef },

	-- Potions (also bought with Robux later)
	POTION_MULTIPLIER = 2,
}
