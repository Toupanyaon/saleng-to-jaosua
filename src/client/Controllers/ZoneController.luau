--!strict
-- Zones on the client: opens gates locally for zones this player has unlocked (the server still
-- checks positions), shows a lock sign over locked gates, the unlock window, the unlock moment,
-- and a banner when walking into a different zone. Display only: unlocking is a request the
-- server re-checks.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Buyers = require(Config:WaitForChild("Buyers"))
local LootTables = require(Config:WaitForChild("LootTables"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))
local Upgrades = require(Config:WaitForChild("Upgrades"))
local ZoneLogic = require(Shared:WaitForChild("Zones"):WaitForChild("ZoneLogic"))
local Zones = require(Config:WaitForChild("Zones"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local OpenZoneGate = Remotes:WaitForChild("OpenZoneGate") :: RemoteEvent
local UnlockZone = Remotes:WaitForChild("UnlockZone") :: RemoteEvent
local ZoneUnlocked = Remotes:WaitForChild("ZoneUnlocked") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

local ZoneController = {}

local gui: ScreenGui
local window: Window.Window
local content: ScrollingFrame
local unlockButton: TextButton
local banner: TextLabel
local shownZoneId: string? = nil
local currentZoneId: string? = nil
local gates: { [BasePart]: BillboardGui } = {}

local function tierOf(vehicleId: string): number?
	for i, vehicle in Upgrades.vehicles do
		if vehicle.id == vehicleId then
			return i
		end
	end
	return nil
end

local function unlockedSet(): { [string]: boolean }
	local raw = player:GetAttribute("UnlockedZones")
	local set: { [string]: boolean } = {}
	if type(raw) == "string" then
		for id in string.gmatch(raw, "[^,]+") do
			set[id] = true
		end
	end
	return set
end

local function attr(name: string, default: any): any
	local value = player:GetAttribute(name)
	return if value == nil then default else value
end

local function zoneOf(gate: BasePart): Zones.Zone?
	local zoneId = gate:GetAttribute("ZoneId")
	return if type(zoneId) == "string" then Zones.byId[zoneId] else nil
end

local function requirement(zone: Zones.Zone): string
	local vehicle = zone.requiresVehicle and Upgrades.vehicle(zone.requiresVehicle)
	return if vehicle then "ต้องมี" .. vehicle.name .. "ขึ้นไป" else ""
end

local function setGateOpen(gate: BasePart, open: boolean)
	gate.CanCollide = not open
	gate.Transparency = if open then 1 else 0
	local prompt = gate:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = not open
	end
	local sign = gates[gate]
	if sign then
		sign.Enabled = not open
	end
end

local function refreshGates()
	local unlocked = unlockedSet()
	for gate in gates do
		local zone = zoneOf(gate)
		setGateOpen(gate, zone ~= nil and ZoneLogic.canEnter(zone, unlocked))
	end
end

local function addGate(instance: Instance)
	if not instance:IsA("BasePart") or gates[instance] then
		return
	end
	local zone = zoneOf(instance)
	if not zone then
		return
	end
	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromOffset(260, 70)
	sign.StudsOffset = Vector3.new(0, instance.Size.Y / 2 + 3, 0)
	sign.MaxDistance = 150
	sign.AlwaysOnTop = false
	sign.Adornee = instance
	sign.Parent = gui
	local label = Theme.label({
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0.15,
		BackgroundColor3 = Theme.redDeep,
		TextColor3 = Theme.goldLight,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = true,
		Text = string.format(
			"🔒 %s %s\n฿%s · %s",
			zone.icon,
			zone.name,
			NumberFormat.short(zone.cost),
			requirement(zone)
		),
	}, sign)
	Theme.corner(label, 10)
	Theme.goldBorder(label, 2)
	gates[instance] = sign
	refreshGates()
end

local function check(ok: boolean, text: string)
	Window.line(content, (if ok then "✅ " else "❌ ") .. text, {
		color = if ok then Theme.white else Theme.danger,
		size = 18,
		bold = false,
		align = Enum.TextXAlignment.Left,
	})
end

local function renderWindow()
	local zone = shownZoneId and Zones.byId[shownZoneId]
	if not zone then
		return
	end
	Window.clearContent(content)
	window.title.Text = "🔒 ปลดล็อกโซน" .. zone.name
	Window.line(content, zone.icon .. " " .. zone.name, { color = Theme.gold, size = 26 })

	local vehicleId = attr("VehicleId", "saleng")
	local cash = attr("Cash", 0)
	local blocker = ZoneLogic.blocker(zone, unlockedSet(), vehicleId, cash, tierOf)
	if zone.requiresVehicle then
		local need = tierOf(zone.requiresVehicle) or math.huge
		check((tierOf(vehicleId) or 0) >= need, requirement(zone))
	end
	check(
		cash >= zone.cost,
		string.format("เงิน ฿%s (มี ฿%s)", NumberFormat.short(zone.cost), NumberFormat.short(cash))
	)

	Window.line(content, "ในโซนนี้มี", { color = Theme.goldLight, size = 18 })
	local shopNames = {}
	for _, shopId in zone.shops do
		table.insert(shopNames, Buyers.byId[shopId].name)
	end
	Window.line(content, "🏪 " .. table.concat(shopNames, ", "), { size = 16, bold = false })
	local pileNames = {}
	for _, pileType in zone.piles do
		table.insert(pileNames, LootTables.piles[pileType].name)
	end
	Window.line(content, "🗑️ " .. table.concat(pileNames, ", "), { size = 16, bold = false })

	if blocker == "owned" then
		unlockButton.Text = "ปลดล็อกแล้ว"
		Theme.paintButton(unlockButton, "disabled")
	elseif blocker then
		unlockButton.Text = "ยังไม่ครบเงื่อนไข"
		Theme.paintButton(unlockButton, "disabled")
	else
		unlockButton.Text = "ปลดล็อก ฿" .. NumberFormat.short(zone.cost)
		Theme.paintButton(unlockButton, "success")
	end
end

local function showBanner(text: string, color: Color3)
	banner.Text = text
	banner.TextColor3 = color
	banner.Visible = true
	banner.TextTransparency = 1
	banner.Position = UDim2.new(0.5, 0, 0, 110)
	TweenService:Create(banner, TweenInfo.new(0.35, Enum.EasingStyle.Back), {
		TextTransparency = 0,
		Position = UDim2.new(0.5, 0, 0, 130),
	}):Play()
	local shown = text
	task.delay(2.5, function()
		if banner.Text ~= shown then
			return
		end
		local fade = TweenService:Create(banner, TweenInfo.new(0.5), { TextTransparency = 1 })
		fade:Play()
		fade.Completed:Wait()
		if banner.Text == shown then
			banner.Visible = false
		end
	end)
end

-- The zone the player is in, or nil before the first check.
function ZoneController.Zone(): string?
	return currentZoneId
end

-- The unlock moment: the gate drops into the ground with a gold flash, then a big banner.
local function playUnlock(zoneId: string)
	local zone = Zones.byId[zoneId]
	if not zone then
		return
	end
	for gate in gates do
		if zoneOf(gate) == zone then
			local flash = Instance.new("Highlight")
			flash.FillColor = Theme.gold
			flash.OutlineColor = Theme.white
			flash.Adornee = gate
			flash.Parent = gate
			local sparkles = Instance.new("ParticleEmitter")
			sparkles.Color = ColorSequence.new(Theme.gold)
			sparkles.Rate = 0
			sparkles.Speed = NumberRange.new(10, 20)
			sparkles.Lifetime = NumberRange.new(0.6, 1.2)
			sparkles.SpreadAngle = Vector2.new(60, 60)
			sparkles.Parent = gate
			sparkles:Emit(60)
			local start = gate.CFrame
			gate.CanCollide = false
			gate.Transparency = 0 -- the unlock already opened it; show it once more for the drop
			local drop = TweenService:Create(gate, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				CFrame = start - Vector3.new(0, gate.Size.Y, 0),
			})
			drop:Play()
			drop.Completed:Once(function()
				gate.CFrame = start -- the gate stays open via transparency; put it back for the server copy
				flash:Destroy()
				task.delay(1.5, function()
					sparkles:Destroy()
				end)
				refreshGates()
			end)
		end
	end
	window.frame.Visible = false
	showBanner(string.format("🎉 ปลดล็อกโซน%s %s!", zone.name, zone.icon), Theme.gold)
end

-- Banner when the character walks into a different zone (checked a few times a second).
local function zoneAt(position: Vector3): string?
	for _, volume in CollectionService:GetTagged("ZoneVolume") do
		if volume:IsA("BasePart") then
			local p = volume.CFrame:PointToObjectSpace(position)
			local half = volume.Size / 2
			if math.abs(p.X) <= half.X and math.abs(p.Y) <= half.Y and math.abs(p.Z) <= half.Z then
				local zoneId = volume:GetAttribute("ZoneId")
				if type(zoneId) == "string" and Zones.byId[zoneId] then
					return zoneId
				end
			end
		end
	end
	return nil
end

function ZoneController:Init()
	gui = Instance.new("ScreenGui")
	gui.Name = "Zones"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	window = Window.create(gui, "🔒 ปลดล็อกโซน")
	content = Window.sidePanel(window.body, UDim2.new(1, 0, 1, -64), UDim2.new())
	unlockButton = Theme.button("", "disabled", window.body)
	unlockButton.Size = UDim2.new(1, 0, 0, 52)
	unlockButton.Position = UDim2.new(0, 0, 1, -56)
	unlockButton.Activated:Connect(function()
		if shownZoneId then
			UnlockZone:FireServer(shownZoneId)
		end
	end)

	banner = Theme.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.new(0.8, 0, 0, 56),
		Position = UDim2.new(0.5, 0, 0, 130),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
		Visible = false,
	}, gui)
