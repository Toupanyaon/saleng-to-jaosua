--!strict
-- Where we are in the day/night cycle (Config/DayNight). The caller passes the cycle lengths.
-- Pure module (no Roblox APIs, no requires) so Lune can test it.

local DayNight = {}

export type Phase = "day" | "night"

-- The phase at unix time `now`, seconds left in it, and how far through it we are (0..1).
function DayNight.phase(now: number, cycle: number, daySeconds: number): (Phase, number, number)
	local into = now % cycle
	if into < daySeconds then
		return "day", daySeconds - into, into / daySeconds
	end
	local nightSeconds = cycle - daySeconds
	return "night", cycle - into, (into - daySeconds) / nightSeconds
end

function DayNight.isNight(now: number, cycle: number, daySeconds: number): boolean
	return now % cycle >= daySeconds
end

-- Seconds of daytime between `from` and `to` (unix times, from <= to).
function DayNight.daySecondsBetween(from: number, to: number, cycle: number, daySeconds: number): number
	if to <= from then
		return 0
	end
	-- Daytime from the start of from's cycle up to time t.
	local function dayUpTo(t: number): number
		local cycles = t // cycle
		return cycles * daySeconds + math.min(t % cycle, daySeconds)
	end
	return dayUpTo(to) - dayUpTo(from)
end

-- The game clock at unix time `now`: hours 0..24 (fractions included), the same as Lighting.ClockTime.
-- The day runs from `dayStart` to `nightStart` o'clock, the night for the 12 hours after that.
function DayNight.clockHour(
	now: number,
	cycle: number,
	daySeconds: number,
	dayStart: number,
	nightStart: number
): number
	local phase, _, progress = DayNight.phase(now, cycle, daySeconds)
	if phase == "day" then
		return dayStart + (nightStart - dayStart) * progress
	end
	return (nightStart + (24 - (nightStart - dayStart)) * progress) % 24
end

return DayNight
