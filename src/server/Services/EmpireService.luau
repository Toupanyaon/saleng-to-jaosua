--!strict
-- The empire: each player's plot, its building, workers that collect scrap (also while offline),
-- the base's storage and the recycling machine. Rules and numbers: Config/Empire, Config/Recipes,
-- Shared/Empire/EmpireLogic.
--
-- Storage (Data.Empire.Storage) is not cargo, so it can't be stolen. It only leaves the base by
-- being sold at the yard, used by the machine, or loaded on the owner's vehicle.
--
-- Data.Empire.LastSeen is updated in the same step that worker items are added, so whatever moment
-- a save captures, no stretch of time is ever paid twice (once online, again as offline time).

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buyers = require(Shared.Config.Buyers)
local Empire = require(Shared.Config.Empire)
local EmpireLogic = require(Shared.Empire.EmpireLogic)
local Items = require(Shared.Config.Items)
local LootTables = require(Shared.Config.LootTables)
local NumberFormat = require(Shared.Economy.NumberFormat)
local Recipes = require(Shared.Config.Recipes)
local Upgrades = require(Shared.Config.Upgrades)
local WeightedTable = require(Shared.Loot.WeightedTable)

local BonusService = require(script.Parent.BonusService)
local CargoService = require(script.Parent.CargoService)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local VehicleService = require(script.Parent.VehicleService)
local Analytics = require(script.Parent.Parent.Analytics)
local EmpireBuilder = require(script.Parent.Parent.Empire.EmpireBuilder)
local Net = require(script.Parent.Parent.Net)
local Prompts = require(script.Parent.Parent.Prompts)

local PLOT_TAG = "PlotSpot"
local WORKER_TAG = "EmpireWorker"
local SAFE_ZONE_TAG = "SafeZone"
local SAFE_HEIGHT = 40
local PROMPT_RANGE = 9
local USE_MARGIN = 10 -- studs past the plot's edge where the empire window still works
local ACTION_COOLDOWN = 0.4
local NO_PLOT_NOTICE_DELAY = 5
local PROMPT_SLACK = 12 -- the pad and bay are wide; the prompt sits at their center

type Machine = { recipe: string, endsAt: number, loop: boolean }

local plots: { [BasePart]: Player } = {}
local plotOf: { [Player]: BasePart } = {}
local buildings: { [Player]: Model } = {}
local building: { [Player]: boolean } = {} -- construction scene running
local machines: { [Player]: Machine } = {}
local progress: { [Player]: number } = {} -- fraction of the next worker item; nil = not ready
local fullNotified: { [Player]: boolean } = {}
local lastAction: { [Player]: number } = {}

local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

local EmpireService = {}

local function tierOf(vehicleId: string): number?
	for i, vehicle in Upgrades.vehicles do
		if vehicle.id == vehicleId then
			return i
		end
	end
	return nil
end

local function capacityOf(data: DataService.PlayerData): number
	return Empire.level(data.Empire.Level).storage
end

-- The plot's ground center, street side toward -Z.
local function originOf(spot: BasePart): CFrame
	return spot.CFrame * CFrame.new(0, spot.Size.Y / 2, 0)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function onOwnPlot(player: Player): boolean
	local spot, root = plotOf[player], rootOf(player)
	if not spot or not root then
		return false
	end
	local p = spot.CFrame:PointToObjectSpace(root.Position)
	return math.abs(p.X) <= spot.Size.X / 2 + USE_MARGIN and math.abs(p.Z) <= spot.Size.Z / 2 + USE_MARGIN
end

-- Within reach of a spot on the player's own plot (prompts can be fired from anywhere by exploiters).
local function near(player: Player, position: Vector3, reach: number): boolean
	local root = rootOf(player)
	return root ~= nil and (root.Position - position).Magnitude <= reach
end

