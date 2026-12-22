--!strict
-- The worker house (R3, docs/plan/r3-claude-code-prompt.md section 4): the house on each player's
-- plot, hiring workers, which zone each one works, what they bring (online and offline), and the
-- routes the first few walk so everyone can see them. Rules: Shared/House/WorkerLogic, numbers:
-- Config/House.
--
-- What workers bring is decided only here, on a timer per worker: nothing the walking models do
-- (HouseWorkerController on each client) changes it. Data.House.LastSeen is updated in the same
-- step that items are added, so no stretch of time is ever paid twice (online, then offline).

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buyers = require(Shared.Config.Buyers)
local DayNight = require(Shared.Time.DayNight)
local DayNightConfig = require(Shared.Config.DayNight)
local Empire = require(Shared.Config.Empire)
local EmpireLogic = require(Shared.Empire.EmpireLogic)
local House = require(Shared.Config.House)
local Items = require(Shared.Config.Items)
local LootTables = require(Shared.Config.LootTables)
local NumberFormat = require(Shared.Economy.NumberFormat)
local Upgrades = require(Shared.Config.Upgrades)
local WeightedTable = require(Shared.Loot.WeightedTable)
local WorkerLogic = require(Shared.House.WorkerLogic)
local Zones = require(Shared.Config.Zones)

