--!nocheck
-- Builds the game's map into map/Map.rbxm, which Rojo syncs to Workspace.Map.
--
--   lune run tools/map/build                  writes map/Map.rbxm
--   lune run tools/map/build <preview.json>   also writes every part for tools/map/preview.py
--
-- Everything the game rules need (tagged parts: piles, shops, gates, plots... see
-- docs/GAME_DESIGN.md) is made in this file and goes in the "Core" model, which is never streamed
-- out. The other files in tools/map are scenery.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local Kit = require("./kit")
local Props = require("./props")
local community = require("./community")
local nightMarket = require("./nightMarket")
local temple = require("./temple")
local C, rgb = Kit.C, Kit.rgb
local Instance, Vector3, CFrame, Enum = roblox.Instance, roblox.Vector3, roblox.CFrame, roblox.Enum

local MAX_PARTS_PER_ZONE = 3000

local map = Instance.new("Model")
map.Name = "Map"
local core = Kit.group("Core", map)
core.model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

-- Ground ------------------------------------------------------------------------------------------
core:box(1500, 4, 1700, 0, -4.6, 220, rgb(120, 150, 96), { mat = "Grass" }) -- far background
core:box(540, 4, 420, 0, -4, -50, C.grass, { mat = "Grass", solid = true, name = "Ground" })
core:box(400, 4, 240, 0, -4, 280, rgb(104, 100, 104), { mat = "Pavement", solid = true, name = "Ground" })
core:box(400, 4, 300, 0, -4, 550, rgb(146, 158, 96), { mat = "Grass", solid = true, name = "Ground" })

-- Roads: flat rectangles {x1, z1, x2, z2} that never overlap (overlaps would flicker).
local roads = {}
local function road(x1, z1, x2, z2, color, mat)
	table.insert(roads, { x1, z1, x2, z2 })
	core:box(x2 - x1, 0.1, z2 - z1, (x1 + x2) / 2, 0, (z1 + z2) / 2, color or C.asphalt, {
		mat = mat or "Asphalt",
		name = "Road",
	})
end
local function bothSides(x1, z1, x2, z2, color, mat)
	road(x1, z1, x2, z2, color, mat)
	road(-x2, z1, -x1, z2, color, mat)
end
local LANE, STONE = rgb(120, 112, 112), rgb(178, 150, 116)
road(-18, -167, 18, 400) -- the main road
bothSides(18, 44, 232, 76) -- the soi
bothSides(18, -167, 232, -133) -- the plots' lane
bothSides(204, -133, 232, 44) -- the sides of the ring
road(-232, 76, -204, 120) -- to the factory buyer
bothSides(18, 214, 172, 242, LANE, "Cobblestone") -- market lanes
bothSides(18, 306, 172, 334, LANE, "Cobblestone")
road(-18, 400, 18, 496, STONE, "Cobblestone")
road(-80, 496, 80, 530, STONE, "Cobblestone") -- around the giant tree
road(-80, 582, 80, 616, STONE, "Cobblestone")
bothSides(44, 530, 80, 582, STONE, "Cobblestone")
bothSides(80, 498, 170, 528, STONE, "Cobblestone")

-- Lane markings, pavements and zebra crossings.
local YELLOW = rgb(235, 220, 150)
for z = -118, 392, 14 do
	if z < 32 or z > 88 then
		core:box(0.6, 0.06, 6, 0, 0.1, z, YELLOW)
	end
end
for x = 35, 228, 14 do
	for _, side in { -1, 1 } do
		core:box(6, 0.06, 0.6, side * x, 0.1, 60, YELLOW)
		core:box(6, 0.06, 0.6, side * x, 0.1, -150, YELLOW)
	end
end
for _, side in { -1, 1 } do
	core:box(184, 0.14, 4, side * 111, 0, 42, C.concrete, { mat = "Concrete" })
	core:box(184, 0.14, 4, side * 111, 0, 78, C.concrete, { mat = "Concrete" })
	for i = -3, 3 do
		core:box(8, 0.06, 2.4, side * 24, 0.1, 60 + i * 4.4, C.white)
	end
end

-- Walls -------------------------------------------------------------------------------------------
local village, villageCap = rgb(206, 196, 178), rgb(168, 92, 72)
Props.wall(core, -256, -240, -256, 160, 12, village, villageCap)
Props.wall(core, 256, -240, 256, 160, 12, village, villageCap)
Props.wall(core, -256, -240, 256, -240, 12, village, villageCap)
for _, side in { -1, 1 } do
	Props.wall(core, side * 18, 160, side * 256, 160, 20, C.red, C.gold, "Brick")
	Props.wall(core, side * 190, 160, side * 190, 400, 14, rgb(90, 70, 90), rgb(60, 45, 70))
	Props.wall(core, side * 18, 400, side * 190, 400, 20, C.woodDark, C.gold, "WoodPlanks")
	Props.wall(core, side * 190, 400, side * 190, 690, 12, rgb(160, 132, 104), C.woodDark)
