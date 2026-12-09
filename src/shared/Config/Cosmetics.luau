--!strict
-- Cosmetic items (paints, horns, exhaust smoke, name titles). Phase 1 adds the login-streak paint;
-- the Robux shop (phase 6) adds the rest. Pure data (no Roblox APIs, no requires).

export type Cosmetic = {
	id: string,
	name: string,
	kind: "paint" | "horn" | "smoke" | "title",
	buyable: boolean, -- false: only from rewards
	color: { number }?, -- paints: RGB
	material: string?, -- paints: Enum.Material name
}

local byId: { [string]: Cosmetic } = {
	silverPaint = {
		id = "silverPaint",
		name = "เงินยวง",
		kind = "paint",
		buyable = false, -- 7-day login streak reward
		color = { 205, 210, 220 },
		material = "Metal",
	},
}

return {
	byId = byId,
}
