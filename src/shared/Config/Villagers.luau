--!strict
-- Round 3, phase S3: villagers who walk around, give small repeatable requests and become
-- friends (docs/plan/r3-claude-code-prompt.md section 5, docs/GAME_DESIGN.md "รอบ 3 / S3").
-- Pure data (no Roblox APIs, no requires).

export type Villager = {
	id: string,
	name: string,
	icon: string,
	zone: string, -- where they walk (the zone that must be unlocked to meet them)
	nightOnly: boolean?,
	perk: string, -- what each friendship level gives, shown in the quest window
	greeting: { string }, -- one is picked when the player talks with no request to give
	busy: string, -- said while the request cooldown runs
}

-- kind:
--   deliver   bring `item` x target (bag first, then the vehicle within DELIVER_VEHICLE_RANGE)
--   digPile   dig piles of `pileType` x target
--   digAny    dig anywhere x target
--   sellAt    earn target baht (after bonuses) selling at `buyer` (`night` = only at night)
--   combo     reach a combo of target in one run
--   digLucky  dig a pile while it is lucky x target
--   findRare  find a Rare or better item by digging (not stealing) x target
export type Request = {
	id: string,
	villager: string,
	text: string,
	kind: string,
	target: number,
	item: string?,
	pileType: string?,
	buyer: string?,
	night: boolean?,
	zone: string?, -- only offered once this zone is unlocked
}

local villagers: { Villager } = {
	{
		id = "uncleLek",
		name = "ลุงเหล็ก ช่างเชื่อม",
		icon = "👨‍🔧",
		zone = "community",
		perk = "ลูกน้องทำงานเร็วขึ้น +5%",
		greeting = {
			"ว่าไงไอ้หนู วันนี้คุ้ยได้อะไรดีๆ บ้าง",
			"เหล็กดีๆ หายากขึ้นทุกวัน เจอแล้วเอามาให้ลุงดูนะ",
		},
		busy = "ลุงยังเชื่อมงานเก่าไม่เสร็จเลย เดี๋ยวค่อยมาใหม่นะ",
	},
	{
		id = "auntSri",
		name = "ป้าศรี ข้าวแกง",
		icon = "👩‍🍳",
		zone = "community",
		perk = "เวลาต่อคอมโบนานขึ้น +0.5 วิ",
		greeting = {
			"กินข้าวหรือยังลูก คุ้ยขยะทั้งวันต้องกินให้อิ่มนะ",
			"วันนี้ป้าทำแกงเขียวหวาน หอมไปทั้งซอยเลย",
		},
		busy = "ป้ากำลังตักแกงให้ลูกค้าอยู่ เดี๋ยวค่อยมาคุยนะลูก",
	},
	{
		id = "nongBall",
		name = "น้องบอล เด็กเก็บขวด",
		icon = "👦",
		zone = "community",
		perk = "บอกตำแหน่งกองนำโชค",
		greeting = {
			"พี่ๆ ผมรู้นะว่ากองไหนจะมีของดี",
			"โตขึ้นผมจะมีซาเล้งเป็นของตัวเองบ้าง!",
		},
		busy = "ผมไปเก็บขวดก่อนนะพี่ เดี๋ยวกลับมา",
	},
	{
		id = "jeMuay",
		name = "เจ๊หมวย แม่ค้า",
		icon = "👩‍🦱",
		zone = "nightMarket",
		nightOnly = true,
		perk = "ขายที่ร้านของเก่าโบราณและร้านทองได้ +2%",
		greeting = {
			"มาๆ ตลาดกลางคืนของดีเยอะ แต่ต้องตาไวนะ",
			"กลางคืนร้านในตลาดให้ราคาดีกว่ากลางวันนะ รู้ยัง",
		},
		busy = "เจ๊ยุ่งกับลูกค้าอยู่ เดี๋ยวค่อยแวะมาใหม่นะ",
	},
	{
		id = "taPiak",
		name = "ตาเปี๊ยก นักสะสมของเก่า",
		icon = "👴",
		zone = "community",
		perk = "โอกาสคุ้ยเบิ้ล +1%",
		greeting = {
			"ของเก่าทุกชิ้นมีเรื่องเล่านะ ไอ้หนู",
			"สมัยตายังหนุ่ม ย่านนี้ยังเป็นทุ่งนาอยู่เลย",
		},
		busy = "ตากำลังนั่งพักขาอยู่ เดี๋ยวค่อยมาใหม่นะ",
	},
}

