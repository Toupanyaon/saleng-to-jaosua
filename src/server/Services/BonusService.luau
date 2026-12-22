--!strict
-- Builds each player's list of bonus Sources for Shared/Economy/Multipliers.
-- Adding a new bonus (potion, rebirth, event) means adding a Source here, never editing reward code.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DevProducts = require(Shared.Config.DevProducts)
local GamePasses = require(Shared.Config.GamePasses)
local Multipliers = require(Shared.Economy.Multipliers)
local Daily = require(Shared.Config.Daily)
local DayNightConfig = require(Shared.Config.DayNight)
local ServerEventLogic = require(Shared.Events.ServerEventLogic)
local ServerEvents = require(Shared.Config.ServerEvents)
local Social = require(Shared.Config.Social)
local SocialLogic = require(Shared.Social.SocialLogic)
local Upgrades = require(Shared.Config.Upgrades)
local VillagerLogic = require(Shared.Villagers.VillagerLogic)
local Villagers = require(Shared.Config.Villagers)

local Clock = require(script.Parent.Parent.Clock)
local DataService = require(script.Parent.DataService)
local FriendService = require(script.Parent.FriendService)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

local COFFEE_SOURCE = "product:workerCoffee"

local owned: { [Player]: { [string]: boolean } } = {}
local serverBoostEnds = 0 -- Workspace:GetServerTimeNow()

local BonusService = {}

-- The player owns this pass from now on. Listeners of "passes" refresh whatever it changes.
function BonusService:GivePass(player: Player, key: string)
	local passes = owned[player] or {}
	owned[player] = passes
	passes[key] = true
	local keys = {}
	for passKey in passes do
		table.insert(keys, passKey)
	end
	player:SetAttribute("Passes", table.concat(keys, ","))
	PlayerEvents.fire("passes", player)
end

local function checkOwnership(player: Player, key: string, pass: GamePasses.Pass)
	if pass.id == 0 then
		return
	end
	local ok, result = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.id)
	if ok and result and player.Parent == Players then
		BonusService:GivePass(player, key)
	end
end

function BonusService:Owns(player: Player, key: string): boolean
	local passes = owned[player]
	return passes ~= nil and passes[key] == true
end

function BonusService:GetSources(player: Player): { Multipliers.Source }
	local sources: { Multipliers.Source } = {}
	local data = DataService:Get(player)
	if data then
		local tool = Upgrades.tool(data.Tool)
		table.insert(sources, { id = "tool:" .. tool.id, stat = "luck", kind = "mult", value = tool.luck })
		-- Potions count down only while the player is in the game (see the tick in Start).
		if data.Potions.luck > 0 then
			table.insert(sources, { id = "potion:luck", stat = "luck", kind = "mult", value = Daily.POTION_MULTIPLIER })
		end
		if data.Potions.cash > 0 then
			table.insert(sources, { id = "potion:cash", stat = "cash", kind = "mult", value = Daily.POTION_MULTIPLIER })
		end
		if data.Potions.workerCoffee > 0 then
			table.insert(
				sources,
				{ id = COFFEE_SOURCE, stat = "afkIncome", kind = "mult", value = DevProducts.COFFEE_AFK }
			)
		end
		-- Friends with ลุงเหล็ก (R3 S3): workers work faster.
		local lek = VillagerLogic.levelIn(data.Villagers :: any, "uncleLek", Villagers.LEVEL_POINTS)
		if lek > 0 then
			table.insert(sources, {
				id = "villager:uncleLek",
				stat = "afkIncome",
				kind = "add",
				value = VillagerLogic.perk(Villagers, "uncleLek", lek),
			})
		end
	end
	if BonusService:Owns(player, "doubleCash") then
		table.insert(
			sources,
			{ id = "gamepass:doubleCash", stat = "cash", kind = "mult", value = DevProducts.DOUBLE_CASH }
		)
	end
	if BonusService:Owns(player, "vip") then
		table.insert(sources, { id = "gamepass:vip", stat = "cash", kind = "add", value = DevProducts.VIP_CASH_BONUS })
	end
	if BonusService:Owns(player, "luckyForever") then
		table.insert(
			sources,
			{ id = "gamepass:luckyForever", stat = "luck", kind = "mult", value = DevProducts.LUCKY_FOREVER }
		)
	end
	if serverBoostEnds > Workspace:GetServerTimeNow() then
		table.insert(
			sources,
			{ id = "serverBoost", stat = "luck", kind = "mult", value = DevProducts.SERVER_BOOST_LUCK }
		)
	end
	if ServerEventLogic.active(Workspace:GetAttribute("RainEndsAt"), Workspace:GetServerTimeNow()) then
		table.insert(sources, { id = "rain", stat = "luck", kind = "mult", value = ServerEvents.RAIN_LUCK })
	end
	-- Night (R3): more luck, slower digging.
	if Clock.isNight() then
		table.insert(sources, { id = "night", stat = "luck", kind = "mult", value = DayNightConfig.NIGHT_LUCK })
		table.insert(
			sources,
			{ id = "night", stat = "digSpeed", kind = "mult", value = DayNightConfig.NIGHT_DIG_SPEED }
		)
	end
	local friends = SocialLogic.friendBonus(FriendService:Count(player), Social.FRIEND_BONUS, Social.FRIEND_BONUS_MAX)
	if friends > 0 then
		table.insert(sources, { id = "friends", stat = "cash", kind = "add", value = friends })
	end
	return sources
