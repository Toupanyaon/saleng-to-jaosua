--!strict
-- Junk piles: digging, loot rolls (with luck and pity), old safes, pile charges, and the
-- garbage-truck event, plus the R2 extras: combos, double digs, lucky piles and small surprises
-- (Config/DigFun). Piles are any Part tagged "ScrapPile" with a PileType attribute.
-- Digging uses a server-owned ProximityPrompt; the server re-checks distance and cooldown,
-- because exploiters can fire prompts from anywhere.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DigFun = require(Shared.Config.DigFun)
local DigLogic = require(Shared.Dig.DigLogic)
local Items = require(Shared.Config.Items)
local LootTables = require(Shared.Config.LootTables)
local DayNightConfig = require(Shared.Config.DayNight)
local Multipliers = require(Shared.Economy.Multipliers)
local Upgrades = require(Shared.Config.Upgrades)
local VillagerLogic = require(Shared.Villagers.VillagerLogic)
local Villagers = require(Shared.Config.Villagers)
local WeightedTable = require(Shared.Loot.WeightedTable)

local BonusService = require(script.Parent.BonusService)
local CargoService = require(script.Parent.CargoService)
local DataService = require(script.Parent.DataService)
local DailyService = require(script.Parent.DailyService)
local EventService = require(script.Parent.EventService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local ZoneService = require(script.Parent.ZoneService)
local Analytics = require(script.Parent.Parent.Analytics)
local Net = require(script.Parent.Parent.Net)
local Clock = require(script.Parent.Parent.Clock)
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
	luckyToken: number?, -- set while this pile is a lucky pile
}

type Combo = { count: number, last: number? }

local piles: { [BasePart]: Pile } = {}
local lastDig: { [Player]: number } = {}
local combos: { [Player]: Combo } = {}
local luckyToken = 0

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

local LUCKY_FX = "LuckyFx"

-- Gold glow, sparkles and a sign that can be seen from far away, all named LUCKY_FX. Built on
-- the server so every player sees the same lucky pile.
local function setLucky(pile: Pile, token: number?)
	pile.luckyToken = token
	for _, child in pile.part:GetChildren() do
		if child.Name == LUCKY_FX then
			child:Destroy()
		end
	end
	if not token then
		return
	end
	local gold = Color3.fromRGB(255, 205, 60)
	local highlight = Instance.new("Highlight")
	highlight.Name = LUCKY_FX
	highlight.FillColor = gold
	highlight.FillTransparency = 0.45
	highlight.OutlineColor = Color3.fromRGB(255, 240, 150)
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = pile.part
	local attachment = Instance.new("Attachment")
	attachment.Name = LUCKY_FX
	attachment.Position = Vector3.new(0, pile.part.Size.Y / 2, 0)
	attachment.Parent = pile.part
	local light = Instance.new("PointLight")
	light.Color = gold
	light.Range = 22
	light.Brightness = 3
	light.Parent = attachment
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Color = ColorSequence.new(gold)
	sparkles.LightEmission = 0.8
	sparkles.Rate = 12
	sparkles.Speed = NumberRange.new(2, 5)
	sparkles.SpreadAngle = Vector2.new(60, 60)
	sparkles.Lifetime = NumberRange.new(1, 1.6)
	sparkles.Size = NumberSequence.new(0.5, 0)
	sparkles.Parent = attachment
	local sign = Instance.new("BillboardGui")
	sign.Name = LUCKY_FX
	sign.Size = UDim2.fromOffset(200, 44)
	sign.StudsOffset = Vector3.new(0, pile.part.Size.Y / 2 + 4, 0)
	sign.AlwaysOnTop = true
	sign.MaxDistance = 600
	sign.Parent = pile.part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.BuilderSansBold
	label.TextScaled = true
	label.TextColor3 = gold
	label.TextStrokeTransparency = 0.3
	label.Text = string.format("✨ กองนำโชค โชค x%g", DigFun.LUCKY_LUCK)
	label.Parent = sign
end

