--!strict
-- On-screen HUD: cash, bag and vehicle load, the garage panel (upgrades + paint), the summon
-- button and toast messages. Reads Player attributes set by the server (PlayerStateService) and
-- never decides prices: buttons only send requests.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared:WaitForChild("Config"):WaitForChild("Items"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))
local Upgrades = require(Shared:WaitForChild("Config"):WaitForChild("Upgrades"))
local BottomBar = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("BottomBar"))
local Fit = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Fit"))
local LeftColumn = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("LeftColumn"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local BuyUpgrade = Remotes:WaitForChild("BuyUpgrade") :: RemoteEvent
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent
local SummonVehicle = Remotes:WaitForChild("SummonVehicle") :: RemoteEvent
local SetPaint = Remotes:WaitForChild("SetPaint") :: RemoteEvent
local SetSpecialPaint = Remotes:WaitForChild("SetSpecialPaint") :: RemoteEvent

local Buyers = require(Shared:WaitForChild("Config"):WaitForChild("Buyers"))
local Cosmetics = require(Shared:WaitForChild("Config"):WaitForChild("Cosmetics"))
local Prices = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Prices"))

local player = Players.LocalPlayer

local TOAST_SECONDS = 3
local CASH_COUNT_SECONDS = 0.4
local MAX_TOASTS = 5
local LEFT_COLUMN_SPACE = 254 -- pixels kept free on each side of the toasts
local GARAGE_SIZE = Vector2.new(400, 280)
local BOTTOM_BAR_SPACE = 74

local HudController = {}

local cashLabel: TextLabel
local cashScale: UIScale
local bagLabel: TextLabel
local vehicleLabel: TextLabel
local toastHolder: Frame
local garage: Frame
type Row = { text: TextLabel, button: TextButton }
local rows: { [string]: Row } = {}
local swatches: { TextButton } = {}
local boostLabel: TextLabel
local tickerLabel: TextLabel
local specialHolder: Frame
local tickerIndex = 0
local buttons: { [string]: GuiObject } = {}

local function attr(name: string, default: any): any
	local value = player:GetAttribute(name)
	return if value == nil then default else value
end

local function colorFor(kind: string?): Color3
	if kind == "Danger" then
		return Theme.danger
	end
	local rgb = kind and Items.RARITY_COLOR[kind :: any]
	if rgb then
		return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
	end
	return Theme.white
end

-- Buttons other controllers point at: "summon", "garage", "tool" (the tool's buy button).
function HudController.Button(name: string): GuiObject?
	return buttons[name]
end

function HudController.GarageOpen(): boolean
	return garage.Visible
end

function HudController.Toast(text: string, kind: string?)
	local toasts = {}
	for _, child in toastHolder:GetChildren() do
		if child:IsA("TextLabel") then
			table.insert(toasts, child)
		end
	end
	if #toasts >= MAX_TOASTS then
		toasts[1]:Destroy()
	end

	local label = Theme.label({
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 0.1,
		BackgroundColor3 = Theme.redDeep,
		TextColor3 = colorFor(kind),
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = text,
	}, toastHolder)
	Theme.corner(label, 10)
	Theme.goldBorder(label, 1.5)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 10)
	padding.Parent = label

	task.delay(TOAST_SECONDS, function()
		if not label.Parent then
			return
		end
		local fade =
			TweenService:Create(label, TweenInfo.new(0.4), { TextTransparency = 1, BackgroundTransparency = 1 })
		fade:Play()
		fade.Completed:Once(function()
			label:Destroy()
		end)
	end)
end

local function setRow(row: Row, title: string, currentName: string, nextTier: { name: string, price: number }?)
	if nextTier then
		row.text.Text = string.format("%s: %s → %s", title, currentName, nextTier.name)
		row.button.Text = "฿" .. NumberFormat.short(nextTier.price)
		Theme.paintButton(row.button, if attr("Cash", 0) >= nextTier.price then "success" else "disabled")
	else
		row.text.Text = string.format("%s: %s (สูงสุด)", title, currentName)
		row.button.Text = "MAX"
		Theme.paintButton(row.button, "disabled")
	end
end

-- Gold coins fly from the middle of the screen into the money label (R6): more coins for more
-- money, a few to 14. The label bounces when the first one lands.
local COIN_SECONDS = 0.55
local coinGui: ScreenGui? = nil
local function flyCoins(gained: number)
	local hudGui = cashLabel:FindFirstAncestorOfClass("ScreenGui")
	if not hudGui or player:GetAttribute("EffectsOff") == true then
		return
	end
	-- Their own layer above every window (the sell window is open while selling).
	if not coinGui then
		local newGui = Instance.new("ScreenGui")
		newGui.Name = "CoinFly"
		newGui.ResetOnSpawn = false
		newGui.DisplayOrder = 40
		newGui.IgnoreGuiInset = hudGui.IgnoreGuiInset
		newGui.Parent = hudGui.Parent
		coinGui = newGui
	end
	local gui = coinGui :: ScreenGui
	local camera = workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	local goal = cashLabel.AbsolutePosition + Vector2.new(40, cashLabel.AbsoluteSize.Y / 2)
	local count = math.clamp(math.floor(math.log10(math.max(gained, 1)) * 3), 3, 14)
	for i = 1, count do
		task.delay((i - 1) * 0.045, function()
			local coin = Instance.new("TextLabel")
			coin.Size = UDim2.fromOffset(24, 24)
			coin.AnchorPoint = Vector2.new(0.5, 0.5)
			coin.BackgroundColor3 = Theme.gold
			coin.Text = "฿"
			coin.TextColor3 = Theme.redDeep
			coin.Font = Theme.font
			coin.TextScaled = true
			coin.ZIndex = 50
			Theme.corner(coin, 12)
			local stroke = Instance.new("UIStroke")
			stroke.Color = Theme.goldLight
			stroke.Thickness = 2
			stroke.Parent = coin
			local start = Vector2.new(view.X / 2 + math.random(-90, 90), view.Y * 0.55 + math.random(-40, 40))
			local control = Vector2.new((start.X + goal.X) / 2, math.min(start.Y, goal.Y) - math.random(60, 160))
			coin.Position = UDim2.fromOffset(start.X, start.Y)
			coin.Parent = gui
			local began = os.clock()
			local connection
			connection = RunService.RenderStepped:Connect(function()
				local t = math.min((os.clock() - began) / COIN_SECONDS, 1)
				local e = t * t -- speeds up toward the label
				local p = start:Lerp(control, e):Lerp(control:Lerp(goal, e), e)
				coin.Position = UDim2.fromOffset(p.X, p.Y)
				coin.Size = UDim2.fromOffset(24 - 8 * e, 24 - 8 * e)
				if t >= 1 then
					connection:Disconnect()
					coin:Destroy()
					if i == 1 then
						cashScale.Scale = 1.2
						TweenService:Create(cashScale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
					end
				end
			end)
		end)
	end
end

-- The money counts up (or down) to its new value instead of jumping, and the label bounces.
local shownCash = 0
local cashReady = false -- the first value is the saved money, not a gain
local cashTarget = 0
local cashSerial = 0
local function showCash(target: number)
	if target == cashTarget then
		return
	end
	cashTarget = target
	cashSerial += 1
	local serial = cashSerial
	local from = shownCash
	if target > from and cashReady then
		flyCoins(target - from)
	end
	cashReady = true
	task.spawn(function()
		local started = os.clock()
		local t = 0
		while t < 1 and serial == cashSerial do
			t = math.min((os.clock() - started) / CASH_COUNT_SECONDS, 1)
			shownCash = from + (target - from) * t
			cashLabel.Text = "฿ " .. NumberFormat.short(math.floor(shownCash))
			task.wait()
		end
	end)
end

local function refresh()
	showCash(attr("Cash", 0))

	local bagCount, bagCap = attr("BagCount", 0), attr("BagCapacity", 0)
	bagLabel.Text = string.format("🎒 กระสอบ %d/%d", bagCount, bagCap)
	bagLabel.TextColor3 = if bagCap > 0 and bagCount >= bagCap then Theme.danger else Theme.white

	local carCount, carCap = attr("CargoCount", 0), attr("CargoCapacity", 0)
	vehicleLabel.Text = string.format("🚚 บนรถ %d/%d", carCount, carCap)
	vehicleLabel.TextColor3 = if carCap > 0 and carCount >= carCap then Theme.danger else Theme.white

	local vehicle = Upgrades.vehicle(attr("VehicleId", ""))
	local tool = Upgrades.tool(attr("ToolId", ""))
	local bag = Upgrades.bag(attr("BagId", ""))
	setRow(rows.Vehicle, "รถ", vehicle.name, Upgrades.nextVehicle(vehicle.id))
	setRow(rows.Tool, "เครื่องมือ", tool.name, Upgrades.nextTool(tool.id))
	setRow(rows.Bag, "กระสอบ", bag.name, Upgrades.nextBag(bag.id))

	local special = attr("SpecialPaint", "")
	local paint = Upgrades.paintIndex(attr("PaintIndex", 1))
	for i, swatch in swatches do
		local stroke = swatch:FindFirstChildOfClass("UIStroke")
		if stroke then
			local selected = special == "" and i == paint
			stroke.Color = if selected then Theme.white else Theme.redDeep
			stroke.Thickness = if selected then 3 else 1
		end
	end

	-- Owned special paints (login reward, shop).
	for _, child in specialHolder:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	local owned = string.split(attr("Cosmetics", ""), ",")
	local order = 0
	for _, id in owned do
		local cosmetic = Cosmetics.byId[id]
		if cosmetic and cosmetic.kind == "paint" and cosmetic.color then
			order += 1
			local swatch = Instance.new("TextButton")
			swatch.Text = ""
			swatch.Size = UDim2.fromOffset(28, 28)
			swatch.BackgroundColor3 = Color3.fromRGB(cosmetic.color[1], cosmetic.color[2], cosmetic.color[3])
			swatch.LayoutOrder = order
			swatch.Parent = specialHolder
			Theme.corner(swatch, 14)
			local stroke = Instance.new("UIStroke")
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Color = if special == id then Theme.white else Theme.gold
			stroke.Thickness = if special == id then 3 else 1.5
			stroke.Parent = swatch
			swatch.Activated:Connect(function()
				SetSpecialPaint:FireServer(if special == id then "" else id)
			end)
		end
	end
	specialHolder.Parent.Visible = order > 0
end

local function clock(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function refreshBoosts()
	local parts = {}
	-- Total luck (tool, potion, pass, server boost together), then what is running out.
	local total = attr("LuckTotal", 1)
	local luck, cash, coffee = attr("LuckPotion", 0), attr("CashPotion", 0), attr("WorkerCoffee", 0)
	if total > 1 then
		table.insert(parts, "🍀 โชค x" .. string.gsub(string.format("%.2f", total), "%.?0+$", ""))
	end
	if luck > 0 then
		table.insert(parts, "🧪 " .. clock(luck))
	end
	if cash > 0 then
		table.insert(parts, "💸 x2 " .. clock(cash))
	end
	if coffee > 0 then
		table.insert(parts, "🥤 " .. clock(coffee))
	end
	local boostEnds = Workspace:GetAttribute("ServerBoostEndsAt")
	local boost = if type(boostEnds) == "number" then boostEnds - Workspace:GetServerTimeNow() else 0
	if boost > 0 then
		table.insert(parts, "🎉 " .. clock(math.floor(boost)))
	end
	boostLabel.Text = table.concat(parts, "   ")
	boostLabel.Parent.Visible = #parts > 0
end

-- Rotates through today's hot item at each shop.
local function tick()
	-- Skip shops with no hot item (the factory buyer pays fixed prices).
	for _ = 1, #Buyers.order do
		tickerIndex = tickerIndex % #Buyers.order + 1
		local buyerId = Buyers.order[tickerIndex]
		local hot = Prices.hotItem(buyerId)
		local item = hot and Items.byId[hot]
		if item then
			tickerLabel.Text =
				string.format("🔥 %s +%d%% · %s", item.name, Prices.HOT_PERCENT, Buyers.byId[buyerId].name)
			return
		end
	end
end

local function buildRow(kind: string, order: number)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 46)
	row.BackgroundTransparency = 1
	row.LayoutOrder = order
	row.Parent = garage
	local text = Theme.label({ Size = UDim2.fromScale(0.68, 1) }, row)
	local button = Theme.button("", "disabled", row)
	button.Size = UDim2.fromScale(0.3, 1)
	button.Position = UDim2.fromScale(0.7, 0)
	button.Activated:Connect(function()
		BuyUpgrade:FireServer(kind)
	end)
	rows[kind] = { text = text, button = button }
end

function HudController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- The left column: money and load, today's hot prices, crew (CrewController), the running
	-- event (EventController), then boosts.
	local stats = LeftColumn.add(112, 1)
	Theme.panel(stats)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingTop = UDim.new(0, 6)
	padding.Parent = stats
	cashLabel = Theme.label({ Size = UDim2.new(1, -10, 0, 38), TextColor3 = Theme.goldLight, Text = "฿ 0" }, stats)
	cashScale = Instance.new("UIScale")
	cashScale.Parent = cashLabel
	bagLabel = Theme.label({ Size = UDim2.new(1, -10, 0, 28), Position = UDim2.fromOffset(0, 40) }, stats)
	vehicleLabel = Theme.label({ Size = UDim2.new(1, -10, 0, 28), Position = UDim2.fromOffset(0, 70) }, stats)

	toastHolder = Instance.new("Frame")
	-- Between the left column and, on the right, the same space.
	toastHolder.AnchorPoint = Vector2.new(0.5, 0)
	toastHolder.Size = UDim2.new(1, -2 * LEFT_COLUMN_SPACE, 0, 200)
	toastHolder.Position = UDim2.new(0.5, 0, 0, 12)
	local toastLimits = Instance.new("UISizeConstraint")
	toastLimits.MinSize = Vector2.new(240, 0)
	toastLimits.MaxSize = Vector2.new(440, math.huge)
	toastLimits.Parent = toastHolder
	toastHolder.BackgroundTransparency = 1
	toastHolder.Parent = gui
	local toastLayout = Instance.new("UIListLayout")
	toastLayout.Padding = UDim.new(0, 6)
	toastLayout.SortOrder = Enum.SortOrder.LayoutOrder
	toastLayout.Parent = toastHolder

	-- Garage: upgrades and paint.
	garage = Instance.new("Frame")
	garage.AnchorPoint = Vector2.new(0.5, 1)
	garage.Size = UDim2.fromOffset(GARAGE_SIZE.X, GARAGE_SIZE.Y)
	garage.Position = UDim2.new(0.5, 0, 1, -BOTTOM_BAR_SPACE)
	garage.Visible = false
	garage.Parent = gui
	Fit.inside(garage, GARAGE_SIZE.X, GARAGE_SIZE.Y, 24, BOTTOM_BAR_SPACE + 8)
	Theme.panel(garage)
	local garagePadding = Instance.new("UIPadding")
	garagePadding.PaddingLeft = UDim.new(0, 10)
	garagePadding.PaddingRight = UDim.new(0, 10)
	garagePadding.PaddingTop = UDim.new(0, 10)
	garagePadding.Parent = garage
	local garageLayout = Instance.new("UIListLayout")
	garageLayout.Padding = UDim.new(0, 8)
	garageLayout.SortOrder = Enum.SortOrder.LayoutOrder
	garageLayout.Parent = garage
	buildRow("Vehicle", 1)
	buildRow("Tool", 2)
	buildRow("Bag", 3)

	local paintRow = Instance.new("Frame")
	paintRow.Size = UDim2.new(1, 0, 0, 34)
	paintRow.BackgroundTransparency = 1
	paintRow.LayoutOrder = 4
	paintRow.Parent = garage
	Theme.label({ Size = UDim2.new(0, 70, 1, 0), Text = "สีรถ" }, paintRow)
	local swatchHolder = Instance.new("Frame")
	swatchHolder.Size = UDim2.new(1, -74, 1, 0)
	swatchHolder.Position = UDim2.fromOffset(74, 0)
	swatchHolder.BackgroundTransparency = 1
	swatchHolder.Parent = paintRow
	local swatchLayout = Instance.new("UIListLayout")
	swatchLayout.FillDirection = Enum.FillDirection.Horizontal
	swatchLayout.Padding = UDim.new(0, 6)
	swatchLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	swatchLayout.Parent = swatchHolder
	for i, rgb in Upgrades.PAINT_COLORS do
		local swatch = Instance.new("TextButton")
		swatch.Text = ""
		swatch.Size = UDim2.fromOffset(28, 28)
		swatch.BackgroundColor3 = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		swatch.LayoutOrder = i
		swatch.Parent = swatchHolder
		Theme.corner(swatch, 14)
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = swatch
		swatch.Activated:Connect(function()
			SetPaint:FireServer(i)
		end)
		swatches[i] = swatch
	end

	local specialRow = Instance.new("Frame")
	specialRow.Size = UDim2.new(1, 0, 0, 34)
	specialRow.BackgroundTransparency = 1
	specialRow.LayoutOrder = 5
	specialRow.Visible = false
	specialRow.Parent = garage
	Theme.label({ Size = UDim2.new(0, 70, 1, 0), Text = "สีพิเศษ" }, specialRow)
	specialHolder = Instance.new("Frame")
	specialHolder.Size = UDim2.new(1, -74, 1, 0)
	specialHolder.Position = UDim2.fromOffset(74, 0)
	specialHolder.BackgroundTransparency = 1
	specialHolder.Parent = specialRow
	local specialLayout = Instance.new("UIListLayout")
	specialLayout.FillDirection = Enum.FillDirection.Horizontal
	specialLayout.Padding = UDim.new(0, 6)
	specialLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	specialLayout.SortOrder = Enum.SortOrder.LayoutOrder
	specialLayout.Parent = specialHolder

	local boostPanel = LeftColumn.add(32, 5)
	boostPanel.Size = UDim2.fromOffset(300, 32) -- up to four things: wider than the rest
	boostPanel.Visible = false
	Theme.panel(boostPanel, Theme.redDeep)
	boostLabel = Theme.label(
		{ Size = UDim2.new(1, -16, 1, -6), Position = UDim2.fromOffset(8, 3), TextColor3 = Theme.goldLight },
		boostPanel
	)
	local tickerPanel = LeftColumn.add(34, 3)
	Theme.panel(tickerPanel, Theme.redDeep)
	-- One line at a fixed size: TextScaled wraps long shop and item names onto two tiny lines.
	tickerLabel = Theme.label({
		Size = UDim2.new(1, -16, 1, -8),
		Position = UDim2.fromOffset(8, 4),
		TextColor3 = Theme.goldLight,
		TextScaled = false,
		TextSize = 18,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, tickerPanel)

	local garageButton = BottomBar.add("⬆️", "อัปเกรด", 1)
	buttons.garage = garageButton
	buttons.tool = rows.Tool.button
	garageButton.Activated:Connect(function()
		garage.Visible = not garage.Visible
	end)
	local summonButton = BottomBar.add("🚚", "เรียกรถ", 4)
	buttons.summon = summonButton
	summonButton.Activated:Connect(function()
		SummonVehicle:FireServer()
	end)
end

function HudController:Start()
	refresh()
	player.AttributeChanged:Connect(function(name)
		if name == "LuckPotion" or name == "CashPotion" or name == "WorkerCoffee" or name == "LuckTotal" then
			refreshBoosts()
		else
			refresh()
		end
	end)
	refreshBoosts()
	tick()
	task.spawn(function()
		while true do
			task.wait(4)
			tick()
		end
	end)
	task.spawn(function()
		while true do -- the server boost has no per-second attribute
			task.wait(1)
			refreshBoosts()
		end
	end)
	Notify.OnClientEvent:Connect(function(text: unknown, kind: unknown)
		if type(text) == "string" then
			HudController.Toast(text, if type(kind) == "string" then kind else nil)
		end
	end)
end

return HudController
