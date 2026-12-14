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
local CollectionSets = require(Shared.Config.CollectionSets)
local CargoLogic = require(Shared.Cargo.CargoLogic)
local SetLogic = require(Shared.Collection.SetLogic)
local CrewLogic = require(Shared.Social.CrewLogic)
local Daily = require(Shared.Config.Daily)
local DayNightConfig = require(Shared.Config.DayNight)
local VillagerLogic = require(Shared.Villagers.VillagerLogic)
local Villagers = require(Shared.Config.Villagers)
local Multipliers = require(Shared.Economy.Multipliers)
local DailyLogic = require(Shared.Daily.DailyLogic)
local Items = require(Shared.Config.Items)
local NumberFormat = require(Shared.Economy.NumberFormat)
local Upgrades = require(Shared.Config.Upgrades)

local BonusService = require(script.Parent.BonusService)
local CollectionSetService = require(script.Parent.CollectionSetService)
local CrewService = require(script.Parent.CrewService)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local Analytics = require(script.Parent.Parent.Analytics)
local Clock = require(script.Parent.Parent.Clock)
local Net = require(script.Parent.Parent.Net)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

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
		local factor = if buyer.live
			then buyer.prices[itemId]
			else DailyLogic.buyerFactor(today, buyerId, buyer.prices, itemId, Items.isFixedPrice, Daily)
		return if factor then item.value * factor else nil
	end
end

-- The best price factor any regular shop pays for this item today, or nil if none buys it.
function CargoService:BestFactorToday(itemId: string): number?
	local today = Clock.today()
	local best: number? = nil
	for _, buyerId in Buyers.order do
		local buyer = Buyers.byId[buyerId]
		local factor = DailyLogic.buyerFactor(today, buyerId, buyer.prices, itemId, Items.isFixedPrice, Daily)
		if factor and (best == nil or factor > best) then
			best = factor
		end
	end
	return best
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
	return CargoLogic.freeSpace(data.Bag, BonusService:BagCapacity(player))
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
	-- Some callers (paid safes, empire machines) change nothing else, so publish the book here.
	PlayerStateService:Refresh(player)
	task.defer(CollectionSetService.Check, CollectionSetService, player) -- after the "new item" toast
	Net.Notify:FireClient(
		player,
		string.format(
			"📖 ของใหม่! บันทึก %s ลงสมุดสะสมแล้ว",
			item.name
		),
		item.rarity
	)
end

-- Sources that apply to every sale at this shop: night-market shops pay +20% at night (R3), and
-- เจ๊หมวย's friendship adds to the antique and gold shops.
function CargoService:ShopSources(player: Player, buyerId: string): { Multipliers.Source }
	local sources: { Multipliers.Source } = {}
	-- Friends with เจ๊หมวย (R3 S3): +2% per level at the antique and gold shops.
	if table.find(Villagers.PERK_SHOPS, buyerId) then
		local data = DataService:Get(player)
		local level = VillagerLogic.levelIn(data and data.Villagers :: any, "jeMuay", Villagers.LEVEL_POINTS)
		if level > 0 then
			table.insert(sources, {
				id = "villager:jeMuay",
				stat = "cash",
				kind = "add",
				value = VillagerLogic.perk(Villagers, "jeMuay", level),
			})
		end
	end
	if Clock.isNight() and table.find(DayNightConfig.NIGHT_SHOPS, buyerId) then
		table.insert(
			sources,
			{ id = "night:shop", stat = "cash", kind = "mult", value = 1 + DayNightConfig.NIGHT_SHOP_BONUS }
		)
	end
	return sources
end

-- The cash multiplier for selling one item at `buyerId`: the player's bonuses, the shop's
-- (ShopSources), plus +10% (a "set:<id>" Source) when the item's collection-book set is done.
-- Returns a lookup for one sale.
function CargoService:SaleMultiplier(player: Player, buyerId: string): (string) -> number
	local data = DataService:Get(player)
	local done = if data then data.CollectionSets else {}
	local shop = CargoService:ShopSources(player, buyerId)
	local plain = BonusService:ComputeWith(player, "cash", shop)
	local bySet: { [string]: number } = {}
	return function(itemId: string): number
		local setId = CollectionSetService:SetOf(itemId)
		if not setId or not done[setId] then
			return plain
		end
		if not bySet[setId] then
			local extra = SetLogic.saleSources(itemId, { [itemId] = setId }, done, CollectionSets.BONUS)
			for _, source in shop do
				table.insert(extra, source)
			end
			bySet[setId] = BonusService:ComputeWith(player, "cash", extra)
		end
		return bySet[setId]
	end
end

