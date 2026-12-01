--!strict
-- Builds a throwaway test map when the place has no junk piles or shop yet, so the game is
-- playable straight after syncing with Rojo. Once real map parts carry the tags
-- (ScrapPile / ScrapShop / SafeZone / EventSpawn), this does nothing.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local DevMapService = {}

local PILE_COLORS: { [string]: Color3 } = {
	household = Color3.fromRGB(140, 110, 80),
	market = Color3.fromRGB(110, 140, 80),
	electronics = Color3.fromRGB(90, 90, 110),
}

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

function DevMapService:Start()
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
			Size = Vector3.new(600, 2, 600),
			Position = Vector3.new(0, -1, 40),
			Color = Color3.fromRGB(95, 110, 85),
			Material = Enum.Material.Asphalt,
		}, folder)
	end
	if not Workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
		local spawn = Instance.new("SpawnLocation")
		spawn.Anchored = true
		spawn.Size = Vector3.new(8, 1, 8)
		spawn.Position = Vector3.new(0, 0.5, 0)
		spawn.Duration = 0 -- no force field: the safe zone already protects new spawns
		spawn.Parent = folder
	end

	-- One shop per buyer, farther from spawn the rarer the goods it takes (see Config/Buyers).
	local shops: { { string | Vector3 | Color3 } } = {
		{ "scrapShop", Vector3.new(0, 3.5, -30), Color3.fromRGB(60, 160, 90) },
		{ "repairShop", Vector3.new(110, 3.5, 30), Color3.fromRGB(60, 120, 200) },
		{ "antiqueShop", Vector3.new(-160, 3.5, 180), Color3.fromRGB(150, 90, 50) },
		{ "goldShop", Vector3.new(200, 3.5, 270), Color3.fromRGB(230, 180, 40) },
	}
	for _, entry in shops do
		local buyerId = entry[1] :: string
		local shop = part({
			Name = "Shop_" .. buyerId,
			Size = Vector3.new(14, 7, 8),
			Position = entry[2] :: Vector3,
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
		{ "household", Vector3.new(-40, 1.5, 20) },
		{ "household", Vector3.new(40, 1.5, 20) },
		{ "market", Vector3.new(-60, 1.5, 60) },
		{ "market", Vector3.new(60, 1.5, 60) },
		{ "electronics", Vector3.new(-20, 1.5, 100) },
		{ "electronics", Vector3.new(20, 1.5, 100) },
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
end

return DevMapService
