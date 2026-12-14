--!strict
-- Player vehicles: one per player, summoned next to them, driven by sitting in the DriverSeat.
--   * Summon: SummonVehicle remote (cooldown). Re-summoning moves/rebuilds the same vehicle;
--     the cargo lives in player data, so nothing is lost.
--   * Drive: the owner uses the "ขับรถ" prompt; the server seats them and hands physics to their
--     client (VehicleController drives the constraints). Jumping gets out.
--   * Load: "เทของขึ้นรถ" moves the bag onto the vehicle.
--   * Ride: friends and crew members sit in the passenger seats (anyone, if the owner opened them).
--     A vehicle with a passenger counts as guarded (StealService).
--   * Crew: crew members can empty their own bags onto the vehicle.
--   * Cargo pile on the bed follows how full the vehicle is.
-- StealService attaches its own prompt to every vehicle through OnSpawned.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Cosmetics = require(Shared.Config.Cosmetics)
local Upgrades = require(Shared.Config.Upgrades)

local CargoService = require(script.Parent.CargoService)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local VehicleBuilder = require(script.Parent.Parent.Vehicles.VehicleBuilder)
local CrewService = require(script.Parent.CrewService)
local FriendService = require(script.Parent.FriendService)
local Net = require(script.Parent.Parent.Net)
local Prompts = require(script.Parent.Parent.Prompts)

local SUMMON_COOLDOWN = 8
local PLOT_SUMMON_COOLDOWN = 1
local PROMPT_RANGE = 10
local PAINT_COOLDOWN = 0.5

local vehicles: { [Player]: Model } = {}
local lastSummon: { [Player]: number } = {}
local lastPlotSummon: { [Player]: number } = {}
local lastPaint: { [Player]: number } = {}
local lastSeatsOpen: { [Player]: number } = {}
local spawnedCallbacks: { (Player, Model) -> () } = {}

local folder = Workspace:FindFirstChild("Vehicles")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Vehicles"
	folder.Parent = Workspace
end

local VehicleService = {}

function VehicleService:Get(player: Player): Model?
	local model = vehicles[player]
	if model and model.Parent then
		return model
	end
	return nil
end

-- The player who owns this vehicle model, if any.
function VehicleService:OwnerOf(model: Instance): Player?
	for player, vehicle in vehicles do
		if vehicle == model then
			return player
		end
	end
	return nil
end

-- Whether the owner is sitting in their own vehicle.
function VehicleService:IsDriving(player: Player): boolean
	local model = VehicleService:Get(player)
	local seat = model and model:FindFirstChild("DriverSeat")
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return seat ~= nil and seat:IsA("VehicleSeat") and humanoid ~= nil and seat.Occupant == humanoid
end

local function passengerSeats(model: Model): { Seat }
	local seats = {}
	for _, child in model:GetChildren() do
		if child:IsA("Seat") and child.Name == "PassengerSeat" then
			table.insert(seats, child)
		end
	end
	return seats
end

-- Whether someone is riding in this player's vehicle (besides its owner driving).
function VehicleService:HasPassenger(player: Player): boolean
	local model = VehicleService:Get(player)
	if model then
		for _, seat in passengerSeats(model) do
			if seat.Occupant then
				return true
			end
		end
	end
	return false
end

-- Who may ride in this player's vehicle: crew and friends, or anyone if they opened the seats.
local function mayRide(rider: Player, owner: Player): boolean
	return rider ~= owner
		and (
			owner:GetAttribute("SeatsOpen") == true
			or CrewService:SameCrew(rider, owner)
			or FriendService:AreFriends(rider, owner)
		)
end

-- Gets someone out of whatever seat they are in, at once (the weld would otherwise drag the
-- vehicle along when the character is moved).
function VehicleService:Unseat(humanoid: Humanoid)
	local seat = humanoid.SeatPart
	local weld = seat and seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	humanoid.Sit = false
end

-- Distance from a point to the edge of the player's vehicle (0 when touching), or math.huge.
function VehicleService:DistanceTo(player: Player, position: Vector3): number
	local model = VehicleService:Get(player)
	local chassis = model and model.PrimaryPart
	if not model or not chassis then
		return math.huge
	end
	return math.max((chassis.Position - position).Magnitude - VehicleBuilder.radius(model), 0)
end

function VehicleService:OnSpawned(callback: (Player, Model) -> ())
	table.insert(spawnedCallbacks, callback)
end

