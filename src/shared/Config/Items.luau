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

return {
	byId = byId,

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

	-- RGB 0-255, turned into Color3 on the client.
	RARITY_COLOR = {
		Common = { 200, 200, 200 },
		Uncommon = { 90, 200, 90 },
		Rare = { 70, 150, 255 },
		Epic = { 180, 90, 255 },
		Legendary = { 255, 200, 40 },
	} :: { [Rarity]: { number } },
}
