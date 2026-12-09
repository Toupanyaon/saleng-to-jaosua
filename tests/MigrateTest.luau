--!strict
local Migrate = require("../src/shared/Data/Migrate")

local tiers: { [string]: number } = { saleng = 1, motorSaleng = 2, pickup = 3, sixWheeler = 4, tenWheeler = 5 }
local function tierOf(id: string): number
	return tiers[id] or 1
end

-- A version-1 save with a pickup gets both new zones and skips the tutorial.
local veteran: any = { DataVersion = 1, Vehicle = "pickup", TotalDigs = 120, Cash = 500 }
assert(Migrate.run(veteran, tierOf) == 1, "should report the starting version")
assert(veteran.DataVersion == 2, "version should become 2")
assert(
	veteran.UnlockedZones.community and veteran.UnlockedZones.nightMarket and veteran.UnlockedZones.temple,
	"pickup owners keep access to both new zones"
)
assert(veteran.TutorialStep == 99, "players who already dug skip the tutorial")
assert(veteran.Cash == 500, "existing fields are untouched")

local motor: any = { DataVersion = 1, Vehicle = "motorSaleng", TotalDigs = 3 }
Migrate.run(motor, tierOf)
assert(motor.UnlockedZones.nightMarket and not motor.UnlockedZones.temple, "motor saleng unlocks only the night market")

local fresh: any = { DataVersion = 1, Vehicle = "saleng", TotalDigs = 0 }
Migrate.run(fresh, tierOf)
assert(fresh.UnlockedZones.community and not fresh.UnlockedZones.nightMarket, "a fresh saleng only has the community")
assert(fresh.TutorialStep == nil, "a brand-new player keeps the tutorial (template default)")

-- Running again is a no-op.
local before = veteran.UnlockedZones
assert(
	Migrate.run(veteran, tierOf) == 2 and veteran.UnlockedZones == before,
	"migrating a version-2 save changes nothing"
)

return nil
