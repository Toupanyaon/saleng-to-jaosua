--!strict
-- The "กระสอบ" window: what the player carries, how rare it is, roughly what it is worth, and which
-- shop buys it best. Reads the CargoItems attribute set by PlayerStateService. Display only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Buyers = require(Config:WaitForChild("Buyers"))
local CargoLogic = require(Shared:WaitForChild("Cargo"):WaitForChild("CargoLogic"))
local Items = require(Config:WaitForChild("Items"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))

local player = Players.LocalPlayer

local FONT = Enum.Font.BuilderSansBold
local FONT_LIGHT = Enum.Font.BuilderSans
local ROW_HEIGHT = 48

local InventoryController = {}

local panel: Frame
local header: TextLabel
local list: ScrollingFrame
local emptyLabel: TextLabel

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(props: { [string]: any }, parent: Instance): TextLabel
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

local function rarityColor(rarity: Items.Rarity): Color3
	local rgb = Items.RARITY_COLOR[rarity]
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function addRow(itemId: string, count: number, order: number)
	local item = Items.byId[itemId]
	if not item then
		return
	end
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, ROW_HEIGHT)
	row.BackgroundColor3 = Color3.fromRGB(35, 35, 42)
	row.LayoutOrder = order
	row.Parent = list
	corner(row, 8)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = row

	label({
		Size = UDim2.fromScale(0.62, 0.55),
		Text = string.format("%s  x%d", item.name, count),
		TextColor3 = rarityColor(item.rarity),
	}, row)
	label({
		Size = UDim2.fromScale(0.38, 0.55),
		Position = UDim2.fromScale(0.62, 0),
		Text = Items.RARITY_NAME[item.rarity],
		TextColor3 = rarityColor(item.rarity),
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = FONT_LIGHT,
	}, row)

	local buyerId, factor = Buyers.bestFor(itemId)
	local where = if buyerId and factor
		then string.format(
			"ขายที่ %s  ≈฿%s",
			Buyers.byId[buyerId].name,
			NumberFormat.short(math.floor(item.value * factor * count))
		)
		else "ยังไม่มีร้านรับซื้อ"
	label({
		Size = UDim2.fromScale(1, 0.4),
		Position = UDim2.fromScale(0, 0.56),
		Text = where,
		TextColor3 = Color3.fromRGB(200, 200, 200),
		Font = FONT_LIGHT,
	}, row)
end

local function refresh()
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	local encoded = player:GetAttribute("CargoItems")
	local counts = CargoLogic.decodeCounts(if type(encoded) == "string" then encoded else "")
	local ids = {}
	local total = 0
	for itemId, count in counts do
		if Items.byId[itemId] then
			table.insert(ids, itemId)
			total += count
		end
	end
	-- Rarest and most valuable first.
	table.sort(ids, function(a, b)
		local itemA, itemB = Items.byId[a], Items.byId[b]
		local rankA, rankB = Items.RARITY_ORDER[itemA.rarity], Items.RARITY_ORDER[itemB.rarity]
		if rankA ~= rankB then
			return rankA > rankB
		end
		return itemA.value > itemB.value
	end)
	for i, itemId in ids do
		addRow(itemId, counts[itemId], i)
	end

	local capacity = player:GetAttribute("CargoCapacity")
	header.Text = string.format(
		"ของในกระสอบ  %d/%d",
		total,
		if type(capacity) == "number" then capacity else 0
	)
	emptyLabel.Visible = #ids == 0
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
	toggle.Text = "กระสอบ"
	toggle.Parent = gui
	corner(toggle, 10)

	panel = Instance.new("Frame")
	panel.Size = UDim2.fromOffset(400, 380)
	panel.Position = UDim2.new(1, -412, 0.5, -190)
	panel.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
	panel.BackgroundTransparency = 0.1
	panel.Visible = false
	panel.Parent = gui
	corner(panel, 12)

	header = label({
		Size = UDim2.new(1, -60, 0, 36),
		Position = UDim2.fromOffset(12, 8),
	}, panel)

	local close = Instance.new("TextButton")
	close.Size = UDim2.fromOffset(36, 36)
	close.Position = UDim2.new(1, -44, 0, 8)
	close.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
	close.TextColor3 = Color3.fromRGB(255, 255, 255)
	close.Font = FONT
	close.TextScaled = true
	close.Text = "X"
	close.Parent = panel
	corner(close, 8)

	list = Instance.new("ScrollingFrame")
	list.Size = UDim2.new(1, -16, 1, -84)
	list.Position = UDim2.fromOffset(8, 50)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	emptyLabel = label({
		Size = UDim2.new(1, -24, 0, 30),
		Position = UDim2.fromOffset(12, 60),
		Text = "กระสอบว่างเปล่า ไปคุ้ยกองขยะกัน!",
		TextColor3 = Color3.fromRGB(180, 180, 180),
		TextXAlignment = Enum.TextXAlignment.Center,
	}, panel)

	label({
		Size = UDim2.new(1, -24, 0, 22),
		Position = UDim2.new(0, 12, 1, -30),
		Text = "ราคาโดยประมาณ ยังไม่รวมโบนัส",
		TextColor3 = Color3.fromRGB(150, 150, 150),
		Font = FONT_LIGHT,
	}, panel)

	toggle.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			refresh()
		end
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
end

function InventoryController:Start()
	refresh()
	player:GetAttributeChangedSignal("CargoItems"):Connect(refresh)
	player:GetAttributeChangedSignal("CargoCapacity"):Connect(refresh)
end

return InventoryController