-- Pays out a sale (cash after the seller's bonuses), split evenly with their crew.
-- Returns what the seller keeps.
function CargoService:PaySale(seller: Player, earned: number): number
	local members = {}
	for _, member in CrewService:MembersOf(seller) do
		if DataService:Get(member) then
			table.insert(members, member)
		end
	end
	local each, kept = CrewLogic.split(earned, #members)
	for _, member in members do
		local data = DataService:Get(member) :: DataService.PlayerData
		if member == seller then
			data.Cash += kept
			Analytics.earned(member, kept, data.Cash, "Gameplay", "sale")
		elseif each > 0 then
			data.Cash += each
			Analytics.earned(member, each, data.Cash, "Gameplay", "crewShare")
			Net.Notify:FireClient(
				member,
				string.format(
					"👥 ได้ส่วนแบ่ง ฿%s จาก %s",
					NumberFormat.short(each),
					seller.DisplayName
				),
				"Uncommon"
			)
		end
		PlayerStateService:Refresh(member)
	end
	if earned > 0 then
		PlayerEvents.fire("stat", seller, "sales", 1)
		PlayerEvents.fire("stat", seller, "earned", kept)
	end
	return kept
end

-- Sells the chosen amounts at this buyer's prices: from the bag first, then (if allowed) from
-- the vehicle. Counts are capped at what the player actually has.
-- Returns (items sold, cash earned, cash the seller kept after sharing with their crew).
function CargoService:SellSelected(
	player: Player,
	buyerId: string,
	wanted: { [string]: number },
	includeVehicle: boolean
): (number, number, number)
	local data = DataService:Get(player)
	if not data then
		return 0, 0, 0
	end
	local basePrice = priceAt(buyerId)
	local multiplierOf = CargoService:SaleMultiplier(player, buyerId)
	-- How many of each wanted item the player has, to tell listeners what was sold.
	local function have(): { [string]: number }
		local counts = CargoLogic.countById(data.Bag)
		for itemId, n in CargoLogic.countById(data.Cargo) do
			counts[itemId] = (counts[itemId] or 0) + n
		end
		return counts
	end
	local before = have()
	-- Each item's price with its own bonuses (a finished set adds +10% to its items only).
	local function priceOf(itemId: string): number?
		local price = basePrice(itemId)
		return if price then price * multiplierOf(itemId) else nil
	end
	local soldBag, paidBag, soldFromBag = CargoLogic.sellSelected(data.Bag, wanted, priceOf)
	local soldVehicle, paidVehicle = 0, 0
	if includeVehicle then
		soldVehicle, paidVehicle =
			CargoLogic.sellSelected(data.Cargo, CargoLogic.subtract(wanted, soldFromBag), priceOf)
	end
	local earned = math.floor(paidBag + paidVehicle)
	local kept = CargoService:PaySale(player, earned)
	if soldBag + soldVehicle > 0 then
		local after = have()
		local sold: { [string]: number } = {}
		for itemId in wanted do
			local n = (before[itemId] or 0) - (after[itemId] or 0)
			if n > 0 then
				sold[itemId] = n
			end
		end
		PlayerEvents.fire("sell", player, buyerId, earned, sold)
	end
	return soldBag + soldVehicle, earned, kept
end

-- A find from digging or stealing goes into the bag. Returns false if the bag is full.
function CargoService:AddToBag(player: Player, itemId: string): boolean
	local data = DataService:Get(player)
	if not data or not Items.byId[itemId] then
		return false
	end
	local capacity = BonusService:BagCapacity(player)
	if not CargoLogic.add(data.Bag, itemId, capacity) then
		return false
	end
	CargoService:MarkFound(player, itemId)

	if #data.Bag >= capacity and BonusService:Owns(player, "autoSell") then
		-- Auto-sell empties a full bag at the spawn shop's prices; refused rare goods stay.
		local everything = CargoLogic.countById(data.Bag)
		local count, _, kept = CargoService:SellSelected(player, Buyers.DEFAULT_ID, everything, false)
		if count > 0 then
			Net.Notify:FireClient(
				player,
				string.format(
					"ขายอัตโนมัติ %d ชิ้น ได้ ฿%s",
					count,
					NumberFormat.short(kept)
				)
			)
		end
	else
		PlayerStateService:Refresh(player)
	end
	return true
end

-- Empties the bag onto a vehicle as far as it fits: the player's own, or a crew member's.
-- Returns (moved, left in bag).
function CargoService:LoadBag(player: Player, owner: Player?): (number, number)
	local data = DataService:Get(player)
	local ownerData = DataService:Get(owner or player)
	if not data or not ownerData then
		return 0, 0
	end
	local moved = CargoLogic.transfer(data.Bag, ownerData.Cargo, Upgrades.vehicle(ownerData.Vehicle).capacity)
	if moved > 0 then
		PlayerEvents.fire("load", player)
		PlayerStateService:Refresh(player)
		if owner and owner ~= player then
			PlayerStateService:Refresh(owner)
		end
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

-- Removes one of this item from the bag (a reclaimed steal). Returns false if there is none.
function CargoService:TakeFromBag(player: Player, itemId: string): boolean
	local data = DataService:Get(player)
	local index = data and table.find(data.Bag, itemId)
	if not data or not index then
		return false
	end
	table.remove(data.Bag, index)
	PlayerStateService:Refresh(player)
	return true
end

-- Free slots on the player's vehicle.
function CargoService:VehicleFreeSpace(player: Player): number
	local data = DataService:Get(player)
	if not data then
		return 0
	end
	return math.max(Upgrades.vehicle(data.Vehicle).capacity - #data.Cargo, 0)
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
