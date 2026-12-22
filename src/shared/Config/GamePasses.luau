--!strict
-- Game Passes (bought once, kept forever). Create each in Creator Hub (Monetization > Passes) and
-- paste its id here. An id of 0 means "not on sale yet": the game treats nobody as owning it.
-- `price` (Robux) only shows when Roblox can't be asked for the real one.

export type Pass = { id: number, name: string, price: number, icon: string, text: string, order: number }

return {
	vip = {
		id = 0,
		name = "VIP",
		price = 149,
		icon = "⭐",
		text = "เงินขาย +20% และป้ายชื่อสีทอง VIP",
		order = 1,
	},
	doubleCash = {
		id = 0,
		name = "เงิน x2",
		price = 299,
		icon = "💸",
		text = "ขายของได้เงินสองเท่าตลอดไป",
		order = 2,
	},
	luckyForever = {
		id = 0,
		name = "โชค x2 ถาวร",
		price = 349,
		icon = "🍀",
		text = "เจอของหายากง่ายขึ้นตลอดไป",
		order = 3,
	},
	autoSell = {
		id = 0,
		name = "ขายอัตโนมัติ",
		price = 199,
		icon = "⚡",
		text = "กระสอบเต็มแล้วขายให้เอง",
		order = 4,
	},
	bigBag = {
		id = 0,
		name = "กระสอบ +10",
		price = 99,
		icon = "🎒",
		text = "กระสอบใส่ของได้เพิ่ม 10 ชิ้น",
		order = 5,
	},
	extraRooms = { -- R3 S5: rooms = the house's + Config/House.EXTRA_ROOMS
		id = 0,
		name = "ห้องลูกน้องพิเศษ",
		price = 199,
		icon = "🛏️",
		text = "จ้างลูกน้องได้เกินขนาดบ้าน 2 คน",
		order = 6,
	},
} :: { [string]: Pass }
