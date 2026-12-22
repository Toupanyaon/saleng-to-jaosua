--!strict
-- Lifetime achievements ("ความสำเร็จ"), shown on their own page in the collection book.
-- Each pays cash scaled to the player's vehicle when done; every TITLE_EVERY of them unlocks a free
-- title. Pure data (no Roblox APIs, no requires). Rules: Shared/Achievements/AchievementLogic.
--
-- Kinds:
--   stat       a lifetime counter in Data.Stats reaches `target` (see STATS)
--   collection `target` items in the collection book (0 = every findable item)
--   zones      every zone unlocked
--   vehicle    owns `vehicle` or a better one
--   empire     empire at level `target` or above
--   streak     a login streak of `target` days
--   workers    `target` workers hired (R3)
--   house      worker house at level `target` or above (R3)
--   friends    top friendship with `target` villagers (0 = every villager) (R3)
--   story      `target` story chapters finished (R3)

export type Kind =
	"stat"
	| "collection"
	| "zones"
	| "vehicle"
	| "empire"
	| "streak"
	| "workers"
	| "house"
	| "friends"
	| "story"

export type Achievement = {
	id: string, -- saved in player data: never rename
	name: string,
	icon: string,
	kind: Kind,
	stat: string?,
	target: number?,
	vehicle: string?,
}

-- Lifetime counters kept in Data.Stats (missing = 0).
local STATS = {
	digs = "คุ้ย", -- every dig that found something
	earned = "เงินจากการขาย", -- cash the player kept from sales
	sales = "ขาย", -- sales at shops and the yard
	rares = "ของหายากขึ้นไป",
	epics = "ของมหากาพย์",
	legendaries = "ของตำนาน",
	safes = "เปิดตู้เซฟ",
	truckDigs = "คุ้ยกองรถขยะ",
	questDays = "วันที่ทำเควสครบ",
	crews = "ตั้งแก๊ง",
	recovered = "ทวงของคืน",
	nightDigs = "คุ้ยตอนกลางคืน", -- R3
}

