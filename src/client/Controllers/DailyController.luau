--!strict
-- Daily windows: the "📜 เควส" window (three quests from NPCs, progress, claim/deliver) and the
-- 7-day login streak window (opened by the server with ShowDaily, or from the quest window).
-- Reads the QuestState / DailyState JSON attributes published by DailyService. Display only:
-- every button just sends a request the server re-checks.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Daily = require(Shared:WaitForChild("Config"):WaitForChild("Daily"))
local GameDay = require(Shared:WaitForChild("Time"):WaitForChild("GameDay"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ShowDaily = Remotes:WaitForChild("ShowDaily") :: RemoteEvent
local ClaimDaily = Remotes:WaitForChild("ClaimDaily") :: RemoteEvent
local ClaimQuest = Remotes:WaitForChild("ClaimQuest") :: RemoteEvent
local DeliverQuest = Remotes:WaitForChild("DeliverQuest") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local BottomBar = require(UI:WaitForChild("BottomBar"))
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
	dailyButton.Visible = dailyReady
	dot.Visible = claimable or dailyReady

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

	questWindow = Window.create(gui, "📜 เควสวันนี้")
	dailyButton =
		Theme.button("🎁 รางวัลรายวัน", "gold", questWindow.title.Parent :: Instance)
	dailyButton.Size = UDim2.fromOffset(170, 40)
	dailyButton.Position = UDim2.new(1, -236, 0, 7)
	dailyButton.Visible = false
	questWindow.title.Size = UDim2.new(1, -250, 0, 38)

	-- Scrolls on short screens (landscape phones) so the rows never run under the footer.
	questList = Instance.new("ScrollingFrame")
	questList.BackgroundTransparency = 1
	questList.BorderSizePixel = 0
	questList.Size = UDim2.new(1, 0, 1, -36)
	questList.ScrollBarThickness = 6
	questList.ScrollBarImageColor3 = Theme.gold
	questList.CanvasSize = UDim2.new()
	questList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	questList.Parent = questWindow.body
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = questList
	questFooter = Theme.label({
		Size = UDim2.new(1, 0, 0, 28),
		Position = UDim2.new(0, 0, 1, -28),
		TextColor3 = Theme.goldLight,
		Font = Theme.fontLight,
	}, questWindow.body)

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
			renderQuests()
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
			end
		end
	end)
end

return DailyController
