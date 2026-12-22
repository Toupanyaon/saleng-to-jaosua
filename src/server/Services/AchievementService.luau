--!strict
-- Lifetime achievements (Config/Achievements). Other services report counters with
-- PlayerEvents.fire("stat", player, statName, amount); everything else (collection, zones, vehicle,
-- empire, login streak, house, villagers, story) is read from player data after each refresh. A finished achievement pays
-- cash by the player's vehicle, and every TITLE_EVERY of them unlocks a free title.
-- Published as the AchievementState attribute (JSON: done ids and progress for each achievement).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AchievementLogic = require(Shared.Achievements.AchievementLogic)
local Achievements = require(Shared.Config.Achievements)
local Items = require(Shared.Config.Items)
local Upgrades = require(Shared.Config.Upgrades)
local VillagerLogic = require(Shared.Villagers.VillagerLogic)
local Villagers = require(Shared.Config.Villagers)
local Zones = require(Shared.Config.Zones)

local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local Analytics = require(script.Parent.Parent.Analytics)
local Net = require(script.Parent.Parent.Net)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

local AchievementService = {}

local vehicleTiers: { [string]: number } = {}
for i, vehicle in Upgrades.vehicles do
	vehicleTiers[vehicle.id] = i
end

-- Items that count toward the collection book (factory goods are made, not found).
local findable: { [string]: boolean } = {}
local findableTotal = 0
for id, item in Items.byId do
	if not item.factory then
		findable[id] = true
		findableTotal += 1
	end
end

local zonesTotal = 0
for _ in Zones.byId do
	zonesTotal += 1
end

local villagersTotal = 0
for _ in Villagers.byId do
	villagersTotal += 1
end

local checking: { [Player]: boolean } = {}

local function contextOf(data: DataService.PlayerData): AchievementLogic.Context
	local stats = table.clone(data.Stats)
	stats.digs = data.TotalDigs
	local collection = 0
	for id in data.Index do
		if findable[id] then
			collection += 1
		end
	end
	local zones = 0
	for zoneId, unlocked in data.UnlockedZones do
		if unlocked and Zones.byId[zoneId] then
			zones += 1
		end
	end
	local bestFriends = 0
	for villagerId in Villagers.byId do
		local level = VillagerLogic.levelIn(data.Villagers :: any, villagerId, Villagers.LEVEL_POINTS)
		if level >= #Villagers.LEVEL_POINTS then
			bestFriends += 1
		end
	end
	return {
		stats = stats,
		collection = collection,
		collectionTotal = findableTotal,
		zones = zones,
		zonesTotal = zonesTotal,
		vehicleTier = vehicleTiers[data.Vehicle] or 1,
		vehicleTiers = vehicleTiers,
		empireLevel = data.Empire.Level,
		streak = data.StreakCount,
		workers = data.House.Workers,
		houseLevel = data.House.Level,
		bestFriends = bestFriends,
		villagersTotal = villagersTotal,
		chaptersDone = math.max(data.Story.Chapter - 1, 0), -- Chapter is the one in progress
	}
end

local function publish(player: Player, data: DataService.PlayerData, context: AchievementLogic.Context)
	local done, progress = {}, {}
	for _, achievement in Achievements.list do
		if data.Achievements[achievement.id] then
			table.insert(done, achievement.id)
		else
			local value, target = AchievementLogic.progress(achievement, context)
			progress[achievement.id] = { math.min(value, target), target }
		end
	end
	player:SetAttribute("AchievementState", HttpService:JSONEncode({ done = done, progress = progress }))
end

local function check(player: Player)
	local data = DataService:Get(player)
	if not data or checking[player] then
		return
	end
	checking[player] = true
	local context = contextOf(data)
	local fresh = AchievementLogic.newlyDone(Achievements.list, context, data.Achievements)
	if #fresh > 0 then
		local count = 0
		for _ in data.Achievements do
			count += 1
		end
		for _, achievement in fresh do
			data.Achievements[achievement.id] = true
			count += 1
			local reward = AchievementLogic.reward(data.Vehicle, Achievements.REWARD_BY_VEHICLE)
			data.Cash += reward
			Analytics.earned(player, reward, data.Cash, "Gameplay", "achievement")
			local newTitle = nil
			for _, titleId in AchievementLogic.titlesFor(count, Achievements.TITLES, Achievements.TITLE_EVERY) do
				if not data.Cosmetics[titleId] then
					data.Cosmetics[titleId] = true
					newTitle = titleId
				end
			end
			Net.AchievementDone:FireClient(player, achievement.id, reward, newTitle)
		end
		PlayerStateService:Refresh(player)
	end
	publish(player, data, context)
	checking[player] = nil
end

function AchievementService:Start()
	PlayerEvents.on("stat", function(player: Player, stat: string, amount: number)
		local data = DataService:Get(player)
		if not data or not Achievements.STATS[stat] or type(amount) ~= "number" or amount <= 0 then
			return
		end
		data.Stats[stat] = (data.Stats[stat] or 0) + amount
		check(player)
	end)
	PlayerStateService:OnRefresh(function(player)
		check(player)
	end)
	DataService:OnLoaded(function(player)
		check(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		checking[player] = nil
	end)
end

return AchievementService
