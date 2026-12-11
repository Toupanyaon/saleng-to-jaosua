--!strict
-- The empire on the client: the window opened at the plot's board (level, workers, storage,
-- recycling machine), the welcome-back window, the construction and ending moments, and walking
-- the workers around. Display only: every button sends a request the server re-checks.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Empire = require(Config:WaitForChild("Empire"))
local EmpireLogic = require(Shared:WaitForChild("Empire"):WaitForChild("EmpireLogic"))
local Items = require(Config:WaitForChild("Items"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))
local Recipes = require(Config:WaitForChild("Recipes"))
local Upgrades = require(Config:WaitForChild("Upgrades"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local OpenEmpire = Remotes:WaitForChild("OpenEmpire") :: RemoteEvent
local EmpireAction = Remotes:WaitForChild("EmpireAction") :: RemoteEvent
local EmpireOffline = Remotes:WaitForChild("EmpireOffline") :: RemoteEvent
local EmpireBuilt = Remotes:WaitForChild("EmpireBuilt") :: RemoteEvent
local EmpireEnding = Remotes:WaitForChild("EmpireEnding") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local ItemTile = require(UI:WaitForChild("ItemTile"))
local Sfx = require(UI:WaitForChild("Sfx"))
local Theme = require(UI:WaitForChild("Theme"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

local WORKER_TAG = "EmpireWorker"
local WORKER_VIEW_DISTANCE = 200
-- Sounds that ship with every Roblox client.
local HAMMER_SOUND = "rbxasset://sounds/action_jump_land.mp3"
local FINISH_SOUND = "rbxasset://sounds/impact_explosion_03.mp3"

type MachineView = { recipe: string, endsAt: number, loop: boolean }
type State = {
	level: number,
	workers: number,
	storage: { [string]: number },
	stored: number,
	recipe: string?,
	machine: MachineView?,
}

local EmpireController = {}

local gui: ScreenGui
local window: Window.Window
local status: ScrollingFrame
local storageGrid: ScrollingFrame
local recipeList: ScrollingFrame
local tabs: Frame
local storageTab: TextButton
local machineTab: TextButton
local machineLabel: TextLabel? = nil
local showMachine = false
local offlineWindow: Window.Window
local offlineText: TextLabel
local workers: { [Model]: boolean } = {}

local function state(): State?
	local raw = player:GetAttribute("EmpireState")
	if type(raw) ~= "string" then
		return nil
	end
	local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok then value else nil
end

local function tierOf(vehicleId: string): number?
	for i, vehicle in Upgrades.vehicles do
		if vehicle.id == vehicleId then
			return i
		end
	end
	return nil
end

local function attr(name: string, default: any): any
	local value = player:GetAttribute(name)
	return if value == nil then default else value
end

-- A button at the bottom of a side panel.
local function panelButton(text: string, kind: Theme.ButtonKind, onClick: (() -> ())?): TextButton
	local order = #status:GetChildren()
	local button = Theme.button(text, kind, status)
	button.Size = UDim2.new(1, -8, 0, 42)
	button.LayoutOrder = order
	if onClick then
		button.Activated:Connect(onClick)
	end
	return button
end

local function left(text: string, color: Color3?)
	Window.line(status, text, { color = color, size = 17, bold = false, align = Enum.TextXAlignment.Left })
end

local function renderStatus(s: State)
	Window.clearContent(status)
	local level = Empire.level(s.level)
	local cash = attr("Cash", 0)
	Window.line(status, level.name, { color = Theme.gold, size = 24 })
	left(string.format("ระดับ %d จาก %d", s.level, #Empire.levels - 1), Theme.muted)

	if level.maxWorkers > 0 then
		left(string.format("👷 ลูกน้อง %d/%d", s.workers, level.maxWorkers))
		local full = s.stored >= level.storage
		left(
			string.format("📦 โกดัง %s/%s", NumberFormat.short(s.stored), NumberFormat.short(level.storage)),
			if full then Theme.danger else nil
		)
		if s.workers < level.maxWorkers then
			local price = Empire.workerPrice(s.workers + 1)
			panelButton(
				"จ้างลูกน้อง ฿" .. NumberFormat.short(price),
				if cash >= price then "success" else "disabled",
				function()
					EmpireAction:FireServer("hire")
				end
			)
		end
		panelButton(
			"ขายที่ลาน (ครึ่งราคา)",
			if s.stored > 0 then "gold" else "disabled",
			function()
				EmpireAction:FireServer("sellYard")
			end
		)
	end

	local nextLevel = Empire.levels[s.level + 2]
	if not nextLevel then
		Window.line(
			status,
			"👑 คุณคือเจ้าสัวตัวจริง!",
			{ color = Theme.goldLight, size = 20 }
		)
		return
	end
	Window.line(status, "ขั้นต่อไป: " .. nextLevel.name, { color = Theme.goldLight, size = 18 })
	if nextLevel.requiresVehicle then
		local have = (tierOf(attr("VehicleId", "saleng")) or 0) >= (tierOf(nextLevel.requiresVehicle) or math.huge)
		left(
			(if have then "✅ " else "❌ ") .. "มี" .. Upgrades.vehicle(nextLevel.requiresVehicle).name,
			if have then nil else Theme.danger
		)
	end
	left("👷 ลูกน้องสูงสุด " .. nextLevel.maxWorkers .. " คน")
	left("📦 โกดัง " .. NumberFormat.short(nextLevel.storage) .. " ชิ้น")
	if nextLevel.factory and not level.factory then
		left("🏭 เครื่องแปรรูป")
	elseif nextLevel.machineSpeed > level.machineSpeed then
		left(string.format("🏭 เครื่องเร็ว x%d", nextLevel.machineSpeed))
	end
	local blocker = EmpireLogic.upgradeBlocker(nextLevel, attr("VehicleId", "saleng"), cash, tierOf)
	panelButton(
		"สร้าง ฿" .. NumberFormat.short(nextLevel.cost),
		if blocker then "disabled" else "success",
		function()
			EmpireAction:FireServer("upgrade")
		end
	)
end

local function renderStorage(s: State)
	Window.clearTiles(storageGrid)
	for i, itemId in ItemTile.sortedIds(s.storage) do
		ItemTile.create(Items.byId[itemId], { count = s.storage[itemId], order = i }, storageGrid)
	end
end

local function machineText(machine: MachineView): string
	local seconds = math.max(math.ceil(machine.endsAt - Workspace:GetServerTimeNow()), 0)
	return string.format(
		"⚙️ กำลังทำ %s อีก %d วิ%s",
		Items.byId[machine.recipe].name,
		seconds,
		if machine.loop then " (ต่อเนื่อง)" else ""
	)
end

local function renderMachine(s: State)
	Window.clearContent(recipeList)
	machineLabel = nil
	local machine = s.machine
	if machine then
		machineLabel = Window.line(recipeList, machineText(machine), { color = Theme.goldLight, size = 18 })
		local stop = Theme.button("หยุดเครื่อง", "red", recipeList)
		stop.Size = UDim2.new(0.6, 0, 0, 38)
		stop.LayoutOrder = 2
		stop.Activated:Connect(function()
			EmpireAction:FireServer("stopCraft")
		end)
	else
		Window.line(
			recipeList,
			"เลือกของที่จะแปรรูป (ใช้วัตถุดิบในโกดัง)",
			{ color = Theme.muted, size = 16 }
		)
	end
	local speed = Empire.level(s.level).machineSpeed
	for i, recipeId in Recipes.order do
		local recipe = Recipes.byId[recipeId]
		local item = Items.byId[recipeId]
		local can = EmpireLogic.canCraft(s.storage, recipe) and machine == nil

		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 84)
		row.LayoutOrder = 10 + i
		row.Parent = recipeList
		Theme.panel(row, Theme.redDeep)
		ItemTile.icon(item, row, UDim2.fromOffset(44, 44), UDim2.fromOffset(6, 20))
		Theme.label({
			Size = UDim2.new(1, -164, 0, 24),
			Position = UDim2.fromOffset(56, 6),
			Text = string.format("%s ฿%s", item.name, NumberFormat.short(item.value)),
			TextColor3 = Theme.goldLight,
		}, row)
		local needs = {}
		for _, input in recipe.inputs do
			table.insert(
				needs,
				string.format("%s %d/%d", Items.byId[input.id].name, s.storage[input.id] or 0, input.count)
			)
		end
		Theme.label({
			Size = UDim2.new(1, -164, 0, 40),
			Position = UDim2.fromOffset(56, 34),
			Text = table.concat(needs, "\n") .. string.format("\n%d วิ", math.ceil(recipe.seconds / speed)),
			TextColor3 = if EmpireLogic.canCraft(s.storage, recipe) then Theme.white else Theme.danger,
			Font = Theme.fontLight,
		}, row)
		for j, spec in { { "ทำ 1 ชิ้น", "craft" }, { "ทำต่อเนื่อง", "craftLoop" } } do
			local button = Theme.button(spec[1], if can then "success" else "disabled", row)
			button.Size = UDim2.fromOffset(98, 34)
			button.Position = UDim2.new(1, -104, 0, 6 + (j - 1) * 38)
			button.Activated:Connect(function()
				EmpireAction:FireServer(spec[2], recipeId)
			end)
		end
	end
end

local function render()
	local s = state()
	if not s or not window.frame.Visible then
		return
	end
	local factory = Empire.level(s.level).factory
	showMachine = showMachine and factory
	tabs.Visible = factory
	local top = if factory then 48 else 0
	local panel = recipeList.Parent :: Frame
	panel.Position = UDim2.new(0.42, 0, 0, top)
	panel.Size = UDim2.new(0.58, 0, 1, -top)
	storageGrid.Position = panel.Position
	storageGrid.Size = panel.Size
	panel.Visible = showMachine
	storageGrid.Visible = not showMachine
	Theme.paintButton(storageTab, if showMachine then "red" else "gold")
	Theme.paintButton(machineTab, if showMachine then "gold" else "red")

	renderStatus(s)
	if showMachine then
		renderMachine(s)
	else
		renderStorage(s)
	end
end

local function playSound(position: Vector3, soundId: string, speed: number, volume: number)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = Workspace.Terrain
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.PlaybackSpeed = speed
	sound.Volume = volume
	sound.RollOffMaxDistance = 200
	sound.SoundGroup = Sfx.group
	sound.Parent = anchor
	sound:Play()
	Debris:AddItem(anchor, 5)
end

-- Hammering while the scaffold is up, then a thud and gold confetti.
local function playConstruction(position: Vector3, seconds: number)
	local hits = math.max(math.floor(seconds / 0.4), 1)
	for i = 1, hits do
		task.delay((i - 1) * 0.4, playSound, position, HAMMER_SOUND, 1.2 + (i % 3) * 0.15, 0.8)
	end
	task.delay(seconds, function()
		playSound(position, FINISH_SOUND, 1.3, 0.5)
		local anchor = Instance.new("Attachment")
		anchor.WorldPosition = position + Vector3.new(0, 6, 0)
		anchor.Parent = Workspace.Terrain
		for _, color in { Theme.gold, Theme.white, Color3.fromRGB(220, 50, 50) } do
			local confetti = Instance.new("ParticleEmitter")
			confetti.Color = ColorSequence.new(color)
			confetti.Size = NumberSequence.new(0.8, 0.2)
			confetti.Rate = 0
			confetti.Speed = NumberRange.new(25, 45)
			confetti.Lifetime = NumberRange.new(1, 2)
			confetti.Acceleration = Vector3.new(0, -35, 0)
			confetti.SpreadAngle = Vector2.new(70, 70)
			confetti.Parent = anchor
			confetti:Emit(50)
		end
		Debris:AddItem(anchor, 4)
	end)
end

-- The end of version 1: the screen goes red and gold and tells the player their story.
local function playEnding(stats: { [string]: number })
	local shade = Instance.new("Frame")
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Theme.redDeep
	shade.BackgroundTransparency = 1
	shade.Active = true
	shade.ZIndex = 50
	shade.Parent = gui
	TweenService:Create(shade, TweenInfo.new(1), { BackgroundTransparency = 0.1 }):Play()

	local hours = math.floor((stats.playSeconds or 0) / 3600)
	local lines = {
		{ "👑 จบเวอร์ชันแรก!", 0.16, 0.12, Theme.gold },
		{
			"จากซาเล้งคันเดียว วันนี้คุณคือเจ้าสัวตัวจริง",
			0.31,
			0.06,
			Theme.white,
		},
		{
			string.format("⏱️ เล่นมาแล้ว %d ชั่วโมง", hours),
			0.42,
			0.05,
			Theme.goldLight,
		},
		{
			string.format("🗑️ คุ้ยไป %s ครั้ง", NumberFormat.short(stats.digs or 0)),
			0.49,
			0.05,
			Theme.goldLight,
		},
		{
			string.format(
				"💎 เจอของหายาก %s ชิ้น",
				NumberFormat.short(stats.rares or 0)
			),
			0.56,
			0.05,
			Theme.goldLight,
		},
		{
			string.format("📖 สมุดสะสม %d อย่าง", stats.found or 0),
			0.63,
			0.05,
			Theme.goldLight,
		},
	}
	for i, line in lines do
		local label = Theme.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, (line[2] :: number) + 0.04),
			Size = UDim2.fromScale(0.8, line[3] :: number),
			Text = line[1],
			TextColor3 = line[4],
			TextTransparency = 1,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 51,
		}, shade)
		task.delay(0.6 + i * 0.6, function()
			TweenService:Create(label, TweenInfo.new(0.6, Enum.EasingStyle.Back), {
				TextTransparency = 0,
				Position = UDim2.fromScale(0.5, line[2] :: number),
			}):Play()
		end)
	end
	task.delay(0.6 + (#lines + 1) * 0.6, function()
		local button = Theme.button("เล่นต่อ", "gold", shade)
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Position = UDim2.fromScale(0.5, 0.8)
		button.Size = UDim2.fromOffset(220, 56)
		button.ZIndex = 51
		button.Activated:Connect(function()
			shade:Destroy()
		end)
	end)
end

-- Workers stroll back and forth in front of the building, each on their own rhythm.
local function walkWorkers()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local now = os.clock()
	for worker in workers do
		local home = worker:GetAttribute("Home")
		local slot = worker:GetAttribute("Slot")
		if
			typeof(home) == "CFrame"
			and type(slot) == "number"
			and (home.Position - eye).Magnitude < WORKER_VIEW_DISTANCE
		then
			local t = now * 0.3 + slot * 1.7
			local x, z = math.sin(t) * 14, 1 + math.sin(t * 0.7 + slot) * 2
			local dx, dz = math.cos(t) * 14, math.cos(t * 0.7 + slot) * 1.4
			local bob = math.abs(math.sin(now * 7 + slot)) * 0.25
			local from = Vector3.new(x, 3 + bob, z)
			worker:PivotTo(home * CFrame.lookAt(from, from + Vector3.new(dx, 0, dz)))
		end
	end
end

function EmpireController:Init()
	gui = Instance.new("ScreenGui")
	gui.Name = "Empire"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	window = Window.create(gui, "🏭 อาณาจักร")
	status = Window.sidePanel(window.body, UDim2.new(0.42, -10, 1, 0), UDim2.new())
	storageGrid = Window.grid(window.body, UDim2.fromScale(0.58, 1), UDim2.fromScale(0.42, 0))
	recipeList = Window.sidePanel(window.body, UDim2.fromScale(0.58, 1), UDim2.fromScale(0.42, 0))

	tabs = Instance.new("Frame")
	tabs.BackgroundTransparency = 1
	tabs.Size = UDim2.new(0.58, 0, 0, 40)
	tabs.Position = UDim2.fromScale(0.42, 0)
	tabs.Parent = window.body
	storageTab = Theme.button("📦 โกดัง", "gold", tabs)
	storageTab.Size = UDim2.new(0.5, -4, 1, 0)
	machineTab = Theme.button("🏭 เครื่องแปรรูป", "red", tabs)
	machineTab.Size = UDim2.new(0.5, -4, 1, 0)
	machineTab.Position = UDim2.new(0.5, 4, 0, 0)
	storageTab.Activated:Connect(function()
		showMachine = false
		render()
	end)
	machineTab.Activated:Connect(function()
		showMachine = true
		render()
	end)

	offlineWindow = Window.create(gui, "💤 ยินดีต้อนรับกลับ")
	offlineText = Theme.label({
		Size = UDim2.new(1, -40, 0.5, 0),
		Position = UDim2.fromOffset(20, 10),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextScaled = false,
		TextSize = 24,
		TextWrapped = true,
	}, offlineWindow.body)
	local ok = Theme.button("เยี่ยม!", "success", offlineWindow.body)
	ok.AnchorPoint = Vector2.new(0.5, 1)
	ok.Size = UDim2.fromOffset(200, 50)
	ok.Position = UDim2.new(0.5, 0, 1, -8)
	ok.Activated:Connect(function()
		offlineWindow.frame.Visible = false
	end)
end

function EmpireController:Start()
	OpenEmpire.OnClientEvent:Connect(function()
		showMachine = false
		Window.open(window)
		render()
	end)
	for _, name in { "EmpireState", "Cash", "VehicleId" } do
		player:GetAttributeChangedSignal(name):Connect(render)
	end

	EmpireOffline.OnClientEvent:Connect(function(count: unknown)
		if type(count) ~= "number" then
			return
		end
		offlineText.Text = string.format(
			"ระหว่างที่คุณไม่อยู่\nลูกน้องเก็บของได้ %s ชิ้น",
			NumberFormat.short(count)
		)
		-- Let the daily login window go first.
		task.wait(3)
		while Window.anyOpen() do
			task.wait(0.5)
		end
		Window.open(offlineWindow)
	end)
	EmpireBuilt.OnClientEvent:Connect(function(position: unknown, seconds: unknown)
		if typeof(position) == "Vector3" and type(seconds) == "number" then
			playConstruction(position, seconds)
		end
	end)
	EmpireEnding.OnClientEvent:Connect(function(stats: unknown)
		if type(stats) == "table" then
			window.frame.Visible = false
			playEnding(stats :: any)
		end
	end)

	local function addWorker(instance: Instance)
		if instance:IsA("Model") then
			workers[instance] = true
		end
	end
	for _, worker in CollectionService:GetTagged(WORKER_TAG) do
		addWorker(worker)
	end
	CollectionService:GetInstanceAddedSignal(WORKER_TAG):Connect(addWorker)
	CollectionService:GetInstanceRemovedSignal(WORKER_TAG):Connect(function(worker)
		workers[worker :: Model] = nil
	end)
	RunService.Heartbeat:Connect(walkWorkers)

	task.spawn(function()
		while true do
			task.wait(0.25)
			local label = machineLabel
			local s = if label and window.frame.Visible then state() else nil
			if label and label.Parent and s and s.machine then
				label.Text = machineText(s.machine)
			end
		end
	end)
end

return EmpireController
