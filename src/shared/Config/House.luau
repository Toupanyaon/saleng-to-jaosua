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
		cost = 290_000,
		rooms = 6,
		storage = 300,
	},
	{ level = 4, id = "mansion", name = "คฤหาสน์", cost = 1_000_000, rooms = 10, storage = 600 },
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

	-- Work (section 4.3). One item per worker every SECONDS_PER_ITEM[zone] seconds, divided by the
	-- owner's afkIncome multiplier. Rare+ chances use WORKER_LUCK instead of the owner's luck.
	SECONDS_PER_ITEM = { community = 20, nightMarket = 26, temple = 32 } :: { [string]: number },
	WORKER_LUCK = 0.5,
	OFFLINE_CAP_SECONDS = 8 * 3600, -- offline time counted at most
	OFFLINE_RATE = 0.5, -- offline daytime counts half
	LAST_SEEN_INTERVAL = 60, -- seconds between House.LastSeen saves while online
	BUILD_SECONDS = 3, -- construction scene after an upgrade

	-- Workers you can see (section 4.4): looks only, the timer above decides what they bring.
	MAX_VISIBLE_PER_PLAYER = 3,
	WALK_SPEED = 12, -- studs per second
	DIG_SECONDS = 4, -- one dig at the pile
	DIGS_PER_TRIP = 3,
	DUMP_SECONDS = 2, -- emptying the sack at the house
	NAME_DISTANCE = 60, -- studs: "ลูกน้องของ ..." shows this close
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
