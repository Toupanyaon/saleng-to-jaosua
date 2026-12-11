--!nocheck
-- โซนย่านวัด: x -190..190, z 400..690. Old wooden houses around a square with one giant tree. The
-- temple itself is scenery only, behind its wall: no statues and nothing a monk uses, on purpose.

local roblox = require("@lune/roblox")

local Kit = require("./kit")
local Props = require("./props")
local C, rgb, rand = Kit.C, Kit.rgb, Kit.rand
local CFrame = roblox.CFrame

-- A temple hall seen from far away: white walls under three layers of steep roof.
local function hall(g, x, z, s, tile)
	local m = g:sub("TempleHall", x, z, 0)
	m:box(40 * s, 4 * s, 30 * s, 0, 0, 0, C.white)
	m:box(34 * s, 18 * s, 24 * s, 0, 4 * s, 0, C.white)
	for i = -2, 2 do
		m:box(3 * s, 9 * s, 0.6, i * 6.4 * s, 8 * s, -12.1 * s, C.gold)
	end
	-- Ridges run along Z: gable ends face the village.
	local roof = m:sub("Roof", 0, 0, 90)
	for layer = 0, 2 do
		local w, d, h = (44 - layer * 10) * s, (32 + layer * 3) * s, (15 - layer) * s
		local y = (21 + layer * 5) * s
		local color = if layer == 1 then rgb(40, 110, 80) else tile
		roof:gable(d, h, w, 0, y, 0, color)
		roof:box(d + 1, 0.9 * s, 1.2 * s, 0, y + h, 0, C.gold)
		-- The gold triangle on the gable end, and the horn on its peak.
		local gable = m:sub("Gable", 0, -d / 2 - 0.3, 90)
		gable:gable(0.5, h * 0.72, w * 0.72, 0, y, 0, C.gold)
		m:box(1.1 * s, 6 * s, 1.1 * s, 0, y + h - s, -d / 2 - s, C.gold, {
			rot = CFrame.Angles(math.rad(-25), 0, 0),
		})
		for _, side in { -1, 1 } do
			m:box(5 * s, 1.1 * s, 1.1 * s, side * (w / 2), y, -d / 2, C.gold, {
				rot = CFrame.Angles(0, 0, math.rad(side * 24)),
			})
		end
	end
end

return function(root)
	Kit.seed(37)
	local g = Kit.group("Temple", root)

	-- The giant rain tree in the middle of the square.
	local tree = g:sub("RainTree", 0, 556)
	tree:box(72, 0.6, 40, 0, 0, 0, rgb(120, 150, 84), { mat = "Grass", solid = true })
	tree:box(9, 26, 9, 0, 0, 0, C.woodDark, { mat = "Wood", solid = true })
	tree:box(15, 3, 13, 0, 0, 0, C.woodDark, { mat = "Wood", solid = true })
	for i = 0, 5 do
		tree:box(3, 22, 3, 0, 9, 0, C.woodDark, {
			mat = "Wood",
			rot = Kit.yaw(i * 60) * CFrame.Angles(math.rad(58), 0, 0) * CFrame.new(0, 11, 0),
		})
	end
	for i = 0, 11 do
		local a = math.rad(i * 30)
		local r = if i % 2 == 0 then 22 else 13
		local color = Kit.pick({ C.leaf, C.leafDark, C.leafLight })
		tree:box(rand(18, 24), rand(6, 9), rand(18, 24), math.cos(a) * r, rand(25, 31), math.sin(a) * r * 0.8, color, {
			mat = "Grass",
			rot = Kit.yaw(i * 17),
		})
	end
	tree:box(26, 9, 24, 0, 34, 0, C.leaf, { mat = "Grass" })
	for _, p in { { -18, -12 }, { 18, -12 }, { -18, 12 }, { 18, 12 } } do
		tree:box(8, 1.6, 2, p[1], 0.6, p[2], C.woodLight, { mat = "WoodPlanks" })
	end

	-- Wooden houses: x, z, yaw.
	for _, h in
		{
			{ -70, 440, -90 },
			{ 70, 440, 90 },
			{ -70, 474, -90 },
			{ 70, 474, 90 },
			{ -118, 474, 180 },
			{ 118, 474, 180 },
			{ -160, 474, 180 },
			{ 160, 474, 180 },
			{ 172, 596, 90 },
			{ -160, 600, -90 },
			{ 110, 650, 0 },
			{ 150, 650, 0 },
			{ -104, 652, 0 },
			{ -62, 652, 0 },
			{ 62, 652, 0 },
		}
	do
		Props.woodHouse(g, h[1], h[2], h[3])
	end

	-- A lotus pond.
	local pond = g:sub("Pond", -155, 645)
	pond:box(44, 0.2, 34, 0, 0, 0, rgb(150, 140, 120), { mat = "Cobblestone" })
	pond:box(40, 0.3, 30, 0, 0, 0, rgb(70, 130, 140), { mat = "Glass" })
	for _ = 1, 12 do
		local x, z = rand(-17, 17), rand(-12, 12)
		pond:box(3, 0.1, 3, x, 0.32, z, C.leaf, { rot = Kit.yaw(rand(0, 90)) })
		if rand(0, 1) < 0.5 then
			pond:box(0.9, 0.9, 0.9, x, 0.4, z, rgb(240, 150, 190))
		end
	end

	-- Trees, lamps and carts.
	for _, p in
		{
			{ -30, 424 },
			{ 30, 424 },
			{ -110, 424 },
			{ 110, 424 },
			{ -160, 430 },
			{ 160, 430 },
			{ -178, 520 },
			{ 178, 520 },
			{ -128, 628 },
			{ 100, 625 },
			{ -30, 664 },
			{ 30, 664 },
			{ 140, 590 },
			{ -128, 580 },
			{ -178, 570 },
			{ 60, 630 },
			{ -60, 630 },
		}
	do
		Props.tree(g, p[1], p[2], rand(1.1, 1.7))
	end
	for _, p in { { -95, 430 }, { 95, 452 }, { 110, 566 }, { -178, 622 }, { 128, 668 } } do
		Props.banana(g, p[1], p[2])
	end
	for _, p in { { -19, 430, -90 }, { 19, 478, 90 }, { -84, 540, -90 }, { 84, 570, 90 } } do
		Props.lamp(g, p[1], p[2], p[3])
	end
	Props.cart(g, 40, 488, 180, "ขนมไทยโบราณ")
	Props.cart(g, -40, 488, 180, "กาแฟโบราณ")

	-- The temple wall, and beyond it the halls (out of reach).
	local wall = g:sub("TempleWall", 0, 676)
	for i = -9, 9 do
		wall:box(20, 11, 2, i * 20, 0, 0, C.white, { solid = true })
		wall:gable(20, 2.4, 4.4, i * 20, 11, 0, rgb(176, 84, 50))
		wall:box(3, 13, 3.4, i * 20 - 10, 0, 0, C.white)
		wall:gable(4, 2, 4.4, i * 20 - 10, 13, 0, C.gold)
	end
	hall(g, 0, 750, 1.6, rgb(190, 78, 48))
	hall(g, -108, 742, 1.05, rgb(176, 70, 46))
	hall(g, 112, 742, 1.15, rgb(200, 96, 52))
	for i = -8, 8 do
		Props.tree(g, i * 22 + rand(-5, 5), 688 + rand(0, 8), rand(1.2, 1.7))
	end
end