end
Props.arch(core, 0, 160, "🏮 ตลาดกลางคืน 🏮", {
	post = C.red,
	trim = C.gold,
	board = rgb(40, 16, 50),
	ink = rgb(255, 120, 190),
})
Props.arch(core, 0, 400, "ย่านวัด", { post = C.woodDark, trim = C.gold, roof = rgb(176, 84, 50) })

-- Tagged parts ------------------------------------------------------------------------------------
local targets = {} -- for preview.py: what a player must be able to reach

local function tagged(tag, part, attributes)
	part:AddTag(tag)
	for name, value in attributes or {} do
		part:SetAttribute(name, value)
	end
end

local spawn = Instance.new("SpawnLocation")
spawn.Name = "Spawn"
spawn.Anchored = true
spawn.Size = Vector3.new(8, 0.4, 8)
spawn.CFrame = CFrame.new(55, 0.2, 22) -- facing -Z, the scrap shop
spawn.Color = C.gold
spawn.Material = Enum.Material.SmoothPlastic
spawn.TopSurface = Enum.SurfaceType.Smooth
spawn.BottomSurface = Enum.SurfaceType.Smooth
spawn.Duration = 0 -- no force field: the safe zone already protects new spawns
spawn.Parent = core.model

local SHOPS = {
	scrapShop = {
		at = { 55, -20, 180 },
		color = rgb(60, 160, 90),
		yard = {
			roof = C.tin,
			wall = C.rust,
			props = {
				{ 3, 3, 3, C.rust, mat = "CorrodedMetal" },
				{ 3, 2, 3, rgb(190, 160, 110) },
				{ 3, 2.4, 3, rgb(120, 150, 180) },
			},
		},
	},
	repairShop = {
		at = { 131, 92, 0 },
		color = rgb(60, 120, 200),
		yard = {
			roof = rgb(60, 110, 180),
			roofMat = "SmoothPlastic",
			wall = rgb(210, 220, 230),
			wallMat = "SmoothPlastic",
			post = C.dark,
			trim = C.white,
			props = { { 3, 6, 3, C.white }, { 3, 3, 2.6, C.dark }, { 2.4, 4, 2.4, rgb(190, 200, 210) } },
		},
	},
	factoryBuyer = {
		at = { -218, 134, 0 },
		color = rgb(110, 110, 120),
		yard = {
			roof = C.dark,
			wall = C.rust,
			post = C.dark,
			props = { { 4, 4, 4, rgb(200, 130, 70), mat = "Metal" }, { 4, 3, 4, C.tin, mat = "Metal" } },
		},
	},
	antiqueShop = {
		at = { -176, 228, -90 },
		color = rgb(150, 90, 50),
		yard = {
			roof = C.woodDark,
			roofMat = "WoodPlanks",
			wall = C.wood,
			wallMat = "WoodPlanks",
			post = C.woodDark,
			props = {
				{ 2, 4, 2, rgb(150, 190, 170) },
				{ 3, 5, 2, C.wood, mat = "WoodPlanks" },
				{ 2, 3, 2, rgb(70, 110, 180) },
			},
		},
	},
	goldShop = {
		at = { 176, 320, 90 },
		color = rgb(200, 40, 40),
		yard = {
			roof = C.red,
			roofMat = "SmoothPlastic",
			wall = C.red,
			wallMat = "SmoothPlastic",
			post = C.gold,
			props = { { 2.4, 5, 2.4, C.gold }, { 2.4, 5, 2.4, C.gold } },
		},
	},
	brassShop = {
		at = { 140, 540, 0 },
		color = rgb(190, 140, 60),
		yard = {
			roof = rgb(150, 70, 52),
			wall = C.wood,
			wallMat = "WoodPlanks",
			post = C.woodDark,
			props = {
				{ 2.4, 3, 2.4, C.gold, mat = "Metal" },
				{ 3, 4.4, 2, C.wood, mat = "WoodPlanks" },
				{ 2, 2, 2, C.gold, mat = "Metal" },
			},
		},
	},
}
for _, id in { "scrapShop", "repairShop", "factoryBuyer", "antiqueShop", "goldShop", "brassShop" } do
	local shop = SHOPS[id]
	local x, z, yaw = table.unpack(shop.at)
	Props.shopYard(core, x, z, yaw, shop.yard)
	-- The part itself: its front face carries today's prices (ShopService).
	local part = core:sub("Shop", x, z, yaw):box(14, 7, 8, 0, 0, 0, shop.color, { solid = true, name = "Shop_" .. id })
	tagged("ScrapShop", part, { BuyerId = id })
	table.insert(targets, { id, x, z })
