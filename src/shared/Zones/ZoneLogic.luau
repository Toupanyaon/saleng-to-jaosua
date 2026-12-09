--!strict
-- Zone unlock rules. Pure module (no Roblox APIs, no requires) so Lune can test it: the caller
-- passes the zone definition and a function that turns a vehicle id into its tier number.

export type ZoneLike = { id: string, cost: number, requiresVehicle: string? }

local ZoneLogic = {}

-- Why a player can't unlock a zone yet, or nil if they can.
-- Reasons: "unknown", "owned", "vehicle", "cash".
function ZoneLogic.blocker(
	zone: ZoneLike?,
	unlocked: { [string]: boolean },
	vehicleId: string,
	cash: number,
	tierOf: (string) -> number?
): string?
	if not zone then
		return "unknown"
	end
	if unlocked[zone.id] or zone.cost <= 0 and zone.requiresVehicle == nil then
		return "owned"
	end
	if zone.requiresVehicle then
		local need = tierOf(zone.requiresVehicle)
		local have = tierOf(vehicleId)
		if need == nil or have == nil or have < need then
			return "vehicle"
		end
	end
	if cash < zone.cost then
		return "cash"
	end
	return nil
end

-- Whether a player may be in (or use things in) a zone.
function ZoneLogic.canEnter(zone: ZoneLike?, unlocked: { [string]: boolean }): boolean
	if not zone then
		return true -- outside every zone volume
	end
	return unlocked[zone.id] == true or (zone.cost <= 0 and zone.requiresVehicle == nil)
end

-- Comma-joined sorted ids, for a Player attribute.
function ZoneLogic.encode(unlocked: { [string]: boolean }): string
	local ids = {}
	for id, has in unlocked do
		if has then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return table.concat(ids, ",")
end

return ZoneLogic
