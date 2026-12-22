--!strict
-- Server time and the game day (Thai time). In Studio only, set the Workspace attribute
-- "DebugDayOffset" (a number of days, e.g. 1) from the command bar to test daily resets:
--   workspace:SetAttribute("DebugDayOffset", 1)
-- "DebugDayNightOffset" (seconds) shifts the day/night cycle the same way, on the server and on
-- every client: workspace:SetAttribute("DebugDayNightOffset", 840) jumps to nightfall.
-- Live servers ignore both.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DayNightConfig = require(ReplicatedStorage:WaitForChild("Shared").Config.DayNight)
local DayNight = require(ReplicatedStorage:WaitForChild("Shared").Time.DayNight)
local GameDay = require(ReplicatedStorage:WaitForChild("Shared").Time.GameDay)

local Clock = {}

function Clock.now(): number
	local offset = 0
	if RunService:IsStudio() then
		local days = Workspace:GetAttribute("DebugDayOffset")
		if type(days) == "number" then
			offset = days * GameDay.SECONDS_PER_DAY
		end
	end
	return os.time() + offset
end

-- The time the day/night cycle reads (unix seconds).
function Clock.cycleNow(): number
	local offset = 0
	if RunService:IsStudio() then
		local seconds = Workspace:GetAttribute("DebugDayNightOffset")
		if type(seconds) == "number" then
			offset = seconds
		end
	end
	return os.time() + offset
end

function Clock.isNight(): boolean
	return DayNight.isNight(Clock.cycleNow(), DayNightConfig.CYCLE, DayNightConfig.DAY_SECONDS)
end

-- The game clock, hours 0..24 (what Lighting.ClockTime shows outside the night market).
function Clock.hour(): number
	return DayNight.clockHour(
		Clock.cycleNow(),
		DayNightConfig.CYCLE,
		DayNightConfig.DAY_SECONDS,
		DayNightConfig.DAY_START_CLOCK,
		DayNightConfig.NIGHT_START_CLOCK
	)
end

function Clock.today(): number
	return GameDay.index(Clock.now())
end

return Clock
