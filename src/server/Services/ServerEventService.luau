--!strict
-- Rotating server events (Config/ServerEvents): every INTERVAL seconds one kind starts, never the
-- same kind twice in a row.
--   truck  - ScrapService drops a garbage-truck pile (unchanged from v0.1)
--   dealer - a dealer van parks at a random EventSpawn and buys one category at x2 today's best
--            price. Its body is a normal shop part (tag "ScrapShop", BuyerId "dealerVan"), so
--            ShopService does the selling with all its checks.
--   rain   - a downpour: luck x1.3 on every pile (BonusService reads "RainEndsAt") and slower
--            vehicles (VehicleController reads it too).
-- Clients learn what is on from Workspace attributes: ServerEvent, ServerEventEndsAt,
-- DealerCategory, RainEndsAt.
-- Studio only: Workspace:SetAttribute("DebugServerEvent", "dealer") starts one now.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buyers = require(Shared.Config.Buyers)
local Items = require(Shared.Config.Items)
local LootTables = require(Shared.Config.LootTables)
local ServerEventLogic = require(Shared.Events.ServerEventLogic)
local ServerEvents = require(Shared.Config.ServerEvents)

local CargoService = require(script.Parent.CargoService)
local ScrapService = require(script.Parent.ScrapService)
local Net = require(script.Parent.Parent.Net)

local SHOP_TAG = "ScrapShop"

local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

local lastKind: string? = nil
local dealerToken = 0

local ServerEventService = {}

local function announce(kind: string, endsAt: number)
	Workspace:SetAttribute("ServerEvent", kind)
	Workspace:SetAttribute("ServerEventEndsAt", endsAt)
end

local function categoryName(category: string): string
	return ServerEvents.CATEGORY_NAMES[category] or category
end

local function refreshDealerPrices()
	local category = Workspace:GetAttribute("DealerCategory")
	local dealer = Buyers.byId[ServerEvents.DEALER_BUYER]
	if type(category) ~= "string" then
		dealer.prices = {}
		return
	end
	dealer.prices = ServerEventLogic.dealerPrices(category, Items.byId, function(itemId)
		return CargoService:BestFactorToday(itemId)
	end, ServerEvents.DEALER_MULT)
end

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

local function buildVan(position: Vector3, category: string): Model
	local model = Instance.new("Model")
	model.Name = "DealerVan"
	local base = CFrame.new(position.X, math.max(position.Y, 0), position.Z)

	-- The body is the shop part: its front face (-Z) carries the price board.
	local body = part({
		Name = "Body",
		Size = Vector3.new(8, 6, 14),
		CFrame = base * CFrame.new(0, 4.2, 0),
		Color = Color3.fromRGB(245, 245, 235),
		Material = Enum.Material.SmoothPlastic,
	}, model)
	part({
		Name = "Stripe",
		Size = Vector3.new(8.1, 1, 14.1),
		CFrame = base * CFrame.new(0, 3.2, 0),
		Color = Color3.fromRGB(200, 40, 40),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	}, model)
	part({
		Name = "Windshield",
		Size = Vector3.new(7, 2.2, 0.3),
		CFrame = base * CFrame.new(0, 5.6, 7.05),
		Color = Color3.fromRGB(90, 140, 190),
		Material = Enum.Material.Glass,
		Transparency = 0.2,
		CanCollide = false,
	}, model)
	for _, offset in
		{
			Vector3.new(-3.6, 1.2, -4.5),
			Vector3.new(3.6, 1.2, -4.5),
			Vector3.new(-3.6, 1.2, 4.5),
			Vector3.new(3.6, 1.2, 4.5),
		}
	do
		part({
			Name = "Wheel",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1.2, 2.4, 2.4),
			CFrame = base * CFrame.new(offset),
			Color = Color3.fromRGB(30, 30, 30),
			Material = Enum.Material.SmoothPlastic,
		}, model)
	end

	local highlight = Instance.new("Highlight")
	highlight.FillTransparency = 1
	highlight.OutlineColor = Color3.fromRGB(255, 220, 80)
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = model

	-- Seen from across the map, like the garbage-truck pile.
	local sign = Instance.new("BillboardGui")
	sign.Name = "EventSign"
	sign.Size = UDim2.fromOffset(320, 56)
	sign.StudsOffset = Vector3.new(0, 9, 0)
	sign.AlwaysOnTop = true
	sign.MaxDistance = 2000
	sign.Parent = body
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.BuilderSansBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 220, 80)
	label.TextStrokeTransparency = 0.3
	label.Text =
		string.format("🚐 เซียนเหมา%s x%d", categoryName(category), ServerEvents.DEALER_MULT)
	label.Parent = sign

	body:SetAttribute("BuyerId", ServerEvents.DEALER_BUYER)
	model.PrimaryPart = body
	model.Parent = Workspace
	CollectionService:AddTag(body, SHOP_TAG) -- after the prices are set: ShopService fills the board now
	return model
