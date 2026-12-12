--!strict
-- Junk piles: digging, loot rolls (with luck and pity), old safes, pile charges, and the
-- garbage-truck event. Piles are any Part tagged "ScrapPile" with a PileType attribute.
-- Digging uses a server-owned ProximityPrompt; the server re-checks distance and cooldown,
-- because exploiters can fire prompts from anywhere.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local LootTables = require(Shared.Config.LootTables)
local Upgrades = require(Shared.Config.Upgrades)
local WeightedTable = require(Shared.Loot.WeightedTable)

local BonusService = require(script.Parent.BonusService)
local CargoService = require(script.Parent.CargoService)
local DataService = require(script.Parent.DataService)
local DailyService = require(script.Parent.DailyService)
local EventService = require(script.Parent.EventService)
local ZoneService = require(script.Parent.ZoneService)
local Net = require(script.Parent.Parent.Net)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

local PILE_TAG = "ScrapPile"
local EVENT_SPAWN_TAG = "EventSpawn"
local SHOP_TAG = "ScrapShop"
local PROMPT_NAME = "DigPrompt"
local DIG_RANGE = 10
local COOLDOWN_FACTOR = 0.9 -- allow small timing jitter vs. the tool's dig time

type Pile = {
	part: BasePart,
	pileType: string,
	charges: number,
	maxCharges: number,
	regenSeconds: number,
	regenElapsed: number,
	respawnSeconds: number,
	depleted: boolean, -- emptied and hidden, waiting to respawn
	shownTransparency: number,
	shownCanCollide: boolean,
	prompt: ProximityPrompt,
	isEvent: boolean,
}

local piles: { [BasePart]: Pile } = {}
local lastDig: { [Player]: number } = {}

local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

local ScrapService = {}

local function updatePrompt(pile: Pile)
	local def = LootTables.piles[pile.pileType]
	pile.prompt.ObjectText = string.format("%s (%d/%d)", def.name, pile.charges, pile.maxCharges)
	pile.prompt.Enabled = pile.charges > 0
end

-- An emptied pile disappears, then comes back full after respawnSeconds.
local function deplete(pile: Pile)
	pile.depleted = true
	pile.part.Transparency = 1
	pile.part.CanCollide = false
	updatePrompt(pile)
	task.delay(pile.respawnSeconds, function()
		if piles[pile.part] ~= pile then
			return -- pile was removed from the map meanwhile
		end
		pile.depleted = false
		pile.charges = pile.maxCharges
		pile.regenElapsed = 0
		pile.part.Transparency = pile.shownTransparency
		pile.part.CanCollide = pile.shownCanCollide
		updatePrompt(pile)
	end)
end

