--!strict
-- The "🛒 ร้านค้า" window: everything sold for Robux, in three tabs. Buttons only ask the server
-- (BuyRobux / EquipCosmetic); Roblox shows its own purchase window.
-- Anything that changes luck says by how much before it is bought, and the premium safe shows its
-- exact odds (Roblox rules for random items; see Shared/Shop/ShopLogic).

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Cosmetics = require(Config:WaitForChild("Cosmetics"))
local Daily = require(Config:WaitForChild("Daily"))
local DevProducts = require(Config:WaitForChild("DevProducts"))
local GamePasses = require(Config:WaitForChild("GamePasses"))
local Items = require(Config:WaitForChild("Items"))
local LootTables = require(Config:WaitForChild("LootTables"))
local ShopLogic = require(Shared:WaitForChild("Shop"):WaitForChild("ShopLogic"))
local WeightedTable = require(Shared:WaitForChild("Loot"):WaitForChild("WeightedTable"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local BuyRobux = Remotes:WaitForChild("BuyRobux") :: RemoteEvent
local EquipCosmetic = Remotes:WaitForChild("EquipCosmetic") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local BottomBar = require(UI:WaitForChild("BottomBar"))
local Theme = require(UI:WaitForChild("Theme"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

local PILE_TAG = "ScrapPile"
local ROW_HEIGHT = 76

local StoreController = {}

local TABS = { "passes", "items", "cosmetics" }
local TAB_NAME = { passes = "Game Pass", items = "ไอเทม", cosmetics = "ของแต่ง" }
local KIND_NAME = {
	paint = "สีรถ",
	horn = "แตร (กด H ตอนขับ)",
	smoke = "ควันท่อ",
	title = "ฉายาเหนือหัว",
}
local KIND_ATTRIBUTE =
	{ paint = "SpecialPaint", horn = "EquippedHorn", smoke = "EquippedSmoke", title = "EquippedTitle" }

-- Products whose result is random, or that change luck: Roblox rules apply.
local RANDOM = { luckPotion = true, premiumSafe = true, serverBoost = true, luckyForever = true }

local window: Window.Window
local list: ScrollingFrame
local tabButtons: { [string]: TextButton } = {}
local tab = "passes"
local showingOdds = false

local prices: { [number]: number } = {} -- Robux id -> price from Roblox

local render: () -> ()

local function attr(name: string, default: any): any
	local value = player:GetAttribute(name)
	return if value == nil then default else value
end

local function listHas(name: string, id: string): boolean
	return table.find(string.split(attr(name, ""), ","), id) ~= nil
end

local function ownedCosmetics(): { [string]: boolean }
	local set = {}
	for _, id in string.split(attr("Cosmetics", ""), ",") do
		set[id] = true
	end
	return set
end

-- The junk pile closest to the player, for the "chance of a rare" line.
local function nearestPile(): LootTables.PileDef
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local best, bestDistance = LootTables.piles.household, math.huge
	if root and root:IsA("BasePart") then
		for _, part in CollectionService:GetTagged(PILE_TAG) do
			local def = LootTables.piles[part:GetAttribute("PileType") :: any]
			if def and part:IsA("BasePart") then
				local distance = (part.Position - root.Position).Magnitude
				if distance < bestDistance then
					best, bestDistance = def, distance
				end
			end
		end
	end
	return best
end

-- "now → after" chance of finding something rare in the nearest pile. `active` = already running,
-- so buying only adds time.
local function luckText(factor: number, active: boolean): string
	local pile = nearestPile()
	local now = attr("LuckTotal", 1)
	local after = if active then now else now * factor
	local text = string.format(
		"%s เจอของหายากขึ้นไป %.1f%% → %.1f%%",
		pile.name,
		ShopLogic.rareChance(pile.entries, now),
		ShopLogic.rareChance(pile.entries, after)
	)
	return if active
		then text .. " (กำลังใช้อยู่ ซื้อแล้วต่อเวลา)"
		else text
end

local function luckLine(key: string): string?
	if key == "luckPotion" then
		return luckText(Daily.POTION_MULTIPLIER, attr("LuckPotion", 0) > 0)
	elseif key == "luckyForever" then
		return if listHas("Passes", key) then nil else luckText(DevProducts.LUCKY_FOREVER, false)
	elseif key == "serverBoost" then
		local ends = Workspace:GetAttribute("ServerBoostEndsAt")
		local active = type(ends) == "number" and ends > Workspace:GetServerTimeNow()
		return luckText(DevProducts.SERVER_BOOST_LUCK, active)
	end
	return nil
end

-- Coffee is no use without a worker (the server checks it too).
local function hasWorkers(): boolean
	local ok, house = pcall(HttpService.JSONDecode, HttpService, attr("HouseState", "{}"))
	return ok and type(house) == "table" and type(house.workers) == "number" and house.workers > 0
end

local function coffeeLine(): string?
	if not hasWorkers() then
		return "ต้องจ้างลูกน้องที่บ้านพักก่อน"
	end
	return if attr("WorkerCoffee", 0) > 0
		then "กำลังใช้อยู่ ซื้อแล้วต่อเวลา"
		else "นับเวลาเฉพาะตอนอยู่ในเกม"
end

-- The price Roblox charges (it can be changed in Creator Hub), asked once per id.
local function priceText(id: number, kind: Enum.InfoType, fallback: number): string
	if id == 0 and not RunService:IsStudio() then
		return "เร็ว ๆ นี้"
	end
	if id ~= 0 and not prices[id] then
		prices[id] = fallback
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfoAsync(id, kind)
			end)
			if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
				prices[id] = info.PriceInRobux
				render()
			else
				prices[id] = nil -- ask again next time the shop opens
			end
		end)
	end
	return "R$ " .. (prices[id] or fallback)
end

type Entry = {
	icon: string,
	name: string,
	text: string,
	extra: string?,
	color: Color3?,
	button: string,
	kind: Theme.ButtonKind,
	onClick: (() -> ())?,
	second: string?,
	onSecond: (() -> ())?,
}

local function addRow(entry: Entry, order: number)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -12, 0, ROW_HEIGHT)
	row.LayoutOrder = order
	row.Parent = list
	Theme.panel(row, Theme.redDark).Thickness = 1.5

	local icon = Theme.label({
		Size = UDim2.fromOffset(52, 52),
		Position = UDim2.fromOffset(10, 12),
		Text = entry.icon,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, row)
	if entry.color then
		icon.BackgroundTransparency = 0
		icon.BackgroundColor3 = entry.color
		Theme.corner(icon, 10)
	end
	Theme.label({
		Size = UDim2.new(1, -220, 0, 24),
		Position = UDim2.fromOffset(74, 6),
		Text = entry.name,
		TextColor3 = Theme.goldLight,
	}, row)
	Theme.label({
		Size = UDim2.new(1, -220, 0, if entry.extra then 20 else 38),
		Position = UDim2.fromOffset(74, 31),
		Text = entry.text,
		Font = Theme.fontLight,
		TextScaled = false,
		TextSize = 16,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, row)
	if entry.extra then
		Theme.label({
			Size = UDim2.new(1, -220, 0, 18),
			Position = UDim2.fromOffset(74, 53),
			Text = entry.extra,
			TextColor3 = Theme.goldLight,
			Font = Theme.fontLight,
		}, row)
	end

	local button = Theme.button(entry.button, entry.kind, row)
	button.Size = UDim2.fromOffset(126, if entry.second then 32 else 44)
	button.Position = if entry.second then UDim2.new(1, -136, 0, 5) else UDim2.new(1, -136, 0.5, -22)
	button.AutoButtonColor = entry.onClick ~= nil
	if entry.onClick then
		button.Activated:Connect(entry.onClick)
	end
	if entry.second and entry.onSecond then
		local second = Theme.button(entry.second, "gold", row)
		second.Size = UDim2.fromOffset(126, 32)
		second.Position = UDim2.new(1, -136, 0, 40)
		second.Activated:Connect(entry.onSecond)
	end
end

local function sorted(source: { [string]: any }): { string }
	local keys = {}
	for key in source do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		return source[a].order < source[b].order
	end)
	return keys
end

-- A pass or an item. `owned` passes can't be bought again.
local function productRow(key: string, def: any, infoType: Enum.InfoType, owned: boolean, order: number)
	local blocked = RANDOM[key] and attr("RandomItemsRestricted", false) == true
	local onSale = def.id ~= 0 or RunService:IsStudio()
	local locked = key == "workerCoffee" and not hasWorkers()
	local buyable = onSale and not owned and not blocked and not locked
	local isSafe = key == "premiumSafe" and not blocked
	addRow({
		icon = def.icon,
		name = def.name,
		text = if blocked
			then "สินค้านี้ไม่เปิดขายในพื้นที่ของคุณ"
			else def.text,
		extra = if blocked then nil elseif key == "workerCoffee" then coffeeLine() else luckLine(key),
		button = if owned
			then "มีแล้ว ✓"
			elseif blocked then "—"
			else priceText(def.id, infoType, def.price),
		kind = if buyable then "success" else "disabled",
		onClick = if buyable
			then function()
				BuyRobux:FireServer(key)
			end
			else nil,
		second = if isSafe then "ดูโอกาสที่จะได้" else nil,
		onSecond = if isSafe
			then function()
				showingOdds = true
				render()
			end
			else nil,
	}, order)
end

local function cosmeticRow(id: string, owned: { [string]: boolean }, order: number)
	local cosmetic = Cosmetics.byId[id]
	if not owned[id] and not cosmetic.buyable then
		return -- a reward they have not won
	end
	local worn = attr(KIND_ATTRIBUTE[cosmetic.kind], "") == id
	local needsEmpire = attr("EmpireLevel", 0) < (cosmetic.minEmpireLevel or 0)
	local productId = cosmetic.productId or 0
	local onSale = productId ~= 0 or RunService:IsStudio()

	local button, kind: Theme.ButtonKind, onClick
	if owned[id] then
		button, kind = if worn then "ถอด" else "ใส่", if worn then "red" else "gold"
		onClick = function()
			EquipCosmetic:FireServer(cosmetic.kind, if worn then "" else id)
		end
	elseif needsEmpire then
		button, kind = "🔒", "disabled"
	else
		button = priceText(productId, Enum.InfoType.Product, cosmetic.price or 0)
		kind = if onSale then "success" else "disabled"
		if onSale then
			onClick = function()
				BuyRobux:FireServer(id)
			end
		end
	end

	local rgb = cosmetic.color
	addRow({
		icon = cosmetic.icon,
		name = cosmetic.name,
		text = if needsEmpire and not owned[id]
			then string.format(
				"ต้องมีอาณาจักรระดับ %d ก่อน",
				cosmetic.minEmpireLevel :: number
			)
			else KIND_NAME[cosmetic.kind],
		color = if rgb then Color3.fromRGB(rgb[1], rgb[2], rgb[3]) else nil,
		button = button,
		kind = kind,
		onClick = onClick,
	}, order)
end

-- Everything that can come out of the premium safe for this player, and its exact chance.
local function renderOdds()
	local owned = ownedCosmetics()
	local available = ShopLogic.available(DevProducts.PREMIUM_SAFE, owned)
	local odds = WeightedTable.odds(available :: any)
	for i, outcome in available do
		local item = Items.byId[outcome.id]
		local cosmetic = Cosmetics.byId[outcome.id]
		addRow({
			icon = if item then item.icon else cosmetic.icon,
			name = if item then item.name else string.format('สีรถ "%s"', cosmetic.name),
			text = if item then Items.RARITY_NAME[item.rarity] else "ได้แล้วไม่ออกซ้ำ",
			button = string.format("%.2f%%", odds[outcome.id]),
			kind = "red",
		}, i)
	end
	local note = Theme.label({
		Size = UDim2.new(1, -12, 0, 24),
		LayoutOrder = 100,
		Text = "เปิด 1 ครั้งได้ 1 ชิ้น โชคและยาโชคไม่มีผลกับตู้นี้",
		TextColor3 = Theme.muted,
		Font = Theme.fontLight,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, list)
	note.Name = "Note"
	local back = Theme.button("กลับไปร้านค้า", "gold", list)
	back.Size = UDim2.new(1, -12, 0, 44)
	back.LayoutOrder = 101
	back.Activated:Connect(function()
		showingOdds = false
		render()
	end)
end

function render()
	if not window.frame.Visible then
		return
	end
	for id, button in tabButtons do
		Theme.paintButton(button, if id == tab then "gold" else "red")
	end
	local scrolledTo = list.CanvasPosition
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	if showingOdds then
		renderOdds()
	elseif tab == "passes" then
		for i, key in sorted(GamePasses) do
			productRow(key, GamePasses[key], Enum.InfoType.GamePass, listHas("Passes", key), i)
		end
	elseif tab == "items" then
		for i, key in sorted(DevProducts.products) do
			productRow(key, DevProducts.products[key], Enum.InfoType.Product, false, i)
		end
	else
		local owned = ownedCosmetics()
		for i, id in Cosmetics.order do
			cosmeticRow(id, owned, i)
		end
	end
	list.CanvasPosition = scrolledTo
end

local function show(name: string)
	tab = name
	showingOdds = false
	list.CanvasPosition = Vector2.zero
	render()
end

function StoreController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Store"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	window = Window.create(gui, "🛒 ร้านค้า")

	for i, name in TABS do
		local button = Theme.button(TAB_NAME[name], "red", window.body)
		button.Size = UDim2.new(1 / #TABS, -6, 0, 40)
		button.Position = UDim2.new((i - 1) / #TABS, 3, 0, 0)
		Theme.goldBorder(button, 1.5)
		button.Activated:Connect(function()
			show(name)
		end)
		tabButtons[name] = button
	end

	list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Size = UDim2.new(1, 0, 1, -50)
	list.Position = UDim2.fromOffset(0, 50)
	list.ScrollBarThickness = 6
	list.ScrollBarImageColor3 = Theme.gold
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = window.body
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingLeft = UDim.new(0, 4)
	padding.Parent = list

	BottomBar.add("🛒", "ร้านค้า", 6).Activated:Connect(function()
		if window.frame.Visible then
			window.frame.Visible = false
		else
			Window.open(window)
			show(tab)
		end
	end)
end

function StoreController:Start()
	local watched = {
		Passes = true,
		Cosmetics = true,
		SpecialPaint = true,
		EquippedHorn = true,
		EquippedSmoke = true,
		EquippedTitle = true,
		EmpireLevel = true,
		LuckTotal = true,
		RandomItemsRestricted = true,
	}
	player.AttributeChanged:Connect(function(name)
		if watched[name] then
			render()
		end
	end)
end

return StoreController
