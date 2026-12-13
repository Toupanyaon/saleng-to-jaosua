--!nocheck
-- Things that stand on the map. Each has its front toward local -Z.

local roblox = require("@lune/roblox")

local Kit = require("./kit")
local C, rgb, rand, pick = Kit.C, Kit.rgb, Kit.rand, Kit.pick
local CFrame = roblox.CFrame

local Props = {}

local HOUSE_COLORS = {
	rgb(236, 220, 188),
	rgb(206, 224, 214),
	rgb(240, 205, 170),
	rgb(222, 214, 232),
	rgb(228, 190, 178),
	rgb(200, 214, 228),
	rgb(238, 232, 214),
}
local AWNINGS = { rgb(190, 50, 50), rgb(60, 120, 170), rgb(70, 140, 90), rgb(226, 160, 50) }

local function tilt(degrees)
	return CFrame.Angles(math.rad(degrees), 0, 0)
end

-- ตึกแถว: the front edge is at z = 0, the building behind it. 14 wide, 18 deep.
-- Lights that switch on at night, on each player's screen (DayNightController, R3).
-- NightKind "lamp": a street lamp head. "window": a house window that glows.
local function nightLight(part, kind)
	part:AddTag("NightLight")
	part:SetAttribute("NightKind", kind)
	return part
end

function Props.shophouse(g, x, z, yaw, o)
	o = o or {}
	local m = g:sub("Shophouse", x, z, yaw)
	local floors = o.floors or pick({ 2, 3, 3, 4 })
	local height = floors * 11
	local wall = o.color or pick(HOUSE_COLORS)
	local trim = Kit.mix(wall, rgb(110, 95, 85), 0.45)
	m:box(14, height, 18, 0, 0, 9, wall, { solid = true })
	m:box(0.8, height, 0.6, -6.6, 0, -0.2, trim)
	m:box(10.5, 7.6, 0.4, 0, 0, -0.1, if o.open then C.woodDark else C.tin, { mat = "Metal" })
	if o.open then
		m:box(8.5, 2.6, 1.4, 0, 0, -0.9, C.woodLight, { mat = "WoodPlanks" })
		for i = -1, 1 do
			m:box(1.8, 1.2, 1.2, i * 2.5, 2.6, -0.9, pick(AWNINGS))
		end
	end
	m:sign(o.sign, 13, 2.4, 0, 8.5, -0.5, o.signBg, o.signFg, { glow = o.glow })
	m:box(13.6, 0.3, 5, 0, 8, -2.5, pick(AWNINGS), { mat = "Fabric", rot = tilt(-14) })
	for floor = 2, floors do
		local y = (floor - 1) * 11
		m:box(14.2, 0.6, 1.6, 0, y, -0.6, trim)
		for _, side in { -3.3, 3.3 } do
			m:box(4.2, 6, 0.3, side, y + 2.4, -0.05, C.woodDark)
			local lit = o.glow and rand(0, 1) < 0.5
			local pane = m:box(3.4, 5.2, 0.5, side, y + 2.8, -0.05, if lit then C.warm else C.glass, {
				mat = if lit then "Neon" else "Glass",
			})
			if not lit then
				nightLight(pane, "window")
			end
		end
		m:box(14, 2, 0.25, 0, y + 0.6, -1.3, trim)
		if rand(0, 1) < 0.6 then
			m:box(2.4, 1.6, 1.2, pick({ -5.6, 5.6, 0 }), y + 8.4, -0.6, C.white)
		end
	end
	m:box(14.6, 1.6, 0.8, 0, height, 0.2, trim)
	if rand(0, 1) < 0.5 then
		m:box(3.6, 4, 3.6, rand(-4, 4), height, 12, rgb(70, 120, 180))
	end
	return m
end

