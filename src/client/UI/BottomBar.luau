--!strict
-- The row of main buttons at the bottom of the screen (icon over a short name). Centered, so on
-- phones it sits between the thumbstick and the jump button, and shrinks a little on small screens.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent:WaitForChild("Theme"))

local BUTTON_SIZE = UDim2.fromOffset(84, 56)
local FULL_SIZE_WIDTH = 900 -- screens at least this wide show the buttons full size
local MIN_SCALE = 0.8 -- 56 px buttons stay above the 44 px a finger needs

local BottomBar = {}

local holder: Frame? = nil

local function build(): Frame
	local gui = Instance.new("ScreenGui")
	gui.Name = "BottomBar"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1 -- windows go on top
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -8)
	frame.Size = UDim2.fromOffset(0, BUTTON_SIZE.Y.Offset)
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame

	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local camera = Workspace.CurrentCamera
	local function fit()
		scale.Scale = math.clamp(camera.ViewportSize.X / FULL_SIZE_WIDTH, MIN_SCALE, 1)
	end
	fit()
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	return frame
end

-- Adds a button; `order` is its place from the left.
function BottomBar.add(icon: string, name: string, order: number): TextButton
	local parent = holder or build()
	holder = parent

	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = ""
	button.AutoButtonColor = true
	button.Size = BUTTON_SIZE
	button.LayoutOrder = order
	button.BackgroundColor3 = Theme.gold
	button.Parent = parent
	Theme.corner(button, 10)
	Theme.goldBorder(button, 2).Color = Theme.redDeep
	Theme.label({
		Size = UDim2.new(1, 0, 0, 28),
		Position = UDim2.fromOffset(0, 4),
		Text = icon,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, button)
	Theme.label({
		Size = UDim2.new(1, -8, 0, 20),
		Position = UDim2.fromOffset(4, 33),
		Text = name,
		TextColor3 = Theme.redDeep,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, button)
	return button
end

return BottomBar
