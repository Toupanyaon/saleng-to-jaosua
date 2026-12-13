--!strict
-- Day and night on this screen (R3 S1, docs/plan/r3-claude-code-prompt.md section 3.2):
--   * the sky: Lighting.ClockTime runs 06:00 -> 18:00 through the day and 18:00 -> 06:00 through
--     the night; night is dark but the road stays visible
--   * the night market is always night (it used to be ZoneMoodController)
--   * NightLight parts (street lamps, house windows) light up at night
--   * a ☀️/🌙 clock under the stats panel, and a banner + sound when the phase changes
-- The server decides what night changes in the game (BonusService, ScrapService, CargoService).

local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DayNightConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("DayNight"))

local UI = script.Parent.Parent:WaitForChild("UI")
local DayClock = require(UI:WaitForChild("DayClock"))
local LeftColumn = require(UI:WaitForChild("LeftColumn"))
local Sfx = require(UI:WaitForChild("Sfx"))
local Theme = require(UI:WaitForChild("Theme"))
local HudController = require(script.Parent:WaitForChild("HudController"))
local ZoneController = require(script.Parent:WaitForChild("ZoneController"))

local NIGHT_ZONE = "nightMarket"
local NIGHT_MARKET_CLOCK = 19.6 -- the night market's fixed evening
local BLEND_SECONDS = 2.5 -- how long the light takes to settle when the look changes
-- The day look is whatever the place's Lighting starts with (default.project.json).
local DAY = {
	Brightness = Lighting.Brightness,
	Ambient = Lighting.Ambient,
	OutdoorAmbient = Lighting.OutdoorAmbient,
}
-- The old ZoneMoodController night: dark, but the road is still easy to see.
local NIGHT = {
	Brightness = 1,
	Ambient = Color3.fromRGB(96, 80, 112),
	OutdoorAmbient = Color3.fromRGB(104, 92, 128),
}
local WARM = Color3.fromRGB(255, 196, 110)
local LIGHT_RANGE = { lamp = 34, window = 10 }
local LIGHT_BRIGHTNESS = { lamp = 1.3, window = 0.7 }

local DayNightController = {}

local clockLabel: TextLabel

local function clockText(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- Lighting.ClockTime for this moment of the cycle.
local function skyClock(phase: string, progress: number): number
	if phase == "day" then
		return DayNightConfig.DAY_START_CLOCK
			+ (DayNightConfig.NIGHT_START_CLOCK - DayNightConfig.DAY_START_CLOCK) * progress
	end
	return (DayNightConfig.NIGHT_START_CLOCK + 12 * progress) % 24
end

-- How dark it is (0 day .. 1 night), with an hour of dusk and dawn at each end of the night.
local function darkness(phase: string, progress: number, secondsLeft: number): number
	if phase == "night" then
		local nightSeconds = DayNightConfig.CYCLE - DayNightConfig.DAY_SECONDS
		local into = nightSeconds * progress
		return math.clamp(math.min(into, secondsLeft) / 30, 0, 1)
	end
	local into = DayNightConfig.DAY_SECONDS * progress
	return 1 - math.clamp(math.min(into, secondsLeft) / 30, 0, 1)
end

-- Night lights: remember each part's day look, switch on and off with the phase.
type Lamp = { part: BasePart, color: Color3, material: Enum.Material, light: PointLight }
local lamps: { [BasePart]: Lamp } = {}
local lightsOn = false

local function setLamp(lamp: Lamp, on: boolean)
	lamp.light.Enabled = on
	lamp.part.Material = if on then Enum.Material.Neon else lamp.material
	lamp.part.Color = if on then WARM else lamp.color
end

local function addLamp(part: Instance)
	if not part:IsA("BasePart") or lamps[part] then
		return
	end
	local kind = part:GetAttribute("NightKind")
	local key = if kind == "window" then "window" else "lamp"
	local light = Instance.new("PointLight")
	light.Color = WARM
	light.Range = LIGHT_RANGE[key]
	light.Brightness = LIGHT_BRIGHTNESS[key]
	light.Shadows = false
	light.Enabled = false
	light.Parent = part
	local lamp = { part = part, color = part.Color, material = part.Material, light = light }
	lamps[part] = lamp
	if lightsOn then
		setLamp(lamp, true)
	end
end

local function setLights(on: boolean)
	if on == lightsOn then
		return
	end
	lightsOn = on
	for _, lamp in lamps do
		setLamp(lamp, on)
	end
end

function DayNightController:Init()
	local panel = LeftColumn.add(30, 2)
	Theme.panel(panel, Theme.redDeep)
	clockLabel = Theme.label({
		Size = UDim2.new(1, -16, 1, -6),
		Position = UDim2.fromOffset(8, 3),
		TextColor3 = Theme.goldLight,
		TextScaled = false,
		TextSize = 18,
	}, panel)
end

function DayNightController:Start()
	CollectionService:GetInstanceAddedSignal("NightLight"):Connect(addLamp)
	CollectionService:GetInstanceRemovedSignal("NightLight"):Connect(function(part)
		if part:IsA("BasePart") then
			lamps[part] = nil
		end
	end)
	for _, part in CollectionService:GetTagged("NightLight") do
		addLamp(part)
	end

	local shownPhase: string? = nil
	local inMarketBlend = 0 -- 0 = outside look, 1 = night-market look
	local lastClockText = ""
	RunService.Heartbeat:Connect(function(dt)
		local phase, secondsLeft, progress = DayClock.phase()
		local dark = darkness(phase, progress, secondsLeft)
		local inMarket = ZoneController.Zone() == NIGHT_ZONE
		local target = if inMarket then 1 else 0
		local step = dt / BLEND_SECONDS
		inMarketBlend = if inMarketBlend < target
			then math.min(inMarketBlend + step, target)
			else math.max(inMarketBlend - step, target)

		local look = dark + (1 - dark) * inMarketBlend -- how night-like the screen is
		local clock = skyClock(phase, progress)
		if inMarketBlend > 0 then
			-- Ease the sky towards the market's evening (the shortest way round the clock).
			local delta = (NIGHT_MARKET_CLOCK - clock + 12) % 24 - 12
			clock = (clock + delta * inMarketBlend) % 24
		end
		Lighting.ClockTime = clock
		Lighting.Brightness = DAY.Brightness + (NIGHT.Brightness - DAY.Brightness) * look
		Lighting.Ambient = DAY.Ambient:Lerp(NIGHT.Ambient, look)
		Lighting.OutdoorAmbient = DAY.OutdoorAmbient:Lerp(NIGHT.OutdoorAmbient, look)
		setLights(phase == "night")

		local text = string.format(
			"%s %s · เหลือ %s",
			if phase == "day" then "☀️" else "🌙",
			if phase == "day" then "กลางวัน" else "กลางคืน",
			clockText(secondsLeft)
		)
		if text ~= lastClockText then
			lastClockText = text
			clockLabel.Text = text
		end

		if shownPhase ~= phase then
			local first = shownPhase == nil
			shownPhase = phase
			if not first then
				if phase == "night" then
					HudController.Toast(
						"🌙 ค่ำแล้ว! ของหายากออกง่ายขึ้น",
						"Epic"
					)
					Sfx.play("nightfall")
				else
					HudController.Toast(
						"☀️ เช้าแล้ว! ลูกน้องตื่นไปทำงาน",
						"Rare"
					)
					Sfx.play("daybreak")
				end
			end
		end
	end)
end

return DayNightController
