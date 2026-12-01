--!strict
-- The "กระสอบ" window, centered on screen: a grid of item tiles and, for the selected item, its
-- details and every shop that buys it. Reads the CargoItems attribute. Display only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Buyers = require(Config:WaitForChild("Buyers"))
local CargoLogic = require(Shared:WaitForChild("Cargo"):WaitForChild("CargoLogic"))
local Items = require(Config:WaitForChild("Items"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))

local UI = script.Parent.Parent:WaitForChild("UI")
local ItemTile = require(UI:WaitForChild("ItemTile"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

local FONT = Enum.Font.BuilderSansBold
local FONT_LIGHT = Enum.Font.BuilderSans

local InventoryController = {}

local window: Window.Window
local grid: ScrollingFrame
local detail: Frame
local emptyLabel: TextLabel
local selectedId: string? = nil

local function currentCounts(): { [string]: number }
	local encoded = player:GetAttribute("CargoItems")
	return CargoLogic.decodeCounts(if type(encoded) == "string" then encoded else "")
end

local function text(props: { [string]: any }, parent: Instance): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = Color3.fromRGB(255, 255, 255)
	l.TextXAlignment = Enum.TextXAlignment.Left
	for key, value in props do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

local function showDetail(itemId: string?, count: number)
	detail:ClearAllChildren()
	local item = itemId and Items.byId[itemId]
	if not item then
		text({
			Size = UDim2.new(1, 0, 0, 50),
			Position = UDim2.fromOffset(0, 10),
			Text = "แตะที่ของเพื่อดูรายละเอียด",
			TextColor3 = Color3.fromRGB(170, 170, 170),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
		}, detail)
		return
	end

	local color = ItemTile.rarityColor(item.rarity)
	ItemTile.icon(item, detail, UDim2.fromOffset(90, 90), UDim2.new(0.5, -45, 0, 0))
	text({
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 96),
		Text = item.name,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, detail)
	text({
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 126),
		Text = string.format("%s  ·  มี %d ชิ้น", Items.RARITY_NAME[item.rarity], count),
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Center,
		Font = FONT_LIGHT,
	}, detail)
	text({
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 160),
		Text = "ร้านที่รับซื้อ (ราคาต่อชิ้น)",
		TextColor3 = Color3.fromRGB(200, 200, 200),
	}, detail)

	local bestId = Buyers.bestFor(item.id)
	local y = 186
	for _, buyerId in Buyers.order do
		local factor = Buyers.factor(buyerId, item.id)
		if factor then
			local isBest = buyerId == bestId
			text({
				Size = UDim2.new(1, 0, 0, 22),
				Position = UDim2.fromOffset(0, y),
				Text = string.format(
					"%s %s  ฿%s",
					if isBest then "⭐" else "•",
					Buyers.byId[buyerId].name,
					NumberFormat.short(math.floor(item.value * factor))
				),
				TextColor3 = if isBest then Color3.fromRGB(255, 220, 100) else Color3.fromRGB(230, 230, 230),
				Font = if isBest then FONT else FONT_LIGHT,
			}, detail)
			y += 26
		end
	end
	if y == 186 then
		text({
			Size = UDim2.new(1, 0, 0, 22),
			Position = UDim2.fromOffset(0, y),
			Text = "ยังไม่มีร้านรับซื้อ",
			TextColor3 = Color3.fromRGB(255, 110, 110),
		}, detail)
	end
end

local function refresh()
	if not window.frame.Visible then
		return
	end
	local counts = currentCounts()
	local ids = ItemTile.sortedIds(counts)
	local total = 0
	for _, itemId in ids do
		total += counts[itemId]
	end
	if selectedId and not counts[selectedId] then
		selectedId = nil
	end

	Window.clearTiles(grid)
	for i, itemId in ids do
		local tile = ItemTile.create(Items.byId[itemId], {
			count = counts[itemId],
			selected = itemId == selectedId,
			order = i,
		}, grid)
		tile.Activated:Connect(function()
			selectedId = itemId
			refresh()
		end)
	end

	local capacity = player:GetAttribute("CargoCapacity")
	window.title.Text =
		string.format("🎒 กระสอบ  %d/%d", total, if type(capacity) == "number" then capacity else 0)
	emptyLabel.Visible = #ids == 0
	showDetail(selectedId, if selectedId then counts[selectedId] else 0)
end

function InventoryController.Open()
	window.frame.Visible = true
	refresh()
end

function InventoryController.Close()
	window.frame.Visible = false
end

function InventoryController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Inventory"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local toggle = Instance.new("TextButton")
	toggle.Size = UDim2.fromOffset(140, 46)
	toggle.Position = UDim2.new(0, 164, 1, -58)
	toggle.BackgroundColor3 = Color3.fromRGB(70, 110, 200)
	toggle.TextColor3 = Color3.fromRGB(255, 255, 255)
	toggle.Font = FONT
	toggle.TextScaled = true
	toggle.Text = "🎒 กระสอบ"
	toggle.Parent = gui
	local toggleCorner = Instance.new("UICorner")
	toggleCorner.CornerRadius = UDim.new(0, 10)
	toggleCorner.Parent = toggle

	window = Window.create(gui, "🎒 กระสอบ")
	grid = Window.grid(window.body, UDim2.fromScale(0.62, 1), UDim2.new())

	local detailPanel = Instance.new("Frame")
	detailPanel.BackgroundColor3 = Color3.fromRGB(30, 30, 37)
	detailPanel.Size = UDim2.fromScale(0.36, 1)
	detailPanel.Position = UDim2.fromScale(0.64, 0)
	detailPanel.Parent = window.body
	local detailCorner = Instance.new("UICorner")
	detailCorner.CornerRadius = UDim.new(0, 10)
	detailCorner.Parent = detailPanel

	-- showDetail clears this inner frame, so the panel keeps its corner.
	detail = Instance.new("Frame")
	detail.BackgroundTransparency = 1
	detail.Size = UDim2.new(1, -20, 1, -20)
	detail.Position = UDim2.fromOffset(10, 10)
	detail.Parent = detailPanel

	emptyLabel = text({
		Size = UDim2.new(0.62, 0, 0, 30),
		Position = UDim2.fromOffset(0, 20),
		Text = "กระสอบว่างเปล่า ไปคุ้ยกองขยะกัน!",
		TextColor3 = Color3.fromRGB(180, 180, 180),
		TextXAlignment = Enum.TextXAlignment.Center,
	}, window.body)

	toggle.Activated:Connect(function()
		if window.frame.Visible then
			InventoryController.Close()
		else
			InventoryController.Open()
		end
	end)
end

function InventoryController:Start()
	player:GetAttributeChangedSignal("CargoItems"):Connect(refresh)
	player:GetAttributeChangedSignal("CargoCapacity"):Connect(refresh)
end

return InventoryController
