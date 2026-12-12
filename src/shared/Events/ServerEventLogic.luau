--!strict
-- Rules for the rotating server events (Config/ServerEvents).
-- Pure module (no Roblox APIs, no requires) so Lune can test it.

local ServerEventLogic = {}

-- The next event kind: any kind but `last`, with equal odds.
function ServerEventLogic.pickNext(kinds: { string }, last: string?, rand: () -> number): string
	local choices = {}
	for _, kind in kinds do
		if kind ~= last then
			table.insert(choices, kind)
		end
	end
	if #choices == 0 then
		choices = kinds
	end
	local index = math.min(math.floor(rand() * #choices) + 1, #choices)
	return choices[index]
end

-- Picks one entry of a list with equal odds.
function ServerEventLogic.pickOne<T>(list: { T }, rand: () -> number): T
	return list[math.min(math.floor(rand() * #list) + 1, #list)]
end

-- The dealer's price factors: every item of `category` that some shop buys today, at `mult` x
-- the best factor. Factory goods are left out. `bestFactor(itemId)` gives today's best factor
-- among the shops, or nil if no shop buys it.
function ServerEventLogic.dealerPrices(
	category: string,
	items: { [string]: { category: string?, factory: boolean? } },
	bestFactor: (string) -> number?,
	mult: number
): { [string]: number }
	local prices = {}
	for itemId, item in items do
		if item.category == category and not item.factory then
			local best = bestFactor(itemId)
			if best and best > 0 then
				prices[itemId] = best * mult
			end
		end
	end
	return prices
end

-- Whether a timed effect that ends at `endsAt` (server time) is on at `now`.
function ServerEventLogic.active(endsAt: unknown, now: number): boolean
	return type(endsAt) == "number" and now < endsAt
end

return ServerEventLogic
