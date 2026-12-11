--!strict
-- Odds shown (and used) for anything random that Robux can buy or change.
-- Pure module (no Roblox APIs, no requires) so Lune can test it.

type Weighted = { id: string, weight: number, once: boolean?, luckScaled: boolean? }

local ShopLogic = {}

-- What can still come out for a player: things they can only get once drop out when owned, and
-- the rest share their odds.
function ShopLogic.available<T>(outcomes: { T & Weighted }, owned: { [string]: boolean }): { T & Weighted }
	local list = {}
	for _, outcome in outcomes do
		if not (outcome.once and owned[outcome.id]) then
			table.insert(list, outcome)
		end
	end
	return list
end

-- Percent chance that one dig gives something Rare or better (a luckScaled entry).
function ShopLogic.rareChance(entries: { Weighted }, luck: number): number
	local rare, total = 0, 0
	for _, entry in entries do
		local weight = if entry.luckScaled then entry.weight * luck else entry.weight
		total += weight
		if entry.luckScaled then
			rare += weight
		end
	end
	return if total > 0 then rare / total * 100 else 0
end

-- Receipts already granted, newest last, keeping only the latest `limit`.
function ShopLogic.rememberPurchase(ids: { string }, id: string, limit: number)
	table.insert(ids, id)
	while #ids > limit do
		table.remove(ids, 1)
	end
end

return ShopLogic
