--!strict
-- Achievement rules (Config/Achievements). Pure: no Roblox APIs, no requires; the server builds
-- the Context from player data and passes the config in.

export type Achievement = {
	id: string,
	kind: string,
	stat: string?,
	target: number?,
	vehicle: string?,
}

export type Context = {
	stats: { [string]: number },
	collection: number, -- findable items in the collection book
	collectionTotal: number, -- findable items that exist
	zones: number, -- zones unlocked
	zonesTotal: number,
	vehicleTier: number, -- 1 = first vehicle
	vehicleTiers: { [string]: number }, -- vehicle id -> tier
	empireLevel: number,
	streak: number,
	workers: number, -- hired house workers
	houseLevel: number, -- 0..4
	bestFriends: number, -- villagers at the top friendship level
	villagersTotal: number,
	chaptersDone: number, -- story chapters finished
}

local AchievementLogic = {}

-- How far along an achievement is: current value and the value that completes it.
function AchievementLogic.progress(achievement: Achievement, context: Context): (number, number)
	local kind = achievement.kind
	if kind == "stat" then
		return context.stats[achievement.stat :: string] or 0, achievement.target or 1
	elseif kind == "collection" then
		local target = achievement.target or 0
		return context.collection, if target > 0 then target else context.collectionTotal
	elseif kind == "zones" then
		return context.zones, context.zonesTotal
	elseif kind == "vehicle" then
		return context.vehicleTier, context.vehicleTiers[achievement.vehicle :: string] or math.huge
	elseif kind == "empire" then
		return context.empireLevel, achievement.target or 1
	elseif kind == "streak" then
		return context.streak, achievement.target or 1
	elseif kind == "workers" then
		return context.workers, achievement.target or 1
	elseif kind == "house" then
		return context.houseLevel, achievement.target or 1
	elseif kind == "friends" then
		local target = achievement.target or 0
		return context.bestFriends, if target > 0 then target else context.villagersTotal
	elseif kind == "story" then
		return context.chaptersDone, achievement.target or 1
	end
	return 0, math.huge
end

function AchievementLogic.isDone(achievement: Achievement, context: Context): boolean
	local value, target = AchievementLogic.progress(achievement, context)
	return value >= target
end

-- Achievements completed now that are not in `done` yet, in list order.
function AchievementLogic.newlyDone(
	list: { Achievement },
	context: Context,
	done: { [string]: boolean }
): { Achievement }
	local fresh = {}
	for _, achievement in list do
		if not done[achievement.id] and AchievementLogic.isDone(achievement, context) then
			table.insert(fresh, achievement)
		end
	end
	return fresh
end

-- The free titles earned with `count` achievements done.
function AchievementLogic.titlesFor(count: number, titles: { string }, every: number): { string }
	local earned = {}
	for i, title in titles do
		if count >= i * every then
			table.insert(earned, title)
		end
	end
	return earned
end

-- Cash for one achievement with this vehicle (unknown vehicles pay nothing).
function AchievementLogic.reward(vehicleId: string, rewards: { [string]: number }): number
	return rewards[vehicleId] or 0
end

return AchievementLogic
