--!nocheck
-- โซนตลาดกลางคืน: x -190..190, z 160..400. Two lanes of stalls (z = 228 and z = 320) cross the
-- main road; the antique shop is at the west end of the first, the gold shop at the east end of
-- the second.

local Kit = require("./kit")
local Props = require("./props")
local C, rgb, pick = Kit.C, Kit.rgb, Kit.pick

local FOOD = {
	"หมูปิ้ง",
	"ผัดไทย",
	"ไก่ทอด",
	"ชานมไข่มุก",
	"ขนมครก",
	"ส้มตำ",
	"โรตี",
	"ปลาหมึกย่าง",
	"น้ำปั่น",
	"ลูกชิ้นทอด",
	"เสื้อผ้า",
	"รองเท้ามือสอง",
	"ของเล่นเก่า",
	"เคสมือถือ",
}
local SIDE_SHOPS = {
	"คาราโอเกะ",
	"ร้านนวด",
	"เกมตู้",
	"โรงหนังเก่า",
	"ของฝาก",
}
local BACK_SHOPS = {
	"ข้าวต้มโต้รุ่ง",
	"โรงแรมตลาด",
	"ร้านขายยา",
	"ร้านเพลง",
	"บะหมี่เกี๊ยว",
	"ร้านถ่ายรูป",
}
local NEON = { rgb(255, 90, 170), rgb(90, 230, 240), rgb(255, 214, 90), rgb(150, 255, 140) }

return function(root)
	Kit.seed(23)
	local g = Kit.group("NightMarket", root)

	local n = 0
	for _, lane in { 228, 320 } do
		for _, side in { -1, 1 } do
			for i = 0, 6 do
				local x = side * (34 + i * 14)
				for _, row in { { lane + 17, 0 }, { lane - 17, 180 } } do
					n += 1
					Props.stall(g, x, row[1], row[2], { sign = FOOD[(n - 1) % #FOOD + 1], light = n % 3 == 0 })
				end
			end
			-- Lights over the lane.
			for i = 0, 3 do
				local x = side * (27 + i * 28)
				for _, z in { lane - 15, lane + 15 } do
					g:box(0.6, 17, 0.6, x, 0, z, C.dark, { solid = true })
				end
				local colors = if i % 2 == 0 then NEON else nil
				Props.stringLights(g, { x, 17, lane - 15 }, { x, 17, lane + 15 }, true, colors)
			end
		end
	end

	-- Lights over the main road, leaving the lane mouths open.
	for i, z in { 176, 202, 254, 280, 302 - 8, 346, 372, 390 } do
		for _, x in { -20, 20 } do
			g:box(0.7, 21, 0.7, x, 0, z, C.redDark, { solid = true })
		end
		Props.stringLights(g, { -20, 21, z }, { 20, 21, z }, i % 2 == 1, nil)
	end

	for _, side in { -1, 1 } do
		-- Eating areas and carts.
		for i = 0, 2 do
			Props.dining(g, side * (92 + i * 9), 268)
			Props.dining(g, side * (92 + i * 9), 280)
		end
		Props.cart(g, side * 32, 266, side * 90, "ไอติมกะทิ")
		Props.cart(g, side * 32, 284, side * 90, "น้ำแข็งไส")
		Props.cart(g, side * 34, 184, side * 90, "ข้าวโพดปิ้ง")
		-- Neon shophouses along the sides and the north wall.
		for i = 0, 2 do
			Props.shophouse(g, side * 170, 262 + i * 14, side * 90, {
				glow = true,
				sign = pick(SIDE_SHOPS),
				signBg = rgb(40, 24, 60),
				signFg = NEON[i % #NEON + 1],
				color = rgb(120 + i * 14, 92, 120),
				floors = 3,
			})
		end
		for i = 0, 9 do
			Props.shophouse(g, side * (40 + i * 14), 381, 0, {
				glow = true,
				sign = pick(BACK_SHOPS),
				signBg = rgb(60, 20, 40),
				signFg = NEON[i % #NEON + 1],
				color = rgb(130, 100 + i * 4, 110),
				floors = 2 + i % 3,
			})
		end
	end

	-- The ferris wheel behind the east wall.
	local wheel = g:sub("FerrisWheel", 240, 290, 90)
	for _, x in { -14, 14 } do
		wheel:bar({ x, 0, 0 }, { 0, 48, 0 }, 2.4, C.white)
	end
	wheel:box(5, 5, 6, 0, 45.5, 0, C.gold, { mat = "Neon" })
	local spokes = 12
	for i = 1, spokes do
		local a, b = i / spokes * math.pi * 2, (i + 1) / spokes * math.pi * 2
		local ax, ay = math.cos(a) * 38, 48 + math.sin(a) * 38
		local bx, by = math.cos(b) * 38, 48 + math.sin(b) * 38
		wheel:bar({ 0, 48, 0 }, { ax, ay, 0 }, 0.8, C.white)
		wheel:bar({ ax, ay, 0 }, { bx, by, 0 }, 1.4, NEON[i % #NEON + 1], { mat = "Neon" })
		wheel:box(6, 6, 5, ax, ay - 8, 0, pick({ C.red, C.gold, rgb(70, 130, 200) }))
	end

	for _, p in { { 150, 206 }, { -150, 350 }, { 150, 250 }, { -150, 298 } } do
		Props.lamp(g, p[1], p[2], if p[1] > 0 then 90 else -90, true)
	end
end
