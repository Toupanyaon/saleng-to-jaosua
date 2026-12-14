--!strict
-- Daily windows: the "📜 เควส" window and the 7-day login streak window (opened by the server
-- with ShowDaily, or from the quest window). The quest window has tabs:
--   รายวัน    three quests from NPCs, progress, claim/deliver (QuestState / DailyState, DailyService)
--   ชาวบ้าน   friendship with each villager, the request held and a cancel button (R3 S3,
--             VillagerState from VillagerService)
-- Display only: every button just sends a request the server re-checks.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Daily = require(Shared:WaitForChild("Config"):WaitForChild("Daily"))
local VillagerLogic = require(Shared:WaitForChild("Villagers"):WaitForChild("VillagerLogic"))
local Villagers = require(Shared:WaitForChild("Config"):WaitForChild("Villagers"))
local Zones = require(Shared:WaitForChild("Config"):WaitForChild("Zones"))
local Story = require(Shared:WaitForChild("Config"):WaitForChild("Story"))
local Cosmetics = require(Shared:WaitForChild("Config"):WaitForChild("Cosmetics"))
local GameDay = require(Shared:WaitForChild("Time"):WaitForChild("GameDay"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ShowDaily = Remotes:WaitForChild("ShowDaily") :: RemoteEvent
local ClaimDaily = Remotes:WaitForChild("ClaimDaily") :: RemoteEvent
local ClaimQuest = Remotes:WaitForChild("ClaimQuest") :: RemoteEvent
local DeliverQuest = Remotes:WaitForChild("DeliverQuest") :: RemoteEvent
local VillagerAction = Remotes:WaitForChild("VillagerAction") :: RemoteEvent
local StoryAction = Remotes:WaitForChild("StoryAction") :: RemoteEvent

local Workspace = game:GetService("Workspace")

local UI = script.Parent.Parent:WaitForChild("UI")
local BottomBar = require(UI:WaitForChild("BottomBar"))
local DayClock = require(UI:WaitForChild("DayClock"))
local Theme = require(UI:WaitForChild("Theme"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

type QuestView = {
	id: string,
	text: string,
	npc: string,
	progress: number,
	target: number,
	claimed: boolean,
	deliver: boolean,
	reward: number,
}

local DailyController = {}

local questWindow: Window.Window
local questList: ScrollingFrame
local dailyPage: Frame
local villagerPage: ScrollingFrame
local storyPage: ScrollingFrame
local tabButtons: { [string]: TextButton } = {}
local currentTab = "daily"
local questFooter: TextLabel
local dailyButton: TextButton
local dot: Frame
local streakWindow: Window.Window
local streakSlots: Frame
local claimButton: TextButton

local function decode(name: string): any
	local raw = player:GetAttribute(name)
	if type(raw) ~= "string" or raw == "" then
		return nil
	end
	local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok then value else nil
end

local function rewardText(index: number, factor: number): string
	local reward = Daily.REWARDS[index]
	if reward.kind == "cash" then
		return "฿" .. NumberFormat.short((reward.amount or 0) * factor)
	elseif reward.kind == "luckPotion" then
		return "ยาโชค x2\n15 นาที"
	elseif reward.kind == "cashPotion" then
		return "ยาเงิน x2\n15 นาที"
	end
	return "ตู้เซฟฟรี\n+ สีเงินยวง"
end

local function formatCountdown(seconds: number): string
	return string.format("%d ชม. %d นาที", seconds // 3600, (seconds % 3600) // 60)
end

local function renderQuests()
	local state = decode("QuestState")
	for _, child in questList:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local quests: { QuestView } = if state then state.quests else {}
	local claimable = false
	for i, quest in quests do
		local npc = Daily.NPCS[quest.npc] or { name = quest.npc, icon = "?" }
		local done = quest.progress >= quest.target
		claimable = claimable or (done and not quest.claimed)

		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -10, 0, 92) -- room for the scroll bar
		row.LayoutOrder = i
		row.Parent = questList
		Theme.panel(row, Theme.redDark)

		local portrait = Theme.label({
			Size = UDim2.fromOffset(56, 56),
			Position = UDim2.fromOffset(10, 18),
			BackgroundTransparency = 0,
			BackgroundColor3 = Theme.redDeep,
			Text = npc.icon,
			TextXAlignment = Enum.TextXAlignment.Center,
		}, row)
		Theme.corner(portrait, 28)
		Theme.goldBorder(portrait, 2)

		Theme.label({
			Size = UDim2.new(1, -230, 0, 20),
			Position = UDim2.fromOffset(76, 8),
			Text = npc.name,
			TextColor3 = Theme.goldLight,
			Font = Theme.fontLight,
		}, row)
		Theme.label({
			Size = UDim2.new(1, -230, 0, 26),
			Position = UDim2.fromOffset(76, 28),
			Text = quest.text,
		}, row)

		local track = Instance.new("Frame")
		track.Size = UDim2.new(1, -310, 0, 14)
		track.Position = UDim2.fromOffset(76, 64)
		track.BackgroundColor3 = Theme.redDeep
		track.Parent = row
		Theme.corner(track, 7)
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(math.clamp(quest.progress / quest.target, 0, 1), 1)
		fill.BackgroundColor3 = if done then Theme.success else Theme.gold
		fill.Parent = track
		Theme.corner(fill, 7)
		Theme.label({
			Size = UDim2.fromOffset(80, 20),
			Position = UDim2.new(1, -228, 0, 60),
			Text = string.format("%s/%s", NumberFormat.short(quest.progress), NumberFormat.short(quest.target)),
			Font = Theme.fontLight,
		}, row)

		local button = Theme.button("", "disabled", row)
		button.Size = UDim2.fromOffset(130, 44)
		button.Position = UDim2.new(1, -142, 0.5, -22)
		if quest.claimed then
			button.Text = "✓ รับแล้ว"
		elseif done then
			button.Text = "รับ ฿" .. NumberFormat.short(quest.reward)
			Theme.paintButton(button, "success")
			button.Activated:Connect(function()
				ClaimQuest:FireServer(i)
			end)
		elseif quest.deliver then
			button.Text = "ส่งของ"
			Theme.paintButton(button, "gold")
			button.Activated:Connect(function()
				DeliverQuest:FireServer(i)
			end)
		else
			button.Text = "฿" .. NumberFormat.short(quest.reward)
		end
	end

	local daily = decode("DailyState")
	local dailyReady = daily ~= nil and daily.canClaim == true
	dailyButton.Visible = dailyReady and currentTab == "daily"
	local villagerState = decode("VillagerState")
	local handIn = false
	for _, v in (villagerState and villagerState.villagers or {}) :: { [string]: any } do
		handIn = handIn or (v.request ~= nil and v.request.done == true)
	end
	dot.Visible = claimable or dailyReady or handIn

	local resetIn = formatCountdown(GameDay.secondsUntilNext(os.time()))
	if state then
		questFooter.Text = if state.bonusClaimed
			then "รับโบนัสครบ 3 เควสแล้ว · เควสใหม่ใน " .. resetIn
			else string.format(
				"ทำครบ 3 เควสได้โบนัส ฿%s · เควสใหม่ใน %s",
				NumberFormat.short(state.bonus),
				resetIn
			)
	else
		questFooter.Text = "กำลังโหลดเควส..."
	end
end

-- One row per villager: friendship, what it gives, and the request held (with a cancel button).
local function renderVillagers()
	for _, child in villagerPage:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local state = decode("VillagerState")
	local views: { [string]: any } = state and state.villagers or {}
	local now = Workspace:GetServerTimeNow()
	for i, villager in Villagers.list do
		local v = views[villager.id] or { points = 0, level = 0, met = false }
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -10, 0, 118)
		row.LayoutOrder = i
		row.Parent = villagerPage
		Theme.panel(row, Theme.redDark)

		local portrait = Theme.label({
			Size = UDim2.fromOffset(56, 56),
			Position = UDim2.fromOffset(10, 12),
			BackgroundTransparency = 0,
			BackgroundColor3 = Theme.redDeep,
			Text = villager.icon,
			TextSize = 30,
			TextXAlignment = Enum.TextXAlignment.Center,
		}, row)
		Theme.corner(portrait, 28)
		Theme.goldBorder(portrait, 2)

		local level = v.level or 0
		local hearts = string.rep("💛", level) .. string.rep("🤍", #Villagers.LEVEL_POINTS - level)
		Theme.label({
			Size = UDim2.new(1, -90, 0, 22),
			Position = UDim2.fromOffset(76, 6),
			Text = string.format("%s  %s", villager.name, hearts),
			TextColor3 = Theme.goldLight,
		}, row)
		local nextAt = v.nextAt
		local perkNow = VillagerLogic.perkText(Villagers, villager.id, level)
		local perkNext = if nextAt then VillagerLogic.perkText(Villagers, villager.id, level + 1) else nil
		Theme.label({
			Size = UDim2.new(1, -90, 0, 40),
			Position = UDim2.fromOffset(76, 28),
			Text = string.format(
				"%s · %s\n%s",
				if nextAt
					then string.format("แต้มสนิท %d/%d", v.points or 0, nextAt)
					else "สนิทสุดแล้ว",
				if perkNow ~= "" then "ได้: " .. perkNow else "ยังไม่ได้ของดี",
				if perkNext then "ขั้นถัดไป: " .. perkNext else ""
			),
			TextSize = 16,
			TextScaled = false,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Font = Theme.fontLight,
			TextColor3 = Theme.muted,
		}, row)

		local status: string
		local request = v.request
		if not v.met then
			status = "🔒 ปลดล็อก"
				.. Zones.byId[villager.zone].name
				.. "ก่อนถึงจะเจอ"
		elseif request then
			status = string.format(
				"📜 %s  (%s/%s)%s",
				request.text,
				NumberFormat.short(request.progress),
				NumberFormat.short(request.target),
				if request.done then "  ✓ กลับไปส่งงานได้เลย" else ""
			)
		elseif villager.nightOnly and not DayClock.isNight() then
			status = "🌙 ออกมาเฉพาะกลางคืน ที่"
				.. Zones.byId[villager.zone].name
		elseif now < (v.cooldown or 0) then
			status = string.format(
				"⏳ มีคำขอใหม่ในอีก %d นาที",
				math.ceil(((v.cooldown or 0) - now) / 60)
			)
		elseif v.canOffer then
			status = "❗ มีคำขอให้รับ ไปคุยได้เลย ("
				.. Zones.byId[if villager.id == "taPiak" then "community" else villager.zone].name
				.. ")"
		else
			status = "ไปทักทายได้ที่" .. Zones.byId[villager.zone].name
		end
		Theme.label({
			Size = UDim2.new(1, if request then -230 else -90, 0, 40),
			Position = UDim2.fromOffset(76, 72),
			Text = status,
			TextSize = 18,
			TextScaled = false,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextColor3 = if request and request.done then Theme.success else Theme.white,
		}, row)
		if request then
			local cancel = Theme.button("ยกเลิกคำขอ", "red", row)
			cancel.Size = UDim2.fromOffset(130, 36)
			cancel.Position = UDim2.new(1, -142, 1, -46)
			cancel.TextSize = 18
			cancel.Activated:Connect(function()
				VillagerAction:FireServer(villager.id, "cancel")
			end)
		end
	end
end

-- The story tab (R3 S4): each chapter, where the player is, rewards, and replays of seen scenes.
local function rewardLine(reward: Story.Reward): string
	local parts = {}
	if reward.cash > 0 then
		table.insert(parts, "฿" .. NumberFormat.short(reward.cash))
	end
	for _, id in { reward.title, reward.paint } do
		local cosmetic = Cosmetics.byId[id :: string]
		if cosmetic then
			table.insert(parts, cosmetic.icon .. " " .. cosmetic.name)
		end
	end
	if reward.treasure then
		table.insert(parts, Story.treasure.icon .. " " .. Story.treasure.name)
	end
	return "รางวัล: " .. table.concat(parts, " · ")
end

local function renderStory()
	for _, child in storyPage:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local state = decode("StoryState") or { chapter = 0, step = 1, progress = 0, seen = {} }
	local seen: { [string]: boolean } = {}
	for _, id in state.seen or {} do
		seen[id] = true
	end
	for i, chapter in Story.chapters do
		local done = state.chapter > chapter.id
		local current = state.chapter == chapter.id
		local status: string
		if done then
			status = "✅ จบแล้ว"
		elseif current and state.ready then
			local step = chapter.steps[state.step]
			local text = if step.dayText and not DayClock.isNight() then step.dayText else step.text
			status = string
				.format("▶ ขั้น %d/%d: %s", state.step, #chapter.steps, text)
				:gsub("{player}", player.DisplayName)
		elseif current then
			status = "🔒 " .. chapter.startText
		else
			status = "🔒 จบบทก่อนหน้าก่อน"
		end
		local replays = {}
		for _, step in chapter.steps do
			if step.kind == "scene" and seen[step.scene :: string] then
				table.insert(replays, step.scene :: string)
			end
		end

		local row = Instance.new("Frame")
		row.Name = "Chapter" .. chapter.id
		row.Size = UDim2.new(1, -10, 0, if #replays > 0 then 140 else 96)
		row.LayoutOrder = i
		row.Parent = storyPage
		Theme.panel(row, if current then Theme.redDeep else Theme.redDark)
		Theme.label({
			Size = UDim2.new(1, -20, 0, 24),
			Position = UDim2.fromOffset(10, 6),
			Text = string.format("บท %d: %s", chapter.id, chapter.title),
			TextColor3 = if done then Theme.success else Theme.goldLight,
		}, row)
		Theme.label({
			Size = UDim2.new(1, -20, 0, 40),
			Position = UDim2.fromOffset(10, 32),
			Text = status .. "\n" .. rewardLine(chapter.reward),
			TextSize = 16,
			TextScaled = false,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Font = Theme.fontLight,
			TextColor3 = Theme.white,
		}, row)
		for j, sceneId in replays do
			local button = Theme.button("🎬 " .. Story.scenes[sceneId].title, "red", row)
			button.Name = "Replay_" .. sceneId
			button.Size = UDim2.new(1 / 3, -10, 0, 34)
			button.Position = UDim2.new((j - 1) / 3, 10, 1, -44)
			button.TextSize = 15
			button.Activated:Connect(function()
				questWindow.frame.Visible = false
				StoryAction:FireServer("replay", sceneId)
			end)
		end
	end
end

local function showTab(tab: string)
	currentTab = tab
	dailyPage.Visible = tab == "daily"
	villagerPage.Visible = tab == "villagers"
	storyPage.Visible = tab == "story"
	for key, button in tabButtons do
		Theme.paintButton(button, if key == tab then "gold" else "red")
	end
	if tab == "villagers" then
		renderVillagers()
	elseif tab == "story" then
		renderStory()
	end
	renderQuests()
end

local function renderStreak()
	local daily = decode("DailyState")
	for _, child in streakSlots:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	if not daily then
		return
	end
	local today = daily.day :: number
	local factor = daily.factor :: number
	for i = 1, #Daily.REWARDS do
		local slot = Instance.new("Frame")
		slot.LayoutOrder = i
		slot.Parent = streakSlots
		local isToday = i == today and daily.canClaim
		local past = i < today or (i == today and not daily.canClaim)
		Theme.panel(slot, if isToday then Theme.gold else Theme.redDark)
		Theme.label({
			Size = UDim2.new(1, 0, 0, 24),
			Position = UDim2.fromOffset(0, 6),
			Text = "วันที่ " .. i,
			TextColor3 = if isToday then Theme.redDeep else Theme.goldLight,
			TextXAlignment = Enum.TextXAlignment.Center,
		}, slot)
		Theme.label({
			Size = UDim2.new(1, -10, 0, 56),
			Position = UDim2.fromOffset(5, 34),
			Text = if past then "✓" else rewardText(i, factor),
			TextColor3 = if isToday then Theme.redDeep else Theme.white,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
		}, slot)
	end
	if daily.canClaim then
		claimButton.Text = "รับรางวัลวันที่ " .. today
		Theme.paintButton(claimButton, "success")
	else
		claimButton.Text = "รับแล้ววันนี้ · มาใหม่พรุ่งนี้"
		Theme.paintButton(claimButton, "disabled")
	end
end

function DailyController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Daily"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local toggle = BottomBar.add("📜", "เควส", 5)
	dot = Instance.new("Frame")
	dot.Size = UDim2.fromOffset(16, 16)
	dot.Position = UDim2.new(1, -10, 0, -6)
	dot.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
	dot.Visible = false
	dot.Parent = toggle
	Theme.corner(dot, 8)

	questWindow = Window.create(gui, "📜 เควส")
	questWindow.frame.Name = "QuestWindow" -- unique names for Studio playtests that click by path
	questWindow.body.Name = "Body"
	dailyButton =
		Theme.button("🎁 รางวัลรายวัน", "gold", questWindow.title.Parent :: Instance)
	dailyButton.Size = UDim2.fromOffset(170, 40)
	dailyButton.Position = UDim2.new(1, -236, 0, 7)
	dailyButton.Visible = false
	questWindow.title.Size = UDim2.new(1, -250, 0, 38)

	-- Tabs along the top of the window body.
	local tabBar = Instance.new("Frame")
	tabBar.BackgroundTransparency = 1
	tabBar.Name = "Tabs"
	tabBar.Size = UDim2.new(1, 0, 0, 40)
	tabBar.Parent = questWindow.body
	for i, tab in
		{
			{ "daily", "📋 รายวัน" },
			{ "villagers", "🏘️ ชาวบ้าน" },
			{ "story", "📜 เนื้อเรื่อง" },
		}
	do
		local button = Theme.button(tab[2], "red", tabBar)
		button.Name = "Tab_" .. tab[1]
		button.Size = UDim2.new(0.25, -6, 1, 0)
		button.Position = UDim2.fromScale((i - 1) * 0.25, 0)
		button.TextSize = 20
		tabButtons[tab[1]] = button
		button.Activated:Connect(function()
			showTab(tab[1])
		end)
	end
	dailyPage = Instance.new("Frame")
	dailyPage.BackgroundTransparency = 1
	dailyPage.Size = UDim2.new(1, 0, 1, -48)
	dailyPage.Position = UDim2.fromOffset(0, 48)
	dailyPage.Parent = questWindow.body
	villagerPage = Instance.new("ScrollingFrame")
	villagerPage.BackgroundTransparency = 1
	villagerPage.BorderSizePixel = 0
	villagerPage.Size = UDim2.new(1, 0, 1, -48)
	villagerPage.Position = UDim2.fromOffset(0, 48)
	villagerPage.ScrollBarThickness = 6
	villagerPage.ScrollBarImageColor3 = Theme.gold
	villagerPage.CanvasSize = UDim2.new()
	villagerPage.AutomaticCanvasSize = Enum.AutomaticSize.Y
	villagerPage.Visible = false
	villagerPage.Parent = questWindow.body
	local villagerLayout = Instance.new("UIListLayout")
	villagerLayout.Padding = UDim.new(0, 8)
	villagerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	villagerLayout.Parent = villagerPage
	storyPage = villagerPage:Clone()
	storyPage.Name = "StoryPage"
	storyPage.Parent = questWindow.body

	-- Scrolls on short screens (landscape phones) so the rows never run under the footer.
	questList = Instance.new("ScrollingFrame")
	questList.BackgroundTransparency = 1
	questList.BorderSizePixel = 0
	questList.Size = UDim2.new(1, 0, 1, -36)
	questList.ScrollBarThickness = 6
	questList.ScrollBarImageColor3 = Theme.gold
	questList.CanvasSize = UDim2.new()
	questList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	questList.Parent = dailyPage
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = questList
	questFooter = Theme.label({
		Size = UDim2.new(1, 0, 0, 28),
		Position = UDim2.new(0, 0, 1, -28),
		TextColor3 = Theme.goldLight,
		Font = Theme.fontLight,
	}, dailyPage)

	streakWindow =
		Window.create(gui, "🎁 รางวัลล็อกอินต่อเนื่อง 7 วัน")
	streakSlots = Instance.new("Frame")
	streakSlots.BackgroundTransparency = 1
	streakSlots.Size = UDim2.new(1, 0, 1, -70)
	streakSlots.Parent = streakWindow.body
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(1 / 7, -8, 0, 120)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = streakSlots
	claimButton = Theme.button("", "disabled", streakWindow.body)
	claimButton.Size = UDim2.new(1, 0, 0, 50)
	claimButton.Position = UDim2.new(0, 0, 1, -54)

	toggle.Activated:Connect(function()
		if questWindow.frame.Visible then
			questWindow.frame.Visible = false
		else
			Window.open(questWindow)
			showTab(currentTab)
		end
	end)
	dailyButton.Activated:Connect(function()
		Window.open(streakWindow)
		renderStreak()
	end)
	claimButton.Activated:Connect(function()
		ClaimDaily:FireServer()
	end)
end

function DailyController:Start()
	renderQuests()
	player:GetAttributeChangedSignal("QuestState"):Connect(renderQuests)
	player:GetAttributeChangedSignal("VillagerState"):Connect(function()
		renderQuests() -- the red dot
		if questWindow.frame.Visible and currentTab == "villagers" then
			renderVillagers()
		end
	end)
	player:GetAttributeChangedSignal("StoryState"):Connect(function()
		if questWindow.frame.Visible and currentTab == "story" then
			renderStory()
		end
	end)
	player:GetAttributeChangedSignal("DailyState"):Connect(function()
		renderQuests()
		if streakWindow.frame.Visible then
			renderStreak()
		end
	end)
	ShowDaily.OnClientEvent:Connect(function()
		Window.open(streakWindow)
		renderStreak()
	end)
	-- Keep the reset countdown fresh while the window is open.
	task.spawn(function()
		while true do
			task.wait(30)
			if questWindow.frame.Visible then
				renderQuests()
				if currentTab == "villagers" then
					renderVillagers()
				end
			end
		end
	end)
end

return DailyController
