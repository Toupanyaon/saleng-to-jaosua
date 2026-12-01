--!strict
-- A centered window in the game theme (red, gold border, gold title) with a close button,
-- sized to fit phones and PCs. Shared by the inventory, shop and collection windows.

local Theme = require(script.Parent:WaitForChild("Theme"))

export type Window = {
	frame: Frame,
	title: TextLabel,
	body: Frame, -- area under the title bar
	close: TextButton,
}

local Window = {}

local allFrames: { Frame } = {}

-- Shows this window and hides every other one, so windows never stack on top of each other.
function Window.open(window: Window)
	for _, frame in allFrames do
		frame.Visible = frame == window.frame
	end
end

function Window.create(parent: Instance, titleText: string): Window
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(0.7, 0.72)
	frame.Visible = false
	frame.Parent = parent
	Theme.panel(frame).Thickness = 3
	table.insert(allFrames, frame)

	local limits = Instance.new("UISizeConstraint")
	limits.MinSize = Vector2.new(520, 300) -- the shop's sell bar needs this width
	limits.MaxSize = Vector2.new(800, 560)
	limits.Parent = frame

	-- Title band: darker red with a gold line underneath.
	local band = Instance.new("Frame")
	band.BackgroundColor3 = Theme.redDeep
	band.Size = UDim2.new(1, 0, 0, 54)
	band.Parent = frame
	Theme.corner(band, 12)
	local line = Instance.new("Frame")
	line.BackgroundColor3 = Theme.gold
	line.BorderSizePixel = 0
	line.Size = UDim2.new(1, 0, 0, 2)
	line.Position = UDim2.new(0, 0, 1, -2)
	line.Parent = band

	local title = Theme.label({
		Size = UDim2.new(1, -80, 0, 38),
		Position = UDim2.fromOffset(16, 8),
		TextColor3 = Theme.gold,
		Text = titleText,
	}, band)

	local close = Theme.button("X", "red", band)
	close.Size = UDim2.fromOffset(40, 40)
	close.Position = UDim2.new(1, -50, 0, 7)
	Theme.goldBorder(close, 2)

	local body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.Size = UDim2.new(1, -24, 1, -70)
	body.Position = UDim2.fromOffset(12, 62)
	body.Parent = frame

	close.Activated:Connect(function()
		frame.Visible = false
	end)

	return { frame = frame, title = title, body = body, close = close }
end

-- A scrolling grid of item tiles, filling `size` at `position` inside `parent`.
function Window.grid(parent: Instance, size: UDim2, position: UDim2): ScrollingFrame
	local grid = Instance.new("ScrollingFrame")
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.Size = size
	grid.Position = position
	grid.ScrollBarThickness = 6
	grid.ScrollBarImageColor3 = Theme.gold
	grid.CanvasSize = UDim2.new()
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.Parent = parent

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingLeft = UDim.new(0, 4)
	padding.Parent = grid

	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(96, 112)
	layout.CellPadding = UDim2.fromOffset(8, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	return grid
end

function Window.clearTiles(grid: Instance)
	for _, child in grid:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
end

-- A side panel (darker red) whose `content` frame can be cleared without losing the styling.
function Window.sidePanel(parent: Instance, size: UDim2, position: UDim2): Frame
	local panel = Instance.new("Frame")
	panel.Size = size
	panel.Position = position
	panel.Parent = parent
	Theme.panel(panel, Theme.redDark)

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.Size = UDim2.new(1, -20, 1, -20)
	content.Position = UDim2.fromOffset(10, 10)
	content.Parent = panel
	return content
end

return Window
