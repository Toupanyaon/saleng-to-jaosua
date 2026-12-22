--!strict
-- Shop opening hours on the game clock (R4, Config/Shops `hours`). A schedule is a list of
-- { open, close } hours; close <= open runs past midnight. ALWAYS (0 to 24) never closes.
-- Pure module (no Roblox APIs, no requires) so Lune can test it.

local ShopHours = {}

export type Schedule = { { number } }

-- Open from `open` (included) up to `close` (not included).
function ShopHours.isOpen(schedule: Schedule, clockHour: number): boolean
	local hour = clockHour % 24
	for _, span in schedule do
		local open, close = span[1], span[2]
		if close > open then
			if hour >= open and hour < close then
				return true
			end
		elseif hour >= open or hour < close then
			return true
		end
	end
	return false
end

-- The hour the shop next opens (0..24). If it is open now, that is `clockHour` itself.
function ShopHours.nextOpen(schedule: Schedule, clockHour: number): number
	local hour = clockHour % 24
	if ShopHours.isOpen(schedule, hour) then
		return hour
	end
	local best, bestWait = hour, math.huge
	for _, span in schedule do
		local wait = (span[1] - hour) % 24
		if wait < bestWait then
			best, bestWait = span[1], wait
		end
	end
	return best
end

-- 7.5 -> "07:30".
function ShopHours.format(clockHour: number): string
	local minutes = math.floor((clockHour % 24) * 60 + 0.5) % (24 * 60)
	return string.format("%02d:%02d", minutes // 60, minutes % 60)
end

return ShopHours
