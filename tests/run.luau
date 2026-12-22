--!strict
-- Runs every Lune test file. Usage: lune run tests/run

local suites = {
	"NumberFormatTest",
	"MultipliersTest",
	"WeightedTableTest",
	"ConfigTest",
	"EmojiTest",
	"CargoLogicTest",
	"StealRulesTest",
	"BuyersTest",
	"CollectionLogicTest",
	"GameDayTest",
	"DayNightTest",
	"ShopHoursTest",
	"WorkerLogicTest",
	"VillagerLogicTest",
	"StoryLogicTest",
	"MigrateTest",
	"DailyLogicTest",
	"ZoneTest",
	"EmpireLogicTest",
	"CrewLogicTest",
	"SocialLogicTest",
	"TutorialTest",
	"ShopTest",
	"EventTest",
	"AchievementLogicTest",
	"DigLogicTest",
	"ServerEventTest",
	"SetLogicTest",
	"ChaseRulesTest",
	"BalanceTest",
}

local failed = 0
for _, name in suites do
	local ok, err = pcall(require, "./" .. name)
	if ok then
		print("PASS " .. name)
	else
		failed += 1
		print("FAIL " .. name .. ": " .. tostring(err))
	end
end

if failed > 0 then
	error(string.format("%d test file(s) failed", failed))
end
print("All tests passed")
