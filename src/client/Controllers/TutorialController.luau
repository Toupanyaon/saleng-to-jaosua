--!strict
-- Shows the new-player tutorial: ป้าแจ่ม's words at the bottom, a 3D arrow and a line on the
-- ground to the next place, a pulsing border on the next button, and "ข้าม" at the top right.
-- The server decides the step (TutorialStep attribute); this only points at things.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Buyers = require(Config:WaitForChild("Buyers"))
local Tutorial = require(Config:WaitForChild("Tutorial"))
local TutorialLogic = require(Shared:WaitForChild("Tutorial"):WaitForChild("TutorialLogic"))
local Upgrades = require(Config:WaitForChild("Upgrades"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SkipTutorial = Remotes:WaitForChild("SkipTutorial") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Window = require(UI:WaitForChild("Window"))

local HudController = require(script.Parent:WaitForChild("HudController"))

local player = Players.LocalPlayer

local THINK_SECONDS = 0.2
local ARROW_GAP = 4 -- studs above what it points at
local LINE_MIN_DISTANCE = 10
local LETTERS_PER_SECOND = 45

-- What to show right now.
type Guide = {
	text: string,
	at: BasePart?, -- arrow above this part
	button: GuiObject?, -- pulsing border on this button
}

local TutorialController = {}

local gui: ScreenGui
local dialog: Frame
local words: TextLabel
local skip: TextButton
local arrow: Model
local arrowTip: Attachment
local line: Beam
local pulse: UIStroke

local running = false
local welcoming = false
local current: Guide? = nil

local function attr(name: string): number
	local value = player:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function nearestPile(): BasePart?
	local root = rootPart()
	local best: BasePart?, bestDistance = nil, math.huge
	for _, pile in CollectionService:GetTagged("ScrapPile") do
		if pile:IsA("BasePart") and pile:IsDescendantOf(Workspace) and pile.Transparency < 1 then
			local distance = if root then (pile.Position - root.Position).Magnitude else 0
			if distance < bestDistance then
				best, bestDistance = pile, distance
			end
		end
	end
	return best
end

local function scrapShop(): BasePart?
	for _, shop in CollectionService:GetTagged("ScrapShop") do
		local buyerId = shop:GetAttribute("BuyerId")
		if shop:IsA("BasePart") and (buyerId == nil or buyerId == Buyers.DEFAULT_ID) then
			return shop
		end
	end
	return nil
end

local function ownVehicle(): BasePart?
	local folder = Workspace:FindFirstChild("Vehicles")
	local model = folder and folder:FindFirstChild(player.Name .. "_Vehicle")
	local pile = model and model:FindFirstChild("CargoPile")
	return if pile and pile:IsA("BasePart") then pile else nil
end

local function stepText(step: number): string
	return Tutorial.STEPS[step].text
end

local function guideFor(step: number): Guide?
	if not Tutorial.STEPS[step] then
		return nil
	end
	local bagFull = attr("BagCount") >= attr("BagCapacity")
	local toPile: Guide = { text = stepText(2), at = nearestPile() }
	local toShop: Guide = { text = stepText(4), at = scrapShop() }

	if step == 1 then
		return { text = stepText(1), button = HudController.Button("summon") }
	elseif step == 2 then
		return toPile
	elseif step == 3 then
		if not bagFull then
			toPile.text ..= string.format(" (%d/%d)", attr("BagCount"), attr("BagCapacity"))
			return toPile
		end
		local vehicle = ownVehicle()
		if not vehicle then
			-- Came back later, or the vehicle is gone: call it again first.
			return { text = stepText(1), button = HudController.Button("summon") }
		end
		return { text = stepText(3), at = vehicle }
	elseif step == 4 then
		return toShop
	elseif step == 5 then
		if attr("Cash") >= Upgrades.tools[2].price then
			local name = if HudController.GarageOpen() then "tool" else "garage"
			return { text = stepText(5), button = HudController.Button(name) }
		end
		local next = if bagFull or attr("CargoCount") > 0 then toShop else toPile
		return { text = Tutorial.NEED_MORE, at = next.at }
	end
	return { text = stepText(step) }
end

local function say(text: string)
	if words.Text == text then
		return
	end
	-- Counting up inside the same sentence ("(3/5)") shouldn't type it all out again.
	local sameLine = string.match(words.Text, "^[^%(]+") == string.match(text, "^[^%(]+")
	words.Text = text
	if sameLine then
		return
	end
	local length = utf8.len(text) or #text
	words.MaxVisibleGraphemes = 0
	TweenService:Create(
		words,
		TweenInfo.new(length / LETTERS_PER_SECOND, Enum.EasingStyle.Linear),
		{ MaxVisibleGraphemes = length }
	):Play()
end

local function highlight(button: GuiObject?)
	pulse.Parent = button or gui
	pulse.Enabled = button ~= nil
end

local function think()
	local step = attr("TutorialStep")
	local guide = if running and not welcoming then guideFor(step) else nil
	current = guide
	if not guide then
		dialog.Visible = false
		highlight(nil)
		return
	end
	say(guide.text)
	highlight(guide.button)
	-- Out of the way of windows; the pulsing border is enough while choosing in the garage.
	dialog.Visible = not Window.anyOpen() and not HudController.GarageOpen()
end

-- Every frame: bob and spin the arrow over its target, and draw the line to it.
local function draw()
	local target = current and current.at
	local root = rootPart()
	if not target or not target.Parent or not root then
		arrow.Parent = nil
		line.Enabled = false
		return
	end
	local now = os.clock()
	local top = target.Position + Vector3.new(0, target.Size.Y / 2 + ARROW_GAP, 0)
	arrow:PivotTo(CFrame.new(top + Vector3.new(0, math.sin(now * 4) * 0.6, 0)) * CFrame.Angles(0, now * 2, 0))
	arrow.Parent = Workspace

	local from = root:FindFirstChild("TutorialLineStart")
	if not from or not from:IsA("Attachment") then
		local attachment = Instance.new("Attachment")
		attachment.Name = "TutorialLineStart"
		attachment.Position = Vector3.new(0, -2.5, 0)
		attachment.Parent = root
		from = attachment
	end
	line.Attachment0 = from :: Attachment
	line.Enabled = (top - root.Position).Magnitude > LINE_MIN_DISTANCE
end

local function buildArrow()
	arrow = Instance.new("Model")
	arrow.Name = "TutorialArrow"
	local function shape(className: "Part" | "WedgePart", size: Vector3, at: CFrame): BasePart
		local p = Instance.new(className) :: BasePart
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = size
		p.CFrame = at
		p.Color = Theme.gold
		p.Material = Enum.Material.Neon
		p.Parent = arrow
		return p
	end
	-- The tip is the model's origin: two upside-down wedges back to back, then the shaft.
	local flip = CFrame.Angles(0, 0, math.pi)
	shape("WedgePart", Vector3.new(1, 2, 1.6), CFrame.new(0, 1, -0.8) * flip)
	shape("WedgePart", Vector3.new(1, 2, 1.6), CFrame.new(0, 1, 0.8) * CFrame.Angles(0, math.pi, 0) * flip)
	local shaft = shape("Part", Vector3.new(1, 2.4, 1.3), CFrame.new(0, 3.2, 0))
	shaft.PivotOffset = CFrame.new(0, -3.2, 0)
	arrow.PrimaryPart = shaft

	arrowTip = Instance.new("Attachment")
	arrowTip.Position = Vector3.new(0, -3.2, 0)
	arrowTip.Parent = shaft

	local glow = Instance.new("Highlight")
	glow.FillColor = Theme.goldLight
	glow.FillTransparency = 0.3
	glow.OutlineColor = Theme.redDeep
	glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	glow.Parent = arrow

	line = Instance.new("Beam")
	line.Attachment1 = arrowTip
	line.Color = ColorSequence.new(Theme.gold)
	line.Transparency = NumberSequence.new(0.35)
	line.LightEmission = 0.6
	line.Width0 = 0.5
	line.Width1 = 0.5
	line.FaceCamera = true
	line.Enabled = false
	line.Parent = shaft
end

local function welcome()
	welcoming = true
	local banner = Theme.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.35),
		Size = UDim2.fromScale(0.7, 0.12),
		Text = Tutorial.WELCOME,
		TextColor3 = Theme.gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.2,
		TextStrokeColor3 = Theme.redDeep,
	}, gui)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.4
	scale.Parent = banner
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(Tutorial.WELCOME_SECONDS, function()
		banner:Destroy()
		welcoming = false
	end)
