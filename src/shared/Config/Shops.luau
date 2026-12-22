--!strict
-- Every shop in the map (R4, docs/plan/r4-claude-code-prompt.md 3.5): the name on its sign, who
-- keeps it, and when it is open on the game clock (Shared/Shop/ShopHours). A "buyer" buys what
-- players find (its prices are in Config/Buyers under the same id); a "seller" sells to players.
-- Pure data + helpers (no Roblox APIs, no requires) so Lune can test it.

export type Shop = {
	id: string,
	name: string, -- on the sign, and in the shop window
	keeperId: string,
	keeper: string,
	kind: "buyer" | "seller",
	icon: string, -- minimap
	hours: { { number } }, -- { open, close } on the game clock; close <= open runs past midnight
	zone: string, -- Config/Zones id
	at: { number }?, -- x, z, yaw of new shops; the older ones are placed in tools/map/build.luau
}

local byId: { [string]: Shop } = {
	scrapShop = {
		id = "scrapShop",
		name = "ร้านรับซื้อของเก่า ป้าแจ่ม",
		keeperId = "jaem",
		keeper = "ป้าแจ่ม",
		kind = "buyer",
		icon = "♻️",
		hours = { { 0, 24 } },
		zone = "community",
	},
	repairShop = {
		id = "repairShop",
		name = "ร้านซ่อมเครื่องใช้ไฟฟ้า ช่างต้อม",
		keeperId = "tom",
		keeper = "ช่างต้อม",
		kind = "buyer",
		icon = "🔧",
		hours = { { 7, 20 } },
		zone = "community",
	},
	antiqueShop = {
		id = "antiqueShop",
		name = "ร้านของเก่าโบราณ อาแปะเล้ง",
		keeperId = "leng",
		keeper = "อาแปะเล้ง",
		kind = "buyer",
		icon = "🏺",
		hours = { { 10, 4 } },
		zone = "nightMarket",
	},
	goldShop = {
		id = "goldShop",
		name = "ห้างทองเฮียเพ้ง",
		keeperId = "peng",
		keeper = "เฮียเพ้ง",
		kind = "buyer",
		icon = "💰",
		hours = { { 9, 2 } },
		zone = "nightMarket",
	},
	brassShop = {
		id = "brassShop",
		name = "ร้านทองเหลืองยายผิน",
		keeperId = "pin",
		keeper = "ยายผิน",
		kind = "buyer",
		icon = "🪔",
		hours = { { 6, 19 } },
		zone = "temple",
	},
	factoryBuyer = {
		id = "factoryBuyer",
		name = "จุดรับซื้อโรงงาน",
		keeperId = "foreman",
		keeper = "นายช่างใหญ่",
		kind = "buyer",
		icon = "🏭",
		hours = { { 0, 24 } },
		zone = "community",
	},
	chickenRice = {
		id = "chickenRice",
		name = "ข้าวมันไก่เฮียตง",
		keeperId = "tong",
		keeper = "เฮียตง",
		kind = "seller",
		icon = "🍛",
		hours = { { 6, 15 }, { 17, 1 } },
		zone = "community",
		at = { -131, 92, 0 },
	},
	coffee = {
		id = "coffee",
		name = "กาแฟโบราณอาม่าหลิน",
		keeperId = "lin",
		keeper = "อาม่าหลิน",
		kind = "seller",
		icon = "☕",
		hours = { { 5, 13 } },
		zone = "community",
		at = { 131, -40, 0 },
	},
	grocery = {
		id = "grocery",
		name = "โชห่วยยายบุญ",
		keeperId = "boon",
		keeper = "ยายบุญ",
		kind = "seller",
		icon = "🏪",
		hours = { { 0, 24 } },
		zone = "nightMarket",
		at = { -176, 300, -90 },
	},
	hardware = {
		id = "hardware",
		name = "ร้านฮาร์ดแวร์พี่หนุ่ม",
		keeperId = "num",
		keeper = "พี่หนุ่ม",
		kind = "seller",
		icon = "🔨",
		hours = { { 8, 18 } },
		zone = "community",
		at = { -131, -40, 0 },
	},
	garage = {
		id = "garage",
		name = "ปั๊มและอู่ช่างเอก",
		keeperId = "ek",
		keeper = "ช่างเอก",
		kind = "seller",
		icon = "⛽",
		hours = { { 0, 24 } },
		zone = "temple",
		at = { 176, 470, -90 },
	},
}

return {
	byId = byId,
	order = {
		"scrapShop",
		"repairShop",
		"antiqueShop",
		"goldShop",
		"brassShop",
		"factoryBuyer",
		"chickenRice",
		"coffee",
		"grocery",
		"hardware",
		"garage",
	},
	CHECK_INTERVAL = 1, -- seconds between checks for shops opening and closing
}
