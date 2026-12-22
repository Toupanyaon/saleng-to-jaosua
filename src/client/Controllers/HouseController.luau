--!strict
-- The "🏠 บ้านพัก" window (R3, docs/plan/r3-claude-code-prompt.md 4.2), opened at the house sign
-- or from the empire window: house level and upgrade, hiring, each worker's zone, the house
-- storage. Display only: every button sends a request the server re-checks (HouseService).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local House = require(Config:WaitForChild("House"))
local Items = require(Config:WaitForChild("Items"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))
local Zones = require(Config:WaitForChild("Zones"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local OpenHouse = Remotes:WaitForChild("OpenHouse") :: RemoteEvent
local HouseAction = Remotes:WaitForChild("HouseAction") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local ItemTile = require(UI:WaitForChild("ItemTile"))
local Theme = require(UI:WaitForChild("Theme"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

type State = {
	level: number,
	workers: number,
	max: number,
	assign: { string },
	zones: { string },
	storage: { [string]: number },
	stored: number,
	capacity: number,
	dest: string,
	sleeping: boolean,
	full: boolean,
	perSecond: number,
}

local HouseController = {}

local window: Window.Window
local status: ScrollingFrame
local workerList: ScrollingFrame
local storageGrid: ScrollingFrame
local workersTab: TextButton
local storageTab: TextButton
local showStorage = false

local function state(): State?
	local raw = player:GetAttribute("HouseState")
	if type(raw) ~= "string" then
		return nil
	end
	local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok then value else nil
end

local function cash(): number
	local value = player:GetAttribute("Cash")
	return if type(value) == "number" then value else 0
end

local function coffeeOn(): boolean
	local seconds = player:GetAttribute("WorkerCoffee")
	return type(seconds) == "number" and seconds > 0
end

local function unlockedZones(): { [string]: boolean }
	local raw = player:GetAttribute("UnlockedZones")
	local result: { [string]: boolean } = { [Zones.DEFAULT_ID] = true }
	if type(raw) == "string" then
		for _, zoneId in Zones.order do
			if string.find("," .. raw .. ",", "," .. zoneId .. ",", 1, true) then
				result[zoneId] = true
			end
		end
	end
	return result
end

local function zoneLabel(zoneId: string): string
	local zone = Zones.byId[zoneId]
	return if zone then zone.icon .. " " .. zone.name else zoneId
end

local function panelButton(text: string, kind: Theme.ButtonKind, onClick: () -> ())
	local button = Theme.button(text, kind, status)
	button.Size = UDim2.new(1, -8, 0, 42)
	button.LayoutOrder = #status:GetChildren()
	button.Activated:Connect(onClick)
end

local function left(text: string, color: Color3?)
	Window.line(status, text, { color = color, size = 17, bold = false, align = Enum.TextXAlignment.Left })
end

local function renderStatus(s: State)
	Window.clearContent(status)
	local level = House.level(s.level)
	Window.line(status, level.name, { color = Theme.gold, size = 24 })
	left(string.format("ระดับ %d จาก %d", s.level, #House.levels - 1), Theme.muted)
	left(string.format("👷 ลูกน้อง %d/%d", s.workers, s.max))
	if s.dest == "empire" then
		left(
			"📦 ของที่ลูกน้องเก็บเข้าโกดังอาณาจักร",
			Theme.goldLight
		)
	end
	left(
		string.format("🏠 ที่เก็บในบ้าน %d/%d", s.stored, s.capacity),
		if s.stored >= s.capacity then Theme.danger else nil
	)
	if s.full then
		left("ที่เก็บเต็มแล้ว ลูกน้องหยุดพัก", Theme.danger)
	elseif s.sleeping and s.workers > 0 then
		left("💤 กลางคืน ลูกน้องนอนพัก", Theme.muted)
	elseif s.workers > 0 then
		left(
			string.format(
				"⏱️ เก็บได้ประมาณ %.1f ชิ้น/นาที",
				s.perSecond * 60
			)
		)
	end
	if coffeeOn() then
		left("🥤 กาแฟเย็น: เร็วขึ้น x2 และไม่นอน", Theme.goldLight)
	end

	if s.workers < s.max then
		local price = House.workerPrice(s.workers + 1)
		panelButton(
			"จ้างลูกน้อง ฿" .. NumberFormat.short(price),
			if cash() >= price then "success" else "disabled",
			function()
				HouseAction:FireServer("hire")
			end
		)
	end
	panelButton("ขนขึ้นรถ", if s.stored > 0 then "gold" else "disabled", function()
		HouseAction:FireServer("load")
	end)
	panelButton(
		"ขายที่บ้าน (ครึ่งราคา)",
		if s.stored > 0 then "gold" else "disabled",
		function()
			HouseAction:FireServer("sellHome")
		end
	)

	local nextLevel = House.levels[s.level + 2]
	if not nextLevel then
		Window.line(
			status,
			"🏰 บ้านใหญ่ที่สุดแล้ว!",
			{ color = Theme.goldLight, size = 20 }
		)
		return
	end
	Window.line(status, "ขั้นต่อไป: " .. nextLevel.name, { color = Theme.goldLight, size = 18 })
	left(string.format("👷 ห้อง %d คน", nextLevel.rooms))
	left(string.format("📦 ที่เก็บ %d ชิ้น", nextLevel.storage))
	panelButton(
		"อัปเกรด ฿" .. NumberFormat.short(nextLevel.cost),
		if cash() >= nextLevel.cost then "success" else "disabled",
		function()
			HouseAction:FireServer("upgrade")
		end
	)
end

-- Each worker: their zone, and a button that steps through "automatic" and the unlocked zones.
local function renderWorkers(s: State)
	Window.clearContent(workerList)
	if s.workers == 0 then
		Window.line(
			workerList,
			'ยังไม่มีลูกน้อง กด "จ้างลูกน้อง" ทางซ้าย',
			{ color = Theme.muted, size = 17 }
		)
		return
	end
	Window.line(
		workerList,
		"กดปุ่มเพื่อเปลี่ยนโซนที่ลูกน้องไปคุ้ย",
		{ color = Theme.muted, size = 15 }
	)
	local unlocked = unlockedZones()
	local choices = { "" }
	for _, zoneId in Zones.order do
		if unlocked[zoneId] then
			table.insert(choices, zoneId)
		end
	end
	for i = 1, s.workers do
		local choice = s.assign[i] or ""
		local working = s.zones[i] or Zones.DEFAULT_ID
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 48)
		row.LayoutOrder = 10 + i
		row.Parent = workerList
		Theme.panel(row, Theme.redDeep)
		Theme.label({
			Size = UDim2.new(0.42, -8, 1, 0),
			Position = UDim2.fromOffset(8, 0),
			Text = string.format(
				"👷 คนที่ %d%s",
				i,
				if i <= House.MAX_VISIBLE_PER_PLAYER then "" else " 👻"
			),
			TextColor3 = Theme.goldLight,
		}, row)
		local text = if choice == ""
			then "อัตโนมัติ (" .. zoneLabel(working) .. ")"
			else zoneLabel(choice)
		local button = Theme.button(text .. " 🔄", "gold", row)
		button.Size = UDim2.new(0.58, -8, 1, -10)
		button.Position = UDim2.new(0.42, 0, 0, 5)
		button.Activated:Connect(function()
			local at = table.find(choices, choice) or 1
			HouseAction:FireServer("assign", i, choices[at % #choices + 1])
		end)
	end
	if s.workers > House.MAX_VISIBLE_PER_PLAYER then
		Window.line(
			workerList,
			string.format(
				"👻 = ทำงานแบบมองไม่เห็นตัว (เห็นตัวได้ %d คนแรก)",
				House.MAX_VISIBLE_PER_PLAYER
			),
			{ color = Theme.muted, size = 14 }
		)
	end
end

local function renderStorage(s: State)
	Window.clearTiles(storageGrid)
	for i, itemId in ItemTile.sortedIds(s.storage) do
		ItemTile.create(Items.byId[itemId], { count = s.storage[itemId], order = i }, storageGrid)
	end
end

local function render()
	local s = state()
	if not s or not window.frame.Visible then
		return
	end
	local panel = workerList.Parent :: Frame
	panel.Visible = not showStorage
	storageGrid.Visible = showStorage
	Theme.paintButton(workersTab, if showStorage then "red" else "gold")
	Theme.paintButton(storageTab, if showStorage then "gold" else "red")
	renderStatus(s)
	if showStorage then
		renderStorage(s)
	else
		renderWorkers(s)
	end
end

function HouseController:Open()
	showStorage = false
	Window.open(window)
	render()
end

function HouseController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "House"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	window = Window.create(gui, "🏠 บ้านพัก")
	status = Window.sidePanel(window.body, UDim2.new(0.42, -10, 1, 0), UDim2.new())
	local top = 48
	workerList = Window.sidePanel(window.body, UDim2.new(0.58, 0, 1, -top), UDim2.new(0.42, 0, 0, top))
	storageGrid = Window.grid(window.body, UDim2.new(0.58, 0, 1, -top), UDim2.new(0.42, 0, 0, top))

	local tabs = Instance.new("Frame")
	tabs.BackgroundTransparency = 1
	tabs.Size = UDim2.new(0.58, 0, 0, 40)
	tabs.Position = UDim2.fromScale(0.42, 0)
	tabs.Parent = window.body
	workersTab = Theme.button("👷 ลูกน้อง", "gold", tabs)
	workersTab.Size = UDim2.new(0.5, -4, 1, 0)
	storageTab = Theme.button("📦 ที่เก็บในบ้าน", "red", tabs)
	storageTab.Size = UDim2.new(0.5, -4, 1, 0)
	storageTab.Position = UDim2.new(0.5, 4, 0, 0)
	workersTab.Activated:Connect(function()
		showStorage = false
		render()
	end)
	storageTab.Activated:Connect(function()
		showStorage = true
		render()
	end)
end

function HouseController:Start()
	OpenHouse.OnClientEvent:Connect(function()
		HouseController:Open()
	end)
	for _, name in { "HouseState", "Cash", "UnlockedZones" } do
		player:GetAttributeChangedSignal(name):Connect(render)
	end
	-- WorkerCoffee changes every second: redraw only when it starts or runs out.
	local wasOn = coffeeOn()
	player:GetAttributeChangedSignal("WorkerCoffee"):Connect(function()
		local on = coffeeOn()
		if on ~= wasOn then
			wasOn = on
			render()
		end
	end)
end

return HouseController