end

-- The player list sits where "ข้าม" goes, so it waits until the tutorial is over.
local function showPlayerList(shown: boolean)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, shown)
	end)
end

local function setRunning(on: boolean)
	if running == on then
		return
	end
	running = on
	skip.Visible = on
	showPlayerList(not on)
	if on then
		welcome()
	end
	think()
end

local function onStep()
	local step = attr("TutorialStep")
	setRunning(step >= 1 and step <= TutorialLogic.LAST_STEP)
	think()
end

function TutorialController:Init()
	gui = Instance.new("ScreenGui")
	gui.Name = "Tutorial"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 3
	gui.Parent = player:WaitForChild("PlayerGui")

	dialog = Instance.new("Frame")
	dialog.AnchorPoint = Vector2.new(0.5, 1)
	dialog.Position = UDim2.new(0.5, 0, 1, -72)
	dialog.Size = UDim2.new(0.9, 0, 0, 88)
	dialog.Visible = false
	dialog.Parent = gui
	Theme.panel(dialog)
	local limits = Instance.new("UISizeConstraint")
	limits.MaxSize = Vector2.new(540, 88)
	limits.Parent = dialog
	local face = Theme.label({
		Size = UDim2.fromOffset(68, 68),
		Position = UDim2.fromOffset(10, 10),
		BackgroundTransparency = 0,
		BackgroundColor3 = Theme.redDeep,
		Text = Tutorial.NPC_ICON,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, dialog)
	Theme.corner(face, 34)
	Theme.goldBorder(face, 2)
	Theme.label({
		Size = UDim2.new(1, -100, 0, 24),
		Position = UDim2.fromOffset(90, 8),
		Text = Tutorial.NPC_NAME,
		TextColor3 = Theme.gold,
	}, dialog)
	words = Theme.label({
		Size = UDim2.new(1, -100, 0, 46),
		Position = UDim2.fromOffset(90, 34),
		Text = "",
		TextScaled = false,
		TextSize = 20,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, dialog)

	skip = Theme.button("ข้าม ▶▶", "red", gui)
	skip.AnchorPoint = Vector2.new(1, 0)
	skip.Position = UDim2.new(1, -12, 0, 12)
	skip.Size = UDim2.fromOffset(110, 44)
	skip.Visible = false
	Theme.goldBorder(skip, 2)
	skip.Activated:Connect(function()
		setRunning(false)
		SkipTutorial:FireServer()
	end)

	pulse = Instance.new("UIStroke")
	pulse.Name = "TutorialPulse"
	pulse.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	pulse.Color = Theme.white
	pulse.Enabled = false
	pulse.Parent = gui
	TweenService
		:Create(
			pulse,
			TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Thickness = 6 }
		)
		:Play()

	buildArrow()
end

function TutorialController:Start()
	player:GetAttributeChangedSignal("TutorialStep"):Connect(onStep)
	onStep()
	RunService.Heartbeat:Connect(function()
		if running or arrow.Parent then
			draw()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(THINK_SECONDS)
			if running then
				think()
			end
		end
	end)
end

return TutorialController
