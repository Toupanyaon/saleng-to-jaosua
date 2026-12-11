--!strict
-- The real map is Workspace.Map (map/Map.rbxm, built by tools/map). When it is there, this only
-- clears away what a new Studio place comes with. Without it, this builds a throwaway test map.
--
-- Test map layout along +Z: community (spawn, z < 160) | wall + gate | night market (160..400) | wall + gate
-- | temple district (400..700). The walls span the whole baseplate, so the gates are the only way.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Empire = require(ReplicatedStorage:WaitForChild("Shared").Config.Empire)

local DevMapService = {}

local PILE_COLORS: { [string]: Color3 } = {
	household = Color3.fromRGB(140, 110, 80),
	market = Color3.fromRGB(110, 140, 80),
	electronics = Color3.fromRGB(90, 90, 110),
	nightMarket = Color3.fromRGB(150, 70, 110),
	templeDistrict = Color3.fromRGB(120, 95, 60),
}

local HALF_WIDTH = 300 -- baseplate runs x = -300..300
local GATE_WIDTH = 28 -- wide enough for the ten-wheeler

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

-- A new place's own Baseplate would flicker through the map's ground, and players could start at
-- its spawn instead of the map's.
local function clearTemplate(map: Instance)
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end
	for _, spawn in Workspace:GetDescendants() do
		if spawn:IsA("SpawnLocation") and not spawn:IsDescendantOf(map) then
			spawn:Destroy()
		end
	end
end

