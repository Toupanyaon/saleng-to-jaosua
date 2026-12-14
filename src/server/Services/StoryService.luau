--!strict
-- The story (R3 S4): six chapters (Config/Story) that move along as the player digs, sells, hires
-- and talks to villagers. The server decides every step; the client only plays the scenes
-- (CutsceneController) and asks to start them, dig a secret pile or catch ไอ้ตี๋.
-- Rules: docs/GAME_DESIGN.md "รอบ 3" S4.
--
-- Published as the "StoryState" attribute (JSON): chapter, step, progress, ready, chaseAt (server
-- time the chase started), seen (scene ids), stepDay.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChaseRules = require(Shared.Steal.ChaseRules)
local Cosmetics = require(Shared.Config.Cosmetics)
local Empire = require(Shared.Config.Empire)
local Items = require(Shared.Config.Items)
local Story = require(Shared.Config.Story)
local StoryLogic = require(Shared.Story.StoryLogic)
local Tutorial = require(Shared.Config.Tutorial)
local Upgrades = require(Shared.Config.Upgrades)
local NumberFormat = require(Shared.Economy.NumberFormat)

local DataService = require(script.Parent.DataService)
local EmpireService = require(script.Parent.EmpireService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local ScrapService = require(script.Parent.ScrapService)
local VillagerService = require(script.Parent.VillagerService)
local Analytics = require(script.Parent.Parent.Analytics)
local Clock = require(script.Parent.Parent.Clock)
local Net = require(script.Parent.Parent.Net)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

local StoryService = {}

local MARKER_TAG = "StoryMarker"
local ACTION_COOLDOWN = 0.3
local CATCH_WINDOW = 2 -- seconds of the runner's path checked for "was near"
local CATCH_STEP = 0.25
local SCENE_FAILSAFE = Story.MAX_SCENE_SECONDS + 20 -- InCutscene never sticks longer

type Playing = { scene: string, replay: boolean, token: number }

local markers: { [string]: CFrame } = {}
local playing: { [Player]: Playing } = {}
local chaseAt: { [Player]: number } = {} -- server time the chase started
local wasReady: { [Player]: boolean } = {}
local marked: { [Player]: string? } = {}
local lastAction: { [Player]: number } = {}
local tokens = 0

local TOP_LEVEL = #Empire.levels - 1
local CHASE_SPEED = Upgrades.WALK_SPEED * Story.CHASE_SPEED_FACTOR

local function loadMarkers()
	for _, part in CollectionService:GetTagged(MARKER_TAG) do
		local name = part:GetAttribute("Name")
		if part:IsA("BasePart") and type(name) == "string" then
			markers[name] = part.CFrame * CFrame.new(0, -part.Size.Y / 2, 0) -- on the ground
		end
	end
end

-- A marker's place for this player (PlotSign / PlotGate are on the player's own plot).
local function markerFor(player: Player, name: string): CFrame?
	local plot = Story.PLOT_MARKERS[name]
	if plot then
		local origin = EmpireService:PlotOrigin(player)
		return if origin then origin * CFrame.new(plot[1], plot[2], plot[3]) else nil
	end
	return markers[name]
end

local function chasePoints(): { { number } }
	local points = {}
	for _, name in Story.CHASE_ROUTE do
		local at = markers[name]
		if at then
			table.insert(points, { at.Position.X, at.Position.Z })
		end
	end
	return points
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function factsOf(data: DataService.PlayerData): StoryLogic.Facts
	return {
		tutorialDone = data.TutorialStep >= Tutorial.DONE_STEP,
		zones = data.UnlockedZones,
		empireLevel = data.Empire.Level,
		workers = data.House.Workers,
	}
end

-- The step the player is on, if its chapter may be played now.
local function activeStep(data: DataService.PlayerData): (any?, any?)
	local chapter, step = StoryLogic.current(Story.chapters, data.Story :: any)
	if chapter and step and StoryLogic.isReady(chapter, factsOf(data)) then
		return chapter, step
	end
	return nil, nil
end

local function publish(player: Player, data: DataService.PlayerData)
	local s = data.Story
	local chapter = Story.chapters[s.Chapter]
	local seen = {}
	for id in s.SeenScenes do
		if Story.scenes[id] then
			table.insert(seen, id)
		end
	end
	table.sort(seen)
	player:SetAttribute(
		"StoryState",
		HttpService:JSONEncode({
			chapter = s.Chapter,
			step = s.Step,
			progress = s.Progress,
			ready = chapter ~= nil and StoryLogic.isReady(chapter, factsOf(data)),
			chaseAt = chaseAt[player],
			seen = seen,
		})
	)
end