local requests: { Request } = {
	{
		id = "lekSteel",
		villager = "uncleLek",
		text = "ลุงอยากได้เหล็กเส้น 5 เส้น",
		kind = "deliver",
		item = "steelBar",
		target = 5,
	},
	{
		id = "lekCopper",
		villager = "uncleLek",
		text = "ช่วยหาสายไฟทองแดง 8 เส้นให้หน่อย",
		kind = "deliver",
		item = "copperWire",
		target = 8,
	},
	{
		id = "lekElectronics",
		villager = "uncleLek",
		text = "ไปคุ้ยกองเครื่องใช้ไฟฟ้าให้ลุง 15 ครั้ง",
		kind = "digPile",
		pileType = "electronics",
		target = 15,
	},
	{
		id = "lekRepair",
		villager = "uncleLek",
		text = "ขายของที่ร้านซ่อมให้ได้ ฿2,000",
		kind = "sellAt",
		buyer = "repairShop",
		target = 2000,
	},
	{
		id = "sriGlass",
		villager = "auntSri",
		text = "ป้าขาดขวดแก้ว 5 ใบ",
		kind = "deliver",
		item = "glassBottle",
		target = 5,
	},
	{
		id = "sriTiffin",
		villager = "auntSri",
		text = "เอาปิ่นโตสังกะสีมาให้ป้า 3 ใบ",
		kind = "deliver",
		item = "oldTiffin",
		target = 3,
		zone = "temple",
	},
	{
		id = "sriDig",
		villager = "auntSri",
		text = "คุ้ยขยะให้ครบ 30 ครั้งนะลูก",
		kind = "digAny",
		target = 30,
	},
	{
		id = "sriCombo",
		villager = "auntSri",
		text = "ทำคอมโบให้ถึง 20 ให้ป้าดูหน่อย",
		kind = "combo",
		target = 20,
	},
	{
		id = "ballPlastic",
		villager = "nongBall",
		text = "พี่ๆ ขวดพลาสติก 10 ขวดได้ไหม",
		kind = "deliver",
		item = "plasticBottle",
		target = 10,
	},
	{
		id = "ballLucky",
		villager = "nongBall",
		text = "ไปคุ้ยกองนำโชคให้หน่อย 3 ครั้ง",
		kind = "digLucky",
		target = 3,
	},
	{
		id = "ballCans",
		villager = "nongBall",
		text = "หากระป๋องให้ 10 ใบ",
		kind = "deliver",
		item = "can",
		target = 10,
	},
	{
		id = "ballTruck",
		villager = "nongBall",
		text = "ไปคุ้ยกองรถขยะกัน!",
		kind = "digPile",
		pileType = "truck",
		target = 2,
	},
	{
		id = "muayPots",
		villager = "jeMuay",
		text = "เจ๊อยากได้หม้ออะลูมิเนียม 3 ใบ",
		kind = "deliver",
		item = "aluminumPot",
		target = 3,
		zone = "nightMarket",
	},
	{
		id = "muayAntique",
		villager = "jeMuay",
		text = "ขายของที่ร้านของเก่าโบราณให้ได้ ฿5,000 คืนนี้",
		kind = "sellAt",
		buyer = "antiqueShop",
		night = true,
		target = 5000,
		zone = "nightMarket",
	},
	{
		id = "muayLantern",
		villager = "jeMuay",
		text = "หาตะเกียงเจ้าพายุมาให้เจ๊ 1 อัน",
		kind = "deliver",
		item = "stormLantern",
		target = 1,
		zone = "nightMarket",
	},
	{
		id = "muayDig",
		villager = "jeMuay",
		text = "คุ้ยกองตลาดกลางคืน 20 ครั้ง",
		kind = "digPile",
		pileType = "nightMarket",
		target = 20,
		zone = "nightMarket",
	},
	{
		id = "piakClock",
		villager = "taPiak",
		text = "ตาอยากดูนาฬิกาโบราณสักเรือน",
		kind = "deliver",
		item = "antiqueClock",
		target = 1,
	},
	{
		id = "piakWindow",
		villager = "taPiak",
		text = "หาบานหน้าต่างไม้เก่ามาให้ตา 3 บาน",
		kind = "deliver",
		item = "woodenWindow",
		target = 3,
		zone = "temple",
	},
	{
		id = "piakTemple",
		villager = "taPiak",
		text = "ไปคุ้ยกองของเก่าย่านวัด 15 ครั้ง",
		kind = "digPile",
		pileType = "templeDistrict",
		target = 15,
		zone = "temple",
	},
	{
		id = "piakRare",
		villager = "taPiak",
		text = "เจอของหายากขึ้นไปสักชิ้นแล้วมาเล่าให้ตาฟัง",
		kind = "findRare",
		target = 1,
	},
}

