--!strict
-- The story's progress (R3 S4): which chapter and step a player is on, when a chapter may start,
-- and how game events move a step along. Config/Story holds the chapters; StoryService gathers
-- the facts and events and saves Data.Story. Pure module (no Roblox APIs, no requires) so Lune can
-- test it: the chapters, rarity ranks and today's day number are passed in.

export type State = {
	Chapter: number, -- 0 = not started, 1..6 = on this chapter, 7 = all done
	Step: number,
	Progress: number,
	SeenScenes: { [string]: boolean },
	StepDay: number?, -- deliverByVehicle: the game day the count started
}

export type Facts = {
	tutorialDone: boolean,
	zones: { [string]: boolean },
	empireLevel: number,
	workers: number,
}

export type Event = {
	kind: "dig" | "find" | "sell" | "workerItems" | "storyDig",
	zone: string?, -- dig
	night: boolean?, -- dig, find
	itemId: string?, -- find
	rank: number?, -- find: the item's rarity rank
	buyerId: string?, -- sell
	sold: { [string]: number }?, -- sell: item id -> count
	count: number?, -- workerItems
}

local StoryLogic = {}

function StoryLogic.newState(): State
	return { Chapter = 0, Step = 1, Progress = 0, SeenScenes = {}, StepDay = 0 }
end

-- The chapter and step the player is on (nil when not started or all done).
function StoryLogic.current(chapters: { any }, state: State): (any?, any?)
	local chapter = chapters[state.Chapter]
	if not chapter then
		return nil, nil
	end
	return chapter, chapter.steps[state.Step]
end

-- May this chapter be played now?
function StoryLogic.isReady(chapter: any, facts: Facts): boolean
	local start = chapter.start
	if start.kind == "tutorial" then
		return facts.tutorialDone
	elseif start.kind == "zone" then
		return facts.zones[start.zone] == true
	elseif start.kind == "empire" then
		return facts.empireLevel >= start.level
	end
	return false
end

-- A player who has finished the tutorial starts chapter 1. Returns true if the state changed.
function StoryLogic.normalize(state: State, facts: Facts): boolean
	if state.Chapter == 0 and facts.tutorialDone then
		state.Chapter = 1
		state.Step = 1
		state.Progress = 0
		return true
	end
	return false
end

-- How many the step needs (1 for steps that are just done or not).
function StoryLogic.target(step: any): number
	if step.kind == "find" or step.kind == "scene" or step.kind == "talk" or step.kind == "chase" then
		return 1
	end
	return step.count or 1
end

-- Steps that are met by what the player has (no event needed): empire level, workers hired.
function StoryLogic.passiveDone(step: any, facts: Facts): boolean
	if step.kind == "empire" then
		return facts.empireLevel >= (step.count or 0)
	elseif step.kind == "workers" then
		return facts.workers >= (step.count or 0)
	end
	return false
end

-- Moves the current step along with one event. Returns (new progress, the step is done).
-- `ranks`: rarity name -> rank (Items.RARITY_ORDER), for "this rarity or better" finds.
function StoryLogic.onEvent(step: any, progress: number, event: Event, ranks: { [string]: number }?): (number, boolean)
	local kind = step.kind
	if (kind == "dig" and event.kind == "dig") or (kind == "storyPile" and event.kind == "storyDig") then
		progress += 1
		return progress, progress >= StoryLogic.target(step)
	elseif kind == "find" then
		if event.kind == "find" then
			if step.night and not event.night then
				return progress, false
			end
			if step.item then
				return progress, event.itemId == step.item
			end
			local need = if step.minRarity and ranks then ranks[step.minRarity] else math.huge
			return progress, (event.rank or 0) >= need
		end
	elseif kind == "deliverByVehicle" and event.kind == "sell" and event.buyerId == step.buyer then
		progress += (event.sold and event.sold[step.item]) or 0
		return progress, progress >= StoryLogic.target(step)
	elseif kind == "workerItems" and event.kind == "workerItems" then
		progress += event.count or 0
		return progress, progress >= StoryLogic.target(step)
	end
	return progress, false
end

