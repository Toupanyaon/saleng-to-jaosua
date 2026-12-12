--!strict
-- Upgrade ladders. Players buy them in order; the server always picks "the next tier",
-- so a client can never ask for a specific tier or price.
-- Pure data + helpers (no Roblox APIs) so Lune can test it.

export type Vehicle = {
	id: string,
	name: string,
	capacity: number, -- items the vehicle can carry
	maxSpeed: number, -- studs per second when driving forward
	turnRate: number, -- radians per second at full steer
	passengerSeats: number, -- seats for friends besides the driver
	price: number,
}
export type Tool = { id: string, name: string, digTime: number, luck: number, price: number }
export type Bag = { id: string, name: string, capacity: number, price: number }

-- Add new tiers at the end; ids are saved in player data, so never rename one.
local vehicles: { Vehicle } = {
	{
		id = "saleng",
		name = "ซาเล้งถีบ",
		capacity = 15,
		maxSpeed = 18,
		turnRate = 2.4,
		passengerSeats = 0,
		price = 0,
	},
	{
		id = "motorSaleng",
		name = "ซาเล้งเครื่อง",
		capacity = 35,
		maxSpeed = 30,
		turnRate = 2.2,
		passengerSeats = 1,
		price = 4400,
	},
	{
		id = "pickup",
		name = "กระบะ",
		capacity = 80,
		maxSpeed = 40,
		turnRate = 1.9,
		passengerSeats = 2,
		price = 68000,
	},
	{
		id = "sixWheeler",
		name = "หกล้อ",
		capacity = 200,
		maxSpeed = 45,
		turnRate = 1.5,
		passengerSeats = 2,
		price = 180_000,
	},
	{
		id = "craneTruck",
		name = "รถเฮี๊ยบ",
		capacity = 320,
		maxSpeed = 47,
		turnRate = 1.4,
		passengerSeats = 2,
		price = 230_000,
	},
	{
		id = "tenWheeler",
		name = "สิบล้อ",
		capacity = 500,
		maxSpeed = 50,
		turnRate = 1.2,
		passengerSeats = 2,
		price = 1_700_000,
	},
	{
		id = "trailerTruck",
		name = "รถพ่วง",
		capacity = 800,
		maxSpeed = 54,
		turnRate = 1.1,
		passengerSeats = 2,
		price = 8_500_000,
	},
	{
		id = "jaosuaTruck",
		name = "รถเจ้าสัว",
		capacity = 1200,
		maxSpeed = 60,
		turnRate = 1.2,
		passengerSeats = 2,
		price = 15_000_000,
	},
}

local tools: { Tool } = {
	{ id = "hands", name = "มือเปล่า", digTime = 2.0, luck = 1, price = 0 },
	{ id = "stick", name = "ไม้เขี่ย", digTime = 1.4, luck = 1.1, price = 50 },
	{ id = "tongs", name = "คีม", digTime = 1.0, luck = 1.25, price = 4600 },
	{ id = "hook", name = "ตะขอเหล็ก", digTime = 0.9, luck = 1.4, price = 200_000 },
	{
		id = "leatherGloves",
		name = "ถุงมือหนังช่าง",
		digTime = 0.8,
		luck = 1.6,
		price = 230_000,
	},
	{
		id = "metalDetector",
		name = "เครื่องตรวจโลหะ",
		digTime = 0.7,
		luck = 1.9,
		price = 740_000,
	},
	{
		id = "bigMagnet",
		name = "แม่เหล็กยักษ์",
		digTime = 0.6,
		luck = 2.3,
		price = 1_200_000,
	},
}

local bags: { Bag } = {
	{ id = "sack", name = "กระสอบป่าน", capacity = 5, price = 0 },
	{ id = "bigSack", name = "กระสอบใหญ่", capacity = 10, price = 18000 },
	{ id = "giantSack", name = "กระสอบยักษ์", capacity = 20, price = 120_000 },
	{ id = "doubleSack", name = "กระสอบปุ๋ยคู่", capacity = 30, price = 220_000 },
	{ id = "backBasket", name = "ตะกร้าสะพายหลัง", capacity = 45, price = 660_000 },
	{ id = "handCart", name = "รถเข็นมือ", capacity = 60, price = 1_000_000 },
}

local function indexOf<T>(list: { T & { id: string } }, id: string): number?
	for i, entry in list do
		if entry.id == id then
			return i
		end
	end
	return nil
end

local Upgrades = {
	vehicles = vehicles,
	tools = tools,
	bags = bags,
	WALK_SPEED = 16, -- on foot, the same for everyone

	-- Free paint colors for vehicles (RGB). Index 1 is the default. Saved by index.
	PAINT_COLORS = {
		{ 200, 40, 40 }, -- แดง
		{ 230, 180, 50 }, -- ทอง
		{ 245, 245, 240 }, -- ขาว
		{ 60, 120, 210 }, -- ฟ้า
		{ 60, 160, 90 }, -- เขียว
		{ 240, 130, 40 }, -- ส้ม
		{ 230, 110, 170 }, -- ชมพู
		{ 50, 50, 55 }, -- ดำ
	} :: { { number } },
}

-- Unknown ids (renamed tiers, corrupted saves) fall back to the first tier.
function Upgrades.vehicle(id: string): Vehicle
	return vehicles[indexOf(vehicles, id) or 1]
end

function Upgrades.tool(id: string): Tool
	return tools[indexOf(tools, id) or 1]
end

function Upgrades.bag(id: string): Bag
	return bags[indexOf(bags, id) or 1]
end

function Upgrades.nextVehicle(id: string): Vehicle?
	return vehicles[(indexOf(vehicles, id) or 1) + 1]
end

function Upgrades.nextTool(id: string): Tool?
	return tools[(indexOf(tools, id) or 1) + 1]
end

function Upgrades.nextBag(id: string): Bag?
	return bags[(indexOf(bags, id) or 1) + 1]
end

-- A saved paint index, clamped to a valid color.
function Upgrades.paintIndex(index: number?): number
	local i = if type(index) == "number" then math.floor(index) else 1
	if i < 1 or i > #Upgrades.PAINT_COLORS then
		return 1
	end
	return i
end

return Upgrades
