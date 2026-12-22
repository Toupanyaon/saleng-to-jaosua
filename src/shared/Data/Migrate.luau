--!strict
-- Player data migrations. ProfileStore's Reconcile() already fills new fields from the template;
-- these functions fix up meaning for older saves. Never delete or repurpose an existing field.
-- Pure module (no Roblox APIs, no requires) so Lune can test it: the caller passes the vehicle
-- tier lookup, the house rooms list (Config/House.roomsList()) and which items are Legendary.

local Migrate = {}

Migrate.CURRENT_VERSION = 4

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
-- `tierOf` maps a vehicle id to its 1-based tier (unknown ids -> 1). `houseRooms[i]` is the worker
-- rooms of house level i - 1. `isLegendary` says whether an item id is Legendary.
function Migrate.run(
	data: any,
	tierOf: (string) -> number,
	houseRooms: { number },
	isLegendary: (string) -> boolean
): number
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

	if from < 3 then
		-- Workers moved from the empire to the house (R3). Empire.Workers stays but nothing reads it.
		local workers = if type(data.Empire) == "table" and type(data.Empire.Workers) == "number"
			then data.Empire.Workers
			else 0
		data.House = data.House or {}
		data.House.Workers = workers
		-- The smallest house that fits them, free.
		local level = #houseRooms - 1
		for i, rooms in houseRooms do
			if rooms >= workers then
				level = i - 1
				break
			end
		end
		data.House.Level = level
		data.House.Assign = data.House.Assign or {}
		for i = #data.House.Assign + 1, workers do
			data.House.Assign[i] = ""
		end
		data.Story = data.Story or { Chapter = 0, Step = 1, Progress = 0, SeenScenes = {} }
		if data.TutorialStep == 99 and (data.Story.Chapter or 0) == 0 then
			data.Story.Chapter = 1
			data.Story.Step = 1
		end
		data.DataVersion = 3
	end

	if from < 4 then
		-- The tutorial gained two steps (the house and the first worker) before its last one (R4).
		if data.TutorialStep == 6 then
			data.TutorialStep = 8
		end
		-- Legendaries found so far: the book only knows which kinds, not how many of each.
		local legendaries = 0
		for itemId, found in data.Index or {} do
			if found == true and isLegendary(itemId) then
				legendaries += 1
			end
		end
		data.Deeds = data.Deeds or {}
		data.Deeds.LegendaryFound = legendaries
		data.DataVersion = 4
	end

	return from
end

return Migrate