-- The find step's guarantee, asked once per normal dig: night digs in `pityZone` count, and once
-- `pityDigs` of them found nothing the next one gives the item. Returns (item to give or nil,
-- new progress).
function StoryLogic.pityRoll(step: any, progress: number, zone: string?, night: boolean): (string?, number)
	if not step or step.kind ~= "find" or not step.item or not step.pityDigs or not night or zone ~= step.pityZone then
		return nil, progress
	end
	if progress >= step.pityDigs then
		return step.item, progress
	end
	return nil, progress + 1
end

-- deliverByVehicle counts within one game day from the step's start. Call before counting a sale
-- and when the day may have changed: a new day restarts the count. Returns true if a count that
-- had started was lost.
function StoryLogic.checkDay(step: any, state: State, today: number): boolean
	if not step or step.kind ~= "deliverByVehicle" or state.StepDay == today then
		return false
	end
	local lost = state.Progress > 0
	state.Progress = 0
	state.StepDay = today
	return lost
end

-- Finishes the current step. Returns the chapter number if that was its last step.
function StoryLogic.advance(state: State, chapters: { any }, today: number): number?
	local chapter = chapters[state.Chapter]
	if not chapter then
		return nil
	end
	state.Progress = 0
	state.StepDay = today
	if state.Step < #chapter.steps then
		state.Step += 1
		return nil
	end
	local finished = state.Chapter
	state.Chapter += 1
	state.Step = 1
	return finished
end

-- Which villager gets the gold "!": the one a talk or delivery step needs, or the chapter's own
-- while its opening scene waits to be watched.
function StoryLogic.markedVillager(chapter: any, step: any, stepIndex: number): string?
	if not chapter or not step then
		return nil
	end
	if step.kind == "talk" or step.kind == "deliver" then
		return step.villager
	elseif step.kind == "scene" and stepIndex == 1 then
		return chapter.villager
	end
	return nil
end

-- Is the step a scene the player starts (the chapter's opening) rather than one that plays right
-- after the step before it?
function StoryLogic.isOpeningScene(step: any, stepIndex: number): boolean
	return step ~= nil and step.kind == "scene" and stepIndex == 1
end

-- The old ending (empire top level) waits while chapter 6 is to be played first.
function StoryLogic.defersEnding(state: State): boolean
	return state.Chapter == 6
end

-- A player already at the empire's top level saw the old ending then (before round 3, or when
-- they built it with the story elsewhere), unless chapter 6 is holding it back. Call on load.
-- Returns true if it marked the ending as seen.
function StoryLogic.markOldEnding(state: State, empireLevel: number, topLevel: number): boolean
	if empireLevel >= topLevel and not state.SeenScenes.ending and state.Chapter ~= 6 then
		state.SeenScenes.ending = true
		return true
	end
	return false
end

-- One number per step across all chapters, for the analytics funnel.
function StoryLogic.funnelIndex(chapters: { any }, chapter: number, step: number): number
	local index = 0
	for i = 1, chapter - 1 do
		index += #chapters[i].steps
	end
	return index + step
end

-- Puts the player's name into a line.
function StoryLogic.fill(text: string, playerName: string): string
	return (string.gsub(text, "{player}", function()
		return playerName
	end))
end

-- Where something is along a closed loop of points at `speed`, `t` seconds after it left the
-- first point (the chase). Returns x, z.
function StoryLogic.loopAt(points: { { number } }, speed: number, t: number): (number, number)
	local n = #points
	if n == 0 then
		return 0, 0
	elseif n == 1 then
		return points[1][1], points[1][2]
	end
	local total = 0
	for i = 1, n do
		local a, b = points[i], points[i % n + 1]
		total += math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
	end
	local d = (speed * t) % total
	for i = 1, n do
		local a, b = points[i], points[i % n + 1]
		local len = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
		if d <= len and len > 0 then
			local f = d / len
			return a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f
		end
		d -= len
	end
	return points[1][1], points[1][2]
end

-- Was the runner within `range` of (px, pz) at any moment of the last `window` seconds?
-- `t`: the runner's time on the loop now.
function StoryLogic.wasNear(
	points: { { number } },
	speed: number,
	t: number,
	window: number,
	step: number,
	px: number,
	pz: number,
	range: number
): boolean
	local back = 0
	while back <= window do
		local x, z = StoryLogic.loopAt(points, speed, math.max(t - back, 0))
		if (x - px) ^ 2 + (z - pz) ^ 2 <= range * range then
			return true
		end
		back += step
	end
	return false
end

return StoryLogic
