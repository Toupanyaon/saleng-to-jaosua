--!strict
-- Villagers (round 3, S3; docs/plan/r3-claude-code-prompt.md section 5): five people who walk
-- around the map, give small repeatable requests and become friends over five levels.
--
--   * Walks: closed loops of VillagerPath parts (tools/map/build.luau). Nobody moves a model on
--     the server: every client builds its own villagers and places them from the server clock,
--     and this service works out the same position for its distance check.
--   * Talking: the client's "คุย" prompt sends VillagerTalk; the server checks the villager is out
--     (jeMuay only at night), the zone is open and the player was near the villager recently
--     (the client lets a villager stand still near you), then sends the dialog. Dialog buttons
--     (VillagerAction) only work for a while after that and near where you talked.
--   * Requests: one per villager at a time, picked on the server; counted from PlayerEvents
--     ("dig", "sell", "find"); handed in by talking again. Reward: 1 friendship point and
--     REQUEST_BASE_REWARD x the daily quests' vehicle factor, then a 5-minute cooldown.
--   * Perks are read from the saved points where they apply (BonusService, ScrapService,
--     CargoService); the client gets everything as the VillagerState JSON attribute.
--   * Story (S4) hooks: AddTalkHook (a chapter step may take over a talk) and SetStoryMark (a
--     gold "!" over a villager).

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CargoLogic = require(Shared.Cargo.CargoLogic)
local Daily = require(Shared.Config.Daily)
local Items = require(Shared.Config.Items)
local NumberFormat = require(Shared.Economy.NumberFormat)
local Upgrades = require(Shared.Config.Upgrades)
local VillagerLogic = require(Shared.Villagers.VillagerLogic)
local Villagers = require(Shared.Config.Villagers)

local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local VehicleService = require(script.Parent.VehicleService)
local Analytics = require(script.Parent.Parent.Analytics)
local Clock = require(script.Parent.Parent.Clock)
local Net = require(script.Parent.Parent.Net)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

local PATH_TAG = "VillagerPath"
local TALK_COOLDOWN = 0.5
local ACTION_COOLDOWN = 0.3
local SAMPLE_STEP = 0.5 -- seconds between positions checked for "was near"

type Point = VillagerLogic.Point
type Session = { id: string, at: Vector3, time: number }
type TalkHook = (Player, string) -> boolean
type ActionHook = (Player, string, string) -> boolean

local routes: { [string]: { [string]: { Point } } } = {} -- villager id -> route name -> points
local sessions: { [Player]: Session } = {}
local offers: { [Player]: { [string]: string } } = {} -- villager id -> request id shown
local lastTalk: { [Player]: number } = {}
local lastAction: { [Player]: number } = {}
local storyMarks: { [Player]: { [string]: boolean } } = {}
local talkHooks: { TalkHook } = {}
local actionHooks: { ActionHook } = {}

local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

local VillagerService = {}

-- Paths ------------------------------------------------------------------------------------------

local function loadRoutes()
	local byRoute: { [string]: { [string]: { { order: number, point: Point } } } } = {}
	for _, part in CollectionService:GetTagged(PATH_TAG) do
		if part:IsA("BasePart") then
			local id, order = part:GetAttribute("VillagerId"), part:GetAttribute("Order")
			local route = part:GetAttribute("Route")
			if type(id) == "string" and type(order) == "number" then
				local name = if type(route) == "string" then route else "main"
				byRoute[id] = byRoute[id] or {}
				byRoute[id][name] = byRoute[id][name] or {}
				local p = part.Position
				table.insert(byRoute[id][name], {
					order = order,
					point = { x = p.X, y = p.Y - part.Size.Y / 2, z = p.Z },
				})
			end
		end
	end
	for id, named in byRoute do
		routes[id] = {}
		for name, list in named do
			table.sort(list, function(a, b)
				return a.order < b.order
			end)
			local points = {}
			for _, entry in list do
				table.insert(points, entry.point)
			end
			routes[id][name] = points
		end
	end
	for _, villager in Villagers.list do
		if not routes[villager.id] then
			warn("VillagerService: no VillagerPath parts for " .. villager.id)
		end
	end
end

