--!strict
-- Selling at shops (Parts tagged "ScrapShop" with a BuyerId attribute, see Config/Buyers) and
-- buying upgrades. Each shop sells only what its buyer accepts.
-- The client only says which ladder to climb ("Vehicle" or "Tool"); the server picks the next
-- tier and the price.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buyers = require(Shared.Config.Buyers)
local NumberFormat = require(Shared.Economy.NumberFormat)
local Daily = require(Shared.Config.Daily)
local DailyLogic = require(Shared.Daily.DailyLogic)
local Items = require(Shared.Config.Items)
local Upgrades = require(Shared.Config.Upgrades)

local CargoService = require(script.Parent.CargoService)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local DailyService = require(script.Parent.DailyService)
local VehicleService = require(script.Parent.VehicleService)
local ZoneService = require(script.Parent.ZoneService)
local Analytics = require(script.Parent.Parent.Analytics)
local Clock = require(script.Parent.Parent.Clock)
local Net = require(script.Parent.Parent.Net)

local SHOP_TAG = "ScrapShop"
local SELL_RANGE = 12
local BUY_COOLDOWN = 0.3
local SELL_COOLDOWN = 0.3
local MAX_SELL_ENTRIES = 50 -- more distinct item ids than exist = a forged request
local MAX_SELL_COUNT = 1000
local VEHICLE_SELL_RANGE = 45 -- the vehicle must be parked this close to the shop to sell its cargo

local lastBuy: { [Player]: number } = {}
local lastSell: { [Player]: number } = {}
local registered: { [Instance]: boolean } = {}

local ShopService = {}

-- Shops without a valid BuyerId attribute act as the basic scrap shop.
local function buyerIdOf(shop: BasePart): string
	local id = shop:GetAttribute("BuyerId")
	if type(id) == "string" and Buyers.byId[id] then
		return id
	end
	return Buyers.DEFAULT_ID
end

local function inReach(player: Player, shop: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	-- A little extra range: the player may step back while choosing what to sell.
	local reach = SELL_RANGE + math.max(shop.Size.X, shop.Size.Z) / 2 + 6
	return root ~= nil
		and root:IsA("BasePart")
		and (root.Position - shop.Position).Magnitude <= reach
		and ZoneService:CanUseAt(player, shop.Position)
end

-- Whether the player's vehicle is parked near enough for its cargo to be sold here.
local function vehicleNear(player: Player, shop: BasePart): boolean
	return VehicleService:DistanceTo(player, shop.Position) <= VEHICLE_SELL_RANGE
end

-- Prompt at the shop: just open the sell window on that player's screen.
local function onOpenShop(player: Player, shop: BasePart)
	if not inReach(player, shop) then
		return
	end
	local data = DataService:Get(player)
	if not data then
		return
	end
	local includeVehicle = vehicleNear(player, shop)
	if #data.Bag == 0 and (not includeVehicle or #data.Cargo == 0) then
		local hint = if #data.Cargo > 0
			then " (ของบนรถ: ขับรถมาจอดใกล้ร้านก่อน)"
			else ""
		Net.Notify:FireClient(player, "ไม่มีของให้ขาย" .. hint)
		return
	end
	Net.OpenShop:FireClient(player, shop, buyerIdOf(shop), includeVehicle)
end

-- The client says which shop and how many of each item. Everything is re-checked here: the shop
-- must be a registered shop part, the player must be next to it, the buyer comes from the part
-- (never the client), and CargoLogic caps each count at what the player actually carries.
local function onSellItems(player: Player, shop: unknown, wanted: unknown)
	local now = os.clock()
	if now - (lastSell[player] or 0) < SELL_COOLDOWN then
		return
	end
	lastSell[player] = now

	if typeof(shop) ~= "Instance" or not registered[shop :: Instance] or not (shop :: Instance):IsA("BasePart") then
		return
	end
	local shopPart = shop :: BasePart
	if type(wanted) ~= "table" or not inReach(player, shopPart) then
		return
	end

	local clean: { [string]: number } = {}
	local entries = 0
	for itemId, count in wanted :: { [any]: any } do
		entries += 1
		if entries > MAX_SELL_ENTRIES then
			return
		end
		if type(itemId) == "string" and type(count) == "number" and count == count and count >= 1 then
			clean[itemId] = math.min(math.floor(count), MAX_SELL_COUNT)
		end
	end

	local buyerId = buyerIdOf(shopPart)
	local count, earned, kept = CargoService:SellSelected(player, buyerId, clean, vehicleNear(player, shopPart))
	if buyerId == "repairShop" then
		DailyService:Progress(player, "sellRepair", earned)
	elseif buyerId == "antiqueShop" then
		DailyService:Progress(player, "sellAntique", count)
	end
	if count == 0 then
		Net.Notify:FireClient(
			player,
			"ร้านนี้ไม่รับซื้อของที่เลือก"
		)
	else
		Net.Notify:FireClient(
			player,
			string.format(
				"ขาย %d ชิ้น ได้ ฿%s%s",
				count,
				NumberFormat.short(kept),
				if kept < earned then " (แบ่งแก๊งแล้ว)" else ""
			)
		)
	end
end

local function addSign(shop: BasePart, buyer: Buyers.Buyer)
	local sign = Instance.new("BillboardGui")
	sign.Name = "ShopSign"
	sign.Size = UDim2.fromOffset(260, 44)
	sign.StudsOffset = Vector3.new(0, shop.Size.Y / 2 + 3, 0)
	sign.AlwaysOnTop = true
	sign.MaxDistance = 600
	sign.Parent = shop

	-- Name only: what each shop buys is for players to discover (the inventory window tells them).
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 1)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.BuilderSansBold
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.TextStrokeTransparency = 0.3
	title.Text = buyer.name
	title.Parent = sign
