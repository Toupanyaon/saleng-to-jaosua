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