-- What the client shows. Machine times use Workspace:GetServerTimeNow(), which clients share.
local function publish(player: Player, data: DataService.PlayerData)
	local machine = machines[player]
	player:SetAttribute(
		"EmpireState",
		HttpService:JSONEncode({
			level = data.Empire.Level,
			workers = data.Empire.Workers,
			storage = data.Empire.Storage,
			stored = EmpireLogic.count(data.Empire.Storage),
			plot = plotOf[player] ~= nil,
			recipe = data.Empire.MachineRecipe,
			machine = if machine
				then { recipe = machine.recipe, endsAt = machine.endsAt, loop = machine.loop }
				else nil,
		})
	)
end

-- Loading-bay prompts show only when they would do something.
local function refreshPrompts(player: Player, data: DataService.PlayerData)
	local model = buildings[player]
	local bay = model and model:FindFirstChild("LoadingBay")
	if not bay then
		return
	end
	local load = bay:FindFirstChild("LoadPrompt")
	local store = bay:FindFirstChild("StorePrompt")
	if load and load:IsA("ProximityPrompt") then
		Prompts.setShown(load, next(data.Empire.Storage) ~= nil)
	end
	if store and store:IsA("ProximityPrompt") then
		Prompts.setShown(store, #data.Bag + #data.Cargo > 0)
	end
end

local function refresh(player: Player)
	-- Refresh runs every OnRefresh callback, which publishes this service's state too.
	PlayerStateService:Refresh(player)
end

local function addPrompt(
	parent: Instance,
	name: string,
	action: string,
	object: string,
	key: Enum.KeyCode,
	onTriggered: (Player) -> ()
): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.KeyboardKeyCode = key
	prompt.HoldDuration = 0.3
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = PROMPT_RANGE
	prompt:SetAttribute("Audience", "Owner")
	prompt.Parent = parent
	prompt.Triggered:Connect(onTriggered)
	return prompt
end

-- Storage -> vehicle parked at the bay.
local function loadVehicle(player: Player, bay: BasePart)
	local data = DataService:Get(player)
	if not data or not near(player, bay.Position, PROMPT_RANGE + PROMPT_SLACK) then
		return
	end
	if VehicleService:DistanceTo(player, bay.Position) > Empire.LOAD_RANGE then
		Net.Notify:FireClient(player, "🚚 จอดรถใกล้ลานโหลดของก่อน")
		return
	end
	local moved = EmpireLogic.withdraw(
		data.Empire.Storage,
		data.Cargo,
		Upgrades.vehicle(data.Vehicle).capacity,
		function(itemId)
			local item = Items.byId[itemId]
			return item and item.value
		end
	)
	if moved == 0 then
		local empty = next(data.Empire.Storage) == nil
		Net.Notify:FireClient(
			player,
			if empty
				then "โกดังว่างเปล่า"
				else "รถเต็มแล้ว! ไปขายของก่อน"
		)
		return
	end
	fullNotified[player] = nil
	Net.Notify:FireClient(player, string.format("📦 ขนขึ้นรถ %d ชิ้น", moved))
	refresh(player)
end

-- Bag, then the vehicle if it's parked at the bay, into storage.
local function storeItems(player: Player, bay: BasePart)
	local data = DataService:Get(player)
	if not data or not near(player, bay.Position, PROMPT_RANGE + PROMPT_SLACK) then
		return
	end
	local capacity = capacityOf(data)
	if EmpireLogic.freeSpace(data.Empire.Storage, capacity) <= 0 then
		Net.Notify:FireClient(player, "โกดังเต็มแล้ว")
		return
	end
	local moved = EmpireLogic.deposit(data.Bag, data.Empire.Storage, capacity)
	if VehicleService:DistanceTo(player, bay.Position) <= Empire.LOAD_RANGE then
		moved += EmpireLogic.deposit(data.Cargo, data.Empire.Storage, capacity)
	end
	if moved == 0 then
		Net.Notify:FireClient(player, "🚚 จอดรถใกล้ลานโหลดของก่อน")
		return
	end
	Net.Notify:FireClient(player, string.format("📥 เทเข้าโกดัง %d ชิ้น", moved))
	refresh(player)
end

local function clearPlot(player: Player)
	local model = buildings[player]
	buildings[player] = nil
	if model then
		model:Destroy()
	end
end

-- (Re)builds the plot for the player's current level and worker count.
local function rebuild(player: Player)
	local spot = plotOf[player]
	local data = DataService:Get(player)
	if not spot or not data then
		return
	end
	clearPlot(player)
	local origin = originOf(spot)
	local level = Empire.level(data.Empire.Level)
	local model = EmpireBuilder.build(level.level, origin, player.DisplayName, level.name)
	model:SetAttribute("OwnerUserId", player.UserId)

	local board = model:FindFirstChild("EmpireBoard") :: BasePart
	addPrompt(
		board,
		"EmpirePrompt",
		"จัดการอาณาจักร",
		level.name,
		Enum.KeyCode.E,
		function(who)
			if who == player and onOwnPlot(player) then
				Net.OpenEmpire:FireClient(player)
			end
		end
	).HoldDuration =
		0

	local post = model:FindFirstChild("SummonPost") :: BasePart
	addPrompt(
		post,
		"SummonPrompt",
		"เรียกรถมาจอด",
		"ลานจอดรถ",
		Enum.KeyCode.F,
		function(who)
			if who ~= player or not near(player, post.Position, PROMPT_RANGE + PROMPT_SLACK) then
				return
			end
			-- Parked along the pad, so the long trucks fit.
			local at = origin * EmpireBuilder.PAD * CFrame.Angles(0, math.pi / 2, 0)
			if VehicleService:SummonAt(player, at) then
				Net.Notify:FireClient(player, "🚚 รถมาแล้ว!")
			end
		end
	)

	local bay = model:FindFirstChild("LoadingBay")
	if bay and bay:IsA("BasePart") then
		addPrompt(bay, "LoadPrompt", "ขนขึ้นรถ", "โกดัง", Enum.KeyCode.E, function(who)
			if who == player then
				loadVehicle(player, bay)
			end
		end)
		-- The parked vehicle's own R prompt (bag onto the vehicle) is usually closer. AlwaysShow lets
		-- this one show and fire too; either order ends with bag and cargo in storage.
		local store = addPrompt(
			bay,
			"StorePrompt",
			"เทเข้าโกดัง",
			"โกดัง",
			Enum.KeyCode.R,
			function(who)
				if who == player then
					storeItems(player, bay)
				end
			end
		)
		store.UIOffset = Vector2.new(0, -90)
		store.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
	end

	for i = 1, math.min(data.Empire.Workers, Empire.MAX_WORKER_NPCS) do
		local worker = EmpireBuilder.worker()
		worker:SetAttribute("Home", origin)
		worker:SetAttribute("Slot", i)
		worker:PivotTo(origin * CFrame.new(-16 + i * 5, 3, 2))
		CollectionService:AddTag(worker, WORKER_TAG)
		worker.Parent = model
	end

	model.Parent = Workspace
	buildings[player] = model
	refreshPrompts(player, data)
end

-- Plots are always safe zones, owned or not.
local function registerPlot(spot: Instance)
	if not spot:IsA("BasePart") or spot:FindFirstChild("PlotSafeZone") then
		return
	end
	spot.Anchored = true
	local zone = Instance.new("Part")
	zone.Name = "PlotSafeZone"
	zone.Anchored = true
	zone.Transparency = 1
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.Size = Vector3.new(spot.Size.X, SAFE_HEIGHT, spot.Size.Z)
	zone.CFrame = spot.CFrame * CFrame.new(0, SAFE_HEIGHT / 2, 0)
	CollectionService:AddTag(zone, SAFE_ZONE_TAG)
	zone.Parent = spot
end

-- Gives the player the first free plot (lowest PlotIndex). Returns whether they have one.
local function assignPlot(player: Player): boolean
	if plotOf[player] then
		return true
	end
	local best: BasePart? = nil
	local bestIndex = math.huge
	for _, spot in CollectionService:GetTagged(PLOT_TAG) do
		if spot:IsA("BasePart") and not plots[spot] and spot:IsDescendantOf(Workspace) then
			local index = spot:GetAttribute("PlotIndex")
			local n = if type(index) == "number" then index else math.huge
			if best == nil or n < bestIndex then
				best, bestIndex = spot, n
			end
		end
	end
	if not best then
		return false
	end
	plots[best] = player
	plotOf[player] = best
	rebuild(player)
	local data = DataService:Get(player)
	if data then
		publish(player, data)
	end
	return true
end

local function assignWaiting()
	for _, player in Players:GetPlayers() do
		if progress[player] and not plotOf[player] then
			assignPlot(player)
		end
	end
end

-- Adds `count` random worker finds to storage. Returns how many fit.
local function addWorkerItems(player: Player, data: DataService.PlayerData, count: number): number
	local capacity = capacityOf(data)
	local n = math.min(count, EmpireLogic.freeSpace(data.Empire.Storage, capacity))
	local loot = LootTables.workers[Empire.level(data.Empire.Level).workerLoot]
	for _ = 1, n do
		local entry = WeightedTable.pick(loot, rand)
		EmpireLogic.add(data.Empire.Storage, entry.id, 1, capacity)
	end
	if EmpireLogic.freeSpace(data.Empire.Storage, capacity) <= 0 then
		if not fullNotified[player] and data.Empire.Workers > 0 then
			fullNotified[player] = true
			Net.Notify:FireClient(
				player,
				"📦 โกดังเต็มแล้ว ลูกน้องหยุดพัก"
			)
		end
	else
		fullNotified[player] = nil
	end
	return n
end

-- "👑 เจ้าสัว" above the head of everyone who finished the game.
local function refreshTitle(player: Player)
	local data = DataService:Get(player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not data or not head or data.Empire.Level < #Empire.levels - 1 or head:FindFirstChild("JaosuaTitle") then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "JaosuaTitle"
	gui.Size = UDim2.fromScale(5, 1)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
	gui.MaxDistance = 80
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.BuilderSansBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 215, 70)
	label.TextStrokeTransparency = 0.2
	label.Text = "👑 เจ้าสัว"
	label.Parent = gui
	gui.Parent = head
end

local function onLoaded(player: Player, data: DataService.PlayerData)
	local now = os.time()
	local seconds =
		EmpireLogic.offlineSeconds(now, data.Empire.LastSeen, Empire.OFFLINE_CAP_SECONDS, Empire.OFFLINE_RATE)
	local earned = EmpireLogic.produce(
		0,
		seconds,
		data.Empire.Workers,
		Empire.WORKER_INTERVAL,
		BonusService:Compute(player, "afkIncome")
	)
	data.Empire.LastSeen = now
	local stored = addWorkerItems(player, data, earned)
	progress[player] = 0
	refresh(player)
	refreshTitle(player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 10)
		refreshTitle(player)
	end)

	if stored > 0 then
		-- Give the client a moment to load its UI before the welcome-back window.
		task.delay(2, function()
			if player.Parent == Players then
				Net.EmpireOffline:FireClient(player, stored)
			end
		end)
	end
	if not assignPlot(player) then
		task.delay(NO_PLOT_NOTICE_DELAY, function()
			if player.Parent == Players and not plotOf[player] then
				Net.Notify:FireClient(
					player,
					"แปลงที่ดินในเซิร์ฟเวอร์นี้เต็มแล้ว เล่นส่วนอื่นได้ตามปกติ"
				)
			end
		end)
	end
