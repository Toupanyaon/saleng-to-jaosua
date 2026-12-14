--!strict
-- The story on the HUD (R3 S4), from the server's "StoryState" attribute:
--   * a tracker on the right: chapter, current step, progress; "▶ ดูฉาก" when a scene waits;
--     folds into a small 📜 button
--   * the secret pile (storyPile steps): built here only for this player, "คุ้ย" asks the server
--   * the chase (chapter 2): ไอ้ตี๋ runs his loop; "ทวงคืน" asks the server, which checks where
--     he was; after the time runs out he waits at เจ๊หมวย's stall ("ไล่ไอ้ตี๋" restarts)
--   * 🎬 over other players who are watching a scene
--   * banners when a chapter starts or ends (Net.StoryBanner)
-- The server decides everything; this only shows it and sends intents.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Story = require(Shared.Config.Story)
local StoryLogic = require(Shared.Story.StoryLogic)
local Upgrades = require(Shared.Config.Upgrades)

local UI = script.Parent.Parent:WaitForChild("UI")
local Characters = require(UI.Characters)
local DayClock = require(UI.DayClock)
local Sfx = require(UI.Sfx)
local Theme = require(UI.Theme)
local HudController = require(script.Parent.HudController)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StoryAction = Remotes:WaitForChild("StoryAction") :: RemoteEvent
local StoryBanner = Remotes:WaitForChild("StoryBanner") :: RemoteEvent

local player = Players.LocalPlayer

local StoryController = {}

local CHASE_SPEED = Upgrades.WALK_SPEED * Story.CHASE_SPEED_FACTOR
local WIDTH = 250

type State = {
	chapter: number,
	step: number,
	progress: number,
	ready: boolean,
	chaseAt: number?,
	seen: { string },
}

local state: State? = nil
local folded = false

local panel: Frame
local titleLabel: TextLabel
local stepLabel: TextLabel
local progressLabel: TextLabel
local playButton: TextButton
local foldButton: TextButton
local openButton: TextButton

local pile: Model? = nil
local pileMarker: string? = nil
local runner: Characters.Character? = nil
local runnerPrompt: ProximityPrompt? = nil
local chaseLabel: TextLabel

local function readState(): State?
	local raw = player:GetAttribute("StoryState")
	if type(raw) ~= "string" then
		return nil
	end
	local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok and type(decoded) == "table" then decoded :: any else nil
end

local function marker(name: string): CFrame?
	for _, part in CollectionService:GetTagged("StoryMarker") do
		if part:IsA("BasePart") and part:GetAttribute("Name") == name then
			return part.CFrame * CFrame.new(0, -part.Size.Y / 2, 0)
		end
	end
	return nil
end

local function currentStep(s: State): (any?, any?)
	local chapter = Story.chapters[s.chapter]
	if not chapter then
		return nil, nil
	end
	return chapter, chapter.steps[s.step]
end

local function isNight(): boolean
	return DayClock.isNight()
end

-- Tracker -----------------------------------------------------------------------------------------

local function stepText(step: any): string
	local text = step.text
	if step.dayText and not isNight() then
		text = step.dayText
	end
	return StoryLogic.fill(text, player.DisplayName)
end

local function refreshTracker()
	local s = state
	local chapter, step
	if s then
		chapter, step = currentStep(s)
	end
	local show = s ~= nil and chapter ~= nil and (s :: State).ready and step ~= nil
	panel.Visible = show and not folded
	openButton.Visible = show and folded
	if not show then
		return
	end
	local st = s :: State
	titleLabel.Text = string.format("📜 บท %d: %s", st.chapter, chapter.title)
	stepLabel.Text = stepText(step)
	local target = StoryLogic.target(step)
	if step.kind == "scene" or step.kind == "talk" or step.kind == "chase" then
		progressLabel.Text = ""
	elseif step.kind == "find" and step.item then
		progressLabel.Text = string.format("%s %s", Items.byId[step.item].icon, Items.byId[step.item].name)
	else
		progressLabel.Text = string.format("%d / %d", math.min(st.progress, target), target)
	end
	playButton.Visible = step.kind == "scene"
