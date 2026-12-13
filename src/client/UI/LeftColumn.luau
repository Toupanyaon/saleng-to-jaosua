--!strict
-- The stack of small panels at the top left (cash, today's price, crew, event, boosts). Each
-- controller adds its own row; hidden rows leave no gap. Shrinks a little on short screens.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local WIDTH = 230
local FULL_SIZE_HEIGHT = 560 -- screens at least this tall show it full size
local MIN_SCALE = 0.85
local CHIP_HEIGHT = 34
local CHIP_HEIGHT_TOUCH = 52 -- a finger needs 44 px, after the smallest scale
local CHIP_ORDER = 4

local LeftColumn = {}

local holder: Frame? = nil
local chipRow: Frame? = nil

local function build(): Frame
	local gui = Instance.new("ScreenGui")
	gui.Name = "LeftColumn"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1 -- windows go on top
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Position = UDim2.fromOffset(12, 12)
	frame.Size = UDim2.fromOffset(WIDTH, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame

	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local camera = Workspace.CurrentCamera
	local function fit()
		scale.Scale = math.clamp(camera.ViewportSize.Y / FULL_SIZE_HEIGHT, MIN_SCALE, 1)
	end
	fit()
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	return frame
end

-- An empty row; `order` is its place from the top.
function LeftColumn.add(height: number, order: number): Frame
	local parent = holder or build()
	holder = parent
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, height)
	row.BackgroundTransparency = 1
	row.LayoutOrder = order
	row.Parent = parent
	return row
end

-- The one row of small buttons (crew, friends, settings).
function LeftColumn.chips(): Frame
	local row = chipRow
		or LeftColumn.add(if UserInputService.TouchEnabled then CHIP_HEIGHT_TOUCH else CHIP_HEIGHT, CHIP_ORDER)
	chipRow = row
	return row
end

return LeftColumn
