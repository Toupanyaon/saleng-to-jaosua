--!strict
-- A player's own settings (what they turned off), saved and shown as attributes: MusicOff,
-- EffectsOff, ShakeOff. They only change what that player hears and sees.

local Players = game:GetService("Players")

local DataService = require(script.Parent.DataService)
local Net = require(script.Parent.Parent.Net)

local NAMES = { "MusicOff", "EffectsOff", "ShakeOff" }
local COOLDOWN = 0.2

local lastChange: { [Player]: number } = {}

local SettingsService = {}

local function onSetSetting(player: Player, name: unknown, value: unknown)
	if type(name) ~= "string" or not table.find(NAMES, name) or type(value) ~= "boolean" then
		return
	end
	local now = os.clock()
	if now - (lastChange[player] or 0) < COOLDOWN then
		return
	end
	lastChange[player] = now
	local data = DataService:Get(player)
	if data then
		data.Settings[name] = value
		player:SetAttribute(name, value)
	end
end

function SettingsService:Start()
	Net.SetSetting.OnServerEvent:Connect(onSetSetting)
	DataService:OnLoaded(function(player, data)
		for _, name in NAMES do
			player:SetAttribute(name, data.Settings[name] == true)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastChange[player] = nil
	end)
end

return SettingsService