end

local function buildTracker()
	local gui = Instance.new("ScreenGui")
	gui.Name = "StoryTracker"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1
	gui.Parent = player:WaitForChild("PlayerGui")

	panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -12, 0, 150)
	panel.Size = UDim2.fromOffset(WIDTH, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Visible = false
	panel.Parent = gui
	Theme.panel(panel)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 10)
	padding.Parent = panel

	local titleRow = Instance.new("Frame")
	titleRow.BackgroundTransparency = 1
	titleRow.Size = UDim2.fromScale(1, 0)
	titleRow.AutomaticSize = Enum.AutomaticSize.Y
	titleRow.LayoutOrder = 1
	titleRow.Parent = panel

	local function label(order: number, size: number, color: Color3, parent: Instance?): TextLabel
		local l = Theme.label({
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextScaled = false,
			TextSize = size,
			TextWrapped = true,
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = order,
		}, parent or panel)
		return l
	end
	titleLabel = label(1, 17, Theme.gold, titleRow)
	titleLabel.Size = UDim2.new(1, -28, 0, 0)
	stepLabel = label(2, 15, Theme.white)
	progressLabel = label(3, 15, Theme.gold)

	playButton = Theme.button("▶ ดูฉาก", "gold", panel)
	playButton.Name = "Play"
	playButton.Size = UDim2.new(1, 0, 0, 34)
	playButton.LayoutOrder = 4
	playButton.Activated:Connect(function()
		StoryAction:FireServer("play")
	end)

	foldButton = Instance.new("TextButton")
	foldButton.Name = "Fold"
	foldButton.BackgroundTransparency = 1
	foldButton.Text = "—"
	foldButton.TextColor3 = Theme.gold
	foldButton.TextSize = 20
	foldButton.Font = Theme.font
	foldButton.AnchorPoint = Vector2.new(1, 0)
	foldButton.Position = UDim2.new(1, 4, 0, -4)
	foldButton.Size = UDim2.fromOffset(28, 28)
	foldButton.Parent = titleRow
	foldButton.Activated:Connect(function()
		folded = true
		refreshTracker()
	end)

	openButton = Theme.button("📜", "gold", gui)
	openButton.Name = "Open"
	openButton.AnchorPoint = Vector2.new(1, 0)
	openButton.Position = UDim2.new(1, -12, 0, 150)
	openButton.Size = UDim2.fromOffset(44, 44)
	openButton.Visible = false
	openButton.Activated:Connect(function()
		folded = false
		refreshTracker()
	end)

	chaseLabel = Theme.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.fromOffset(340, 40),
		BackgroundTransparency = 0.1,
		BackgroundColor3 = Theme.redDeep,
		TextColor3 = Theme.gold,
		Visible = false,
	}, gui)
	Theme.corner(chaseLabel, 10)
	Theme.goldBorder(chaseLabel, 1.5)
end

-- Secret pile -------------------------------------------------------------------------------------

local function clearPile()
	if pile then
		pile:Destroy()
	end
	pile = nil
	pileMarker = nil
end