end

-- When a craft started now will be done. Bigger empires run the machine faster.
local function finishTime(data: DataService.PlayerData, recipe: Recipes.Recipe): number
	return Workspace:GetServerTimeNow() + recipe.seconds / Empire.level(data.Empire.Level).machineSpeed
end

-- The machine finished (or its ingredients went missing).
local function finishMachine(player: Player, data: DataService.PlayerData, machine: Machine)
	local recipe = Recipes.byId[machine.recipe]
	machines[player] = nil
	if not EmpireLogic.craft(data.Empire.Storage, recipe) then
		Net.Notify:FireClient(
			player,
			"🏭 วัตถุดิบไม่พอ เครื่องหยุดทำงาน"
		)
		refresh(player)
		return
	end
	CargoService:MarkFound(player, recipe.id)
	Net.Notify:FireClient(
		player,
		string.format("🏭 ได้ %s 1 ชิ้น", Items.byId[recipe.id].name),
		"Uncommon"
	)
	if machine.loop then
		if EmpireLogic.canCraft(data.Empire.Storage, recipe) then
			machines[player] = {
				recipe = recipe.id,
				endsAt = finishTime(data, recipe),
				loop = true,
			}
		else
			Net.Notify:FireClient(
				player,
				"🏭 วัตถุดิบหมด เครื่องหยุดทำงาน"
			)
		end
	end
	refresh(player)
