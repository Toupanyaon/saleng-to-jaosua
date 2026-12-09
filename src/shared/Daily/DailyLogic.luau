--!strict
-- Deterministic daily logic: prices, login streak, quest picks. Every server computes the same
-- answer from the same inputs, so nothing is random at runtime (no math.random).
-- Pure module (no Roblox APIs, no requires): callers pass config and lookups.

local DailyLogic = {}

-- FNV-1a 32-bit hash of a string. Multiplication is split so it stays exact in doubles.
function DailyLogic.hash(text: string): number
	local h = 2166136261
	for i = 1, #text do
		h = bit32.bxor(h, string.byte(text, i))
		h = (bit32.lshift(h, 24) + h * 403) % 4294967296 -- h * 16777619 mod 2^32
	end
	return h
end

export type PriceConfig = { PRICE_MIN: number, PRICE_MAX: number, PRICE_STEP: number, PRICE_HOT: number }

-- The shop's "hot item" today: one of `accepted` (sorted ids it buys at a daily price), or nil.
function DailyLogic.hotItem(day: number, buyerId: string, accepted: { string }): string?
	if #accepted == 0 then
		return nil
	end
	local index = DailyLogic.hash(string.format("hot:%d:%s", day, buyerId)) % #accepted + 1
	return accepted[index]
end

-- Today's price factor for one item at one shop. `accepted` is the shop's sorted list of items
-- that follow daily prices (fixed-price items are left out by the caller and get factor 1).
function DailyLogic.priceFactor(
	day: number,
	buyerId: string,
	itemId: string,
	accepted: { string },
	config: PriceConfig
): number
	if DailyLogic.hotItem(day, buyerId, accepted) == itemId then
		return config.PRICE_HOT
	end
	local steps = math.floor((config.PRICE_MAX - config.PRICE_MIN) / config.PRICE_STEP + 0.5)
	local pick = DailyLogic.hash(string.format("price:%d:%s:%s", day, buyerId, itemId)) % (steps + 1)
	local factor = config.PRICE_MIN + pick * config.PRICE_STEP
	return math.floor(factor * 100 + 0.5) / 100
end

-- What a shop pays today per unit of base value: its own factor times today's daily factor.
-- nil if the shop refuses the item. Fixed-price items (factory and event goods) skip the daily
-- factor and are never the hot item.
function DailyLogic.buyerFactor(
	day: number,
	buyerId: string,
	prices: { [string]: number },
	itemId: string,
	isFixed: (string) -> boolean,
	config: PriceConfig
): number?
	local base = prices[itemId]
	if not base then
		return nil
	end
	if isFixed(itemId) then
		return base
	end
	local accepted = {}
	for id in prices do
		if not isFixed(id) then
			table.insert(accepted, id)
		end
	end
	table.sort(accepted)
	return base * DailyLogic.priceFactor(day, buyerId, itemId, accepted, config)
end

-- Login streak: whether today's reward can be claimed, and which streak day (1..max) it is.
function DailyLogic.streakStatus(
	streakCount: number,
	claimedDay: number,
	today: number,
	maxDays: number
): (boolean, number)
	if claimedDay == today then
		return false, streakCount
	end
	if streakCount >= maxDays or today - claimedDay > 1 then
		return true, 1
	end
	return true, streakCount + 1
end

-- Today's quests for one player: the first `count` eligible ids in a per-player, per-day order.
-- The same player gets the same quests on any server.
function DailyLogic.pickQuests(
	userId: number,
	day: number,
	ids: { string },
	eligible: (string) -> boolean,
	count: number
): { string }
	local ranked = {}
	for _, id in ids do
		if eligible(id) then
			table.insert(ranked, { id = id, key = DailyLogic.hash(string.format("quest:%d:%d:%s", userId, day, id)) })
		end
	end
	table.sort(ranked, function(a, b)
		if a.key ~= b.key then
			return a.key < b.key
		end
		return a.id < b.id
	end)
	local picked = {}
	for i = 1, math.min(count, #ranked) do
		picked[i] = ranked[i].id
	end
	return picked
end

return DailyLogic
