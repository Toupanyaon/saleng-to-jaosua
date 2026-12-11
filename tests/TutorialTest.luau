--!strict
local Tutorial = require("../src/shared/Config/Tutorial")
local TutorialLogic = require("../src/shared/Tutorial/TutorialLogic")

local function facts(over: { [string]: any }): TutorialLogic.Facts
	local f: any = { hasVehicle = false, digs = 0, loaded = false, sold = false, hasTool = false }
	for key, value in over do
		f[key] = value
	end
	return f
end

assert(#Tutorial.STEPS == TutorialLogic.LAST_STEP, "one line of text per step")
assert(TutorialLogic.advance(0, facts({})) == 1, "a new player starts at step 1")
assert(TutorialLogic.advance(1, facts({ hasVehicle = true })) == 2, "summoning finishes step 1")
assert(TutorialLogic.advance(2, facts({ hasVehicle = true, digs = 1 })) == 3, "the first dig finishes step 2")
assert(TutorialLogic.advance(3, facts({ digs = 5 })) == 3, "a full bag alone does not finish step 3")
assert(TutorialLogic.advance(3, facts({ digs = 5, loaded = true })) == 4, "loading finishes step 3")
assert(TutorialLogic.advance(3, facts({ digs = 5, sold = true })) == 5, "selling from the bag skips loading")
assert(TutorialLogic.advance(4, facts({ hasTool = true })) == 4, "the tool can't finish the selling step")
assert(TutorialLogic.advance(5, facts({ hasTool = true })) == 6, "buying the tool ends the tutorial")
-- Saved mid-way and rejoined: the vehicle is gone, but earlier steps stay done.
assert(TutorialLogic.advance(4, facts({ digs = 9 })) == 4, "steps never go backwards")
assert(
	TutorialLogic.advance(1, facts({ hasVehicle = true, digs = 1, loaded = true, sold = true, hasTool = true })) == 6,
	"doing everything at once reaches the end"
)

return nil
