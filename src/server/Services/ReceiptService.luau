--!strict
-- Everything bought with Robux. The client only says which thing it wants (BuyRobux); the server
-- opens Roblox's own purchase window, and grants Developer Products when Roblox sends the receipt.
-- This is the only script that may set MarketplaceService.ProcessReceipt.
--
-- Roblox can send the same receipt many times. Each PurchaseId is granted once (Data.PurchaseIds)
-- and only confirmed after that is safely saved.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = require(Shared.Config.Cosmetics)
local DevProducts = require(Shared.Config.DevProducts)
local GamePasses = require(Shared.Config.GamePasses)
local Items = require(Shared.Config.Items)
local ShopLogic = require(Shared.Shop.ShopLogic)
local WeightedTable = require(Shared.Loot.WeightedTable)

local Analytics = require(script.Parent.Parent.Analytics)
local BonusService = require(script.Parent.BonusService)
local CargoService = require(script.Parent.CargoService)
local CosmeticService = require(script.Parent.CosmeticService)
local DataService = require(script.Parent.DataService)
local Net = require(script.Parent.Parent.Net)
local PlayerStateService = require(script.Parent.PlayerStateService)

local BUY_COOLDOWN = 0.5
local MAX_PURCHASE_IDS = 100
local SAVE_RETRY_SECONDS = 10
local POLICY_RETRY_SECONDS = 15

type Data = DataService.PlayerData
type Handler = {
	can: ((Player, Data) -> boolean)?, -- nil = always
	locked: string?, -- what to tell the player when `can` says no
	-- Changes player data. Must not yield. Returns what to show once it is done.
	grant: (Player, Data) -> (() -> ())?,
}

local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

local ReceiptService = {}

local lastBuy: { [Player]: number } = {}
-- Whether Roblox's rules stop this player buying random items. nil = not known yet.
local restricted: { [Player]: boolean } = {}

local function mayBuyRandom(player: Player): boolean
	return restricted[player] == false
end

local function thank(player: Player, name: string)
	Net.Notify:FireClient(
		player,
		"🛒 ได้ " .. name .. " แล้ว ขอบคุณครับ!",
		"Legendary"
	)
end

local handlers: { [string]: Handler } = {
	luckPotion = {
		can = mayBuyRandom,
		grant = function(player, data)
			data.Potions.luck += DevProducts.POTION_SECONDS
			return function()
				thank(player, DevProducts.products.luckPotion.name)
			end
		end,
	},
	cashPotion = {
		grant = function(player, data)
			data.Potions.cash += DevProducts.POTION_SECONDS
			return function()
				thank(player, DevProducts.products.cashPotion.name)
			end
		end,
	},
	workerCoffee = {
		-- Useless without a worker. Workers are never lost, so a paid receipt can't get stuck here.
		can = function(_, data)
			return data.House.Workers > 0
		end,
		locked = "🥤 ต้องจ้างลูกน้องก่อน",
		grant = function(player, data)
			data.Potions.workerCoffee += DevProducts.COFFEE_SECONDS
			return function()
				thank(player, DevProducts.products.workerCoffee.name)
			end
		end,
	},
	serverBoost = {
		can = mayBuyRandom,
		grant = function(player)
			BonusService:AddServerBoost(DevProducts.SERVER_BOOST_SECONDS)
			return function()
				Net.Notify:FireAllClients(
					string.format(
						"🎉 %s เลี้ยงโชคทั้งเซิร์ฟ!",
						player.DisplayName
					),
					"Legendary"
				)
			end
		end,
	},
	premiumSafe = {
		can = mayBuyRandom,
		grant = function(player, data)
			-- Luck plays no part in what comes out.
			local won = WeightedTable.pick(ShopLogic.available(DevProducts.PREMIUM_SAFE, data.Cosmetics), rand)
			local paint = Cosmetics.byId[won.id]
			if paint then
				data.Cosmetics[paint.id] = true
				data.SpecialPaint = paint.id
				return function()
					CosmeticService:Apply(player)
					Net.Notify:FireAllClients(
						string.format('📢 %s ได้สีรถ "%s"!', player.DisplayName, paint.name),
						"Legendary"
					)
				end
			end
			-- Paid for, so it always goes in, even into a full bag.
			table.insert(data.Bag, won.id)
			return function()
				CargoService:MarkFound(player, won.id)
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				local position = if root and root:IsA("BasePart") then root.Position else Vector3.zero
				Net.LootFound:FireClient(player, Items.SAFE_ID, won.id, position)
				if Items.byId[won.id].rarity == "Legendary" then
					Net.Notify:FireAllClients(
						string.format("📢 %s เจอ %s!", player.DisplayName, Items.byId[won.id].name),
						"Legendary"
					)
				end
			end
		end,
	},
}

for id, cosmetic in Cosmetics.byId do
	if cosmetic.buyable then
		handlers[id] = {
			can = function(_, data)
				return data.Empire.Level >= (cosmetic.minEmpireLevel or 0)
			end,
			grant = function(player, data)
				data.Cosmetics[id] = true
				CosmeticService:Wear(data, cosmetic)
				return function()
					CosmeticService:Apply(player)
					thank(player, cosmetic.name)
				end
			end,
		}
	end
end