end

local function step(player: Player, seconds: number)
	local data = DataService:Get(player)
	local current = progress[player]
	if not data or not current then
		return
	end
	local changed = false
	local free = EmpireLogic.freeSpace(data.Empire.Storage, capacityOf(data))
	if data.Empire.Workers > 0 and free > 0 then
		local count, left = EmpireLogic.produce(
			current,
			seconds,
			data.Empire.Workers,
			Empire.WORKER_INTERVAL,
			BonusService:Compute(player, "afkIncome")
		)
		progress[player] = left
		if count > 0 then
			changed = addWorkerItems(player, data, count) > 0
		end
	end
	data.Empire.LastSeen = os.time()

	local machine = machines[player]
	if machine and Workspace:GetServerTimeNow() >= machine.endsAt then
		finishMachine(player, data, machine)
	elseif changed then
		publish(player, data)
		refreshPrompts(player, data)
	end
end

-- The last level is the end of version 1: show the player their story in numbers.
local function playEnding(player: Player, data: DataService.PlayerData)
	local found = 0
	for _ in data.Index do
		found += 1
	end
	Net.EmpireEnding:FireClient(player, {
		playSeconds = data.PlaySeconds,
		digs = data.TotalDigs,
		rares = data.RaresFound,
		found = found,
	})
	refreshTitle(player)
