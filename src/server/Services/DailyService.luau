--!strict
-- Everything that resets at Thai midnight:
--   * the game day (published as Workspace attribute "GameDay" so clients price things the same)
--   * the 7-day login streak (ShowDaily / ClaimDaily)
--   * three daily quests per player (ClaimQuest / DeliverQuest), progress via DailyService:Progress
--   * free old-safe openings won from the streak (OpenFreeSafe)
-- Day changes are noticed while players are online, without rejoining.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CargoLogic = require(Shared.Cargo.CargoLogic)
local Cosmetics = require(Shared.Config.Cosmetics)
local Daily = require(Shared.Config.Daily)
local DailyLogic = require(Shared.Daily.DailyLogic)
local Items = require(Shared.Config.Items)
local LootTables = require(Shared.Config.LootTables)
local NumberFormat = require(Shared.Economy.NumberFormat)
local Tutorial = require(Shared.Config.Tutorial)
local Upgrades = require(Shared.Config.Upgrades)
local WeightedTable = require(Shared.Loot.WeightedTable)

local BonusService = require(script.Parent.BonusService)
local CargoService = require(script.Parent.CargoService)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local VehicleService = require(script.Parent.VehicleService)
local Analytics = require(script.Parent.Parent.Analytics)
local Clock = require(script.Parent.Parent.Clock)
local Net = require(script.Parent.Parent.Net)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

local DAY_CHECK_SECONDS = 10
local ACTION_COOLDOWN = 0.4
local DAILY_POPUP_DELAY = 3

local questById: { [string]: Daily.QuestDef } = {}
local questIds: { string } = {}
for _, quest in Daily.QUESTS do
	questById[quest.id] = quest
	table.insert(questIds, quest.id)
end

local lastAction: { [Player]: number } = {}
local currentDay = -1

local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

local DailyService = {}

local function tierFactor(data: DataService.PlayerData): number
	return Daily.TIER_FACTOR[Upgrades.vehicle(data.Vehicle).id] or 1
end

local function questReward(data: DataService.PlayerData): number
	return Daily.QUEST_BASE_REWARD * tierFactor(data)
end

local function throttled(player: Player): boolean
	local now = os.clock()
	if now - (lastAction[player] or 0) < ACTION_COOLDOWN then
		return true
	end
	lastAction[player] = now
	return false
end

