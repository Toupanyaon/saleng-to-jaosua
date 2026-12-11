--!strict
-- Which tutorial step a player is on, from what they have done so far. Steps can be done early
-- (selling straight from the bag, say), so each is a fact to check rather than an event to wait for.
-- Pure module (no Roblox APIs, no requires) so Lune can test it.

export type Facts = {
	hasVehicle: boolean, -- their vehicle is out on the map
	digs: number,
	loaded: boolean, -- emptied a bag onto the vehicle
	sold: boolean,
	hasTool: boolean, -- owns anything better than bare hands
}

local TutorialLogic = {}

TutorialLogic.LAST_STEP = 6

local DONE: { (Facts) -> boolean } = {
	function(facts)
		return facts.hasVehicle
	end,
	function(facts)
		return facts.digs > 0
	end,
	function(facts)
		return facts.loaded or facts.sold
	end,
	function(facts)
		return facts.sold
	end,
	function(facts)
		return facts.hasTool
	end,
}

-- The step to show now: `step`, moved past everything already done. LAST_STEP means finished.
function TutorialLogic.advance(step: number, facts: Facts): number
	local current = math.max(step, 1)
	while DONE[current] and DONE[current](facts) do
		current += 1
	end
	return current
end

return TutorialLogic
