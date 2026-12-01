--!strict
-- On-screen HUD: cash, cargo, the upgrade panel and toast messages. Reads Player attributes set by
-- the server (PlayerStateService) and never decides prices: the Buy buttons only send a request.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared:WaitForChild("Config"):WaitForChild("Items"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))
local Upgrades = require(Shared:WaitForChild("Config"):WaitForChild("Upgrades"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local BuyUpgrade = Remotes:WaitForChild("BuyUpgrade") :: RemoteEvent
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent

local player = Players.LocalPlayer

local FONT = Enum.Font.BuilderSansBold
local TOAST_SECONDS = 3
local MAX_TOASTS = 5
local DANGER_COLOR = Color3.fromRGB(255, 80, 80)

local HudController = {}

local cashLabel: TextLabel
local cargoLabel: TextLabel
local toastHolder: Frame
local panel: Frame
local vehicleText: TextLabel
local vehicleButton: TextButton
local toolText: TextLabel
local toolButton: TextButton

local function make<T>(className: string, props: { [string]: any }, parent: Instance?): T
	local instance = Instance.new(className)
	for key, value in props do
		(instance :: any)[key] = value
	end
	instance.Parent = parent
	return (instance :: any) :: T
end

local function corner(parent: Instance)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, parent)
end

local function colorFor(kind: string?): Color3
	if kind == "Danger" then
		return DANGER_COLOR
	end
	local rgb = kind and Items.RARITY_COLOR[kind :: any]
	if rgb then
		return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
	end
	return Color3.fromRGB(255, 255, 255)
end

function HudController.Toast(text: string, kind: string?)
	local children = toastHolder:GetChildren()
	local toasts = 0
	for _, child in children do
		if child:IsA("TextLabel") then
			toasts += 1
		end
	end
	if toasts >= MAX_TOASTS then
		for _, child in children do
			if child:IsA("TextLabel") then
				child:Destroy()
				break
			end
		end
	end

	local label = make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = Color3.fromRGB(20, 20, 25),
		BackgroundTransparency = 0.25,
		TextColor3 = colorFor(kind),
		Font = FONT,
		TextScaled = true,
		Text = text,
	}, toastHolder) :: TextLabel
	corner(label)
	make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, label)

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

local function setRow(textLabel: TextLabel, button: TextButton, title: string, currentName: string, nextTier: any)
	if nextTier then
		textLabel.Text = string.format("%s: %s → %s", title, currentName, nextTier.name)
		button.Text = "฿" .. NumberFormat.short(nextTier.price)
		local cash = player:GetAttribute("Cash")
		local affordable = type(cash) == "number" and cash >= nextTier.price
		button.BackgroundColor3 = if affordable then Color3.fromRGB(60, 170, 90) else Color3.fromRGB(90, 90, 90)
		button.Active = true
	else
		textLabel.Text = string.format("%s: %s (สูงสุดแล้ว)", title, currentName)
		button.Text = "MAX"
		button.BackgroundColor3 = Color3.fromRGB(90, 90, 90)
		button.Active = false
	end
end

local function refresh()
	local cash = player:GetAttribute("Cash")
	local cargoCount = player:GetAttribute("CargoCount")
	local capacity = player:GetAttribute("CargoCapacity")
	cashLabel.Text = "฿ " .. NumberFormat.short(if type(cash) == "number" then cash else 0)
	cargoLabel.Text = string.format(
		"กระสอบ %d/%d",
		if type(cargoCount) == "number" then cargoCount else 0,
		if type(capacity) == "number" then capacity else 0
	)
	local full = type(cargoCount) == "number" and type(capacity) == "number" and cargoCount >= capacity
	cargoLabel.TextColor3 = if full then DANGER_COLOR else Color3.fromRGB(255, 255, 255)

	local vehicleId = player:GetAttribute("VehicleId")
	local toolId = player:GetAttribute("ToolId")
	local vehicle = Upgrades.vehicle(if type(vehicleId) == "string" then vehicleId else "")
	local tool = Upgrades.tool(if type(toolId) == "string" then toolId else "")
	setRow(vehicleText, vehicleButton, "พาหนะ", vehicle.name, Upgrades.nextVehicle(vehicle.id))
	setRow(toolText, toolButton, "เครื่องมือ", tool.name, Upgrades.nextTool(tool.id))
end

local function buildUpgradeRow(order: number): (TextLabel, TextButton)
	local row = make("Frame", {
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundTransparency = 1,
		LayoutOrder = order,
	}, panel) :: Frame
	local text = make("TextLabel", {
		Size = UDim2.fromScale(0.68, 1),
		BackgroundTransparency = 1,
		TextColor3 = Color3.fromRGB(255, 255, 255),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = FONT,
		TextScaled = true,
	}, row) :: TextLabel
	local button = make("TextButton", {
		Size = UDim2.fromScale(0.3, 1),
		Position = UDim2.fromScale(0.7, 0),
		TextColor3 = Color3.fromRGB(255, 255, 255),
		Font = FONT,
		TextScaled = true,
	}, row) :: TextButton
	corner(button)
	return text, button
end

function HudController:Init()
	local gui = make("ScreenGui", {
		Name = "Hud",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
	}, player:WaitForChild("PlayerGui"))

	local stats = make("Frame", {
		Size = UDim2.fromOffset(220, 84),
		Position = UDim2.fromOffset(12, 12),
		BackgroundColor3 = Color3.fromRGB(20, 20, 25),
		BackgroundTransparency = 0.3,
	}, gui) :: Frame
	corner(stats)
	make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingTop = UDim.new(0, 6) }, stats)
	cashLabel = make("TextLabel", {
		Size = UDim2.new(1, -10, 0, 40),
		BackgroundTransparency = 1,
		TextColor3 = Color3.fromRGB(255, 220, 80),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = FONT,
		TextScaled = true,
	}, stats) :: TextLabel
	cargoLabel = make("TextLabel", {
		Size = UDim2.new(1, -10, 0, 30),
		Position = UDim2.fromOffset(0, 42),
		BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = FONT,
		TextScaled = true,
	}, stats) :: TextLabel

	toastHolder = make("Frame", {
		Size = UDim2.fromOffset(420, 200),
		Position = UDim2.new(0.5, -210, 0, 12),
		BackgroundTransparency = 1,
	}, gui) :: Frame
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, toastHolder)

	local toggle = make("TextButton", {
		Size = UDim2.fromOffset(140, 46),
		Position = UDim2.new(0, 12, 1, -58),
		BackgroundColor3 = Color3.fromRGB(230, 140, 40),
		TextColor3 = Color3.fromRGB(255, 255, 255),
		Font = FONT,
		TextScaled = true,
		Text = "อัปเกรด",
	}, gui) :: TextButton
	corner(toggle)

	panel = make("Frame", {
		Size = UDim2.fromOffset(380, 120),
		Position = UDim2.new(0, 12, 1, -190),
		BackgroundColor3 = Color3.fromRGB(20, 20, 25),
		BackgroundTransparency = 0.15,
		Visible = false,
	}, gui) :: Frame
	corner(panel)
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 10),
	}, panel)
	make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, panel)
	vehicleText, vehicleButton = buildUpgradeRow(1)
	toolText, toolButton = buildUpgradeRow(2)

	toggle.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)
	vehicleButton.Activated:Connect(function()
		BuyUpgrade:FireServer("Vehicle")
	end)
	toolButton.Activated:Connect(function()
		BuyUpgrade:FireServer("Tool")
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
