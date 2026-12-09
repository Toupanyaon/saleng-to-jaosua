--!strict
-- The "กระสอบ" window, centered on screen: a grid of item tiles and, for the selected item, its
-- details and every shop that buys it. Shows the bag (carried) and the vehicle cargo together.
-- Reads the BagItems / CargoItems attributes. Display only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Buyers = require(Config:WaitForChild("Buyers"))
local CargoLogic = require(Shared:WaitForChild("Cargo"):WaitForChild("CargoLogic"))
local Items = require(Config:WaitForChild("Items"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))

local OpenFreeSafe = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("OpenFreeSafe") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local ItemTile = require(UI:WaitForChild("ItemTile"))
local Theme = require(UI:WaitForChild("Theme"))
local Prices = require(UI:WaitForChild("Prices"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

local FONT = Theme.font

local InventoryController = {}

local window: Window.Window
local grid: ScrollingFrame
local detail: ScrollingFrame
local emptyLabel: TextLabel
local safeButton: TextButton
local selectedId: string? = nil

local function decodeAttr(name: string): { [string]: number }
	local encoded = player:GetAttribute(name)
	return CargoLogic.decodeCounts(if type(encoded) == "string" then encoded else "")
end

local function numberAttr(name: string): number
	local value = player:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function text(props: { [string]: any }, parent: Instance): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = Theme.white
	l.TextXAlignment = Enum.TextXAlignment.Left
	for key, value in props do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

local function showDetail(itemId: string?, inBag: number, onVehicle: number)
	Window.clearContent(detail)
	local item = itemId and Items.byId[itemId]
	if not item then
		Window.line(
			detail,
			"แตะที่ของเพื่อดูรายละเอียด",
			{ color = Theme.muted }
		)
		return
	end

	local color = ItemTile.rarityColor(item.rarity)
	ItemTile.icon(item, Window.iconLine(detail, 72), UDim2.fromScale(1, 1), UDim2.new())
	Window.line(detail, item.name, { color = color, size = 22 })
	Window.line(
		detail,
		string.format("%s  ·  🎒 %d  🛻 %d", Items.RARITY_NAME[item.rarity], inBag, onVehicle),
		{ color = color, size = 16, bold = false }
	)
	Window.line(
		detail,
		"ร้านที่รับซื้อ (ราคาวันนี้ต่อชิ้น)",
		{ color = Theme.gold, size = 17 }
	)

	local bestId = Prices.best(item.id)
	local anyBuyer = false
	for _, buyerId in Buyers.order do
		local price = Prices.unit(buyerId, item.id)
		if price then
			anyBuyer = true
			local isBest = buyerId == bestId
			Window.line(
				detail,
				string.format(
					"%s %s  ฿%s%s",
					if isBest then "⭐" else "•",
					Buyers.byId[buyerId].name,
					NumberFormat.short(price),
					if Prices.isHot(buyerId, item.id) then "  🔥" else ""
				),
				{
					color = if isBest then Theme.goldLight else Theme.white,
					size = 16,
					bold = isBest,
					align = Enum.TextXAlignment.Left,
				}
			)
		end
	end
	if not anyBuyer then
		Window.line(
			detail,
			"ยังไม่มีร้านรับซื้อ",
			{ color = Theme.danger, size = 16 }
		)
	end
end
local function refresh()
	if not window.frame.Visible then
		return
	end
	local bag = decodeAttr("BagItems")
	local vehicle = decodeAttr("CargoItems")
	local counts = CargoLogic.mergeCounts(bag, vehicle)
	local ids = ItemTile.sortedIds(counts)
	if selectedId and not counts[selectedId] then
		selectedId = nil
	end

	Window.clearTiles(grid)
	for i, itemId in ids do
		local tile = ItemTile.create(Items.byId[itemId], {
			count = counts[itemId],
			footer = string.format("🎒%d  🛻%d", bag[itemId] or 0, vehicle[itemId] or 0),
			selected = itemId == selectedId,
			order = i,
		}, grid)
		tile.Activated:Connect(function()
			selectedId = itemId
			refresh()
		end)
	end

	window.title.Text = string.format(
		"🎒 กระสอบ %d/%d   🛻 บนรถ %d/%d",
		numberAttr("BagCount"),
		numberAttr("BagCapacity"),
		numberAttr("CargoCount"),
		numberAttr("CargoCapacity")
	)
	emptyLabel.Visible = #ids == 0
	showDetail(
		selectedId,
		if selectedId then bag[selectedId] or 0 else 0,
		if selectedId then vehicle[selectedId] or 0 else 0
	)
end

function InventoryController.Open()
	Window.open(window)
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
	toggle.Font = FONT
	toggle.TextScaled = true
	toggle.Text = "🎒 กระสอบ"
	toggle.Parent = gui
	local toggleCorner = Instance.new("UICorner")
	toggleCorner.CornerRadius = UDim.new(0, 10)
	toggleCorner.Parent = toggle
	Theme.paintButton(toggle, "gold")
	Theme.goldBorder(toggle, 2).Color = Theme.redDeep

	window = Window.create(gui, "🎒 กระสอบ")
	grid = Window.grid(window.body, UDim2.fromScale(0.62, 1), UDim2.new())

	-- Window.sidePanel returns an inner frame that showDetail can clear without losing the styling.
	detail = Window.sidePanel(window.body, UDim2.fromScale(0.36, 1), UDim2.fromScale(0.64, 0))

	emptyLabel = text({
		Size = UDim2.new(0.62, 0, 0, 30),
		Position = UDim2.fromOffset(0, 20),
		Text = "กระสอบว่างเปล่า ไปคุ้ยกองขยะกัน!",
		TextColor3 = Theme.muted,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, window.body)

	-- Free old-safe openings (7-day login reward) are used from here.
	safeButton = Theme.button("", "gold", window.title.Parent :: Instance)
	safeButton.Size = UDim2.fromOffset(170, 40)
	safeButton.Position = UDim2.new(1, -230, 0, 7)
	safeButton.Visible = false
	safeButton.Activated:Connect(function()
		OpenFreeSafe:FireServer()
	end)

	toggle.Activated:Connect(function()
		if window.frame.Visible then
			InventoryController.Close()
		else
			InventoryController.Open()
		end
	end)
end

local function refreshSafeButton()
	local count = player:GetAttribute("FreeSafes")
	local has = type(count) == "number" and count > 0
	safeButton.Visible = has
	safeButton.Text = if has then string.format("🔐 ตู้เซฟฟรี x%d", count :: number) else ""
	window.title.Size = UDim2.new(1, if has then -250 else -80, 0, 38)
end

function InventoryController:Start()
	for _, name in { "BagItems", "CargoItems", "BagCapacity", "CargoCapacity" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	Workspace:GetAttributeChangedSignal("GameDay"):Connect(refresh)
	refreshSafeButton()
	player:GetAttributeChangedSignal("FreeSafes"):Connect(refreshSafeButton)
end

return InventoryController
