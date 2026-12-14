--!strict
local StealRules = require("../src/shared/Steal/StealRules")

local function facts(overrides: { [string]: any }): StealRules.Facts
	local base: { [string]: any } = {
		now = 1000,
		sameUser = false,
		distance = 5,
		thiefLastSteal = nil,
		victimProtectedUntil = nil,
		thiefPlaySeconds = 3600,
		victimPlaySeconds = 3600,
		thiefInSafeZone = false,
		victimInSafeZone = false,
		victimCargoCount = 5,
		thiefFreeSpace = 5,
		victimDriving = false,
		vehicleGuarded = false,
		sameCrew = false,
		heldSeconds = StealRules.HOLD_DURATION,
	}
	for key, value in overrides do
		base[key] = value
	end
	return (base :: any) :: StealRules.Facts
end

local function expectAllowed(f: StealRules.Facts, label: string)
	local ok, reason = StealRules.check(f)
	assert(ok, label .. " should be allowed, got: " .. tostring(reason))
end

local function expectBlocked(f: StealRules.Facts, label: string)
	local ok, reason = StealRules.check(f)
	assert(not ok, label .. " should be blocked")
	assert(type(reason) == "string" and #reason > 0, label .. " needs a reason for the toast")
end

expectAllowed(facts({}), "normal steal")
expectBlocked(facts({ sameUser = true }), "stealing from yourself")
expectBlocked(facts({ distance = StealRules.RANGE + 5 }), "too far")
expectBlocked(facts({ thiefPlaySeconds = 30 }), "new thief")
expectBlocked(facts({ victimPlaySeconds = 30 }), "new victim")
expectBlocked(facts({ thiefInSafeZone = true }), "thief in safe zone")
expectBlocked(facts({ victimInSafeZone = true }), "victim in safe zone")
expectBlocked(facts({ thiefLastSteal = 995 }), "thief on cooldown")
expectAllowed(facts({ thiefLastSteal = 1000 - StealRules.THIEF_COOLDOWN }), "cooldown just finished")
expectBlocked(facts({ victimProtectedUntil = 1010 }), "victim protected")
expectAllowed(facts({ victimProtectedUntil = 1000 }), "protection just ended")
expectBlocked(facts({ victimCargoCount = 0 }), "victim cargo empty")
expectBlocked(facts({ thiefFreeSpace = 0 }), "thief bag full")
expectBlocked(facts({ victimDriving = true }), "owner sitting in the vehicle")
expectBlocked(facts({ vehicleGuarded = true }), "a passenger guards the vehicle")
expectBlocked(facts({ sameCrew = true }), "stealing from your own crew")

-- The hold is timed on the server: a cheater can trigger the prompt without holding it.
expectBlocked(facts({ heldSeconds = 0 }), "instant steal")
expectBlocked(facts({ heldSeconds = -1 }), "never held")
expectBlocked(facts({ heldSeconds = StealRules.HOLD_DURATION - StealRules.HOLD_TOLERANCE - 0.1 }), "let go early")
expectAllowed(facts({ heldSeconds = StealRules.HOLD_DURATION - StealRules.HOLD_TOLERANCE }), "held, with lag")
expectAllowed(facts({ heldSeconds = StealRules.HOLD_MAX }), "held, slow connection")
expectBlocked(facts({ heldSeconds = StealRules.HOLD_MAX + 0.1 }), "a hold started long ago")

local _, cooldownReason = StealRules.check(facts({ thiefLastSteal = 995 }))
assert(
	cooldownReason == "รออีก 15 วินาที",
	"cooldown reason should count down, got " .. tostring(cooldownReason)
)

-- R5: a thief who was caught may not steal for a while.
expectBlocked(facts({ thiefBannedUntil = 1030 }), "caught thief still banned")
expectAllowed(facts({ thiefBannedUntil = 1000 }), "ban just ended")

-- R3 S4: nobody can rob a player while they watch a story scene.
expectBlocked(facts({ victimInCutscene = true }), "victim watching a cutscene")
expectAllowed(facts({ victimInCutscene = false }), "scene over")

return nil
