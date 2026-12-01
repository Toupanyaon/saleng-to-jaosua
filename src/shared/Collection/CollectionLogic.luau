--!strict
-- The collection book: which items a player has ever found. The server keeps the set in
-- profile Data.Index and publishes it as a Player attribute; the client draws found and missing
-- items grouped by rarity.
-- Pure module (no Roblox APIs, no requires) so Lune can test it.

export type ItemLike = { id: string, rarity: string, value: number }

local CollectionLogic = {}

-- Sorted, comma-joined ids, so the attribute only changes when the set changes.
function CollectionLogic.encode(found: { [string]: boolean }): string
	local ids = {}
	for itemId, isFound in found do
		if isFound then
			table.insert(ids, itemId)
		end
	end
	table.sort(ids)
	return table.concat(ids, ",")
end

function CollectionLogic.decode(text: string): { [string]: boolean }
	local found: { [string]: boolean } = {}
	for itemId in string.gmatch(text, "[^,]+") do
		found[itemId] = true
	end
	return found
end

export type Section = { rarity: string, ids: { string }, found: number }

-- Items grouped by rarity in `rarityOrder` (e.g. Common first), each group sorted by value then id.
-- Also returns (found count, total count) over all items.
function CollectionLogic.sections(
	items: { [string]: ItemLike },
	rarityOrder: { string },
	found: { [string]: boolean }
): ({ Section }, number, number)
	local sections: { Section } = {}
	local totalFound, total = 0, 0
	for _, rarity in rarityOrder do
		local ids = {}
		local foundHere = 0
		for itemId, item in items do
			if item.rarity == rarity then
				table.insert(ids, itemId)
				if found[itemId] then
					foundHere += 1
				end
			end
		end
		table.sort(ids, function(a, b)
			if items[a].value ~= items[b].value then
				return items[a].value < items[b].value
			end
			return a < b
		end)
		if #ids > 0 then
			table.insert(sections, { rarity = rarity, ids = ids, found = foundHere })
			totalFound += foundHere
			total += #ids
		end
	end
	return sections, totalFound, total
end

return CollectionLogic
