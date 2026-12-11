--!strict
-- Stealing one item from another player's parked vehicle. Every vehicle gets a "StealPrompt"
-- on its cargo pile (hidden on the owner's own screen by PromptController). The server decides
-- with Shared/Steal/StealRules and moves the item into the thief's bag. Bags carried on foot are
-- never stolen from.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local StealRules = require(Shared.Steal.StealRules)

local CargoService = require(script.Parent.CargoService)
local DataService = require(script.Parent.DataService)
local VehicleService = require(script.Parent.VehicleService)
local CrewService = require(script.Parent.CrewService)
local Net = require(script.Parent.Parent.Net)
local Prompts = require(script.Parent.Parent.Prompts)

local SAFE_ZONE_TAG = "SafeZone"
local PROMPT_NAME = "StealPrompt"
local PROMPT_REFRESH = 1
local STUDIO_NEWBIE_SECONDS = 20

local lastSteal: { [Player]: number } = {}
local protectedUntil: { [Player]: number } = {}
local prompts: { [Player]: ProximityPrompt } = {}
-- Whose vehicle each thief is holding the prompt on, and since when. The prompt's own hold time
-- is only enforced on the thief's machine, where a cheat can skip it.
local holds: { [Player]: { owner: Player, startedAt: number } } = {}

local StealService = {}

local function rootPart(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function inSafeZone(position: Vector3): boolean
	for _, zone in CollectionService:GetTagged(SAFE_ZONE_TAG) do
		if zone:IsA("BasePart") then
			local localPos = zone.CFrame:PointToObjectSpace(position)
			local half = zone.Size / 2
			if math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y and math.abs(localPos.Z) <= half.Z then
				return true
			end
		end
	end
	return false
end

local function onHoldBegan(thief: Player, owner: Player)
	holds[thief] = nil
	local root = rootPart(thief)
	if root and VehicleService:DistanceTo(owner, root.Position) <= StealRules.RANGE + 2 then
		holds[thief] = { owner = owner, startedAt = os.clock() }
	end
end

local function onSteal(thief: Player, victim: Player)
	local hold = holds[thief]
	holds[thief] = nil -- each steal needs its own hold
	local thiefData = DataService:Get(thief)
	local victimData = DataService:Get(victim)
	local thiefRoot = rootPart(thief)
	local vehicle = VehicleService:Get(victim)
	local chassis = vehicle and vehicle.PrimaryPart
	if not thiefData or not victimData or not thiefRoot or not chassis then
		return
	end

	local now = os.clock()
	local ok, reason = StealRules.check({
		now = now,
		sameUser = thief == victim,
		distance = VehicleService:DistanceTo(victim, thiefRoot.Position),
		thiefLastSteal = lastSteal[thief],
		victimProtectedUntil = protectedUntil[victim],
		thiefPlaySeconds = thiefData.PlaySeconds,
		victimPlaySeconds = victimData.PlaySeconds,
		thiefInSafeZone = inSafeZone(thiefRoot.Position),
		victimInSafeZone = inSafeZone(chassis.Position),
		victimCargoCount = #victimData.Cargo,
		thiefFreeSpace = CargoService:BagFreeSpace(thief),
		victimDriving = VehicleService:IsDriving(victim),
		vehicleGuarded = VehicleService:HasPassenger(victim),
		sameCrew = CrewService:SameCrew(thief, victim),
		heldSeconds = if hold and hold.owner == victim then now - hold.startedAt else 0,
	})
	if not ok then
		Net.Notify:FireClient(thief, reason)
		return
	end

	local itemId = CargoService:TakeRandomFromVehicle(victim)
	if not itemId then
		return
	end
	if not CargoService:AddToBag(thief, itemId) then
		CargoService:ReturnToVehicle(victim, itemId) -- should not happen after the rules check
		return
	end

	lastSteal[thief] = now
	protectedUntil[victim] = now + StealRules.VICTIM_PROTECTION

	local item = Items.byId[itemId]
	Net.Notify:FireClient(
		thief,
		string.format("ขโมย %s จากรถของ %s สำเร็จ!", item.name, victim.DisplayName),
		item.rarity
	)
	Net.Notify:FireClient(
		victim,
		string.format("โดน %s ขโมย %s ไปจากรถ!", thief.DisplayName, item.name),
		"Danger"
	)
end

local function attachPrompt(owner: Player, vehicle: Model)
	local pile = vehicle:FindFirstChild("CargoPile")
	if not pile then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "ขโมย"
	prompt.ObjectText = "รถของ " .. owner.DisplayName
	prompt.HoldDuration = StealRules.HOLD_DURATION
	prompt.MaxActivationDistance = StealRules.RANGE
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	Prompts.setShown(prompt, false)
	prompt:SetAttribute("Audience", "Others")
	prompt.Parent = pile
	prompt.PromptButtonHoldBegan:Connect(function(thief)
		onHoldBegan(thief, owner)
	end)
	prompt.Triggered:Connect(function(thief)
		onSteal(thief, owner)
	end)
	prompts[owner] = prompt
end

-- Only show the prompt when a steal could plausibly succeed.
local function refreshPrompts()
	local now = os.clock()
	for owner, prompt in prompts do
		if prompt.Parent then
			local data = DataService:Get(owner)
			local shown = data ~= nil
				and #data.Cargo > 0
				and data.PlaySeconds >= StealRules.NEWBIE_SECONDS
				and now >= (protectedUntil[owner] or 0)
				and not VehicleService:IsDriving(owner)
				and not VehicleService:HasPassenger(owner)
			Prompts.setShown(prompt, shown)
		else
			prompts[owner] = nil
		end
	end
end

function StealService:Start()
	if RunService:IsStudio() then
		-- Let Studio playtests (2 players) try stealing without waiting 10 minutes.
		StealRules.NEWBIE_SECONDS = STUDIO_NEWBIE_SECONDS
	end

	VehicleService:OnSpawned(attachPrompt)

	Players.PlayerRemoving:Connect(function(player)
		lastSteal[player] = nil
		protectedUntil[player] = nil
		prompts[player] = nil
		holds[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(PROMPT_REFRESH)
			refreshPrompts()
		end
	end)
end

return StealService
