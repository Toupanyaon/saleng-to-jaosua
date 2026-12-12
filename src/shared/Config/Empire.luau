--!strict
-- The empire on the player's plot (docs/plan/claude-code-prompt.md section 7). Level prices and
-- worker prices are tuned with tests/BalanceTest.luau to the playtime targets in section 4.6
-- for the free player model in tests/Progression.luau: version 1 takes about two months to finish,
-- counting one hour of play a day (docs/GAME_DESIGN.md, "เส้นทางสองเดือน").

export type Level = {
	level: number,
	name: string,
	cost: number,
	requiresVehicle: string?, -- vehicle id in Config/Upgrades; this tier or above
	maxWorkers: number,
	storage: number, -- items the base can hold
	factory: boolean, -- has the recycling machine
	machineSpeed: number, -- the machine works this many times faster
	workerLoot: string, -- key in LootTables.workers: the pile workers bring things from
}

-- levels[1] is level 0, levels[n + 1] is level n.
local levels: { Level } = {
	{
		level = 0,
		name = "เพิงสังกะสี",
		cost = 0,
		maxWorkers = 0,
		storage = 0,
		factory = false,
		machineSpeed = 1,
		workerLoot = "household",
	},
	{
		level = 1,
		name = "ลานรับซื้อของเก่า",
		cost = 4_200_000,
		requiresVehicle = "tenWheeler",
		maxWorkers = 1,
		storage = 200,
		factory = false,
		machineSpeed = 1,
		workerLoot = "household",
	},
	{
		level = 2,
		name = "โกดัง",
		cost = 6_100_000,
		maxWorkers = 3,
		storage = 1000,
		factory = false,
		machineSpeed = 1,
		workerLoot = "market",
	},
	{
		level = 3,
		name = "โรงงานรีไซเคิล",
		cost = 8_200_000,
		maxWorkers = 5,
		storage = 3000,
		factory = true,
		machineSpeed = 1,
		workerLoot = "electronics",
	},
	{
		level = 4,
		name = "โรงงานยักษ์",
		cost = 13_000_000,
		requiresVehicle = "trailerTruck",
		maxWorkers = 8,
		storage = 5000,
		factory = true,
		machineSpeed = 2,
		workerLoot = "electronics",
	},
	{
		-- The end of version 1: building this plays the ending.
		level = 5,
		name = "ตึกเจ้าสัว",
		cost = 15_000_000,
		requiresVehicle = "jaosuaTruck",
		maxWorkers = 10,
		storage = 8000,
		factory = true,
		machineSpeed = 3,
		workerLoot = "electronics",
	},
}

-- Price of the n-th worker (each pays for itself within 2 hours of play, sold at the best shops).
local WORKER_PRICES = { 4_000, 12_000, 14_000, 22_000, 23_000, 24_000, 25_000, 26_000, 27_000, 28_000 }

local Empire = {
	levels = levels,
	WORKER_PRICES = WORKER_PRICES,
	PLOT_COUNT = 8, -- PlotSpot parts with PlotIndex 1..8; set the server size to 8 players
	WORKER_INTERVAL = 30, -- seconds per item per worker, divided by the afkIncome multiplier
	OFFLINE_CAP_SECONDS = 8 * 3600, -- offline time counted at most
	OFFLINE_RATE = 0.5, -- offline seconds count half
	LAST_SEEN_INTERVAL = 60, -- how often LastSeen is saved while online
	YARD_PRICE_FACTOR = 0.5, -- "sell at the yard": this share of today's scrap shop price
	LOAD_RANGE = 20, -- studs: the vehicle must be parked this close to the loading bay
	BUILD_SECONDS = 3, -- construction scene after an upgrade
	MAX_WORKER_NPCS = 10,
}

function Empire.level(level: number): Level
	return levels[math.clamp(level, 0, #levels - 1) + 1]
end

function Empire.workerPrice(n: number): number
	return WORKER_PRICES[math.clamp(n, 1, #WORKER_PRICES)]
end

return Empire