end

local function startTruck()
	announce("truck", Workspace:GetServerTimeNow() + LootTables.EVENT_LIFETIME)
	ScrapService:SpawnTruckEvent()
end

local function startDealer()
	local category = ServerEventLogic.pickOne(ServerEvents.DEALER_CATEGORIES, rand)
	local endsAt = Workspace:GetServerTimeNow() + ServerEvents.DEALER_SECONDS
	dealerToken += 1
	local token = dealerToken
	local old = Workspace:FindFirstChild("DealerVan")
	if old then
		old:Destroy()
	end

	Workspace:SetAttribute("DealerCategory", category)
	refreshDealerPrices()
	local van = buildVan(ScrapService:EventSpawnPosition(), category)
	announce("dealer", endsAt)
	Net.Notify:FireAllClients(
		string.format(
			"🚐 เซียนเหมาของมาแล้ว! รับซื้อ%s ราคา x%d ของราคาดีที่สุดวันนี้ อยู่ 3 นาที",
			categoryName(category),
			ServerEvents.DEALER_MULT
		),
		"Epic"
	)

	task.delay(ServerEvents.DEALER_SECONDS, function()
		if dealerToken ~= token then
			return
		end
		van:Destroy()
		Workspace:SetAttribute("DealerCategory", nil)
		refreshDealerPrices()
	end)
end

local function startRain()
	local endsAt = Workspace:GetServerTimeNow() + ServerEvents.RAIN_SECONDS
	Workspace:SetAttribute("RainEndsAt", endsAt)
	announce("rain", endsAt)
	Net.Notify:FireAllClients(
		"🌧️ ฝนตกห่าใหญ่! ของลอยขึ้นมาจากกอง โชค x1.3 ทุกกอง 3 นาที (รถวิ่งช้าลง)",
		"Epic"
	)
end

local starters: { [string]: () -> () } = {
	truck = startTruck,
	dealer = startDealer,
	rain = startRain,
}

function ServerEventService:Run(kind: string)
	local start = starters[kind]
	if start then
		lastKind = kind
		start()
	end
end

function ServerEventService:Start()
	-- A new game day changes today's best prices, so the dealer's change with them.
	Workspace:GetAttributeChangedSignal("GameDay"):Connect(refreshDealerPrices)

	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("DebugServerEvent"):Connect(function()
			local kind = Workspace:GetAttribute("DebugServerEvent")
			Workspace:SetAttribute("DebugServerEvent", nil)
			if type(kind) == "string" then
				ServerEventService:Run(kind)
			end
		end)
	end

	task.spawn(function()
		local interval = if RunService:IsStudio() then ServerEvents.INTERVAL_STUDIO else ServerEvents.INTERVAL
		while true do
			task.wait(interval)
			if #Players:GetPlayers() > 0 then
				ServerEventService:Run(ServerEventLogic.pickNext(ServerEvents.kinds, lastKind, rand))
			end
		end
	end)
end

return ServerEventService
