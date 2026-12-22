--!strict
-- Expected-value model of a free player's progression (docs/plan/claude-code-prompt.md 4.6):
-- no boosts, digs the best pile they can reach, sells each item at the best shop they have
-- unlocked, and buys the cheapest available upgrade as soon as they can afford it.
-- Used by BalanceTest (prints the timeline) and to tune Config/Empire prices.
--
-- Play-style assumptions (tune here, they are not game rules):
local MOVE_SECONDS_PER_DIG = 1.0 -- stepping between charges and piles
local LOAD_SECONDS = 4 -- walking a full bag to the vehicle and loading it
local SHOP_DISTANCE = 250 -- studs, one way, from the piles to the shops
local SELL_SECONDS = 10 -- parking, opening the shop, selling
local CYCLE_CAP = 60 -- trips at most this many items long (players sell before a 500-item truck is full)

local HAUL_SECONDS = 25 -- per truckload of empire goods, besides the drive: loading and selling
local SESSION_HOURS = 1 -- play per day: the rest of the day, workers earn offline

local AchievementLogic = require("../src/shared/Achievements/AchievementLogic")
local Achievements = require("../src/shared/Config/Achievements")
local Buyers = require("../src/shared/Config/Buyers")
local Daily = require("../src/shared/Config/Daily")
local DayNight = require("../src/shared/Config/DayNight")
local DigFun = require("../src/shared/Config/DigFun")
local DigLogic = require("../src/shared/Dig/DigLogic")
local Empire = require("../src/shared/Config/Empire")
local House = require("../src/shared/Config/House")
local Items = require("../src/shared/Config/Items")
local LootTables = require("../src/shared/Config/LootTables")
local Upgrades = require("../src/shared/Config/Upgrades")
local Zones = require("../src/shared/Config/Zones")

local DAILY_MEAN = (Daily.PRICE_MIN + Daily.PRICE_MAX) / 2
-- R3: the share of play time that is night. Night-market shops pay +20% at night, so on average
-- a sale there gets NIGHT_SHOP_BONUS * NIGHT_SHARE more.
local NIGHT_SHARE = (DayNight.CYCLE - DayNight.DAY_SECONDS) / DayNight.CYCLE

local Progression = {}

-- Best price for an item among the shops in unlocked zones, or 0 if none of them buys it.
function Progression.bestPrice(itemId: string, unlocked: { [string]: boolean }): number
	local best = 0
	for zoneId, zone in Zones.byId do
		if unlocked[zoneId] then
			for _, shopId in zone.shops do
				local factor = Buyers.byId[shopId].prices[itemId]
				if factor then
					if table.find(DayNight.NIGHT_SHOPS, shopId) then
						factor *= 1 + DayNight.NIGHT_SHOP_BONUS * NIGHT_SHARE
					end
					best = math.max(best, Items.byId[itemId].value * factor * DAILY_MEAN)
				end
			end
		end
	end
	return best
end

local function entryValue(itemId: string, unlocked: { [string]: boolean }): number
	if itemId == Items.SAFE_ID then
		local total, sum = 0, 0
		for _, inner in LootTables.safe do
			total += inner.weight
			sum += inner.weight * Progression.bestPrice(inner.id, unlocked)
		end
		return sum / total
	end
	return Progression.bestPrice(itemId, unlocked)
end

-- Expected cash per dig from a loot table.
function Progression.evPerDig(entries: { LootTables.Entry }, luck: number, unlocked: { [string]: boolean }): number
	local total, sum = 0, 0
	for _, entry in entries do
		local w = if entry.luckScaled then entry.weight * luck else entry.weight
		total += w
		sum += w * entryValue(entry.id, unlocked)
	end
	return sum / total
end

