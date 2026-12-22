--!strict
local AchievementLogic = require("../src/shared/Achievements/AchievementLogic")
local Achievements = require("../src/shared/Config/Achievements")
local Cosmetics = require("../src/shared/Config/Cosmetics")
local House = require("../src/shared/Config/House")
local Story = require("../src/shared/Config/Story")
local Upgrades = require("../src/shared/Config/Upgrades")

local tiers = {}
for i, vehicle in Upgrades.vehicles do
	tiers[vehicle.id] = i
end
local function context(overrides: { [string]: any }?): AchievementLogic.Context
	local c: AchievementLogic.Context = {
		stats = {},
		collection = 0,
		collectionTotal = 30,
		zones = 1,
		zonesTotal = 3,
		vehicleTier = 1,
		vehicleTiers = tiers,
		empireLevel = 0,
		streak = 0,
		workers = 0,
		houseLevel = 0,
		bestFriends = 0,
		villagersTotal = 5,
		chaptersDone = 0,
	}
	for k, v in overrides or {} do
		(c :: any)[k] = v
	end
	return c
end

-- Config sanity: unique ids, known stats, a reward for every vehicle, titles that exist and are free.
local seen = {}
for _, a in Achievements.list do
	assert(not seen[a.id], "duplicate achievement id " .. a.id)
	seen[a.id] = true
	if a.kind == "stat" then
		assert(a.stat and Achievements.STATS[a.stat], a.id .. ": unknown stat")
		assert(a.target and a.target >= 1, a.id .. ": needs a target")
	elseif a.kind == "vehicle" then
		assert(a.vehicle and tiers[a.vehicle], a.id .. ": unknown vehicle")
	end
end
for _, vehicle in Upgrades.vehicles do
	assert(Achievements.REWARD_BY_VEHICLE[vehicle.id], "no achievement reward for " .. vehicle.id)
end
assert(#Achievements.TITLES * Achievements.TITLE_EVERY <= #Achievements.list, "every title must be reachable")
for _, titleId in Achievements.TITLES do
	local title = Cosmetics.byId[titleId]
	assert(title and title.kind == "title" and not title.buyable, titleId .. " must be a free title")
end

-- Progress and completion.
local dig = { id = "d", kind = "stat", stat = "digs", target = 100 }
assert(not AchievementLogic.isDone(dig, context({ stats = { digs = 99 } })), "99 of 100")
assert(AchievementLogic.isDone(dig, context({ stats = { digs = 100 } })), "100 of 100")
local book = { id = "b", kind = "collection", target = 0 }
local v, t = AchievementLogic.progress(book, context({ collection = 12 }))
assert(v == 12 and t == 30, "target 0 = the whole book")
assert(AchievementLogic.isDone({ id = "z", kind = "zones" }, context({ zones = 3 })), "all zones")
local car = { id = "c", kind = "vehicle", vehicle = "pickup" }
assert(not AchievementLogic.isDone(car, context({ vehicleTier = tiers.motorSaleng })), "below pickup")
assert(AchievementLogic.isDone(car, context({ vehicleTier = tiers.tenWheeler })), "better vehicles count")

-- Round 3 kinds: workers, house, friends, story.
local worker = { id = "w", kind = "workers", target = 10 }
assert(not AchievementLogic.isDone(worker, context({ workers = 9 })), "9 of 10 workers")
assert(AchievementLogic.isDone(worker, context({ workers = 12 })), "extra rooms count too")
assert(AchievementLogic.isDone({ id = "h", kind = "house", target = 4 }, context({ houseLevel = 4 })), "mansion")
local everyone = { id = "f", kind = "friends", target = 0 }
local fv, ft = AchievementLogic.progress(everyone, context({ bestFriends = 2 }))
assert(fv == 2 and ft == 5, "target 0 = every villager")
assert(AchievementLogic.isDone({ id = "f1", kind = "friends", target = 1 }, context({ bestFriends = 1 })), "one friend")
assert(
	not AchievementLogic.isDone({ id = "s", kind = "story", target = 3 }, context({ chaptersDone = 2 })),
	"chapter 3"
)
-- The real list: nothing new is done for a new player, and every new goal can be reached.
assert(#AchievementLogic.newlyDone(Achievements.list, context(), {}) == 0, "a new player has nothing done")
assert(Achievements.byId.workers10.target :: number <= House.levels[#House.levels].rooms, "10 workers without Robux")
assert(Achievements.byId.mansion.target == House.levels[#House.levels].level, "the mansion is the top house")
assert(Achievements.byId.storyAll.target == #Story.chapters, "every chapter")

-- Only new ones, in list order.
local list = { dig, book, { id = "e", kind = "empire", target = 1 } }
local fresh = AchievementLogic.newlyDone(list, context({ stats = { digs = 500 }, empireLevel = 2 }), { d = true })
assert(#fresh == 1 and fresh[1].id == "e", "already done ones are skipped")

-- Titles every N.
local titles = AchievementLogic.titlesFor(11, { "a", "b", "c" }, 5)
assert(#titles == 2 and titles[2] == "b", "11 done = 2 titles")
assert(#AchievementLogic.titlesFor(4, { "a" }, 5) == 0, "none before 5")
assert(AchievementLogic.reward("pickup", { pickup = 10 }) == 10, "reward by vehicle")
assert(AchievementLogic.reward("nope", { pickup = 10 }) == 0, "unknown vehicle pays nothing")

return nil