-- บ้านไม้เก่า on stilts, about 18 x 16.
function Props.woodHouse(g, x, z, yaw)
	local m = g:sub("WoodHouse", x, z, yaw)
	local wall = pick({ C.wood, C.woodLight, rgb(120, 98, 78) })
	local roof = pick({ rgb(150, 70, 52), rgb(112, 118, 124), rgb(128, 82, 58) })
	for _, px in { -8, 0, 8 } do
		for _, pz in { -6, 6 } do
			m:box(1, 5, 1, px, 0, pz, C.woodDark, { solid = true, mat = "Wood" })
		end
	end
	m:box(18, 0.8, 20, 0, 5, -2, C.woodDark, { mat = "WoodPlanks", solid = true })
	m:box(17, 9, 13, 0, 5.8, 1, wall, { mat = "WoodPlanks", solid = true })
	m:gable(21, 7, 19, 0, 14.6, 0, roof, { mat = "CorrodedMetal" })
	m:box(21.4, 0.8, 0.8, 0, 21.2, 0, C.woodDark)
	m:box(3.4, 6.6, 0.3, 0, 5.8, -5.6, C.woodDark, { mat = "Wood" })
	for _, px in { -5.4, 5.4 } do
		m:box(3.6, 3.8, 0.3, px, 8.2, -5.6, C.woodDark)
		nightLight(m:box(1.4, 3.4, 0.5, px - 0.8, 8.4, -5.6, rgb(160, 190, 160)), "window")
		m:box(1.4, 3.4, 0.5, px + 0.8, 8.4, -5.6, rgb(160, 190, 160))
	end
	for _, px in { -8.6, 8.6 } do
		m:box(0.4, 3, 6, px, 5.8, -8.6, wall)
		m:box(5.6, 3, 0.4, px * 0.7, 5.8, -11.6, wall)
	end
	for i = 0, 4 do
		m:box(5, 0.5, 1.2, 0, 4.6 - i * 1.05, -12.4 - i * 1.1, C.woodLight, { mat = "WoodPlanks", solid = true })
	end
	m:box(2.6, 2.8, 2.6, 7, 0, -9, rgb(120, 72, 48)) -- water jar
	m:box(3, 0.3, 3, 7, 2.8, -9, C.woodDark)
	return m
end

function Props.tree(g, x, z, scale)
	local s = scale or 1
	local m = g:sub("Tree", x, z, rand(0, 360))
	local color = pick({ C.leaf, C.leafDark, C.leafLight })
	m:box(1.8 * s, 9 * s, 1.8 * s, 0, 0, 0, C.woodDark, { solid = true, mat = "Wood" })
	m:box(10 * s, 5 * s, 10 * s, 0, 7.5 * s, 0, color, { mat = "Grass" })
	m:box(7 * s, 4 * s, 7 * s, 0.6 * s, 12 * s, 0.4 * s, Kit.mix(color, C.leafLight, 0.35), { mat = "Grass" })
	m:box(5 * s, 3.4 * s, 5 * s, 4 * s, 6.4 * s, -2 * s, color, { mat = "Grass" })
end

function Props.banana(g, x, z)
	local m = g:sub("Banana", x, z, rand(0, 360))
	m:box(1.2, 8, 1.2, 0, 0, 0, rgb(150, 160, 90))
	for i = 0, 5 do
		m:box(1.8, 0.3, 6, 0, 8, 0, pick({ C.leaf, C.leafLight }), {
			rot = Kit.yaw(i * 60) * tilt(-25) * CFrame.new(0, 0, -3),
		})
	end
end