local function buildPile(markerName: string)
	local at = marker(markerName)
	if not at then
		return
	end
	local model = Instance.new("Model")
	model.Name = "StoryPile"
	local colors = { Color3.fromRGB(120, 96, 70), Color3.fromRGB(96, 84, 70), Color3.fromRGB(140, 120, 90) }
	local base: Part? = nil
	for i = 1, 7 do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = i == 1
		p.Size = if i == 1 then Vector3.new(6, 1.6, 6) else Vector3.new(1.4 + i % 3, 0.8 + (i % 2), 1.6)
		local angle = i * 2.1
		p.CFrame = at
			* CFrame.new(
				if i == 1
					then Vector3.new(0, 0.8, 0)
					else Vector3.new(math.cos(angle) * 1.6, 1.8, math.sin(angle) * 1.6)
			)
			* CFrame.Angles(0, angle, 0.3)
		p.Color = colors[i % 3 + 1]
		p.Material = Enum.Material.Ground
		p.Parent = model
		if i == 1 then
			base = p
		end
	end
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Color = ColorSequence.new(Color3.fromRGB(255, 215, 110))
	sparkle.LightEmission = 1
	sparkle.Size = NumberSequence.new(0.3, 0)
	sparkle.Rate = 6
	sparkle.Lifetime = NumberRange.new(1, 1.5)
	sparkle.Speed = NumberRange.new(1, 2)
	sparkle.Parent = base
	local prompt = Instance.new("ProximityPrompt")
	-- Named like the piles' prompts: PromptController gives it this player's dig time (the
	-- server's cooldown) and FeedbackController the digging noises while it's held.
	prompt.Name = "DigPrompt"
	prompt.ActionText = "คุ้ย"
	prompt.ObjectText = "กองลับ"
	local digTime = player:GetAttribute("DigTime")
	prompt.HoldDuration = if type(digTime) == "number" then digTime else 1
	prompt.MaxActivationDistance = Story.STORY_PILE_RANGE - 2
	prompt.RequiresLineOfSight = false
	prompt.Parent = base
	prompt.Triggered:Connect(function()
		StoryAction:FireServer("storyDig")
	end)
	model.Parent = Workspace
	pile = model
	pileMarker = markerName
end

-- Chase -------------------------------------------------------------------------------------------

local function chasePoints(): { { number } }
	local points = {}
	for _, name in Story.CHASE_ROUTE do
		local at = marker(name)
		if at then
			table.insert(points, { at.Position.X, at.Position.Z })
		end
	end
	return points
end

local function clearRunner()
	if runner then
		runner.model:Destroy()
	end
	runner = nil
	runnerPrompt = nil
	chaseLabel.Visible = false
end

local function ensureRunner(): Characters.Character
	if runner then
		return runner
	end
	local c = Characters.build("aiTee")
	c.model.Parent = Workspace
	local prompt = Instance.new("ProximityPrompt")
	prompt.RequiresLineOfSight = false
	prompt.Parent = c.body
	prompt.Triggered:Connect(function()
		if prompt.ActionText == "ทวงคืน" then
			StoryAction:FireServer("catch")
		else
			StoryAction:FireServer("chaseStart")
		end
	end)
	runner = c
	runnerPrompt = prompt
	return c
end

-- Each frame while a chase step is on.
local function updateRunner(s: State, step: any)
	if not step or step.kind ~= "chase" then
		if runner then
			clearRunner()
		end
		return
	end
	local c = ensureRunner()
	local prompt = runnerPrompt :: ProximityPrompt
	local hip = Characters.hip(c)
	local started = s.chaseAt
	local elapsed = if started then Workspace:GetServerTimeNow() - started else math.huge
	if elapsed <= Story.CHASE_SECONDS then
		local points = chasePoints()
		local t = elapsed + Story.CHASE_HEAD_START / CHASE_SPEED
		local x, z = StoryLogic.loopAt(points, CHASE_SPEED, t)
		local nx, nz = StoryLogic.loopAt(points, CHASE_SPEED, t + 0.1)
		local ground = (marker(Story.CHASE_ROUTE[1]) or CFrame.new()).Position.Y
		local at = Vector3.new(x, ground + hip, z)
		local ahead = Vector3.new(nx, ground + hip, nz)
		local cf = if (ahead - at).Magnitude > 0.01 then CFrame.lookAt(at, ahead) else CFrame.new(at)
		Characters.pose(c, cf, "run", os.clock())
		prompt.ActionText = "ทวงคืน"
		prompt.ObjectText = "ไอ้ตี๋"
		prompt.HoldDuration = 1
		prompt.MaxActivationDistance = 10
		chaseLabel.Visible = true
		chaseLabel.Text = string.format(
			"🏃 ไล่ไอ้ตี๋! เหลือ %d วิ",
			math.ceil(Story.CHASE_SECONDS - elapsed)
		)
	else
		local stall = marker(Story.CHASE_ROUTE[1])
		if stall then
			Characters.pose(c, stall * CFrame.new(0, hip, 0), "laugh", os.clock())
		end
		prompt.ActionText = "ไล่ไอ้ตี๋"
		prompt.ObjectText = "ไอ้ตี๋"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = Story.CHASE_RETRY_RANGE - 4
		chaseLabel.Visible = false
	end
end

-- 🎬 over others watching a scene -----------------------------------------------------------------

local function watchCutsceneIcon(other: Player)
	if other == player then
		return
	end
	local function update()
		local character = other.Character
		local head = character and character:FindFirstChild("Head")
		if not head then
			return
		end
		local existing = head:FindFirstChild("StoryWatching")
		if other:GetAttribute("InCutscene") == true then
			if not existing then
				local billboard = Instance.new("BillboardGui")
				billboard.Name = "StoryWatching"
				billboard.Size = UDim2.fromOffset(40, 40)
				billboard.StudsOffset = Vector3.new(0, 2.5, 0)
				billboard.AlwaysOnTop = true
				billboard.MaxDistance = 80
				local icon = Instance.new("TextLabel")
				icon.BackgroundTransparency = 1
				icon.Size = UDim2.fromScale(1, 1)
				icon.Text = "🎬"
				icon.TextScaled = true
				icon.Parent = billboard
				billboard.Parent = head
			end
		elseif existing then
			existing:Destroy()
		end
	end
	other:GetAttributeChangedSignal("InCutscene"):Connect(update)
	other.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 10)
		update()
	end)
	update()
