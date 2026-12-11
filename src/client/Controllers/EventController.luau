--!strict
-- The event banner under the HUD stats: which event is on and how long is left.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EventLogic = require(Shared:WaitForChild("Events"):WaitForChild("EventLogic"))
local Events = require(Shared:WaitForChild("Config"):WaitForChild("Events"))
local GameDay = require(Shared:WaitForChild("Time"):WaitForChild("GameDay"))

local UI = script.Parent.Parent:WaitForChild("UI")
local LeftColumn = require(UI:WaitForChild("LeftColumn"))
local Theme = require(UI:WaitForChild("Theme"))

local EventController = {}

local banner: Frame
local label: TextLabel

local function refresh()
	local day = Workspace:GetAttribute("GameDay")
	if type(day) ~= "number" then
		return
	end
	for _, event in Events.list do
		local status, left = EventLogic.status(event, day, GameDay.fromDate)
		if status == "on" then
			label.Text = string.format(
				"%s %s · %s",
				event.icon,
				event.name,
				if left > 0 then string.format("อีก %d วัน", left) else "วันสุดท้าย!"
			)
			banner.Visible = true
			return
		end
	end
	banner.Visible = false
end

function EventController:Init()
	banner = LeftColumn.add(34, 4)
	banner.Visible = false
	Theme.panel(banner, Theme.redDeep)
	label = Theme.label({
		Size = UDim2.new(1, -16, 1, -8),
		Position = UDim2.fromOffset(8, 4),
		TextColor3 = Theme.goldLight,
	}, banner)
end

function EventController:Start()
	Workspace:GetAttributeChangedSignal("GameDay"):Connect(refresh)
	refresh()
end

return EventController
