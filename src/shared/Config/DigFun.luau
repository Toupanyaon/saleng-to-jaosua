--!strict
-- Numbers for the small surprises of digging (round 2, phase R2): combos, double digs, lucky
-- piles and little surprises. Rules: docs/GAME_DESIGN.md "การคุ้ยมีลุ้น".
-- Pure data (no Roblox APIs, no requires).

export type Surprise = { id: string, weight: number }

return {
	-- Combo: digs no more than COMBO_WINDOW seconds apart. After every COMBO_EVERY-th dig in a
	-- combo, the next dig is a "big roll" with luck x COMBO_LUCK. Loading the bag onto the
	-- vehicle within the window keeps the combo going.
	COMBO_WINDOW = 4,
	COMBO_EVERY = 10,
	COMBO_LUCK = 1.5,

	-- Double dig: this share of digs gives a second item, rolled separately from the same pile.
	-- With a full bag the second item is paid at the scrap shop's price instead.
	DOUBLE_CHANCE = 0.05,
	DOUBLE_BUYER = "scrapShop",

	-- Lucky pile: every LUCKY_INTERVAL seconds one normal pile per zone glows gold, with luck
	-- x LUCKY_LUCK for LUCKY_SECONDS or until it is dug empty.
	LUCKY_INTERVAL = 180,
	LUCKY_INTERVAL_STUDIO = 75, -- shorter in Studio, for testing (still longer than LUCKY_SECONDS)
	LUCKY_SECONDS = 60,
	LUCKY_LUCK = 2,

	-- Small surprise: this share of digs, one of `surprises` (equal odds).
	SURPRISE_CHANCE = 0.03,
	surprises = {
		{ id = "cat", weight = 1 }, -- a stray cat brings a coin: CAT_PILE_MULT x the pile's average value
		{ id = "banknote", weight = 1 }, -- a crumpled ฿20 note
		{ id = "pigeons", weight = 1 }, -- pigeons burst out; just for fun
	} :: { Surprise },
	CAT_PILE_MULT = 5,
	BANKNOTE_CASH = 20,
}