local function rootPart(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function rollFind(player: Player, pile: Pile): (string, string?)
	local data = DataService:Get(player)
	assert(data, "rollFind needs loaded data")
	local entries = LootTables.piles[pile.pileType].entries
	local luck = BonusService:Compute(player, "luck")

	local entry
	if data.TotalDigs == 0 then
		entry = { id = LootTables.FIRST_DIG_ITEM, weight = 1 }
	else
		local limit = if data.RaresFound == 0 then LootTables.EARLY_PITY_LIMIT else LootTables.PITY_LIMIT
		local newCount
		entry, newCount = WeightedTable.rollWithPity(entries, rand, luck, data.Pity[pile.pileType] or 0, limit)
		data.Pity[pile.pileType] = newCount
	end

	data.TotalDigs += 1
	if entry.luckScaled then
		data.RaresFound += 1
	end

	if entry.id == Items.SAFE_ID then
		local inner = WeightedTable.pick(LootTables.safe, rand, luck)
		return entry.id, inner.id
	end
	return entry.id, nil
end

-- One dig's normal find: into the bag, shown, counted for quests, announced if legendary.
local function findNormal(player: Player, pile: Pile)
	local foundId, safeContentId = rollFind(player, pile)
	local grantId = safeContentId or foundId
	if safeContentId then
		CargoService:MarkFound(player, foundId) -- the safe itself never enters the cargo
	end
	CargoService:AddToBag(player, grantId)
	Net.LootFound:FireClient(player, foundId, safeContentId, pile.part.Position)

	local granted = Items.byId[grantId]
	local rank = Items.RARITY_ORDER[granted.rarity]
	-- Lifetime counters for achievements (AchievementService).
	if safeContentId then
		PlayerEvents.fire("stat", player, "safes", 1)
	end
	if pile.pileType == "truck" then
		PlayerEvents.fire("stat", player, "truckDigs", 1)
	end
	if rank >= Items.RARITY_ORDER.Rare then
		PlayerEvents.fire("stat", player, "rares", 1)
	end
	if granted.rarity == "Epic" then
		PlayerEvents.fire("stat", player, "epics", 1)
	elseif granted.rarity == "Legendary" then
		PlayerEvents.fire("stat", player, "legendaries", 1)
	end
	if rank >= Items.RARITY_ORDER.Uncommon then
		DailyService:Progress(player, "findGood", 1)
	end
	if rank >= Items.RARITY_ORDER.Rare then
		DailyService:Progress(player, "findRare", 1)
	end
	if granted.rarity == "Legendary" then
		Net.Notify:FireAllClients(string.format("📢 %s เจอ %s!", player.DisplayName, granted.name), "Legendary")
	end
end

local function onDig(player: Player, pile: Pile)
	local data = DataService:Get(player)
	if not data or piles[pile.part] ~= pile then
		return
	end

	-- Cooldown: the prompt's hold time is only enforced on the client, so enforce it here.
	local now = os.clock()
	local digTime = Upgrades.tool(data.Tool).digTime
	if now - (lastDig[player] or 0) < digTime * COOLDOWN_FACTOR then
		return
	end

	local root = rootPart(player)
	local reach = DIG_RANGE + math.max(pile.part.Size.X, pile.part.Size.Z) / 2 + 2
	if not root or (root.Position - pile.part.Position).Magnitude > reach then
		return
	end
	if pile.charges <= 0 or not ZoneService:CanUseAt(player, pile.part.Position) then
		return
	end
	if CargoService:BagFreeSpace(player) <= 0 then
		Net.Notify:FireClient(
			player,
			"กระสอบเต็มแล้ว! เอาไปเทขึ้นรถ หรือไปขายที่ร้าน"
		)
		return
	end

	lastDig[player] = now
	pile.charges -= 1

	-- Daily quest progress (digs only; steals don't count).
	DailyService:Progress(player, "dig", 1)
	if pile.pileType == LootTables.EVENT_PILE_TYPE then
		DailyService:Progress(player, "truckPile", 1)
	end

	-- A normal pile during an event can give an event item instead (never on the first dig ever).
	local eventItemId = if pile.isEvent or data.TotalDigs == 0 then nil else EventService:TryFind(player, data)
	if eventItemId then
		data.TotalDigs += 1
		Net.LootFound:FireClient(player, eventItemId, nil, pile.part.Position)
	else
		findNormal(player, pile)
	end

	if pile.charges > 0 then
		updatePrompt(pile)
	elseif pile.isEvent then
		pile.part:Destroy() -- removal signal cleans up the registry
	else
		deplete(pile)
	end
end

local function registerPile(part: Instance)
	if not part:IsA("BasePart") or piles[part] then
		return
	end
	local pileType = part:GetAttribute("PileType")
	local def = if type(pileType) == "string" then LootTables.piles[pileType] else nil
	if not def then
		warn(string.format("[ScrapService] %s has no valid PileType attribute", part:GetFullName()))
		return
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "คุ้ย"
	prompt.HoldDuration = Upgrades.tools[1].digTime -- each client shows its own tool's time
	prompt.MaxActivationDistance = DIG_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Parent = part

	local pile: Pile = {
		part = part,
		pileType = pileType :: string,
		charges = def.maxCharges,
		maxCharges = def.maxCharges,
		regenSeconds = def.regenSeconds,
		regenElapsed = 0,
		respawnSeconds = def.respawnSeconds,
		depleted = false,
		shownTransparency = part.Transparency,
		shownCanCollide = part.CanCollide,
		prompt = prompt,
		isEvent = part:GetAttribute("IsEvent") == true,
	}
	piles[part] = pile
	updatePrompt(pile)

	prompt.Triggered:Connect(function(player)
		onDig(player, pile)
	end)
end

local function eventSpawnPosition(): Vector3
	local spawns = CollectionService:GetTagged(EVENT_SPAWN_TAG)
	if #spawns > 0 then
		local spot = spawns[rng:NextInteger(1, #spawns)]
		if spot:IsA("BasePart") then
			return spot.Position
		end
	end
	local shop = CollectionService:GetTagged(SHOP_TAG)[1]
	local center = if shop and shop:IsA("BasePart") then shop.Position else Vector3.zero
	local angle = rng:NextNumber() * math.pi * 2
	return center + Vector3.new(math.cos(angle) * 60, 0, math.sin(angle) * 60)
end

local function spawnGarbageTruckPile()
	local part = Instance.new("Part")
	part.Name = "GarbageTruckPile"
	part.Anchored = true
	part.Size = Vector3.new(12, 5, 12)
	part.Color = Color3.fromRGB(120, 90, 60)
	part.Material = Enum.Material.Ground
	local position = eventSpawnPosition()
	part.Position = Vector3.new(position.X, math.max(position.Y, 2.5), position.Z)
	part:SetAttribute("PileType", LootTables.EVENT_PILE_TYPE)
	part:SetAttribute("IsEvent", true)

	-- Visible from anywhere on the map: an outline through walls and a floating sign.
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.fromRGB(255, 150, 40)
	highlight.FillTransparency = 0.6
	highlight.OutlineColor = Color3.fromRGB(255, 220, 80)
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = part

	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromOffset(240, 50)
	sign.StudsOffset = Vector3.new(0, 7, 0)
	sign.AlwaysOnTop = true
	sign.MaxDistance = 2000
	sign.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.BuilderSansBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 200, 60)
	label.TextStrokeTransparency = 0.3
	label.Text = "🚛 กองรถขยะ"
	label.Parent = sign

	part.Parent = Workspace
	CollectionService:AddTag(part, PILE_TAG)

	Net.Notify:FireAllClients(
		"🚛 รถขยะมาเทกองใหม่! รีบไปคุ้ยก่อนคนอื่น",
		"Epic"
	)

	task.delay(LootTables.EVENT_LIFETIME, function()
		if part.Parent then
			part:Destroy()
		end
	end)
end

function ScrapService:Start()
	for _, part in CollectionService:GetTagged(PILE_TAG) do
		registerPile(part)
	end
	CollectionService:GetInstanceAddedSignal(PILE_TAG):Connect(registerPile)
	CollectionService:GetInstanceRemovedSignal(PILE_TAG):Connect(function(part)
		if part:IsA("BasePart") then
			piles[part] = nil
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastDig[player] = nil
	end)

	-- Charge regeneration.
	RunService.Heartbeat:Connect(function(dt)
		for _, pile in piles do
			if not pile.depleted and pile.regenSeconds > 0 and pile.charges < pile.maxCharges then
				pile.regenElapsed += dt
				if pile.regenElapsed >= pile.regenSeconds then
					pile.regenElapsed = 0
					pile.charges += 1
					updatePrompt(pile)
				end
			end
		end
	end)

	-- Garbage-truck event.
	task.spawn(function()
		local interval = if RunService:IsStudio() then LootTables.EVENT_INTERVAL_STUDIO else LootTables.EVENT_INTERVAL
		while true do
			task.wait(interval)
			if #Players:GetPlayers() > 0 then
				spawnGarbageTruckPile()
			end
		end
	end)
end

return ScrapService
