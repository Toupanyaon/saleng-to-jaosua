--!strict
-- The collection book ("สมุดสะสม"): every item in the game, grouped by rarity from common to
-- legendary. Found items show their picture; missing ones are a "?" silhouette. Tapping an item
-- shows where it can be found. Reads the FoundItems attribute. Display only, no rewards (yet).
-- A second page lists lifetime achievements (AchievementState attribute from AchievementService).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Achievements = require(Config:WaitForChild("Achievements"))
local CollectionLogic = require(Shared:WaitForChild("Collection"):WaitForChild("CollectionLogic"))
local Cosmetics = require(Config:WaitForChild("Cosmetics"))
local EventLogic = require(Shared:WaitForChild("Events"):WaitForChild("EventLogic"))
local Events = require(Config:WaitForChild("Events"))
local GameDay = require(Shared:WaitForChild("Time"):WaitForChild("GameDay"))
local Items = require(Config:WaitForChild("Items"))
local LootTables = require(Config:WaitForChild("LootTables"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))

local UI = script.Parent.Parent:WaitForChild("UI")
local BottomBar = require(UI:WaitForChild("BottomBar"))
local ItemTile = require(UI:WaitForChild("ItemTile"))
local Theme = require(UI:WaitForChild("Theme"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

local RARITY_ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local FACTORY_SECTION = "factory"
local PILE_ORDER = { "household", "market", "electronics", "truck", "nightMarket", "templeDistrict" }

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

-- One page per event that has started, newest last. Nothing found in time shows as missed.
local function addEvents(found: { [string]: boolean }, firstOrder: number)
	for i, event in Events.list do
		local status = eventStatus(event)
		if status ~= "soon" then
			local count = 0
			for _, item in event.items do
				count += if found[item.id] then 1 else 0
			end
			header(
				string.format("%s อีเวนต์ %s  %d/%d", event.icon, event.name, count, #event.items),
				Theme.gold,
				firstOrder + i * 2 - 1
			)
			local gridFrame = tileGrid(firstOrder + i * 2)
			for order, item in event.items do
				addTile(item, {
					hidden = not found[item.id],
					hiddenText = if status == "over" then "พลาดแล้ว" else nil,
					order = order,
				}, gridFrame)
			end
		end
	end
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
	-- Factory goods are made, not found: they get their own page and don't count toward the book.
	local mainItems: { [string]: Items.ItemDef } = {}
	local factoryItems: { [string]: Items.ItemDef } = {}
	for itemId, item in Items.byId do
		if item.factory then
			factoryItems[itemId] = item
		else
			mainItems[itemId] = item
		end
	end
	local sections, foundCount, total = CollectionLogic.sections(mainItems, RARITY_ORDER, found)
	local factorySections = CollectionLogic.sections(factoryItems, RARITY_ORDER, found)
	for _, section in factorySections do
		section.rarity = FACTORY_SECTION
		table.insert(sections, section)
	end

	clearList()

	for sectionIndex, section in sections do
		local isFactory = section.rarity == FACTORY_SECTION
		local rarity = section.rarity :: Items.Rarity
		local color = if isFactory then Theme.gold else ItemTile.rarityColor(rarity)
		header(
			string.format(
				"%s  %d/%d",
				if isFactory then "🏭 ของจากโรงงาน" else Items.RARITY_NAME[rarity],
				section.found,
				#section.ids
			),
			color,
			sectionIndex * 2 - 1
		)
		local gridFrame = tileGrid(sectionIndex * 2)
		for i, itemId in section.ids do
			addTile(Items.byId[itemId], { hidden = not found[itemId], order = i }, gridFrame)
		end
	end

	local percent = if total > 0 then math.floor(foundCount / total * 100) else 0
	window.title.Text = string.format("📖 สมุดสะสม  %d/%d (%d%%)", foundCount, total, percent)
	addEvents(eventFound, #sections * 2)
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
	player:GetAttributeChangedSignal("AchievementState"):Connect(function()
		if page == "achievements" then
			refresh()
		end
	end)
end

return CollectionController