end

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
	local nextLevel = Empire.levels[data.Empire.Level + 2]
	local blocker = EmpireLogic.upgradeBlocker(nextLevel, data.Vehicle, data.Cash, tierOf)
	if blocker == "max" then
		Net.Notify:FireClient(player, "อาณาจักรระดับสูงสุดแล้ว")
		return
	elseif blocker == "vehicle" then
		Net.Notify:FireClient(
			player,
			"🔒 ต้องมี" .. Upgrades.vehicle(nextLevel.requiresVehicle :: string).name .. "ก่อน"
		)
		return
	end
	if not pay(data, player, nextLevel.cost, "empire:" .. nextLevel.level) then
		return
	end
	data.Empire.Level = nextLevel.level
	Analytics.progress(player, "empire", nextLevel.level, nextLevel.name)
	fullNotified[player] = nil
	refresh(player)

	-- Construction scene: scaffolding for a few seconds, then the new building.
	local spot = plotOf[player]
	if spot then
		building[player] = true
		clearPlot(player)
		local scaffold = EmpireBuilder.scaffold(originOf(spot))
		scaffold.Parent = Workspace
		Net.EmpireBuilt:FireAllClients(spot.Position, Empire.BUILD_SECONDS)
		task.delay(Empire.BUILD_SECONDS, function()
			scaffold:Destroy()
			building[player] = nil
			if player.Parent == Players then
				rebuild(player)
				Net.Notify:FireAllClients(
					string.format("📢 %s สร้าง%sแล้ว!", player.DisplayName, nextLevel.name),
					"Legendary"
				)
				local now = DataService:Get(player)
				if now and nextLevel.level == #Empire.levels - 1 then
					playEnding(player, now)
				end
			end
		end)
	end
end

local function hire(player: Player, data: DataService.PlayerData)
	if building[player] then
		return
	end
	local level = Empire.level(data.Empire.Level)
	if data.Empire.Workers >= level.maxWorkers then
		Net.Notify:FireClient(
			player,
			"จ้างลูกน้องเต็มแล้ว อัปเกรดอาณาจักรเพื่อจ้างเพิ่ม"
		)
		return
	end
	if not pay(data, player, Empire.workerPrice(data.Empire.Workers + 1), "worker") then
		return
	end
	data.Empire.Workers += 1
	rebuild(player)
	Net.Notify:FireClient(
		player,
		string.format("👷 จ้างลูกน้องคนที่ %d แล้ว", data.Empire.Workers),
		"Uncommon"
	)
	refresh(player)
