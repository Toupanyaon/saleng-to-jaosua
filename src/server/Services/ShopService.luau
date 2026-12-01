--!strict
-- Selling at shops (Parts tagged "ScrapShop" with a BuyerId attribute, see Config/Buyers) and
-- buying upgrades. Each shop sells only what its buyer accepts.
-- The client only says which ladder to climb ("Vehicle" or "Tool"); the server picks the next
-- tier and the price.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buyers = require(Shared.Config.Buyers)
local NumberFormat = require(Shared.Economy.NumberFormat)
local Upgrades = require(Shared.Config.Upgrades)

local CargoService = require(script.Parent.CargoService)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local Net = require(script.Parent.Parent.Net)

local SHOP_TAG = "ScrapShop"
local SELL_RANGE = 12
local BUY_COOLDOWN = 0.3

local lastBuy: { [Player]: number } = {}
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

local function onSell(player: Player, shop: BasePart)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local reach = SELL_RANGE + math.max(shop.Size.X, shop.Size.Z) / 2 + 2
	if not root or not root:IsA("BasePart") or (root.Position - shop.Position).Magnitude > reach then
		return
	end
	local data = DataService:Get(player)
	if not data then
		return
	end
	if #data.Cargo == 0 then
		Net.Notify:FireClient(
			player,
			"กระสอบว่างเปล่า ไปคุ้ยของมาก่อน"
		)
		return
	end

	-- The buyer comes from the shop part on the server, never from the client.
	local count, earned, refused = CargoService:SellTo(player, buyerIdOf(shop))
	if count == 0 then
		Net.Notify:FireClient(
			player,
			"ร้านนี้ไม่รับซื้อของที่คุณมี ลองดูในหน้าต่างกระสอบว่าขายที่ไหน"
		)
	elseif refused > 0 then
		Net.Notify:FireClient(
			player,
			string.format(
				"ขาย %d ชิ้น ได้ ฿%s (ร้านนี้ไม่รับอีก %d ชิ้น)",
				count,
				NumberFormat.short(earned),
				refused
			)
		)
	else
		Net.Notify:FireClient(
			player,
			string.format("ขาย %d ชิ้น ได้ ฿%s", count, NumberFormat.short(earned))
		)
	end
end

local function addSign(shop: BasePart, buyer: Buyers.Buyer)
	local sign = Instance.new("BillboardGui")
	sign.Name = "ShopSign"
	sign.Size = UDim2.fromOffset(260, 70)
	sign.StudsOffset = Vector3.new(0, shop.Size.Y / 2 + 4, 0)
	sign.AlwaysOnTop = true
	sign.MaxDistance = 600
	sign.Parent = shop

	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 0.6)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.BuilderSansBold
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.TextStrokeTransparency = 0.3
	title.Text = buyer.name
	title.Parent = sign

	local tagline = Instance.new("TextLabel")
	tagline.Size = UDim2.fromScale(1, 0.4)
	tagline.Position = UDim2.fromScale(0, 0.6)
	tagline.BackgroundTransparency = 1
	tagline.Font = Enum.Font.BuilderSans
	tagline.TextScaled = true
	tagline.TextColor3 = Color3.fromRGB(255, 220, 120)
	tagline.TextStrokeTransparency = 0.4
	tagline.Text = buyer.tagline
	tagline.Parent = sign
end

local function registerShop(shop: Instance)
	if not shop:IsA("BasePart") or registered[shop] then
		return
	end
	registered[shop] = true
	local buyer = Buyers.byId[buyerIdOf(shop)]
	addSign(shop, buyer)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SellPrompt"
	prompt.ActionText = "ขายของ"
	prompt.ObjectText = buyer.name
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = SELL_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Parent = shop
	prompt.Triggered:Connect(function(player)
		onSell(player, shop)
	end)
end

local function onBuyUpgrade(player: Player, kind: unknown)
	if kind ~= "Vehicle" and kind ~= "Tool" then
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

	local nextTier = if kind == "Vehicle" then Upgrades.nextVehicle(data.Vehicle) else Upgrades.nextTool(data.Tool)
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
	if kind == "Vehicle" then
		data.Vehicle = nextTier.id
	else
		data.Tool = nextTier.id
	end
	PlayerStateService:Refresh(player)
	Net.Notify:FireClient(player, string.format("ได้ %s แล้ว!", nextTier.name), "Rare")
end

function ShopService:Start()
	for _, shop in CollectionService:GetTagged(SHOP_TAG) do
		registerShop(shop)
	end
	CollectionService:GetInstanceAddedSignal(SHOP_TAG):Connect(registerShop)
	CollectionService:GetInstanceRemovedSignal(SHOP_TAG):Connect(function(shop)
		registered[shop] = nil
	end)

	Net.BuyUpgrade.OnServerEvent:Connect(onBuyUpgrade)
	Players.PlayerRemoving:Connect(function(player)
		lastBuy[player] = nil
	end)
end

return ShopService