-- Robux product id -> handler key
local keyOf: { [number]: string } = {}
for key, product in DevProducts.products do
	if product.id ~= 0 then
		keyOf[product.id] = key
	end
end
for id, cosmetic in Cosmetics.byId do
	local productId = cosmetic.productId
	if cosmetic.buyable and productId and productId ~= 0 then
		keyOf[productId] = id
	end
end

local function grant(player: Player, data: Data, key: string): boolean
	local handler = handlers[key]
	if handler.can and not handler.can(player, data) then
		return false
	end
	local after = handler.grant(player, data)
	PlayerStateService:Refresh(player)
	if after then
		task.spawn(after)
	end
	return true
end

type Receipt = { PlayerId: number, ProductId: number, PurchaseId: string, CurrencySpent: number? }

local function processReceipt(receipt: Receipt): Enum.ProductPurchaseDecision
	local notYet = Enum.ProductPurchaseDecision.NotProcessedYet
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local data = if player then DataService:Get(player) else nil
	if not player or not data then
		return notYet
	end
	local key = keyOf[receipt.ProductId]
	if not key then
		warn("[ReceiptService] No product in config with id", receipt.ProductId)
		return notYet
	end

	if not table.find(data.PurchaseIds, receipt.PurchaseId) then
		-- A receipt left over from last time can arrive before Roblox says what this player may buy.
		local deadline = os.clock() + POLICY_RETRY_SECONDS
		while restricted[player] == nil and os.clock() < deadline and player.Parent == Players do
			task.wait(0.5)
		end
		if DataService:Get(player) ~= data or table.find(data.PurchaseIds, receipt.PurchaseId) then
			return notYet -- left, or the same receipt was handled while waiting
		end
		local ok, granted = pcall(grant, player, data, key)
		if not ok then
			warn("[ReceiptService] Granting", key, "failed:", granted)
			return notYet
		elseif not granted then
			return notYet
		end
		ShopLogic.rememberPurchase(data.PurchaseIds, receipt.PurchaseId, MAX_PURCHASE_IDS)
		Analytics.custom(player, "RobuxPurchase_" .. key, receipt.CurrencySpent)
	end

	-- Tell Roblox it is done only once the purchase is in the saved data.
	local profile = DataService:GetProfile(player)
	while profile and profile:IsActive() do
		if table.find(profile.LastSavedData.PurchaseIds, receipt.PurchaseId) then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		profile:Save()
		local deadline = os.clock() + SAVE_RETRY_SECONDS
		while os.clock() < deadline and profile:IsActive() do
			task.wait(0.5)
			if table.find(profile.LastSavedData.PurchaseIds, receipt.PurchaseId) then
				break
			end
		end
	end
	return notYet
end

-- In Studio, things without an id yet are given for free so they can be tried out.
local function studioGive(player: Player, data: Data, key: string)
	if GamePasses[key] then
		BonusService:GivePass(player, key)
		thank(player, GamePasses[key].name .. " (ทดสอบ)")
	else
		grant(player, data, key)
	end
end

local function onBuy(player: Player, key: unknown)
	if type(key) ~= "string" or #key > 40 then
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

	local pass = GamePasses[key]
	local handler = handlers[key]
	if not pass and not handler then
		return
	end
	if pass and BonusService:Owns(player, key) then
		return
	end
	local cosmetic = Cosmetics.byId[key]
	if cosmetic and data.Cosmetics[key] then
		return -- already owned
	end
	local random = key == "luckyForever" or (handler ~= nil and handler.can == mayBuyRandom)
	if random and not mayBuyRandom(player) then
		Net.Notify:FireClient(
			player,
			"สินค้านี้ไม่เปิดขายในพื้นที่ของคุณ"
		)
		return
	end
	if handler and handler.can and not handler.can(player, data) then
		Net.Notify:FireClient(
			player,
			handler.locked or "🔒 ยังซื้อชิ้นนี้ไม่ได้"
		)
		return
	end

	local id = if pass then pass.id elseif cosmetic then cosmetic.productId or 0 else DevProducts.products[key].id
	if id == 0 then
		if RunService:IsStudio() then
			studioGive(player, data, key)
		else
			Net.Notify:FireClient(player, "ยังไม่เปิดขาย")
		end
	elseif pass then
		MarketplaceService:PromptGamePassPurchase(player, id)
	else
		MarketplaceService:PromptProductPurchase(player, id)
	end
end

-- Asks Roblox whether this player may buy random items. Until it answers, they may not.
local function loadPolicy(player: Player)
	while player.Parent == Players do
		local ok, policy = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if ok and type(policy) == "table" then
			restricted[player] = policy.ArePaidRandomItemsRestricted ~= false
			player:SetAttribute("RandomItemsRestricted", restricted[player])
			return
		end
		task.wait(POLICY_RETRY_SECONDS)
	end
end

function ReceiptService:Init()
	MarketplaceService.ProcessReceipt = processReceipt :: any
end

function ReceiptService:Start()
	Net.BuyRobux.OnServerEvent:Connect(onBuy)
	Players.PlayerAdded:Connect(loadPolicy)
	for _, player in Players:GetPlayers() do
		task.spawn(loadPolicy, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastBuy[player] = nil
		restricted[player] = nil
	end)
end

return ReceiptService
