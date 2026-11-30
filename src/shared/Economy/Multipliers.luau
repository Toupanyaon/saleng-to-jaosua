--!strict
-- The one place where bonuses combine. Every bonus (game pass, potion, rebirth, vehicle, rank...)
-- is a Source; services collect a player's sources and call compute(). Never multiply bonuses inline.
--
--   "add"  sources for the same stat are summed:     +0.25 and +0.5  -> x1.75
--   "mult" sources for the same stat are multiplied:  x2 and x1.5     -> x3
--   result = (1 + sum of adds) * product of mults
--
-- Pure module (no Roblox APIs) so Lune can test it.

export type Stat = "cash" | "luck" | "digSpeed" | "afkIncome"

export type Source = {
	id: string, -- e.g. "gamepass:2xCash", "rebirth", "potion:luck"
	stat: Stat,
	kind: "add" | "mult",
	value: number,
}

local Multipliers = {}

local function isFinite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

function Multipliers.compute(sources: { Source }, stat: Stat): number
	local additive = 1
	local multiplicative = 1
	for _, source in sources do
		if source.stat == stat and isFinite(source.value) then
			if source.kind == "add" then
				additive += source.value
			else
				multiplicative *= source.value
			end
		end
	end
	return math.max(additive, 0) * math.max(multiplicative, 0)
end

-- Same math, itemised, for a "your bonuses" UI panel.
function Multipliers.breakdown(sources: { Source }, stat: Stat): { { id: string, text: string } }
	local lines = {}
	for _, source in sources do
		if source.stat == stat and isFinite(source.value) then
			local text = if source.kind == "add"
				then string.format("+%d%%", math.floor(source.value * 100 + 0.5))
				else string.format("x%g", source.value)
			table.insert(lines, { id = source.id, text = text })
		end
	end
	return lines
end

return Multipliers