-- Power poles along a list of points, with tangled wires between them.
function Props.powerLine(g, points)
	local m = g:sub("PowerLine", 0, 0)
	for i, p in points do
		local x, z = p[1], p[2]
		m:box(1, 28, 1, x, 0, z, C.concrete, { solid = true, mat = "Concrete" })
		m:box(if p.alongZ then 7 else 0.5, 0.5, if p.alongZ then 0.5 else 7, x, 25, z, C.dark)
		if i % 3 == 0 then
			m:box(2.4, 3.6, 2.4, x, 19, z, C.gray)
		end
		m:box(1.6, 2, 1.6, x, 15, z, C.dark)
		local n = points[i + 1]
		if n then
			local dx, dz = n[1] - x, n[2] - z
			local along = math.sqrt(dx * dx + dz * dz)
			local ox, oz = -dz / along, dx / along
			-- Each wire: how far to the side, how high, how much it sags.
			local wires =
				{ { -2.8, 25.4, 2.5 }, { 2.8, 25.4, 2.2 }, { 0.4, 16.6, 3 }, { -0.4, 16, 2.2 }, { 0, 15.2, 3.6 } }
			for _, w in wires do
				local a = { x + ox * w[1], w[2], z + oz * w[1] }
				local b = { n[1] + ox * w[1], w[2], n[2] + oz * w[1] }
				local mid = { (a[1] + b[1]) / 2, w[2] - w[3], (a[3] + b[3]) / 2 }
				m:bar(a, mid, 0.22, C.dark)
				m:bar(mid, b, 0.22, C.dark)
			end
		end
	end
end

-- A wall from (x1,z1) to (x2,z2).
function Props.wall(g, x1, z1, x2, z2, height, color, capColor, mat)
	local m = g:sub("Wall", 0, 0)
	local dx, dz = x2 - x1, z2 - z1
	local length = math.sqrt(dx * dx + dz * dz)
	local n = math.max(1, math.floor(length / 40 + 0.5))
	local yaw = math.deg(math.atan2(-dz, dx))
	for i = 1, n do
		local t = (i - 0.5) / n
		local s = m:sub("Panel", x1 + dx * t, z1 + dz * t, yaw)
		s:box(length / n, height, 2, 0, 0, 0, color, { solid = true, mat = mat or "Concrete" })
		s:box(length / n, 0.8, 3, 0, height, 0, capColor)
		s:box(2.6, height + 1.4, 2.8, -length / n / 2, 0, 0, capColor)
	end
end

-- แผงลอย: counter, canvas roof, goods, a bulb. 12 wide, front at z = 0.
function Props.stall(g, x, z, yaw, o)
	local m = g:sub("Stall", x, z, yaw)
	local canvas = pick({ rgb(200, 45, 50), rgb(50, 110, 180), rgb(60, 150, 90), rgb(235, 170, 50), rgb(150, 70, 160) })
	for _, px in { -5.5, 5.5 } do
		m:box(0.5, 9, 0.5, px, 0, 0.4, C.tin)
		m:box(0.5, 10.5, 0.5, px, 0, 7, C.tin)
	end
	m:box(11, 3, 3, 0, 0, 1.8, C.woodLight, { solid = true, mat = "WoodPlanks" })
	m:box(11.2, 1.6, 0.3, 0, 1.2, 0.2, canvas, { mat = "Fabric" })
	for i = 0, 3 do
		m:box(3, 0.3, 10, -4.5 + i * 3, 9.4, 3.2, if i % 2 == 0 then canvas else C.white, {
			mat = "Fabric",
			rot = tilt(-9),
		})
	end
	m:sign(o.sign, 8, 1.6, 0, 7.2, -0.3, C.redDark, C.warm, { glow = true })
	local goods = { rgb(230, 120, 50), rgb(220, 70, 60), rgb(120, 180, 70), rgb(240, 210, 90) }
	for i = -1, 1 do
		m:box(2.2, rand(0.6, 1.5), 1.8, i * 3.4, 3, 1.6, pick(goods))
	end
	local bulb = m:box(0.9, 0.9, 0.9, 0, 6, 1.4, C.warm, { mat = "Neon" })
	if o.light then
		Kit.light(bulb, C.warm, 22, 1.6)
	end
end

-- Table and plastic stools.
function Props.dining(g, x, z)
	local m = g:sub("Dining", x, z, rand(0, 90))
	local color = pick({ rgb(210, 60, 60), rgb(60, 110, 200), rgb(70, 160, 90) })
	m:box(3.4, 0.3, 3.4, 0, 2.4, 0, C.gray, { mat = "Metal" })
	m:box(0.5, 2.4, 0.5, 0, 0, 0, C.dark)
	for _, at in { { 2.8, 0 }, { -2.8, 0 }, { 0, 2.8 }, { 0, -2.8 } } do
		m:box(1.2, 1.5, 1.2, at[1], 0, at[2], color)
	end