-- The gold "!" over the villager the current step needs.
local function updateMark(player: Player, data: DataService.PlayerData)
	local chapter, step = activeStep(data)
	local want = StoryLogic.markedVillager(chapter, step, data.Story.Step)
	if marked[player] ~= want then
		if marked[player] then
			VillagerService:SetStoryMark(player, marked[player] :: string, false)
		end
		marked[player] = want
		if want then
			VillagerService:SetStoryMark(player, want, true)
		end
	end
end

local update: (Player) -> ()

local function scenePlotMarkers(player: Player): { [string]: { number } }
	local out = {}
	for name in Story.PLOT_MARKERS do
		local at = markerFor(player, name)
		if at then
			local look = at.LookVector
			out[name] = { at.Position.X, at.Position.Y, at.Position.Z, look.X, look.Z }
		end
	end
	return out
end

local function finishScene(player: Player)
	local current = playing[player]
	if not current then
		return
	end
	playing[player] = nil
	player:SetAttribute("InCutscene", nil)
	local data = DataService:Get(player)
	if not data then
		return
	end
	data.Story.SeenScenes[current.scene] = true
	local _, step = activeStep(data)
	if not current.replay and step and step.kind == "scene" and step.scene == current.scene then
		StoryService:Complete(player)
	else
		publish(player, data)
	end
end

local function startScene(player: Player, sceneId: string, replay: boolean)
	local scene = Story.scenes[sceneId]
	if not scene or playing[player] then
		return
	end
	tokens += 1
	local token = tokens
	playing[player] = { scene = sceneId, replay = replay, token = token }
	player:SetAttribute("InCutscene", true) -- StealService: the vehicle can't be robbed meanwhile
	local anchor = markerFor(player, scene.anchor)
	task.spawn(function()
		if anchor then
			pcall(function()
				player:RequestStreamAroundAsync(anchor.Position, 5)
			end)
		end
		if playing[player] and playing[player].token == token then
			Net.StoryScene:FireClient(player, sceneId, HttpService:JSONEncode(scenePlotMarkers(player)))
		end
	end)
	task.delay(SCENE_FAILSAFE, function()
		if playing[player] and playing[player].token == token then
			finishScene(player)
		end
	end)
end

local function giveReward(player: Player, data: DataService.PlayerData, chapter: Story.Chapter)
	local reward = chapter.reward
	local parts = {}
	if reward.cash > 0 then
		data.Cash += reward.cash
		Analytics.earned(player, reward.cash, data.Cash, "Gameplay", "story:" .. chapter.id)
		table.insert(parts, "฿" .. NumberFormat.short(reward.cash))
	end
	for _, id in { reward.title, reward.paint } do
		local cosmetic = Cosmetics.byId[id :: string]
		if cosmetic then
			data.Cosmetics[cosmetic.id] = true
			table.insert(parts, cosmetic.icon .. " " .. cosmetic.name)
		end
	end
	if reward.treasure then
		table.insert(parts, Story.treasure.icon .. " " .. Story.treasure.name)
	end
	Analytics.progress(player, "story", chapter.id, chapter.title)
	PlayerEvents.fire("storyChapter", player, chapter.id) -- achievements (S5)
	PlayerStateService:Refresh(player)
	Net.StoryBanner:FireClient(player, "done", chapter.id, table.concat(parts, " · "))
	-- The last chapter plays before the old ending, which then follows (once).
	if chapter.id == #Story.chapters and not data.Story.SeenScenes.ending then
		task.delay(4, function()
			if player.Parent == Players then
				EmpireService:PlayEnding(player)
			end
		end)
	end
end