end

function ZoneController:Start()
	for _, gate in CollectionService:GetTagged("ZoneGate") do
		addGate(gate)
	end
	CollectionService:GetInstanceAddedSignal("ZoneGate"):Connect(addGate)
	CollectionService:GetInstanceRemovedSignal("ZoneGate"):Connect(function(gate)
		local sign = gates[gate :: BasePart]
		if sign then
			sign:Destroy()
			gates[gate :: BasePart] = nil
		end
	end)

	player:GetAttributeChangedSignal("UnlockedZones"):Connect(function()
		refreshGates()
		if window.frame.Visible then
			renderWindow()
		end
	end)
	for _, name in { "Cash", "VehicleId" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			if window.frame.Visible then
				renderWindow()
			end
		end)
	end
	OpenZoneGate.OnClientEvent:Connect(function(zoneId: unknown)
		if type(zoneId) == "string" and Zones.byId[zoneId] then
			shownZoneId = zoneId
			Window.open(window)
			renderWindow()
		end
	end)
	ZoneUnlocked.OnClientEvent:Connect(function(zoneId: unknown)
		if type(zoneId) == "string" then
			playUnlock(zoneId)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.5)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local zoneId = zoneAt(root.Position)
				if zoneId and zoneId ~= currentZoneId then
					local first = currentZoneId == nil
					currentZoneId = zoneId
					local zone = Zones.byId[zoneId]
					if not first and ZoneLogic.canEnter(zone, unlockedSet()) then
						showBanner(zone.icon .. " " .. zone.name, Theme.goldLight)
					end
				end
			end
		end
	end)
end

return ZoneController
