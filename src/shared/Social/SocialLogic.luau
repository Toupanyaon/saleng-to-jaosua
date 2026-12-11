--!strict
-- The friend bonus and inviting new players. Pure module (no Roblox APIs) so Lune can test it;
-- callers pass Config/Social numbers in.

local SocialLogic = {}

-- Cash bonus for this many Roblox friends in the server, e.g. 2 -> 0.2.
function SocialLogic.friendBonus(friends: number, perFriend: number, max: number): number
	return math.min(math.max(friends, 0) * perFriend, max)
end

-- The invite link carries who sent it, as "r<UserId>".
function SocialLogic.encodeInvite(userId: number): string
	return string.format("r%d", userId)
end

-- The user id inside an invite link's launch data, or nil. The text comes from a link anyone
-- can edit, so anything unexpected is ignored.
function SocialLogic.decodeInvite(launchData: unknown): number?
	if type(launchData) ~= "string" or #launchData > 20 then
		return nil
	end
	local digits = string.match(launchData, "^r(%d+)$")
	local userId = digits and tonumber(digits)
	return if userId and userId > 0 and userId < 2 ^ 53 then userId else nil
end

-- Only brand-new players count as invited, and never by themselves.
function SocialLogic.isNewcomer(totalDigs: number, playSeconds: number): boolean
	return totalDigs == 0 and playSeconds == 0
end

-- Whether a newcomer has played enough for both to be rewarded.
function SocialLogic.earnedReferral(
	playSeconds: number,
	totalDigs: number,
	needSeconds: number,
	needDigs: number
): boolean
	return playSeconds >= needSeconds and totalDigs >= needDigs
end

-- How many waiting rewards an inviter may collect now.
-- Returns (rewards to pay, rewards collected today including these).
function SocialLogic.collect(
	pending: number,
	rewardsDay: number,
	rewardsToday: number,
	today: number,
	dailyCap: number
): (number, number)
	local collected = if rewardsDay == today then rewardsToday else 0
	local pay = math.clamp(pending, 0, math.max(dailyCap - collected, 0))
	return pay, collected + pay
end

-- What an inviter gets for one newcomer, given their vehicle's reward multiplier.
function SocialLogic.inviterCash(base: number, tierFactor: number, maxFactor: number): number
	return base * math.min(tierFactor, maxFactor)
end

return SocialLogic
