--!strict
-- Map zones (docs/plan/claude-code-prompt.md section 6.1). A zone is unlocked once per player by
-- owning a big enough vehicle and paying the price at its gate. Map parts tagged ZoneVolume /
-- ZoneGate carry a ZoneId attribute naming one of these.

export type Zone = {
	id: string,
	name: string,
	icon: string,
	cost: number,
	requiresVehicle: string?, -- vehicle id in Config/Upgrades; this tier or above
	shops: { string },
	piles: { string },
}

local byId: { [string]: Zone } = {
	community = {
		id = "community",
		name = "ชุมชน",
		icon = "🏘️",
		cost = 0,
		shops = { "scrapShop", "repairShop", "factoryBuyer" },
		piles = { "household", "electronics", "restaurantBack", "repairBack", "canalSide" },
	},
	nightMarket = {
		id = "nightMarket",
		name = "ตลาดกลางคืน",
		icon = "🏮",
		cost = 13000,
		requiresVehicle = "motorSaleng",
		shops = { "antiqueShop", "goldShop" },
		piles = { "market", "nightMarket", "restaurantBack" },
	},
	temple = {
		id = "temple",
		name = "ย่านวัด",
		icon = "🌳",
		cost = 110_000,
		requiresVehicle = "pickup",
		shops = { "brassShop" },
		piles = { "templeDistrict", "canalSide" },
	},
}

return {
	byId = byId,
	order = { "community", "nightMarket", "temple" },
	DEFAULT_ID = "community", -- free for everyone; also where players are sent back to
	CHECK_INTERVAL = 1, -- seconds between server position checks
}
