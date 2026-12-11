--!strict
local Social = require("../src/shared/Config/Social")
local SocialLogic = require("../src/shared/Social/SocialLogic")

local function bonus(friends: number): number
	return SocialLogic.friendBonus(friends, Social.FRIEND_BONUS, Social.FRIEND_BONUS_MAX)
end
assert(bonus(0) == 0)
assert(math.abs(bonus(2) - 0.2) < 1e-9)
assert(bonus(3) <= 0.3 + 1e-9 and bonus(7) == Social.FRIEND_BONUS_MAX, "capped")

assert(SocialLogic.decodeInvite(SocialLogic.encodeInvite(123456789)) == 123456789)
for _, junk in { "", "r", "r-5", "r0", "123", "r12x", "r1.5", "r" .. string.rep("9", 40) } do
	assert(SocialLogic.decodeInvite(junk) == nil, "should ignore " .. junk)
end
assert(SocialLogic.decodeInvite(nil) == nil and SocialLogic.decodeInvite(12 :: any) == nil)

assert(SocialLogic.isNewcomer(0, 0))
assert(not SocialLogic.isNewcomer(1, 0) and not SocialLogic.isNewcomer(0, 5))

local CAP = Social.REFERRAL_DAILY_CAP
local function expect(pending: number, day: number, count: number, wantPay: number, wantToday: number)
	local pay, total = SocialLogic.collect(pending, day, count, 100, CAP)
	assert(pay == wantPay and total == wantToday, string.format("got %d, %d", pay, total))
end
expect(0, 100, 3, 0, 3)
expect(2, 100, 3, 2, 5)
expect(5, 100, CAP - 1, 1, CAP)
expect(5, 100, CAP, 0, CAP)
expect(5, 99, CAP, 5, 5) -- yesterday's count doesn't matter

-- A newcomer has to really play: waiting out the clock is not enough.
local function earned(seconds: number, digs: number): boolean
	return SocialLogic.earnedReferral(seconds, digs, Social.REFERRAL_SECONDS, Social.REFERRAL_DIGS)
end
assert(earned(Social.REFERRAL_SECONDS, Social.REFERRAL_DIGS))
assert(not earned(Social.REFERRAL_SECONDS * 10, 0), "only left the game open")
assert(not earned(Social.REFERRAL_SECONDS * 10, Social.REFERRAL_DIGS - 1), "not enough digs")
assert(not earned(Social.REFERRAL_SECONDS - 1, 999), "not enough time")

-- Inviting pays more for bigger vehicles, up to the six-wheeler's 20,000.
local Daily = require("../src/shared/Config/Daily")
local function inviter(vehicleId: string): number
	return SocialLogic.inviterCash(Social.REFERRAL_CASH, Daily.TIER_FACTOR[vehicleId], Social.REFERRAL_TIER_MAX)
end
assert(inviter("saleng") == 500 and inviter("pickup") == 5000)
assert(inviter("sixWheeler") == 20000 and inviter("jaosuaTruck") == 20000, "capped")

return nil
