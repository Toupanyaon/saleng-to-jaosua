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
-- Returns (items sold, total price of the sold items).
function CargoLogic.sellSelected(
	cargo: { string },
	wanted: { [string]: number },
	priceOf: (string) -> number?
): (number, number)
	local remaining: { [string]: number } = {}
	for itemId, count in wanted do
		remaining[itemId] = math.max(math.floor(count), 0)
	end
	local kept = {}
	local sold, total = 0, 0
	for _, itemId in cargo do
		local want = remaining[itemId]
		local price = if want and want > 0 then priceOf(itemId) else nil
		if price then
			sold += 1
			total += price
			remaining[itemId] = want - 1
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
