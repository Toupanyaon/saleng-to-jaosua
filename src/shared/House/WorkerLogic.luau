--!strict
-- Rules for the house workers (R3, docs/plan/r3-claude-code-prompt.md 4.3): which pile and zone
-- they work, how many items they bring, and how much offline time counts.
-- Pure module (no Roblox APIs, no requires) so Lune can test it: callers pass configs and helpers.

export type Entry = { id: string, weight: number, luckScaled: boolean? }
export type PileSpot = { id: string, pileType: string }

local WorkerLogic = {}

-- A copy of a loot table with the luck-scaled (Rare+) weights multiplied by `luck`. Workers roll
-- this copy with WeightedTable at luck 1, so a luck below 1 (WORKER_LUCK) makes rare finds rarer.
function WorkerLogic.withLuck(entries: { Entry }, luck: number): { Entry }
	local result = table.create(#entries)
	for _, entry in entries do
		local weight = if entry.luckScaled then entry.weight * luck else entry.weight
		table.insert(result, { id = entry.id, weight = weight, luckScaled = entry.luckScaled })
	end
	return result
end

-- Expected value of one dig. `valueOf(itemId)` prices an item (an old safe: what is inside on average).
function WorkerLogic.evPerDig(entries: { Entry }, luck: number, valueOf: (string) -> number): number
	local total, sum = 0, 0
	for _, entry in entries do
		local w = if entry.luckScaled then entry.weight * luck else entry.weight
		total += w
		sum += w * valueOf(entry.id)
	end
	return if total > 0 then sum / total else 0
end

-- The pile type in `pileTypes` with the highest value per dig (the first one on a tie).
function WorkerLogic.bestPileType(pileTypes: { string }, evOf: (string) -> number): string?
	local best, bestEv = nil, -math.huge
	for _, pileType in pileTypes do
		local ev = evOf(pileType)
		if ev > bestEv then
			best, bestEv = pileType, ev
		end
	end
	return best
end

-- "Automatic": the unlocked zone (in `order`) that gives the most value per second.
-- `perSecond(zoneId)` = value per item there / seconds per item there.
function WorkerLogic.autoZone(
	order: { string },
	unlocked: { [string]: boolean },
	perSecond: (string) -> number
): string?
	local best, bestValue = nil, -math.huge
	for _, zoneId in order do
		if unlocked[zoneId] then
			local value = perSecond(zoneId)
			if value > bestValue then
				best, bestValue = zoneId, value
			end
		end
	end
	return best
end

-- The zone a worker really works: what the player chose if it is still unlocked, else automatic.
function WorkerLogic.zoneOf(choice: string?, unlocked: { [string]: boolean }, auto: string?): string?
	if choice and choice ~= "" and unlocked[choice] then
		return choice
	end
	return auto
end

-- Which pile each worker goes to. `zones[i]` is worker i's zone; `spots[zoneId]` lists that zone's
-- piles. Best pile type first; within a zone, each pile takes at most one of this owner's workers,
-- so later workers move on to the next pile. When every pile is taken, the best one is shared.
-- Piles in `blocked` (no walking path) are skipped. Returns pile ids (nil: none in that zone).
function WorkerLogic.assignPiles(
	zones: { string },
	spots: { [string]: { PileSpot } },
	evOf: (string) -> number,
	blocked: { [string]: boolean }?
): { [number]: string }
	local sorted: { [string]: { PileSpot } } = {}
	local function sortedSpots(zoneId: string): { PileSpot }
		local cached = sorted[zoneId]
		if cached then
			return cached
		end
		local list = {}
		for _, spot in spots[zoneId] or {} do
			if not (blocked and blocked[spot.id]) then
				table.insert(list, spot)
			end
		end
		table.sort(list, function(a, b)
			local ea, eb = evOf(a.pileType), evOf(b.pileType)
			if ea ~= eb then
				return ea > eb
			end
			return a.id < b.id
		end)
		sorted[zoneId] = list
		return list
	end
	local taken: { [string]: boolean } = {}
	local result: { [number]: string } = {}
	for i, zoneId in zones do
		local list = sortedSpots(zoneId)
		local chosen = list[1]
		for _, spot in list do
			if not taken[spot.id] then
				chosen = spot
				break
			end
		end
		if chosen then
			taken[chosen.id] = true
			result[i] = chosen.id
		end
	end
	return result
end

-- Items made in `seconds` by one worker, carrying the fraction of the next item in `progress`.
-- `rate` is the afkIncome multiplier. Returns (items, new progress).
function WorkerLogic.produce(progress: number, seconds: number, secondsPerItem: number, rate: number): (number, number)
	if seconds <= 0 or secondsPerItem <= 0 or rate <= 0 then
		return 0, progress
	end
	local total = progress + seconds * rate / secondsPerItem
	local count = math.floor(total)
	return count, total - count
end

-- Offline work time: the time away (at most `cap` seconds back from `now`) counted at `rate`,
-- daytime only (workers sleep at night). `daySecondsBetween(from, to)` comes from Shared/Time/DayNight.
function WorkerLogic.offlineSeconds(
	now: number,
	lastSeen: number,
	cap: number,
	rate: number,
	daySecondsBetween: (number, number) -> number
): number
	if lastSeen <= 0 or now <= lastSeen then
		return 0
	end
	local from = math.max(lastSeen, now - cap)
	return daySecondsBetween(from, now) * rate
end

-- Items one worker made offline.
function WorkerLogic.offlineItems(daySeconds: number, secondsPerItem: number): number
	if secondsPerItem <= 0 then
		return 0
	end
	return math.floor(daySeconds / secondsPerItem)
end

-- Where worker finds go: the empire's warehouse once it has one (level 1+), else the house.
function WorkerLogic.destination(empireLevel: number): "empire" | "house"
	return if empireLevel >= 1 then "empire" else "house"
end

-- Workers sleep at night unless the owner has worker coffee running.
function WorkerLogic.working(isNight: boolean, coffeeSeconds: number): boolean
	return not isNight or coffeeSeconds > 0
end

-- How many workers this house can hold (the extra-rooms Game Pass adds `extra`).
function WorkerLogic.maxWorkers(rooms: number, hasExtraRooms: boolean, extra: number, priceSlots: number): number
	return math.min(rooms + (if hasExtraRooms then extra else 0), priceSlots)
end

return WorkerLogic
