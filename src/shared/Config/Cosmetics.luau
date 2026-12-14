--!strict
-- Cosmetic items: vehicle paints, horns, exhaust smoke and name titles. They change how things
-- look and sound, never how the game plays. Pure data (no Roblox APIs, no requires).
-- The ones on sale are Developer Products: create each in Creator Hub and paste its id.

export type Kind = "paint" | "horn" | "smoke" | "title"

export type Cosmetic = {
	id: string,
	name: string,
	kind: Kind,
	icon: string,
	buyable: boolean, -- false: only from rewards
	productId: number?, -- 0 or nil = not on sale yet
	price: number?, -- Robux, shown when Roblox can't be asked
	color: { number }?, -- paints: RGB
	material: string?, -- paints: Enum.Material name
	reflectance: number?, -- paints: 0..1
	pattern: string?, -- paints: "thai" = gold ornaments on the body, "map" = old-map lines (R3 S4)
	patternColor: { number }?, -- paints: RGB of the pattern (default gold)
	patternFade: number?, -- paints: 0..1 transparency of the pattern (default 0)
	colors: { { number } }?, -- smoke: RGB steps from puff to fade
	minEmpireLevel: number?, -- can only be bought from this empire level
}

local byId: { [string]: Cosmetic } = {
	-- Rewards
	silverPaint = {
		id = "silverPaint",
		name = "เงินยวง",
		kind = "paint",
		icon = "🥈",
		buyable = false, -- 7-day login streak
		color = { 205, 210, 220 },
		material = "Metal",
	},
	goldLeafPaint = {
		id = "goldLeafPaint",
		name = "ทองคำเปลว",
		kind = "paint",
		icon = "🏆",
		buyable = false, -- premium safe
		color = { 255, 200, 70 },
		material = "Metal",
		reflectance = 0.25,
	},
	-- Story rewards (R3 S4, Config/Story), never sold.
	treasureMapPaint = {
		id = "treasureMapPaint",
		name = "แผนที่สมบัติ",
		kind = "paint",
		icon = "🗺️",
		buyable = false, -- chapter 3
		color = { 196, 160, 110 },
		material = "Sand",
		pattern = "map",
		patternColor = { 92, 58, 30 },
	},
	ancientGoldPaint = {
		id = "ancientGoldPaint",
		name = "ทองโบราณ",
		kind = "paint",
		icon = "🪙",
		buyable = false, -- chapter 6
		color = { 176, 140, 64 },
		material = "Metal",
		reflectance = 0.1,
		pattern = "thai",
		patternColor = { 226, 196, 120 },
		patternFade = 0.55,
	},
	-- On sale
	chromePaint = {
		id = "chromePaint",
		name = "สีโครเมียม",
		kind = "paint",
		icon = "🪞",
		buyable = true,
		productId = 0,
		price = 99,
		color = { 225, 230, 238 },
		material = "Metal",
		reflectance = 0.55,
	},
	kranokPaint = {
		id = "kranokPaint",
		name = "ลายกนกทอง",
		kind = "paint",
		icon = "🏵️",
		buyable = true,
		productId = 0,
		price = 199,
		color = { 120, 14, 24 },
		pattern = "thai",
	},
	neonPaint = {
		id = "neonPaint",
		name = "สีนีออนเรืองแสง",
		kind = "paint",
		icon = "🌈",
		buyable = true,
		productId = 0,
		price = 149,
		color = { 60, 255, 190 },
		material = "Neon",
	},
	hornTuktuk = {
		id = "hornTuktuk",
		name = "แตรปู๊นปู๊น",
		kind = "horn",
		icon = "📯",
		buyable = true,
		productId = 0,
		price = 49,
	},
	hornMarket = {
		id = "hornMarket",
		name = "แตรรถพุ่มพวง",
		kind = "horn",
		icon = "🎶",
		buyable = true,
		productId = 0,
		price = 79,
	},
	smokeGold = {
		id = "smokeGold",
		name = "ควันท่อสีทอง",
		kind = "smoke",
		icon = "💨",
		buyable = true,
		productId = 0,
		price = 79,
		colors = { { 255, 225, 120 }, { 226, 160, 40 } },
	},
	smokeRainbow = {
		id = "smokeRainbow",
		name = "ควันท่อสีรุ้ง",
		kind = "smoke",
		icon = "🌈",
		buyable = true,
		productId = 0,
		price = 99,
		colors = {
			{ 255, 90, 90 },
			{ 255, 200, 70 },
			{ 110, 230, 110 },
			{ 90, 170, 255 },
			{ 200, 110, 255 },
		},
	},
	-- Free titles from achievements (Config/Achievements.TITLES), never sold.
	titleRookie = {
		id = "titleRookie",
		name = "นักคุ้ยมือใหม่",
		kind = "title",
		icon = "🔰",
		buyable = false,
	},
	titleSharpEye = {
		id = "titleSharpEye",
		name = "ตาไวไฟลุก",
		kind = "title",
		icon = "👀",
		buyable = false,
	},
	titleGoldHands = {
		id = "titleGoldHands",
		name = "มือทองคำ",
		kind = "title",
		icon = "🤲",
		buyable = false,
	},
	titleAntiqueSage = {
		id = "titleAntiqueSage",
		name = "เซียนของเก่า",
		kind = "title",
		icon = "🏺",
		buyable = false,
	},
	titleYardBoss = {
		id = "titleYardBoss",
		name = "ขาใหญ่ลานขยะ",
		kind = "title",
		icon = "💪",
		buyable = false,
	},
	titleSalengKing = {
		id = "titleSalengKing",
		name = "ราชาซาเล้ง",
		kind = "title",
		icon = "🛺",
		buyable = false,
	},
	titleJunkLegend = {
		id = "titleJunkLegend",
		name = "ตำนานกองขยะ",
		kind = "title",
		icon = "🏆",
		buyable = false,
	},
	-- Story titles (R3 S4, Config/Story), never sold.
	titleStory1 = {
		id = "titleStory1",
		name = "นักล่าสมบัติฝึกหัด",
		kind = "title",
		icon = "🧭",
		buyable = false, -- chapter 1
	},
	titleStory2 = {
		id = "titleStory2",
		name = "เจ้าแห่งราตรี",
		kind = "title",
		icon = "🌙",
		buyable = false, -- chapter 2
	},
	titleStory4 = {
		id = "titleStory4",
		name = "หัวหน้าคนงาน",
		kind = "title",
		icon = "👷",
		buyable = false, -- chapter 4
	},
	titleStory5 = {
		id = "titleStory5",
		name = "คู่แข่งเสี่ย",
		kind = "title",
		icon = "⚔️",
		buyable = false, -- chapter 5
	},
	titleStory6 = {
		id = "titleStory6",
		name = "ทายาทเถ้าแก่เฮง",
		kind = "title",
		icon = "🧰",
		buyable = false, -- chapter 6
	},
	-- Free titles from finishing collection-book sets (Config/CollectionSets), never sold.
	titleSetCommunity = {
		id = "titleSetCommunity",
		name = "ลูกหลานชุมชน",
		kind = "title",
		icon = "🏘️",
		buyable = false,
	},
	titleSetNightMarket = {
		id = "titleSetNightMarket",
		name = "เจ้าแห่งตลาดไฟ",
		kind = "title",
		icon = "🏮",
		buyable = false,
	},
	titleSetTemple = {
		id = "titleSetTemple",
		name = "ผู้รู้ย่านเก่า",
		kind = "title",
		icon = "🛕",
		buyable = false,
	},
	titleSetNight = {
		id = "titleSetNight",
		name = "ราชาราตรี",
		kind = "title",
		icon = "🌙",
		buyable = false,
	},
	titleSetFactory = {
		id = "titleSetFactory",
		name = "นายช่างโรงงาน",
		kind = "title",
		icon = "🏭",
		buyable = false,
	},
	titleSetSongkran2027 = {
		id = "titleSetSongkran2027",
		name = "ขาประจำสงกรานต์",
		kind = "title",
		icon = "💦",
		buyable = false,
	},
	titleBoss = {
		id = "titleBoss",
		name = "เถ้าแก่",
		kind = "title",
		icon = "🏷️",
		buyable = true,
		productId = 0,
		price = 49,
	},
	titleJaosua = {
		id = "titleJaosua",
		name = "เจ้าสัว",
		kind = "title",
		icon = "👑",
		buyable = true,
		productId = 0,
		price = 99,
		minEmpireLevel = 3,
	},
}

return {
	byId = byId,
	-- Shop order; rewards come first and show only to those who have them.
	order = {
		"silverPaint",
		"goldLeafPaint",
		"chromePaint",
		"neonPaint",
		"kranokPaint",
		"treasureMapPaint",
		"ancientGoldPaint",
		"hornTuktuk",
		"hornMarket",
		"smokeGold",
		"smokeRainbow",
		"titleRookie",
		"titleSharpEye",
		"titleGoldHands",
		"titleAntiqueSage",
		"titleYardBoss",
		"titleSalengKing",
		"titleJunkLegend",
		"titleSetCommunity",
		"titleSetNightMarket",
		"titleSetTemple",
		"titleSetNight",
		"titleSetFactory",
		"titleSetSongkran2027",
		"titleStory1",
		"titleStory2",
		"titleStory4",
		"titleStory5",
		"titleStory6",
		"titleBoss",
		"titleJaosua",
	},
	HORN_COOLDOWN = 3, -- seconds
}
