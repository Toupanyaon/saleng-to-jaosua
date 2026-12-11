--!strict
-- Builds each player's list of bonus Sources for Shared/Economy/Multipliers.
-- Adding a new bonus (potion, rebirth, event) means adding a Source here, never editing reward code.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GamePasses = require(Shared.Config.GamePasses)
local Multipliers = require(Shared.Economy.Multipliers)
local Daily = require(Shared.Config.Daily)
local Social = require(Shared.Config.Social)
local SocialLogic = require(Shared.Social.SocialLogic)
local Upgrades = require(Shared.Config.Upgrades)

local DataService = require(script.Parent.DataService)
local FriendService = require(script.Parent.FriendService)

type PassKey = "doubleCash" | "autoSell"

local owned: { [Player]: { [string]: boolean } } = {}

local BonusService = {}

local function checkOwnership(player: Player, key: PassKey)
	local pass = GamePasses[key]
	if not pass or pass.id == 0 then
		return
	end
	local ok, result = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.id)
	if ok and result then
		owned[player] = owned[player] or {}
		owned[player][key] = true
	end
end

function BonusService:Owns(player: Player, key: PassKey): boolean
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
	end
	if BonusService:Owns(player, "doubleCash") then
		table.insert(sources, { id = "gamepass:doubleCash", stat = "cash", kind = "mult", value = 2 })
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

function BonusService:Start()
	DataService:OnLoaded(function(player)
		checkOwnership(player, "doubleCash")
		checkOwnership(player, "autoSell")
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		for key, pass in GamePasses do
			if pass.id ~= 0 and pass.id == passId then
				owned[player] = owned[player] or {}
				owned[player][key] = true
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
	end)

	-- Potion countdown, once a second, only for players in this server. The HUD reads the
	-- LuckPotion / CashPotion attributes (seconds left).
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
				end
			end
		end
	end)
end

return BonusService
