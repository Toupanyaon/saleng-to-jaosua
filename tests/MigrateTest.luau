--!strict
local Migrate = require("../src/shared/Data/Migrate")

local tiers: { [string]: number } = { saleng = 1, motorSaleng = 2, pickup = 3, sixWheeler = 4, tenWheeler = 5 }
local function tierOf(id: string): number
	return tiers[id] or 1
end
local rooms = { 1, 2, 4, 6, 10 }

-- A version-1 save with a pickup gets both new zones and skips the tutorial.
local veteran: any = { DataVersion = 1, Vehicle = "pickup", TotalDigs = 120, Cash = 500 }
assert(Migrate.run(veteran, tierOf, rooms) == 1, "should report the starting version")
assert(veteran.DataVersion == Migrate.CURRENT_VERSION, "version should become current")
assert(
	veteran.UnlockedZones.community and veteran.UnlockedZones.nightMarket and veteran.UnlockedZones.temple,
	"pickup owners keep access to both new zones"
)
assert(veteran.TutorialStep == 99, "players who already dug skip the tutorial")
assert(veteran.Cash == 500, "existing fields are untouched")
assert(veteran.Story.Chapter == 1 and veteran.Story.Step == 1, "tutorial done -> chapter 1 can start")

local motor: any = { DataVersion = 1, Vehicle = "motorSaleng", TotalDigs = 3 }
Migrate.run(motor, tierOf, rooms)
assert(motor.UnlockedZones.nightMarket and not motor.UnlockedZones.temple, "motor saleng unlocks only the night market")

local fresh: any = { DataVersion = 1, Vehicle = "saleng", TotalDigs = 0 }
Migrate.run(fresh, tierOf, rooms)
assert(fresh.UnlockedZones.community and not fresh.UnlockedZones.nightMarket, "a fresh saleng only has the community")
assert(fresh.TutorialStep == nil, "a brand-new player keeps the tutorial (template default)")
assert(fresh.Story.Chapter == 0, "no story before the tutorial ends")

-- Running again is a no-op.
local before = veteran.UnlockedZones
assert(
	Migrate.run(veteran, tierOf, rooms) == Migrate.CURRENT_VERSION and veteran.UnlockedZones == before,
	"migrating a current save changes nothing"
)

-- Version 2 -> 3: workers move to the house, which is the smallest one that fits them.
-- (Reconcile has already filled House and Story from the template.)
local function v2(workers: number, tutorial: number): any
	return {
		DataVersion = 2,
		TutorialStep = tutorial,
		Empire = { Level = 3, Workers = workers, Storage = { can = 4 } },
		House = { Level = 0, Workers = 0, Assign = {}, Storage = {}, LastSeen = 0 },
		Story = { Chapter = 0, Step = 1, Progress = 0, SeenScenes = {} },
	}
end
local five = v2(5, 99)
assert(Migrate.run(five, tierOf, rooms) == 2, "starts at version 2")
assert(five.House.Workers == 5, "workers move to the house")
assert(five.House.Level == 3, "5 workers need 6 rooms: detached house (level 3)")
assert(#five.House.Assign == 5 and five.House.Assign[5] == "", "every worker is on automatic")
assert(five.Empire.Workers == 5, "Empire.Workers is kept, not deleted")
assert(five.Empire.Storage.can == 4, "empire storage is untouched")
assert(five.Story.Chapter == 1 and five.Story.Step == 1, "finished tutorial -> chapter 1")

local none = v2(0, 3)
Migrate.run(none, tierOf, rooms)
assert(none.House.Level == 0 and none.House.Workers == 0, "no workers -> the shack")
assert(none.Story.Chapter == 0, "tutorial still running -> story not started")

local one = v2(1, 99)
Migrate.run(one, tierOf, rooms)
assert(one.House.Level == 0, "1 worker fits the shack")
local ten = v2(10, 99)
Migrate.run(ten, tierOf, rooms)
assert(ten.House.Level == 4, "10 workers need the mansion")
local three = v2(3, 99)
Migrate.run(three, tierOf, rooms)
assert(three.House.Level == 2, "3 workers -> shophouse (4 rooms)")

return nil
