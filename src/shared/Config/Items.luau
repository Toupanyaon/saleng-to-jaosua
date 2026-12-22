--!strict
-- Every item a player can find. Values are base sell prices before multipliers.
-- Pure data (no Roblox APIs, no requires) so Lune can test it.

export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary"

export type ItemDef = {
	id: string,
	name: string,
	rarity: Rarity,
	value: number,
	icon: string, -- emoji placeholder until real art is uploaded
	imageId: string?, -- rbxassetid://... once uploaded; the UI prefers it over the emoji
	fixedPrice: boolean?, -- factory and event goods: no daily price changes
	factory: boolean?, -- made in the empire factory; sold only at the factory buyer
	category: string?, -- set for every item below (Config/ServerEvents CATEGORY_NAMES)
}

local byId: { [string]: ItemDef } = {}

local function add(id: string, name: string, rarity: Rarity, value: number, icon: string)
	byId[id] = { id = id, name = name, rarity = rarity, value = value, icon = icon }
end

-- Common
add("plasticBottle", "ขวดพลาสติก", "Common", 2, "🧴")
add("can", "กระป๋อง", "Common", 3, "🥫")
add("newspaper", "หนังสือพิมพ์เก่า", "Common", 2, "📰")
add("cardboard", "กระดาษลัง", "Common", 4, "📦")
add("glassBottle", "ขวดแก้ว", "Common", 5, "🥛")
-- Uncommon
add("copperWire", "สายไฟทองแดง", "Uncommon", 25, "🔌")
add("steelBar", "เหล็กเส้น", "Uncommon", 30, "🔩")
add("carBattery", "แบตรถเก่า", "Uncommon", 40, "🔋")
-- Rare
add("oldFan", "พัดลมโบราณ", "Rare", 150, "🌀")
add("oldBicycle", "จักรยานเก่า", "Rare", 180, "🚲")
add("crtTv", "ทีวีจอแก้ว", "Rare", 220, "📺")
-- Epic
add("antiqueClock", "นาฬิกาโบราณ", "Epic", 1200, "🕰️")
add("celadonVase", "แจกันลายคราม", "Epic", 1500, "🏺")
-- Legendary
add("goldNecklace", "สร้อยทอง 10 บาท", "Legendary", 15000, "📿")
add("oldSafe", "ตู้เซฟเก่า", "Legendary", 0, "🔐") -- opened on the spot; never stored in cargo
-- Safe contents
add("emptyPaper", "กระดาษเปล่า", "Common", 1, "📄")
add("oldBanknotes", "ธนบัตรเก่า", "Epic", 5000, "💵")
add("goldBar", "ทองคำแท่ง", "Legendary", 50000, "🥇")
-- Night market zone
add("plasticStool", "เก้าอี้พลาสติกแตก", "Common", 6, "🪑")
add("aluminumPot", "หม้ออะลูมิเนียมบุบ", "Uncommon", 45, "🍲")
add("neonSign", "ป้ายไฟนีออนเก่า", "Rare", 260, "💡")
add("arcadeCabinet", "ตู้เกมหยอดเหรียญ", "Epic", 1800, "🕹️")
add("brassNoodlePot", "หม้อก๋วยเตี๋ยวทองเหลือง", "Epic", 2000, "🍜")
add("jukebox", "ตู้เพลงหยอดเหรียญโบราณ", "Legendary", 20000, "🎶")
-- Temple district zone
add("oldTiffin", "ปิ่นโตสังกะสี", "Common", 8, "🥡")
add("woodenWindow", "บานหน้าต่างไม้เก่า", "Uncommon", 55, "🚪")
add("brassLamp", "ตะเกียงทองเหลือง", "Rare", 300, "🪔")
add("foodCabinet", "ตู้กับข้าวโบราณ", "Rare", 350, "🗄️")
add("teakChest", "หีบไม้สักโบราณ", "Epic", 2500, "🧰")
add("lacquerCabinet", "ตู้ลายรดน้ำโบราณ", "Legendary", 25000, "🏮")
-- Night items (R3): only from digs at night (Config/DayNight NIGHT_ITEM_CHANCE, LootTables.night)
add("stormLantern", "ตะเกียงเจ้าพายุ", "Rare", 320, "🏮")
add("transistorRadio", "วิทยุทรานซิสเตอร์โบราณ", "Epic", 2200, "📻")
add("filmCamera", "กล้องฟิล์มเก่า", "Epic", 2600, "📷")
add("goldPocketWatch", "นาฬิกาพกทองคำ", "Legendary", 30000, "⌚")
-- Things found where they belong (R4 V0, docs/plan/r4-claude-code-prompt.md 5.1): each only in the
-- piles of its place, or in the hidden stashes of the secret spots.
add("kiteOld", "ว่าวจุฬาเก่า", "Rare", 280, "🪁")
add("candyJar", "ขวดโหลขนมโบราณ", "Rare", 300, "🍬")
add("longtailModel", "เรือหางยาวจำลอง", "Epic", 2800, "🛶")
add("iceChest", "ถังน้ำแข็งสังกะสีโบราณ", "Rare", 340, "🛢️")
add("fanMotor", "มอเตอร์พัดลมทองแดง", "Uncommon", 70, "⚙️")
add("brassBell", "กระดิ่งเรือทองเหลือง", "Rare", 360, "🔔")
add("movieTicket", "ตั๋วหนังกลางแปลงเก่า", "Rare", 400, "🎟️")
add("stampSet", "แสตมป์ชุดหายาก", "Epic", 3000, "✉️")
add("oldCoins", "เหรียญบาทรุ่นเก่า", "Epic", 4000, "🔘")
add("musicBox", "กล่องดนตรีไขลาน", "Epic", 3500, "🎼")
add("brassLighter", "ไฟแช็กทองเหลืองโบราณ", "Legendary", 28000, "🔥")
-- Factory goods (empire level 3): fixed price, never in piles, own page in the collection book
add("copperCoil", "ม้วนทองแดง", "Uncommon", 800, "🧲")
add("repairedFan", "พัดลมซ่อมแล้ว", "Uncommon", 450, "🌬️")
add("aluminumBlock", "ก้อนอะลูมิเนียมอัด", "Uncommon", 260, "🧊")
add("plasticPellets", "เม็ดพลาสติกรีไซเคิล", "Uncommon", 180, "⚪")
for _, factoryId in { "copperCoil", "repairedFan", "aluminumBlock", "plasticPellets" } do
	byId[factoryId].fixedPrice = true
	byId[factoryId].factory = true
