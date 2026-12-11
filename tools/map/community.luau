--!nocheck
-- โซนชุมชน: x -256..256, z -240..160. Spawn and the scrap shop are on the plaza east of the main
-- road; the eight plots are on the lane at z = -150; the factory buyer is in the north-west.

local Kit = require("./kit")
local Props = require("./props")
local C, rgb, rand, pick = Kit.C, Kit.rgb, Kit.rand, Kit.pick

local SIGNS = {
	"ร้านโชห่วย",
	"ก๋วยเตี๋ยวเรือ",
	"เสริมสวยเจ๊หมวย",
	"ซ่อมมือถือ",
	"ข้าวมันไก่",
	"อู่ช่างดำ",
	"ร้านตัดผมชาย",
	"ซักอบรีด",
	"ขายส่งน้ำแข็ง",
	"ชาเย็นแก้วโต",
	"หมอฟันยิ้มแฉ่ง",
	"ร้านเกม 10 บาท",
	"ข้าวแกงป้าสมร",
	"วัสดุก่อสร้าง",
}

local function trees(g, list, low, high)
	for _, p in list do
		Props.tree(g, p[1], p[2], rand(low, high))
	end
end

return function(root)
	Kit.seed(11)
	local g = Kit.group("Community", root)

	local shown = 0
	local function house(x, z, yaw)
		shown += 1
		Props.shophouse(g, x, z, yaw, {
			sign = SIGNS[(shown - 1) % #SIGNS + 1],
			signBg = pick({ C.red, rgb(40, 90, 150), rgb(40, 120, 80), rgb(150, 90, 30) }),
			signFg = C.white,
			open = shown % 2 == 0,
		})
	end
	-- Along the soi (z = 60) and the main road.
	for i = 0, 5 do
		house(-191 + i * 14, 40, 180)
		house(125 + i * 14, 40, 180)
	end
	for i = 0, 3 do
		house(-24, -76 + i * 14, -90)
	end
	for i = 0, 2 do
		house(24, -76 + i * 14, 90)
		house(73 + i * 14, 80, 0)
	end
	for i = 0, 7 do
		house(-176 + i * 14, 80, 0)
	end
	for i = 0, 3 do
		house(157 + i * 14, 80, 0)
	end

	-- Power lines along the soi and the main road, and street lamps.
	local soi, main = {}, {}
	for _, x in { -196, -154, -112, -70, -28, 28, 70, 112, 154, 196 } do
		table.insert(soi, { x, 78 })
	end
	for _, z in { -124, -80, -36, 8, 92, 130 } do
		table.insert(main, { -20.5, z, alongZ = true })
	end
	Props.powerLine(g, soi)
	Props.powerLine(g, main)
	for _, z in { -110, -30, 30, 100, 140 } do
		Props.lamp(g, 20, z, 90)
	end

	-- The plaza: paving, food carts, and bales behind the shop.
	local plaza = g:sub("Plaza", 55, 4)
	plaza:box(66, 0.1, 72, 0, 0, 0, rgb(196, 188, 176), { mat = "Concrete" })
	for i = -3, 3 do
		plaza:box(66, 0.12, 0.4, 0, 0, i * 10, rgb(176, 166, 152))
	end
	Props.cart(g, 30, 30, 180, "ลูกชิ้นปิ้ง")
	Props.cart(g, 81, 30, 180, "ชานมไข่มุก")
	for i, color in { C.tin, C.rust, rgb(120, 150, 180), rgb(190, 160, 110), C.tin, C.rust } do
		g:box(5, 4, 4, 34 + i * 7, 0, -36, color, { mat = "CorrodedMetal" })
		if i % 2 == 0 then
			g:box(4.6, 3.4, 3.8, 35 + i * 7, 4, -36, Kit.mix(color, C.dark, 0.2), { mat = "CorrodedMetal" })
		end
	end
	trees(g, { { 27, -22 }, { 84, -26 } }, 0.8, 1)

	-- The park in the west block: a sepak takraw court, benches and trees.
	local park = g:sub("Park", -120, -28)
	park:box(50, 0.1, 30, 0, 0, 0, rgb(70, 130, 110), { mat = "Concrete" })
	park:box(44, 0.16, 24, 0, 0, 0, rgb(180, 90, 70), { mat = "Concrete" })
	park:box(0.4, 0.22, 24, 0, 0, 0, C.white)
	for _, z in { -12, 12 } do
		park:box(0.5, 6, 0.5, 0, 0, z, C.dark, { solid = true })
	end
	park:box(0.2, 2.4, 24, 0, 3.4, 0, C.white, { transparency = 0.5 })
	for _, x in { -18, 0, 18 } do
		park:box(8, 1.4, 1.8, x, 0, 18, C.woodLight, { mat = "WoodPlanks", solid = true })
	end
	trees(g, {
		{ -160, -5 },
		{ -166, -58 },
		{ -126, -62 },
		{ -86, -44 },
		{ -80, 8 },
		{ -60, -40 },
		{ -190, 5 },
		{ -165, 10 },
		{ -60, 30 },
	}, 0.9, 1.3)

	for _, x in { -186, -146, -106 } do
		Props.woodHouse(g, x, -72, 180)
	end

	-- East block: wooden houses behind the shophouses.
	Props.woodHouse(g, 132, -22, 0)
	Props.woodHouse(g, 162, -22, 0)
	Props.woodHouse(g, 104, -66, 90)
	trees(g, { { 115, -2 }, { 148, -44 }, { 196, -10 }, { 92, -40 }, { 190, 8 } }, 0.8, 1.2)
	for _, p in { { 118, -42 }, { 178, -30 }, { 146, -2 } } do
		Props.banana(g, p[1], p[2])
	end

	-- Behind the northern shophouses.
	for _, x in { 150, 190, -100, -140 } do
		Props.woodHouse(g, x, 136, 180)
	end
	trees(g, {
		{ 75, 120 },
		{ 72, 150 },
		{ 125, 150 },
		{ 235, 120 },
		{ -75, 150 },
		{ -120, 112 },
		{ -170, 134 },
		{ -78, 112 },
		{ 225, 95 },
	}, 0.9, 1.4)

	-- The factory at the end of the road, behind its buyer.
	local f = g:sub("OldFactory", -218, 150)
	f:box(58, 16, 14, 0, 0, 1.5, rgb(168, 150, 130), { solid = true, mat = "Brick" })
	for i = -2, 2 do
		f:box(11, 5, 14, i * 11.4, 16, 1.5, rgb(140, 90, 72), { wedge = true })
	end
	f:box(4, 20, 4, 18, 16, 3, C.rust, { mat = "Brick" })
	f:box(4.8, 1.2, 4.8, 18, 36, 3, C.white)
	f:sign("โรงงานปลายทาง", 26, 3.4, 0, 12, -5.9, C.dark, C.gold)
	for _, x in { -248, -188 } do
		g:box(5, 5, 5, x, 0, 122, C.rust, { mat = "CorrodedMetal" })
		g:box(5, 5, 5, x, 0, 128, rgb(80, 110, 150), { mat = "CorrodedMetal" })
	end

	-- South end of the main road: the game's name, under trees.
	local board = g:sub("Billboard", 0, -192, 180)
	for _, x in { -14, 14 } do
		board:box(1.4, 20, 1.4, x, 0, 1.4, C.dark, { solid = true })
	end
	board:box(46, 16, 0.8, 0, 9, 0.6, C.gold)
	board:sign(
		"ซาเล้ง สู่ เจ้าสัว",
		44,
		14,
		0,
		10,
		0,
		C.redDark,
		C.gold,
		{ glow = true }
	)
	trees(g, { { -14, -206 }, { 14, -206 }, { 0, -226 }, { -20, -228 }, { 20, -226 } }, 1.2, 1.5)

	-- Trees and houses along the edges.
	for _, side in { -1, 1 } do
		for i = 0, 8 do
			if side > 0 or i < 8 then
				Props.tree(g, side * 246, -205 + i * 34, rand(1, 1.5))
			end
		end
		for i = 0, 5 do
			Props.tree(g, side * (150 + i * 16), -226, rand(1, 1.4))
		end
		Props.woodHouse(g, side * 172, -108, 0)
		Props.woodHouse(g, side * 172, -192, 180)
	end
	-- Hedges between neighbouring plots.
	for _, z in { -110, -190 } do
		for _, x in { -77.5, 77.5 } do
			g:box(2.4, 2.4, 42, x, 0, z, C.leafDark, { mat = "Grass" })
		end
	end
end
