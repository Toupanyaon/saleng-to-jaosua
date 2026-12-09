--!strict
-- The game's calendar runs on Thai time (UTC+7): a "day" starts at midnight in Thailand.
-- Every daily system (quests, login streak, prices, events) uses these day numbers.
-- Pure module (no Roblox APIs) so Lune can test it.

local GameDay = {}

GameDay.UTC_OFFSET_SECONDS = 7 * 3600
GameDay.SECONDS_PER_DAY = 86400

-- Day number for a unix time (seconds). Same number for everyone, on every server.
function GameDay.index(unixTime: number): number
	return math.floor((unixTime + GameDay.UTC_OFFSET_SECONDS) / GameDay.SECONDS_PER_DAY)
end

-- Seconds until the next Thai midnight.
function GameDay.secondsUntilNext(unixTime: number): number
	local intoDay = (unixTime + GameDay.UTC_OFFSET_SECONDS) % GameDay.SECONDS_PER_DAY
	return GameDay.SECONDS_PER_DAY - intoDay
end

local function isLeap(year: number): boolean
	return (year % 4 == 0 and year % 100 ~= 0) or year % 400 == 0
end

local MONTH_DAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

-- Day number of a Thai calendar date (Gregorian year, e.g. 2027 for พ.ศ. 2570).
-- Used by event configs, which are written as dates.
function GameDay.fromDate(year: number, month: number, day: number): number
	local days = 0
	for y = 1970, year - 1 do
		days += if isLeap(y) then 366 else 365
	end
	for m = 1, month - 1 do
		days += MONTH_DAYS[m]
		if m == 2 and isLeap(year) then
			days += 1
		end
	end
	return days + day - 1
end

return GameDay
