--!strict
-- The sell window, opened by the server when the player uses a shop's prompt (OpenShop).
-- Shows every item in the cargo: ones this shop buys show their price, the rest are greyed out.
-- The player picks an item and a quantity, or sells everything the shop accepts.
-- The client only sends (shop, { itemId = count }); the server re-checks all of it and sets prices.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Buyers = require(Config:WaitForChild("Buyers"))
local CargoLogic = require(Shared:WaitForChild("Cargo"):WaitForChild("CargoLogic"))
local CollectionSets = require(Config:WaitForChild("CollectionSets"))
local DayNightConfig = require(Config:WaitForChild("DayNight"))
local Events = require(Config:WaitForChild("Events"))
local Items = require(Config:WaitForChild("Items"))
local Villagers = require(Config:WaitForChild("Villagers"))
local SetLogic = require(Shared:WaitForChild("Collection"):WaitForChild("SetLogic"))
local VillagerLogic = require(Shared:WaitForChild("Villagers"):WaitForChild("VillagerLogic"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local OpenShop = Remotes:WaitForChild("OpenShop") :: RemoteEvent
local SellItems = Remotes:WaitForChild("SellItems") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local ItemTile = require(UI:WaitForChild("ItemTile"))
local Theme = require(UI:WaitForChild("Theme"))
local Prices = require(UI:WaitForChild("Prices"))
local DayClock = require(UI:WaitForChild("DayClock"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

local FONT = Theme.font
local AUTO_CLOSE_DISTANCE = 30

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
local includeVehicle = false
local selectedId: string? = nil
local quantity = 1

-- What can be sold here: the bag, plus the vehicle cargo when it is parked near the shop.
local function decodeAttr(name: string): { [string]: number }
	local encoded = player:GetAttribute(name)
	return CargoLogic.decodeCounts(if type(encoded) == "string" then encoded else "")
end

local function counts(): { [string]: number }
	local bag = decodeAttr("BagItems")
	return if includeVehicle then CargoLogic.mergeCounts(bag, decodeAttr("CargoItems")) else bag
end

-- Price per item at this shop before bonuses, or nil if refused.
local function unitPrice(itemId: string): number?
	return if currentBuyerId then Prices.unit(currentBuyerId, itemId) else nil
end

-- What the server pays for `count` of an item before bonuses: it rounds the sale total, not each item.
local function saleTotal(itemId: string, count: number): number
	local exact = if currentBuyerId then Prices.exact(currentBuyerId, itemId) else nil
	return if exact then exact * count else 0
end

local SET_OF = SetLogic.setOfItem(SetLogic.all(CollectionSets, Events.list))

-- True if this item's collection-book set is done: the server pays it +10% (shown as 📖).
local function setBonus(itemId: string): boolean
	local setId = SET_OF[itemId]
	local done = player:GetAttribute("SetsDone")
	return setId ~= nil and type(done) == "string" and table.find(string.split(done, ","), setId) ~= nil
end

-- True at night at the night-market shops: the server pays +20% (shown as 🌙).
local function nightBonus(): boolean
	return currentBuyerId ~= nil
		and table.find(DayNightConfig.NIGHT_SHOPS, currentBuyerId) ~= nil
		and DayClock.isNight()
end

-- Friends with เจ๊หมวย (R3 S3): the antique and gold shops pay +2% per level (shown as 💛).
local function friendBonus(): number
	if not currentBuyerId or not table.find(Villagers.PERK_SHOPS, currentBuyerId) then
		return 0
	end
	local raw = player:GetAttribute("VillagerState")
	local ok, state = pcall(HttpService.JSONDecode, HttpService, if type(raw) == "string" then raw else "")
	local muay = ok and state and state.villagers and state.villagers.jeMuay
	return VillagerLogic.perk(Villagers, "jeMuay", if muay then muay.level else 0)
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
			sellAllTotal += saleTotal(itemId, count)
			sellAllCount += count
		end
		local book = (if price and setBonus(itemId) then "📖" else "")
			.. (if price and nightBonus() then "🌙" else "")
		local tile = ItemTile.create(Items.byId[itemId], {
			count = count,
			footer = if not price
				then "ไม่รับ"
				elseif currentBuyerId and Prices.isHot(currentBuyerId, itemId) then string.format(
					"🔥%s ฿%s +%d%%",
					book,
					NumberFormat.short(price),
					Prices.HOT_PERCENT
				)
				else book .. "฿" .. NumberFormat.short(price) .. "/ชิ้น",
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
		local friend = friendBonus()
		selectedLabel.Text = string.format(
			"%s %s%s%s%s",
			item.icon,
			item.name,
			if setBonus(selectedId)
				then string.format(" 📖+%d%%", math.floor(CollectionSets.BONUS * 100 + 0.5))
				else "",
			if nightBonus()
				then string.format(" 🌙 +%d%%", math.floor(DayNightConfig.NIGHT_SHOP_BONUS * 100 + 0.5))
				else "",
			if friend > 0 then string.format(" 💛 +%d%%", math.floor(friend * 100 + 0.5)) else ""
		)
		selectedLabel.TextColor3 = ItemTile.rarityColor(item.rarity)
		qtyLabel.Text = string.format("%d / %d", quantity, owned)
		sellButton.Text =
			string.format("ขาย ฿%s", NumberFormat.short(math.floor(saleTotal(selectedId, quantity))))
		Theme.paintButton(sellButton, "success")
	else
		selectedLabel.Text = "เลือกของที่จะขาย"
		selectedLabel.TextColor3 = Theme.muted
		qtyLabel.Text = "-"
		sellButton.Text = "ขาย"
		Theme.paintButton(sellButton, "disabled")
	end
	for _, b in { minusButton, plusButton, maxButton } do
		Theme.paintButton(b, if selectedId then "red" else "disabled")
	end

	sellAllButton.Text = if sellAllCount > 0
		then string.format(
			"ขายทุกอย่างที่ร้านรับ (%d ชิ้น ฿%s)",
			sellAllCount,
			NumberFormat.short(math.floor(sellAllTotal))
		)
		else "ร้านนี้ไม่รับของที่คุณมี"
	Theme.paintButton(sellAllButton, if sellAllCount > 0 then "gold" else "disabled")
end

local function close()
	window.frame.Visible = false
	currentShop = nil
	currentBuyerId = nil
	selectedId = nil
end

local function open(shop: BasePart, buyerId: string, withVehicle: boolean)
	local buyer = Buyers.byId[buyerId]
	if not buyer then
		return
	end
	currentShop = shop
	currentBuyerId = buyerId
	includeVehicle = withVehicle
	selectedId = nil
	quantity = 1
	window.title.Text = "🏪 "
		.. buyer.name
		.. (if withVehicle then "  (รวมของบนรถ)" else "  (เฉพาะกระสอบ)")
	Window.open(window)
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

	grid = Window.grid(window.body, UDim2.new(1, 0, 1, -120), UDim2.new())

	-- Bottom bar: selected item, quantity, sell buttons.
	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(1, 0, 0, 112)
	bar.Position = UDim2.new(0, 0, 1, -112)
	bar.Parent = window.body
	Theme.panel(bar, Theme.redDark)

	selectedLabel = Instance.new("TextLabel")
	selectedLabel.BackgroundTransparency = 1
	selectedLabel.Size = UDim2.new(0.3, -14, 0, 40)
	selectedLabel.Position = UDim2.fromOffset(10, 6)
	selectedLabel.Font = FONT
	selectedLabel.TextScaled = true
	selectedLabel.TextXAlignment = Enum.TextXAlignment.Left
	selectedLabel.Parent = bar

	minusButton = Theme.button("-", "disabled", bar)
	minusButton.Size = UDim2.fromOffset(48, 46)
	minusButton.Position = UDim2.new(0.3, 0, 0, 6)

	qtyLabel = Instance.new("TextLabel")
	qtyLabel.BackgroundTransparency = 1
	qtyLabel.Size = UDim2.fromOffset(72, 46)
	qtyLabel.Position = UDim2.new(0.3, 52, 0, 6)
	qtyLabel.Font = FONT
	qtyLabel.TextScaled = true
	qtyLabel.TextColor3 = Theme.white
	qtyLabel.Parent = bar

	plusButton = Theme.button("+", "disabled", bar)
	plusButton.Size = UDim2.fromOffset(48, 46)
	plusButton.Position = UDim2.new(0.3, 128, 0, 6)

	maxButton = Theme.button("ทั้งหมด", "disabled", bar)
	maxButton.Size = UDim2.fromOffset(70, 46)
	maxButton.Position = UDim2.new(0.3, 182, 0, 6)

	sellButton = Theme.button("ขาย", "disabled", bar)
	sellButton.Size = UDim2.new(0.7, -268, 0, 46)
	sellButton.Position = UDim2.new(0.3, 258, 0, 6)

	sellAllButton = Theme.button("ขายทุกอย่างที่ร้านรับ", "disabled", bar)
	sellAllButton.Size = UDim2.new(1, -20, 0, 46)
	sellAllButton.Position = UDim2.fromOffset(10, 58)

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
	OpenShop.OnClientEvent:Connect(function(shop: unknown, buyerId: unknown, withVehicle: unknown)
		if typeof(shop) == "Instance" and (shop :: Instance):IsA("BasePart") and type(buyerId) == "string" then
			open(shop :: BasePart, buyerId, withVehicle == true)
		end
	end)
	player:GetAttributeChangedSignal("CargoItems"):Connect(refresh)
	player:GetAttributeChangedSignal("BagItems"):Connect(refresh)
	Workspace:GetAttributeChangedSignal("GameDay"):Connect(refresh)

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