end

-- รถเข็นขายของ with an umbrella.
function Props.cart(g, x, z, yaw, text)
	local m = g:sub("FoodCart", x, z, yaw)
	m:box(6, 2.2, 3, 0, 1.2, 0, C.woodLight, { solid = true, mat = "WoodPlanks" })
	m:box(6.2, 0.3, 3.2, 0, 3.4, 0, C.tin, { mat = "Metal" })
	m:box(2, 1.2, 2, -1.6, 3.7, 0, C.gray, { mat = "Metal" })
	m:box(2.4, 1.6, 2, 1.6, 3.7, 0, C.glass, { mat = "Glass", transparency = 0.4 })
	for _, px in { -2.2, 2.2 } do
		m:box(0.4, 2, 2, px, 0, 1.7, C.dark)
	end
	m:sign(text, 5.6, 1.4, 0, 1.6, -1.7, C.red, C.white)
	m:box(0.3, 8, 0.3, 0, 3, 0.8, C.tin)
	local canopy = pick({ rgb(220, 60, 60), rgb(60, 130, 200), rgb(240, 180, 50) })
	m:box(8, 0.5, 8, 0, 9.6, 0.8, canopy, { mat = "Fabric" })
	m:box(5, 0.7, 5, 0, 10.1, 0.8, C.white, { mat = "Fabric" })
end

function Props.lamp(g, x, z, yaw, lit)
	local m = g:sub("Lamp", x, z, yaw)
	m:box(0.7, 17, 0.7, 0, 0, 0, C.dark, { solid = true })
	m:box(0.5, 0.5, 5, 0, 16.6, -2.4, C.dark)
	local head = m:box(1.4, 0.5, 2.4, 0, 16.2, -4.6, C.warm, { mat = "Neon" })
	if lit then
		Kit.light(head, C.warm, 34, 1.3)
	else
		nightLight(head, "lamp")
	end
end