-- Publishes quest and streak state to the player's client as JSON attributes.
local function publish(player: Player)
	local data = DataService:Get(player)
	if not data then
		return
	end
	local today = Clock.today()
	local reward = questReward(data)
	local quests = {}
	for _, entry in data.Quests do
		local def = questById[entry.id]
		if def then
			table.insert(quests, {
				id = entry.id,
				text = string.format(def.text, def.target),
				npc = def.npc,
				progress = math.min(entry.progress, def.target),
				target = def.target,
				claimed = entry.claimed,
				deliver = def.deliverItem ~= nil,
				reward = reward,
			})
		end
	end
	player:SetAttribute(
		"QuestState",
		HttpService:JSONEncode({ quests = quests, bonus = reward, bonusClaimed = data.QuestBonusClaimed })
	)

	local canClaim, nextDay = DailyLogic.streakStatus(data.StreakCount, data.StreakClaimedDay, today, #Daily.REWARDS)
	player:SetAttribute(
		"DailyState",
		HttpService:JSONEncode({ canClaim = canClaim, day = nextDay, factor = tierFactor(data) })
	)
	player:SetAttribute("FreeSafes", data.FreeSafes)
end

-- New quests when the stored set is from another day.
local function ensureQuests(player: Player, data: DataService.PlayerData, today: number)
	if data.QuestDay == today and #data.Quests > 0 then
		return
	end
	local picked = DailyLogic.pickQuests(player.UserId, today, questIds, function(id)
		local zone = questById[id].requiresZone
		return zone == nil or data.UnlockedZones[zone] == true
	end, Daily.QUESTS_PER_DAY)
	local quests = {}
	for _, id in picked do
		table.insert(quests, { id = id, progress = 0, claimed = false })
	end
	data.Quests = quests
	data.QuestDay = today
	data.QuestBonusClaimed = false
end

local function maybeOfferStreak(player: Player, data: DataService.PlayerData, today: number)
	if data.TutorialStep < Tutorial.DONE_STEP then
		return -- the streak window waits until the tutorial is done or skipped
	end
	local canClaim = DailyLogic.streakStatus(data.StreakCount, data.StreakClaimedDay, today, #Daily.REWARDS)
	if canClaim then
		Net.ShowDaily:FireClient(player)
	end
end

local function onDayStart(player: Player, popup: boolean)
	local data = DataService:Get(player)
	if not data then
		return
	end
	local today = Clock.today()
	data.LastLoginDay = today
	ensureQuests(player, data, today)
	publish(player)
	if popup then
		maybeOfferStreak(player, data, today)
	end
end

-- The streak window, if there is a reward to claim (after the tutorial).
function DailyService:OfferStreak(player: Player)
	local data = DataService:Get(player)
	if data then
		maybeOfferStreak(player, data, Clock.today())
	end
end

-- Called by other services when a player does something a quest may count.
function DailyService:Progress(player: Player, questId: string, amount: number)
	local data = DataService:Get(player)
	local def = questById[questId]
	if not data or not def or amount <= 0 or data.QuestDay ~= Clock.today() then
		return
	end
	for _, entry in data.Quests do
		if entry.id == questId and not entry.claimed and entry.progress < def.target then
			local before = entry.progress
			entry.progress = math.min(entry.progress + amount, def.target)
			if before < def.target and entry.progress >= def.target then
				Net.Notify:FireClient(
					player,
					"📜 เควสสำเร็จ! เปิดหน้าต่างเควสเพื่อรับรางวัล",
					"Rare"
				)
			end
			publish(player)
		end
	end
end

local function grantDailyReward(data: DataService.PlayerData, streakDay: number): string
	local reward = Daily.REWARDS[streakDay]
	local factor = tierFactor(data)
	if reward.kind == "cash" then
		local cash = (reward.amount or 0) * factor
		data.Cash += cash
		return "ได้เงิน ฿" .. NumberFormat.short(cash)
	elseif reward.kind == "luckPotion" then
		data.Potions.luck += reward.amount or 0
		return "ได้ยาโชค x2 15 นาที"
	elseif reward.kind == "cashPotion" then
		data.Potions.cash += reward.amount or 0
		return "ได้ยาเงิน x2 15 นาที"
	else
		data.FreeSafes += 1
		local paint = reward.paint
		if paint and Cosmetics.byId[paint] and not data.Cosmetics[paint] then
			data.Cosmetics[paint] = true
			return string.format(
				'ได้เปิดตู้เซฟฟรี 1 ครั้ง + สีรถ "%s"',
				Cosmetics.byId[paint].name
			)
		end
		local cash = (reward.fallbackCash or 0) * factor
		data.Cash += cash
		return "ได้เปิดตู้เซฟฟรี 1 ครั้ง + เงิน ฿"
			.. NumberFormat.short(cash)
	end
end

local function onClaimDaily(player: Player)
	if throttled(player) then
		return
	end
	local data = DataService:Get(player)
	if not data then
		return
	end
	local today = Clock.today()
	local canClaim, streakDay = DailyLogic.streakStatus(data.StreakCount, data.StreakClaimedDay, today, #Daily.REWARDS)
	if not canClaim then
		return
	end
	data.StreakCount = streakDay
	data.StreakClaimedDay = today
	local cashBefore = data.Cash
	local message = grantDailyReward(data, streakDay)
	Analytics.earned(player, data.Cash - cashBefore, data.Cash, "TimedReward", "streak")
	PlayerStateService:Refresh(player)
	publish(player)
	Net.Notify:FireClient(
		player,
		string.format("🎁 รางวัลวันที่ %d: %s", streakDay, message),
		"Epic"
	)
end

local function onClaimQuest(player: Player, index: unknown)
	if type(index) ~= "number" or index ~= math.floor(index) or throttled(player) then
		return
	end
	local data = DataService:Get(player)
	local entry = data and data.Quests[index]
	local def = entry and questById[entry.id]
	if not data or not entry or not def or entry.claimed or entry.progress < def.target then
		return
	end
	if data.QuestDay ~= Clock.today() then
		return
	end
	entry.claimed = true
	local reward = questReward(data)
	local cashBefore = data.Cash
	data.Cash += reward
	local message = "รับรางวัลเควส ฿" .. NumberFormat.short(reward)

	local allClaimed = true
	for _, other in data.Quests do
		allClaimed = allClaimed and other.claimed
	end
	if allClaimed and not data.QuestBonusClaimed then
		data.QuestBonusClaimed = true
		data.Cash += reward
		PlayerEvents.fire("stat", player, "questDays", 1)
		message ..= " + โบนัสครบ 3 เควส ฿" .. NumberFormat.short(reward)
	end
	Analytics.earned(player, data.Cash - cashBefore, data.Cash, "TimedReward", "quest")
	PlayerStateService:Refresh(player)
	publish(player)
	Net.Notify:FireClient(player, message, "Rare")
end

-- Delivery quests take the item from the bag first, then from the vehicle if it is close.
local function onDeliverQuest(player: Player, index: unknown)
	if type(index) ~= "number" or index ~= math.floor(index) or throttled(player) then
		return
	end
	local data = DataService:Get(player)
	local entry = data and data.Quests[index]
	local def = entry and questById[entry.id]
	if not data or not entry or not def or not def.deliverItem or entry.claimed or data.QuestDay ~= Clock.today() then
		return
	end
	local needed = def.target - entry.progress
	if needed <= 0 then
		return
	end
	local taken = CargoLogic.takeItems(data.Bag, def.deliverItem, needed)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		taken < needed
		and root
		and root:IsA("BasePart")
		and VehicleService:DistanceTo(player, root.Position) <= Daily.DELIVER_VEHICLE_RANGE
	then
		taken += CargoLogic.takeItems(data.Cargo, def.deliverItem, needed - taken)
	end
	local itemName = Items.byId[def.deliverItem].name
	if taken == 0 then
		Net.Notify:FireClient(
			player,
			string.format(
				"ไม่มี%sในกระสอบ (หรือรถอยู่ไกลเกินไป)",
				itemName
			)
		)
		return
	end
	PlayerStateService:Refresh(player)
	DailyService:Progress(player, def.id, taken)
	Net.Notify:FireClient(player, string.format("ส่ง%s %d ชิ้น", itemName, taken))
end

local function onOpenFreeSafe(player: Player)
	if throttled(player) then
		return
	end
	local data = DataService:Get(player)
	if not data or data.FreeSafes <= 0 then
		return
	end
	if CargoService:BagFreeSpace(player) <= 0 then
		Net.Notify:FireClient(
			player,
			"กระสอบเต็ม! เทของขึ้นรถก่อนแล้วค่อยเปิดตู้เซฟ"
		)
		return
	end
	data.FreeSafes -= 1
	local inner = WeightedTable.pick(LootTables.safe, rand, BonusService:Compute(player, "luck"))
	CargoService:MarkFound(player, Items.SAFE_ID)
	CargoService:AddToBag(player, inner.id)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local position = if root and root:IsA("BasePart") then root.Position else Vector3.zero
	Net.LootFound:FireClient(player, Items.SAFE_ID, inner.id, position)
	if Items.byId[inner.id].rarity == "Legendary" then
		Net.Notify:FireAllClients(
			string.format("📢 %s เจอ %s!", player.DisplayName, Items.byId[inner.id].name),
			"Legendary"
		)
	end
	publish(player)
end

function DailyService:Start()
	currentDay = Clock.today()
	Workspace:SetAttribute("GameDay", currentDay)

	DataService:OnLoaded(function(player)
		task.delay(DAILY_POPUP_DELAY, onDayStart, player, true)
		onDayStart(player, false)
	end)
	-- Quest rewards scale with the vehicle: republish after upgrades.
	PlayerStateService:OnRefresh(publish)

	Net.ClaimDaily.OnServerEvent:Connect(onClaimDaily)
	Net.ClaimQuest.OnServerEvent:Connect(onClaimQuest)
	Net.DeliverQuest.OnServerEvent:Connect(onDeliverQuest)
	Net.OpenFreeSafe.OnServerEvent:Connect(onOpenFreeSafe)

	Players.PlayerRemoving:Connect(function(player)
		lastAction[player] = nil
	end)

	-- Midnight (Thai time) while people are playing: new day for everyone, no rejoin needed.
	task.spawn(function()
		while true do
			task.wait(DAY_CHECK_SECONDS)
			local today = Clock.today()
			if today ~= currentDay then
				currentDay = today
				Workspace:SetAttribute("GameDay", today)
				for _, player in Players:GetPlayers() do
					if DataService:Get(player) then
						Net.Notify:FireClient(
							player,
							"🌅 วันใหม่แล้ว! เควส ราคา และรางวัลรายวันรีเซ็ตแล้ว",
							"Epic"
						)
						onDayStart(player, true)
					end
				end
			end
		end
	end)
end

return DailyService
