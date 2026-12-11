--!strict
-- The night market is always at night: while the player is in it, the sky turns dark on their
-- screen only. Everyone else keeps the normal daylight.

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local ZoneController = require(script.Parent:WaitForChild("ZoneController"))

local CHECK_SECONDS = 0.5
local FADE = TweenInfo.new(2.5, Enum.EasingStyle.Sine)
local NIGHT_ZONE = "nightMarket"
local NIGHT = {
	ClockTime = 19.6,
	Brightness = 1,
	Ambient = Color3.fromRGB(96, 80, 112),
	OutdoorAmbient = Color3.fromRGB(104, 92, 128),
}

local ZoneMoodController = {}

function ZoneMoodController:Start()
	local day = {
		ClockTime = Lighting.ClockTime,
		Brightness = Lighting.Brightness,
		Ambient = Lighting.Ambient,
		OutdoorAmbient = Lighting.OutdoorAmbient,
	}
	local wasNight = false
	while true do
		local night = ZoneController.Zone() == NIGHT_ZONE
		if night ~= wasNight then
			wasNight = night
			TweenService:Create(Lighting, FADE, if night then NIGHT else day):Play()
		end
		task.wait(CHECK_SECONDS)
	end
end

return ZoneMoodController
