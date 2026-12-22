--!strict
-- Developer Products (bought as many times as you like) and the numbers behind every paid effect.
-- Create each in Creator Hub (Monetization > Developer Products) and paste its id here; 0 means
-- "not on sale yet". Cosmetics keep their own ids in Config/Cosmetics.
-- `price` (Robux) only shows when Roblox can't be asked for the real one.

export type Product = { id: number, name: string, price: number, icon: string, text: string, order: number }

-- One possible result of a paid random item. `once`: a player can only get it one time, so it
-- leaves the odds for anyone who has it.
export type Outcome = { id: string, weight: number, once: boolean? }

return {
	products = {
		luckPotion = {
			id = 0,
			name = "ยาโชค x2",
			price = 49,
			icon = "🍀",
			text = "โชค x2 นาน 15 นาที",
			order = 1,
		},
		cashPotion = {
			id = 0,
			name = "ยาเงิน x2",
			price = 49,
			icon = "💸",
			text = "ขายของได้เงิน x2 นาน 15 นาที",
			order = 2,
		},
		premiumSafe = {
			id = 0,
			name = "ตู้เซฟพรีเมียม",
			price = 99,
			icon = "🔐",
			text = "เปิดทันที ลุ้นทองคำแท่งและสีรถทองคำเปลว",
			order = 3,
		},
		serverBoost = {
			id = 0,
			name = "บูสต์ทั้งเซิร์ฟ",
			price = 149,
			icon = "🎉",
			text = "ทุกคนในเซิร์ฟโชค x1.5 นาน 10 นาที",
			order = 4,
		},
		workerCoffee = { -- R3 S5
			id = 0,
			name = "กาแฟเย็นลูกน้อง",
			price = 49,
			icon = "🥤",
			text = "ลูกน้องเร็วขึ้นเท่าตัวและไม่นอน 20 นาที",
			order = 5,
		},
	} :: { [string]: Product },

	POTION_SECONDS = 900, -- buying again adds time (the multiplier is Config/Daily's)

	-- Worker coffee: counts down only while in the game, and never speeds up offline work.
	COFFEE_SECONDS = 1200,
	COFFEE_AFK = 2, -- afkIncome "mult"

	SERVER_BOOST_LUCK = 1.5,
	SERVER_BOOST_SECONDS = 600,

	-- Game Pass effects
	VIP_CASH_BONUS = 0.2,
	DOUBLE_CASH = 2,
	LUCKY_FOREVER = 2,
	BIG_BAG_SLOTS = 10,

	-- Premium safe. Luck never changes it. The ids are items, or a cosmetic (goldLeafPaint).
	PREMIUM_SAFE = {
		{ id = "oldBanknotes", weight = 75 },
		{ id = "goldBar", weight = 23 },
		{ id = "goldLeafPaint", weight = 2, once = true },
	} :: { Outcome },
}