-- R3 house workers (docs/plan/r3-claude-code-prompt.md 4.3): the zone "automatic" picks (most
-- value per second at WORKER_LUCK), with its value per item and seconds per item.
function Progression.workerZone(unlocked: { [string]: boolean }): (string, number, number)
	local bestZone, bestEach, bestSeconds, bestRate = Zones.DEFAULT_ID, 0, 1, -1
	for _, zoneId in Zones.order do
		if unlocked[zoneId] then
			local seconds = House.SECONDS_PER_ITEM[zoneId]
			for _, pileType in Zones.byId[zoneId].piles do
				local each = Progression.evPerDig(LootTables.piles[pileType].entries, House.WORKER_LUCK, unlocked)
				if each / seconds > bestRate then
					bestZone, bestEach, bestSeconds, bestRate = zoneId, each, seconds, each / seconds
				end
			end
		end
	end
	return bestZone, bestEach, bestSeconds
end

-- Cash per hour from one awake worker in the best zone, sold at the best unlocked shops.
function Progression.workerIncomePerHour(unlocked: { [string]: boolean }): number
	local _, each, seconds = Progression.workerZone(unlocked)
	return each * 3600 / seconds
end

-- Chance per dig that a find is rare-or-better, epic, and legendary.
local function findChances(entries: { LootTables.Entry }, luck: number): (number, number, number)
	local total, rare, epic, legendary = 0, 0, 0, 0
	for _, entry in entries do
		local w = if entry.luckScaled then entry.weight * luck else entry.weight
		total += w
		if entry.luckScaled then
			rare += w
		end
		local rarity = Items.byId[entry.id].rarity
		if rarity == "Epic" then
			epic += w
		elseif rarity == "Legendary" then
			legendary += w
		end
	end
	return rare / total, epic / total, legendary / total
end

export type Event = { name: string, hours: number }
export type Sample = { hours: number, digs: number, earned: number, sales: number, rares: number }
export type Overrides = {
	levelCosts: { [number]: number }?,
	vehiclePrices: { [number]: number }?,
	houseCosts: { [number]: number }?, -- house level -> cost
	workerPrices: { [number]: number }?, -- n-th worker -> price
	trace: { Sample }?, -- filled with the lifetime counters after every trip
}

