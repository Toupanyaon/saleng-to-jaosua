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
add("glassBottle", "ขวดแก้ว", "Common", 5, "🍾")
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
add("goldBar", "ทองคำแท่ง", "Legendary", 50000, "🪙")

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
