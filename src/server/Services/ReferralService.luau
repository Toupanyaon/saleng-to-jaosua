--!strict
-- Rewards for inviting new players. The invite link carries the inviter's user id (made by the
-- client's UI/Invite); a brand-new player who arrives through it remembers who sent it. Once they
-- have played REFERRAL_SECONDS and dug REFERRAL_DIGS times, both get a reward.
-- The inviter may be offline or in another server, so theirs is sent as a ProfileStore message:
-- it waits on their profile and lands in PendingReferralRewards, which pays out up to a daily cap.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Daily = require(Shared.Config.Daily)
local NumberFormat = require(Shared.Economy.NumberFormat)
local Social = require(Shared.Config.Social)
local SocialLogic = require(Shared.Social.SocialLogic)
local Upgrades = require(Shared.Config.Upgrades)

local Analytics = require(script.Parent.Parent.Analytics)
local Clock = require(script.Parent.Parent.Clock)
local DataService = require(script.Parent.DataService)
local Net = require(script.Parent.Parent.Net)
local PlayerStateService = require(script.Parent.PlayerStateService)

local CHECK_SECONDS = 5
local MESSAGE_KIND = "referral"

local ReferralService = {}

local function grant(player: Player, data: DataService.PlayerData, cash: number, times: number, reason: string)
	data.Potions.luck += Social.REFERRAL_POTION_SECONDS * times
	data.Cash += cash
	Analytics.earned(player, cash, data.Cash, "Gameplay", "referral")
	PlayerStateService:Refresh(player)
	Net.Notify:FireClient(
		player,
		string.format(
			"🎁 %s ได้ ฿%s + ยาโชค %d นาที",
			reason,
			NumberFormat.short(cash),
			Social.REFERRAL_POTION_SECONDS * times // 60
		),
		"Epic"
	)
end

-- The newcomer has played long enough: pay them, and tell the inviter's profile.
local function rewardNewcomer(player: Player, data: DataService.PlayerData)
	local inviterId = data.ReferredBy
	if not inviterId or data.ReferralRewarded then
		return
	end
	if
		not SocialLogic.earnedReferral(data.PlaySeconds, data.TotalDigs, Social.REFERRAL_SECONDS, Social.REFERRAL_DIGS)
	then
		return
	end
	data.ReferralRewarded = true
	grant(player, data, Social.REFERRAL_CASH, 1, "รางวัลมาตามคำชวนเพื่อน!")
	task.spawn(function()
		DataService:SendMessage(inviterId, { kind = MESSAGE_KIND })
	end)
end

local function payInviter(player: Player, data: DataService.PlayerData)
	if data.PendingReferralRewards <= 0 then
		return
	end
	local today = Clock.today()
	local pay, collected = SocialLogic.collect(
		data.PendingReferralRewards,
		data.ReferralRewardsDay,
		data.ReferralRewardsToday,
		today,
		Social.REFERRAL_DAILY_CAP
	)
	if pay == 0 then
		return
	end
	data.PendingReferralRewards -= pay
	data.ReferralRewardsDay = today
	data.ReferralRewardsToday = collected
	local tier = Daily.TIER_FACTOR[Upgrades.vehicle(data.Vehicle).id] or 1
	grant(
		player,
		data,
		SocialLogic.inviterCash(Social.REFERRAL_CASH, tier, Social.REFERRAL_TIER_MAX) * pay,
		pay,
		"เพื่อนที่คุณชวนมาเล่นครบแล้ว!"
	)
end

local function onLoaded(player: Player, data: DataService.PlayerData)
	if data.ReferredBy == nil and SocialLogic.isNewcomer(data.TotalDigs, data.PlaySeconds) then
		local inviterId = SocialLogic.decodeInvite(player:GetJoinData().LaunchData)
		if inviterId and inviterId ~= player.UserId then
			data.ReferredBy = inviterId
		end
	end
	DataService:OnMessage(player, MESSAGE_KIND, function()
		local now = DataService:Get(player)
		if not now then
			return false
		end
		now.PendingReferralRewards += 1
		return true
	end)
end

function ReferralService:Start()
	DataService:OnLoaded(onLoaded)
	task.spawn(function()
		while true do
			task.wait(CHECK_SECONDS)
			for _, player in Players:GetPlayers() do
				local data = DataService:Get(player)
				if data then
					rewardNewcomer(player, data)
					payInviter(player, data)
				end
			end
		end
	end)
end

return ReferralService
