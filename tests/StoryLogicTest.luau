--!strict
local Buyers = require("../src/shared/Config/Buyers")
local Cosmetics = require("../src/shared/Config/Cosmetics")
local Items = require("../src/shared/Config/Items")
local LootTables = require("../src/shared/Config/LootTables")
local Sounds = require("../src/shared/Config/Sounds")
local Story = require("../src/shared/Config/Story")
local StoryLogic = require("../src/shared/Story/StoryLogic")
local Villagers = require("../src/shared/Config/Villagers")
local Zones = require("../src/shared/Config/Zones")

-- Config: six chapters, every step and scene points at things that exist.
assert(#Story.chapters == 6, "six chapters")
local KINDS = {
	scene = true,
	talk = true,
	dig = true,
	deliver = true,
	find = true,
	chase = true,
	storyPile = true,
	deliverByVehicle = true,
	empire = true,
	workers = true,
	workerItems = true,
}
local markers: { [string]: boolean } = {}
for name in Story.MAP_MARKERS do
	markers[name] = true
end
for name in Story.PLOT_MARKERS do
	markers[name] = true
end
for i, chapter in Story.chapters do
	assert(chapter.id == i, "chapter ids in order")
	assert(Villagers.byId[chapter.villager], chapter.title .. ": villager")
	if chapter.start.kind == "zone" then
		local zone = (chapter.start :: any).zone
		assert(Zones.byId[zone], chapter.title .. ": start zone " .. zone)
	end
	for _, step in chapter.steps do
		local label = chapter.title .. " " .. step.kind
		assert(KINDS[step.kind], label .. ": kind")
		assert(#step.text > 0, label .. ": text")
		if step.kind == "scene" then
			assert(step.scene and Story.scenes[step.scene], label .. ": scene " .. tostring(step.scene))
		end
		if step.villager then
			assert(Villagers.byId[step.villager], label .. ": villager")
		end
		if step.item then
			assert(Items.byId[step.item], label .. ": item " .. step.item)
		end
		if step.minRarity then
			assert(Items.RARITY_ORDER[step.minRarity], label .. ": rarity")
		end
		if step.kind == "storyPile" then
			assert(step.marker and markers[step.marker], label .. ": marker")
			assert(step.pileType and LootTables.piles[step.pileType], label .. ": pile type")
		end
		if step.kind == "deliverByVehicle" then
			assert(step.buyer and Buyers.byId[step.buyer], label .. ": buyer")
		end
	end
	if chapter.reward.title then
		local title = Cosmetics.byId[chapter.reward.title]
		assert(title and title.kind == "title" and not title.buyable, chapter.title .. ": reward title")
	end
	if chapter.reward.paint then
		local paint = Cosmetics.byId[chapter.reward.paint]
		assert(paint and paint.kind == "paint" and not paint.buyable, chapter.title .. ": reward paint")
	end
end
local ACTORS = {
	player = true,
	siaNong = true,
	aiTee = true,
	foreman = true,
	taPiak = true,
	jeMuay = true,
	uncleLek = true,
	siaCar = true,
	paper = true,
	scroll = true,
	neonSign = true,
	lamp = true,
	mapPiece = true,
	chest = true,
}
for id, scene in Story.scenes do
	assert(markers[scene.anchor], id .. ": anchor marker")
	for n, command in scene.commands do
		local label = id .. " #" .. n
		if command.actor then
			assert(ACTORS[command.actor], label .. ": actor " .. command.actor)
		end
		for _, name in { command.spawn, command.moveTo, command.face, command.at } do
			assert(markers[name], label .. ": marker " .. tostring(name))
		end
		if command.cam then
			assert(markers[command.cam.to.at] and markers[command.cam.to.look or command.cam.to.at], label .. ": cam")
		end
		if command.say then
			assert(Story.speakers[command.say] and command.text and #command.text > 0, label .. ": line")
		end
		if command.sound then
			assert(Sounds.tracks[command.sound], label .. ": sound " .. command.sound)
		end
	end
end
for _, name in Story.CHASE_ROUTE do
	assert(Story.MAP_MARKERS[name], "chase marker " .. name)
end

local facts: StoryLogic.Facts = { tutorialDone = false, zones = { community = true }, empireLevel = 0, workers = 0 }

-- Starting: chapter 1 opens when the tutorial is done.
local state = StoryLogic.newState()
assert(not StoryLogic.normalize(state, facts) and state.Chapter == 0, "no story during the tutorial")
facts.tutorialDone = true
assert(StoryLogic.normalize(state, facts) and state.Chapter == 1 and state.Step == 1, "tutorial done -> chapter 1")
assert(StoryLogic.isReady(Story.chapters[1], facts), "chapter 1 ready")
assert(not StoryLogic.isReady(Story.chapters[2], facts), "chapter 2 needs the night market")
facts.zones.nightMarket = true
assert(StoryLogic.isReady(Story.chapters[2], facts), "night market open -> chapter 2 ready")
assert(not StoryLogic.isReady(Story.chapters[4], facts), "chapter 4 needs the yard")
facts.empireLevel = 1
assert(StoryLogic.isReady(Story.chapters[4], facts), "yard -> chapter 4 ready")
assert(not StoryLogic.isReady(Story.chapters[6], facts), "chapter 6 needs the tycoon tower")

-- The gold "!": chapter 1's opening scene waits on ตาเปี๊ยก.
local chapter, step = StoryLogic.current(Story.chapters, state)
assert(chapter and step and step.kind == "scene", "chapter 1 opens with a scene")
assert(StoryLogic.markedVillager(chapter, step, 1) == "taPiak", "opening scene marks ตาเปี๊ยก")
assert(StoryLogic.isOpeningScene(step, 1), "the player starts it")

-- Each step kind.
local ranks = Items.RARITY_ORDER
local function feed(s: any, event: StoryLogic.Event, times: number): (number, boolean)
	local progress, done = 0, false
	for _ = 1, times do
		progress, done = StoryLogic.onEvent(s, progress, event, ranks)
	end
	return progress, done
end
local ch1 = Story.chapters[1].steps
local p, done = feed(ch1[2], { kind = "dig" }, 29)
assert(p == 29 and not done, "29 digs")
p, done = StoryLogic.onEvent(ch1[2], p, { kind = "dig" }, ranks)
assert(p == 30 and done, "30 digs done")
_, done = StoryLogic.onEvent(ch1[3], 0, { kind = "find", itemId = "x", rank = ranks.Uncommon }, ranks)
assert(not done, "an uncommon is not rare")
_, done = StoryLogic.onEvent(ch1[3], 0, { kind = "find", itemId = "x", rank = ranks.Epic }, ranks)
assert(done, "an epic is rare or better")
_, done = StoryLogic.onEvent(ch1[3], 0, { kind = "dig" }, ranks)
assert(not done, "digs don't finish a find")

-- Chapter 2: the neon sign only counts at night, and is guaranteed after 25 night digs there.
local find = Story.chapters[2].steps[3]
_, done = StoryLogic.onEvent(find, 0, { kind = "find", itemId = "neonSign", night = false }, ranks)
assert(not done, "a neon sign found in the day doesn't count")
_, done = StoryLogic.onEvent(find, 0, { kind = "find", itemId = "neonSign", night = true }, ranks)
assert(done, "a neon sign at night counts")
local given: string? = nil
p = 0
for _ = 1, 25 do
	given, p = StoryLogic.pityRoll(find, p, "nightMarket", true)
	assert(given == nil, "no guarantee within 25 night digs")
end
assert(p == 25, "25 night digs counted")
given, p = StoryLogic.pityRoll(find, p, "nightMarket", true)
assert(given == "neonSign" and p == 25, "the 26th night dig gives the sign")
assert(select(2, StoryLogic.pityRoll(find, 3, "nightMarket", false)) == 3, "day digs don't count")
assert(select(2, StoryLogic.pityRoll(find, 3, "community", true)) == 3, "other zones don't")
assert(StoryLogic.pityRoll(ch1[3], 99, "nightMarket", true) == nil, "other finds have no guarantee")

-- Secret piles, worker items.
p, done = feed(Story.chapters[3].steps[3], { kind = "storyDig" }, 5)
assert(p == 5 and done, "five digs at the tree")
p, done = feed(Story.chapters[4].steps[3], { kind = "workerItems", count = 150 }, 1)
assert(p == 150 and not done, "150 worker items")
p, done = StoryLogic.onEvent(Story.chapters[4].steps[3], p, { kind = "workerItems", count = 60 }, ranks)
assert(done, "200 worker items done")
assert(
	StoryLogic.passiveDone(
		Story.chapters[4].steps[2],
		{ tutorialDone = true, zones = {}, empireLevel = 1, workers = 3 }
	),
	"3 workers"
)
assert(
	not StoryLogic.passiveDone(
		Story.chapters[4].steps[2],
		{ tutorialDone = true, zones = {}, empireLevel = 1, workers = 2 }
	),
	"2 workers"
)

-- Chapter 5: copper coils sold at the factory, within one game day.
local sell = Story.chapters[5].steps[2]
local s5 = StoryLogic.newState()
s5.Chapter, s5.Step, s5.StepDay = 5, 2, 100
assert(not StoryLogic.checkDay(sell, s5, 100), "same day")
s5.Progress = StoryLogic.onEvent(
	sell,
	s5.Progress,
	{ kind = "sell", buyerId = "factoryBuyer", sold = { copperCoil = 6, plasticPellets = 4 } },
	ranks
)
assert(s5.Progress == 6, "six coils counted")
assert(
	StoryLogic.onEvent(sell, s5.Progress, { kind = "sell", buyerId = "scrapShop", sold = { copperCoil = 4 } }, ranks)
		== 6,
	"other shops don't count"
)
assert(StoryLogic.checkDay(sell, s5, 101) and s5.Progress == 0 and s5.StepDay == 101, "next day: the count restarts")
assert(not StoryLogic.checkDay(sell, s5, 101), "only once")
p, done = StoryLogic.onEvent(sell, 6, { kind = "sell", buyerId = "factoryBuyer", sold = { copperCoil = 4 } }, ranks)
assert(p == 10 and done, "ten coils in a day")
assert(not StoryLogic.checkDay(ch1[2], s5, 999), "other steps ignore days")

-- Advancing through a chapter and on to the next.
local walk = StoryLogic.newState()
walk.Chapter = 1
for i = 1, #Story.chapters[1].steps - 1 do
	assert(StoryLogic.advance(walk, Story.chapters, 7) == nil and walk.Step == i + 1, "next step")
end
walk.Progress = 3
assert(StoryLogic.advance(walk, Story.chapters, 7) == 1, "chapter 1 finished")
assert(walk.Chapter == 2 and walk.Step == 1 and walk.Progress == 0 and walk.StepDay == 7, "on to chapter 2")
walk.Chapter, walk.Step = 6, #Story.chapters[6].steps
assert(StoryLogic.defersEnding(walk), "chapter 6 holds the old ending")
assert(StoryLogic.advance(walk, Story.chapters, 7) == 6 and walk.Chapter == Story.FINAL_CHAPTER, "story over")
assert(not StoryLogic.defersEnding(walk), "not after the story")
assert(select(1, StoryLogic.current(Story.chapters, walk)) == nil, "nothing to do")
assert(StoryLogic.advance(walk, Story.chapters, 7) == nil, "advancing past the end does nothing")

-- Players who already had the tycoon tower saw the old ending; chapter 6 still holds it for others.
local veteran = StoryLogic.newState()
veteran.Chapter = 1
assert(StoryLogic.markOldEnding(veteran, 5, 5) and veteran.SeenScenes.ending, "old tycoon: ending seen")
local waiting = StoryLogic.newState()
waiting.Chapter = 6
assert(not StoryLogic.markOldEnding(waiting, 5, 5), "chapter 6 waiting: ending still to come")
assert(not StoryLogic.markOldEnding(StoryLogic.newState(), 4, 5), "not at the top yet")

-- Talk/deliver steps mark their villager; later scenes mark nobody (they play by themselves).
assert(StoryLogic.markedVillager(Story.chapters[2], Story.chapters[2].steps[4], 4) == "jeMuay", "deliver marks")
assert(StoryLogic.markedVillager(Story.chapters[1], ch1[5], 5) == nil, "a closing scene marks nobody")
assert(not StoryLogic.isOpeningScene(ch1[5], 5), "closing scenes play by themselves")

-- Funnel numbers run on across chapters; names fill in.
assert(StoryLogic.funnelIndex(Story.chapters, 1, 1) == 1, "first step")
assert(StoryLogic.funnelIndex(Story.chapters, 2, 1) == #ch1 + 1, "chapter 2 continues")
assert(StoryLogic.fill("{player}: ไป!", "Ann") == "Ann: ไป!", "name filled")
assert(StoryLogic.fill("100%", "x") == "100%", "no name, no change")

-- The chase loop: a 10x10 square at speed 1.
local square = { { 0, 0 }, { 10, 0 }, { 10, 10 }, { 0, 10 } }
local x, z = StoryLogic.loopAt(square, 1, 15)
assert(x == 10 and z == 5, "halfway up the second side")
x, z = StoryLogic.loopAt(square, 1, 55)
assert(x == 10 and z == 5, "loops around")
assert(StoryLogic.wasNear(square, 1, 15, 2, 0.5, 10, 4, 1.5), "near now")
assert(StoryLogic.wasNear(square, 1, 15, 2, 0.5, 10, 3, 0.6), "near a moment ago")
assert(not StoryLogic.wasNear(square, 1, 15, 2, 0.5, 0, 10, 3), "far")

return nil
