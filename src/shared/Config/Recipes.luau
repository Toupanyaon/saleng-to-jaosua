--!strict
-- Factory recipes (empire level 3). Ingredients come out of the base's storage; the result goes
-- back into it. docs/plan/claude-code-prompt.md section 7.4.

export type Recipe = {
	id: string, -- also the id of the item it makes
	inputs: { { id: string, count: number } },
	seconds: number,
}

local byId: { [string]: Recipe } = {
	copperCoil = { id = "copperCoil", inputs = { { id = "copperWire", count = 20 } }, seconds = 60 },
	repairedFan = {
		id = "repairedFan",
		inputs = { { id = "oldFan", count = 1 }, { id = "copperWire", count = 2 } },
		seconds = 45,
	},
	aluminumBlock = { id = "aluminumBlock", inputs = { { id = "can", count = 50 } }, seconds = 60 },
	plasticPellets = { id = "plasticPellets", inputs = { { id = "plasticBottle", count = 50 } }, seconds = 60 },
}

return {
	byId = byId,
	order = { "copperCoil", "repairedFan", "aluminumBlock", "plasticPellets" },
}