-- An emptied pile disappears, then comes back full after respawnSeconds.
local function deplete(pile: Pile)
	setLucky(pile, nil)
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

-- The story's guarantee (StoryService): (player, zone id, night) -> an item id to give instead.
local findOverride: ((Player, string, boolean) -> string?)? = nil

-- `extra`: luck Sources for this dig only. `bonus`: the second item of a double dig, which
-- leaves pity and the dig counters alone. `night`: roll a night item (LootTables.night) instead
-- of the pile's table; it counts for pity like any Rare+ find.
local function rollFind(
	player: Player,
	pileType: string,
	extra: { Multipliers.Source },
	bonus: boolean,
	night: boolean,
	forced: string?
): (string, string?)
	local data = DataService:Get(player)
	assert(data, "rollFind needs loaded data")
	local entries = LootTables.piles[pileType].entries
	local luck = BonusService:ComputeWith(player, "luck", extra)

	local entry
	if bonus then
		entry = WeightedTable.pick(entries, rand, luck)
		if entry.id == Items.SAFE_ID then
			return entry.id, WeightedTable.pick(LootTables.safe, rand, luck).id
		end
		return entry.id, nil
	elseif data.TotalDigs == 0 then
		entry = { id = LootTables.FIRST_DIG_ITEM, weight = 1 }
	elseif forced then
		-- The story's guarantee (StoryService): a set item, counted like any find, pity reset.
		entry = {
			id = forced,
			weight = 1,
			luckScaled = Items.RARITY_ORDER[Items.byId[forced].rarity] >= Items.RARITY_ORDER.Rare,
		}
		data.Pity[pileType] = 0
	elseif night then
		entry = WeightedTable.pick(LootTables.night, rand, luck)
		data.Pity[pileType] = 0
	else
		local limit = if data.RaresFound == 0 then LootTables.EARLY_PITY_LIMIT else LootTables.PITY_LIMIT
		local newCount
		entry, newCount = WeightedTable.rollWithPity(entries, rand, luck, data.Pity[pileType] or 0, limit)
		data.Pity[pileType] = newCount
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

local function giveCash(player: Player, amount: number, sku: string)
	local data = DataService:Get(player)
	if not data or amount <= 0 then
		return
	end
	data.Cash += amount
	Analytics.earned(player, amount, data.Cash, "Gameplay", sku)
	PlayerStateService:Refresh(player)
end

-- One dig's normal find: into the bag, shown, counted for quests, announced if legendary.
-- The second item of a double dig (`bonus`) is paid at the scrap shop's price if the bag is full.
local function findNormal(
	player: Player,
	pileType: string,
	at: Vector3,
	extra: { Multipliers.Source },
	bonus: boolean,
	night: boolean?,
	forced: string?
)
	local foundId, safeContentId = rollFind(player, pileType, extra, bonus, night == true, forced)
	local grantId = safeContentId or foundId
	if safeContentId then
		CargoService:MarkFound(player, foundId) -- the safe itself never enters the cargo
	end
	if bonus and CargoService:BagFreeSpace(player) <= 0 then
		CargoService:MarkFound(player, grantId)
		local price = CargoService:PriceAt(DigFun.DOUBLE_BUYER)(grantId) or Items.byId[grantId].value
		local cash = math.floor(price * BonusService:Compute(player, "cash"))
		giveCash(player, cash, "doubleDig")
		Net.DigBonus:FireClient(player, "double", grantId, cash, at)
	else
		CargoService:AddToBag(player, grantId)
		Net.LootFound:FireClient(player, foundId, safeContentId, at)
		if bonus then
			Net.DigBonus:FireClient(player, "double", grantId, 0, at)
		end
	end

	local granted = Items.byId[grantId]
	local rank = Items.RARITY_ORDER[granted.rarity]
	PlayerEvents.fire("find", player, grantId) -- villager requests and the story (not steals)
	-- Lifetime counters for achievements (AchievementService).
	if safeContentId then
		PlayerEvents.fire("stat", player, "safes", 1)
	end
	if pileType == "truck" then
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
	if granted.rarity == "Legendary" or Items.byId[foundId].rarity == "Legendary" then
		PlayerEvents.fire("legendary", player, foundId) -- DeedService
	end
	if granted.rarity == "Legendary" then
		Net.Notify:FireAllClients(string.format("📢 %s เจอ %s!", player.DisplayName, granted.name), "Legendary")
	end
