--!strict
-- The dialog box at the bottom of the screen (R3): villagers' talk (S3) and cutscene lines (S4).
-- Red and gold frame, the speaker's face in a ViewportFrame, their name, and text that types out
-- letter by letter. Click or tap the box (or press Space) to finish the typing; buttons appear
-- under the text when the line is done.
--
--   Dialog.show({ name = "ป้าศรี", portrait = model?, text = "...", options = { ... } }, onOption)
--   Dialog.hide()

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Fit = require(script.Parent:WaitForChild("Fit"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local CHARS_PER_SECOND = 40
local WIDTH, HEIGHT = 760, 200

export type Option = { key: string, text: string, kind: string? }
export type Line = {
	name: string,
	portrait: Model?, -- shown face-on; nil = no picture
	text: string,
	options: { Option }?,
}

local Dialog = {}

local gui: ScreenGui
local frame: Frame
local nameLabel: TextLabel
local textLabel: TextLabel
local viewport: ViewportFrame
local buttons: Frame
local hint: TextLabel
local typing = 0 -- increases each show, so an old typewriter stops
local fullText = ""
local finished = true
local onDone: (() -> ())? = nil

local function build()
	local player = Players.LocalPlayer
	gui = Instance.new("ScreenGui")
	gui.Name = "Dialog"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.Parent = player:WaitForChild("PlayerGui")

	frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -16)
	frame.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	frame.Visible = false
	frame.Active = true
	frame.Parent = gui
	Theme.panel(frame).Thickness = 3
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	Fit.watch(frame, function(screenX, screenY)
		scale.Scale = math.min(1, screenX * 0.96 / WIDTH, screenY * 0.45 / HEIGHT)
	end)

	local face = Instance.new("Frame")
	face.Size = UDim2.fromOffset(150, 150)
	face.Position = UDim2.fromOffset(14, 14)
	face.BackgroundColor3 = Theme.redDeep
	face.Parent = frame
	Theme.corner(face, 12)
	Theme.goldBorder(face, 2)
	viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(200, 200, 200)
	viewport.LightColor = Color3.fromRGB(255, 245, 230)
	viewport.Parent = face

	nameLabel = Theme.label({
		Size = UDim2.new(1, -200, 0, 30),
		Position = UDim2.fromOffset(180, 10),
		TextColor3 = Theme.goldLight,
		TextSize = 24,
	}, frame)
	textLabel = Theme.label({
		Size = UDim2.new(1, -200, 0, 96),
		Position = UDim2.fromOffset(180, 42),
		TextScaled = false,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextSize = 22,
		Font = Theme.fontLight,
		RichText = false,
	}, frame)
	buttons = Instance.new("Frame")
	buttons.BackgroundTransparency = 1
	buttons.Size = UDim2.new(1, -200, 0, 44)
	buttons.Position = UDim2.new(0, 180, 1, -54)
	buttons.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = buttons
	hint = Theme.label({
		Size = UDim2.fromOffset(200, 20),
		Position = UDim2.new(1, -214, 1, -28),
		Text = "แตะเพื่อไปต่อ ▼",
		TextColor3 = Theme.muted,
		TextSize = 16,
		Font = Theme.fontLight,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, frame)

	-- Click/tap anywhere on the box, or Space: finish typing, or go on when there are no buttons.
	local catcher = Instance.new("TextButton")
	catcher.Text = ""
	catcher.BackgroundTransparency = 1
	catcher.Size = UDim2.fromScale(1, 1)
	catcher.ZIndex = 0
	catcher.Parent = frame
	catcher.Activated:Connect(function()
		Dialog.advance()
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and frame.Visible and input.KeyCode == Enum.KeyCode.Space then
			Dialog.advance()
		end
	end)
end

local function setPortrait(model: Model?)
	viewport:ClearAllChildren()
	if not model then
		return
	end
	local copy = model:Clone()
	copy:PivotTo(CFrame.new())
	copy.Parent = viewport
	local head = copy:FindFirstChild("Head") :: BasePart?
	local at = if head then head.Position else Vector3.new(0, 4.6, 0)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(at + Vector3.new(0, 0.3, -5), at - Vector3.new(0, 0.5, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

-- Finishes typing; if typing was already done and there are no buttons, closes or moves on.
function Dialog.advance()
	if not frame.Visible then
		return
	end
	if not finished then
		typing += 1
		finished = true
		textLabel.MaxVisibleGraphemes = -1
		buttons.Visible = true
		hint.Visible = #buttons:GetChildren() <= 1
		return
	end
	if #buttons:GetChildren() <= 1 and onDone then
		local done = onDone
		onDone = nil
		done()
	end
end

-- Shows one line. `onOption(key)` runs when a button is pressed; `onNext()` when a line without
-- buttons is clicked past (cutscenes). Typing makes a soft blip now and then.
function Dialog.show(line: Line, onOption: ((string) -> ())?, onNext: (() -> ())?)
	if not frame then
		build()
	end
	frame.Visible = true
	nameLabel.Text = line.name
	setPortrait(line.portrait)
	fullText = line.text
	textLabel.Text = fullText
	onDone = onNext
	for _, child in buttons:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	for i, option in line.options or {} do
		local kind = (option.kind or "gold") :: any
		local button = Theme.button(option.text, kind, buttons)
		button.LayoutOrder = i
		button.Size = UDim2.fromOffset(140, 44)
		button.AutomaticSize = Enum.AutomaticSize.X
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 14)
		pad.PaddingRight = UDim.new(0, 14)
		pad.Parent = button
		button.Activated:Connect(function()
			if kind ~= "disabled" and onOption then
				Sfx.play("click")
				onOption(option.key)
			end
		end)
	end
	buttons.Visible = false
	hint.Visible = false

	typing += 1
	local mine = typing
	finished = false
	textLabel.MaxVisibleGraphemes = 0
	local total = utf8.len(fullText) or #fullText
	task.spawn(function()
		local shown = 0
		while shown < total and typing == mine do
			shown += 1
			textLabel.MaxVisibleGraphemes = shown
			if shown % 6 == 1 then
				Sfx.play("talk")
			end
			task.wait(1 / CHARS_PER_SECOND)
		end
		if typing == mine then
			finished = true
			textLabel.MaxVisibleGraphemes = -1
			buttons.Visible = true
			hint.Visible = #buttons:GetChildren() <= 1
		end
	end)
end

function Dialog.hide()
	if frame then
		typing += 1
		frame.Visible = false
		onDone = nil
	end
end

function Dialog.isOpen(): boolean
	return frame ~= nil and frame.Visible
end

return Dialog
