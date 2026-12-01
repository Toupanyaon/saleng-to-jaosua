--!strict
-- The game's look in one place: Thai temple red, gold and white. Every window, button and label
-- takes its colors and fonts from here, so changing the theme means editing only this file.

local Theme = {
	red = Color3.fromRGB(150, 22, 28), -- window background
	redDark = Color3.fromRGB(105, 14, 20), -- inner panels, item tiles
	redDeep = Color3.fromRGB(66, 8, 12), -- selected tile, toasts
	gold = Color3.fromRGB(226, 179, 60), -- borders, titles, primary buttons
	goldLight = Color3.fromRGB(252, 224, 140), -- highlights, selected border
	white = Color3.fromRGB(255, 250, 240), -- main text
	muted = Color3.fromRGB(235, 190, 180), -- secondary text on red
	disabled = Color3.fromRGB(115, 75, 75), -- buttons that can't be used now
	danger = Color3.fromRGB(255, 120, 110), -- warnings, "ไม่รับ"
	success = Color3.fromRGB(70, 175, 95), -- confirm actions (sell, buy)

	font = Enum.Font.BuilderSansBold,
	fontLight = Enum.Font.BuilderSans,
}

export type ButtonKind = "gold" | "red" | "success" | "disabled"

function Theme.corner(parent: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 10)
	c.Parent = parent
end

function Theme.goldBorder(parent: Instance, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Theme.gold
	stroke.Thickness = thickness or 2
	stroke.Parent = parent
	return stroke
end

-- Paints a button for its state. Gold buttons use red text; everything else uses white.
function Theme.paintButton(button: TextButton, kind: ButtonKind)
	if kind == "gold" then
		button.BackgroundColor3 = Theme.gold
		button.TextColor3 = Theme.redDeep
	elseif kind == "red" then
		button.BackgroundColor3 = Theme.redDark
		button.TextColor3 = Theme.goldLight
	elseif kind == "success" then
		button.BackgroundColor3 = Theme.success
		button.TextColor3 = Theme.white
	else
		button.BackgroundColor3 = Theme.disabled
		button.TextColor3 = Theme.muted
	end
end

function Theme.button(text: string, kind: ButtonKind, parent: Instance): TextButton
	local button = Instance.new("TextButton")
	button.Font = Theme.font
	button.TextScaled = true
	button.Text = text
	button.AutoButtonColor = true
	Theme.paintButton(button, kind)
	button.Parent = parent
	Theme.corner(button, 8)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.Parent = button
	return button
end

-- A red panel with a gold border. Returns the border so callers can change its thickness.
function Theme.panel(frame: Frame, background: Color3?): UIStroke
	frame.BackgroundColor3 = background or Theme.red
	frame.BackgroundTransparency = 0
	Theme.corner(frame, 12)
	return Theme.goldBorder(frame, 2)
end

function Theme.label(props: { [string]: any }, parent: Instance): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Theme.font
	l.TextScaled = true
	l.TextColor3 = Theme.white
	l.TextXAlignment = Enum.TextXAlignment.Left
	for key, value in props do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

return Theme
