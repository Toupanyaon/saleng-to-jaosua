--!strict
-- New-player tutorial: ป้าแจ่ม at the scrap shop walks a new player through the first loop.
-- Pure data (no Roblox APIs, no requires). Data.TutorialStep: 0 not started, 1..6, 99 done/skipped.

return {
	DONE_STEP = 99,
	REWARD = 100, -- cash for finishing
	FINISH_SECONDS = 6, -- how long the last line stays up
	WELCOME_SECONDS = 2,

	WELCOME = "ยินดีต้อนรับสู่ ซาเล้ง สู่ เจ้าสัว!",
	NPC_NAME = "ป้าแจ่ม",
	NPC_ICON = "👵",

	-- id: the step's name in the analytics funnel.
	STEPS = {
		{ id = "summon", text = "มาๆ หลานเอ๊ย เรียกรถคู่ใจก่อน" },
		{
			id = "dig",
			text = "ไปคุ้ยกองขยะตรงนั้น กดค้างไว้นะ",
		},
		{ id = "load", text = "กระสอบเต็มแล้ว เทขึ้นรถเลย" },
		{ id = "sell", text = "ขับมาขายที่ร้านป้า" },
		{
			id = "buyTool",
			text = "มีเงินแล้ว ซื้อไม้เขี่ยไว้คุ้ยไวขึ้น",
		},
		{
			id = "finish",
			text = "เก่งมาก! ทีนี้ไปหาของแรร์มาให้ป้าดูนะ",
		},
	} :: { { id: string, text: string } },

	-- Step 5 while the first sales haven't paid for the tool yet.
	NEED_MORE = "ขาดอีกนิดเดียว คุ้ยเพิ่มแล้วเอามาขายป้าอีกรอบนะ",
}
