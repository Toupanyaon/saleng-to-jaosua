--!strict
-- Loads and saves player data with ProfileStore (session-locked). Every other service reads and
-- writes player data only through DataService:Get(player).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ProfileStore = require(script.Parent.Parent.Packages.ProfileStore)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Migrate = require(Shared.Data.Migrate)
local Items = require(Shared.Config.Items)
local Upgrades = require(Shared.Config.Upgrades)
local House = require(Shared.Config.House)

export type PlayerData = {
	Cash: number,
	Cargo: { string }, -- on the vehicle (older saves: this was the only cargo)
	Bag: { string }, -- carried on foot; digs land here
	BagTier: string,
	PaintIndex: number,
	Vehicle: string,
	Tool: string,
	Pity: { [string]: number },
	Index: { [string]: boolean }, -- item ids the player has ever found (collection book)
	TotalDigs: number,
	RaresFound: number,
	PlaySeconds: number,
	PurchaseIds: { string },
	DataVersion: number,
	-- Daily (version 2)
	LastLoginDay: number,
	StreakCount: number, -- 0..7 rewards claimed in the current run
	StreakClaimedDay: number,
	QuestDay: number,
	Quests: { { id: string, progress: number, claimed: boolean } },
	QuestBonusClaimed: boolean,
	-- Zones
	UnlockedZones: { [string]: boolean },
	-- Empire
	Empire: {
		Level: number,
		Workers: number,
		Storage: { [string]: number },
		MachineRecipe: string?,
		MachineEndsAt: number,
		LastSeen: number,
	},
	-- Worker house (version 3). Workers moved here from Empire.Workers, which nothing reads now.
	House: {
		Level: number, -- 0..4 (Config/House)
		Workers: number, -- hired workers
		Assign: { string }, -- Assign[i] = zone id for worker i ("" = automatic)
		Storage: { [string]: number }, -- itemId -> count
		LastSeen: number, -- os.time() last seen online (offline work)
	},
	-- Story (version 3)
	Story: {
		Chapter: number, -- 0 not started, 1..6 in progress, 7 finished
		Step: number, -- step in the current chapter (1-based)
		Progress: number, -- counter for the current step
		SeenScenes: { [string]: boolean }, -- also "ending": the old empire ending was shown
		StepDay: number, -- game day a timed step started (R3 S4)
	},
	-- Villagers (version 3): villager id -> state
	Villagers: {
		[string]: {
			Points: number,
			RequestId: string?,
			RequestProgress: number,
			CooldownUntil: number, -- os.time()
		},
	},
	-- Boosts and shop
	Potions: { luck: number, cash: number, workerCoffee: number }, -- seconds left, counted only while in game
	Cosmetics: { [string]: boolean },
	EquippedHorn: string?,
	EquippedSmoke: string?,
	EquippedTitle: string?,
	SpecialPaint: string?, -- cosmetic paint id in use; nil = PaintIndex
	FreeSafes: number,
	-- Onboarding
	TutorialStep: number, -- 0 not started, 1.. steps (Config/Tutorial), 99 done or skipped
	-- Referral
	ReferredBy: number?,
	ReferralRewarded: boolean,
	PendingReferralRewards: number,
	ReferralRewardsToday: number,
	ReferralRewardsDay: number,
	-- Events
	EventItems: { [string]: boolean },
	Settings: { [string]: boolean }, -- what the player turned off
	-- Achievements
	Stats: { [string]: number }, -- lifetime counters (Config/Achievements.STATS), missing = 0
	Achievements: { [string]: boolean }, -- achievement ids done
	CollectionSets: { [string]: boolean }, -- finished collection-book set ids (R4)
	-- Living village (version 4, docs/plan/r4-claude-code-prompt.md section 2)
	CharQuests: { -- character id -> personal quest. `Quests` above is the daily quests.
		[string]: {
			Ep: number, -- episodes finished, 0..3
			Step: number,
			Progress: number,
			ReadyDay: number, -- game day after which the next episode can open
			Done: boolean,
			Target: number?, -- fixed when the episode starts (it scales with the vehicle then)
		},
	},
	ShopSales: { [string]: number }, -- buyer id -> sales made there (one per sale, not per item)
	ShopBonus: { [string]: number }, -- buyer id -> lasting price bonus from its keeper's quests
	Secrets: { Found: { [string]: boolean }, Steps: { [string]: any } },
	LoreRead: { [string]: boolean }, -- item ids whose story was opened
	Stall: { -- the player market
		Listings: { [string]: { item: string, price: number, createdAt: number } },
		Received: { [string]: boolean }, -- listing ids already paid out
	},
	Buffs: { [string]: number }, -- buff id -> os.time() it ends (real time, unlike Potions)
	Deeds: { -- what villagers remember
		StoleItems: number,
		GotRobbed: number,
		LegendaryFound: number,
		TrainWaves: number,
		DogsFed: { [string]: boolean },
		NightDigs: number,
	},
	Pets: { Dog: boolean, DogShown: boolean },
}