local function unlockedZones(data: DataService.PlayerData): { [string]: boolean }
	local zones = table.clone(data.UnlockedZones)
	zones.community = true
	return zones
end

-- The walk this player sees: taPiak keeps to the community until the temple district is open.
function VillagerService:RouteFor(player: Player, villagerId: string): { Point }?
	local named = routes[villagerId]
	if not named then
		return nil
	end
	local data = DataService:Get(player)
	if villagerId == "taPiak" and named.community and not (data and data.UnlockedZones.temple) then
		return named.community
	end
	return named.main
end

-- Is the villager out for this player now (zone open; jeMuay only at night)?
local function isOut(player: Player, villagerId: string): boolean
	local villager = Villagers.byId[villagerId]
	local data = DataService:Get(player)
	if not villager or not data then
		return false
	end
	if villager.nightOnly and not Clock.isNight() then
		return false
	end
	return unlockedZones(data)[villager.zone] == true
end

-- State --------------------------------------------------------------------------------------

local function stateOf(data: DataService.PlayerData, villagerId: string): VillagerLogic.State
	local state = data.Villagers[villagerId] :: VillagerLogic.State?
	if not state then
		local fresh = VillagerLogic.newState()
		data.Villagers[villagerId] = fresh :: any
		return fresh
	end
	return state
end

local function tierFactor(data: DataService.PlayerData): number
	return Daily.TIER_FACTOR[Upgrades.vehicle(data.Vehicle).id] or 1
end

local function rewardFor(data: DataService.PlayerData): number
	return VillagerLogic.reward(Villagers.REQUEST_BASE_REWARD, tierFactor(data))
end

-- How many of a delivery's item the player could hand in now (bag, plus a vehicle within range).
local function deliverable(player: Player, data: DataService.PlayerData, itemId: string): number
	local have = CargoLogic.countById(data.Bag)[itemId] or 0
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		root
		and root:IsA("BasePart")
		and VehicleService:DistanceTo(player, root.Position) <= Villagers.DELIVER_VEHICLE_RANGE
	then
		have += CargoLogic.countById(data.Cargo)[itemId] or 0
	end
	return have
end

-- Takes up to `count` of an item from the bag, then from a vehicle within range. Returns how many.
function VillagerService:TakeItems(player: Player, itemId: string, count: number): number
	local data = DataService:Get(player)
	if not data or count <= 0 then
		return 0
	end
	local taken = CargoLogic.takeItems(data.Bag, itemId, count)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		taken < count
		and root
		and root:IsA("BasePart")
		and VehicleService:DistanceTo(player, root.Position) <= Villagers.DELIVER_VEHICLE_RANGE
	then
		taken += CargoLogic.takeItems(data.Cargo, itemId, count - taken)
	end
	if taken > 0 then
		PlayerStateService:Refresh(player)
	end
	return taken
end

-- How many of an item the player could hand in now.
function VillagerService:Deliverable(player: Player, itemId: string): number
	local data = DataService:Get(player)
	return if data then deliverable(player, data, itemId) else 0
end

local function publish(player: Player)
	local data = DataService:Get(player)
	if not data then
		return
	end
	local zones = unlockedZones(data)
	local marks = storyMarks[player] or {}
	local view = {}
	for _, villager in Villagers.list do
		local state = data.Villagers[villager.id] :: VillagerLogic.State?
		local points = if state then state.Points else 0
		local request = state and state.RequestId and Villagers.requestById[state.RequestId]
		local choices = VillagerLogic.choices(Villagers.requests, villager.id, zones, state and state.LastRequestId)
		view[villager.id] = {
			points = points,
			level = VillagerLogic.level(points, Villagers.LEVEL_POINTS),
			nextAt = VillagerLogic.nextLevelPoints(points, Villagers.LEVEL_POINTS),
			cooldown = if state then state.CooldownUntil else 0,
			canOffer = #choices > 0,
			request = if request
				then {
					id = request.id,
					text = request.text,
					kind = request.kind,
					progress = (state :: VillagerLogic.State).RequestProgress,
					target = request.target,
					done = VillagerLogic.isDone(request, (state :: VillagerLogic.State).RequestProgress),
				}
				else nil,
			story = marks[villager.id] == true,
			met = zones[villager.zone] == true,
			route = if villager.id == "taPiak" and not data.UnlockedZones.temple then "community" else "main",
		}
	end
	player:SetAttribute("VillagerState", HttpService:JSONEncode({ villagers = view, reward = rewardFor(data) }))
