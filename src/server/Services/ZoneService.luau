--!strict
-- Map zones (Config/Zones). Parts tagged ZoneVolume mark where each zone is; parts tagged ZoneGate
-- block the way in. The client opens gates locally for zones the player has unlocked (characters
-- and driven vehicles are simulated by their own client), so the server never trusts that: every
-- second it checks where each player is and moves anyone inside a locked zone back to the last
-- place they were allowed to be. Digging and selling inside a locked zone are refused too.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local NumberFormat = require(Shared.Economy.NumberFormat)
local Upgrades = require(Shared.Config.Upgrades)
local ZoneLogic = require(Shared.Zones.ZoneLogic)
local Zones = require(Shared.Config.Zones)

local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local VehicleService = require(script.Parent.VehicleService)
local Analytics = require(script.Parent.Parent.Analytics)
local Net = require(script.Parent.Parent.Net)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

local VOLUME_TAG = "ZoneVolume"
local GATE_TAG = "ZoneGate"
local GATE_PROMPT_RANGE = 12
local UNLOCK_COOLDOWN = 1
local GATE_REACH_SLACK = 8 -- extra studs allowed over the prompt range for movement lag

local ZoneService = {}

local lastSafe: { [Player]: CFrame } = {}
local lastUnlock: { [Player]: number } = {}
local warned: { [Player]: number } = {}

-- Whether the player stands at one of this zone's gates (the unlock window opens from there).
local function atGate(player: Player, zoneId: string): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	for _, gate in CollectionService:GetTagged(GATE_TAG) do
		if
			gate:IsA("BasePart")
			and gate:GetAttribute("ZoneId") == zoneId
			and (gate.Position - root.Position).Magnitude <= GATE_PROMPT_RANGE + GATE_REACH_SLACK
		then
			return true
		end
	end
	return false
end

local function tierOf(vehicleId: string): number?
	for i, vehicle in Upgrades.vehicles do
		if vehicle.id == vehicleId then
			return i
		end
	end
	return nil
end

local function inside(volume: BasePart, position: Vector3): boolean
	local p = volume.CFrame:PointToObjectSpace(position)
	local half = volume.Size / 2
	return math.abs(p.X) <= half.X and math.abs(p.Y) <= half.Y and math.abs(p.Z) <= half.Z
end

-- The zone at a world position, or nil when outside every ZoneVolume.
function ZoneService:ZoneAt(position: Vector3): Zones.Zone?
	for _, volume in CollectionService:GetTagged(VOLUME_TAG) do
		if volume:IsA("BasePart") and inside(volume, position) then
			local zoneId = volume:GetAttribute("ZoneId")
			local zone = type(zoneId) == "string" and Zones.byId[zoneId] or nil
			if zone and zone.id ~= Zones.DEFAULT_ID then
				return zone
			end
		end
	end
	return nil
end

function ZoneService:HasZone(player: Player, zoneId: string): boolean
	local data = DataService:Get(player)
	return data ~= nil and ZoneLogic.canEnter(Zones.byId[zoneId], data.UnlockedZones)
end