end

tagged("SafeZone", core:box(60, 30, 64, 55, 0, 2, C.white, { transparency = 1, name = "SafeZone" }))

local PILE_COLORS = {
	household = rgb(140, 110, 80),
	market = rgb(110, 140, 80),
	electronics = rgb(90, 90, 110),
	nightMarket = rgb(150, 70, 110),
	templeDistrict = rgb(120, 95, 60),
}
-- The last number turns the spot: its open side faces local -Z, its fence is behind.
local PILES = {
	{ "household", 100, -10, 90 },
	{ "household", 100, 16, 90 },
	{ "household", -40, 14, -90 },
	{ "household", -184, -34, 90 },
	{ "household", 108, 132, 90 },
	{ "electronics", -46, 116, 0 },
	{ "electronics", 46, 116, 0 },
	{ "electronics", 184, -56, -90 },
	{ "market", -72, 180, 180 },
	{ "market", 72, 180, 180 },
	{ "market", -62, 274, -90 },
	{ "market", 62, 274, 90 },
	{ "nightMarket", -144, 274, -90 },
	{ "nightMarket", 144, 274, 90 },
	{ "nightMarket", -80, 362, 0 },
	{ "nightMarket", 80, 362, 0 },
	{ "templeDistrict", -40, 452, -90 },
	{ "templeDistrict", 40, 452, 90 },
	{ "templeDistrict", -142, 546, 0 },
	{ "templeDistrict", 112, 596, 90 },
	{ "templeDistrict", -108, 600, -90 },
	{ "templeDistrict", 0, 640, 0 },
}
Kit.seed(5)
for i, p in PILES do
	Props.pileSpot(core, p[1], p[2], p[3], p[4])
	local part = core:box(8, 3, 8, p[2], 0, p[3], PILE_COLORS[p[1]], {
		solid = true,
		mat = "Ground",
		name = string.format("Pile_%s_%d", p[1], i),
	})
	tagged("ScrapPile", part, { PileType = p[1] })
	table.insert(targets, { part.Name, p[2], p[3] })
end

-- Only in the free zone: everyone must be able to reach the garbage truck's pile.
for i, p in { { -80, -62 }, { 148, -70 }, { 46, 142 }, { -46, 142 } } do
	local spot = core:box(4, 1, 4, p[1], 0, p[2], C.white, { transparency = 1, name = "EventSpawn" .. i })
	tagged("EventSpawn", spot)
	table.insert(targets, { spot.Name, p[1], p[2] })
end

for i = 1, 8 do
	local front = i <= 4
	local x = ({ -105, -50, 50, 105 })[(i - 1) % 4 + 1]
	local z = if front then -110 else -190
	-- The plot's front (-Z) faces the lane between the two rows.
	local spot = core:sub("Plot", x, z, if front then 0 else 180)
		:box(44, 0.1, 44, 0, 0, 0, rgb(150, 130, 100), { mat = "Ground", name = "PlotSpot" .. i })
	tagged("PlotSpot", spot, { PlotIndex = i })
	table.insert(targets, { spot.Name, x, if front then -128 else -172 })
end

for _, zone in { { "community", -270, 160 }, { "nightMarket", 160, 400 }, { "temple", 400, 700 } } do
	local id, z1, z2 = zone[1], zone[2], zone[3]
	local volume = core:box(540, 94, z2 - z1, 0, -4, (z1 + z2) / 2, C.white, {
		transparency = 1,
		name = "ZoneVolume_" .. id,
	})
	tagged("ZoneVolume", volume, { ZoneId = id })
end
for _, gate in { { "nightMarket", 160 }, { "temple", 400 } } do
	local part = core:box(36.4, 16, 1.5, 0, 0, gate[2], C.gold, {
		solid = true,
		mat = "WoodPlanks",
		name = "ZoneGate_" .. gate[1],
	})
	tagged("ZoneGate", part, { ZoneId = gate[1] })
end

-- Villagers' walks (R3 S3): closed loops on the road, checked clear of scenery. Each point is a
-- transparent part with VillagerId and Order; Route "community" is taPiak's walk for players who
-- have not unlocked the temple district yet. jeMuay paces in front of a night-market stall.
local VILLAGER_PATHS = {
	{ "uncleLek", "main", { { 26, 48 }, { 194, 48 }, { 194, 72 }, { 26, 72 } } },
	{ "auntSri", "main", { { -26, 48 }, { -194, 48 }, { -194, 72 }, { -26, 72 } } },
	{ "nongBall", "main", { { 38, 4 }, { 72, 4 }, { 72, 24 }, { 38, 24 } } },
	{ "jeMuay", "main", { { 56, 237 }, { 68, 237 } } },
	{ "taPiak", "main", { { -10, 60 }, { -10, 486 }, { 10, 486 }, { 10, 60 } } },
	{ "taPiak", "community", { { -10, 60 }, { -10, 150 }, { 10, 150 }, { 10, 60 } } },
}
for _, path in VILLAGER_PATHS do
	local id, route, points = path[1], path[2], path[3]
	for order, point in points do
		local part = core:box(1, 1, 1, point[1], 0, point[2], C.white, {
			transparency = 1,
			name = string.format("VillagerPath_%s_%s_%d", id, route, order),
		})
		tagged("VillagerPath", part, { VillagerId = id, Order = order, Route = route })
	end