end

-- What kind of thing each item is (the dealer van buys one kind; see Config/ServerEvents).
local CATEGORY: { [string]: string } = {
	plasticBottle = "general",
	can = "metal",
	newspaper = "general",
	cardboard = "general",
	glassBottle = "general",
	copperWire = "metal",
	steelBar = "metal",
	carBattery = "electronics",
	oldFan = "electronics",
	oldBicycle = "metal",
	crtTv = "electronics",
	antiqueClock = "antique",
	celadonVase = "antique",
	goldNecklace = "valuable",
	oldSafe = "valuable",
	emptyPaper = "general",
	oldBanknotes = "valuable",
	goldBar = "valuable",
	plasticStool = "general",
	aluminumPot = "metal",
	neonSign = "electronics",
	arcadeCabinet = "electronics",
	brassNoodlePot = "antique",
	jukebox = "antique",
	oldTiffin = "metal",
	woodenWindow = "antique",
	brassLamp = "antique",
	foodCabinet = "antique",
	teakChest = "antique",
	lacquerCabinet = "antique",
	stormLantern = "antique",
	transistorRadio = "electronics",
	filmCamera = "electronics",
	goldPocketWatch = "valuable",
	kiteOld = "general",
	candyJar = "antique",
	longtailModel = "antique",
	iceChest = "metal",
	fanMotor = "metal",
	brassBell = "antique",
	movieTicket = "general",
	stampSet = "valuable",
	oldCoins = "valuable",
	musicBox = "antique",
	brassLighter = "valuable",
	copperCoil = "metal",
	repairedFan = "electronics",
	aluminumBlock = "metal",
	plasticPellets = "general",
}
for itemId, category in CATEGORY do
	assert(byId[itemId], "category for unknown item " .. itemId)
	byId[itemId].category = category
end

-- Uploaded pictures (see art/README.md). Paste the number from Asset Manager > Copy ID.
-- An empty string keeps the emoji. Pictures for every other item can be added here later.
local IMAGE_IDS: { [string]: string } = {
	can = "",
	cardboard = "",
	goldNecklace = "",
	newspaper = "",
	plasticBottle = "",
}
for itemId, assetId in IMAGE_IDS do
	local item = byId[itemId]
	if item and assetId ~= "" then
		item.imageId = if string.find(assetId, "rbxassetid://", 1, true) then assetId else "rbxassetid://" .. assetId
	end
end

local function isFixedPrice(itemId: string): boolean
	local item = byId[itemId]
	return item ~= nil and item.fixedPrice == true
end

return {
	byId = byId,
	isFixedPrice = isFixedPrice,
	IMAGE_IDS = IMAGE_IDS,

	SAFE_ID = "oldSafe",

	RARITY_ORDER = {
		Common = 1,
		Uncommon = 2,
		Rare = 3,
		Epic = 4,
		Legendary = 5,
	} :: { [Rarity]: number },

	RARITY_NAME = {
		Common = "ธรรมดา",
		Uncommon = "ดี",
		Rare = "หายาก",
		Epic = "มหากาพย์",
		Legendary = "ตำนาน",
	} :: { [Rarity]: string },

	-- RGB 0-255, turned into Color3 on the client. Bright enough to read on the red UI theme.
	RARITY_COLOR = {
		Common = { 235, 235, 235 },
		Uncommon = { 120, 230, 120 },
		Rare = { 110, 190, 255 },
		Epic = { 215, 150, 255 },
		Legendary = { 255, 215, 70 },
	} :: { [Rarity]: { number } },
}
