--!strict
-- The only service that changes a player's cargo and cash from items: adding finds, selling,
-- and taking items for steals. All rules come from Shared/Cargo/CargoLogic.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buyers = require(Shared.Config.Buyers)
local CargoLogic = require(Shared.Cargo.CargoLogic)
local Items = require(Shared.Config.Items)
local NumberFormat = require(Shared.Economy.NumberFormat)
local Upgrades = require(Shared.Config.Upgrades)

local BonusService = require(script.Parent.BonusService)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local Net = require(script.Parent.Parent.Net)

local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

local CargoService = {}

function CargoService:FreeSpace(player: Player): number
	local data = DataService:Get(player)
	if not data then
		return 0
	end
	return CargoLogic.freeSpace(data.Cargo, Upgrades.vehicle(data.Vehicle).capacity)
end

-- Sells everything this buyer accepts (Config/Buyers). Refused items stay in the cargo.
-- Returns (items sold, cash earned, items refused).
function CargoService:SellTo(player: Player, buyerId: string): (number, number, number)
	local data = DataService:Get(player)
	if not data or #data.Cargo == 0 then
		return 0, 0, 0
	end
	local sold, base = CargoLogic.sellAccepted(data.Cargo, function(itemId)
		local factor = Buyers.factor(buyerId, itemId)
		local item = Items.byId[itemId]
		return if factor and item then item.value * factor else nil
	end)
	local earned = math.floor(base * BonusService:Compute(player, "cash"))
	data.Cash += earned
	PlayerStateService:Refresh(player)
	return sold, earned, #data.Cargo
end

-- Sells the chosen amounts (already validated by the caller) at this buyer's prices.
-- Returns (items sold, cash earned).
function CargoService:SellSelected(player: Player, buyerId: string, wanted: { [string]: number }): (number, number)
	local data = DataService:Get(player)
	if not data or #data.Cargo == 0 then
		return 0, 0
	end
	local sold, base = CargoLogic.sellSelected(data.Cargo, wanted, function(itemId)
		local factor = Buyers.factor(buyerId, itemId)
		local item = Items.byId[itemId]
		return if factor and item then item.value * factor else nil
	end)
	local earned = math.floor(base * BonusService:Compute(player, "cash"))
	data.Cash += earned
	PlayerStateService:Refresh(player)
	return sold, earned
end

-- Records an item in the collection book (Data.Index). The first time, tells the player.
-- PlayerStateService publishes the book on the next Refresh.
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

-- Adds one item to the cargo. Returns false if the cargo is full or the item is unknown.
function CargoService:Add(player: Player, itemId: string): boolean
	local data = DataService:Get(player)
	if not data or not Items.byId[itemId] then
		return false
	end
	local capacity = Upgrades.vehicle(data.Vehicle).capacity
	if not CargoLogic.add(data.Cargo, itemId, capacity) then
		return false
	end
	CargoService:MarkFound(player, itemId)

	if #data.Cargo >= capacity and BonusService:Owns(player, "autoSell") then
		-- Auto-sell uses the spawn shop's prices; rare goods it refuses stay for a real trip.
		local count, earned = CargoService:SellTo(player, Buyers.DEFAULT_ID)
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

-- Removes one random item (for steals). Returns its id, or nil if the cargo is empty.
function CargoService:TakeRandom(player: Player): string?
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

return CargoService