end

-- Story markers (R3 S4): where cutscenes, the chase and the secret piles happen (Config/Story).
local Story = require("../../src/shared/Config/Story")
for name, at in Story.MAP_MARKERS do
	local part = core:box(1, 1, 1, at[1], 0.5, at[2], C.white, {
		transparency = 1,
		name = "StoryMarker_" .. name,
		rot = Kit.yaw(at[3]),
	})
	tagged("StoryMarker", part, { Name = name })
end

-- Scenery -----------------------------------------------------------------------------------------
community(map)
nightMarket(map)
temple(map)

-- The city far behind the walls.
Kit.seed(91)
local city = Kit.group("Skyline", map)
for i = 1, 34 do
	local a = i / 34 * math.pi * 2
	local x, z = math.cos(a) * Kit.rand(400, 520), 220 + math.sin(a) * Kit.rand(590, 690)
	local w, h, d = Kit.rand(34, 60), Kit.rand(60, 190), Kit.rand(34, 60)
	local color = Kit.pick({ rgb(170, 182, 200), rgb(190, 186, 190), rgb(150, 170, 190), rgb(200, 190, 176) })
	-- None behind the temple roofs.
	if not (math.abs(x) < 260 and z > 600) then
		city:box(w, h, d, x, -1, z, color)
		city:box(w + 0.6, h * 0.7, d * 0.6, x, h * 0.18, z, Kit.mix(color, rgb(70, 100, 140), 0.5), { mat = "Glass" })
		city:box(w * 0.5, 10, d * 0.5, x, h - 1, z, Kit.mix(color, C.dark, 0.2))
	end
end

-- Checks ------------------------------------------------------------------------------------------
local failed = false
local function check(ok, message)
	if not ok then
		failed = true
		print("FAIL " .. message)
	end
end

local parts = {}
for _, d in map:GetDescendants() do
	if d:IsA("BasePart") then
		table.insert(parts, d)
	end
end
for _, zone in { { "community", -1e4, 160 }, { "nightMarket", 160, 400 }, { "temple", 400, 1e4 } } do
	local count = 0
	for _, p in parts do
		if p.CFrame.Position.Z >= zone[2] and p.CFrame.Position.Z < zone[3] then
			count += 1
		end
	end
	print(string.format("%-12s %d parts", zone[1], count))
	check(count <= MAX_PARTS_PER_ZONE, zone[1] .. " has too many parts")
end

-- Nothing solid may stand on a road, except the gates.
for _, p in parts do
	if p.CanCollide and p.Name ~= "Ground" and not string.find(p.Name, "ZoneGate") then
		local c, s = p.CFrame, p.Size / 2
		local r, u, l = c.RightVector, c.UpVector, c.LookVector
		local hx = math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z
		local hy = math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z
		local hz = math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
		local at = c.Position
		for _, way in roads do
			local over = at.X + hx > way[1] + 0.3
				and at.X - hx < way[3] - 0.3
				and at.Z + hz > way[2] + 0.3
				and at.Z - hz < way[4] - 0.3
			check(
				not (over and at.Y - hy < 12),
				string.format("%s blocks a road at (%d, %d)", p:GetFullName(), at.X // 1, at.Z // 1)
			)
		end
	end
end

fs.writeFile("map/Map.rbxm", roblox.serializeModel({ map }))
print(string.format("map/Map.rbxm: %d parts", #parts))

local previewPath = process.args[1]
if previewPath then
	local out = {}
	for _, p in parts do
		if p.Transparency < 1 or p.CanCollide then
			local components = { p.CFrame:GetComponents() }
			for i, value in components do
				components[i] = math.floor(value * 1000 + 0.5) / 1000
			end
			table.insert(out, {
				c = components,
				s = { p.Size.X, p.Size.Y, p.Size.Z },
				k = { p.Color.R, p.Color.G, p.Color.B },
				w = p.ClassName == "WedgePart",
				n = p.Material == Enum.Material.Neon,
				t = p.Transparency,
				solid = p.CanCollide,
				name = p.Name,
			})
		end
	end
	fs.writeFile(previewPath, serde.encode("json", { parts = out, targets = targets }))
end
if failed then
	process.exit(1)
end