end

-- Sells what the scrap shop would take, at a share of its price today.
local function sellYard(player: Player, data: DataService.PlayerData)
	if data.Empire.Level < 1 then
		return
	end
	local priceOf = CargoService:PriceAt(Buyers.DEFAULT_ID)
	local multiplierOf = CargoService:SaleMultiplier(player, Buyers.DEFAULT_ID)
	local sold, paid = EmpireLogic.sell(data.Empire.Storage, function(itemId)
		local price = priceOf(itemId)
		return price and price * Empire.YARD_PRICE_FACTOR * multiplierOf(itemId)
	end)
	if sold == 0 then
		Net.Notify:FireClient(player, "ไม่มีของที่ขายที่ลานได้")
		return
	end
	local earned = math.floor(paid)
	local kept = CargoService:PaySale(player, earned)
	fullNotified[player] = nil
	Net.Notify:FireClient(
		player,
		string.format(
			"💰 ขายที่ลาน %d ชิ้น ได้ ฿%s",
			sold,
			NumberFormat.short(kept)
		),
		"Uncommon"
	)
	refresh(player)
end

local function startMachine(player: Player, data: DataService.PlayerData, recipeId: unknown, loop: boolean)
	if not Empire.level(data.Empire.Level).factory or machines[player] then
		return
	end
	local recipe = if type(recipeId) == "string" then Recipes.byId[recipeId] else nil
	if not recipe then
		return
	end
	if not EmpireLogic.canCraft(data.Empire.Storage, recipe) then
		Net.Notify:FireClient(player, "วัตถุดิบในโกดังไม่พอ")
		return
	end
	data.Empire.MachineRecipe = recipe.id
	machines[player] = {
		recipe = recipe.id,
		endsAt = finishTime(data, recipe),
		loop = loop,
	}
	refresh(player)
end

local function onAction(player: Player, action: unknown, arg: unknown)
	if type(action) ~= "string" then
		return
	end
	local now = os.clock()
	if now - (lastAction[player] or 0) < ACTION_COOLDOWN then
		return
	end
	lastAction[player] = now
	local data = DataService:Get(player)
	if not data or not onOwnPlot(player) then
		return
	end
	if action == "upgrade" then
		upgrade(player, data)
	elseif action == "hire" then
		hire(player, data)
	elseif action == "sellYard" then
		sellYard(player, data)
	elseif action == "craft" then
		startMachine(player, data, arg, false)
	elseif action == "craftLoop" then
		startMachine(player, data, arg, true)
	elseif action == "stopCraft" and machines[player] then
		-- Ingredients are only used when an item is finished, so stopping loses nothing.
		machines[player] = nil
		refresh(player)
	end
end

function EmpireService:Init()
	Net.EmpireAction.OnServerEvent:Connect(onAction)
end

function EmpireService:Start()
	PlayerStateService:OnRefresh(function(player, data)
		publish(player, data)
		refreshPrompts(player, data)
	end)
	for _, spot in CollectionService:GetTagged(PLOT_TAG) do
		registerPlot(spot)
	end
	CollectionService:GetInstanceAddedSignal(PLOT_TAG):Connect(function(spot)
		registerPlot(spot)
		assignWaiting()
	end)

	DataService:OnLoaded(onLoaded)

	Players.PlayerRemoving:Connect(function(player)
		clearPlot(player)
		local spot = plotOf[player]
		if spot then
			plots[spot] = nil
		end
		plotOf[player] = nil
		building[player] = nil
		machines[player] = nil
		progress[player] = nil
		fullNotified[player] = nil
		lastAction[player] = nil
		assignWaiting() -- the freed plot goes to anyone without one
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
			end
		end
	end)
end

return EmpireService
