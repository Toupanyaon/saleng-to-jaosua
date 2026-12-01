--!strict
-- On-screen HUD: cash, bag and vehicle load, the garage panel (upgrades + paint), the summon
-- button and toast messages. Reads Player attributes set by the server (PlayerStateService) and
-- never decides prices: buttons only send requests.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared:WaitForChild("Config"):WaitForChild("Items"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))
local Upgrades = require(Shared:WaitForChild("Config"):WaitForChild("Upgrades"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local BuyUpgrade = Remotes:WaitForChild("BuyUpgrade") :: RemoteEvent
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent
local SummonVehicle = Remotes:WaitForChild("SummonVehicle") :: RemoteEvent
local SetPaint = Remotes:WaitForChild("SetPaint") :: RemoteEvent

local player = Players.LocalPlayer

local TOAST_SECONDS = 3
local MAX_TOASTS = 5

local HudController = {}

local cashLabel: TextLabel
local bagLabel: TextLabel
local vehicleLabel: TextLabel
local toastHolder: Frame
local garage: Frame
type Row = { text: TextLabel, button: TextButton }
local rows: { [string]: Row } = {}
local swatches: { TextButton } = {}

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

local function refresh()
	cashLabel.Text = "฿ " .. NumberFormat.short(attr("Cash", 0))

	local bagCount, bagCap = attr("BagCount", 0), attr("BagCapacity", 0)
	bagLabel.Text = string.format("🎒 กระสอบ %d/%d", bagCount, bagCap)
	bagLabel.TextColor3 = if bagCap > 0 and bagCount >= bagCap then Theme.danger else Theme.white

	local carCount, carCap = attr("CargoCount", 0), attr("CargoCapacity", 0)
	vehicleLabel.Text = string.format("🛻 บนรถ %d/%d", carCount, carCap)
	vehicleLabel.TextColor3 = if carCap > 0 and carCount >= carCap then Theme.danger else Theme.white

	local vehicle = Upgrades.vehicle(attr("VehicleId", ""))
	local tool = Upgrades.tool(attr("ToolId", ""))
	local bag = Upgrades.bag(attr("BagId", ""))
	setRow(rows.Vehicle, "รถ", vehicle.name, Upgrades.nextVehicle(vehicle.id))
	setRow(rows.Tool, "เครื่องมือ", tool.name, Upgrades.nextTool(tool.id))
	setRow(rows.Bag, "กระสอบ", bag.name, Upgrades.nextBag(bag.id))

	local paint = Upgrades.paintIndex(attr("PaintIndex", 1))
	for i, swatch in swatches do
		local stroke = swatch:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if i == paint then Theme.white else Theme.redDeep
			stroke.Thickness = if i == paint then 3 else 1
		end
	end
end

local function buildRow(kind: string, order: number)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 40)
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

local function bottomButton(text: string, x: number, width: number, parent: Instance): TextButton
	local button = Theme.button(text, "gold", parent)
	button.Size = UDim2.fromOffset(width, 46)
	button.Position = UDim2.new(0, x, 1, -58)
	Theme.goldBorder(button, 2).Color = Theme.redDeep
	return button
end

function HudController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local stats = Instance.new("Frame")
	stats.Size = UDim2.fromOffset(230, 112)
	stats.Position = UDim2.fromOffset(12, 12)
	stats.Parent = gui
	Theme.panel(stats)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingTop = UDim.new(0, 6)
	padding.Parent = stats
	cashLabel = Theme.label({ Size = UDim2.new(1, -10, 0, 38), TextColor3 = Theme.goldLight }, stats)
	bagLabel = Theme.label({ Size = UDim2.new(1, -10, 0, 28), Position = UDim2.fromOffset(0, 40) }, stats)
	vehicleLabel = Theme.label({ Size = UDim2.new(1, -10, 0, 28), Position = UDim2.fromOffset(0, 70) }, stats)

	toastHolder = Instance.new("Frame")
	toastHolder.Size = UDim2.fromOffset(440, 200)
	toastHolder.Position = UDim2.new(0.5, -220, 0, 12)
	toastHolder.BackgroundTransparency = 1
	toastHolder.Parent = gui
	local toastLayout = Instance.new("UIListLayout")
	toastLayout.Padding = UDim.new(0, 6)
	toastLayout.SortOrder = Enum.SortOrder.LayoutOrder
	toastLayout.Parent = toastHolder

	-- Garage: upgrades and paint.
	garage = Instance.new("Frame")
	garage.Size = UDim2.fromOffset(400, 214)
	garage.Position = UDim2.new(0, 12, 1, -284)
	garage.Visible = false
	garage.Parent = gui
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

	local garageButton = bottomButton("⬆️ อัปเกรด", 12, 140, gui)
	garageButton.Activated:Connect(function()
		garage.Visible = not garage.Visible
	end)
	local summonButton = bottomButton("🛻 เรียกรถ", 478, 140, gui)
	summonButton.Activated:Connect(function()
		SummonVehicle:FireServer()
	end)
end

function HudController:Start()
	refresh()
	player.AttributeChanged:Connect(refresh)
	Notify.OnClientEvent:Connect(function(text: unknown, kind: unknown)
		if type(text) == "string" then
			HudController.Toast(text, if type(kind) == "string" then kind else nil)
		end
	end)
end

return HudController
