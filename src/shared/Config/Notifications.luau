--!strict
-- Messages sent to players outside the game (they must opt in first). Write each text in Creator
-- Hub (Engagement > Notifications) and paste its asset id here; "" turns that message off.
-- How to set it up: docs/plan/QUESTIONS.md, phase 7.

return {
	messages = {
		-- โกดังเต็มแล้ว! ลูกน้องรอให้คุณมาขนของ
		storageFull = "",
		-- รางวัลล็อกอินวันที่ {day} รออยู่
		login = "",
		-- อีเวนต์ {event} เริ่มแล้ว
		event = "",
	} :: { [string]: string },

	MIN_DELAY = 3600, -- never sooner than this many seconds after leaving
	LOGIN_HOUR = 18, -- Thai time, the day after they left
	EVENT_HOUR = 10, -- Thai time, the day an event starts
	EVENT_AHEAD_DAYS = 7, -- events starting within this many days of leaving
}