-- Whether this player may dig or sell at a spot (false inside zones they haven't unlocked).
function ZoneService:CanUseAt(player: Player, position: Vector3): boolean
	local data = DataService:Get(player)
	return data ~= nil and ZoneLogic.canEnter(self:ZoneAt(position), data.UnlockedZones)
end

local function requirementText(zone: Zones.Zone): string
	local vehicle = zone.requiresVehicle and Upgrades.vehicle(zone.requiresVehicle)
	return if vehicle then vehicle.name .. " ขึ้นไป" else ""
end

local BLOCKER_TEXT: { [string]: (Zones.Zone) -> string } = {
	owned = function(zone)
		return "ปลดล็อก" .. zone.name .. "แล้ว"
	end,
	vehicle = function(zone)
		return "🔒 ต้องมี " .. requirementText(zone) .. " ก่อน"
	end,
	cash = function(zone)
		return "💸 เงินไม่พอ ต้องมี ฿" .. NumberFormat.short(zone.cost)
	end,
}

local function onUnlockZone(player: Player, zoneId: unknown)
	if type(zoneId) ~= "string" or #zoneId > 40 then
		return
	end
	local now = os.clock()
	if now - (lastUnlock[player] or 0) < UNLOCK_COOLDOWN then
		return
	end
	lastUnlock[player] = now
	local data = DataService:Get(player)
	local zone = Zones.byId[zoneId]
	if not data or not zone or not atGate(player, zone.id) then
		return
	end
	local blocker = ZoneLogic.blocker(zone, data.UnlockedZones, data.Vehicle, data.Cash, tierOf)
	if blocker then
		local text = BLOCKER_TEXT[blocker]
		if text then
			Net.Notify:FireClient(player, text(zone))
		end
		return
	end
	data.Cash -= zone.cost
	data.UnlockedZones[zone.id] = true
	Analytics.spent(player, zone.cost, data.Cash, "zone:" .. zone.id)
	Analytics.progress(player, "zones", table.find(Zones.order, zone.id) or 0, zone.id)
	PlayerStateService:Refresh(player)
	Net.ZoneUnlocked:FireClient(player, zone.id)
	PlayerEvents.fire("zone", player, zone.id)
	Net.Notify:FireAllClients(
		string.format("📢 %s ปลดล็อกโซน%s %s!", player.DisplayName, zone.name, zone.icon),
		"Rare"
	)
end

local function registerGate(gate: Instance)
	if not gate:IsA("BasePart") or gate:FindFirstChild("ZonePrompt") then
		return
	end
	local zoneId = gate:GetAttribute("ZoneId")
	local zone = type(zoneId) == "string" and Zones.byId[zoneId] or nil
	if not zone then
		warn("[ZoneService] ZoneGate without a valid ZoneId:", gate:GetFullName())
		return
	end
	gate.Anchored = true
	gate.CanCollide = true -- the client opens it locally for players who own the zone
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ZonePrompt"
	prompt.ActionText = "ปลดล็อก"
	prompt.ObjectText = zone.icon .. " " .. zone.name
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = GATE_PROMPT_RANGE
	prompt.Parent = gate
	prompt.Triggered:Connect(function(player)
		if not ZoneService:HasZone(player, zone.id) then
			Net.OpenZoneGate:FireClient(player, zone.id)
		end
	end)
end

local function spawnCFrame(): CFrame
	local spawn = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	return if spawn and spawn:IsA("BasePart") then spawn.CFrame + Vector3.new(0, 4, 0) else CFrame.new(0, 5, 0)
end

-- Moves a player (and the vehicle they drive) back to their last allowed spot.
local function sendBack(player: Player, root: BasePart, zone: Zones.Zone)
	local target = lastSafe[player] or spawnCFrame()
	local vehicle = VehicleService:Get(player)
	if vehicle and VehicleService:IsDriving(player) then
		local offset = root.CFrame:ToObjectSpace(vehicle:GetPivot())
		vehicle:PivotTo(target * offset + Vector3.new(0, 1, 0))
		for _, part in vehicle:GetDescendants() do
			if part:IsA("BasePart") then
				part.AssemblyLinearVelocity = Vector3.zero
				part.AssemblyAngularVelocity = Vector3.zero
			end
		end
	else
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.SeatPart then
			-- Riding in someone else's vehicle: only the rider goes back.
			VehicleService:Unseat(humanoid)
			task.wait()
		end
		if character and character.Parent then
			character:PivotTo(target)
		end
	end
	local now = os.clock()
	if now - (warned[player] or 0) > 3 then
		warned[player] = now
		Net.Notify:FireClient(
			player,
			string.format("🔒 ยังไม่ได้ปลดล็อกโซน%s", zone.name)
		)
	end
end

local function checkPlayers()
	for _, player in Players:GetPlayers() do
		local data = DataService:Get(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if data and root and root:IsA("BasePart") then
			local zone = ZoneService:ZoneAt(root.Position)
			if ZoneLogic.canEnter(zone, data.UnlockedZones) then
				lastSafe[player] = root.CFrame
			elseif zone then
				task.spawn(sendBack, player, root, zone)
			end
		end
	end
end

function ZoneService:Init()
	Net.UnlockZone.OnServerEvent:Connect(onUnlockZone)
end

function ZoneService:Start()
	for _, gate in CollectionService:GetTagged(GATE_TAG) do
		registerGate(gate)
	end
	CollectionService:GetInstanceAddedSignal(GATE_TAG):Connect(registerGate)
	for _, volume in CollectionService:GetTagged(VOLUME_TAG) do
		if volume:IsA("BasePart") then
			volume.CanCollide = false
			volume.CanQuery = false
			volume.CanTouch = false
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		lastSafe[player] = nil
		lastUnlock[player] = nil
		warned[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(Zones.CHECK_INTERVAL)
			checkPlayers()
		end
	end)
end

return ZoneService
