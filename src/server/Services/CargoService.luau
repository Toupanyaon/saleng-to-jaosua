--!strict
-- The only service that changes a player's cargo and cash from items: adding finds, selling,
-- and taking items for steals. All rules come from Shared/Cargo/CargoLogic.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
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

local function valueOf(itemId: string): number?
	local item = Items.byId[itemId]
	return item and item.value
end

local CargoService = {}

function CargoService:FreeSpace(player: Player): number
	local data = DataService:Get(player)
	if not data then
		return 0
	end
	return CargoLogic.freeSpace(data.Cargo, Upgrades.vehicle(data.Vehicle).capacity)
end

-- Sells everything in the cargo. Returns (items sold, cash earned).
function CargoService:SellAll(player: Player): (number, number)
	local data = DataService:Get(player)
	if not data or #data.Cargo == 0 then
		return 0, 0
	end
	local count = #data.Cargo
	local base = CargoLogic.totalValue(data.Cargo, valueOf)
	local earned = math.floor(base * BonusService:Compute(player, "cash"))
	data.Cash += earned
	table.clear(data.Cargo)
	PlayerStateService:Refresh(player)
	return count, earned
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
	data.Index[itemId] = true

	if #data.Cargo >= capacity and BonusService:Owns(player, "autoSell") then
		local count, earned = CargoService:SellAll(player)
		Net.Notify:FireClient(
			player,
			string.format(
				"ขายอัตโนมัติ %d ชิ้น ได้ ฿%s",
				count,
				NumberFormat.short(earned)
			)
		)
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
