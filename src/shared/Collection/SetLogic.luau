--!strict
-- Collection-book sets (Config/CollectionSets): which set an item is in, progress, which sets were
-- just finished, and the sale bonus Source for an item.
-- Pure module (no Roblox APIs, no requires) so Lune can test it: pass the config in.

export type SetDef = {
	id: string,
	name: string,
	icon: string,
	title: string,
	items: { string },
	event: boolean?, -- event sets read the event index, not the main index
}

type EventLike = { id: string, name: string, icon: string, items: { { id: string } } }
type Config = { sets: { any }, EVENT_TITLES: { [string]: string } }

local SetLogic = {}

-- Zone sets first, then one set per event that has a title, in the events' order.
function SetLogic.all(config: Config, events: { EventLike }): { SetDef }
	local all: { SetDef } = {}
	for _, set in config.sets do
		table.insert(all, set)
	end
	for _, event in events do
		local title = config.EVENT_TITLES[event.id]
		if title then
			local ids = {}
			for _, item in event.items do
				table.insert(ids, item.id)
			end
			table.insert(all, {
				id = "event:" .. event.id,
				name = event.name,
				icon = event.icon,
				title = title,
				items = ids,
				event = true,
			})
		end
	end
	return all
end

-- itemId -> set id.
function SetLogic.setOfItem(sets: { SetDef }): { [string]: string }
	local map = {}
	for _, set in sets do
		for _, itemId in set.items do
			map[itemId] = set.id
		end
	end
	return map
end

-- (found, total) for one set.
function SetLogic.progress(set: SetDef, found: { [string]: boolean }): (number, number)
	local count = 0
	for _, itemId in set.items do
		if found[itemId] then
			count += 1
		end
	end
	return count, #set.items
end

-- Sets that are now complete but not yet in `done`, in order.
function SetLogic.newlyDone(
	sets: { SetDef },
	found: { [string]: boolean },
	eventFound: { [string]: boolean },
	done: { [string]: boolean }
): { SetDef }
	local fresh = {}
	for _, set in sets do
		if not done[set.id] and #set.items > 0 then
			local count, total = SetLogic.progress(set, if set.event then eventFound else found)
			if count == total then
				table.insert(fresh, set)
			end
		end
	end
	return fresh
end

-- The extra cash Source for selling this item, if its set is done (empty otherwise).
function SetLogic.saleSources(
	itemId: string,
	setOf: { [string]: string },
	done: { [string]: boolean },
	bonus: number
): { { id: string, stat: "cash", kind: "add", value: number } }
	local setId = setOf[itemId]
	if setId and done[setId] then
		return { { id = "set:" .. setId, stat = "cash", kind = "add", value = bonus } }
	end
	return {}
end

return SetLogic
