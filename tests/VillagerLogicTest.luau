--!strict
local Daily = require("../src/shared/Config/Daily")
local Items = require("../src/shared/Config/Items")
local LootTables = require("../src/shared/Config/LootTables")
local Multipliers = require("../src/shared/Economy/Multipliers")
local Villagers = require("../src/shared/Config/Villagers")
local VillagerLogic = require("../src/shared/Villagers/VillagerLogic")
local Zones = require("../src/shared/Config/Zones")

-- Config: five villagers, four requests each, every item/pile/zone exists.
assert(#Villagers.list == 5, "five villagers")
local counts: { [string]: number } = {}
for _, request in Villagers.requests do
	assert(Villagers.byId[request.villager], request.id .. ": unknown villager")
	counts[request.villager] = (counts[request.villager] or 0) + 1
	assert(request.target > 0, request.id .. ": target")
	if request.kind == "deliver" then
		assert(request.item and Items.byId[request.item], request.id .. ": item")
	elseif request.kind == "digPile" then
		assert(request.pileType and LootTables.piles[request.pileType], request.id .. ": pile type")
	elseif request.kind == "sellAt" then
		assert(request.buyer, request.id .. ": buyer")
	else
		assert(
			request.kind == "digAny"
				or request.kind == "combo"
				or request.kind == "digLucky"
				or request.kind == "findRare",
			request.id .. ": kind " .. request.kind
		)
	end
	assert(request.zone == nil or Zones.byId[request.zone], request.id .. ": zone")
end
for _, villager in Villagers.list do
	assert(counts[villager.id] == 4, villager.id .. ": four requests")
	assert(Zones.byId[villager.zone], villager.id .. ": zone")
	assert(#villager.greeting > 0, villager.id .. ": greeting")
end
assert(Villagers.byId.jeMuay.nightOnly, "jeMuay comes out at night only")
assert(Villagers.REQUEST_BASE_REWARD == 120 and Villagers.REQUEST_COOLDOWN == 300, "reward 120, cooldown 300 s")

-- Levels: 3 / 8 / 15 / 25 / 40 points.
local L = Villagers.LEVEL_POINTS
assert(VillagerLogic.level(0, L) == 0 and VillagerLogic.level(2, L) == 0, "level 0")
assert(VillagerLogic.level(3, L) == 1 and VillagerLogic.level(7, L) == 1, "level 1 at 3")
assert(VillagerLogic.level(8, L) == 2 and VillagerLogic.level(15, L) == 3, "levels 2, 3")
assert(VillagerLogic.level(25, L) == 4 and VillagerLogic.level(40, L) == 5 and VillagerLogic.level(99, L) == 5, "4, 5")
assert(VillagerLogic.nextLevelPoints(0, L) == 3 and VillagerLogic.nextLevelPoints(39, L) == 40, "next level")
assert(VillagerLogic.nextLevelPoints(40, L) == nil, "no level after 5")

-- Picking: only unlocked zones, never the last one again, random over the rest.
local communityOnly = { community = true }
local sri = VillagerLogic.choices(Villagers.requests, "auntSri", communityOnly, nil)
assert(#sri == 3, "the tiffin request needs the temple")
for _, r in sri do
	assert(r.id ~= "sriTiffin", "no tiffin before the temple")
end
local all = { community = true, nightMarket = true, temple = true }
assert(#VillagerLogic.choices(Villagers.requests, "auntSri", all, nil) == 4, "all four with every zone")
local noRepeat = VillagerLogic.choices(Villagers.requests, "auntSri", all, "sriDig")
assert(#noRepeat == 3, "not the last one")
for _, r in noRepeat do
	assert(r.id ~= "sriDig", "the last request is left out")
end
assert(#VillagerLogic.choices(Villagers.requests, "jeMuay", communityOnly, nil) == 0, "jeMuay needs the night market")
local seen: { [string]: boolean } = {}
local seed = 0
local function rand(): number
	seed = (seed * 1103515245 + 12345) % 2147483648
	return seed / 2147483648
end
for _ = 1, 200 do
	local r = VillagerLogic.pick(noRepeat, rand)
	assert(r, "picked")
	seen[r.id] = true
end
assert(seen.sriGlass and seen.sriTiffin and seen.sriCombo, "every choice comes up")
assert(VillagerLogic.pick({}, rand) == nil, "nothing to pick")

-- Progress per kind.
local function req(id: string): VillagerLogic.Request
	return Villagers.requestById[id] :: any
end
local P = VillagerLogic.progress
assert(P(req("sriDig"), 0, { kind = "dig", pileType = "household" }) == 1, "any dig counts")
assert(P(req("lekElectronics"), 0, { kind = "dig", pileType = "household" }) == 0, "wrong pile")
assert(P(req("lekElectronics"), 4, { kind = "dig", pileType = "electronics" }) == 5, "right pile")
assert(P(req("ballLucky"), 0, { kind = "dig", pileType = "market", lucky = false }) == 0, "not lucky")
assert(P(req("ballLucky"), 2, { kind = "dig", pileType = "market", lucky = true }) == 3, "lucky pile")
assert(P(req("ballTruck"), 0, { kind = "dig", pileType = "truck" }) == 1, "garbage truck")
assert(P(req("sriCombo"), 12, { kind = "dig", combo = 9 }) == 12, "combo keeps the best")
assert(P(req("sriCombo"), 12, { kind = "dig", combo = 25 }) == 20, "combo capped at the target")
assert(P(req("lekRepair"), 0, { kind = "sell", buyer = "scrapShop", amount = 900 }) == 0, "wrong shop")
assert(P(req("lekRepair"), 1500, { kind = "sell", buyer = "repairShop", amount = 900 }) == 2000, "sales add up")
assert(P(req("muayAntique"), 0, { kind = "sell", buyer = "antiqueShop", amount = 3000, night = false }) == 0, "by day")
assert(P(req("muayAntique"), 0, { kind = "sell", buyer = "antiqueShop", amount = 3000, night = true }) == 3000, "night")
assert(P(req("piakRare"), 0, { kind = "find", rare = false }) == 0, "not rare")
assert(P(req("piakRare"), 0, { kind = "find", rare = true }) == 1, "rare find")
assert(P(req("lekSteel"), 0, { kind = "dig", pileType = "electronics" }) == 0, "deliveries count on hand-in")
assert(VillagerLogic.isDone(req("piakRare"), 1) and not VillagerLogic.isDone(req("lekSteel"), 4), "done")

-- Offer, hand in, cooldown, level up.
local state = VillagerLogic.newState()
assert(VillagerLogic.canOffer(state, 1000), "a new villager offers")
state.RequestId = "sriDig"
state.RequestProgress = 30
assert(not VillagerLogic.canOffer(state, 1000), "not while one is held")
state.Points = 2
local before, after = VillagerLogic.complete(state, 1000, Villagers.REQUEST_COOLDOWN, L)
assert(before == 0 and after == 1 and state.Points == 3, "third request: level 1")
assert(state.RequestId == nil and state.RequestProgress == 0 and state.LastRequestId == "sriDig", "cleared")
assert(not VillagerLogic.canOffer(state, 1299) and VillagerLogic.canOffer(state, 1300), "300 s cooldown")
state.RequestId = "sriGlass"
VillagerLogic.cancel(state, 2000, Villagers.REQUEST_COOLDOWN)
assert(state.Points == 3 and state.RequestId == nil and state.CooldownUntil == 2300, "cancel: no point, cooldown")
assert(VillagerLogic.reward(Villagers.REQUEST_BASE_REWARD, Daily.TIER_FACTOR.pickup) == 1200, "120 x tier")

-- Perks per level, and they go through Multipliers as Sources.
assert(math.abs(VillagerLogic.perk(Villagers, "uncleLek", 3) - 0.15) < 1e-9, "uncleLek +0.05/level")
assert(VillagerLogic.perk(Villagers, "auntSri", 4) == 2, "auntSri +0.5 s/level")
assert(math.abs(VillagerLogic.perk(Villagers, "taPiak", 5) - 0.05) < 1e-9, "taPiak +1%/level")
assert(math.abs(VillagerLogic.perk(Villagers, "jeMuay", 2) - 0.04) < 1e-9, "jeMuay +2%/level")
assert(VillagerLogic.perk(Villagers, "nongBall", 5) == 0, "nongBall has no number perk")
assert(VillagerLogic.pinScope(Villagers, 0) == "none" and VillagerLogic.pinScope(Villagers, 2) == "zone", "pins 1-2")
assert(VillagerLogic.pinScope(Villagers, 3) == "all" and VillagerLogic.pinScope(Villagers, 5) == "all", "pins 3+")
assert(VillagerLogic.luckyBonus(Villagers, 4) == 0 and VillagerLogic.luckyBonus(Villagers, 5) == 0.5, "lucky +0.5 at 5")
assert(VillagerLogic.perkText(Villagers, "uncleLek", 0) == "", "no perk at 0")
assert(
	VillagerLogic.perkText(Villagers, "uncleLek", 3)
		== "ลูกน้องทำงานเร็วขึ้น +15%",
	"lek text"
)
assert(
	VillagerLogic.perkText(Villagers, "auntSri", 2)
		== "เวลาต่อคอมโบนานขึ้น +1.0 วิ",
	"sri text"
)
assert(
	VillagerLogic.perkText(Villagers, "nongBall", 1)
		== "หมุดบอกกองนำโชคในโซนที่อยู่",
	"ball 1"
)
assert(
	VillagerLogic.perkText(Villagers, "nongBall", 5)
		== "หมุดบอกกองนำโชคทุกโซน + โชคกองนำโชค +0.5",
	"ball 5"
)
local afk = Multipliers.compute({
	{
		id = "villager:uncleLek",
		stat = "afkIncome",
		kind = "add",
		value = VillagerLogic.perk(Villagers, "uncleLek", 2),
	},
}, "afkIncome")
assert(math.abs(afk - 1.1) < 1e-9, "afkIncome x1.1 at level 2")
local sale = Multipliers.compute({
	{ id = "villager:jeMuay", stat = "cash", kind = "add", value = VillagerLogic.perk(Villagers, "jeMuay", 5) },
}, "cash")
assert(math.abs(sale - 1.1) < 1e-9, "sale x1.1 at level 5")

-- Walking: a square loop of 4 x 10 studs at 6 studs/s is 40 studs long.
local square =
	{ { x = 0, y = 0, z = 0 }, { x = 10, y = 0, z = 0 }, { x = 10, y = 0, z = 10 }, { x = 0, y = 0, z = 10 } }
assert(VillagerLogic.loopLength(square) == 40, "loop length")
local p, fx, fz = VillagerLogic.position(square, 5, 1)
assert(p.x == 5 and p.z == 0 and fx == 1 and fz == 0, "halfway along the first side")
p = VillagerLogic.position(square, 5, 3)
assert(p.x == 10 and p.z == 5, "second side")
p = VillagerLogic.position(square, 5, 9)
assert(p.x == 5 and p.z == 0, "loops around")
local still = VillagerLogic.position({ { x = 3, y = 1, z = 4 } }, 6, 100)
assert(still.x == 3 and still.z == 4, "one point stands still")
-- At t = 100 the walker (speed 5) is at (10, 10); it passed (0, 0) 4 s earlier.
assert(VillagerLogic.wasNear(square, 5, 100, 0, 0.5, 10, 10, 1), "near now")
assert(not VillagerLogic.wasNear(square, 5, 100, 0, 0.5, 0, 0, 1), "not near now")
assert(VillagerLogic.wasNear(square, 5, 100, 5, 0.5, 0, 0, 1), "near a few seconds ago")
