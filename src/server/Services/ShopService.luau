--!strict
-- Selling at the scrap shop (any Part tagged "ScrapShop") and buying upgrades.
-- The client only says which ladder to climb ("Vehicle" or "Tool"); the server picks the next
-- tier and the price.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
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

local function onSell(player: Player, shop: BasePart)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local reach = SELL_RANGE + math.max(shop.Size.X, shop.Size.Z) / 2 + 2
	if not root or not root:IsA("BasePart") or (root.Position - shop.Position).Magnitude > reach then
		return
	end
	local count, earned = CargoService:SellAll(player)
	if count == 0 then
		Net.Notify:FireClient(
			player,
			"กระสอบว่างเปล่า ไปคุ้ยของมาก่อน"
		)
	else
		Net.Notify:FireClient(
			player,
			string.format("ขาย %d ชิ้น ได้ ฿%s", count, NumberFormat.short(earned))
		)
	end
end

local function registerShop(shop: Instance)
	if not shop:IsA("BasePart") or registered[shop] then
		return
	end
	registered[shop] = true
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SellPrompt"
	prompt.ActionText = "ขายของทั้งหมด"
	prompt.ObjectText = "ร้านรับซื้อของเก่า"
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
