--!strict
-- Stealing one item from another player's cargo. Every player's character gets a "StealPrompt";
-- the server decides with Shared/Steal/StealRules and moves the item. The owner's own client
-- hides its prompt (StealPromptController), but the server still refuses self-steals.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local StealRules = require(Shared.Steal.StealRules)

local CargoService = require(script.Parent.CargoService)
local DataService = require(script.Parent.DataService)
local Net = require(script.Parent.Parent.Net)

local SAFE_ZONE_TAG = "SafeZone"
local PROMPT_NAME = "StealPrompt"
local PROMPT_REFRESH = 1
local STUDIO_NEWBIE_SECONDS = 20

local lastSteal: { [Player]: number } = {}
local protectedUntil: { [Player]: number } = {}

local StealService = {}

local function rootPart(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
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

local function onSteal(thief: Player, victim: Player)
	local thiefData = DataService:Get(thief)
	local victimData = DataService:Get(victim)
	local thiefRoot = rootPart(thief)
	local victimRoot = rootPart(victim)
	if not thiefData or not victimData or not thiefRoot or not victimRoot then
		return
	end

	local now = os.clock()
	local ok, reason = StealRules.check({
		now = now,
		sameUser = thief == victim,
		distance = (thiefRoot.Position - victimRoot.Position).Magnitude,
		thiefLastSteal = lastSteal[thief],
		victimProtectedUntil = protectedUntil[victim],
		thiefPlaySeconds = thiefData.PlaySeconds,
		victimPlaySeconds = victimData.PlaySeconds,
		thiefInSafeZone = inSafeZone(thiefRoot.Position),
		victimInSafeZone = inSafeZone(victimRoot.Position),
		victimCargoCount = #victimData.Cargo,
		thiefFreeSpace = CargoService:FreeSpace(thief),
	})
	if not ok then
		Net.Notify:FireClient(thief, reason)
		return
	end

	local itemId = CargoService:TakeRandom(victim)
	if not itemId then
		return
	end
	if not CargoService:Add(thief, itemId) then
		CargoService:Add(victim, itemId) -- give it back; should not happen after the rules check
		return
	end

	lastSteal[thief] = now
	protectedUntil[victim] = now + StealRules.VICTIM_PROTECTION

	local item = Items.byId[itemId]
	Net.Notify:FireClient(
		thief,
		string.format("ขโมย %s จาก %s สำเร็จ!", item.name, victim.DisplayName),
		item.rarity
	)
	Net.Notify:FireClient(
		victim,
		string.format("โดน %s ขโมย %s ไป!", thief.DisplayName, item.name),
		"Danger"
	)
end

local function attachPrompt(player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "ขโมย"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = StealRules.HOLD_DURATION
	prompt.MaxActivationDistance = StealRules.RANGE
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.Enabled = false
	prompt.Parent = root
	prompt.Triggered:Connect(function(thief)
		onSteal(thief, player)
	end)
end

-- Only show the prompt when a steal could plausibly succeed (cargo not empty, not protected).
local function refreshPrompts()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local root = rootPart(player)
		local prompt = root and root:FindFirstChild(PROMPT_NAME)
		if prompt and prompt:IsA("ProximityPrompt") then
			local data = DataService:Get(player)
			prompt.Enabled = data ~= nil
				and #data.Cargo > 0
				and data.PlaySeconds >= StealRules.NEWBIE_SECONDS
				and now >= (protectedUntil[player] or 0)
		end
	end
end

function StealService:Start()
	if RunService:IsStudio() then
		-- Let Studio playtests (Test > Start with 2 players) try stealing without waiting 10 minutes.
		StealRules.NEWBIE_SECONDS = STUDIO_NEWBIE_SECONDS
	end

	local function onPlayer(player: Player)
		if player.Character then
			task.spawn(attachPrompt, player, player.Character)
		end
		player.CharacterAdded:Connect(function(character)
			attachPrompt(player, character)
		end)
	end
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)

	Players.PlayerRemoving:Connect(function(player)
		lastSteal[player] = nil
		protectedUntil[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(PROMPT_REFRESH)
			refreshPrompts()
		end
	end)
end

return StealService
