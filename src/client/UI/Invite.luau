--!strict
-- Opens Roblox's own "invite friends" window. The invite carries this player's user id, so a new
-- player who joins from it earns both of them a reward (server: ReferralService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SocialLogic = require(Shared:WaitForChild("Social"):WaitForChild("SocialLogic"))

local player = Players.LocalPlayer

local Invite = {}

-- Whether this player can invite anyone (some accounts, and Studio, can't). May wait on Roblox.
function Invite.available(): boolean
	local ok, canSend = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	return ok and canSend == true
end

-- Returns whether the window opened.
function Invite.prompt(): boolean
	if not Invite.available() then
		return false
	end
	local options = Instance.new("ExperienceInviteOptions")
	options.PromptMessage = "ชวนเพื่อนมาเก็บของเก่าด้วยกัน!"
	options.LaunchData = SocialLogic.encodeInvite(player.UserId)
	local opened = pcall(function()
		SocialService:PromptGameInvite(player, options)
	end)
	return opened
end

return Invite
