--!strict
-- The collection book ("สมุดสะสม"): every item in the game, grouped by rarity from common to
-- legendary. Found items show their picture; missing ones are a "?" silhouette. Tapping an item
-- shows where it can be found. Reads the FoundItems attribute. Display only, no rewards (yet).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CollectionLogic = require(Shared:WaitForChild("Collection"):WaitForChild("CollectionLogic"))
local Items = require(Config:WaitForChild("Items"))
local LootTables = require(Config:WaitForChild("LootTables"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))

local UI = script.Parent.Parent:WaitForChild("UI")
local ItemTile = require(UI:WaitForChild("ItemTile"))
local Theme = require(UI:WaitForChild("Theme"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

local RARITY_ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local PILE_ORDER = { "household", "market", "electronics", "truck" }

local CollectionController = {}

local window: Window.Window
local list: ScrollingFrame
local detail: Frame
local selectedId: string? = nil

local function foundSet(): { [string]: boolean }
	local encoded = player:GetAttribute("FoundItems")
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

local function showDetail(found: { [string]: boolean })
	detail:ClearAllChildren()
	local item = selectedId and Items.byId[selectedId]
	if not item then
		Theme.label({
			Size = UDim2.new(1, 0, 0, 50),
			Position = UDim2.fromOffset(0, 10),
			Text = "แตะที่ของเพื่อดูรายละเอียด",
			TextColor3 = Theme.muted,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
		}, detail)
		return
	end

	local isFound = found[item.id] == true
	local color = ItemTile.rarityColor(item.rarity)
	if isFound then
		ItemTile.icon(item, detail, UDim2.fromOffset(90, 90), UDim2.new(0.5, -45, 0, 0))
	else
		Theme.label({
			Size = UDim2.fromOffset(90, 90),
			Position = UDim2.new(0.5, -45, 0, 0),
			Text = "?",
			TextColor3 = Theme.redDeep,
			TextXAlignment = Enum.TextXAlignment.Center,
		}, detail)
	end
	Theme.label({
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 96),
		Text = if isFound then item.name else "ยังไม่เคยเจอ",
		TextColor3 = if isFound then color else Theme.muted,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, detail)
	Theme.label({
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 128),
		Text = "ระดับ " .. Items.RARITY_NAME[item.rarity],
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Center,
		Font = Theme.fontLight,
	}, detail)
	if isFound and item.value > 0 then
		Theme.label({
			Size = UDim2.new(1, 0, 0, 22),
			Position = UDim2.fromOffset(0, 160),
			Text = "ราคาพื้นฐาน ฿" .. NumberFormat.short(item.value),
			TextColor3 = Theme.goldLight,
			Font = Theme.fontLight,
		}, detail)
	end
	Theme.label({
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 190),
		Text = if isFound then "หาได้จาก" else "เบาะแส: หาได้จาก",
		TextColor3 = Theme.gold,
	}, detail)
	Theme.label({
		Size = UDim2.new(1, 0, 0, 70),
		Position = UDim2.fromOffset(0, 214),
		Text = sourcesOf(item.id),
		TextColor3 = Theme.white,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextScaled = false,
		TextSize = 18,
		Font = Theme.fontLight,
	}, detail)
end

local function refresh()
	if not window.frame.Visible then
		return
	end
	local found = foundSet()
	local sections, foundCount, total = CollectionLogic.sections(Items.byId, RARITY_ORDER, found)

	for _, child in list:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end

	for sectionIndex, section in sections do
		local rarity = section.rarity :: Items.Rarity
		local color = ItemTile.rarityColor(rarity)
		Theme.label({
			Name = "Header_" .. rarity,
			Size = UDim2.new(1, -8, 0, 30),
			LayoutOrder = sectionIndex * 2 - 1,
			Text = string.format("%s  %d/%d", Items.RARITY_NAME[rarity], section.found, #section.ids),
			TextColor3 = color,
		}, list)

		local gridFrame = Instance.new("Frame")
		gridFrame.Name = "Grid_" .. rarity
		gridFrame.BackgroundTransparency = 1
		gridFrame.Size = UDim2.new(1, -8, 0, 0)
		gridFrame.AutomaticSize = Enum.AutomaticSize.Y
		gridFrame.LayoutOrder = sectionIndex * 2
		gridFrame.Parent = list
		local layout = Instance.new("UIGridLayout")
		layout.CellSize = UDim2.fromOffset(96, 112)
		layout.CellPadding = UDim2.fromOffset(8, 8)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = gridFrame

		for i, itemId in section.ids do
			local tile = ItemTile.create(Items.byId[itemId], {
				hidden = not found[itemId],
				selected = itemId == selectedId,
				order = i,
			}, gridFrame)
			tile.Activated:Connect(function()
				selectedId = itemId
				refresh()
			end)
		end
	end

	local percent = if total > 0 then math.floor(foundCount / total * 100) else 0
	window.title.Text = string.format("📖 สมุดสะสม  %d/%d (%d%%)", foundCount, total, percent)
	showDetail(found)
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

	local toggle = Theme.button("📖 สมุดสะสม", "gold", gui)
	toggle.Size = UDim2.fromOffset(150, 46)
	toggle.Position = UDim2.new(0, 316, 1, -58)
	Theme.goldBorder(toggle, 2).Color = Theme.redDeep

	window = Window.create(gui, "📖 สมุดสะสม")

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
end

return CollectionController