end

-- Start -------------------------------------------------------------------------------------------

local function onState()
	state = readState()
	local s = state
	local step
	if s and s.ready then
		step = select(2, currentStep(s))
	end
	-- Secret pile
	local want = if step and step.kind == "storyPile" then step.marker else nil
	if want ~= pileMarker then
		clearPile()
		if want then
			buildPile(want)
		end
	end
	refreshTracker()
end

function StoryController:Start()
	buildTracker()
	player:GetAttributeChangedSignal("StoryState"):Connect(onState)
	task.spawn(function() -- night-only steps read differently in the day
		local night = isNight()
		while true do
			task.wait(5)
			if isNight() ~= night then
				night = isNight()
				refreshTracker()
			end
		end
	end)
	CollectionService:GetInstanceAddedSignal("StoryMarker"):Connect(onState)
	onState()

	RunService.Heartbeat:Connect(function()
		local s = state
		local step
		if s and s.ready then
			step = select(2, currentStep(s))
		end
		if s then
			updateRunner(s, step)
		elseif runner then
			clearRunner()
		end
	end)

	StoryBanner.OnClientEvent:Connect(function(kind: unknown, chapterId: unknown, rewards: unknown)
		local chapter = type(chapterId) == "number" and Story.chapters[chapterId]
		if not chapter then
			return
		end
		if kind == "start" then
			HudController.Toast("📜 บทใหม่: " .. chapter.title, "Epic")
			Sfx.play("Epic")
		elseif kind == "done" then
			HudController.Toast(
				string.format("🏆 จบบท %d: %s", chapter.id, chapter.title)
					.. (if type(rewards) == "string" and rewards ~= "" then " · " .. rewards else ""),
				"Legendary"
			)
			Sfx.play("Legendary")
		end
	end)

	for _, other in Players:GetPlayers() do
		watchCutsceneIcon(other)
	end
	Players.PlayerAdded:Connect(watchCutsceneIcon)
end

return StoryController
