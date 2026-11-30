--!strict
local NumberFormat = require("../src/shared/Economy/NumberFormat")

local cases: { { number | string } } = {
	{ 0, "0" },
	{ 999, "999" },
	{ 1000, "1K" },
	{ 1500, "1.5K" },
	{ 999950, "999.9K" },
	{ 1e6, "1M" },
	{ 2.34e15, "2.3Qa" },
	{ 5e20, "500Qi" },
	{ 1e21, "1Sx" },
	{ -1500, "-1.5K" },
	{ 1e40, "1.00e+40" },
}

for _, case in cases do
	local input = case[1] :: number
	local expected = case[2] :: string
	local actual = NumberFormat.short(input)
	assert(actual == expected, string.format("short(%s) = %q, expected %q", tostring(input), actual, expected))
end

return nil
