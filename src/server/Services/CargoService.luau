--!strict
-- The only service that changes what a player carries and the cash it turns into.
-- Two places hold items:
--   Data.Bag    carried on foot; digs land here; never stolen
--   Data.Cargo  on the player's vehicle; filled by loading the bag; stolen from when parked
-- (EmpireService moves items between these and the base's storage.)
-- All rules come from Shared/Cargo/CargoLogic.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buyers = require(Shared.Config.Buyers)
local CargoLogic = require(Shared.Cargo.CargoLogic)
local Daily = require(Shared.Config.Daily)
local DailyLogic = require(Shared.Daily.DailyLogic)
local Items = require(Shared.Config.Items)
local NumberFormat = require(Shared.Economy.NumberFormat)
local Upgrades = require(Shared.Config.Upgrades)

local BonusService = require(script.Parent.BonusService)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local Clock = require(script.Parent.Parent.Clock)
local Net = require(script.Parent.Parent.Net)

local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

local CargoService = {}

-- Price per item at this shop today (before player bonuses), or nil if refused.
local function priceAt(buyerId: string): (string) -> number?
	local buyer = Buyers.byId[buyerId]
	local today = Clock.today()
	return function(itemId: string): number?
		local item = Items.byId[itemId]
		if not buyer or not item then
			return nil
		end
		local factor = DailyLogic.buyerFactor(today, buyerId, buyer.prices, itemId, Items.isFixedPrice, Daily)
		return if factor then item.value * factor else nil
	end
end

-- The same, for other services that sell things (the empire's yard).
function CargoService:PriceAt(buyerId: string): (string) -> number?
	return priceAt(buyerId)
end

function CargoService:BagFreeSpace(player: Player): number
	local data = DataService:Get(player)
	if not data then
		return 0
	end
	return CargoLogic.freeSpace(data.Bag, Upgrades.bag(data.BagTier).capacity)
end

function CargoService:VehicleCount(player: Player): number
	local data = DataService:Get(player)
	return if data then #data.Cargo else 0
end

-- Records an item in the collection book (Data.Index). The first time, tells the player.
function CargoService:MarkFound(player: Player, itemId: string)
	local data = DataService:Get(player)
	local item = Items.byId[itemId]
	if not data or not item or data.Index[itemId] then
		return
	end
	data.Index[itemId] = true
	Net.Notify:FireClient(
		player,
		string.format(
			"📖 ของใหม่! บันทึก %s ลงสมุดสะสมแล้ว",
			item.name
		),
		item.rarity
	)
end

-- Sells the chosen amounts at this buyer's prices: from the bag first, then (if allowed) from
-- the vehicle. Counts are capped at what the player actually has. Returns (items sold, cash).
function CargoService:SellSelected(
	player: Player,
	buyerId: string,
	wanted: { [string]: number },
	includeVehicle: boolean
): (number, number)
	local data = DataService:Get(player)
	if not data then
		return 0, 0
	end
	local priceOf = priceAt(buyerId)
	local soldBag, baseBag, soldFromBag = CargoLogic.sellSelected(data.Bag, wanted, priceOf)
	local soldVehicle, baseVehicle = 0, 0
	if includeVehicle then
		soldVehicle, baseVehicle =
			CargoLogic.sellSelected(data.Cargo, CargoLogic.subtract(wanted, soldFromBag), priceOf)
	end
	local earned = math.floor((baseBag + baseVehicle) * BonusService:Compute(player, "cash"))
	data.Cash += earned
	PlayerStateService:Refresh(player)
	return soldBag + soldVehicle, earned
end

-- A find from digging or stealing goes into the bag. Returns false if the bag is full.
function CargoService:AddToBag(player: Player, itemId: string): boolean
	local data = DataService:Get(player)
	if not data or not Items.byId[itemId] then
		return false
	end
	local capacity = Upgrades.bag(data.BagTier).capacity
	if not CargoLogic.add(data.Bag, itemId, capacity) then
		return false
	end
	CargoService:MarkFound(player, itemId)

	if #data.Bag >= capacity and BonusService:Owns(player, "autoSell") then
		-- Auto-sell empties a full bag at the spawn shop's prices; refused rare goods stay.
		local everything = CargoLogic.countById(data.Bag)
		local count, earned = CargoService:SellSelected(player, Buyers.DEFAULT_ID, everything, false)
		if count > 0 then
			Net.Notify:FireClient(
				player,
				string.format(
					"ขายอัตโนมัติ %d ชิ้น ได้ ฿%s",
					count,
					NumberFormat.short(earned)
				)
			)
		end
	else
		PlayerStateService:Refresh(player)
	end
	return true
end

-- Empties the bag onto the vehicle as far as it fits. Returns (moved, left in bag).
function CargoService:LoadBag(player: Player): (number, number)
	local data = DataService:Get(player)
	if not data then
		return 0, 0
	end
	local moved = CargoLogic.transfer(data.Bag, data.Cargo, Upgrades.vehicle(data.Vehicle).capacity)
	if moved > 0 then
		PlayerStateService:Refresh(player)
	end
	return moved, #data.Bag
end

-- Removes one random item from the vehicle (for steals). Returns its id, or nil if empty.
function CargoService:TakeRandomFromVehicle(player: Player): string?
	local data = DataService:Get(player)
	if not data then
		return nil
	end
	local itemId = CargoLogic.takeRandom(data.Cargo, rand)
	if itemId then
		PlayerStateService:Refresh(player)
	end
	return itemId
end

-- Puts an item back on the vehicle (undo a steal that could not complete). Ignores capacity.
function CargoService:ReturnToVehicle(player: Player, itemId: string)
	local data = DataService:Get(player)
	if data then
		table.insert(data.Cargo, itemId)
		PlayerStateService:Refresh(player)
	end
end

return CargoService
