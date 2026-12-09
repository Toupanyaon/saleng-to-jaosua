--!strict
-- Cargo is a list of item ids the player is carrying. These helpers are the only code that
-- changes it, so capacity rules live in one place.
-- Pure module (no Roblox APIs) so Lune can test it.

local CargoLogic = {}

function CargoLogic.freeSpace(cargo: { string }, capacity: number): number
	return math.max(capacity - #cargo, 0)
end

-- Adds one item if there is room. Returns whether it was added.
function CargoLogic.add(cargo: { string }, itemId: string, capacity: number): boolean
	if #cargo >= capacity then
		return false
	end
	table.insert(cargo, itemId)
	return true
end

-- Sum of base values. Unknown ids are worth 0 (an item removed from config can't crash a sale).
function CargoLogic.totalValue(cargo: { string }, valueOf: (string) -> number?): number
	local total = 0
	for _, itemId in cargo do
		total += valueOf(itemId) or 0
	end
	return total
end

-- Sells only the items `priceOf` accepts (non-nil price) and keeps the rest, in their order.
-- Returns (items sold, total price of the sold items).
function CargoLogic.sellAccepted(cargo: { string }, priceOf: (string) -> number?): (number, number)
	local kept = {}
	local sold, total = 0, 0
	for _, itemId in cargo do
		local price = priceOf(itemId)
		if price then
			sold += 1
			total += price
		else
			table.insert(kept, itemId)
		end
	end
	table.clear(cargo)
	for i, itemId in kept do
		cargo[i] = itemId
	end
	return sold, total
end

-- Sells up to `wanted[itemId]` of each item, only where `priceOf` gives a price. Everything else
-- stays in the cargo, in order. Asking for more than the player has just sells what they have.
-- Returns (items sold, total price of the sold items, how many of each item were sold).
-- Selling from two places (bag first, then vehicle): pass the third result to `subtract` to get
-- what is still wanted from the second place.
function CargoLogic.sellSelected(
	cargo: { string },
	wanted: { [string]: number },
	priceOf: (string) -> number?
): (number, number, { [string]: number })
	local remaining: { [string]: number } = {}
	for itemId, count in wanted do
		remaining[itemId] = math.max(math.floor(count), 0)
	end
	local kept = {}
	local soldById: { [string]: number } = {}
	local sold, total = 0, 0
	for _, itemId in cargo do
		local want = remaining[itemId]
		local price = if want and want > 0 then priceOf(itemId) else nil
		if price then
			sold += 1
			total += price
			remaining[itemId] = want - 1
			soldById[itemId] = (soldById[itemId] or 0) + 1
		else
			table.insert(kept, itemId)
		end
	end
	table.clear(cargo)
	for i, itemId in kept do
		cargo[i] = itemId
	end
	return sold, total, soldById
end

-- wanted minus already-sold counts, never below zero.
function CargoLogic.subtract(wanted: { [string]: number }, sold: { [string]: number }): { [string]: number }
	local left: { [string]: number } = {}
	for itemId, count in wanted do
		local rest = math.floor(count) - (sold[itemId] or 0)
		if rest > 0 then
			left[itemId] = rest
		end
	end
	return left
end

-- Moves as many items as fit from `from` into `to` (bag -> vehicle). Returns how many moved.
function CargoLogic.transfer(from: { string }, to: { string }, toCapacity: number): number
	local moved = 0
	while #from > 0 and #to < toCapacity do
		table.insert(to, table.remove(from, 1) :: string)
		moved += 1
	end
	return moved
end

-- Removes up to `count` copies of one item. Returns how many were removed.
function CargoLogic.takeItems(cargo: { string }, itemId: string, count: number): number
	local removed = 0
	local i = 1
	while i <= #cargo and removed < count do
		if cargo[i] == itemId then
			table.remove(cargo, i)
			removed += 1
		else
			i += 1
		end
	end
	return removed
end

-- Sums two count tables (bag + vehicle) for display.
function CargoLogic.mergeCounts(a: { [string]: number }, b: { [string]: number }): { [string]: number }
	local merged = table.clone(a)
	for itemId, count in b do
		merged[itemId] = (merged[itemId] or 0) + count
	end
	return merged
end

function CargoLogic.countById(cargo: { string }): { [string]: number }
	local counts: { [string]: number } = {}
	for _, itemId in cargo do
		counts[itemId] = (counts[itemId] or 0) + 1
	end
	return counts
end

-- Compact text for a Player attribute: "can:3,copperWire:1" (sorted, so it only changes when the
-- contents change). Item ids never contain ":" or ",".
function CargoLogic.encodeCounts(cargo: { string }): string
	local counts = CargoLogic.countById(cargo)
	local ids = {}
	for itemId in counts do
		table.insert(ids, itemId)
	end
	table.sort(ids)
	local parts = table.create(#ids)
	for i, itemId in ids do
		parts[i] = itemId .. ":" .. counts[itemId]
	end
	return table.concat(parts, ",")
end

function CargoLogic.decodeCounts(text: string): { [string]: number }
	local counts: { [string]: number } = {}
	for itemId, count in string.gmatch(text, "([^:,]+):(%d+)") do
		counts[itemId] = tonumber(count) :: number
	end
	return counts
end

-- Removes one random item and returns its id, or nil if the cargo is empty.
function CargoLogic.takeRandom(cargo: { string }, rand: () -> number): string?
	local count = #cargo
	if count == 0 then
		return nil
	end
	local index = math.clamp(math.floor(rand() * count) + 1, 1, count)
	-- Swap with the last element then pop: O(1), order doesn't matter for cargo.
	local itemId = cargo[index]
	cargo[index] = cargo[count]
	cargo[count] = nil
	return itemId
end

return CargoLogic
