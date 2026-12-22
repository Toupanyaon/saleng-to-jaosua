--!strict
-- The day/night cycle on this screen (Config/DayNight), the same as the server's Clock.cycleNow:
-- server time plus the Studio-only Workspace attribute "DebugDayNightOffset" (seconds).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DayNightConfig = require(Shared:WaitForChild("Config"):WaitForChild("DayNight"))
local DayNight = require(Shared:WaitForChild("Time"):WaitForChild("DayNight"))

local DayClock = {}

function DayClock.now(): number
	local offset = Workspace:GetAttribute("DebugDayNightOffset")
	return Workspace:GetServerTimeNow() + (if type(offset) == "number" then offset else 0)
end

-- "day" | "night", seconds left in it, progress 0..1.
function DayClock.phase(): (DayNight.Phase, number, number)
	return DayNight.phase(DayClock.now(), DayNightConfig.CYCLE, DayNightConfig.DAY_SECONDS)
end

function DayClock.isNight(): boolean
	return (DayClock.phase()) == "night"
end

-- The game clock, hours 0..24 (the same as the server's Clock.hour).
function DayClock.hour(): number
	return DayNight.clockHour(
		DayClock.now(),
		DayNightConfig.CYCLE,
		DayNightConfig.DAY_SECONDS,
		DayNightConfig.DAY_START_CLOCK,
		DayNightConfig.NIGHT_START_CLOCK
	)
end

return DayClock