-- Thresholds are placed with tests/Progression so something new comes at least every 20 minutes in
-- the first 3 hours and every 45 minutes up to hour 12 (BalanceTest checks it).
local list: { Achievement } = {
	{
		id = "dig100",
		name = "คุ้ย 100 ครั้ง",
		icon = "⛏️",
		kind = "stat",
		stat = "digs",
		target = 100,
	},
	{
		id = "dig1000",
		name = "คุ้ย 1,000 ครั้ง",
		icon = "⛏️",
		kind = "stat",
		stat = "digs",
		target = 1000,
	},
	{
		id = "dig1500",
		name = "คุ้ย 1,500 ครั้ง",
		icon = "⛏️",
		kind = "stat",
		stat = "digs",
		target = 1500,
	},
	{
		id = "dig10000",
		name = "คุ้ย 10,000 ครั้ง",
		icon = "⛏️",
		kind = "stat",
		stat = "digs",
		target = 10000,
	},
	{
		id = "dig11500",
		name = "คุ้ย 11,500 ครั้ง",
		icon = "⛏️",
		kind = "stat",
		stat = "digs",
		target = 11500,
	},
	{
		id = "dig25000",
		name = "คุ้ย 25,000 ครั้ง",
		icon = "⛏️",
		kind = "stat",
		stat = "digs",
		target = 25000,
	},
	{
		id = "earn10000",
		name = "ขายรวม ฿10,000",
		icon = "💰",
		kind = "stat",
		stat = "earned",
		target = 10000,
	},
	{
		id = "earn400000",
		name = "ขายรวม ฿400,000",
		icon = "💰",
		kind = "stat",
		stat = "earned",
		target = 400000,
	},
	{
		id = "earn750000",
		name = "ขายรวม ฿750,000",
		icon = "💰",
		kind = "stat",
		stat = "earned",
		target = 750000,
	},
	{
		id = "earn1000000",
		name = "ขายรวม ฿1,000,000",
		icon = "💰",
		kind = "stat",
		stat = "earned",
		target = 1000000,
	},
	{
		id = "earn3000000",
		name = "ขายรวม ฿3,000,000",
		icon = "💰",
		kind = "stat",
		stat = "earned",
		target = 3000000,
	},
	{
		id = "earn5000000",
		name = "ขายรวม ฿5,000,000",
		icon = "💰",
		kind = "stat",
		stat = "earned",
		target = 5000000,
	},
	{
		id = "earn7500000",
		name = "ขายรวม ฿7,500,000",
		icon = "💰",
		kind = "stat",
		stat = "earned",
		target = 7500000,
	},
	{
		id = "earn9000000",
		name = "ขายรวม ฿9,000,000",
		icon = "💰",
		kind = "stat",
		stat = "earned",
		target = 9000000,
	},
	{
		id = "earn100000000",
		name = "ขายรวม ฿100,000,000",
		icon = "💰",
		kind = "stat",
		stat = "earned",
		target = 100000000,
	},
	{
		id = "sell10",
		name = "ขายของ 10 รอบ",
		icon = "🏪",
		kind = "stat",
		stat = "sales",
		target = 10,
	},
	{
		id = "sell50",
		name = "ขายของ 50 รอบ",
		icon = "🏪",
		kind = "stat",
		stat = "sales",
		target = 50,
	},
	{
		id = "sell100",
		name = "ขายของ 100 รอบ",
		icon = "🏪",
		kind = "stat",
		stat = "sales",
		target = 100,
	},
	{
		id = "sell250",
		name = "ขายของ 250 รอบ",
		icon = "🏪",
		kind = "stat",
		stat = "sales",
		target = 250,
	},
	{
		id = "sell275",
		name = "ขายของ 275 รอบ",
		icon = "🏪",
		kind = "stat",
		stat = "sales",
		target = 275,
	},
	{
		id = "sell300",
		name = "ขายของ 300 รอบ",
		icon = "🏪",
		kind = "stat",
		stat = "sales",
		target = 300,
	},
	{
		id = "sell500",
		name = "ขายของ 500 รอบ",
		icon = "🏪",
		kind = "stat",
		stat = "sales",
		target = 500,
	},
	{
		id = "rare100",
		name = "เจอของหายาก 100 ชิ้น",
		icon = "💎",
		kind = "stat",
		stat = "rares",
		target = 100,
	},
	{
		id = "rare800",
		name = "เจอของหายาก 800 ชิ้น",
		icon = "💎",
		kind = "stat",
		stat = "rares",
		target = 800,
	},
	{
		id = "rare900",
		name = "เจอของหายาก 900 ชิ้น",
		icon = "💎",
		kind = "stat",
		stat = "rares",
		target = 900,
	},
	{
		id = "rare2500",
		name = "เจอของหายาก 2,500 ชิ้น",
		icon = "💎",
		kind = "stat",
		stat = "rares",
		target = 2500,
	},
	{
		id = "rare4000",
		name = "เจอของหายาก 4,000 ชิ้น",
		icon = "💎",
		kind = "stat",
		stat = "rares",
		target = 4000,
	},
	{
		id = "rare4700",
		name = "เจอของหายาก 4,700 ชิ้น",
		icon = "💎",
		kind = "stat",
		stat = "rares",
		target = 4700,
	},
	{
		id = "rare5800",
		name = "เจอของหายาก 5,800 ชิ้น",
		icon = "💎",
		kind = "stat",
		stat = "rares",
		target = 5800,
	},
	{
		id = "firstEpic",
		name = "เจอของมหากาพย์ชิ้นแรก",
		icon = "🟣",
		kind = "stat",
		stat = "epics",
		target = 1,
	},
	{
		id = "firstLegend",
		name = "เจอของตำนานชิ้นแรก",
		icon = "🌟",
		kind = "stat",
		stat = "legendaries",
		target = 1,
	},
	{
		id = "book15",
		name = "สมุดสะสม 15 ชิ้น",
		icon = "📖",
		kind = "collection",
		target = 15,
	},
	{
		id = "bookAll",
		name = "สมุดสะสมครบเล่ม",
		icon = "📚",
		kind = "collection",
		target = 0,
	},
	{ id = "allZones", name = "ปลดล็อกทุกโซน", icon = "🗺️", kind = "zones" },
	{
		id = "safe10",
		name = "เปิดตู้เซฟ 10 ใบ",
		icon = "🔐",
		kind = "stat",
		stat = "safes",
		target = 10,
	},
	{
		id = "truck50",
		name = "คุ้ยกองรถขยะ 50 ครั้ง",
		icon = "🚛",
		kind = "stat",
		stat = "truckDigs",
		target = 50,
	},
	{
		id = "quest7",
		name = "ทำเควสครบ 7 วัน",
		icon = "📜",
		kind = "stat",
		stat = "questDays",
		target = 7,
	},
	{
		id = "streak7",
		name = "ล็อกอินติดกัน 7 วัน",
		icon = "📅",
		kind = "streak",
		target = 7,
	},
	{
		id = "firstCrew",
		name = "ตั้งแก๊งครั้งแรก",
		icon = "👥",
		kind = "stat",
		stat = "crews",
		target = 1,
	},
	{
		id = "firstRecover",
		name = "ทวงของคืนจากขโมย",
		icon = "🛡️",
		kind = "stat",
		stat = "recovered",
		target = 1,
	},
	-- Round 3: night, the worker house, villagers and the story.
	{
		id = "night500",
		name = "คุ้ยตอนกลางคืน 500 ครั้ง",
		icon = "🌙",
		kind = "stat",
		stat = "nightDigs",
		target = 500,
	},
	{
		id = "firstWorker",
		name = "จ้างลูกน้องคนแรก",
		icon = "👷",
		kind = "workers",
		target = 1,
	},
	{ id = "workers10", name = "มีลูกน้อง 10 คน", icon = "👷", kind = "workers", target = 10 },
	{ id = "mansion", name = "สร้างคฤหาสน์", icon = "🏰", kind = "house", target = 4 },
	{
		id = "firstBestFriend",
		name = "สนิทขั้น 5 กับชาวบ้านคนแรก",
		icon = "💛",
		kind = "friends",
		target = 1,
	},
	{
		id = "allBestFriends",
		name = "สนิทขั้น 5 กับชาวบ้านครบทุกคน",
		icon = "💛",
		kind = "friends",
		target = 0,
	},
	{
		id = "story3",
		name = "จบเนื้อเรื่องบท 3",
		icon = "📜",
		kind = "story",
		target = 3,
	},
	{
		id = "storyAll",
		name = "จบเนื้อเรื่องครบทุกบท",
		icon = "🧰",
		kind = "story",
		target = 6,
	},
}

local byId: { [string]: Achievement } = {}
for _, achievement in list do
	byId[achievement.id] = achievement
end

return {
	list = list,
	byId = byId,
	STATS = STATS,
	-- Cash for each achievement, by the vehicle the player has when it is done.
	-- About two minutes of a free player's income with that vehicle.
	REWARD_BY_VEHICLE = {
		saleng = 1000,
		motorSaleng = 5000,
		pickup = 10000,
		sixWheeler = 15000,
		craneTruck = 20000,
		tenWheeler = 30000,
		trailerTruck = 50000,
		jaosuaTruck = 100000,
	} :: { [string]: number },
	TITLE_EVERY = 5,
	-- Free titles (Config/Cosmetics, not sold): the first at TITLE_EVERY achievements, then each
	-- TITLE_EVERY more.
	TITLES = {
		"titleRookie",
		"titleSharpEye",
		"titleGoldHands",
		"titleAntiqueSage",
		"titleYardBoss",
		"titleSalengKing",
		"titleJunkLegend",
	},
}
