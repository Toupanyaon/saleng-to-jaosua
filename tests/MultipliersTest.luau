--!strict
local Multipliers = require("../src/shared/Economy/Multipliers")

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

local sources: { Multipliers.Source } = {
	{ id = "rebirth", stat = "cash", kind = "add", value = 0.25 },
	{ id = "vehicle:truck", stat = "cash", kind = "add", value = 0.5 },
	{ id = "gamepass:2xCash", stat = "cash", kind = "mult", value = 2 },
	{ id = "potion:cash", stat = "cash", kind = "mult", value = 1.5 },
	{ id = "potion:luck", stat = "luck", kind = "mult", value = 2 },
	{ id = "broken", stat = "cash", kind = "mult", value = 0 / 0 }, -- NaN must be ignored
}

-- (1 + 0.25 + 0.5) * 2 * 1.5 = 5.25
assert(near(Multipliers.compute(sources, "cash"), 5.25), "cash multiplier should be 5.25")
assert(near(Multipliers.compute(sources, "luck"), 2), "luck multiplier should be 2")
assert(near(Multipliers.compute(sources, "digSpeed"), 1), "stat with no sources should be 1")
assert(near(Multipliers.compute({}, "cash"), 1), "empty source list should be 1")

local lines = Multipliers.breakdown(sources, "cash")
assert(#lines == 4, "breakdown should list 4 valid cash sources, got " .. #lines)
assert(lines[1].text == "+25%", "rebirth line should read +25%, got " .. lines[1].text)
assert(lines[3].text == "x2", "game pass line should read x2, got " .. lines[3].text)

return nil
