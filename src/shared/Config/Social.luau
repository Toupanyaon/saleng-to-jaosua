--!strict
-- Numbers for playing with friends: crews, the friend bonus and inviting new players.
-- Pure data (no Roblox APIs, no requires).

return {
	-- Crews (only within one server, never saved)
	CREW_MAX = 4,
	CREW_INVITE_SECONDS = 30, -- an unanswered invite disappears after this
	-- One colour per crew, for name tags. At most 8 players, so at most 8 crews at once.
	CREW_COLORS = {
		{ 255, 205, 70 },
		{ 95, 200, 255 },
		{ 130, 230, 120 },
		{ 255, 140, 190 },
		{ 255, 150, 70 },
		{ 190, 150, 255 },
		{ 110, 235, 215 },
		{ 255, 110, 105 },
	} :: { { number } },

	-- Cash bonus for Roblox friends in the same server
	FRIEND_BONUS = 0.1,
	FRIEND_BONUS_MAX = 0.3,

	-- Inviting a new player: both get the reward once the newcomer has really played.
	REFERRAL_SECONDS = 600,
	REFERRAL_DIGS = 30, -- and dug this often, so leaving fake accounts open earns nothing
	REFERRAL_CASH = 500, -- the inviter's is multiplied by Daily.TIER_FACTOR of their vehicle...
	REFERRAL_TIER_MAX = 40, -- ...but by this at most, so fake accounts are not worth making
	REFERRAL_POTION_SECONDS = 900, -- luck potion
	REFERRAL_DAILY_CAP = 10, -- rewards an inviter can collect per game day; the rest wait
}