local TEMPLATE: PlayerData = {
	Cash = 0,
	Cargo = {},
	Bag = {},
	BagTier = "sack",
	PaintIndex = 1,
	Vehicle = "saleng",
	Tool = "hands",
	Pity = {},
	Index = {},
	TotalDigs = 0,
	RaresFound = 0,
	PlaySeconds = 0,
	PurchaseIds = {},
	DataVersion = Migrate.CURRENT_VERSION, -- new players start current; old saves run Migrate
	LastLoginDay = 0,
	StreakCount = 0,
	StreakClaimedDay = 0,
	QuestDay = 0,
	Quests = {},
	QuestBonusClaimed = false,
	UnlockedZones = { community = true },
	Empire = { Level = 0, Workers = 0, Storage = {}, MachineEndsAt = 0, LastSeen = 0 },
	House = { Level = 0, Workers = 0, Assign = {}, Storage = {}, LastSeen = 0 },
	Story = { Chapter = 0, Step = 1, Progress = 0, SeenScenes = {}, StepDay = 0 },
	Villagers = {},
	Potions = { luck = 0, cash = 0, workerCoffee = 0 },
	Cosmetics = {},
	FreeSafes = 0,
	TutorialStep = 0,
	ReferralRewarded = false,
	PendingReferralRewards = 0,
	ReferralRewardsToday = 0,
	ReferralRewardsDay = 0,
	EventItems = {},
	Settings = {},
	Stats = {},
	Achievements = {},
	CollectionSets = {},
	CharQuests = {},
	ShopSales = {},
	ShopBonus = {},
	Secrets = { Found = {}, Steps = {} },
	LoreRead = {},
	Stall = { Listings = {}, Received = {} },
	Buffs = {},
	Deeds = { StoleItems = 0, GotRobbed = 0, LegendaryFound = 0, TrainWaves = 0, DogsFed = {}, NightDigs = 0 },
	Pets = { Dog = false, DogShown = true },
}

local PLAYTIME_TICK = 5

-- Studio playtests save somewhere else, so test money never reaches a real save.
local STORE_NAME = if RunService:IsStudio() then "PlayerData_studio" else "PlayerData_v1"
local store = ProfileStore.New(STORE_NAME, TEMPLATE)
local profiles: { [Player]: any } = {}
local loadedCallbacks: { (Player, PlayerData) -> () } = {}

local DataService = {}

-- For Migrate.
function DataService.isLegendary(itemId: string): boolean
	local item = Items.byId[itemId]
	return item ~= nil and item.rarity == "Legendary"
end

-- The player's live data, or nil if not loaded yet / session ended. Callers must handle nil.
function DataService:Get(player: Player): PlayerData?
	local profile = profiles[player]
	if profile and profile:IsActive() then
		return profile.Data :: PlayerData
	end
	return nil
end

function DataService:GetProfile(player: Player): any
	return profiles[player]
end

-- Leaves a message on a player's profile, wherever they are: they get it now, in another server,
-- or the next time they join (see OnMessage). Waits for the save; returns whether it worked.
function DataService:SendMessage(userId: number, message: { kind: string }): boolean
	return store:MessageAsync(tostring(userId), message)
end

-- Handles messages of one kind sent to this player. The callback returns whether it dealt with
-- the message; if not, the message stays on the profile for next time.
function DataService:OnMessage(player: Player, kind: string, callback: (any) -> boolean)
	local profile = profiles[player]
	if not profile then
		return
	end
	profile:MessageHandler(function(message: any, processed: () -> ())
		if type(message) == "table" and message.kind == kind and callback(message) then
			processed()
		end
	end)
end

-- Runs `callback` for every player whose data loads, including players already loaded.
function DataService:OnLoaded(callback: (Player, PlayerData) -> ())
	table.insert(loadedCallbacks, callback)
	for player, profile in profiles do
		if profile:IsActive() then
			task.spawn(callback, player, profile.Data)
		end
	end
end

local function onPlayerAdded(player: Player)
	local profile = store:StartSessionAsync(tostring(player.UserId), {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if profile == nil then
		player:Kick(
			"โหลดข้อมูลไม่สำเร็จ กรุณาเข้าเกมใหม่อีกครั้ง"
		)
		return
	end

	profile:AddUserId(player.UserId)
	profile:Reconcile()
	Migrate.run(profile.Data, function(vehicleId)
		for i, tier in Upgrades.vehicles do
			if tier.id == vehicleId then
				return i
			end
		end
		return 1
	end, House.roomsList(), DataService.isLegendary)

	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:Kick(
			"ข้อมูลของคุณถูกเปิดในเซิร์ฟเวอร์อื่น กรุณาเข้าเกมใหม่อีกครั้ง"
		)
	end)

	if player.Parent ~= Players then
		profile:EndSession()
		return
	end

	profiles[player] = profile
	for _, callback in loadedCallbacks do
		task.spawn(callback, player, profile.Data)
	end
end

function DataService:Start()
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)

	Players.PlayerRemoving:Connect(function(player)
		local profile = profiles[player]
		if profile then
			profile:EndSession()
		end
	end)

	-- Play time gates stealing (StealRules.NEWBIE_SECONDS).
	task.spawn(function()
		while true do
			task.wait(PLAYTIME_TICK)
			for _, profile in profiles do
				if profile:IsActive() then
					profile.Data.PlaySeconds += PLAYTIME_TICK
				end
			end
		end
	end)
end

return DataService
