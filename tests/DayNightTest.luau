--!strict
local DayNight = require("../src/shared/Time/DayNight")
local Config = require("../src/shared/Config/DayNight")

local C, D = Config.CYCLE, Config.DAY_SECONDS
assert(C == 1200 and D == 840, "20-minute cycle with 14 minutes of day")

local base = 1_700_000_400 -- a multiple of 1200: the start of a day
assert(base % C == 0, "test base starts a cycle")

local phase, left, progress = DayNight.phase(base, C, D)
assert(phase == "day" and left == 840 and progress == 0, "a cycle starts with the day")
phase, left = DayNight.phase(base + 839, C, D)
assert(phase == "day" and left == 1, "last second of the day")
phase, left, progress = DayNight.phase(base + 840, C, D)
assert(phase == "night" and left == 360 and progress == 0, "night starts at 840 s")
phase, left, progress = DayNight.phase(base + 1020, C, D)
assert(phase == "night" and left == 180 and progress == 0.5, "half way through the night")
phase, left = DayNight.phase(base + 1199, C, D)
assert(phase == "night" and left == 1, "last second of the night")
phase = DayNight.phase(base + 1200, C, D)
assert(phase == "day", "the next cycle starts with day again")
assert(DayNight.isNight(base + 900, C, D) and not DayNight.isNight(base + 100, C, D), "isNight")

-- Daytime between two moments (offline workers skip the nights).
assert(DayNight.daySecondsBetween(base, base + 1200, C, D) == 840, "one full cycle: 840 s of day")
assert(DayNight.daySecondsBetween(base + 840, base + 1200, C, D) == 0, "a whole night: no day")
assert(DayNight.daySecondsBetween(base + 800, base + 1300, C, D) == 40 + 100, "across a night")
assert(DayNight.daySecondsBetween(base, base + 8 * 3600, C, D) == 24 * 840, "8 hours = 24 cycles")
assert(DayNight.daySecondsBetween(base + 50, base + 50, C, D) == 0, "empty range")

-- The game clock follows Lighting.ClockTime: 06:00 at the start of the day, 18:00 at nightfall.
local function hour(t: number): number
	return DayNight.clockHour(t, C, D, Config.DAY_START_CLOCK, Config.NIGHT_START_CLOCK)
end
assert(hour(base) == 6 and hour(base + 420) == 12, "sunrise is 6:00, the middle of the day noon")
assert(hour(base + 840) == 18 and hour(base + 1020) == 0, "nightfall is 18:00, half the night midnight")
assert(math.abs(hour(base + 1200 - 0.001) - 6) < 0.001, "the night ends at 6:00")
-- The formula the sky used before it was shared (DayNightController, R3).
for t = 0, C - 1, 7 do
	local p, _, share = DayNight.phase(base + t, C, D)
	local old = if p == "day" then 6 + (18 - 6) * share else (18 + 12 * share) % 24
	assert(math.abs(hour(base + t) - old) < 1e-9, "same as the sky at " .. t)
end

return nil