-- Light bulbs on a sagging line between two points.
function Props.stringLights(g, a, b, lit, colors)
	local m = g:sub("StringLights", 0, 0)
	local n = 7
	local function at(t)
		return {
			a[1] + (b[1] - a[1]) * t,
			a[2] + (b[2] - a[2]) * t - 3 * (1 - (2 * t - 1) ^ 2),
			a[3] + (b[3] - a[3]) * t,
		}
	end
	for i = 0, 3 do
		m:bar(at(i / 4), at((i + 1) / 4), 0.15, C.dark)
	end
	for i = 1, n do
		local p = at(i / (n + 1))
		local color = if colors then colors[(i - 1) % #colors + 1] else C.warm
		local bulb = m:box(0.9, 1.1, 0.9, p[1], p[2] - 1.2, p[3], color, { mat = "Neon" })
		if lit and i == 4 then
			Kit.light(bulb, C.warm, 30, 1.4)
		end
	end
end

-- Surroundings of a junk pile (the pile itself is a tagged part, see build.luau): a dirt patch,
-- a rusty fence behind it and a few things thrown away.
function Props.pileSpot(g, kind, x, z, yaw)
	local m = g:sub("PileSpot", x, z, yaw)
	m:box(16, 0.1, 16, 0, 0, 0, rgb(112, 96, 78), { mat = "Ground" })
	for i = -2, 2 do
		m:box(3.1, rand(4.4, 5.6), 0.3, i * 3.1, 0, 7.4, pick({ C.rust, C.tin, rgb(120, 130, 120) }), {
			mat = "CorrodedMetal",
			solid = true,
		})
	end
	m:box(2.2, 1.8, 2.2, -6, 0, 4.8, C.dark)
	m:box(1.8, 1.5, 1.8, -5.8, 0, 2.4, rgb(40, 46, 60))
	m:box(2.2, 3.2, 2.2, 6.2, 0, 5, rgb(60, 120, 80))
	m:box(2.4, 0.4, 2.4, 6.2, 3.2, 5, rgb(45, 95, 62))
	if kind == "electronics" then
		m:box(2.8, 5, 2.6, 6, 0, 1.6, C.white)
		m:box(2.6, 2.2, 2, -6, 0, -0.8, C.dark)
		m:box(2.1, 1.6, 0.2, -6, 0.3, -1.9, C.glass, { mat = "Glass" })
	elseif kind == "market" then
		m:box(2.6, 1.5, 2, 6, 0, 1.6, rgb(220, 170, 60))
		m:box(2.6, 1.5, 2, 6, 1.5, 1.8, rgb(90, 150, 70))
	elseif kind == "nightMarket" then
		m:box(0.4, 3, 4, 6.4, 0, 0.6, rgb(255, 90, 170), { mat = "Neon" })
		m:box(2.4, 5, 2.2, -6, 0, -1, rgb(90, 60, 160))
		m:box(1.8, 1.6, 0.2, -6, 2.8, -2.1, rgb(90, 230, 240), { mat = "Neon" })
	elseif kind == "templeDistrict" then
		m:box(3, 5, 0.3, 6.6, 0, 1, C.woodDark, { mat = "WoodPlanks", rot = tilt(12) })
		m:box(2.6, 2, 1.8, -6, 0, -0.8, C.wood, { mat = "WoodPlanks" })
		m:box(1.4, 1.8, 1.4, 5.4, 0, -1.6, C.gold, { mat = "Metal" })
	else
		m:box(3, 1.2, 1.6, 6, 0, 1.4, C.woodLight, { mat = "WoodPlanks" })
		m:box(1.6, 1.6, 1.6, 5.6, 0, -1.6, rgb(70, 110, 190))
	end
end

-- Roof, back wall and goods around a shop part (14 x 7 x 8, see build.luau) at the local origin.
function Props.shopYard(g, x, z, yaw, o)
	local m = g:sub("ShopYard", x, z, yaw)
	m:box(30, 0.12, 26, 0, 0, -7, o.floor or C.concrete, { mat = "Concrete" })
	local post = o.post or C.red
	for _, px in { -11, 11 } do
		m:box(0.8, 11, 0.8, px, 0, -8, post)
		m:box(0.8, 12.5, 0.8, px, 0, 5, post)
	end
	m:box(25, 0.5, 16, 0, 11.4, -1.6, o.roof, { mat = o.roofMat or "CorrodedMetal", rot = tilt(-5) })
	m:box(25.4, 1, 0.6, 0, 10.2, -9.6, o.trim or C.gold)
	m:box(21, 11, 0.6, 0, 0, 5.6, o.wall, { mat = o.wallMat or "CorrodedMetal", solid = true })
	-- Goods alternate left and right; the front right corner is ป้าแจ่ม's.
	for i, prop in o.props do
		local right = i % 2 == 0
		local pz = math.floor((i - 1) / 2) * 3.6 + (if right then 2 else -1.5)
		m:box(prop[1], prop[2], prop[3], if right then 13.4 else -13.4, 0, pz, prop[4], { mat = prop.mat })
	end
	return m
end

-- A gate arch over a 36 wide road, with its name on both sides.
function Props.arch(g, x, z, text, o)
	local m = g:sub("Arch", x, z, 0)
	for _, px in { -20, 20 } do
		m:box(3.6, 24, 4, px, 0, 0, o.post, { solid = true })
		m:box(4.4, 1.2, 5, px, 24, 0, o.trim)
	end
	m:box(44, 4, 3, 0, 19, 0, o.post)
	m:box(46, 1, 4, 0, 23, 0, o.trim)
	m:gable(40, 4, 8, 0, 24, 0, o.roof or o.post)
	local back = m:sub("Back", 0, 0, 180)
	for _, side in { m, back } do
		side:sign(text, 26, 3.4, 0, 19.3, -1.8, o.board or C.redDark, o.ink or C.gold, { glow = true })
	end
end

return Props
