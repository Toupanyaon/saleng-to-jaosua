--!strict
-- Villager rules (round 3, S3): friendship levels, picking and counting requests, perks, and
-- where a walking villager is at a given time. Pure: no Roblox APIs and no requires; config
-- tables come in as arguments (see Config/Villagers).

export type State = {
	Points: number,
	RequestId: string?,
	RequestProgress: number,
	CooldownUntil: number,
	LastRequestId: string?,
}

export type Request = {
	id: string,
	villager: string,
	kind: string,
	target: number,
	item: string?,
	pileType: string?,
	buyer: string?,
	night: boolean?,
	zone: string?,
}

-- Something the player did that a request may count.
export type Event = {
	kind: string, -- "dig" | "sell" | "find"
	pileType: string?,
	lucky: boolean?,
	combo: number?,
	buyer: string?,
	amount: number?,
	night: boolean?,
	rare: boolean?, -- find: Rare or better
}

export type Point = { x: number, y: number, z: number }

local VillagerLogic = {}

function VillagerLogic.newState(): State
	return { Points = 0, RequestProgress = 0, CooldownUntil = 0 }
end

-- Friendship level 0..#levelPoints for a point total.
function VillagerLogic.level(points: number, levelPoints: { number }): number
	local level = 0
	for i, needed in levelPoints do
		if points >= needed then
			level = i
		end
	end
	return level
end

-- Points needed for the next level, or nil at the top.
function VillagerLogic.nextLevelPoints(points: number, levelPoints: { number }): number?
	for _, needed in levelPoints do
		if points < needed then
			return needed
		end
	end
	return nil
end

-- Friendship level with one villager from the saved Villagers table (missing = 0).
function VillagerLogic.levelIn(states: { [string]: State }?, villagerId: string, levelPoints: { number }): number
	local state = states and states[villagerId]
	return if state then VillagerLogic.level(state.Points, levelPoints) else 0
end

-- True if the villager can offer a new request now (none held, cooldown over).
function VillagerLogic.canOffer(state: State, now: number): boolean
	return state.RequestId == nil and now >= state.CooldownUntil
end

-- The villager's requests the player can do (zone unlocked), without the last one given when
-- there is another choice.
function VillagerLogic.choices(
	requests: { Request },
	villagerId: string,
	unlocked: { [string]: boolean },
	lastId: string?
): { Request }
	local list = {}
	for _, request in requests do
		if request.villager == villagerId and (request.zone == nil or unlocked[request.zone]) then
			table.insert(list, request)
		end
	end
	if #list > 1 and lastId then
		for i, request in list do
			if request.id == lastId then
				table.remove(list, i)
				break
			end
		end
	end
	return list
end

