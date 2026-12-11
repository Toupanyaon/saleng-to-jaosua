--!strict
-- The "⚙️" button next to the crew buttons: music, sound effects and camera shake on or off.
-- The server saves the choices (SettingsService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SetSetting = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetSetting") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local LeftColumn = require(UI:WaitForChild("LeftColumn"))
local Sfx = require(UI:WaitForChild("Sfx"))
local Theme = require(UI:WaitForChild("Theme"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

local ROWS = {
	{ attribute = "MusicOff", text = "🎵 เพลง" },
	{ attribute = "EffectsOff", text = "🔊 เสียงเอฟเฟกต์" },
	{ attribute = "ShakeOff", text = "📳 จอสั่น" },
}

local SettingsController = {}

local window: Window.Window
local switches: { [string]: TextButton } = {}

local function isOff(attribute: string): boolean
	return player:GetAttribute(attribute) == true
end

local function refresh()
	for attribute, switch in switches do
		local off = isOff(attribute)
		switch.Text = if off then "ปิด" else "เปิด"
		Theme.paintButton(switch, if off then "red" else "success")
	end
	Sfx.setMuted(isOff("EffectsOff"))
end

function SettingsController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Settings"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	window = Window.create(gui, "⚙️ ตั้งค่า")
	for i, row in ROWS do
		local y = (i - 1) * 64
		Theme.label({
			Size = UDim2.new(1, -150, 0, 34),
			Position = UDim2.fromOffset(8, y + 9),
			Text = row.text,
		}, window.body)
		local switch = Theme.button("", "success", window.body)
		switch.Size = UDim2.fromOffset(120, 52)
		switch.Position = UDim2.new(1, -128, 0, y)
		switch.Activated:Connect(function()
			SetSetting:FireServer(row.attribute, not isOff(row.attribute))
		end)
		switches[row.attribute] = switch
	end

	local chips = LeftColumn.chips()
	local gear = Theme.button("⚙️", "red", chips)
	gear.Name = "Settings"
	gear.Size = UDim2.new(0, 50, 1, 0)
	gear.Position = UDim2.new(1, -50, 0, 0)
	Theme.goldBorder(gear, 1.5)
	gear.Activated:Connect(function()
		if window.frame.Visible then
			window.frame.Visible = false
		else
			Window.open(window)
		end
	end)
end

function SettingsController:Start()
	for _, row in ROWS do
		player:GetAttributeChangedSignal(row.attribute):Connect(refresh)
	end
	refresh()
end

return SettingsController
