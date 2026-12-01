--!strict
-- The sell window, opened by the server when the player uses a shop's prompt (OpenShop).
-- Shows every item in the cargo: ones this shop buys show their price, the rest are greyed out.
-- The player picks an item and a quantity, or sells everything the shop accepts.
-- The client only sends (shop, { itemId = count }); the server re-checks all of it and sets prices.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Buyers = require(Config:WaitForChild("Buyers"))
local CargoLogic = require(Shared:WaitForChild("Cargo"):WaitForChild("CargoLogic"))
local Items = require(Config:WaitForChild("Items"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local OpenShop = Remotes:WaitForChild("OpenShop") :: RemoteEvent
local SellItems = Remotes:WaitForChild("SellItems") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local ItemTile = require(UI:WaitForChild("ItemTile"))
local Window = require(UI:WaitForChild("Window"))
local InventoryController = require(script.Parent:WaitForChild("InventoryController"))

local player = Players.LocalPlayer

local FONT = Enum.Font.BuilderSansBold
local AUTO_CLOSE_DISTANCE = 30
local GREEN = Color3.fromRGB(60, 170, 90)
local GREY = Color3.fromRGB(80, 80, 90)

local ShopController = {}

local window: Window.Window
local grid: ScrollingFrame
local selectedLabel: TextLabel
local qtyLabel: TextLabel
local minusButton: TextButton
local plusButton: TextButton
local maxButton: TextButton
local sellButton: TextButton
local sellAllButton: TextButton

local currentShop: BasePart? = nil
local currentBuyerId: string? = nil
local selectedId: string? = nil
local quantity = 1

local function counts(): { [string]: number }
	local encoded = player:GetAttribute("CargoItems")
	return CargoLogic.decodeCounts(if type(encoded) == "string" then encoded else "")
end

-- Price per item at this shop before bonuses, or nil if refused.
local function unitPrice(itemId: string): number?
	local factor = currentBuyerId and Buyers.factor(currentBuyerId, itemId)
	local item = Items.byId[itemId]
	if factor and item then
		return math.floor(item.value * factor)
	end
	return nil
end

local function button(text: string, color: Color3, parent: Instance): TextButton
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = color
	b.TextColor3 = Color3.fromRGB(255, 255, 255)
	b.Font = FONT
	b.TextScaled = true
	b.Text = text
	b.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = b
	return b
end

local function refresh()
	if not window.frame.Visible then
		return
	end
	local have = counts()
	if selectedId and (not have[selectedId] or not unitPrice(selectedId)) then
		selectedId = nil
	end

	Window.clearTiles(grid)
	local sellAllTotal, sellAllCount = 0, 0
	for i, itemId in ItemTile.sortedIds(have) do
		local price = unitPrice(itemId)
		local count = have[itemId]
		if price then
			sellAllTotal += price * count
			sellAllCount += count
		end
		local tile = ItemTile.create(Items.byId[itemId], {
			count = count,
			footer = if price then "฿" .. NumberFormat.short(price) .. "/ชิ้น" else "ไม่รับ",
			dimmed = price == nil,
			selected = itemId == selectedId,
			-- Items this shop buys come first.
			order = if price then i else 1000 + i,
		}, grid)
		if price then
			tile.Activated:Connect(function()
				if selectedId ~= itemId then
					selectedId = itemId
					quantity = count
				end
				refresh()
			end)
		end
	end

	-- Selection bar.
	if selectedId then
		local item = Items.byId[selectedId]
		local owned = have[selectedId]
		quantity = math.clamp(quantity, 1, owned)
		local price = unitPrice(selectedId) or 0
		selectedLabel.Text = string.format("%s %s", item.icon, item.name)
		selectedLabel.TextColor3 = ItemTile.rarityColor(item.rarity)
		qtyLabel.Text = string.format("%d / %d", quantity, owned)
		sellButton.Text = string.format("ขาย ฿%s", NumberFormat.short(price * quantity))
		sellButton.BackgroundColor3 = GREEN
	else
		selectedLabel.Text = "เลือกของที่จะขาย"
		selectedLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
		qtyLabel.Text = "-"
		sellButton.Text = "ขาย"
		sellButton.BackgroundColor3 = GREY
	end
	for _, b in { minusButton, plusButton, maxButton } do
		b.BackgroundColor3 = if selectedId then Color3.fromRGB(70, 70, 85) else GREY
	end

	sellAllButton.Text = if sellAllCount > 0
		then string.format(
			"ขายทุกอย่างที่ร้านรับ (%d ชิ้น ฿%s)",
			sellAllCount,
			NumberFormat.short(sellAllTotal)
		)
		else "ร้านนี้ไม่รับของที่คุณมี"
	sellAllButton.BackgroundColor3 = if sellAllCount > 0 then Color3.fromRGB(230, 140, 40) else GREY
end

local function close()
	window.frame.Visible = false
	currentShop = nil
	currentBuyerId = nil
	selectedId = nil
end

local function open(shop: BasePart, buyerId: string)
	local buyer = Buyers.byId[buyerId]
	if not buyer then
		return
	end
	InventoryController.Close()
	currentShop = shop
	currentBuyerId = buyerId
	selectedId = nil
	quantity = 1
	window.title.Text = "🏪 " .. buyer.name
	window.frame.Visible = true
	refresh()
end

local function sell(wanted: { [string]: number })
	if currentShop and next(wanted) then
		SellItems:FireServer(currentShop, wanted)
	end
end

function ShopController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Shop"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	window = Window.create(gui, "🏪 ร้าน")
	window.close.Activated:Connect(close)

	grid = Window.grid(window.body, UDim2.new(1, 0, 1, -104), UDim2.new())

	-- Bottom bar: selected item, quantity, sell buttons.
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = Color3.fromRGB(30, 30, 37)
	bar.Size = UDim2.new(1, 0, 0, 96)
	bar.Position = UDim2.new(0, 0, 1, -96)
	bar.Parent = window.body
	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(0, 10)
	barCorner.Parent = bar

	selectedLabel = Instance.new("TextLabel")
	selectedLabel.BackgroundTransparency = 1
	selectedLabel.Size = UDim2.new(0.34, -10, 0, 40)
	selectedLabel.Position = UDim2.fromOffset(10, 6)
	selectedLabel.Font = FONT
	selectedLabel.TextScaled = true
	selectedLabel.TextXAlignment = Enum.TextXAlignment.Left
	selectedLabel.Parent = bar

	minusButton = button("-", GREY, bar)
	minusButton.Size = UDim2.fromOffset(40, 40)
	minusButton.Position = UDim2.new(0.34, 0, 0, 6)

	qtyLabel = Instance.new("TextLabel")
	qtyLabel.BackgroundTransparency = 1
	qtyLabel.Size = UDim2.fromOffset(80, 40)
	qtyLabel.Position = UDim2.new(0.34, 44, 0, 6)
	qtyLabel.Font = FONT
	qtyLabel.TextScaled = true
	qtyLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	qtyLabel.Parent = bar

	plusButton = button("+", GREY, bar)
	plusButton.Size = UDim2.fromOffset(40, 40)
	plusButton.Position = UDim2.new(0.34, 128, 0, 6)

	maxButton = button("ทั้งหมด", GREY, bar)
	maxButton.Size = UDim2.fromOffset(70, 40)
	maxButton.Position = UDim2.new(0.34, 172, 0, 6)

	sellButton = button("ขาย", GREY, bar)
	sellButton.Size = UDim2.new(0.66, -262, 0, 40)
	sellButton.Position = UDim2.new(0.34, 252, 0, 6)

	sellAllButton = button("ขายทุกอย่างที่ร้านรับ", GREY, bar)
	sellAllButton.Size = UDim2.new(1, -20, 0, 36)
	sellAllButton.Position = UDim2.fromOffset(10, 52)

	minusButton.Activated:Connect(function()
		if selectedId then
			quantity -= 1
			refresh()
		end
	end)
	plusButton.Activated:Connect(function()
		if selectedId then
			quantity += 1
			refresh()
		end
	end)
	maxButton.Activated:Connect(function()
		if selectedId then
			quantity = counts()[selectedId] or 1
			refresh()
		end
	end)
	sellButton.Activated:Connect(function()
		if selectedId then
			sell({ [selectedId] = quantity })
		end
	end)
	sellAllButton.Activated:Connect(function()
		local wanted: { [string]: number } = {}
		for itemId, count in counts() do
			if unitPrice(itemId) then
				wanted[itemId] = count
			end
		end
		sell(wanted)
	end)
end

function ShopController:Start()
	OpenShop.OnClientEvent:Connect(function(shop: unknown, buyerId: unknown)
		if typeof(shop) == "Instance" and (shop :: Instance):IsA("BasePart") and type(buyerId) == "string" then
			open(shop :: BasePart, buyerId)
		end
	end)
	player:GetAttributeChangedSignal("CargoItems"):Connect(refresh)

	-- Walking away (or the shop disappearing) closes the window.
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.3 or not window.frame.Visible then
			return
		end
		elapsed = 0
		local shop = currentShop
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if
			not shop
			or not shop.Parent
			or not root
			or not root:IsA("BasePart")
			or (root.Position - shop.Position).Magnitude > AUTO_CLOSE_DISTANCE
		then
			close()
		end
	end)
end

return ShopController
