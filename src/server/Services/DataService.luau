--!strict
-- Loads and saves player data with ProfileStore (session-locked). Every other service reads and
-- writes player data only through DataService:Get(player).

local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileStore = require(script.Parent.Parent.Packages.ProfileStore)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Migrate = require(Shared.Data.Migrate)
local Upgrades = require(Shared.Config.Upgrades)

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
	-- Boosts and shop
	Potions: { luck: number, cash: number }, -- seconds left, counted only while in game
	Cosmetics: { [string]: boolean },
	EquippedHorn: string?,
	EquippedSmoke: string?,
	EquippedTitle: string?,
	SpecialPaint: string?, -- cosmetic paint id in use; nil = PaintIndex
	FreeSafes: number,
	-- Onboarding
	TutorialStep: number, -- 0 not started, 1..6 steps, 99 done or skipped
	-- Referral
	ReferredBy: number?,
	ReferralRewarded: boolean,
	PendingReferralRewards: number,
	ReferralRewardsToday: number,
	ReferralRewardsDay: number,
	-- Events
	EventItems: { [string]: boolean },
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
	Potions = { luck = 0, cash = 0 },
	Cosmetics = {},
	FreeSafes = 0,
	TutorialStep = 0,
	ReferralRewarded = false,
	PendingReferralRewards = 0,
	ReferralRewardsToday = 0,
	ReferralRewardsDay = 0,
	EventItems = {},
}

local PLAYTIME_TICK = 5

local store = ProfileStore.New("PlayerData_v1", TEMPLATE)
local profiles: { [Player]: any } = {}
local loadedCallbacks: { (Player, PlayerData) -> () } = {}

local DataService = {}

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
	end)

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