local byId: { [string]: Villager } = {}
for _, villager in villagers do
	byId[villager.id] = villager
end
local requestById: { [string]: Request } = {}
for _, request in requests do
	requestById[request.id] = request
end

return {
	list = villagers,
	byId = byId,
	requests = requests,
	requestById = requestById,

	-- Friendship: total points needed for levels 1..5.
	LEVEL_POINTS = { 3, 8, 15, 25, 40 },
	REQUEST_BASE_REWARD = 120, -- x Daily.TIER_FACTOR of the player's vehicle
	REQUEST_COOLDOWN = 300, -- seconds (os.time()) after a request is handed in or cancelled
	DELIVER_VEHICLE_RANGE = 30,

	-- What each level gives (x level).
	PERK_AFK = 0.05, -- uncleLek: afkIncome "add" Source villager:uncleLek
	PERK_COMBO_WINDOW = 0.5, -- auntSri: seconds added to DigFun.COMBO_WINDOW
	PERK_DOUBLE_CHANCE = 0.01, -- taPiak: added to DigFun.DOUBLE_CHANCE
	PERK_NIGHT_SHOP = 0.02, -- jeMuay: sale price at PERK_SHOPS ("add" cash Source villager:jeMuay)
	PERK_SHOPS = { "antiqueShop", "goldShop" },
	-- nongBall: pins on lucky piles in the zone you stand in (level 1+), every zone (level 3+),
	-- and lucky piles give you +0.5 more luck at level 5.
	PERK_PIN_ALL_LEVEL = 3,
	PERK_LUCKY_LEVEL = 5,
	PERK_LUCKY_LUCK = 0.5, -- added to DigFun.LUCKY_LUCK for that player

	-- Walking (client models, positions computed from the server clock on both sides).
	WALK_SPEED = 6,
	FACE_DISTANCE = 10, -- stop and face the local player this close
	TALK_DISTANCE = 12, -- the server's distance check
	-- The client lets a villager stand still near you for at most this long; the server accepts a
	-- talk if you were near any point the villager passed in that time (+ a little slack).
	MAX_LAG = 60,
	CATCH_UP_SPEED = 1.5, -- x WALK_SPEED while the client catches up after standing still
	TALK_WINDOW = 65,
	TALK_SESSION_SECONDS = 300, -- a dialog's buttons work this long after talking
	TALK_LEAVE_DISTANCE = 20, -- ...and while you stay this close to where you talked
}
