--!strict
-- Empire rules: base storage, worker production (online and offline), recipes, upgrades.
-- Storage is a table of item id -> count, saved in Data.Empire.Storage.
-- Pure module (no Roblox APIs, no requires) so Lune can test it.

export type Storage = { [string]: number }
export type RecipeLike = { id: string, inputs: { { id: string, count: number } } }
export type LevelLike = { cost: number, requiresVehicle: string? }

local EmpireLogic = {}

function EmpireLogic.count(storage: Storage): number
	local total = 0
	for _, n in storage do
		total += n
	end
	return total
end

function EmpireLogic.freeSpace(storage: Storage, capacity: number): number
	return math.max(capacity - EmpireLogic.count(storage), 0)
end

-- Adds up to `n` of an item, limited by capacity. Returns how many were added.
function EmpireLogic.add(storage: Storage, itemId: string, n: number, capacity: number): number
	local added = math.min(n, EmpireLogic.freeSpace(storage, capacity))
	if added > 0 then
		storage[itemId] = (storage[itemId] or 0) + added
	end
	return math.max(added, 0)
end

-- Removes up to `n` of an item. Returns how many were removed.
function EmpireLogic.take(storage: Storage, itemId: string, n: number): number
	local removed = math.clamp(n, 0, storage[itemId] or 0)
	local left = (storage[itemId] or 0) - removed
	storage[itemId] = if left > 0 then left else nil
	return removed
end

-- Items finished after `seconds` more work, and the leftover progress (0..1 of an item).
function EmpireLogic.produce(
	progress: number,
	seconds: number,
	workers: number,
	interval: number,
	multiplier: number
): (number, number)
	if workers <= 0 or seconds <= 0 or multiplier <= 0 then
		return 0, progress
	end
	local total = progress + seconds * workers * multiplier / interval
	local items = math.floor(total + 1e-9)
	return items, math.max(total - items, 0)
end

-- Offline time that counts, in seconds of online work. 0 when never seen or the clock went back.
function EmpireLogic.offlineSeconds(now: number, lastSeen: number, cap: number, rate: number): number
	if lastSeen <= 0 then
		return 0
	end
	return math.clamp(now - lastSeen, 0, cap) * rate
end

-- Moves everything that fits from a list (bag or vehicle cargo) into storage, last items first.
-- Returns how many moved.
function EmpireLogic.deposit(from: { string }, storage: Storage, capacity: number): number
	local moved = math.min(#from, EmpireLogic.freeSpace(storage, capacity))
	for _ = 1, moved do
		local itemId = table.remove(from) :: string
		storage[itemId] = (storage[itemId] or 0) + 1
	end
	return moved
end

-- Fills a vehicle from storage, most valuable items first. Returns how many moved.
function EmpireLogic.withdraw(
	storage: Storage,
	to: { string },
	toCapacity: number,
	valueOf: (string) -> number?
): number
	local ids = {}
	for itemId in storage do
		table.insert(ids, itemId)
	end
	table.sort(ids, function(a, b)
		local va, vb = valueOf(a) or 0, valueOf(b) or 0
		if va ~= vb then
			return va > vb
		end
		return a < b
	end)
	local moved = 0
	for _, itemId in ids do
		local n = EmpireLogic.take(storage, itemId, math.max(toCapacity - #to, 0))
		for _ = 1, n do
			table.insert(to, itemId)
		end
		moved += n
	end
	return moved
end

-- Sells everything `priceOf` accepts. Returns (items sold, total price before bonuses).
function EmpireLogic.sell(storage: Storage, priceOf: (string) -> number?): (number, number)
	local sold, total = 0, 0
	for itemId, n in table.clone(storage) do
		local price = priceOf(itemId)
		if price then
			EmpireLogic.take(storage, itemId, n)
			sold += n
			total += price * n
		end
	end
	return sold, total
end

function EmpireLogic.canCraft(storage: Storage, recipe: RecipeLike): boolean
	for _, input in recipe.inputs do
		if (storage[input.id] or 0) < input.count then
			return false
		end
	end
	return true
end

-- Uses the ingredients and adds the result. Returns false (changing nothing) if any is missing.
-- A recipe always uses at least as many items as it makes, so the result always fits.
function EmpireLogic.craft(storage: Storage, recipe: RecipeLike): boolean
	if not EmpireLogic.canCraft(storage, recipe) then
		return false
	end
	for _, input in recipe.inputs do
		EmpireLogic.take(storage, input.id, input.count)
	end
	storage[recipe.id] = (storage[recipe.id] or 0) + 1
	return true
end

-- Why the next level can't be built yet ("max", "vehicle", "cash"), or nil if it can.
function EmpireLogic.upgradeBlocker(
	nextLevel: LevelLike?,
	vehicleId: string,
	cash: number,
	tierOf: (string) -> number?
): string?
	if not nextLevel then
		return "max"
	end
	if nextLevel.requiresVehicle then
		local need, have = tierOf(nextLevel.requiresVehicle), tierOf(vehicleId)
		if need == nil or have == nil or have < need then
			return "vehicle"
		end
	end
	if cash < nextLevel.cost then
		return "cash"
	end
	return nil
end

return EmpireLogic
