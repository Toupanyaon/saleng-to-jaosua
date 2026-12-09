--!strict
-- Player data migrations. ProfileStore's Reconcile() already fills new fields from the template;
-- these functions fix up meaning for older saves. Never delete or repurpose an existing field.
-- Pure module (no Roblox APIs, no requires) so Lune can test it: the caller passes the vehicle
-- tier lookup.

local Migrate = {}

Migrate.CURRENT_VERSION = 2

-- Zones an existing vehicle already proves the player could reach before zones existed.
-- vehicleTier: 1 = saleng, 2 = motorSaleng, 3 = pickup, ...
local function zonesForTier(vehicleTier: number): { string }
	if vehicleTier >= 3 then
		return { "nightMarket", "temple" }
	elseif vehicleTier >= 2 then
		return { "nightMarket" }
	end
	return {}
end

-- Brings `data` up to CURRENT_VERSION in place. Returns the version it started at.
-- `tierOf` maps a vehicle id to its 1-based tier (unknown ids -> 1).
function Migrate.run(data: any, tierOf: (string) -> number): number
	local from = if type(data.DataVersion) == "number" then data.DataVersion else 1

	if from < 2 then
		data.UnlockedZones = data.UnlockedZones or {}
		data.UnlockedZones.community = true
		for _, zoneId in zonesForTier(tierOf(data.Vehicle or "")) do
			data.UnlockedZones[zoneId] = true
		end
		-- Veterans skip the tutorial: they already know the loop.
		if type(data.TotalDigs) == "number" and data.TotalDigs > 0 then
			data.TutorialStep = 99
		end
		data.DataVersion = 2
	end

	return from
end

return Migrate
