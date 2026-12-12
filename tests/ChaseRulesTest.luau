--!strict
-- Chasing a thief to take the item back (phase R5): who, how near, how long, and whether the item
-- is still there.
local ChaseRules = require("../src/shared/Steal/ChaseRules")

assert(ChaseRules.CHASE_SECONDS == 15, "15 seconds to chase")
assert(ChaseRules.RANGE == 8 and ChaseRules.HOLD_DURATION == 1, "within 8 studs, hold 1 second")
assert(ChaseRules.THIEF_BAN == 60 and ChaseRules.ANNOUNCE_RADIUS == 50, "60 s ban, heard within 50 studs")

local function facts(overrides: { [string]: any }): ChaseRules.Facts
	local base: { [string]: any } = {
		now = 1010,
		stolenAt = 1000,
		isOwner = true,
		ownerCrew = false,
		distance = 5,
		heldSeconds = ChaseRules.HOLD_DURATION,
		itemInBag = true,
	}
	for key, value in overrides do
		base[key] = value
	end
	return (base :: any) :: ChaseRules.Facts
end

local function expect(allowed: boolean, f: ChaseRules.Facts, label: string)
	local ok, reason = ChaseRules.check(f)
	assert(
		ok == allowed,
		label .. (if allowed then " should be allowed: " .. tostring(reason) else " should be blocked")
	)
	if not allowed then
		assert(type(reason) == "string" and #reason > 0, label .. " needs a reason for the toast")
	end
end

expect(true, facts({}), "owner in time, near, held, item there")
expect(true, facts({ isOwner = false, ownerCrew = true }), "owner's crew may claim for them")
expect(false, facts({ isOwner = false }), "a stranger may not claim")
-- Time
expect(true, facts({ now = 1014.9 }), "just inside 15 s")
expect(false, facts({ now = 1015 }), "15 s are over")
assert(ChaseRules.timeLeft(1000, 1004) == 11 and ChaseRules.timeLeft(1000, 1100) == 0, "time left")
-- Distance (8 studs + 2 tolerance)
expect(true, facts({ distance = 10 }), "at the edge")
expect(false, facts({ distance = 10.5 }), "too far")
-- Hold
expect(false, facts({ heldSeconds = 0 }), "no hold (cheat skipping the prompt)")
expect(true, facts({ heldSeconds = ChaseRules.HOLD_DURATION - ChaseRules.HOLD_TOLERANCE }), "lag tolerance")
expect(false, facts({ heldSeconds = ChaseRules.HOLD_MAX + 1 }), "stale hold")
-- Item gone (sold or loaded onto a vehicle)
expect(false, facts({ itemInBag = false }), "item no longer in the thief's bag")

-- Where it goes back
assert(ChaseRules.returnTo(1, 0) == "bag", "bag first")
assert(ChaseRules.returnTo(0, 3) == "vehicle", "then the vehicle")
assert(ChaseRules.returnTo(0, 0) == "cash", "both full: cash")

-- Ban
assert(ChaseRules.banLeft(nil, 5) == 0, "never caught")
assert(ChaseRules.banLeft(1060, 1000) == 60 and ChaseRules.banLeft(1060, 1070) == 0, "ban counts down")