function Progression.simulate(maxHours: number, overrides: Overrides?): { Event }
	local levelCosts = overrides and overrides.levelCosts or {}
	local vehiclePrices = overrides and overrides.vehiclePrices or {}
	local houseCosts = overrides and overrides.houseCosts or {}
	local workerPrices = overrides and overrides.workerPrices or {}
	local cash, t = 0, 0
	local tool, bag, vehicle = 1, 1, 1
	local unlocked: { [string]: boolean } = { [Zones.DEFAULT_ID] = true }
	local level, workers, house = 0, 0, 0
	local events: { Event } = {}
	local session = 0
	local function log(name: string)
		table.insert(events, { name = name, hours = t / 3600 })
	end
	-- Achievements the simulation can time (the rest depend on luck, friends or days played).
	local stats = { nightDigs = 0, digs = 0, earned = 0, sales = 0, rares = 0, epics = 0, legendaries = 0 }
	local done: { [string]: boolean } = {}
	local vehicleTiers = {}
	for i, v in Upgrades.vehicles do
		vehicleTiers[v.id] = i
	end
	local zonesTotal = 0
	for _ in Zones.byId do
		zonesTotal += 1
	end
	local function checkAchievements()
		local zones = 0
		for _ in unlocked do
			zones += 1
		end
		local context: AchievementLogic.Context = {
			stats = stats,
			collection = 0,
			collectionTotal = math.huge,
			zones = zones,
			zonesTotal = zonesTotal,
			vehicleTier = vehicle,
			vehicleTiers = vehicleTiers,
			empireLevel = level,
			streak = 0,
			workers = workers,
			houseLevel = house,
			bestFriends = 0, -- requests and the story aren't simulated
			villagersTotal = math.huge,
			chaptersDone = 0,
		}
		for _, achievement in AchievementLogic.newlyDone(Achievements.list, context, done) do
			done[achievement.id] = true
			cash += AchievementLogic.reward(Upgrades.vehicles[vehicle].id, Achievements.REWARD_BY_VEHICLE)
			log("🏆 " .. achievement.name)
		end
	end

	-- Everything a player could buy next: (name, price, apply).
	local function options(): { { name: string, price: number, apply: () -> () } }
		local list = {}
		if Upgrades.tools[tool + 1] then
			local nextTool = Upgrades.tools[tool + 1]
			table.insert(list, {
				name = nextTool.name,
				price = nextTool.price,
				apply = function()
					tool += 1
				end,
			})
		end
		if Upgrades.bags[bag + 1] then
			local nextBag = Upgrades.bags[bag + 1]
			table.insert(list, {
				name = nextBag.name,
				price = nextBag.price,
				apply = function()
					bag += 1
				end,
			})
		end
		if Upgrades.vehicles[vehicle + 1] then
			local nextVehicle = Upgrades.vehicles[vehicle + 1]
			local price = vehiclePrices[vehicle + 1] or nextVehicle.price
			table.insert(list, {
				name = nextVehicle.name,
				price = price,
				apply = function()
					vehicle += 1
				end,
			})
		end
		for _, zoneId in Zones.order do
			local zone = Zones.byId[zoneId]
			local needTier = 0
			for i, v in Upgrades.vehicles do
				if v.id == zone.requiresVehicle then
					needTier = i
				end
			end
			if not unlocked[zoneId] and vehicle >= needTier then
				table.insert(list, {
					name = "โซน" .. zone.name,
					price = zone.cost,
					apply = function()
						unlocked[zoneId] = true
					end,
				})
			end
		end
		local nextLevel = Empire.levels[level + 2] -- levels[1] is level 0
		if nextLevel then
			local needTier = 0
			for i, v in Upgrades.vehicles do
				if v.id == nextLevel.requiresVehicle then
					needTier = i
				end
			end
			if vehicle >= needTier then
				local price = levelCosts[nextLevel.level] or nextLevel.cost
				table.insert(list, {
					name = "อาณาจักร " .. nextLevel.name,
					price = price,
					apply = function()
						level += 1
					end,
				})
			end
		end
		local nextHouse = House.levels[house + 2]
		if nextHouse then
			table.insert(list, {
				name = "🏠 " .. nextHouse.name,
				price = houseCosts[nextHouse.level] or nextHouse.cost,
				apply = function()
					house += 1
				end,
			})
		end
		if workers < House.level(house).rooms then
			table.insert(list, {
				name = "ลูกน้องคนที่ " .. (workers + 1),
				price = workerPrices[workers + 1] or House.workerPrice(workers + 1),
				apply = function()
					workers += 1
				end,
			})
		end
		return list
	end

	while t < maxHours * 3600 do
		-- Best pile this player can dig.
		local luck = Upgrades.tools[tool].luck
		local best, bestEntries = 0, LootTables.piles.household.entries
		for zoneId, zone in Zones.byId do
			if unlocked[zoneId] then
				for _, pileType in zone.piles do
					local ev = Progression.evPerDig(LootTables.piles[pileType].entries, luck, unlocked)
					if ev > best then
						best, bestEntries = ev, LootTables.piles[pileType].entries
					end
				end
			end
		end
		local v = Upgrades.vehicles[vehicle]
		local b = Upgrades.bags[bag]
		local items = math.min(v.capacity, CYCLE_CAP)
		-- R3 night (NIGHT_SHARE of the clock): luck x1.5, digs take 1 / 0.8 as long, and a few digs
		-- give a night item instead. Night digs are slower, so fewer of the digs fall at night.
		local daySecondsPerDig = Upgrades.tools[tool].digTime + MOVE_SECONDS_PER_DIG
		local nightSecondsPerDig = Upgrades.tools[tool].digTime / DayNight.NIGHT_DIG_SPEED + MOVE_SECONDS_PER_DIG
		local nightDigShare = (NIGHT_SHARE / nightSecondsPerDig)
			/ (NIGHT_SHARE / nightSecondsPerDig + (1 - NIGHT_SHARE) / daySecondsPerDig)
		local nightLuck = luck * DayNight.NIGHT_LUCK
		local bestNight = (1 - DayNight.NIGHT_ITEM_CHANCE) * Progression.evPerDig(bestEntries, nightLuck, unlocked)
			+ DayNight.NIGHT_ITEM_CHANCE * Progression.evPerDig(LootTables.night, nightLuck, unlocked)
		local secondsPerDig = (1 - nightDigShare) * daySecondsPerDig + nightDigShare * nightSecondsPerDig
		local seconds = items * secondsPerDig
			+ math.ceil(items / b.capacity) * LOAD_SECONDS
			+ 2 * SHOP_DISTANCE / v.maxSpeed
			+ SELL_SECONDS
		-- House workers (R3): they sleep at night, and what they made fills the house (or, from
		-- empire level 1, the warehouse) until the player hauls it to the shops by the truckload,
		-- once a trip. Offline time (at most 8 hours, half rate, daytime only) is added at the
		-- start of each day's session.
		local _, each, secondsPerItem = Progression.workerZone(unlocked)
		local storage = if level >= 1 then Empire.level(level).storage else House.level(house).storage
		local awakeShare = 1 - NIGHT_SHARE
		local perHour = workers * 3600 / secondsPerItem * awakeShare
		local workerItems = math.min(perHour * seconds / 3600, storage)
		if t >= session * SESSION_HOURS * 3600 then
			session += 1
			if session > 1 then
				local away = math.min(24 * 3600 - SESSION_HOURS * 3600, House.OFFLINE_CAP_SECONDS)
				local offlineItems = workers * away * awakeShare * House.OFFLINE_RATE / secondsPerItem
				workerItems += math.min(offlineItems, storage)
			end
		end
		-- R2 extras: combo big rolls (the trip's digs run as one combo; loading keeps it), double
		-- digs and surprises. Lucky piles are left out: reaching one depends on where it appears.
		local bigRolls = math.floor((items - 1) / DigFun.COMBO_EVERY)
		local bestBig = Progression.evPerDig(bestEntries, luck * DigFun.COMBO_LUCK, unlocked)
		local pileAverage = DigLogic.averageValue(bestEntries, function(id)
			return Items.byId[id].value
		end)
		local extra = DigLogic.expectedExtra(best, pileAverage, DigFun)
		local perDig = (1 - nightDigShare) * best + nightDigShare * bestNight
		local earned = items * (perDig + extra) + bigRolls * (bestBig - best) + workerItems * each
		cash += earned
		local rare, epic, legendary = findChances(bestEntries, luck)
		stats.digs += items
		stats.nightDigs += items * nightDigShare
		stats.earned += earned
		stats.sales += 1
		stats.rares += items * rare
		stats.epics += items * epic
		stats.legendaries += items * legendary
		if overrides and overrides.trace then
			table.insert(overrides.trace, {
				hours = t / 3600,
				digs = stats.digs,
				earned = stats.earned,
				sales = stats.sales,
				rares = stats.rares,
			})
		end
		t += seconds + workerItems / v.capacity * (2 * SHOP_DISTANCE / v.maxSpeed + HAUL_SECONDS)

		-- Buy the cheapest thing available, repeatedly, while affordable.
		while true do
			local cheapest = nil
			for _, option in options() do
				if cheapest == nil or option.price < cheapest.price then
					cheapest = option
				end
			end
			if cheapest == nil or cheapest.price > cash then
				break
			end
			cash -= cheapest.price
			cheapest.apply()
			log(cheapest.name)
		end
		checkAchievements()
	end
	return events
end

function Progression.timeOf(events: { Event }, name: string): number?
	for _, event in events do
		if event.name == name then
			return event.hours
		end
	end
	return nil
end

-- Smallest round price (2 significant digits) that makes `eventName` happen at or after
-- `targetHours`, searching with `makeOverrides(price)`.
function Progression.priceFor(eventName: string, targetHours: number, makeOverrides: (number) -> Overrides): number
	local lo, hi = 1, 1e10
	for _ = 1, 60 do
		local mid = math.sqrt(lo * hi)
		local hours = Progression.timeOf(Progression.simulate(targetHours * 1.5 + 1, makeOverrides(mid)), eventName)
		if hours == nil or hours >= targetHours then
			hi = mid
		else
			lo = mid
		end
	end
	local magnitude = 10 ^ (math.floor(math.log10(hi)) - 1)
	return math.floor(hi / magnitude + 0.5) * magnitude
end

return Progression
