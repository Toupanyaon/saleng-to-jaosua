--!strict
-- Villagers on this screen (R3 S3, docs/plan/r3-claude-code-prompt.md 5.1). Looks only: requests,
-- rewards and friendship are decided by VillagerService.
--
--   * Each villager walks a loop of VillagerPath parts at a position worked out from the server
--     clock (Shared/Villagers/VillagerLogic.position), so everyone sees them in the same place.
--   * Near you (FACE_DISTANCE) or while you talk, a villager stops and faces you, on your screen
--     only. It falls behind the clock (at most MAX_LAG seconds, which the server allows for) and
--     catches up a little faster afterwards.
--   * Over the head: name, and "!" gold = story waiting (S4), "!" blue = a request to take,
--     "✓" green = a request done and ready to hand in.
--   * jeMuay is out only at night; villagers in zones you haven't opened stay hidden.
--   * น้องบอล's friendship pins lucky piles (your zone at levels 1-2, every zone from level 3).

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))
local VillagerLogic = require(Shared:WaitForChild("Villagers"):WaitForChild("VillagerLogic"))
local Villagers = require(Shared:WaitForChild("Config"):WaitForChild("Villagers"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local VillagerTalk = Remotes:WaitForChild("VillagerTalk") :: RemoteEvent
local VillagerAction = Remotes:WaitForChild("VillagerAction") :: RemoteEvent
local VillagerDialog = Remotes:WaitForChild("VillagerDialog") :: RemoteEvent
local VillagerReward = Remotes:WaitForChild("VillagerReward") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local Characters = require(UI:WaitForChild("Characters"))
local DayClock = require(UI:WaitForChild("DayClock"))
local Dialog = require(UI:WaitForChild("Dialog"))
local Sfx = require(UI:WaitForChild("Sfx"))
local Theme = require(UI:WaitForChild("Theme"))

local player = Players.LocalPlayer

local VIEW_DISTANCE = 400 -- farther villagers are not moved this frame
local GOLD = Color3.fromRGB(255, 205, 60)
local BLUE = Color3.fromRGB(90, 180, 255)
local GREEN = Color3.fromRGB(90, 220, 120)
local PIN_NAME = "FriendPin"

type Walker = {
	id: string,
	character: Characters.Character,
	prompt: ProximityPrompt,
	mark: TextLabel,
	shown: number, -- the server time this villager is drawn at (behind the clock while stopped)
	hip: number,
	visible: boolean,
}

local VillagerController = {}

local walkers: { [string]: Walker } = {}
local routes: { [string]: { [string]: { VillagerLogic.Point } } } = {}
local talkingTo: string? = nil
local talkAt: Vector3? = nil

local function decodeState(): any
	local raw = player:GetAttribute("VillagerState")
	if type(raw) ~= "string" then
		return nil
	end
	local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok then value else nil
end

local function stateOf(villagerId: string): any
	local state = decodeState()
	return state and state.villagers and state.villagers[villagerId]
end

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function loadRoutes()
	local byRoute: { [string]: { [string]: { any } } } = {}
	for _, part in CollectionService:GetTagged("VillagerPath") do
		if part:IsA("BasePart") then
			local id, order, route =
				part:GetAttribute("VillagerId"), part:GetAttribute("Order"), part:GetAttribute("Route")
			if type(id) == "string" and type(order) == "number" then
				local name = if type(route) == "string" then route else "main"
				byRoute[id] = byRoute[id] or {}
				byRoute[id][name] = byRoute[id][name] or {}
				local p = part.Position
				table.insert(byRoute[id][name], { order = order, x = p.X, y = p.Y - part.Size.Y / 2, z = p.Z })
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
				table.insert(points, { x = entry.x, y = entry.y, z = entry.z })
			end
			routes[id][name] = points
		end
	end
end

local function routeFor(villagerId: string): { VillagerLogic.Point }?
	local named = routes[villagerId]
	if not named then
		return nil
	end
	local state = stateOf(villagerId)
	if state and state.route == "community" and named.community then
		return named.community
	end
	return named.main
end

-- Model, prompt and head marks for one villager.
local function makeWalker(villager: any): Walker
	local character = Characters.build(villager.id)
	character.model.Name = "Villager_" .. villager.id
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "คุย"
	prompt.ObjectText = villager.name
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Villagers.FACE_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = character.body
	prompt.Triggered:Connect(function()
		VillagerTalk:FireServer(villager.id)
	end)

	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(220, 80)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0)
	tag.MaxDistance = 140
	tag.LightInfluence = 0
	tag.Parent = character.head
	local mark = Theme.label({
		Size = UDim2.new(1, 0, 0, 48),
		Text = "",
		TextSize = 44,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.2,
	}, tag)
	Theme.label({
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.fromOffset(0, 50),
		Text = villager.icon .. " " .. villager.name,
		TextSize = 18,
		TextColor3 = Theme.goldLight,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
	}, tag)

	return {
		id = villager.id,
		character = character,
		prompt = prompt,
		mark = mark,
		shown = Workspace:GetServerTimeNow(),
		hip = Characters.hip(character),
		visible = false,
	}
end

local function refreshMarks()
	local state = decodeState()
	local now = Workspace:GetServerTimeNow()
	for id, walker in walkers do
		local s = state and state.villagers and state.villagers[id]
		local text, color = "", BLUE
		if s then
			if s.story then
				text, color = "!", GOLD
			elseif s.request and s.request.done then
				text, color = "✓", GREEN
			elseif not s.request and s.canOffer and now >= (s.cooldown or 0) then
				text, color = "!", BLUE
			end
		end
		walker.mark.Text = text
		walker.mark.TextColor3 = color
	end
end

local function isOut(villager: any): boolean
	local s = stateOf(villager.id)
	if not s or not s.met then
		return false
	end
	return not villager.nightOnly or DayClock.isNight()
end

-- Every frame: place each villager from the clock, stopping near the local player.
local function step(dt: number)
	local now = Workspace:GetServerTimeNow()
	local root = rootPart()
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for _, villager in Villagers.list do
		local walker = walkers[villager.id]
		local route = routeFor(villager.id)
		if not walker or not route then
			continue
		end
		local out = isOut(villager)
		if out ~= walker.visible then
			walker.visible = out
			walker.character.model.Parent = if out then Workspace else nil
			walker.prompt.Enabled = out
			if out then
				walker.shown = now
			end
		end
		if not out then
			continue
		end

		local p = VillagerLogic.position(route, Villagers.WALK_SPEED, walker.shown)
		local at = Vector3.new(p.x, p.y + walker.hip, p.z)
		local near = root ~= nil
			and (Vector3.new(root.Position.X, at.Y, root.Position.Z) - at).Magnitude <= Villagers.FACE_DISTANCE
		local stopped = near or talkingTo == villager.id
		local lag = now - walker.shown
		-- Standing still lets the clock run on without us, up to MAX_LAG behind.
		if stopped and lag >= Villagers.MAX_LAG then
			walker.shown = now - Villagers.MAX_LAG
		elseif not stopped then
			walker.shown = math.min(now, walker.shown + dt * Villagers.CATCH_UP_SPEED)
		end
		if (at - eye).Magnitude > VIEW_DISTANCE then
			continue
		end

		local pos, fx, fz = VillagerLogic.position(route, Villagers.WALK_SPEED, walker.shown)
		local here = Vector3.new(pos.x, pos.y + walker.hip, pos.z)
		local look = Vector3.new(fx, 0, fz)
		local phase = 0
		if stopped and root then
			local toward = Vector3.new(root.Position.X - here.X, 0, root.Position.Z - here.Z)
			if toward.Magnitude > 0.1 then
				look = toward.Unit
			end
		else
			phase = walker.shown * Villagers.WALK_SPEED * 1.1
		end
		if #route == 1 then
			phase = 0
		end
		Characters.place(walker.character, CFrame.lookAt(here, here + look), phase)
	end

	-- Walked away from a dialog: close it.
	if talkingTo and talkAt and root and (root.Position - talkAt).Magnitude > Villagers.TALK_LEAVE_DISTANCE then
		talkingTo = nil
		talkAt = nil
		Dialog.hide()
	end
end

-- Rewards ------------------------------------------------------------------------------------

local function floatText(at: BasePart, text: string, color: Color3)
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(260, 50)
	board.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.Parent = at
	local label = Theme.label({
		Size = UDim2.fromScale(1, 1),
		Text = text,
		TextSize = 30,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.1,
	}, board)
	TweenService:Create(board, TweenInfo.new(1.6), { StudsOffsetWorldSpace = Vector3.new(0, 8, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	task.delay(1.7, board.Destroy, board)
end

local function hearts(at: BasePart, amount: number)
	local attachment = Instance.new("Attachment")
	attachment.Position = Vector3.new(0, 1.5, 0)
	attachment.Parent = at
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 120, 160), Color3.fromRGB(255, 210, 90))
	emitter.Size = NumberSequence.new(0.8, 0)
	emitter.Lifetime = NumberRange.new(0.8, 1.4)
	emitter.Speed = NumberRange.new(6, 12)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.LightEmission = 0.6
	emitter.Parent = attachment
	emitter:Emit(amount)
	task.delay(2, attachment.Destroy, attachment)
end

local bannerGui: ScreenGui? = nil
local function banner(title: string, subtitle: string)
	if not bannerGui then
		local gui = Instance.new("ScreenGui")
		gui.Name = "FriendBanner"
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 15
		gui.Parent = player:WaitForChild("PlayerGui")
		bannerGui = gui
	end
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0, 90)
	frame.Size = UDim2.fromOffset(520, 96)
	frame.Parent = bannerGui
	Theme.panel(frame, Theme.redDeep).Thickness = 3
	Theme.label({
		Size = UDim2.new(1, -20, 0, 50),
		Position = UDim2.fromOffset(10, 6),
		Text = title,
		TextSize = 34,
		TextColor3 = Theme.goldLight,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, frame)
	Theme.label({
		Size = UDim2.new(1, -20, 0, 30),
		Position = UDim2.fromOffset(10, 56),
		Text = subtitle,
		TextSize = 20,
		Font = Theme.fontLight,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, frame)
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = frame
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	task.delay(3.6, function()
		TweenService:Create(scale, TweenInfo.new(0.25), { Scale = 0 }):Play()
		task.delay(0.3, frame.Destroy, frame)
	end)
end

local function onReward(villagerId: string, cash: number, before: number, after: number)
	local villager = Villagers.byId[villagerId]
	local walker = walkers[villagerId]
	if not villager then
		return
	end
	local head = if walker then walker.character.head else rootPart()
	if head then
		floatText(head, string.format("+฿%s  💛+1", NumberFormat.short(cash)), Theme.goldLight)
		hearts(head, if after > before then 40 else 16)
	end
	if after > before then
		Sfx.play("friend")
		banner(
			string.format("💛 สนิทกับ%s ขั้น %d!", villager.name, after),
			VillagerLogic.perkText(Villagers, villagerId, after)
		)
	else
		Sfx.play("reward")
	end
end

-- Dialog --------------------------------------------------------------------------------------

local function onDialog(raw: string)
	local ok, dialog = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(dialog) ~= "table" then
		return
	end
	local walker = walkers[dialog.id]
	local root = rootPart()
	talkingTo = dialog.id
	talkAt = if root then root.Position else nil
	Dialog.show({
		name = dialog.name,
		portrait = if walker then walker.character.model else nil,
		text = table.concat(dialog.lines, "\n"),
		options = dialog.options,
	}, function(key)
		if key ~= "close" then
			VillagerAction:FireServer(dialog.id, key)
		end
		talkingTo = nil
		Dialog.hide()
	end)
end

-- Lucky-pile pins (น้องบอล) -----------------------------------------------------------------------

local function zoneAt(position: Vector3): string?
	for _, volume in CollectionService:GetTagged("ZoneVolume") do
		if volume:IsA("BasePart") then
			local p = volume.CFrame:PointToObjectSpace(position)
			local half = volume.Size / 2
			if math.abs(p.X) <= half.X and math.abs(p.Z) <= half.Z then
				local id = volume:GetAttribute("ZoneId")
				return if type(id) == "string" then id else nil
			end
		end
	end
	return nil
end

local function updatePins()
	local s = stateOf("nongBall")
	local scope = VillagerLogic.pinScope(Villagers, if s then s.level else 0)
	local root = rootPart()
	local here = if root then zoneAt(root.Position) else nil
	for _, pile in CollectionService:GetTagged("ScrapPile") do
		if not pile:IsA("BasePart") then
			continue
		end
		local lucky = pile:FindFirstChild("LuckyFx") ~= nil
		local want = lucky and (scope == "all" or (scope == "zone" and here ~= nil and zoneAt(pile.Position) == here))
		local pin = pile:FindFirstChild(PIN_NAME) :: BillboardGui?
		if want and not pin then
			local board = Instance.new("BillboardGui")
			board.Name = PIN_NAME
			board.Size = UDim2.fromOffset(170, 60)
			board.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
			board.AlwaysOnTop = true
			board.LightInfluence = 0
			board.MaxDistance = 2000
			board.Parent = pile
			Theme.label({
				Name = "Text",
				Size = UDim2.fromScale(1, 1),
				Text = "📍 กองนำโชค",
				TextSize = 22,
				TextColor3 = GOLD,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextStrokeTransparency = 0.2,
			}, board)
			pin = board
		elseif not want and pin then
			pin:Destroy()
			pin = nil
		end
		if pin and root then
			local label = pin:FindFirstChild("Text") :: TextLabel?
			if label then
				label.Text = string.format(
					"📍 กองนำโชค\n%d ม.",
					math.floor((pile.Position - root.Position).Magnitude / 3.5)
				)
			end
		end
	end
end

function VillagerController:Start()
	-- The paths are in the never-streamed Core model; wait for them to arrive.
	local tries = 0
	while #CollectionService:GetTagged("VillagerPath") == 0 and tries < 60 do
		tries += 1
		task.wait(1)
	end
	loadRoutes()
	for _, villager in Villagers.list do
		walkers[villager.id] = makeWalker(villager)
	end
	refreshMarks()
	player:GetAttributeChangedSignal("VillagerState"):Connect(refreshMarks)
	VillagerDialog.OnClientEvent:Connect(onDialog)
	VillagerReward.OnClientEvent:Connect(onReward)
	RunService.Heartbeat:Connect(step)
	task.spawn(function()
		while true do
			task.wait(1)
			refreshMarks() -- cooldowns run out without a new state
			updatePins()
		end
	end)
end

return VillagerController