-- The player's vehicle paint: an owned cosmetic paint if one is selected, else a free color.
local function paintOf(data: DataService.PlayerData): VehicleBuilder.Paint
	local special = data.SpecialPaint and Cosmetics.byId[data.SpecialPaint]
	if special and special.kind == "paint" and special.color and data.Cosmetics[special.id] then
		return {
			color = Color3.fromRGB(special.color[1], special.color[2], special.color[3]),
			material = special.material and (Enum.Material :: any)[special.material],
			reflectance = special.reflectance,
			pattern = special.pattern,
			patternColor = special.patternColor
				and Color3.fromRGB(special.patternColor[1], special.patternColor[2], special.patternColor[3]),
			patternFade = special.patternFade,
		}
	end
	local rgb = Upgrades.PAINT_COLORS[Upgrades.paintIndex(data.PaintIndex)]
	return { color = Color3.fromRGB(rgb[1], rgb[2], rgb[3]) }
end

-- The color of the player's vehicle (their workers wear it).
function VehicleService:PaintColor(player: Player): Color3
	local data = DataService:Get(player)
	return if data then paintOf(data).color else Color3.fromRGB(190, 35, 40)
end

local function updatePile(player: Player, data: DataService.PlayerData)
	local model = VehicleService:Get(player)
	if not model then
		return
	end
	local glow = false
	local factoryGoods = 0
	for _, itemId in data.Cargo do
		local item = Items.byId[itemId]
		if item and item.rarity == "Legendary" then
			glow = true
		end
		if item and item.factory then
			factoryGoods += 1
		end
	end
	VehicleBuilder.setPile(model, #data.Cargo / Upgrades.vehicle(data.Vehicle).capacity, glow)
	VehicleBuilder.setCrates(model, factoryGoods)
end

local function rootPart(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Seats a character. Sitting welds the character to the seat at once; on a light vehicle (the
-- pedal saleng) the weld swung the vehicle round to the way the character faced, so line the
-- character up with the seat first.
local function sitOn(seat: Seat | VehicleSeat, humanoid: Humanoid)
	local character = humanoid.Parent
	if character and character:IsA("Model") then
		character:PivotTo(seat.CFrame * CFrame.new(0, humanoid.HipHeight + seat.Size.Y / 2 + 1, 0))
	end
	seat:Sit(humanoid)
end

local function ownerInReach(player: Player, model: Model): boolean
	local root = rootPart(player)
	return vehicles[player] == model
		and root ~= nil
		and VehicleService:DistanceTo(player, root.Position) <= PROMPT_RANGE + 4
end

-- Keep the owner's prompts out of the way: "drive" only while the seat is free, "load" only
-- while the bag holds something and nobody is driving.
local function refreshPrompts(player: Player)
	local model = VehicleService:Get(player)
	local data = DataService:Get(player)
	if not model or not data then
		return
	end
	local seat = model:FindFirstChild("DriverSeat")
	local pile = model:FindFirstChild("CargoPile")
	local drive = seat and seat:FindFirstChild("DrivePrompt")
	local load = pile and pile:FindFirstChild("LoadPrompt")
	local occupied = seat ~= nil and seat:IsA("VehicleSeat") and seat.Occupant ~= nil
	if drive and drive:IsA("ProximityPrompt") then
		Prompts.setShown(drive, not occupied)
	end
	if load and load:IsA("ProximityPrompt") then
		Prompts.setShown(load, #data.Bag > 0 and not occupied)
	end
end

local function onSeatChanged(player: Player, model: Model, seat: VehicleSeat)
	local chassis = model.PrimaryPart
	if not chassis then
		return
	end
	local occupant = seat.Occupant
	if occupant then
		local occupantPlayer = Players:GetPlayerFromCharacter(occupant.Parent)
		if occupantPlayer ~= player then
			occupant.Sit = false -- only the owner drives
			return
		end
		chassis:SetNetworkOwner(player)
	else
		-- Parked: server takes physics back and holds the vehicle still, facing where it stopped.
		chassis:SetNetworkOwner(nil)
		local drive = chassis:FindFirstChild("Drive")
		local upright = chassis:FindFirstChild("Upright")
		if drive and drive:IsA("LinearVelocity") then
			drive.PlaneVelocity = Vector2.zero
		end
		if upright and upright:IsA("AlignOrientation") then
			local _, yaw, _ = chassis.CFrame:ToOrientation()
			upright.CFrame = CFrame.fromOrientation(0, yaw, 0)
		end
	end
end

local function addPrompts(player: Player, model: Model)
	local seat = model:FindFirstChild("DriverSeat") :: VehicleSeat
	local chassis = model.PrimaryPart :: BasePart
	local pile = model:FindFirstChild("CargoPile") :: BasePart

	local drive = Instance.new("ProximityPrompt")
	drive.Name = "DrivePrompt"
	drive.ActionText = "ขับรถ"
	drive.ObjectText = Upgrades.vehicle(model:GetAttribute("VehicleId") :: string).name
	drive.HoldDuration = 0
	drive.MaxActivationDistance = PROMPT_RANGE
	drive.RequiresLineOfSight = false
	drive.KeyboardKeyCode = Enum.KeyCode.E
	drive:SetAttribute("Audience", "Owner")
	drive.Parent = seat
	drive.Triggered:Connect(function(who)
		if who ~= player or not ownerInReach(player, model) then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 and not seat.Occupant then
			sitOn(seat, humanoid)
		end
	end)

	local load = Instance.new("ProximityPrompt")
	load.Name = "LoadPrompt"
	load.ActionText = "เทของขึ้นรถ"
	load.ObjectText = "กระสอบ"
	load.HoldDuration = 0.4
	load.MaxActivationDistance = PROMPT_RANGE
	load.RequiresLineOfSight = false
	load.KeyboardKeyCode = Enum.KeyCode.R
	load.UIOffset = Vector2.new(0, -90) -- sits above the drive prompt instead of on top of it
	Prompts.setShown(load, false) -- shown only while the bag has something (refreshPrompts)
	load:SetAttribute("Audience", "Owner")
	load.Parent = pile
	load.Triggered:Connect(function(who)
		if who ~= player or not ownerInReach(player, model) then
			return
		end
		local moved, left = CargoService:LoadBag(player)
		if moved == 0 and left == 0 then
			Net.Notify:FireClient(player, "กระสอบว่างเปล่า")
		elseif moved == 0 then
			Net.Notify:FireClient(player, "รถเต็มแล้ว! ไปขายของก่อน")
		elseif left > 0 then
			Net.Notify:FireClient(
				player,
				string.format(
					"เทขึ้นรถ %d ชิ้น (รถเต็ม เหลือในกระสอบ %d)",
					moved,
					left
				)
			)
		else
			Net.Notify:FireClient(player, string.format("เทขึ้นรถ %d ชิ้น", moved))
		end
	end)

	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		onSeatChanged(player, model, seat)
		refreshPrompts(player)
	end)
	chassis.Destroying:Connect(function()
		if vehicles[player] == model then
			vehicles[player] = nil
		end
	end)
end

-- How a crew member or rider uses someone else's vehicle.
local function addFriendPrompts(owner: Player, model: Model)
	local chassis = model.PrimaryPart :: BasePart
	local pile = model:FindFirstChild("CargoPile") :: BasePart

	local function usable(who: Player): boolean
		local root = rootPart(who)
		return who ~= owner
			and vehicles[owner] == model
			and root ~= nil
			and VehicleService:DistanceTo(owner, root.Position) <= PROMPT_RANGE + 4
	end

	local load = Instance.new("ProximityPrompt")
	load.Name = "CrewLoadPrompt"
	load.ActionText = "เทของขึ้นรถแก๊ง"
	load.ObjectText = "รถของ " .. owner.DisplayName
	load.HoldDuration = 0.4
	load.MaxActivationDistance = PROMPT_RANGE
	load.RequiresLineOfSight = false
	load.KeyboardKeyCode = Enum.KeyCode.R
	load.UIOffset = Vector2.new(0, -90)
	load:SetAttribute("Audience", "Crew") -- shown only to crew members with something in the bag
	load.Parent = pile
	load.Triggered:Connect(function(who)
		if not usable(who) or not CrewService:SameCrew(who, owner) then
			return
		end
		local moved, left = CargoService:LoadBag(who, owner)
		if moved > 0 then
			Net.Notify:FireClient(
				who,
				string.format("เทขึ้นรถของ %s %d ชิ้น", owner.DisplayName, moved)
			)
			Net.Notify:FireClient(
				owner,
				string.format(
					"👥 %s เทของขึ้นรถคุณ %d ชิ้น",
					who.DisplayName,
					moved
				)
			)
		elseif left > 0 then
			Net.Notify:FireClient(who, "รถเต็มแล้ว! ไปขายของก่อน")
		end
	end)

	local seats = passengerSeats(model)
	if #seats == 0 then
		return
	end
	local ride = Instance.new("ProximityPrompt")
	ride.Name = "RidePrompt"
	ride.ActionText = "นั่งไปด้วย"
	ride.ObjectText = "รถของ " .. owner.DisplayName
	ride.HoldDuration = 0
	ride.MaxActivationDistance = PROMPT_RANGE
	ride.RequiresLineOfSight = false
	ride.KeyboardKeyCode = Enum.KeyCode.E
	ride:SetAttribute("Audience", "Riders")
	ride.Parent = seats[1]
	ride.Triggered:Connect(function(who)
		local character = who.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not usable(who) or not mayRide(who, owner) or not humanoid then
			return
		end
		if humanoid.Health <= 0 or humanoid.SeatPart then
			return
		end
		for _, seat in seats do
			if not seat.Occupant then
				sitOn(seat, humanoid)
				return
			end
		end
		Net.Notify:FireClient(who, "ที่นั่งเต็มแล้ว")
	end)

	for _, seat in seats do
		local rider: Player? = nil
		seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			local occupant = seat.Occupant
			local gone = rider
			rider = if occupant then Players:GetPlayerFromCharacter(occupant.Parent) else nil
			if occupant and (not rider or not mayRide(rider, owner)) then
				VehicleService:Unseat(occupant)
			end
			local free = false
			for _, other in seats do
				free = free or other.Occupant == nil
			end
			Prompts.setShown(ride, free)

			-- Sitting down joins the rider's body to the vehicle's: keep the physics with the
			-- driver, and give riders theirs back when they get off.
			task.defer(function()
				if chassis:IsDescendantOf(Workspace) then
					chassis:SetNetworkOwner(if VehicleService:IsDriving(owner) then owner else nil)
				end
				local body = if gone and gone.Character then gone.Character:FindFirstChildOfClass("Humanoid") else nil
				local root = if gone then rootPart(gone) else nil
				if gone and gone.Parent and root and body and not body.SeatPart then
					root:SetNetworkOwner(gone)
				end
			end)
		end)
	end
end

-- Ground point under `position` (ignoring vehicles and characters), or the position itself.
local function groundBelow(position: Vector3): Vector3
	local params = RaycastParams.new()
	local ignore: { Instance } = { folder :: Instance }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = Workspace:Raycast(position + Vector3.new(0, 20, 0), Vector3.new(0, -200, 0), params)
	return if hit then hit.Position else position
end

-- Builds (or rebuilds) the player's vehicle. `at` is a ground point and facing; nil = next to
-- the character.
local function spawnVehicle(player: Player, at: CFrame?): Model?
	local data = DataService:Get(player)
	local root = rootPart(player)
	if not data or (not at and not root) then
		return nil
	end

	local old = VehicleService:Get(player)
	if old then
		local seat = old:FindFirstChild("DriverSeat")
		if seat and seat:IsA("VehicleSeat") and seat.Occupant then
			seat.Occupant.Sit = false
		end
		for _, passengerSeat in passengerSeats(old) do
			if passengerSeat.Occupant then
				VehicleService:Unseat(passengerSeat.Occupant)
			end
		end
		old:Destroy()
	end

	local base: CFrame
	if at then
		base = at
	else
		local rootPartNow = root :: BasePart
		local _, yaw, _ = rootPartNow.CFrame:ToOrientation()
		local facing = CFrame.fromOrientation(0, yaw, 0)
		local beside = rootPartNow.Position + facing.RightVector * 9
		base = CFrame.new(groundBelow(beside)) * facing
	end

	local vehicleId = Upgrades.vehicle(data.Vehicle).id
	local tier = Upgrades.vehicle(vehicleId)
	-- Chassis center sits half its height above the ground.
	local paint = paintOf(data)
	local probe = VehicleBuilder.build(vehicleId, paint, CFrame.new())
	local halfHeight = (probe.PrimaryPart :: BasePart).Size.Y / 2
	probe:Destroy()
	local model = VehicleBuilder.build(vehicleId, paint, base * CFrame.new(0, halfHeight + 0.1, 0))
	model.Name = player.Name .. "_Vehicle"
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("VehicleId", vehicleId)
	model:SetAttribute("MaxSpeed", tier.maxSpeed)
	model:SetAttribute("TurnRate", tier.turnRate)
	model.Parent = folder

	vehicles[player] = model
	addPrompts(player, model)
	addFriendPrompts(player, model)
	updatePile(player, data)
	refreshPrompts(player)
	for _, callback in spawnedCallbacks do
		task.spawn(callback, player, model)
	end
	return model
end

-- After an upgrade: rebuild in place if the vehicle is out, so the new model appears.
function VehicleService:Rebuild(player: Player)
	local model = VehicleService:Get(player)
	local chassis = model and model.PrimaryPart
	if not chassis then
		return
	end
	local _, yaw, _ = chassis.CFrame:ToOrientation()
	local ground = groundBelow(chassis.Position)
	spawnVehicle(player, CFrame.new(ground) * CFrame.fromOrientation(0, yaw, 0))
end

-- Brings the vehicle to a spot on the player's plot: no waiting, unlike the summon button
-- (PLOT_SUMMON_COOLDOWN only stops spamming rebuilds). Returns whether it came.
function VehicleService:SummonAt(player: Player, at: CFrame): boolean
	local now = os.clock()
	if now - (lastPlotSummon[player] or -math.huge) < PLOT_SUMMON_COOLDOWN then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		return false
	end
	lastPlotSummon[player] = now
	return spawnVehicle(player, at) ~= nil
end

-- The paint in the player's data changed: show it.
function VehicleService:Repaint(player: Player)
	local model = VehicleService:Get(player)
	local data = DataService:Get(player)
	if model and data then
		VehicleBuilder.repaint(model, paintOf(data))
	end
end

local function onSummon(player: Player)
	local now = os.clock()
	if now - (lastSummon[player] or -math.huge) < SUMMON_COOLDOWN then
		local waitFor = math.ceil(SUMMON_COOLDOWN - (now - (lastSummon[player] or 0)))
		Net.Notify:FireClient(
			player,
			string.format("เรียกรถได้อีกใน %d วินาที", waitFor)
		)
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		return
	end
	lastSummon[player] = now
	if spawnVehicle(player, nil) then
		Net.Notify:FireClient(player, "🚚 รถมาแล้ว! กด E ที่รถเพื่อขับ")
	end
end

local function onSetPaint(player: Player, index: unknown)
	if type(index) ~= "number" or index ~= index then
		return
	end
	local now = os.clock()
	if now - (lastPaint[player] or 0) < PAINT_COOLDOWN then
		return
	end
	lastPaint[player] = now
	local data = DataService:Get(player)
	if not data then
		return
	end
	data.PaintIndex = Upgrades.paintIndex(index)
	data.SpecialPaint = nil -- picking a free color takes off any special paint
	VehicleService:Repaint(player)
	PlayerStateService:Refresh(player)
end

-- Owned cosmetic paints (login reward, shop). "" switches back to the free color.
local function onSetSpecialPaint(player: Player, paintId: unknown)
	if type(paintId) ~= "string" or #paintId > 40 then
		return
	end
	local now = os.clock()
	if now - (lastPaint[player] or 0) < PAINT_COOLDOWN then
		return
	end
	lastPaint[player] = now
	local data = DataService:Get(player)
	if not data then
		return
	end
	if paintId == "" then
		data.SpecialPaint = nil
	else
		local cosmetic = Cosmetics.byId[paintId]
		if not cosmetic or cosmetic.kind ~= "paint" or not data.Cosmetics[paintId] then
			return
		end
		data.SpecialPaint = paintId
	end
	VehicleService:Repaint(player)
	PlayerStateService:Refresh(player)
end

local function onSetSeatsOpen(player: Player, open: unknown)
	local now = os.clock()
	if type(open) ~= "boolean" or now - (lastSeatsOpen[player] or 0) < PAINT_COOLDOWN then
		return
	end
	lastSeatsOpen[player] = now
	player:SetAttribute("SeatsOpen", open)
end

function VehicleService:Start()
	Net.SetSeatsOpen.OnServerEvent:Connect(onSetSeatsOpen)
	Net.SummonVehicle.OnServerEvent:Connect(onSummon)
	Net.SetPaint.OnServerEvent:Connect(onSetPaint)
	Net.SetSpecialPaint.OnServerEvent:Connect(onSetSpecialPaint)
	PlayerStateService:OnRefresh(updatePile)
	PlayerStateService:OnRefresh(function(player)
		refreshPrompts(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		local model = vehicles[player]
		if model then
			model:Destroy()
		end
		vehicles[player] = nil
		lastSummon[player] = nil
		lastPlotSummon[player] = nil
		lastPaint[player] = nil
		lastSeatsOpen[player] = nil
	end)
end

return VehicleService
