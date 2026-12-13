--!strict
-- Day and night (R3 S1, docs/plan/r3-claude-code-prompt.md section 3). Every server sees the same
-- time: the cycle runs on the real clock (os.time()). Day comes first in each cycle.

return {
	CYCLE = 1200, -- seconds per day + night
	DAY_SECONDS = 840, -- 14 minutes of day, then 6 of night
	NIGHT_LUCK = 1.5, -- luck multiplier at night (Source "night")
	NIGHT_DIG_SPEED = 0.8, -- dig speed multiplier at night: a dig takes 1 / 0.8 = 1.25x longer
	NIGHT_SHOP_BONUS = 0.2, -- +20% at these shops at night (Source "night:shop")
	NIGHT_SHOPS = { "antiqueShop", "goldShop" },
	NIGHT_ITEM_CHANCE = 0.04, -- at night, a normal pile's dig gives a night item instead
	-- Lighting.ClockTime: day runs 06:00 -> 18:00, night 18:00 -> 06:00.
	DAY_START_CLOCK = 6,
	NIGHT_START_CLOCK = 18,
}
