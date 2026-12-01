--!strict
-- Upgrade ladders. Players buy them in order; the server always picks "the next tier",
-- so a client can never ask for a specific tier or price.
-- Pure data + helpers (no Roblox APIs) so Lune can test it.

export type Vehicle = { id: string, name: string, capacity: number, walkSpeed: number, price: number }
export type Tool = { id: string, name: string, digTime: number, luck: number, price: number }

local vehicles: { Vehicle } = {
	{ id = "saleng", name = "ซาเล้ง", capacity = 10, walkSpeed = 16, price = 0 },
	{
		id = "motorSaleng",
		name = "ซาเล้งติดเครื่อง",
		capacity = 25,
		walkSpeed = 20,
		price = 300,
	},
	{ id = "pickup", name = "กระบะ", capacity = 60, walkSpeed = 24, price = 3000 },
}

local tools: { Tool } = {
	{ id = "hands", name = "มือเปล่า", digTime = 2.0, luck = 1, price = 0 },
	{ id = "stick", name = "ไม้เขี่ย", digTime = 1.4, luck = 1.1, price = 50 },
	{ id = "tongs", name = "คีม", digTime = 1.0, luck = 1.25, price = 600 },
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
}

-- Unknown ids (renamed tiers, corrupted saves) fall back to the first tier.
function Upgrades.vehicle(id: string): Vehicle
	return vehicles[indexOf(vehicles, id) or 1]
end

function Upgrades.tool(id: string): Tool
	return tools[indexOf(tools, id) or 1]
end

function Upgrades.nextVehicle(id: string): Vehicle?
	return vehicles[(indexOf(vehicles, id) or 1) + 1]
end

function Upgrades.nextTool(id: string): Tool?
	return tools[(indexOf(tools, id) or 1) + 1]
end

return Upgrades