local BonusService = require(script.Parent.BonusService)
local CargoService = require(script.Parent.CargoService)
local DataService = require(script.Parent.DataService)
local EmpireService = require(script.Parent.EmpireService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local VehicleService = require(script.Parent.VehicleService)
local ZoneService = require(script.Parent.ZoneService)
local Analytics = require(script.Parent.Parent.Analytics)
local Clock = require(script.Parent.Parent.Clock)
local HouseBuilder = require(script.Parent.Parent.Empire.HouseBuilder)
local Net = require(script.Parent.Parent.Net)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

local PILE_TAG = "ScrapPile"
local GATE_TAG = "ZoneGate"
local PROMPT_RANGE = 9
local ACTION_COOLDOWN = 0.4
local OFFLINE_NOTICE_DELAY = 2
local ROUTE_HEIGHT = 3 -- studs above the ground the route points sit (the model's pivot)

type Spot = { id: string, pileType: string, zone: string, part: BasePart }
type Work = {
	progress: { number }, -- fraction of the next item, per worker
	zones: { string }, -- the zone each worker really works
	piles: { [number]: string }, -- the pile each worker works (spot id)
	signature: string, -- what the assignment was computed from
	full: boolean, -- storage was full on the last try
	awake: boolean, -- working on the last step (day, or coffee at night)
}
type Visual = { config: Configuration, pile: string?, sleeping: boolean }

local spots: { [string]: Spot } = {}
local spotsByZone: { [string]: { WorkerLogic.PileSpot } } = {}
local nextSpotId = 0
local work: { [Player]: Work } = {}
local houses: { [Player]: Model } = {}
local building: { [Player]: boolean } = {}
local lastAction: { [Player]: number } = {}
local visuals: { [Player]: { [number]: Visual } } = {}
local blocked: { [Player]: { [string]: boolean } } = {}
local routes: { [string]: string } = {} -- "door|pile" -> encoded route, or "" when there is none
local routing: { [Player]: boolean } = {}
local lucky: { [string]: { WeightedTable.Entry } } = {}
local visualsFolder: Folder

local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

local HouseService = {}

-- Loot tables at the workers' luck (cached per table).
local function luckyEntries(key: string, entries: { WeightedTable.Entry }): { WeightedTable.Entry }
	local cached = lucky[key]
	if not cached then
		cached = WorkerLogic.withLuck(entries, House.WORKER_LUCK)
		lucky[key] = cached
	end
	return cached
end

local function maxWorkers(player: Player, data: DataService.PlayerData): number
	return WorkerLogic.maxWorkers(
		House.level(data.House.Level).rooms,
		BonusService:Owns(player, "extraRooms"),
		House.EXTRA_ROOMS,
		#House.WORKER_PRICES
	)
end

-- Best price factor for an item among the shops in the player's unlocked zones.
local function bestFactor(itemId: string, unlocked: { [string]: boolean }): number
	local best = 0
	for zoneId, zone in Zones.byId do
		if unlocked[zoneId] then
			for _, shopId in zone.shops do
				local factor = Buyers.byId[shopId].prices[itemId]
				if factor and factor > best then
					best = factor
				end
			end
		end
	end
	return best
end

-- Value per worker find from a pile type, at worker luck, sold at the player's best shops.
local function evOfFor(unlocked: { [string]: boolean }): (string) -> number
	local cache: { [string]: number } = {}
	local function valueOf(itemId: string): number
		if itemId == Items.SAFE_ID then
			return WorkerLogic.evPerDig(LootTables.safe, House.WORKER_LUCK, valueOf)
		end
		return Items.byId[itemId].value * bestFactor(itemId, unlocked)
	end
	return function(pileType: string): number
		local value = cache[pileType]
		if value == nil then
			local def = LootTables.piles[pileType]
			value = if def then WorkerLogic.evPerDig(def.entries, House.WORKER_LUCK, valueOf) else 0
			cache[pileType] = value
		end
		return value :: number
	end
end

-- The pile types a worker can really find in a zone: those standing in the map.
local function pileTypesIn(zoneId: string): { string }
	local list, seen = {}, {}
	for _, spot in spotsByZone[zoneId] or {} do
		if not seen[spot.pileType] then
			seen[spot.pileType] = true
			table.insert(list, spot.pileType)
		end
	end
	return if #list > 0 then list else Zones.byId[zoneId].piles
end

-- Recomputes zones and piles when anything they depend on changed.
local function assign(player: Player, data: DataService.PlayerData, state: Work)
	local unlocked = data.UnlockedZones
	local parts = { tostring(data.House.Workers), table.concat(data.House.Assign, ",") }
	for _, zoneId in Zones.order do
		table.insert(parts, if unlocked[zoneId] then zoneId else "-")
	end
	local blockedHere = blocked[player]
	if blockedHere then
		local ids = {}
		for id in blockedHere do
			table.insert(ids, id)
		end
		table.sort(ids)
		table.insert(parts, table.concat(ids, ","))
	end
	local signature = table.concat(parts, "|")
	if signature == state.signature then
		return
	end
	state.signature = signature

	local evOf = evOfFor(unlocked)
	local auto = WorkerLogic.autoZone(Zones.order, unlocked, function(zoneId)
		local best = WorkerLogic.bestPileType(pileTypesIn(zoneId), evOf)
		return if best then evOf(best) / House.SECONDS_PER_ITEM[zoneId] else 0
	end)
	local zones = {}
	for i = 1, data.House.Workers do
		zones[i] = WorkerLogic.zoneOf(data.House.Assign[i], unlocked, auto) or Zones.DEFAULT_ID
		state.progress[i] = state.progress[i] or 0
	end
	state.zones = zones
	state.piles = WorkerLogic.assignPiles(zones, spotsByZone, evOf, blockedHere)
end

-- Where finds go right now, and how much room is left there.
local function destination(data: DataService.PlayerData): (EmpireLogic.Storage, number)
	if WorkerLogic.destination(data.Empire.Level) == "empire" then
		return data.Empire.Storage, EmpireService:StorageCapacity(data)
	end
	return data.House.Storage, House.level(data.House.Level).storage
end

-- One find from a pile type. An old safe opens at once and gives what is inside.
local function roll(pileType: string): (string, string?)
	local def = LootTables.piles[pileType] or LootTables.piles.household
	local entry = WeightedTable.pick(luckyEntries(pileType, def.entries), rand)
	if entry.id == Items.SAFE_ID then
		local inner = WeightedTable.pick(luckyEntries("safe", LootTables.safe), rand)
		return inner.id, entry.id
	end
	return entry.id, nil
end

-- Adds `count` finds by worker `i` to storage. Returns how many fit.
local function addFinds(player: Player, data: DataService.PlayerData, state: Work, i: number, count: number): number
	local storage, capacity = destination(data)
	local spot = state.piles[i] and spots[state.piles[i]]
	local pileType = if spot
		then spot.pileType
		else WorkerLogic.bestPileType(pileTypesIn(state.zones[i]), evOfFor(data.UnlockedZones)) or "household"
	local added = 0
	for _ = 1, count do
		if EmpireLogic.freeSpace(storage, capacity) <= 0 then
			state.full = true
			break
		end
		local itemId, safeId = roll(pileType)
		EmpireLogic.add(storage, itemId, 1, capacity)
		added += 1
		if safeId then
			CargoService:MarkFound(player, safeId)
		end
		CargoService:MarkFound(player, itemId)
		local item = Items.byId[itemId]
		local safe = safeId and Items.byId[safeId]
		local legend = if item.rarity == "Legendary"
			then item
			elseif safe and safe.rarity == "Legendary" then safe
			else nil
		if legend then
			PlayerEvents.fire("legendary", player, legend.id) -- DeedService
			Net.Notify:FireAllClients(
				string.format("👷 ลูกน้องของ %s เจอ%s!", player.DisplayName, legend.name),
				"Legendary"
			)
		end
	end
	if added > 0 then
		PlayerEvents.fire("workerItems", player, added) -- the story's chapter 4 (StoryService)
	end
	return added
end

local function publish(player: Player, data: DataService.PlayerData)
	local state = work[player]
	local storage = data.House.Storage
	local perSecond, offlinePerSecond = 0, 0
	if state then
		for i = 1, data.House.Workers do
			perSecond += 1 / House.SECONDS_PER_ITEM[state.zones[i] or Zones.DEFAULT_ID]
		end
		-- ลุงเหล็ก's friendship speeds up both; coffee only the time in the game.
		offlinePerSecond = perSecond * BonusService:OfflineWorkRate(player)
		perSecond *= BonusService:Compute(player, "afkIncome")
	end
	local coffee = data.Potions.workerCoffee or 0
	player:SetAttribute(
		"HouseState",
		HttpService:JSONEncode({
			level = data.House.Level,
			workers = data.House.Workers,
			max = maxWorkers(player, data),
			assign = data.House.Assign,
			zones = if state then state.zones else {},
			storage = storage,
			stored = EmpireLogic.count(storage),
			capacity = House.level(data.House.Level).storage,
			dest = WorkerLogic.destination(data.Empire.Level),
			sleeping = not WorkerLogic.working(Clock.isNight(), coffee),
			full = state ~= nil and state.full,
			perSecond = perSecond,
			offlinePerSecond = offlinePerSecond,
			plot = houses[player] ~= nil,
		})
	)
end

local function refresh(player: Player)
	PlayerStateService:Refresh(player) -- runs publish through OnRefresh
end

------------------------------------------------------------------------------------------------
-- Visible workers: the server finds walking routes once per (house door, pile) and publishes
-- them with a cycle start time; every client walks its own copy of the model along them.

local function doorOf(player: Player): Vector3?
	local origin = EmpireService:PlotOrigin(player)
	return if origin then (origin * HouseBuilder.DOOR).Position else nil
end

local function standPoint(part: BasePart, door: Vector3): Vector3
	local center = part.Position
	local flat = Vector3.new(door.X - center.X, 0, door.Z - center.Z)
	local direction = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, -1)
	local reach = math.max(part.Size.X, part.Size.Z) / 2 + 2.5
	local ground = center.Y - part.Size.Y / 2
	return Vector3.new(center.X, ground, center.Z) + direction * reach
end

local function encode(points: { Vector3 }): string
	local parts = table.create(#points)
	for _, p in points do
		table.insert(parts, string.format("%.1f,%.1f,%.1f", p.X, p.Y + ROUTE_HEIGHT, p.Z))
	end
	return table.concat(parts, ";")
end

-- A walking route from the door to a pile (cached), or "" when PathfindingService finds none.
local function routeTo(door: Vector3, spot: Spot): string
	local key = string.format("%d,%d|%s", math.round(door.X), math.round(door.Z), spot.id)
	local cached = routes[key]
	if cached then
		return cached
	end
	local path = PathfindingService:CreatePath({
		AgentRadius = 1.5,
		AgentHeight = 5,
		AgentCanJump = false,
		WaypointSpacing = 8,
	})
	local ok = pcall(function()
		path:ComputeAsync(door, standPoint(spot.part, door))
	end)
	local encoded = ""
	if ok and path.Status == Enum.PathStatus.Success then
		local points = {}
		for _, waypoint in path:GetWaypoints() do
			table.insert(points, waypoint.Position)
		end
		if #points >= 2 then
			encoded = encode(points)
		end
	end
	routes[key] = encoded
	return encoded
end

local function clearVisual(player: Player, slot: number)
	local list = visuals[player]
	local visual = list and list[slot]
	if visual then
		visual.config:Destroy()
		list[slot] = nil
	end
end

local function clearVisuals(player: Player)
	for slot in visuals[player] or {} do
		clearVisual(player, slot)
	end
	visuals[player] = nil
end

-- Brings the walking models in line with the worker list: new routes, sleep and wake.
local function updateVisuals(player: Player)
	if routing[player] then
		return
	end
	local data = DataService:Get(player)
	local state = work[player]
	local door = doorOf(player)
	if not data or not state or not door or not houses[player] or building[player] then
		clearVisuals(player)
		return
	end
	routing[player] = true
	local list = visuals[player] or {}
	visuals[player] = list
	local sleeping = not WorkerLogic.working(Clock.isNight(), data.Potions.workerCoffee or 0)
	local shown = math.min(data.House.Workers, House.MAX_VISIBLE_PER_PLAYER)
	local changedBlocked = false
	for slot = 1, shown do
		local pileId = state.piles[slot]
		local spot = pileId and spots[pileId]
		local visual = list[slot]
		if visual and visual.pile ~= pileId then
			clearVisual(player, slot)
			visual = nil
		end
		if spot and not visual then
			local route = routeTo(door, spot) -- yields the first time
			if player.Parent ~= Players or visuals[player] ~= list then
				routing[player] = nil
				return
			end
			if route == "" then
				-- No way there: pick another pile next time; this worker still works unseen.
				blocked[player] = blocked[player] or {}
				blocked[player][spot.id] = true
				changedBlocked = true
				if RunService:IsStudio() then
					warn(string.format("[HouseService] no walking route from %s's house to %s", player.Name, spot.id))
				end
			else
				local config = Instance.new("Configuration")
				config.Name = string.format("%d_%d", player.UserId, slot)
				config:SetAttribute("Owner", player.UserId)
				config:SetAttribute("OwnerName", player.DisplayName)
				config:SetAttribute("Slot", slot)
				config:SetAttribute("Color", VehicleService:PaintColor(player))
				config:SetAttribute("Route", route)
				config:SetAttribute("Home", door)
				config:SetAttribute("Pile", spot.part.Position)
				config:SetAttribute("CycleStart", Workspace:GetServerTimeNow() + (slot - 1) * 3)
				config:SetAttribute("Sleeping", sleeping)
				config:SetAttribute("SleepStart", 0)
				config.Parent = visualsFolder
				visual = { config = config, pile = pileId, sleeping = sleeping }
				list[slot] = visual
			end
		end
		if visual and visual.sleeping ~= sleeping then
			visual.sleeping = sleeping
			local now = Workspace:GetServerTimeNow()
			if sleeping then
				visual.config:SetAttribute("SleepStart", now)
			else
				visual.config:SetAttribute("CycleStart", now + (slot - 1) * 3) -- off to work from the door
			end
			visual.config:SetAttribute("Sleeping", sleeping)
		end
	end
	for slot in list do
		if slot > shown then
			clearVisual(player, slot)
		end
	end
	routing[player] = nil
	if changedBlocked then
		assign(player, data, state)
		task.defer(updateVisuals, player)
	end
end

------------------------------------------------------------------------------------------------
-- The house on the plot.

local function addPrompt(player: Player, sign: BasePart)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HousePrompt"
	prompt.ActionText = "บ้านพัก"
	prompt.ObjectText = House.level((DataService:Get(player) :: DataService.PlayerData).House.Level).name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = PROMPT_RANGE
	prompt:SetAttribute("Audience", "Owner")
	prompt.Parent = sign
	prompt.Triggered:Connect(function(who)
		if who == player and EmpireService:OnOwnPlot(player) then
			Net.OpenHouse:FireClient(player)
		end
	end)
end

local function buildHouse(player: Player)
	local data = DataService:Get(player)
	local origin = EmpireService:PlotOrigin(player)
	local old = houses[player]
	houses[player] = nil
	if old then
		old:Destroy()
	end
	if not data or not origin then
		return
	end
	local level = House.level(data.House.Level)
	local model, sign = HouseBuilder.build(level.level, origin, player.DisplayName, level.name)
	model:SetAttribute("OwnerUserId", player.UserId)
	addPrompt(player, sign)
	model.Parent = Workspace
	houses[player] = model
	publish(player, data)
	task.spawn(updateVisuals, player)
end

------------------------------------------------------------------------------------------------
-- Window actions.

local function pay(data: DataService.PlayerData, player: Player, price: number, sku: string): boolean
	if data.Cash < price then
		Net.Notify:FireClient(
			player,
			string.format("เงินไม่พอ ขาดอีก ฿%s", NumberFormat.short(price - data.Cash))
		)
		return false
	end
	data.Cash -= price
	Analytics.spent(player, price, data.Cash, sku)
	return true
end

local function upgrade(player: Player, data: DataService.PlayerData)
	if building[player] then
		return
	end
	local nextLevel = House.levels[data.House.Level + 2]
	if not nextLevel then
		Net.Notify:FireClient(player, "บ้านพักระดับสูงสุดแล้ว")
		return
	end
	if not pay(data, player, nextLevel.cost, "house:" .. nextLevel.level) then
		return
	end
	data.House.Level = nextLevel.level
	Analytics.progress(player, "house", nextLevel.level, nextLevel.name)
	work[player].full = false
	refresh(player)

	-- Construction scene: scaffolding and hammering for a few seconds, then the new house.
	local origin = EmpireService:PlotOrigin(player)
	if not origin then
		return
	end
	building[player] = true
	clearVisuals(player)
	local old = houses[player]
	houses[player] = nil
	if old then
		old:Destroy()
	end
	local scaffold = HouseBuilder.scaffold(origin)
	scaffold.Parent = Workspace
	Net.EmpireBuilt:FireAllClients((origin * HouseBuilder.CENTER).Position, House.BUILD_SECONDS)
	task.delay(House.BUILD_SECONDS, function()
		scaffold:Destroy()
		building[player] = nil
		if player.Parent ~= Players then
			return
		end
		buildHouse(player)
		if nextLevel.level == #House.levels - 1 then
			Net.Notify:FireAllClients(
				string.format("📢 %s สร้าง%sแล้ว!", player.DisplayName, nextLevel.name),
				"Legendary"
			)
		else
			Net.Notify:FireClient(
				player,
				string.format("🏠 ย้ายเข้า%sแล้ว!", nextLevel.name),
				"Epic"
			)
		end
	end)
end

local function hire(player: Player, data: DataService.PlayerData)
	if data.House.Workers >= maxWorkers(player, data) then
		Net.Notify:FireClient(
			player,
			"ห้องเต็มแล้ว อัปเกรดบ้านพักเพื่อจ้างเพิ่ม"
		)
		return
	end
	if not pay(data, player, House.workerPrice(data.House.Workers + 1), "worker") then
		return
	end
	data.House.Workers += 1
	data.House.Assign[data.House.Workers] = ""
	local state = work[player]
	state.progress[data.House.Workers] = 0
	assign(player, data, state)
	Analytics.progress(player, "worker", data.House.Workers, "worker")
	Net.Notify:FireClient(
		player,
		string.format("👷 จ้างลูกน้องคนที่ %d แล้ว", data.House.Workers),
		"Rare"
	)
	refresh(player)
	task.spawn(updateVisuals, player)
end

local function setZone(player: Player, data: DataService.PlayerData, slot: unknown, zoneId: unknown)
	if type(slot) ~= "number" or slot ~= math.floor(slot) or slot < 1 or slot > data.House.Workers then
		return
	end
	if type(zoneId) ~= "string" or (zoneId ~= "" and not (Zones.byId[zoneId] and data.UnlockedZones[zoneId])) then
		return
	end
	data.House.Assign[slot] = zoneId
	assign(player, data, work[player])
	refresh(player)
	task.spawn(updateVisuals, player)
end

-- House storage -> the vehicle parked near the house (same rule as the empire's loading bay).
local function loadVehicle(player: Player, data: DataService.PlayerData)
	local door = doorOf(player)
	if not door then
		return
	end
	if VehicleService:DistanceTo(player, door) > Empire.LOAD_RANGE then
		Net.Notify:FireClient(player, "🚚 จอดรถใกล้บ้านพักก่อน")
		return
	end
	local moved = EmpireLogic.withdraw(
		data.House.Storage,
		data.Cargo,
		Upgrades.vehicle(data.Vehicle).capacity,
		function(itemId)
			local item = Items.byId[itemId]
			return item and item.value
		end
	)
	if moved == 0 then
		Net.Notify:FireClient(
			player,
			if next(data.House.Storage) == nil
				then "ที่เก็บในบ้านว่างเปล่า"
				else "รถเต็มแล้ว! ไปขายของก่อน"
		)
		return
	end
	work[player].full = false
	Net.Notify:FireClient(player, string.format("📦 ขนขึ้นรถ %d ชิ้น", moved))
	refresh(player)
end

-- Sells what the scrap shop would take, at the yard's share of its price today. No factory goods.
local function sellHome(player: Player, data: DataService.PlayerData)
	local priceOf = CargoService:PriceAt(Buyers.DEFAULT_ID)
	local multiplierOf = CargoService:SaleMultiplier(player, Buyers.DEFAULT_ID)
	local sold, paid = EmpireLogic.sell(data.House.Storage, function(itemId)
		local item = Items.byId[itemId]
		local price = if item and not item.factory then priceOf(itemId) else nil
		return price and price * Empire.YARD_PRICE_FACTOR * multiplierOf(itemId)
	end)
	if sold == 0 then
		Net.Notify:FireClient(player, "ไม่มีของที่ขายที่บ้านได้")
		return
	end
	local kept = CargoService:PaySale(player, math.floor(paid))
	work[player].full = false
	Net.Notify:FireClient(
		player,
		string.format(
			"💰 ขายที่บ้าน %d ชิ้น ได้ ฿%s",
			sold,
			NumberFormat.short(kept)
		),
		"Uncommon"
	)
	refresh(player)
end

local function onAction(player: Player, action: unknown, a: unknown, b: unknown)
	if type(action) ~= "string" then
		return
	end
	local now = os.clock()
	if now - (lastAction[player] or 0) < ACTION_COOLDOWN then
		return
	end
	lastAction[player] = now
	local data = DataService:Get(player)
	if not data or not work[player] or not houses[player] or not EmpireService:OnOwnPlot(player) then
		return
	end
	if action == "upgrade" then
		upgrade(player, data)
	elseif action == "hire" then
		hire(player, data)
	elseif action == "assign" then
		setZone(player, data, a, b)
	elseif action == "load" then
		loadVehicle(player, data)
	elseif action == "sellHome" then
		sellHome(player, data)
	end
end

------------------------------------------------------------------------------------------------
-- Work.

-- Pays the time since LastSeen as offline work and shows the welcome-back window.
local function payOffline(player: Player, data: DataService.PlayerData, state: Work)
	-- Offline: half rate, at most 8 hours back, daytime only. Old saves start from the empire's
	-- LastSeen (the empire's own offline work is gone, so nothing is paid twice).
	local now = os.time()
	local lastSeen = if data.House.LastSeen > 0 then data.House.LastSeen else data.Empire.LastSeen
	local shift = Clock.cycleNow() - now -- 0 outside Studio's day/night test offset
	local seconds = WorkerLogic.offlineSeconds(
		now,
		lastSeen,
		House.OFFLINE_CAP_SECONDS,
		House.OFFLINE_RATE,
		function(from, to)
			return DayNight.daySecondsBetween(
				from + shift,
				to + shift,
				DayNightConfig.CYCLE,
				DayNightConfig.DAY_SECONDS
			)
		end
	)
	local stored = 0
	-- Bonuses that last (ลุงเหล็ก's friendship) speed up offline work too; coffee doesn't.
	local rate = BonusService:OfflineWorkRate(player)
	for i = 1, data.House.Workers do
		local count = WorkerLogic.offlineItems(seconds * rate, House.SECONDS_PER_ITEM[state.zones[i]])
		stored += addFinds(player, data, state, i, count)
	end
	data.House.LastSeen = now
	refresh(player)
	if stored > 0 then
		-- Give the client a moment to load its UI before the welcome-back window.
		task.delay(OFFLINE_NOTICE_DELAY, function()
			if player.Parent == Players then
				Net.EmpireOffline:FireClient(player, stored)
			end
		end)
	end
end

local function onLoaded(player: Player, data: DataService.PlayerData)
	local state: Work = { progress = {}, zones = {}, piles = {}, signature = "", full = false, awake = false }
	work[player] = state
	assign(player, data, state)
	payOffline(player, data, state)
	if RunService:IsStudio() then
		-- Studio test: player:SetAttribute("DebugHouseOffline", 3600) = pretend you were away an hour.
		player:GetAttributeChangedSignal("DebugHouseOffline"):Connect(function()
			local away = player:GetAttribute("DebugHouseOffline")
			player:SetAttribute("DebugHouseOffline", nil)
			if type(away) == "number" and work[player] == state then
				data.House.LastSeen = os.time() - away
				payOffline(player, data, state)
			end
		end)
	end
	if data.House.Workers > 0 and not EmpireService:PlotOrigin(player) then
		task.delay(6, function()
			if player.Parent == Players and not houses[player] then
				Net.Notify:FireClient(
					player,
					"แปลงเต็ม ลูกน้องยังเก็บของให้ตามปกติ (มองไม่เห็นตัว)"
				)
			end
		end)
	end
end

local function step(player: Player, seconds: number)
	local data = DataService:Get(player)
	local state = work[player]
	if not data or not state then
		return
	end
	assign(player, data, state)
	local changed = false
	local wasFull = state.full
	local awake = WorkerLogic.working(Clock.isNight(), data.Potions.workerCoffee or 0)
	if awake ~= state.awake then -- night, morning, or coffee starting or running out at night
		state.awake = awake
		publish(player, data)
	end
	if awake and data.House.Workers > 0 then
		local rate = BonusService:Compute(player, "afkIncome")
		local storage, capacity = destination(data)
		if EmpireLogic.freeSpace(storage, capacity) > 0 then
			state.full = false
		end
		for i = 1, data.House.Workers do
			if state.full then
				break
			end
			local count, left =
				WorkerLogic.produce(state.progress[i] or 0, seconds, House.SECONDS_PER_ITEM[state.zones[i]], rate)
			state.progress[i] = left
			if count > 0 and addFinds(player, data, state, i, count) > 0 then
				changed = true
			end
		end
	end
	data.House.LastSeen = os.time()
	if state.full and not wasFull then
		Net.Notify:FireClient(
			player,
			"📦 ที่เก็บเต็มแล้ว ลูกน้องหยุดพัก"
		)
		changed = true
	end
	if changed then
		refresh(player)
	end
end

-- Piles workers can go to, by zone (not event piles, which come and go, or hidden stashes).
local function registerSpot(part: Instance)
	if not part:IsA("BasePart") or part:GetAttribute("IsEvent") == true then
		return
	end
	local pileType = part:GetAttribute("PileType")
	if type(pileType) ~= "string" or not LootTables.piles[pileType] or LootTables.NO_WORKERS[pileType] then
		return
	end
	nextSpotId += 1
	local id = string.format("p%03d", nextSpotId)
	local zone = ZoneService:ZoneAt(part.Position)
	local zoneId = if zone then zone.id else Zones.DEFAULT_ID
	spots[id] = { id = id, pileType = pileType, zone = zoneId, part = part }
	spotsByZone[zoneId] = spotsByZone[zoneId] or {}
	table.insert(spotsByZone[zoneId], { id = id, pileType = pileType })
end

-- Workers walk through the zone gates of zones their owner has opened: let routes pass them.
local function passGate(gate: Instance)
	if gate:IsA("BasePart") and not gate:FindFirstChildOfClass("PathfindingModifier") then
		local modifier = Instance.new("PathfindingModifier")
		modifier.PassThrough = true
		modifier.Parent = gate
	end
end

function HouseService:Init()
	Net.HouseAction.OnServerEvent:Connect(onAction)
	visualsFolder = Instance.new("Folder")
	visualsFolder.Name = "HouseWorkers"
	visualsFolder.Parent = Workspace
end

function HouseService:Start()
	for _, gate in CollectionService:GetTagged(GATE_TAG) do
		passGate(gate)
	end
	CollectionService:GetInstanceAddedSignal(GATE_TAG):Connect(passGate)
	for _, part in CollectionService:GetTagged(PILE_TAG) do
		registerSpot(part)
	end

	PlayerStateService:OnRefresh(publish)
	DataService:OnLoaded(onLoaded)
	EmpireService:OnPlotAssigned(function(player)
		-- Wait for the data so the house matches the save.
		while player.Parent == Players and not work[player] do
			task.wait(0.5)
		end
		if player.Parent == Players then
			buildHouse(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		local data = DataService:Get(player)
		if data and work[player] then
			data.House.LastSeen = os.time()
		end
		clearVisuals(player)
		local model = houses[player]
		if model then
			model:Destroy()
		end
		houses[player] = nil
		work[player] = nil
		building[player] = nil
		lastAction[player] = nil
		blocked[player] = nil
		routing[player] = nil
	end)

	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(1)
			local now = os.clock()
			local seconds = now - last
			last = now
			for _, player in Players:GetPlayers() do
				step(player, seconds)
				task.spawn(updateVisuals, player)
			end
		end
	end)
end

return HouseService
