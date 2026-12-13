--!strict
-- The worker house (R3, docs/plan/r3-claude-code-prompt.md section 4). A separate upgrade line from
-- the empire: every worker lives here. Prices are tuned with tests/BalanceTest.luau.

export type Level = {
	level: number,
	id: string,
	name: string,
	cost: number,
	rooms: number, -- workers it can hold
	storage: number, -- items the house can hold
}

-- levels[1] is level 0, levels[n + 1] is level n.
local levels: { Level } = {
	{ level = 0, id = "shack", name = "เพิงสังกะสี", cost = 0, rooms = 1, storage = 30 },
	{ level = 1, id = "woodHouse", name = "บ้านไม้", cost = 2_000, rooms = 2, storage = 60 },
	{ level = 2, id = "shophouse", name = "ตึกแถว", cost = 25_000, rooms = 4, storage = 150 },
	{
		level = 3,
		id = "detachedHouse",
		name = "บ้านเดี่ยว",
		cost = 250_000,
		rooms = 6,
		storage = 300,
	},
	{ level = 4, id = "mansion", name = "คฤหาสน์", cost = 2_500_000, rooms = 10, storage = 600 },
}

-- Price of the n-th worker (12 slots: the biggest house plus the +2 rooms Game Pass).
local WORKER_PRICES = {
	300,
	1_500,
	6_000,
	15_000,
	40_000,
	90_000,
	200_000,
	400_000,
	700_000,
	1_000_000,
	1_500_000,
	2_000_000,
}

local House = {
	levels = levels,
	WORKER_PRICES = WORKER_PRICES,
	EXTRA_ROOMS = 2, -- Game Pass extraRooms
}

function House.level(level: number): Level
	return levels[math.clamp(level, 0, #levels - 1) + 1]
end

function House.workerPrice(n: number): number
	return WORKER_PRICES[math.clamp(n, 1, #WORKER_PRICES)]
end

-- Rooms per level, in order (passed to pure modules that must not require this config).
function House.roomsList(): { number }
	local list = {}
	for _, level in levels do
		table.insert(list, level.rooms)
	end
	return list
end

return House
