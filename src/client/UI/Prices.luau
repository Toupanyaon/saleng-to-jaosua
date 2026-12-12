--!strict
-- Today's shop prices on the client, for display. Uses the same deterministic DailyLogic as the
-- server with the day the server publishes (Workspace attribute "GameDay"), so the numbers match.
-- The server still computes the real price when you sell.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Buyers = require(Config:WaitForChild("Buyers"))
local Daily = require(Config:WaitForChild("Daily"))
local DailyLogic = require(Shared:WaitForChild("Daily"):WaitForChild("DailyLogic"))
local Items = require(Config:WaitForChild("Items"))
local ServerEventLogic = require(Shared:WaitForChild("Events"):WaitForChild("ServerEventLogic"))
local ServerEvents = require(Config:WaitForChild("ServerEvents"))

local Prices = {}

function Prices.today(): number
	local day = Workspace:GetAttribute("GameDay")
	return if type(day) == "number" then day else 0
end

-- Price per item before player bonuses and before rounding, or nil if the shop refuses it. The
-- server adds these up and rounds down once per sale, so sale totals must be built from this.
function Prices.exact(buyerId: string, itemId: string): number?
	local buyer = Buyers.byId[buyerId]
	local item = Items.byId[itemId]
	if not buyer or not item then
		return nil
	end
	local factor = if buyer.live
		then Prices.dealerFactors()[itemId]
		else DailyLogic.buyerFactor(Prices.today(), buyerId, buyer.prices, itemId, Items.isFixedPrice, Daily)
	return if factor then item.value * factor else nil
end

-- The best factor any regular shop pays for this item today (no player bonuses).
local function bestFactor(itemId: string): number?
	local best: number? = nil
	for _, buyerId in Buyers.order do
		local buyer = Buyers.byId[buyerId]
		local factor = DailyLogic.buyerFactor(Prices.today(), buyerId, buyer.prices, itemId, Items.isFixedPrice, Daily)
		if factor and (best == nil or factor > best) then
			best = factor
		end
	end
	return best
end

-- The dealer van's factors right now: the same rule the server uses (ServerEventLogic), from the
-- category it publishes (Workspace "DealerCategory").
function Prices.dealerFactors(): { [string]: number }
	local category = Workspace:GetAttribute("DealerCategory")
	if type(category) ~= "string" then
		return {}
	end
	return ServerEventLogic.dealerPrices(category, Items.byId, bestFactor, ServerEvents.DEALER_MULT)
end

-- Price per item as shown on a tag (rounded down).
function Prices.unit(buyerId: string, itemId: string): number?
	local exact = Prices.exact(buyerId, itemId)
	return if exact then math.floor(exact) else nil
end

local function accepted(buyerId: string): { string }
	local list = {}
	for itemId in Buyers.byId[buyerId].prices do
		if not Items.isFixedPrice(itemId) then
			table.insert(list, itemId)
		end
	end
	table.sort(list)
	return list
end

function Prices.hotItem(buyerId: string): string?
	if Buyers.byId[buyerId].live then
		return nil
	end
	return DailyLogic.hotItem(Prices.today(), buyerId, accepted(buyerId))
end

function Prices.isHot(buyerId: string, itemId: string): boolean
	return Prices.hotItem(buyerId) == itemId
end

-- The shop paying the most for this item today, and that price.
function Prices.best(itemId: string): (string?, number?)
	local bestId, bestPrice = nil, nil
	for _, buyerId in Buyers.order do
		local price = Prices.unit(buyerId, itemId)
		if price and (bestPrice == nil or price > bestPrice) then
			bestId, bestPrice = buyerId, price
		end
	end
	return bestId, bestPrice
end

Prices.HOT_PERCENT = math.floor((Daily.PRICE_HOT - 1) * 100 + 0.5)

return Prices
