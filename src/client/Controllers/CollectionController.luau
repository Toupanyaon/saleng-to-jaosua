--!strict
-- The collection book ("สมุดสะสม"): every item in the game, grouped into sets by zone (R4,
-- Config/CollectionSets), then one set per event. Each set's header shows progress and its reward;
-- finishing one is rewarded by the server (CollectionSetService). Found items show their picture;
-- missing ones are a "?" silhouette. Tapping an item shows where it can be found.
-- Reads the FoundItems, EventItems and SetsDone attributes.
-- A second page lists lifetime achievements (AchievementState attribute from AchievementService).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Achievements = require(Config:WaitForChild("Achievements"))
local CollectionSets = require(Config:WaitForChild("CollectionSets"))
local Story = require(Config:WaitForChild("Story"))
local CollectionLogic = require(Shared:WaitForChild("Collection"):WaitForChild("CollectionLogic"))
local Cosmetics = require(Config:WaitForChild("Cosmetics"))
local EventLogic = require(Shared:WaitForChild("Events"):WaitForChild("EventLogic"))
local Events = require(Config:WaitForChild("Events"))
local GameDay = require(Shared:WaitForChild("Time"):WaitForChild("GameDay"))
local Items = require(Config:WaitForChild("Items"))
local LootTables = require(Config:WaitForChild("LootTables"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))
local SetLogic = require(Shared:WaitForChild("Collection"):WaitForChild("SetLogic"))