-- One request picked with `rand()` in [0, 1), or nil if there is none.
function VillagerLogic.pick(choices: { Request }, rand: () -> number): Request?
	if #choices == 0 then
		return nil
	end
	return choices[math.clamp(math.floor(rand() * #choices) + 1, 1, #choices)]
end

-- The request's progress after an event (deliveries count only when handed in).
function VillagerLogic.progress(request: Request, progress: number, event: Event): number
	local kind = request.kind
	local after = progress
	if event.kind == "dig" then
		local counts = kind == "digAny"
			or (kind == "digPile" and event.pileType == request.pileType)
			or (kind == "digLucky" and event.lucky == true)
		if counts then
			after += 1
		elseif kind == "combo" and event.combo then
			after = math.max(after, event.combo)
		end
	elseif event.kind == "sell" then
		if kind == "sellAt" and event.buyer == request.buyer and (not request.night or event.night) then
			after += math.max(event.amount or 0, 0)
		end
	elseif event.kind == "find" then
		if kind == "findRare" and event.rare then
			after += 1
		end
	end
	return math.min(after, request.target)
end

function VillagerLogic.isDone(request: Request, progress: number): boolean
	return progress >= request.target
end

-- Hands in a finished request: +1 point, cooldown starts. Returns (level before, level after).
function VillagerLogic.complete(state: State, now: number, cooldown: number, levelPoints: { number }): (number, number)
	local before = VillagerLogic.level(state.Points, levelPoints)
	state.Points += 1
	state.LastRequestId = state.RequestId
	state.RequestId = nil
	state.RequestProgress = 0
	state.CooldownUntil = now + cooldown
	return before, VillagerLogic.level(state.Points, levelPoints)
end

-- Drops the request without a reward; the cooldown starts.
function VillagerLogic.cancel(state: State, now: number, cooldown: number)
	state.LastRequestId = state.RequestId
	state.RequestId = nil
	state.RequestProgress = 0
	state.CooldownUntil = now + cooldown
end

function VillagerLogic.reward(base: number, tierFactor: number): number
	return math.floor(base * tierFactor)
end

-- What `level` of friendship with each villager gives (numbers from Config/Villagers):
--   uncleLek  afkIncome "add"           level x PERK_AFK
--   auntSri   seconds of combo window   level x PERK_COMBO_WINDOW
--   taPiak    double-dig chance         level x PERK_DOUBLE_CHANCE
--   jeMuay    cash "add" at PERK_SHOPS  level x PERK_NIGHT_SHOP
function VillagerLogic.perk(config: { [string]: any }, villagerId: string, level: number): number
	if villagerId == "uncleLek" then
		return level * config.PERK_AFK
	elseif villagerId == "auntSri" then
		return level * config.PERK_COMBO_WINDOW
	elseif villagerId == "taPiak" then
		return level * config.PERK_DOUBLE_CHANCE
	elseif villagerId == "jeMuay" then
		return level * config.PERK_NIGHT_SHOP
	end
	return 0
end

-- nongBall: where lucky-pile pins show ("none" | "zone" | "all") and extra lucky-pile luck.
function VillagerLogic.pinScope(config: { [string]: any }, level: number): string
	if level >= config.PERK_PIN_ALL_LEVEL then
		return "all"
	elseif level >= 1 then
		return "zone"
	end
	return "none"
end

function VillagerLogic.luckyBonus(config: { [string]: any }, level: number): number
	return if level >= config.PERK_LUCKY_LEVEL then config.PERK_LUCKY_LUCK else 0
end

-- What a level gives, in words for the quest window and the level-up banner ("" at level 0).
function VillagerLogic.perkText(config: { [string]: any }, villagerId: string, level: number): string
	if level <= 0 then
		return ""
	end
	local value = VillagerLogic.perk(config, villagerId, level)
	if villagerId == "uncleLek" then
		return string.format(
			"ลูกน้องทำงานเร็วขึ้น +%d%%",
			math.floor(value * 100 + 0.5)
		)
	elseif villagerId == "auntSri" then
		return string.format("เวลาต่อคอมโบนานขึ้น +%.1f วิ", value)
	elseif villagerId == "taPiak" then
		return string.format("โอกาสคุ้ยเบิ้ล +%d%%", math.floor(value * 100 + 0.5))
	elseif villagerId == "jeMuay" then
		return string.format(
			"ขายร้านของเก่าโบราณและร้านทอง +%d%%",
			math.floor(value * 100 + 0.5)
		)
	elseif villagerId == "nongBall" then
		local text = if VillagerLogic.pinScope(config, level) == "all"
			then "หมุดบอกกองนำโชคทุกโซน"
			else "หมุดบอกกองนำโชคในโซนที่อยู่"
		local bonus = VillagerLogic.luckyBonus(config, level)
		return if bonus > 0 then text .. string.format(" + โชคกองนำโชค +%.1f", bonus) else text
	end
	return ""
end

-- Walking ----------------------------------------------------------------------------------------

-- Length of a closed loop through the points (back to the first).
function VillagerLogic.loopLength(route: { Point }): number
	local total = 0
	for i, a in route do
		local b = route[i % #route + 1]
		total += math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2 + (b.z - a.z) ^ 2)
	end
	return total
end

-- Where a villager walking the closed loop at `speed` is at time `t` (seconds since any fixed
-- start, e.g. the server clock), and the direction it faces (dx, dz). A one-point route stands.
function VillagerLogic.position(route: { Point }, speed: number, t: number): (Point, number, number)
	if #route == 1 then
		return route[1], 0, -1
	end
	local length = VillagerLogic.loopLength(route)
	if length <= 0 then
		return route[1], 0, -1
	end
	local along = (t * speed) % length
	for i, a in route do
		local b = route[i % #route + 1]
		local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
		local segment = math.sqrt(dx * dx + dy * dy + dz * dz)
		if along <= segment and segment > 0 then
			local k = along / segment
			local flat = math.sqrt(dx * dx + dz * dz)
			local fx, fz = if flat > 0 then dx / flat else 0, if flat > 0 then dz / flat else -1
			return { x = a.x + dx * k, y = a.y + dy * k, z = a.z + dz * k }, fx, fz
		end
		along -= segment
	end
	return route[1], 0, -1
end

-- True if (px, pz) was within `range` (flat distance) of the villager at some time in
-- [now - window, now], sampled every `step` seconds.
function VillagerLogic.wasNear(
	route: { Point },
	speed: number,
	now: number,
	window: number,
	step: number,
	px: number,
	pz: number,
	range: number
): boolean
	local t = now
	while t >= now - window do
		local p = VillagerLogic.position(route, speed, t)
		if (p.x - px) ^ 2 + (p.z - pz) ^ 2 <= range * range then
			return true
		end
		t -= step
	end
	return false
end

return VillagerLogic
