--!strict
-- The empire on the player's plot (docs/plan/claude-code-prompt.md section 7). Since R3 the
-- workers live in the house (Config/House); the empire keeps storage and the machine. Level prices
-- are tuned with tests/BalanceTest.luau to the playtime targets in section 4.6
-- for the free player model in tests/Progression.luau: version 1 takes about two months to finish,
-- counting one hour of play a day (docs/GAME_DESIGN.md, "เส้นทางสองเดือน").

export type Level = {
	level: number,
	name: string,
	cost: number,
	requiresVehicle: string?, -- vehicle id in Config/Upgrades; this tier or above
	storage: number, -- items the base can hold
	factory: boolean, -- has the recycling machine
	machineSpeed: number, -- the machine works this many times faster
}

-- levels[1] is level 0, levels[n + 1] is level n.
local levels: { Level } = {
	{
		level = 0,
		name = "เพิงสังกะสี",
		cost = 0,
		storage = 0,
		factory = false,
		machineSpeed = 1,
	},
	{
		level = 1,
		name = "ลานรับซื้อของเก่า",
		cost = 4_600_000,
		requiresVehicle = "tenWheeler",
		storage = 200,
		factory = false,
		machineSpeed = 1,
	},
	{
		level = 2,
		name = "โกดัง",
		cost = 6_700_000,
		storage = 1000,
		factory = false,
		machineSpeed = 1,
	},
	{
		level = 3,
		name = "โรงงานรีไซเคิล",
		cost = 9_000_000,
		storage = 3000,
		factory = true,
		machineSpeed = 1,
	},
	{
		level = 4,
		name = "โรงงานยักษ์",
		cost = 14_000_000,
		requiresVehicle = "trailerTruck",
		storage = 5000,
		factory = true,
		machineSpeed = 2,
	},
	{
		-- The end of version 1: building this plays the ending.
		level = 5,
		name = "ตึกเจ้าสัว",
		cost = 17_000_000,
		requiresVehicle = "jaosuaTruck",
		storage = 8000,
		factory = true,
		machineSpeed = 3,
	},
}

local Empire = {
	levels = levels,
	PLOT_COUNT = 8, -- PlotSpot parts with PlotIndex 1..8; set the server size to 8 players
	YARD_PRICE_FACTOR = 0.5, -- "sell at the yard": this share of today's scrap shop price
	LOAD_RANGE = 20, -- studs: the vehicle must be parked this close to the loading bay
	BUILD_SECONDS = 3, -- construction scene after an upgrade
}

function Empire.level(level: number): Level
	return levels[math.clamp(level, 0, #levels - 1) + 1]
end

return Empire