local UI = script.Parent.Parent:WaitForChild("UI")
local BottomBar = require(UI:WaitForChild("BottomBar"))
local ItemTile = require(UI:WaitForChild("ItemTile"))
local Theme = require(UI:WaitForChild("Theme"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

local RARITY_ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local RARITY_RANK: { [string]: number } = {}
for i, rarity in RARITY_ORDER do
	RARITY_RANK[rarity] = i
end
local BONUS_PERCENT = math.floor(CollectionSets.BONUS * 100 + 0.5)
local SETS = SetLogic.all(CollectionSets, Events.list)
local PILE_ORDER = {
	"household",
	"market",
	"electronics",
	"truck",
	"nightMarket",
	"templeDistrict",
	"restaurantBack",
	"repairBack",
	"canalSide",
	"windBlown",
	"floodDebris",
	"hiddenStash",
}

local CollectionController = {}

local window: Window.Window
local list: ScrollingFrame
local detail: ScrollingFrame
local selectedId: string? = nil
local page: "items" | "achievements" = "items"
local pageButton: TextButton

local refresh: () -> ()

local function foundSet(attribute: string): { [string]: boolean }
	local encoded = player:GetAttribute(attribute)
	return CollectionLogic.decode(if type(encoded) == "string" then encoded else "")
end

-- Where an item can come from, as Thai text.
local function sourcesOf(itemId: string): string
	local names = {}
	for _, pileType in PILE_ORDER do
		local pile = LootTables.piles[pileType]
		if pile then
			for _, entry in pile.entries do
				if entry.id == itemId then
					table.insert(names, pile.name)
					break
				end
			end
		end
	end
	for _, entry in LootTables.safe do
		if entry.id == itemId then
			table.insert(names, "ข้างใน" .. Items.byId[Items.SAFE_ID].name)
			break
		end
	end
	return if #names > 0 then table.concat(names, ", ") else "ยังไม่มีที่ให้หา"
end

-- "soon" | "on" | "over" for an event today.
local function eventStatus(event: Events.EventDef): string
	local day = Workspace:GetAttribute("GameDay")
	if type(day) ~= "number" then
		return "soon"
	end
	return (EventLogic.status(event, day, GameDay.fromDate))
end

local function showEventDetail(item: Events.EventItem, isFound: boolean)
	local from, over = "", false
	for _, event in Events.list do
		if table.find(event.items, item) then
			from, over = event.name, eventStatus(event) == "over"
		end
	end
	local color = ItemTile.rarityColor(item.rarity)
	if isFound then
		ItemTile.icon(item, Window.iconLine(detail, 72), UDim2.fromScale(1, 1), UDim2.new())
	end
	local name = if isFound
		then item.name
		elseif over then "พลาดแล้ว"
		else "ยังไม่เคยเจอ"
	Window.line(detail, name, { color = if isFound then color else Theme.muted, size = 22 })
	Window.line(detail, "ของอีเวนต์ " .. from, { color = Theme.gold, size = 17 })
	if not over then
		Window.line(
			detail,
			"คุ้ยกองขยะช่วงอีเวนต์ มีโอกาสเจอ เจอแล้วได้เงินทันที",
			{ size = 16, bold = false }
		)
	end
end

local function showDetail(found: { [string]: boolean }, eventFound: { [string]: boolean })
	Window.clearContent(detail)
	local eventItem = selectedId and Events.itemById[selectedId]
	if eventItem then
		showEventDetail(eventItem, eventFound[eventItem.id] == true)
		return
	end
	local item = selectedId and Items.byId[selectedId]
	if not item then
		Window.line(
			detail,
			"แตะที่ของเพื่อดูรายละเอียด",
			{ color = Theme.muted }
		)
		return
	end

	local isFound = found[item.id] == true
	local color = ItemTile.rarityColor(item.rarity)
	local iconSlot = Window.iconLine(detail, 72)
	if isFound then
		ItemTile.icon(item, iconSlot, UDim2.fromScale(1, 1), UDim2.new())
	else
		Theme.label({
			Size = UDim2.fromScale(1, 1),
			Text = "?",
			TextColor3 = Theme.redDeep,
			TextXAlignment = Enum.TextXAlignment.Center,
		}, iconSlot)
	end
	Window.line(detail, if isFound then item.name else "ยังไม่เคยเจอ", {
		color = if isFound then color else Theme.muted,
		size = 22,
	})
	Window.line(
		detail,
		"ระดับ " .. Items.RARITY_NAME[item.rarity],
		{ color = color, size = 16, bold = false }
	)
	if isFound and item.value > 0 then
		Window.line(
			detail,
			"ราคาพื้นฐาน ฿" .. NumberFormat.short(item.value),
			{ color = Theme.goldLight, size = 16, bold = false }
		)
	end
	Window.line(
		detail,
		if isFound then "หาได้จาก" else "เบาะแส: หาได้จาก",
		{ color = Theme.gold, size = 17 }
	)
	Window.line(
		detail,
		if item.factory
			then "โรงงานรีไซเคิลในอาณาจักร"
			else sourcesOf(item.id),
		{ size = 16, bold = false }
	)
end

local function header(text: string, color: Color3, order: number)
	Theme.label({
		Size = UDim2.new(1, -8, 0, 30),
		LayoutOrder = order,
		Text = text,
		TextColor3 = color,
	}, list)
end

local function tileGrid(order: number): Frame
	local gridFrame = Instance.new("Frame")
	gridFrame.BackgroundTransparency = 1
	gridFrame.Size = UDim2.new(1, -8, 0, 0)
	gridFrame.AutomaticSize = Enum.AutomaticSize.Y
	gridFrame.LayoutOrder = order
	gridFrame.Parent = list
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(96, 112)
	layout.CellPadding = UDim2.fromOffset(8, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = gridFrame
	return gridFrame
end

local function addTile(item: any, options: ItemTile.Options, gridFrame: Frame)
	options.selected = item.id == selectedId
	ItemTile.create(item, options, gridFrame).Activated:Connect(function()
		selectedId = item.id
		refresh()
	end)
end

-- The event a set came from (event sets only).
local function eventOfSet(set: SetLogic.SetDef): Events.EventDef?
	for _, event in Events.list do
		if "event:" .. event.id == set.id then
			return event
		end
	end
	return nil
end

-- Item tiles, common to legendary. `missed`: an event that is over.
local function addTiles(
	items: { string },
	isEvent: boolean,
	found: { [string]: boolean },
	missed: boolean,
	order: number
)
	local gridFrame = tileGrid(order)
	local ids = table.clone(items)
	local function itemOf(id: string): any
		return if isEvent then Events.itemById[id] else Items.byId[id]
	end
	table.sort(ids, function(x, y)
		local a, b = itemOf(x), itemOf(y)
		if RARITY_RANK[a.rarity] ~= RARITY_RANK[b.rarity] then
			return RARITY_RANK[a.rarity] < RARITY_RANK[b.rarity]
		end
		if a.value ~= b.value then
			return a.value < b.value
		end
		return x < y
	end)
	for i, id in ids do
		addTile(itemOf(id), {
			hidden = not found[id],
			hiddenText = if missed and not found[id] then "พลาดแล้ว" else nil,
			order = i,
		}, gridFrame)
	end
end

-- One set: a header with progress, a line with its reward (or what it gives now), then its tiles.
-- Zone sets are sorted common to legendary. Returns false if the set is hidden (an event not yet on).
local function addSet(set: SetLogic.SetDef, found: { [string]: boolean }, isDone: boolean, order: number): boolean
	local status = "on"
	if set.event then
		local event = eventOfSet(set)
		status = if event then eventStatus(event) else "soon"
		if status == "soon" then
			return false
		end
	end
	local got, total = SetLogic.progress(set, found)
	header(
		string.format("%s ชุด%s  %d/%d%s", set.icon, set.name, got, total, if isDone then "  ✅" else ""),
		if isDone then Theme.gold else Theme.goldLight,
		order
	)
	local title = Cosmetics.byId[set.title]
	local titleText = if title then title.icon .. " " .. title.name else ""
	local reward = if set.event
		then "ครบชุด: ฉายา " .. titleText
		else string.format(
			"ครบชุด: ของชุดนี้ขาย +%d%% ตลอดไป · ฉายา %s",
			BONUS_PERCENT,
			titleText
		)
	Theme.label({
		Size = UDim2.new(1, -8, 0, 22),
		LayoutOrder = order + 1,
		Text = if isDone
			then "✅ ได้แล้ว · " .. string.sub(reward, #"ครบชุด: " + 1)
			else "🎁 " .. reward,
		TextColor3 = if isDone then Theme.gold else Theme.muted,
		TextScaled = false,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, list)
	addTiles(set.items, set.event == true, found, status == "over", order + 2)
	return true
end

local function clearList()
	for _, child in list:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

-- One row per achievement: icon, name, progress bar (or ✅), done ones last.
local function achievementRow(achievement: any, isDone: boolean, value: number, target: number, order: number)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -12, 0, 56)
	row.LayoutOrder = order
	row.BackgroundColor3 = if isDone then Theme.redDeep else Theme.redDark
	row.Parent = list
	Theme.corner(row, 8)
	Theme.label({
		Size = UDim2.fromOffset(44, 44),
		Position = UDim2.fromOffset(6, 6),
		Text = achievement.icon,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, row)
	Theme.label({
		Size = UDim2.new(1, -150, 0, 24),
		Position = UDim2.fromOffset(56, 4),
		Text = achievement.name,
		TextColor3 = if isDone then Theme.gold else Theme.white,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)
	if isDone then
		Theme.label({
			Size = UDim2.fromOffset(80, 44),
			Position = UDim2.new(1, -88, 0, 6),
			Text = "✅",
		}, row)
		return
	end
	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, -150, 0, 12)
	track.Position = UDim2.fromOffset(56, 34)
	track.BackgroundColor3 = Theme.redDeep
	track.Parent = row
	Theme.corner(track, 6)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(if target > 0 then math.clamp(value / target, 0, 1) else 0, 1)
	fill.BackgroundColor3 = Theme.gold
	fill.Parent = track
	Theme.corner(fill, 6)
	Theme.label({
		Size = UDim2.fromOffset(84, 24),
		Position = UDim2.new(1, -90, 0, 28),
		Text = NumberFormat.short(value) .. "/" .. NumberFormat.short(target),
		TextColor3 = Theme.goldLight,
		TextScaled = false,
		TextSize = 15,
	}, row)
end

local function refreshAchievements()
	clearList()
	Window.clearContent(detail)
	local raw = player:GetAttribute("AchievementState")
	local ok, state = pcall(function()
		return HttpService:JSONDecode(if type(raw) == "string" then raw else "{}")
	end)
	local done: { [string]: boolean } = {}
	local progress = if ok and type(state) == "table" and type(state.progress) == "table" then state.progress else {}
	local doneCount = 0
	if ok and type(state) == "table" and type(state.done) == "table" then
		for _, id in state.done do
			done[id] = true
			doneCount += 1
		end
	end
	for i, achievement in Achievements.list do
		local isDone = done[achievement.id] == true
		local p = progress[achievement.id]
		local value = if type(p) == "table" then tonumber(p[1]) or 0 else 0
		local target = if type(p) == "table" then tonumber(p[2]) or 1 else 1
		-- Unfinished first, closest to done on top; finished at the bottom.
		local share = if target > 0 then math.clamp(value / target, 0, 0.999) else 0
		local order = if isDone then 2000 + i else math.floor((1 - share) * 1000)
		achievementRow(achievement, isDone, value, target, order)
	end
	window.title.Text = string.format("🏆 ความสำเร็จ  %d/%d", doneCount, #Achievements.list)

	Window.line(detail, "🏆 ความสำเร็จ", { color = Theme.gold, size = 22 })
	Window.line(
		detail,
		"ทำสำเร็จแต่ละอันได้เงินตามระดับรถที่มีตอนนั้น",
		{ size = 16, bold = false }
	)
	Window.line(
		detail,
		string.format("ทุก %d อันได้ฉายาฟรี 1 อัน", Achievements.TITLE_EVERY),
		{ size = 16, bold = false }
	)
	for i, titleId in Achievements.TITLES do
		local title = Cosmetics.byId[titleId]
		local need = i * Achievements.TITLE_EVERY
		local got = doneCount >= need
		Window.line(
			detail,
			string.format("%s %s %s  (%d)", if got then "✅" else "🔒", title.icon, title.name, need),
			{ color = if got then Theme.gold else Theme.muted, size = 16, bold = false }
		)
	end
end

function refresh()
	if not window.frame.Visible then
		return
	end
	pageButton.Text = if page == "items" then "🏆 ความสำเร็จ" else "📖 ของสะสม"
	if page == "achievements" then
		refreshAchievements()
		return
	end
	local found = foundSet("FoundItems")
	local eventFound = foundSet("EventItems")
	local done = foundSet("SetsDone")

	clearList()
	-- Book total: everything you can find (factory goods are made, not found, so they don't count).
	local foundCount, total = 0, 0
	for itemId, item in Items.byId do
		if not item.factory then
			total += 1
			foundCount += if found[itemId] then 1 else 0
		end
	end
	local doneCount, shown = 0, 0
	for i, set in SETS do
		local isDone = done[set.id] == true
		if addSet(set, if set.event then eventFound else found, isDone, i * 3) then
			shown += 1
			doneCount += if isDone then 1 else 0
		end
	end

	-- Pages without a reward (R4): things found where they belong, and in secret spots.
	for i, bookPage in CollectionSets.pages do
		local got = 0
		for _, itemId in bookPage.items do
			got += if found[itemId] then 1 else 0
		end
		local order = #SETS * 3 + i * 2
		header(
			string.format("%s %s  %d/%d", bookPage.icon, bookPage.name, got, #bookPage.items),
			Theme.goldLight,
			order
		)
		addTiles(bookPage.items, false, found, false, order + 1)
	end

	-- The story page (R3 S4): เถ้าแก่เฮง's chest, given by the last chapter. It is not an item: it
	-- can't be sold, never goes in the bag and doesn't count toward the book's total.
	local raw = player:GetAttribute("StoryState")
	local storyDone = type(raw) == "string" and (tonumber(string.match(raw, '"chapter":(%d+)')) or 0) > #Story.chapters
	header("📜 หน้าเนื้อเรื่อง", Theme.goldLight, #SETS * 3 + 10)
	ItemTile.create(Story.treasure, {
		hidden = not storyDone,
		hiddenText = "จบเนื้อเรื่อง",
		footer = if storyDone then "ขายไม่ได้" else nil,
	}, tileGrid(#SETS * 3 + 11))

	local percent = if total > 0 then math.floor(foundCount / total * 100) else 0
	window.title.Text = string.format(
		"📖 สมุดสะสม  %d/%d (%d%%) · ครบ %d/%d ชุด",
		foundCount,
		total,
		percent,
		doneCount,
		shown
	)
	showDetail(found, eventFound)
end

function CollectionController.Open()
	Window.open(window)
	refresh()
end

function CollectionController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Collection"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local toggle = BottomBar.add("📖", "สมุดสะสม", 3)

	window = Window.create(gui, "📖 สมุดสะสม")
	pageButton = Theme.button("🏆 ความสำเร็จ", "gold", window.title.Parent :: Instance)
	pageButton.Size = UDim2.fromOffset(170, 40)
	pageButton.Position = UDim2.new(1, -236, 0, 7)
	window.title.Size = UDim2.new(1, -250, 0, 38)
	pageButton.Activated:Connect(function()
		page = if page == "items" then "achievements" else "items"
		refresh()
	end)

	list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Size = UDim2.fromScale(0.62, 1)
	list.ScrollBarThickness = 6
	list.ScrollBarImageColor3 = Theme.gold
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = window.body
	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 6)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = list
	local listPadding = Instance.new("UIPadding")
	listPadding.PaddingLeft = UDim.new(0, 4)
	listPadding.PaddingTop = UDim.new(0, 4)
	listPadding.Parent = list

	detail = Window.sidePanel(window.body, UDim2.fromScale(0.36, 1), UDim2.fromScale(0.64, 0))

	toggle.Activated:Connect(function()
		if window.frame.Visible then
			window.frame.Visible = false
		else
			CollectionController.Open()
		end
	end)
end

function CollectionController:Start()
	player:GetAttributeChangedSignal("FoundItems"):Connect(refresh)
	player:GetAttributeChangedSignal("EventItems"):Connect(refresh)
	player:GetAttributeChangedSignal("SetsDone"):Connect(refresh)
	player:GetAttributeChangedSignal("AchievementState"):Connect(function()
		if page == "achievements" then
			refresh()
		end
	end)
end

return CollectionController
