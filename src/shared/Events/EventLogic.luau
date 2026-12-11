--!strict
-- When an event runs and what it gives. Pure module (no Roblox APIs, no requires) so Lune can
-- test it: pass in GameDay.fromDate and WeightedTable.pick.

type Dated = { startDate: { number }, endDate: { number } }
type FromDate = (number, number, number) -> number

local EventLogic = {}

-- "soon" | "on" | "over" on this game day, and how many days are left after it ("on" only).
function EventLogic.status(event: Dated, day: number, fromDate: FromDate): (string, number)
	local first = fromDate(event.startDate[1], event.startDate[2], event.startDate[3])
	local last = fromDate(event.endDate[1], event.endDate[2], event.endDate[3])
	if day < first then
		return "soon", 0
	elseif day > last then
		return "over", 0
	end
	return "on", last - day
end

-- The event running on this game day, if any.
function EventLogic.current<T>(events: { T & Dated }, day: number, fromDate: FromDate): (T & Dated)?
	for _, event in events do
		if EventLogic.status(event, day, fromDate) == "on" then
			return event
		end
	end
	return nil
end

-- One dig during an event: the event item found instead of the normal one, or nil.
function EventLogic.roll<T>(items: { T }, chance: number, rand: () -> number, pick: ({ any }, () -> number) -> any): T?
	if rand() >= chance then
		return nil
	end
	return pick(items, rand)
end

return EventLogic
