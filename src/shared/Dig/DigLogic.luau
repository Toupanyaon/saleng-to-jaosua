--!strict
-- Rules for combos, double digs, lucky piles and surprises (Config/DigFun). The server rolls;
-- this module only decides from numbers it is given.
-- Pure module (no Roblox APIs, no requires) so Lune can test it.

local DigLogic = {}

-- One dig at time `now`. `count` digs so far in the combo, the last one at `last` (nil if none).
-- Returns the new count and whether this dig is a big roll (it follows every `every`-th dig
-- of an unbroken combo).
function DigLogic.comboStep(count: number, last: number?, now: number, window: number, every: number): (number, boolean)
	if last == nil or now - last > window then
		return 1, false
	end
	return count + 1, count > 0 and count % every == 0
end

-- Loading the bag at `now` keeps the combo alive if it is still within the window: the window
-- starts again from the load. Returns the new "last" time.
function DigLogic.keepAlive(last: number?, now: number, window: number): number?
	if last ~= nil and now - last <= window then
		return now
	end
	return last
end

-- Whether the combo has run out at `now`.
function DigLogic.expired(last: number?, now: number, window: number): boolean
	return last == nil or now - last > window
end

-- Seconds one dig takes: the tool's dig time divided by the digSpeed multiplier
-- (night: 0.8, so 25% longer). A speed of 0 or less is treated as 1.
function DigLogic.digTime(toolDigTime: number, digSpeed: number): number
	if digSpeed <= 0 then
		return toolDigTime
	end
	return toolDigTime / digSpeed
end

-- True with probability `chance`, from one number of `rand` (in [0, 1)).
function DigLogic.roll(rand: () -> number, chance: number): boolean
	return rand() < chance
end

-- Weighted average value of a loot table at luck 1. `valueOf` gives each id's value.
function DigLogic.averageValue(entries: { { id: string, weight: number } }, valueOf: (string) -> number): number
	local total, sum = 0, 0
	for _, entry in entries do
		total += entry.weight
		sum += entry.weight * valueOf(entry.id)
	end
	return if total > 0 then sum / total else 0
end

-- Picks one candidate per group (zone). `groups`: group id -> candidates. Groups with no
-- candidates are skipped. Returns the picks in no particular order.
function DigLogic.pickPerGroup<T>(groups: { [string]: { T } }, rand: () -> number): { T }
	local picks = {}
	for _, candidates in groups do
		if #candidates > 0 then
			local index = math.min(math.floor(rand() * #candidates) + 1, #candidates)
			table.insert(picks, candidates[index])
		end
	end
	return picks
end

-- Expected extra cash per dig from double digs and surprises, for the progression model.
-- `itemValue`: what one dug item sells for; `pileAverage`: the pile's average value.
function DigLogic.expectedExtra(
	itemValue: number,
	pileAverage: number,
	config: {
		DOUBLE_CHANCE: number,
		SURPRISE_CHANCE: number,
		surprises: { { id: string, weight: number } },
		CAT_PILE_MULT: number,
		BANKNOTE_CASH: number,
	}
): number
	local total = 0
	for _, s in config.surprises do
		total += s.weight
	end
	local surprise = 0
	for _, s in config.surprises do
		local cash = if s.id == "cat"
			then config.CAT_PILE_MULT * pileAverage
			elseif s.id == "banknote" then config.BANKNOTE_CASH
			else 0
		surprise += s.weight / total * cash
	end
	return config.DOUBLE_CHANCE * itemValue + config.SURPRISE_CHANCE * surprise
end

return DigLogic