end

-- Today's prices on the shop front (SurfaceGui), rebuilt when the game day changes.
local MAX_BOARD_LINES = 7

local function fillPriceBoard(shop: BasePart, buyerId: string)
	local gui = shop:FindFirstChild("PriceBoard")
	local list = gui and gui:FindFirstChild("List", true)
	if not list then
		return
	end
	for _, child in list:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local buyer = Buyers.byId[buyerId]
	local today = Clock.today()
	local rows = {}
	for itemId in buyer.prices do
		local item = Items.byId[itemId]
		local factor = if buyer.live
			then buyer.prices[itemId]
			else DailyLogic.buyerFactor(today, buyerId, buyer.prices, itemId, Items.isFixedPrice, Daily)
		if item and factor then
			table.insert(
				rows,
				{ item = item, price = math.floor(item.value * factor), factor = factor / buyer.prices[itemId] }
			)
		end
	end
	table.sort(rows, function(a, b)
		return a.price > b.price
	end)
	for i = 1, math.min(#rows, MAX_BOARD_LINES) do
		local row = rows[i]
		local hot = row.factor >= Daily.PRICE_HOT - 1e-6
		local line = Instance.new("TextLabel")
		line.Size = UDim2.new(1, 0, 0, 34)
		line.LayoutOrder = i
		line.BackgroundTransparency = 1
		line.Font = Enum.Font.BuilderSansBold
		line.TextScaled = true
		line.TextXAlignment = Enum.TextXAlignment.Left
		line.TextColor3 = if hot then Color3.fromRGB(255, 220, 90) else Color3.fromRGB(255, 250, 240)
		line.Text =
			string.format("%s%s  ฿%s", if hot then "🔥 " else "", row.item.name, NumberFormat.short(row.price))
		line.Parent = list
	end
end

local function addPriceBoard(shop: BasePart, buyerId: string)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "PriceBoard"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = shop
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(105, 14, 20)
	frame.Parent = gui
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -20, 0, 44)
	title.Position = UDim2.fromOffset(10, 6)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.BuilderSansBold
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(226, 179, 60)
	title.Text = "ราคาวันนี้"
	title.Parent = frame
	local list = Instance.new("Frame")
	list.Name = "List"
	list.Size = UDim2.new(1, -20, 1, -60)
	list.Position = UDim2.fromOffset(10, 54)
	list.BackgroundTransparency = 1
	list.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = list
	fillPriceBoard(shop, buyerId)
end

local function registerShop(shop: Instance)
	if not shop:IsA("BasePart") or registered[shop] then
		return
	end
	registered[shop] = true
	local buyer = Buyers.byId[buyerIdOf(shop)]
	addSign(shop, buyer)
	addPriceBoard(shop, buyer.id)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SellPrompt"
	prompt.ActionText = "ขายของ"
	prompt.ObjectText = buyer.name
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = SELL_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Parent = shop
	prompt.Triggered:Connect(function(player)
		onOpenShop(player, shop)
	end)
end

local function onBuyUpgrade(player: Player, kind: unknown)
	if kind ~= "Vehicle" and kind ~= "Tool" and kind ~= "Bag" then
		return
	end
	local now = os.clock()
	if now - (lastBuy[player] or 0) < BUY_COOLDOWN then
		return
	end
	lastBuy[player] = now

	local data = DataService:Get(player)
	if not data then
		return
	end

	local nextTier: { id: string, name: string, price: number }?
	if kind == "Vehicle" then
		nextTier = Upgrades.nextVehicle(data.Vehicle)
	elseif kind == "Tool" then
		nextTier = Upgrades.nextTool(data.Tool)
	else
		nextTier = Upgrades.nextBag(data.BagTier)
	end
	if not nextTier then
		Net.Notify:FireClient(player, "อัปเกรดสูงสุดแล้ว")
		return
	end
	if data.Cash < nextTier.price then
		Net.Notify:FireClient(
			player,
			string.format(
				"เงินไม่พอ ขาดอีก ฿%s",
				NumberFormat.short(nextTier.price - data.Cash)
			)
		)
		return
	end

	data.Cash -= nextTier.price
	Analytics.spent(player, nextTier.price, data.Cash, nextTier.id)
	if kind == "Vehicle" then
		data.Vehicle = nextTier.id
	elseif kind == "Tool" then
		data.Tool = nextTier.id
	else
		data.BagTier = nextTier.id
	end
	PlayerStateService:Refresh(player)
	if kind == "Vehicle" then
		VehicleService:Rebuild(player) -- swap the model out on the road
	end
	Net.Notify:FireClient(player, string.format("ได้ %s แล้ว!", nextTier.name), "Rare")
end

function ShopService:Start()
	Workspace:GetAttributeChangedSignal("GameDay"):Connect(function()
		for shop in registered do
			if shop:IsA("BasePart") then
				fillPriceBoard(shop, buyerIdOf(shop))
			end
		end
	end)
	for _, shop in CollectionService:GetTagged(SHOP_TAG) do
		registerShop(shop)
	end
	CollectionService:GetInstanceAddedSignal(SHOP_TAG):Connect(registerShop)
	CollectionService:GetInstanceRemovedSignal(SHOP_TAG):Connect(function(shop)
		registered[shop] = nil
	end)

	Net.BuyUpgrade.OnServerEvent:Connect(onBuyUpgrade)
	Net.SellItems.OnServerEvent:Connect(onSellItems)
	Players.PlayerRemoving:Connect(function(player)
		lastBuy[player] = nil
		lastSell[player] = nil
	end)
end

return ShopService