end

function VillagerService:Publish(player: Player)
	publish(player)
end

-- Story hooks (S4) ----------------------------------------------------------------------------

-- `hook(player, villagerId)` runs first on every valid talk; return true when it handled it.
function VillagerService:AddTalkHook(hook: TalkHook)
	table.insert(talkHooks, hook)
end

-- Shows or hides the gold "!" over a villager for this player.
function VillagerService:SetStoryMark(player: Player, villagerId: string, on: boolean)
	local marks = storyMarks[player] or {}
	storyMarks[player] = marks
	marks[villagerId] = if on then true else nil
	publish(player)
end

-- `hook(player, villagerId, key)` gets dialog buttons first (the story's "story:..." keys) and
-- returns true if it handled the press. Only called inside a valid talk session.
function VillagerService:AddActionHook(hook: ActionHook)
	table.insert(actionHooks, hook)
end

-- Sends a dialog to the client (also used by the story). `options`: { key, text, kind }.
function VillagerService:SendDialog(player: Player, villagerId: string, lines: { string }, options: { any })
	local villager = Villagers.byId[villagerId]
	Net.VillagerDialog:FireClient(
		player,
		HttpService:JSONEncode({
			id = villagerId,
			name = if villager then villager.name else villagerId,
			lines = lines,
			options = options,
		})
	)
end

-- Talking ------------------------------------------------------------------------------------

local function sendRequestDialog(player: Player, villagerId: string)
	local data = DataService:Get(player)
	local villager = Villagers.byId[villagerId]
	if not data or not villager then
		return
	end
	local state = stateOf(data, villagerId)
	local now = os.time()
	local close = { key = "close", text = "ไว้ก่อน", kind = "red" }

	local request = state.RequestId and Villagers.requestById[state.RequestId]
	if request then
		local progress = state.RequestProgress
		if request.kind == "deliver" and request.item then
			local item = Items.byId[request.item]
			local need = request.target - progress
			local have = deliverable(player, data, request.item)
			VillagerService:SendDialog(player, villagerId, {
				request.text,
				string.format(
					"ส่งแล้ว %d/%d · มี%sอยู่ %d ชิ้น",
					progress,
					request.target,
					item.name,
					have
				),
			}, {
				{
					key = "handIn",
					text = string.format("ส่ง%s %d ชิ้น", item.name, math.min(have, need)),
					kind = if have > 0 then "success" else "disabled",
				},
				close,
			})
		elseif VillagerLogic.isDone(request, progress) then
			VillagerService:SendDialog(player, villagerId, { request.text, "✓ ทำเสร็จแล้ว!" }, {
				{
					key = "handIn",
					text = "ส่งงาน รับ ฿" .. NumberFormat.short(rewardFor(data)),
					kind = "success",
				},
				close,
			})
		else
			VillagerService:SendDialog(player, villagerId, {
				request.text,
				string.format(
					"ตอนนี้ได้ %s/%s",
					NumberFormat.short(progress),
					NumberFormat.short(request.target)
				),
			}, { { key = "close", text = "ได้เลย", kind = "gold" } })
		end
		return
	end

	if not VillagerLogic.canOffer(state, now) then
		local minutes = math.ceil((state.CooldownUntil - now) / 60)
		VillagerService:SendDialog(player, villagerId, {
			villager.busy,
			string.format("(มีคำขอใหม่ในอีก %d นาที)", minutes),
		}, { { key = "close", text = "ได้เลย", kind = "gold" } })
		return
	end

	local choices = VillagerLogic.choices(Villagers.requests, villagerId, unlockedZones(data), state.LastRequestId)
	local offer = VillagerLogic.pick(choices, rand)
	local greeting = villager.greeting[rng:NextInteger(1, #villager.greeting)]
	if not offer then
		VillagerService:SendDialog(
			player,
			villagerId,
			{ greeting },
			{ { key = "close", text = "ได้เลย", kind = "gold" } }
		)
		return
	end
	offers[player] = offers[player] or {}
	offers[player][villagerId] = offer.id
	VillagerService:SendDialog(player, villagerId, {
		greeting,
		offer.text,
		string.format(
			"รางวัล: ฿%s + 💛 ความสนิท 1",
			NumberFormat.short(rewardFor(data))
		),
	}, { { key = "accept", text = "รับคำขอ", kind = "success" }, close })
end

local function onTalk(player: Player, villagerId: unknown)
	if type(villagerId) ~= "string" or not Villagers.byId[villagerId] then
		return
	end
	local now = os.clock()
	if now - (lastTalk[player] or 0) < TALK_COOLDOWN then
		return
	end
	lastTalk[player] = now
	if not DataService:Get(player) or not isOut(player, villagerId) then
		return
	end
	local route = VillagerService:RouteFor(player, villagerId)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not route or not root or not root:IsA("BasePart") then
		return
	end
	local p = root.Position
	if
		not VillagerLogic.wasNear(
			route,
			Villagers.WALK_SPEED,
			Workspace:GetServerTimeNow(),
			Villagers.TALK_WINDOW,
			SAMPLE_STEP,
			p.X,
			p.Z,
			Villagers.TALK_DISTANCE
		)
	then
		return
	end
	sessions[player] = { id = villagerId, at = p, time = now }
	for _, hook in talkHooks do
		if hook(player, villagerId) then
			return
		end
	end
	sendRequestDialog(player, villagerId)
end

-- The dialog's buttons work only shortly after a valid talk with this villager, nearby.
function VillagerService:InSession(player: Player, villagerId: string): boolean
	local session = sessions[player]
	if not session or session.id ~= villagerId then
		return false
	end
	if os.clock() - session.time > Villagers.TALK_SESSION_SECONDS then
		return false
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil
		and root:IsA("BasePart")
		and (root.Position - session.at).Magnitude <= Villagers.TALK_LEAVE_DISTANCE
end

-- Requests ------------------------------------------------------------------------------------

local function handIn(player: Player, villagerId: string)
	local data = DataService:Get(player)
	local villager = Villagers.byId[villagerId]
	if not data or not villager then
		return
	end
	local state = stateOf(data, villagerId)
	local request = state.RequestId and Villagers.requestById[state.RequestId]
	if not request then
		return
	end
	if request.kind == "deliver" and request.item then
		local need = request.target - state.RequestProgress
		local taken = CargoLogic.takeItems(data.Bag, request.item, need)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if
			taken < need
			and root
			and root:IsA("BasePart")
			and VehicleService:DistanceTo(player, root.Position) <= Villagers.DELIVER_VEHICLE_RANGE
		then
			taken += CargoLogic.takeItems(data.Cargo, request.item, need - taken)
		end
		if taken == 0 then
			Net.Notify:FireClient(
				player,
				string.format(
					"ไม่มี%sในกระสอบ (หรือรถอยู่ไกลเกินไป)",
					Items.byId[request.item].name
				)
			)
			return
		end
		state.RequestProgress += taken
		PlayerStateService:Refresh(player)
		if not VillagerLogic.isDone(request, state.RequestProgress) then
			Net.Notify:FireClient(
				player,
				string.format(
					"ส่ง%s %d ชิ้น (%d/%d)",
					Items.byId[request.item].name,
					taken,
					state.RequestProgress,
					request.target
				)
			)
			publish(player)
			sendRequestDialog(player, villagerId)
			return
		end
	end
	if not VillagerLogic.isDone(request, state.RequestProgress) then
		return
	end

	local reward = rewardFor(data)
	local levelBefore, levelAfter =
		VillagerLogic.complete(state, os.time(), Villagers.REQUEST_COOLDOWN, Villagers.LEVEL_POINTS)
	data.Cash += reward
	Analytics.earned(player, reward, data.Cash, "Gameplay", "villagerRequest")
	Analytics.custom(player, "villagerRequest:" .. villagerId)
	if levelAfter > levelBefore then
		Analytics.progress(player, "friend:" .. villagerId, levelAfter, villager.name)
	end
	PlayerEvents.fire("stat", player, "villagerRequests", 1)
	PlayerEvents.fire("friendLevel", player, villagerId, levelAfter)
	PlayerStateService:Refresh(player)
	publish(player)
	Net.VillagerReward:FireClient(player, villagerId, reward, levelBefore, levelAfter)
end

local function onAction(player: Player, villagerId: unknown, key: unknown)
	if type(villagerId) ~= "string" or type(key) ~= "string" or not Villagers.byId[villagerId] then
		return
	end
	local now = os.clock()
	if now - (lastAction[player] or 0) < ACTION_COOLDOWN then
		return
	end
	lastAction[player] = now
	local data = DataService:Get(player)
	if not data then
		return
	end
	local state = stateOf(data, villagerId)

	if key == "cancel" then
		-- From the quest window: no need to stand next to the villager.
		if state.RequestId then
			VillagerLogic.cancel(state, os.time(), Villagers.REQUEST_COOLDOWN)
			publish(player)
			Net.Notify:FireClient(player, "ยกเลิกคำขอแล้ว")
		end
		return
	end
	if not VillagerService:InSession(player, villagerId) or not isOut(player, villagerId) then
		return
	end
	for _, hook in actionHooks do
		if hook(player, villagerId, key) then
			return
		end
	end
	if key == "accept" then
		local offered = offers[player] and offers[player][villagerId]
		local request = offered and Villagers.requestById[offered]
		if not request or not VillagerLogic.canOffer(state, os.time()) then
			return
		end
		-- Still one the player can do (zones), and still not the last one.
		local ok = false
		for _, choice in VillagerLogic.choices(Villagers.requests, villagerId, unlockedZones(data), state.LastRequestId) do
			ok = ok or choice.id == request.id
		end
		if not ok then
			return
		end
		offers[player][villagerId] = nil
		state.RequestId = request.id
		state.RequestProgress = 0
		publish(player)
		Net.Notify:FireClient(player, "📜 รับคำขอแล้ว: " .. request.text, "Uncommon")
	elseif key == "handIn" then
		handIn(player, villagerId)
	end
end

-- Counting progress ---------------------------------------------------------------------------

local function count(player: Player, event: VillagerLogic.Event)
	local data = DataService:Get(player)
	if not data then
		return
	end
	local changed = false
	for villagerId, raw in data.Villagers do
		local state = raw :: VillagerLogic.State
		local request = state.RequestId and Villagers.requestById[state.RequestId]
		if request and request.kind ~= "deliver" and not VillagerLogic.isDone(request, state.RequestProgress) then
			local after = VillagerLogic.progress(request, state.RequestProgress, event)
			if after ~= state.RequestProgress then
				state.RequestProgress = after
				changed = true
				if VillagerLogic.isDone(request, after) then
					Net.Notify:FireClient(
						player,
						string.format(
							"✓ คำขอของ%sเสร็จแล้ว! กลับไปส่งงานได้เลย",
							Villagers.byId[villagerId].name
						),
						"Rare"
					)
				end
			end
		end
	end
	if changed then
		publish(player)
	end
end

function VillagerService:Start()
	loadRoutes()
	Net.VillagerTalk.OnServerEvent:Connect(onTalk)
	Net.VillagerAction.OnServerEvent:Connect(onAction)

	PlayerEvents.on("dig", function(player: Player, info: any)
		count(player, {
			kind = "dig",
			pileType = info.pileType,
			lucky = info.lucky,
			combo = info.combo,
		})
	end)
	PlayerEvents.on("sell", function(player: Player, buyerId: any, earned: any)
		if type(buyerId) == "string" and type(earned) == "number" then
			count(player, { kind = "sell", buyer = buyerId, amount = earned, night = Clock.isNight() })
		end
	end)
	PlayerEvents.on("find", function(player: Player, itemId: any)
		local item = type(itemId) == "string" and Items.byId[itemId]
		if item then
			count(player, { kind = "find", rare = Items.RARITY_ORDER[item.rarity] >= Items.RARITY_ORDER.Rare })
		end
	end)
	PlayerEvents.on("zone", publish)

	DataService:OnLoaded(publish)
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
		offers[player] = nil
		lastTalk[player] = nil
		lastAction[player] = nil
		storyMarks[player] = nil
	end)
end

return VillagerService
