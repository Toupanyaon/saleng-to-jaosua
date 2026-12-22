--!strict
-- Stealing one item from another player's parked vehicle. Every vehicle gets a "StealPrompt"
-- on its cargo pile (hidden on the owner's own screen by PromptController). The server decides
-- with Shared/Steal/StealRules and moves the item into the thief's bag. Bags carried on foot are
-- never stolen from.
-- After a steal the owner (or their crew) can chase the thief and hold "ทวงคืน" on them within
-- 15 seconds (R5, Shared/Steal/ChaseRules): the thief wears a "🦹 ขโมย!" sign meanwhile.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buyers = require(Shared.Config.Buyers)
local ChaseRules = require(Shared.Steal.ChaseRules)
local Items = require(Shared.Config.Items)
local NumberFormat = require(Shared.Economy.NumberFormat)
local StealRules = require(Shared.Steal.StealRules)

local CargoService = require(script.Parent.CargoService)
local DataService = require(script.Parent.DataService)
local VehicleService = require(script.Parent.VehicleService)
local CrewService = require(script.Parent.CrewService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local Analytics = require(script.Parent.Parent.Analytics)
local Net = require(script.Parent.Parent.Net)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)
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

-- One open chase per thief (a thief's cooldown is longer than a chase).
type Chase = { owner: Player, itemId: string, stolenAt: number, sign: BillboardGui?, prompt: ProximityPrompt? }
local chases: { [Player]: Chase } = {}
local bannedUntil: { [Player]: number } = {}
local claimHolds: { [Player]: { thief: Player, startedAt: number } } = {}

local StealService = {}

local startChase: (Player, Player, string, number) -> ()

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

local function endChase(thief: Player, chase: Chase)
	if chases[thief] == chase then
		chases[thief] = nil
	end
	if chase.sign then
		chase.sign:Destroy()
	end
	if chase.prompt then
		chase.prompt:Destroy()
	end
end

-- Players within the announce radius of a point, plus the ones named.
local function nearby(position: Vector3, also: { Player }): { Player }
	local list = table.clone(also)
	for _, other in Players:GetPlayers() do
		local root = rootPart(other)
		if
			not table.find(list, other)
			and root
			and (root.Position - position).Magnitude <= ChaseRules.ANNOUNCE_RADIUS
		then
			table.insert(list, other)
		end
	end
	return list
end

local function onClaim(claimer: Player, thief: Player)
	local hold = claimHolds[claimer]
	claimHolds[claimer] = nil -- each claim needs its own hold
	local chase = chases[thief]
	local claimerRoot = rootPart(claimer)
	local thiefRoot = rootPart(thief)
	local thiefData = DataService:Get(thief)
	if not chase or not claimerRoot or not thiefRoot or not thiefData or not DataService:Get(chase.owner) then
		return
	end
	local owner = chase.owner
	local now = os.clock()
	local ok, reason = ChaseRules.check({
		now = now,
		stolenAt = chase.stolenAt,
		isOwner = claimer == owner,
		ownerCrew = CrewService:SameCrew(claimer, owner),
		distance = (claimerRoot.Position - thiefRoot.Position).Magnitude,
		heldSeconds = if hold and hold.thief == thief then now - hold.startedAt else 0,
		itemInBag = table.find(thiefData.Bag, chase.itemId) ~= nil,
	})
	if not ok then
		Net.Notify:FireClient(claimer, reason)
		return
	end
	endChase(thief, chase)
	if not CargoService:TakeFromBag(thief, chase.itemId) then
		return
	end
	bannedUntil[thief] = now + ChaseRules.THIEF_BAN

	local item = Items.byId[chase.itemId]
	local where = ChaseRules.returnTo(CargoService:BagFreeSpace(owner), CargoService:VehicleFreeSpace(owner))
	local backText
	if where == "bag" then
		CargoService:AddToBag(owner, chase.itemId)
		backText = "กลับเข้ากระสอบ"
	elseif where == "vehicle" then
		CargoService:ReturnToVehicle(owner, chase.itemId)
		backText = "กลับขึ้นรถ"
	else
		local ownerData = DataService:Get(owner) :: DataService.PlayerData
		local price = CargoService:PriceAt(Buyers.DEFAULT_ID)(chase.itemId) or item.value
		local cash = math.floor(price)
		ownerData.Cash += cash
		Analytics.earned(owner, cash, ownerData.Cash, "Gameplay", "reclaim")
		PlayerStateService:Refresh(owner)
		backText = "ของเต็มแล้ว ได้เงิน ฿" .. NumberFormat.short(cash)
	end

	local who = if claimer == owner
		then owner.DisplayName
		else claimer.DisplayName .. " (แก๊ง " .. owner.DisplayName .. ")"
	for _, listener in nearby(thiefRoot.Position, { owner, claimer, thief }) do
		local text = if listener == owner
			then string.format("⚖️ ทวงคืน %s สำเร็จ! %s", item.name, backText)
			elseif listener == thief then string.format(
				"⚖️ โดน %s ทวงคืน %s ห้ามขโมย %d วินาที",
				who,
				item.name,
				ChaseRules.THIEF_BAN
			)
			else string.format(
				"⚖️ %s ทวงคืน %s จาก %s สำเร็จ!",
				who,
				item.name,
				thief.DisplayName
			)
		Net.Notify:FireClient(listener, text, if listener == thief then "Danger" else "Epic")
	end
end

-- The thief's head sign and the "ทวงคืน" prompt on them, for CHASE_SECONDS.
function startChase(thief: Player, owner: Player, itemId: string, now: number)
	local previous = chases[thief]
	if previous then
		endChase(thief, previous)
	end
	local character = thief.Character
	local head = character and character:FindFirstChild("Head")
	local root = rootPart(thief)
	if not head or not root then
		return
	end
	local chase: Chase = { owner = owner, itemId = itemId, stolenAt = now }
	chases[thief] = chase

	local sign = Instance.new("BillboardGui")
	sign.Name = "ThiefSign"
	sign.Size = UDim2.fromOffset(150, 44)
	sign.StudsOffset = Vector3.new(0, 4.2, 0)
	sign.AlwaysOnTop = true
	sign.MaxDistance = 250
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(150, 20, 20)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = "🦹 ขโมย!"
	label.Parent = sign
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = label
	sign.Parent = head
	chase.sign = sign

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ReclaimPrompt"
	prompt.ActionText = "ทวงคืน"
	prompt.ObjectText = Items.byId[itemId].name
	prompt.HoldDuration = ChaseRules.HOLD_DURATION
	prompt.MaxActivationDistance = ChaseRules.RANGE
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt:SetAttribute("Audience", "Chasers")
	prompt:SetAttribute("ChaseOwnerUserId", owner.UserId)
	Prompts.setShown(prompt, true)
	prompt.Parent = root
	prompt.PromptButtonHoldBegan:Connect(function(claimer)
		claimHolds[claimer] = nil
		local claimerRoot = rootPart(claimer)
		local thiefRoot = rootPart(thief)
		if
			claimerRoot
			and thiefRoot
			and (claimerRoot.Position - thiefRoot.Position).Magnitude <= ChaseRules.RANGE + 2
		then
			claimHolds[claimer] = { thief = thief, startedAt = os.clock() }
		end
	end)
	prompt.Triggered:Connect(function(claimer)
		onClaim(claimer, thief)
	end)
	chase.prompt = prompt

	Net.Stolen:FireClient(owner, thief, itemId, ChaseRules.CHASE_SECONDS)
	for _, member in CrewService:MembersOf(owner) do
		if member ~= owner and member ~= thief then
			Net.Notify:FireClient(
				member,
				string.format(
					"👥 %s โดน %s ขโมย ช่วยไล่ทวงคืน!",
					owner.DisplayName,
					thief.DisplayName
				),
				"Danger"
			)
		end
	end
	task.delay(ChaseRules.CHASE_SECONDS, function()
		if chases[thief] == chase then
			endChase(thief, chase)
			if owner.Parent == Players then
				Net.Notify:FireClient(owner, "หมดเวลาทวงคืนแล้ว")
			end
		end
	end)
end

-- The thief sold or loaded the item before being caught: the chase is over.
local function checkItemGone(thief: Player)
	local chase = chases[thief]
	local data = DataService:Get(thief)
	if chase and data and not table.find(data.Bag, chase.itemId) then
		endChase(thief, chase)
		if chase.owner.Parent == Players then
			Net.Notify:FireClient(
				chase.owner,
				"ขโมยเอาของไปแล้ว ทวงไม่ได้"
			)
		end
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
		thiefBannedUntil = bannedUntil[thief],
		victimProtectedUntil = protectedUntil[victim],
		thiefPlaySeconds = thiefData.PlaySeconds,
		victimPlaySeconds = victimData.PlaySeconds,
		thiefInSafeZone = inSafeZone(thiefRoot.Position),
		victimInSafeZone = inSafeZone(chassis.Position),
		victimCargoCount = #victimData.Cargo,
		thiefFreeSpace = CargoService:BagFreeSpace(thief),
		victimDriving = VehicleService:IsDriving(victim),
		victimInCutscene = victim:GetAttribute("InCutscene") == true,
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
	PlayerEvents.fire("stole", thief, itemId)
	PlayerEvents.fire("robbed", victim, itemId)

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
	startChase(thief, victim, itemId, now)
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

-- Studio only (StudioDebugService): a chase where the player is both thief and owner, so one
-- player can see the sign, the banner and the prompt. The item must be in their bag.
function StealService:DebugChase(player: Player, itemId: string)
	if RunService:IsStudio() and Items.byId[itemId] then
		startChase(player, player, itemId, os.clock())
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
		bannedUntil[player] = nil
		claimHolds[player] = nil
		local chase = chases[player]
		if chase then
			endChase(player, chase)
		end
		for thief, other in chases do
			if other.owner == player then
				endChase(thief, other)
			end
		end
	end)
	PlayerEvents.on("sell", checkItemGone)
	PlayerEvents.on("load", checkItemGone)

	task.spawn(function()
		while true do
			task.wait(PROMPT_REFRESH)
			refreshPrompts()
		end
	end)
end

return StealService
