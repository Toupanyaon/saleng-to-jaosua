--!strict
-- A centered window in the game theme (red, gold border, gold title) with a close button,
-- sized to fit phones and PCs. Shared by the inventory, shop and collection windows.

local Fit = require(script.Parent:WaitForChild("Fit"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local MIN_SIZE = Vector2.new(540, 350) -- the shop's sell bar needs this much
local MAX_SIZE = Vector2.new(800, 560)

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

-- Whether any window is showing (pop-ups wait their turn instead of replacing it).
function Window.anyOpen(): boolean
	for _, frame in allFrames do
		if frame.Visible then
			return true
		end
	end
	return false
end

function Window.create(parent: Instance, titleText: string): Window
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Visible = false
	frame.Parent = parent
	Theme.panel(frame).Thickness = 3
	table.insert(allFrames, frame)

	-- Laid out no smaller than MIN_SIZE; a screen smaller than that gets the same window, shrunk.
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	Fit.watch(frame, function(screenX, screenY)
		local width = math.clamp(screenX * 0.7, MIN_SIZE.X, MAX_SIZE.X)
		local height = math.clamp(screenY * 0.72, MIN_SIZE.Y, MAX_SIZE.Y)
		frame.Size = UDim2.fromOffset(width, height)
		scale.Scale = math.min(1, screenX * 0.96 / width, screenY * 0.96 / height)
	end)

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
	close.Size = UDim2.fromOffset(52, 46)
	close.Position = UDim2.new(1, -58, 0, 4)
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

-- A side panel (darker red) with a scrolling `content` list. Children stack top to bottom in
-- the order they are added (Window.line / Window.iconLine), so nothing is placed by fixed
-- pixel positions and a short window just scrolls instead of overflowing.
function Window.sidePanel(parent: Instance, size: UDim2, position: UDim2): ScrollingFrame
	local panel = Instance.new("Frame")
	panel.Size = size
	panel.Position = position
	panel.Parent = parent
	Theme.panel(panel, Theme.redDark)

	local content = Instance.new("ScrollingFrame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.Size = UDim2.new(1, -16, 1, -16)
	content.Position = UDim2.fromOffset(8, 8)
	content.ScrollBarThickness = 4
	content.ScrollBarImageColor3 = Theme.gold
	content.CanvasSize = UDim2.new()
	content.AutomaticCanvasSize = Enum.AutomaticSize.Y
	content.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = content
	return content
end

-- Removes everything added to a side panel, keeping its layout.
function Window.clearContent(content: Instance)
	for _, child in content:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

local function nextOrder(content: Instance): number
	local count = 0
	for _, child in content:GetChildren() do
		if child:IsA("GuiObject") then
			count += 1
		end
	end
	return count + 1
end

export type LineOptions = {
	color: Color3?,
	size: number?, -- text size in pixels (default 18)
	bold: boolean?, -- default true
	align: Enum.TextXAlignment?, -- default Center
}

-- One line (or wrapped paragraph) of text at the bottom of a side panel.
function Window.line(content: Instance, text: string, options: LineOptions?): TextLabel
	local opts: LineOptions = options or {}
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, -8, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextWrapped = true
	label.TextScaled = false
	label.TextSize = opts.size or 18
	label.Font = if opts.bold == false then Theme.fontLight else Theme.font
	label.TextColor3 = opts.color or Theme.white
	label.TextXAlignment = opts.align or Enum.TextXAlignment.Center
	label.Text = text
	label.LayoutOrder = nextOrder(content)
	label.Parent = content
	return label
end

-- A square slot for a big icon at the bottom of a side panel; draw the icon into the returned frame.
function Window.iconLine(content: Instance, pixels: number): Frame
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(pixels, pixels)
	holder.LayoutOrder = nextOrder(content)
	holder.Parent = content
	return holder
end

return Window