end

function BonusService:Compute(player: Player, stat: Multipliers.Stat): number
	return Multipliers.compute(BonusService:GetSources(player), stat)
end

-- The same, plus Sources that apply to one action only (a combo's big roll, a lucky pile).
function BonusService:ComputeWith(player: Player, stat: Multipliers.Stat, extra: { Multipliers.Source }): number
	local sources = BonusService:GetSources(player)
	for _, source in extra do
		table.insert(sources, source)
	end
	return Multipliers.compute(sources, stat)
end

-- How fast workers work while the player is away: everything in afkIncome except coffee, which only
-- counts while they are in the game.
function BonusService:OfflineWorkRate(player: Player): number
	local sources: { Multipliers.Source } = {}
	for _, source in BonusService:GetSources(player) do
		if source.id ~= COFFEE_SOURCE then
			table.insert(sources, source)
		end
	end
	return Multipliers.compute(sources, "afkIncome")
end

-- How many items the player's bag holds, with the bigger-bag pass.
function BonusService:BagCapacity(player: Player): number
	local data = DataService:Get(player)
	if not data then
		return 0
	end
	local extra = if BonusService:Owns(player, "bigBag") then DevProducts.BIG_BAG_SLOTS else 0
	return Upgrades.bag(data.BagTier).capacity + extra
end

-- Luck for everyone here; buying more adds time.
function BonusService:AddServerBoost(seconds: number)
	serverBoostEnds = math.max(serverBoostEnds, Workspace:GetServerTimeNow()) + seconds
	Workspace:SetAttribute("ServerBoostEndsAt", serverBoostEnds)
end

function BonusService:Start()
	DataService:OnLoaded(function(player)
		for key, pass in GamePasses do
			task.spawn(checkOwnership, player, key, pass)
		end
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		for key, pass in GamePasses do
			if pass.id ~= 0 and pass.id == passId then
				BonusService:GivePass(player, key)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
	end)

	-- Potion countdown, once a second, only for players in this server. The HUD reads the
	-- LuckPotion / CashPotion / WorkerCoffee attributes (seconds left) and LuckTotal (all luck bonuses together).
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local data = DataService:Get(player)
				if data then
					data.Potions.luck = math.max(data.Potions.luck - 1, 0)
					data.Potions.cash = math.max(data.Potions.cash - 1, 0)
					player:SetAttribute("LuckPotion", data.Potions.luck)
					player:SetAttribute("CashPotion", data.Potions.cash)
					data.Potions.workerCoffee = math.max(data.Potions.workerCoffee - 1, 0)
					player:SetAttribute("WorkerCoffee", data.Potions.workerCoffee)
					player:SetAttribute("LuckTotal", BonusService:Compute(player, "luck"))
					-- Dig prompts hold for DigTime / DigSpeed (PromptController).
					player:SetAttribute("DigSpeed", BonusService:Compute(player, "digSpeed"))
				end
			end
		end
	end)
end

return BonusService