end

-- Friendship perks (R3 S3): ป้าศรี lengthens the combo window, ตาเปี๊ยก adds double-dig chance,
-- น้องบอล at level 5 adds luck on lucky piles.
local function friendLevel(player: Player, villagerId: string): number
	local data = DataService:Get(player)
	return VillagerLogic.levelIn(data and data.Villagers :: any, villagerId, Villagers.LEVEL_POINTS)
end

local function comboWindow(player: Player): number
	return DigFun.COMBO_WINDOW + VillagerLogic.perk(Villagers, "auntSri", friendLevel(player, "auntSri"))
end

-- Studio only: Workspace attribute "DebugNightItemChance" (0..1) overrides the night item chance.
local function nightItemChance(): number
	local debug = if RunService:IsStudio() then Workspace:GetAttribute("DebugNightItemChance") else nil
	return if type(debug) == "number" then debug else DayNightConfig.NIGHT_ITEM_CHANCE
end

local function onDig(player: Player, pile: Pile)
	local data = DataService:Get(player)
	if not data or piles[pile.part] ~= pile then
		return
	end

	-- Cooldown: the prompt's hold time is only enforced on the client, so enforce it here.
	local now = os.clock()
	local digTime = DigLogic.digTime(Upgrades.tool(data.Tool).digTime, BonusService:Compute(player, "digSpeed"))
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

	-- Combo: after every COMBO_EVERY-th dig in a row, the next one is a big roll.
	local combo = combos[player] or { count = 0, last = nil }
	combos[player] = combo
	local isBig
	local window = comboWindow(player)
	combo.count, isBig = DigLogic.comboStep(combo.count, combo.last, now, window, DigFun.COMBO_EVERY)
	combo.last = now
	player:SetAttribute("Combo", combo.count)
	player:SetAttribute("ComboUntil", Workspace:GetServerTimeNow() + window)
	local extra: { Multipliers.Source } = {}
	if isBig then
		table.insert(extra, { id = "combo:big", stat = "luck", kind = "mult", value = DigFun.COMBO_LUCK })
		Net.DigBonus:FireClient(player, "big", combo.count - 1, pile.part.Position)
	end
	if pile.luckyToken then
		local value = DigFun.LUCKY_LUCK + VillagerLogic.luckyBonus(Villagers, friendLevel(player, "nongBall"))
		table.insert(extra, { id = "luckyPile", stat = "luck", kind = "mult", value = value })
	end
	local firstDig = data.TotalDigs == 0
	-- Villager requests and the story count digs (VillagerService).
	PlayerEvents.fire("dig", player, {
		pileType = pile.pileType,
		lucky = pile.luckyToken ~= nil,
		combo = combo.count,
		zone = (ZoneService:ZoneAt(pile.part.Position) or { id = "community" }).id,
		night = Clock.isNight(),
	})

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
		-- Night (R3): a pile (not the garbage truck's or a hidden stash) may give a night item instead.
		local isNight = Clock.isNight()
		local nightItem = isNight
			and not firstDig
			and not LootTables.NO_NIGHT_ITEMS[pile.pileType]
			and DigLogic.roll(rand, nightItemChance())
		if isNight then
			PlayerEvents.fire("stat", player, "nightDigs", 1)
		end
		local forced = findOverride
			and findOverride(player, (ZoneService:ZoneAt(pile.part.Position) or { id = "community" }).id, isNight)
		findNormal(player, pile.pileType, pile.part.Position, extra, false, nightItem and not forced, forced)
		local doubleChance = DigFun.DOUBLE_CHANCE
			+ VillagerLogic.perk(Villagers, "taPiak", friendLevel(player, "taPiak"))
		if not firstDig and DigLogic.roll(rand, doubleChance) then
			task.delay(0.7, function()
				if player.Parent == Players and DataService:Get(player) then
					findNormal(player, pile.pileType, pile.part.Position, extra, true)
				end
			end)
		end
	end

	-- A small surprise now and then: a stray cat with a coin, a crumpled note, or pigeons.
	if not firstDig and DigLogic.roll(rand, DigFun.SURPRISE_CHANCE) then
		local surprise = WeightedTable.pick(DigFun.surprises :: any, rand)
		local base = 0
		if surprise.id == "cat" then
			base = DigFun.CAT_PILE_MULT
				* DigLogic.averageValue(LootTables.piles[pile.pileType].entries, function(id)
					return Items.byId[id].value
				end)
		elseif surprise.id == "banknote" then
			base = DigFun.BANKNOTE_CASH
		end
		local cash = math.floor(base * BonusService:Compute(player, "cash"))
		giveCash(player, cash, "surprise")
		Net.DigBonus:FireClient(player, "surprise", surprise.id, cash, pile.part.Position)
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
		combos[player] = nil
	end)

	-- Loading the bag soon after a dig keeps the combo going.
	PlayerEvents.on("load", function(player)
		local combo = combos[player]
		if not combo then
			return
		end
		local window = comboWindow(player)
		local kept = DigLogic.keepAlive(combo.last, os.clock(), window)
		if kept ~= combo.last then
			combo.last = kept
			player:SetAttribute("ComboUntil", Workspace:GetServerTimeNow() + window)
		end
	end)

	-- Lucky piles: one normal pile per zone glows gold for a while.
	task.spawn(function()
		local interval = if RunService:IsStudio() then DigFun.LUCKY_INTERVAL_STUDIO else DigFun.LUCKY_INTERVAL
		while true do
			task.wait(interval)
			local groups: { [string]: { Pile } } = {}
			for _, pile in piles do
				if not pile.isEvent and not pile.depleted and pile.charges > 0 then
					local zone = ZoneService:ZoneAt(pile.part.Position)
					local key = if zone then zone.id else "none"
					groups[key] = groups[key] or {}
					table.insert(groups[key], pile)
				end
			end
			luckyToken += 1
			local token = luckyToken
			for _, pile in DigLogic.pickPerGroup(groups, rand) do
				setLucky(pile, token)
				task.delay(DigFun.LUCKY_SECONDS, function()
					if pile.luckyToken == token then
						setLucky(pile, nil)
					end
				end)
			end
		end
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
end

-- Server events (ServerEventService picks which one runs).
function ScrapService:SetFindOverride(override: (Player, string, boolean) -> string?)
	findOverride = override
end

-- A dig at a story pile (StoryService checks the step and the distance): one normal find from
-- `pileType`'s table at `at`, with the same dig-time cooldown and bag check as a real pile.
-- Returns true if the dig happened.
function ScrapService:DigStory(player: Player, pileType: string, at: Vector3): boolean
	local data = DataService:Get(player)
	if not data or not LootTables.piles[pileType] then
		return false
	end
	local now = os.clock()
	local digTime = DigLogic.digTime(Upgrades.tool(data.Tool).digTime, BonusService:Compute(player, "digSpeed"))
	if now - (lastDig[player] or 0) < digTime * COOLDOWN_FACTOR then
		return false
	end
	if CargoService:BagFreeSpace(player) <= 0 then
		Net.Notify:FireClient(
			player,
			"กระสอบเต็มแล้ว! เอาไปเทขึ้นรถ หรือไปขายที่ร้าน"
		)
		return false
	end
	lastDig[player] = now
	DailyService:Progress(player, "dig", 1)
	findNormal(player, pileType, at, {}, false)
	return true
end

function ScrapService:SpawnTruckEvent()
	spawnGarbageTruckPile()
end

function ScrapService:EventSpawnPosition(): Vector3
	return eventSpawnPosition()
end

return ScrapService
