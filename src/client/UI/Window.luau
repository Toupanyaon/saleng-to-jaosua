--!strict
-- A centered window with a title bar and close button, sized to fit phones and PCs.
-- Returns the parts callers fill in. Shared by the inventory and shop windows.

local FONT = Enum.Font.BuilderSansBold

export type Window = {
	frame: Frame,
	title: TextLabel,
	body: Frame, -- area under the title bar
	close: TextButton,
}

local Window = {}

function Window.create(parent: Instance, titleText: string): Window
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(0.7, 0.7)
	frame.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
	frame.BackgroundTransparency = 0.05
	frame.Visible = false
	frame.Parent = parent

	local limits = Instance.new("UISizeConstraint")
	limits.MinSize = Vector2.new(520, 300) -- the shop's sell bar needs this width
	limits.MaxSize = Vector2.new(780, 540)
	limits.Parent = frame

	local cornerRadius = Instance.new("UICorner")
	cornerRadius.CornerRadius = UDim.new(0, 14)
	cornerRadius.Parent = frame

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, -70, 0, 40)
	title.Position = UDim2.fromOffset(16, 8)
	title.Font = FONT
	title.TextScaled = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.Text = titleText
	title.Parent = frame

	local close = Instance.new("TextButton")
	close.Size = UDim2.fromOffset(40, 40)
	close.Position = UDim2.new(1, -50, 0, 8)
	close.BackgroundColor3 = Color3.fromRGB(170, 60, 60)
	close.TextColor3 = Color3.fromRGB(255, 255, 255)
	close.Font = FONT
	close.TextScaled = true
	close.Text = "X"
	close.Parent = frame
	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 10)
	closeCorner.Parent = close

	local body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.Size = UDim2.new(1, -24, 1, -64)
	body.Position = UDim2.fromOffset(12, 56)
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

function Window.clearTiles(grid: ScrollingFrame)
	for _, child in grid:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
end

return Window