-- Finishes the current step: rewards a finished chapter, and plays the next step's scene right
-- away (a chapter's opening scene waits for the player instead).
function StoryService:Complete(player: Player)
	local data = DataService:Get(player)
	local chapter, step = data and activeStep(data :: DataService.PlayerData)
	if not data or not chapter or not step then
		return
	end
	local s = data.Story
	Analytics.funnel(
		player,
		"story",
		StoryLogic.funnelIndex(Story.chapters, s.Chapter, s.Step),
		string.format("%d.%d %s", s.Chapter, s.Step, step.text)
	)
	chaseAt[player] = nil
	local finished = StoryLogic.advance(s :: any, Story.chapters, Clock.today())
	if finished then
		wasReady[player] = false -- the next chapter gets its own banner
		giveReward(player, data, chapter)
	else
		local _, nextStep = activeStep(data)
		if nextStep and nextStep.kind == "scene" then
			startScene(player, nextStep.scene, false)
		elseif nextStep and nextStep.kind == "chase" then
			chaseAt[player] = Workspace:GetServerTimeNow()
		end
	end
	update(player)
end

update = function(player: Player)
	local data = DataService:Get(player)
	if not data then
		return
	end
	local s = data.Story
	local facts = factsOf(data)
	StoryLogic.normalize(s :: any, facts)
	-- Steps met by what the player already has (workers hired, ...).
	local chapter, step = activeStep(data)
	if chapter and step and StoryLogic.passiveDone(step, facts) then
		StoryService:Complete(player) -- calls update again
		return
	end
	if step and StoryLogic.checkDay(step, s :: any, Clock.today()) then
		Net.Notify:FireClient(player, "⏰ หมดเวลา ลองใหม่!")
	end
	-- A chapter that just became playable gets its banner.
	local ready = chapter ~= nil
	if ready and not wasReady[player] and s.Step == 1 and s.Progress == 0 then
		local first = (chapter :: any).steps[1]
		if not (first.kind == "scene" and s.SeenScenes[first.scene]) then
			Net.StoryBanner:FireClient(player, "start", s.Chapter)
		end
	end
	wasReady[player] = ready
	updateMark(player, data)
	publish(player, data)
end

-- Counts one event toward the current step.
local function onEvent(player: Player, event: StoryLogic.Event)
	local data = DataService:Get(player)
	local _, step = data and activeStep(data :: DataService.PlayerData)
	if not data or not step then
		return
	end
	local s = data.Story
	if event.kind == "sell" then
		StoryLogic.checkDay(step, s :: any, Clock.today())
	end
	local before = s.Progress
	local progress, done = StoryLogic.onEvent(step, s.Progress, event, Items.RARITY_ORDER)
	s.Progress = progress
	if done then
		StoryService:Complete(player)
	elseif progress ~= before then
		publish(player, data)
	end
end

-- Talking to a villager the story needs: the opening scene, a talk step, or a delivery.
local function onTalk(player: Player, villagerId: string): boolean
	local data = DataService:Get(player)
	local chapter, step = data and activeStep(data :: DataService.PlayerData)
	if not data or not chapter or not step or playing[player] then
		return false
	end
	if StoryLogic.isOpeningScene(step, data.Story.Step) and chapter.villager == villagerId then
		startScene(player, step.scene, false)
		return true
	elseif step.kind == "talk" and step.villager == villagerId then
		StoryService:Complete(player)
		return true
	elseif step.kind == "deliver" and step.villager == villagerId then
		local item = Items.byId[step.item]
		local need = StoryLogic.target(step) - data.Story.Progress
		local have = VillagerService:Deliverable(player, step.item)
		VillagerService:SendDialog(player, villagerId, {
			"📜 " .. step.text,
			string.format("มี%sอยู่ %d ชิ้น (ต้องการ %d)", item.name, have, need),
		}, {
			{
				key = "story:deliver",
				text = string.format("ส่ง%s", item.name),
				kind = if have > 0 then "success" else "disabled",
			},
			{ key = "close", text = "ไว้ก่อน", kind = "red" },
		})
		return true
	end
	return false
end

local function onVillagerAction(player: Player, villagerId: string, key: string): boolean
	if key ~= "story:deliver" then
		return false
	end
	local data = DataService:Get(player)
	local _, step = data and activeStep(data :: DataService.PlayerData)
	if not data or not step or step.kind ~= "deliver" or step.villager ~= villagerId then
		return true
	end
	local s = data.Story
	local taken = VillagerService:TakeItems(player, step.item, StoryLogic.target(step) - s.Progress)
	if taken <= 0 then
		Net.Notify:FireClient(
			player,
			string.format(
				"ไม่มี%sในกระสอบ (หรือรถอยู่ไกลเกินไป)",
				Items.byId[step.item].name
			)
		)
		return true
	end
	s.Progress += taken
	if s.Progress >= StoryLogic.target(step) then
		StoryService:Complete(player)
	else
		publish(player, data)
	end
	return true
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
	if not data then
		return
	end
	local s = data.Story
	local _, step = activeStep(data)

	if action == "sceneDone" then
		finishScene(player)
	elseif action == "play" then
		if step and step.kind == "scene" then
			startScene(player, step.scene, false)
		end
	elseif action == "replay" then
		if type(arg) == "string" and Story.scenes[arg] and s.SeenScenes[arg] then
			startScene(player, arg, true)
		end
	elseif action == "storyDig" then
		if not step or step.kind ~= "storyPile" then
			return
		end
		local at = markerFor(player, step.marker)
		local root = rootOf(player)
		if not at or not root or (root.Position - at.Position).Magnitude > Story.STORY_PILE_RANGE then
			return
		end
		if not ScrapService:DigStory(player, step.pileType, at.Position) then
			return
		end
		local progress, done = StoryLogic.onEvent(step, s.Progress, { kind = "storyDig" })
		s.Progress = progress
		if done then
			if step.finalNote then
				Net.Notify:FireClient(player, step.finalNote, "Legendary")
			end
			StoryService:Complete(player)
		else
			publish(player, data)
		end
	elseif action == "chaseStart" then
		if not step or step.kind ~= "chase" then
			return
		end
		local started = chaseAt[player]
		if started and Workspace:GetServerTimeNow() - started <= Story.CHASE_SECONDS then
			return -- already running
		end
		local stall = markers[Story.CHASE_ROUTE[1]]
		local root = rootOf(player)
		if not stall or not root or (root.Position - stall.Position).Magnitude > Story.CHASE_RETRY_RANGE then
			return
		end
		chaseAt[player] = Workspace:GetServerTimeNow()
		publish(player, data)
	elseif action == "catch" then
		local started = chaseAt[player]
		local root = rootOf(player)
		if not step or step.kind ~= "chase" or not started or not root then
			return
		end
		local elapsed = Workspace:GetServerTimeNow() - started
		if elapsed > Story.CHASE_SECONDS + 1 then
			Net.Notify:FireClient(
				player,
				"ไม่ทันแล้ว! ไอ้ตี๋กลับไปที่แผงเจ๊หมวย ลองใหม่"
			)
			return
		end
		local t = elapsed + Story.CHASE_HEAD_START / CHASE_SPEED
		local near = StoryLogic.wasNear(
			chasePoints(),
			CHASE_SPEED,
			t,
			CATCH_WINDOW,
			CATCH_STEP,
			root.Position.X,
			root.Position.Z,
			ChaseRules.RANGE + 2
		)
		if near then
			StoryService:Complete(player)
		else
			Net.Notify:FireClient(player, "อยู่ไกลเกินไป")
		end
	end
end

-- For StudioDebugService: jump to any chapter and step.
function StoryService:DebugJump(player: Player, chapter: number, step: number)
	local data = DataService:Get(player)
	if not data then
		return
	end
	local s = data.Story
	s.Chapter = chapter
	s.Step = step
	s.Progress = 0
	s.StepDay = Clock.today()
	chaseAt[player] = nil
	wasReady[player] = nil
	local _, current = activeStep(data)
	if current and current.kind == "chase" then
		chaseAt[player] = Workspace:GetServerTimeNow()
	end
	update(player)
end

function StoryService:Start()
	loadMarkers()
	CollectionService:GetInstanceAddedSignal(MARKER_TAG):Connect(loadMarkers)
	Net.StoryAction.OnServerEvent:Connect(onAction)
	VillagerService:AddTalkHook(onTalk)
	VillagerService:AddActionHook(onVillagerAction)
	EmpireService:SetEndingHook(function(player: Player): boolean
		local data = DataService:Get(player)
		if data and StoryLogic.defersEnding(data.Story :: any) then
			update(player)
			return true
		end
		return false
	end)
	-- The neon sign's guarantee (chapter 2).
	ScrapService:SetFindOverride(function(player: Player, zone: string, night: boolean): string?
		local data = DataService:Get(player)
		local _, step = data and activeStep(data :: DataService.PlayerData)
		if not data or not step then
			return nil
		end
		local item, progress = StoryLogic.pityRoll(step, data.Story.Progress, zone, night)
		data.Story.Progress = progress
		return item
	end)

	PlayerEvents.on("dig", function(player: Player, info: any)
		onEvent(player, { kind = "dig", zone = info.zone, night = info.night })
	end)
	PlayerEvents.on("find", function(player: Player, itemId: any)
		local item = Items.byId[itemId]
		if item then
			onEvent(player, {
				kind = "find",
				itemId = itemId,
				rank = Items.RARITY_ORDER[item.rarity],
				night = Clock.isNight(),
			})
		end
	end)
	PlayerEvents.on("sell", function(player: Player, buyerId: any, _earned: any, sold: any)
		onEvent(player, { kind = "sell", buyerId = buyerId, sold = sold })
	end)
	PlayerEvents.on("workerItems", function(player: Player, count: any)
		onEvent(player, { kind = "workerItems", count = count })
	end)
	PlayerEvents.on("zone", update)
	PlayerStateService:OnRefresh(function(player: Player)
		update(player)
	end)
	DataService:OnLoaded(function(player: Player, data: DataService.PlayerData)
		StoryLogic.markOldEnding(data.Story :: any, data.Empire.Level, TOP_LEVEL)
		update(player)
	end)
	-- A day can end while a timed step runs.
	task.spawn(function()
		while true do
			task.wait(30)
			for _, player in Players:GetPlayers() do
				local data = DataService:Get(player)
				local _, step = data and activeStep(data :: DataService.PlayerData)
				if step and step.kind == "deliverByVehicle" then
					update(player)
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		playing[player] = nil
		chaseAt[player] = nil
		wasReady[player] = nil
		marked[player] = nil
		lastAction[player] = nil
	end)
end

return StoryService
