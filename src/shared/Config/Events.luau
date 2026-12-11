--!strict
-- Limited-time events. Adding one is only a new entry here: its dates are Thai calendar days
-- (Gregorian year; both ends included), and during them every normal pile has a `pileBonus` chance
-- to give one of its `items` instead. Event items go straight into the collection book and pay
-- `value` at once; they never enter the bag, so they can't be stolen.
-- Pure data (no Roblox APIs, no requires).

-- Shaped like Config/Items entries so the same UI can draw them.
export type EventItem = {
	id: string,
	name: string,
	rarity: "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary", -- how big the reveal is
	value: number, -- cash paid when found
	icon: string,
	weight: number,
}

export type EventDef = {
	id: string,
	name: string,
	icon: string,
	startDate: { number }, -- { year, month, day }
	endDate: { number },
	pileBonus: number, -- chance per dig, 0..1
	items: { EventItem },
	flagColors: { { number } }, -- RGB of the flags hung around the community while it runs
}

local list: { EventDef } = {
	{
		id = "songkran2027",
		name = "สงกรานต์ 2570",
		icon = "💦",
		startDate = { 2027, 4, 10 },
		endDate = { 2027, 4, 20 },
		pileBonus = 0.03,
		items = {
			{
				id = "silverBowl",
				name = "ขันน้ำเงินลายไทย",
				rarity = "Rare",
				value = 300,
				icon = "🥣",
				weight = 60,
			},
			{
				id = "bigWaterGun",
				name = "ปืนฉีดน้ำยักษ์",
				rarity = "Rare",
				value = 800,
				icon = "🔫",
				weight = 30,
			},
			{
				id = "jasmineGarland",
				name = "พวงมาลัยมะลิทอง",
				rarity = "Epic",
				value = 3000,
				icon = "🌼",
				weight = 10,
			},
		},
		flagColors = { { 60, 170, 255 }, { 255, 255, 255 }, { 255, 205, 60 }, { 255, 110, 170 } },
	},
}

local itemById: { [string]: EventItem } = {}
for _, event in list do
	for _, item in event.items do
		itemById[item.id] = item
	end
end

return { list = list, itemById = itemById }
