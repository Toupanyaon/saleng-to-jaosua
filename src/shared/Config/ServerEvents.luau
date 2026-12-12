--!strict
-- Server events (round 2, phase R3): every INTERVAL seconds one of `kinds` starts, never the same
-- kind twice in a row. Rules: docs/GAME_DESIGN.md "อีเวนต์ในเซิร์ฟ".
-- Pure data (no Roblox APIs, no requires).

return {
	INTERVAL = 600,
	INTERVAL_STUDIO = 120,
	kinds = { "truck", "dealer", "rain" },

	-- Dealer van: parks at a random EventSpawn and buys one category at DEALER_MULT x the best
	-- price any shop pays today. Not a safe zone.
	DEALER_SECONDS = 180,
	DEALER_MULT = 2,
	DEALER_BUYER = "dealerVan",
	DEALER_CATEGORIES = { "electronics", "antique", "metal" },

	-- Downpour: every pile luck x RAIN_LUCK ("things float up") and every vehicle at RAIN_SPEED.
	RAIN_SECONDS = 180,
	RAIN_LUCK = 1.3,
	RAIN_SPEED = 0.85,

	-- Item categories (Config/Items `category`), as shown to players.
	CATEGORY_NAMES = {
		electronics = "เครื่องใช้ไฟฟ้า",
		antique = "ของโบราณ",
		metal = "ของโลหะ",
		general = "ของทั่วไป",
		valuable = "ของมีค่า",
	} :: { [string]: string },
}
