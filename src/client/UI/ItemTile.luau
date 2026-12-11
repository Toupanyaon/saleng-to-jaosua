--!strict
-- One square item slot: icon, count badge, name and an optional footer line (price, "ไม่รับ").
-- Used by the inventory and the shop windows so both look the same. The size comes from the
-- parent's UIGridLayout.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Items"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local FONT = Theme.font
local FONT_LIGHT = Theme.fontLight

export type Options = {
	count: number?, -- nil hides the badge (collection book)
	footer: string?,
	dimmed: boolean?, -- e.g. the shop refuses this item
	selected: boolean?,
	order: number?,
	hidden: boolean?, -- not found yet: dark silhouette, "???" instead of the name
	hiddenText: string?, -- instead of "???"
}

local ItemTile = {}

function ItemTile.rarityColor(rarity: Items.Rarity): Color3
	local rgb = Items.RARITY_COLOR[rarity]
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

-- Known item ids from a counts table, rarest and most valuable first.
function ItemTile.sortedIds(counts: { [string]: number }): { string }
	local ids = {}
	for itemId, count in counts do
		if Items.byId[itemId] and count > 0 then
			table.insert(ids, itemId)
		end
	end
	table.sort(ids, function(a, b)
		local itemA, itemB = Items.byId[a], Items.byId[b]
		local rankA, rankB = Items.RARITY_ORDER[itemA.rarity], Items.RARITY_ORDER[itemB.rarity]
		if rankA ~= rankB then
			return rankA > rankB
		end
		if itemA.value ~= itemB.value then
			return itemA.value > itemB.value
		end
		return a < b
	end)
	return ids
end

-- Big icon for any frame: the uploaded image if the item has one, otherwise its emoji.
function ItemTile.icon(item: Items.ItemDef, parent: Instance, size: UDim2, position: UDim2): GuiObject
	if item.imageId then
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Image = item.imageId
		image.ScaleType = Enum.ScaleType.Fit
		image.Size = size
		image.Position = position
		image.Parent = parent
		return image
	end
	local emoji = Instance.new("TextLabel")
	emoji.BackgroundTransparency = 1
	emoji.Text = item.icon
	emoji.TextScaled = true
	emoji.Font = FONT
	emoji.Size = size
	emoji.Position = position
	emoji.Parent = parent
	return emoji
end

function ItemTile.create(item: Items.ItemDef, options: Options, parent: Instance): TextButton
	local color = ItemTile.rarityColor(item.rarity)

	local tile = Instance.new("TextButton")
	tile.Name = item.id
	tile.Text = ""
	tile.AutoButtonColor = true
	tile.BackgroundColor3 = if options.selected then Theme.redDeep else Theme.redDark
	tile.LayoutOrder = options.order or 0
	tile.Parent = parent
	Theme.corner(tile, 10)

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = if options.selected then Theme.goldLight else color
	stroke.Thickness = if options.selected then 3 else 2
	stroke.Parent = tile

	if options.hidden then
		Theme.label({
			Size = UDim2.fromScale(0.62, 0.48),
			Position = UDim2.fromScale(0.19, 0.06),
			Text = "?",
			TextColor3 = Theme.redDeep,
			TextXAlignment = Enum.TextXAlignment.Center,
		}, tile)
		Theme.label({
			Size = UDim2.fromScale(0.92, 0.2),
			Position = UDim2.fromScale(0.04, 0.6),
			Text = options.hiddenText or "???",
			TextColor3 = Theme.muted,
			TextXAlignment = Enum.TextXAlignment.Center,
		}, tile)
		stroke.Transparency = 0.5
		return tile
	end

	local icon = ItemTile.icon(item, tile, UDim2.fromScale(0.62, 0.48), UDim2.fromScale(0.19, 0.06))

	if options.count then
		Theme.label({
			Size = UDim2.fromScale(0.42, 0.2),
			Position = UDim2.fromScale(0.55, 0.02),
			TextXAlignment = Enum.TextXAlignment.Right,
			TextStrokeTransparency = 0.3,
			Text = "x" .. options.count,
		}, tile)
	end

	local name = Theme.label({
		Size = UDim2.fromScale(0.92, 0.2),
		Position = UDim2.fromScale(0.04, 0.56),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = color,
		Text = item.name,
	}, tile)

	if options.footer then
		Theme.label({
			Size = UDim2.fromScale(0.92, 0.18),
			Position = UDim2.fromScale(0.04, 0.78),
			TextXAlignment = Enum.TextXAlignment.Center,
			Font = FONT_LIGHT,
			TextColor3 = if options.dimmed then Theme.danger else Theme.goldLight,
			Text = options.footer,
		}, tile)
	end

	if options.dimmed then
		tile.BackgroundTransparency = 0.45
		stroke.Transparency = 0.6
		name.TextTransparency = 0.5
		if icon:IsA("TextLabel") then
			icon.TextTransparency = 0.6
		elseif icon:IsA("ImageLabel") then
			icon.ImageTransparency = 0.6
		end
	end

	return tile
end

return ItemTile