function DevMapService:Start()
	local map = Workspace:FindFirstChild("Map")
	if map then
		clearTemplate(map)
	end
	if #CollectionService:GetTagged("ScrapPile") > 0 or #CollectionService:GetTagged("ScrapShop") > 0 then
		return
	end
	warn("[DevMapService] No ScrapPile/ScrapShop in the place: building a placeholder test map.")

	local folder = Instance.new("Folder")
	folder.Name = "PlaceholderMap"
	folder.Parent = Workspace

	-- A place built straight from Rojo has an empty Workspace: give players ground and a spawn.
	if not Workspace:FindFirstChild("Baseplate") then
		part({
			Name = "Baseplate",
			Size = Vector3.new(HALF_WIDTH * 2, 2, 1000),
			Position = Vector3.new(0, -1, 200),
			Color = Color3.fromRGB(95, 110, 85),
			Material = Enum.Material.Asphalt,
		}, folder)
	end
	if not Workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
		local spawn = Instance.new("SpawnLocation")
		spawn.Anchored = true
		spawn.Size = Vector3.new(8, 1, 8)
		spawn.Position = Vector3.new(0, 0.5, 8) -- facing the scrap shop, piles and plots (-Z)
		spawn.Duration = 0 -- no force field: the safe zone already protects new spawns
		spawn.Parent = folder
	end

	-- One shop per buyer, farther from spawn the rarer the goods it takes (see Config/Buyers).
	-- The last vector is the way its front (the price board) faces.
	local north, south = Vector3.zAxis, -Vector3.zAxis
	local shops: { { string | Vector3 | Color3 } } = {
		{ "scrapShop", Vector3.new(0, 3.5, -30), Color3.fromRGB(60, 160, 90), north },
		{ "repairShop", Vector3.new(110, 3.5, 30), Color3.fromRGB(60, 120, 200), -Vector3.xAxis },
		{ "factoryBuyer", Vector3.new(-230, 3.5, -200), Color3.fromRGB(110, 110, 120), Vector3.xAxis },
		{ "antiqueShop", Vector3.new(-160, 3.5, 330), Color3.fromRGB(150, 90, 50), south },
		{ "goldShop", Vector3.new(200, 3.5, 360), Color3.fromRGB(230, 180, 40), south },
		{ "brassShop", Vector3.new(150, 3.5, 620), Color3.fromRGB(190, 140, 60), south },
	}
	for _, entry in shops do
		local buyerId = entry[1] :: string
		local shop = part({
			Name = "Shop_" .. buyerId,
			Size = Vector3.new(14, 7, 8),
			CFrame = CFrame.lookAlong(entry[2] :: Vector3, entry[4] :: Vector3),
			Color = entry[3] :: Color3,
		}, folder)
		shop:SetAttribute("BuyerId", buyerId)
		CollectionService:AddTag(shop, "ScrapShop")
	end

	local safeZone = part({
		Name = "SafeZone",
		Size = Vector3.new(50, 30, 50),
		Position = Vector3.new(0, 15, -15),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, folder)
	CollectionService:AddTag(safeZone, "SafeZone")

	local layout: { { string | Vector3 } } = {
		-- Seen from the spawn, just outside the safe zone.
		{ "household", Vector3.new(-32, 1.5, -20) },
		{ "household", Vector3.new(32, 1.5, -20) },
		{ "electronics", Vector3.new(-20, 1.5, 100) },
		{ "electronics", Vector3.new(20, 1.5, 100) },
		{ "market", Vector3.new(-60, 1.5, 220) },
		{ "market", Vector3.new(60, 1.5, 220) },
		{ "nightMarket", Vector3.new(-40, 1.5, 300) },
		{ "nightMarket", Vector3.new(40, 1.5, 300) },
		{ "templeDistrict", Vector3.new(-40, 1.5, 480) },
		{ "templeDistrict", Vector3.new(40, 1.5, 480) },
		{ "templeDistrict", Vector3.new(0, 1.5, 560) },
	}
	for i, entry in layout do
		local pileType = entry[1] :: string
		local pile = part({
			Name = string.format("Pile_%s_%d", pileType, i),
			Size = Vector3.new(8, 3, 8),
			Position = entry[2] :: Vector3,
			Color = PILE_COLORS[pileType],
			Material = Enum.Material.Ground,
		}, folder)
		pile:SetAttribute("PileType", pileType)
		CollectionService:AddTag(pile, "ScrapPile")
	end

	for i, position in { Vector3.new(0, 1, 60), Vector3.new(0, 1, 130) } do
		local spot = part({
			Name = "EventSpawn" .. i,
			Size = Vector3.new(4, 1, 4),
			Position = position,
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
		}, folder)
		CollectionService:AddTag(spot, "EventSpawn")
	end

	-- Eight empire plots behind the shops: two rows facing a shared lane.
	for i = 1, Empire.PLOT_COUNT do
		local column = (i - 1) % 4
		local frontRow = i <= 4
		local position = Vector3.new(-90 + column * 60, -0.05, if frontRow then -110 else -190)
		local spot = part({
			Name = "PlotSpot" .. i,
			Size = Vector3.new(44, 0.2, 44),
			-- The plot's front (-Z) faces the lane between the rows.
			CFrame = CFrame.new(position) * CFrame.Angles(0, if frontRow then 0 else math.pi, 0),
			Color = Color3.fromRGB(150, 130, 100),
			Material = Enum.Material.Ground,
			-- Paint on the ground: a raised edge would stop the vehicles.
			CanCollide = false,
			CanQuery = false,
		}, folder)
		spot:SetAttribute("PlotIndex", i)
		CollectionService:AddTag(spot, "PlotSpot")
	end

	-- Zones: a transparent volume over each, and a wall with one gate between neighbours.
	local zones: { { string | number } } = {
		{ "community", -300, 160 },
		{ "nightMarket", 160, 400 },
		{ "temple", 400, 700 },
	}
	for i, entry in zones do
		local zoneId = entry[1] :: string
		local zMin, zMax = entry[2] :: number, entry[3] :: number
		local volume = part({
			Name = "ZoneVolume_" .. zoneId,
			Size = Vector3.new(HALF_WIDTH * 2, 80, zMax - zMin),
			Position = Vector3.new(0, 39, (zMin + zMax) / 2),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
		}, folder)
		volume:SetAttribute("ZoneId", zoneId)
		CollectionService:AddTag(volume, "ZoneVolume")

		if i > 1 then
			-- Wall halves either side of the gate, then the gate itself.
			local wallLength = HALF_WIDTH - GATE_WIDTH / 2
			for _, side in { -1, 1 } do
				part({
					Name = "ZoneWall_" .. zoneId,
					Size = Vector3.new(wallLength, 20, 2),
					Position = Vector3.new(side * (GATE_WIDTH / 2 + wallLength / 2), 10, zMin),
					Color = Color3.fromRGB(170, 40, 40),
					Material = Enum.Material.Brick,
				}, folder)
			end
			local gate = part({
				Name = "ZoneGate_" .. zoneId,
				Size = Vector3.new(GATE_WIDTH, 14, 1.5),
				Position = Vector3.new(0, 7, zMin),
				Color = Color3.fromRGB(226, 179, 60),
				Material = Enum.Material.WoodPlanks,
			}, folder)
			gate:SetAttribute("ZoneId", zoneId)
			CollectionService:AddTag(gate, "ZoneGate")
		end
	end
end

return DevMapService
