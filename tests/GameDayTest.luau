--!strict
local GameDay = require("../src/shared/Time/GameDay")

-- 2026-12-10 00:00 Thai time = 2026-12-09 17:00 UTC.
local thaiMidnight = 1796835600 -- 2026-12-09T17:00:00Z
local dayAtMidnight = GameDay.index(thaiMidnight)
assert(GameDay.index(thaiMidnight - 1) == dayAtMidnight - 1, "one second before Thai midnight is the previous day")
assert(GameDay.index(thaiMidnight + 86399) == dayAtMidnight, "the whole Thai day has one index")
assert(GameDay.secondsUntilNext(thaiMidnight) == 86400, "right at midnight a full day remains")
assert(GameDay.secondsUntilNext(thaiMidnight + 3600) == 82800, "an hour in, 23 hours remain")

-- fromDate agrees with index for the same Thai date.
assert(GameDay.fromDate(2026, 12, 10) == dayAtMidnight, "fromDate(2026-12-10) should match index at Thai midnight")
assert(GameDay.fromDate(1970, 1, 1) == 0, "day 0 is 1970-01-01")
assert(GameDay.fromDate(2027, 3, 1) - GameDay.fromDate(2027, 2, 28) == 1, "2027 is not a leap year")
assert(GameDay.fromDate(2028, 3, 1) - GameDay.fromDate(2028, 2, 28) == 2, "2028 has a 29 February")

return nil
