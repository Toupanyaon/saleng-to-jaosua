--!strict
-- Short number text for UI: 950 -> "950", 1500 -> "1.5K", 2.34e15 -> "2.3Qa".
-- Pure module (no Roblox APIs) so Lune can test it.

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

local NumberFormat = {}

function NumberFormat.short(value: number): string
	if value ~= value then
		return "0" -- NaN
	end
	if value < 0 then
		return "-" .. NumberFormat.short(-value)
	end
	if value == math.huge then
		return "∞"
	end
	if value < 1000 then
		return tostring(math.floor(value))
	end

	local tier = math.floor(math.log10(value) / 3)
	local scaled = value / 10 ^ (tier * 3)
	-- log10 can land a hair off on exact powers of ten; correct the tier if so.
	if scaled >= 1000 then
		tier += 1
		scaled /= 1000
	elseif scaled < 1 then
		tier -= 1
		scaled *= 1000
	end

	if tier >= #SUFFIXES then
		return string.format("%.2e", value)
	end

	-- Round down, not to nearest, so 999,950 shows "999.9K" instead of "1000K".
	local text = string.format("%.1f", math.floor(scaled * 10) / 10)
	text = (string.gsub(text, "%.0$", ""))
	return text .. SUFFIXES[tier + 1]
end

return NumberFormat
