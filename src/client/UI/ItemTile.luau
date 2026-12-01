--!strict
-- One square item slot: icon, count badge, name and an optional footer line (price, "ไม่รับ").
-- Used by the inventory and the shop windows so both look the same. The size comes from the
-- parent's UIGridLayout.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Items"))

local FONT = Enum.Font.BuilderSansBold
local FONT_LIGHT = Enum.Font.BuilderSans

export type Options = {
	count: number,
	footer: string?,
	dimmed: boolean?, -- e.g. the shop refuses this item
	selected: boolean?,
	order: number?,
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
	tile.BackgroundColor3 = if options.selected then Color3.fromRGB(60, 60, 75) else Color3.fromRGB(35, 35, 42)
	tile.LayoutOrder = options.order or 0
	tile.Parent = parent

	local cornerRadius = Instance.new("UICorner")
	cornerRadius.CornerRadius = UDim.new(0, 10)
	cornerRadius.Parent = tile

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = if options.selected then Color3.fromRGB(255, 255, 255) else color
	stroke.Thickness = if options.selected then 3 else 2
	stroke.Parent = tile

	local icon = ItemTile.icon(item, tile, UDim2.fromScale(0.62, 0.48), UDim2.fromScale(0.19, 0.06))

	local count = Instance.new("TextLabel")
	count.BackgroundTransparency = 1
	count.Size = UDim2.fromScale(0.42, 0.2)
	count.Position = UDim2.fromScale(0.55, 0.02)
	count.Font = FONT
	count.TextScaled = true
	count.TextXAlignment = Enum.TextXAlignment.Right
	count.TextColor3 = Color3.fromRGB(255, 255, 255)
	count.TextStrokeTransparency = 0.4
	count.Text = "x" .. options.count
	count.Parent = tile

	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Size = UDim2.fromScale(0.92, 0.2)
	name.Position = UDim2.fromScale(0.04, 0.56)
	name.Font = FONT
	name.TextScaled = true
	name.TextColor3 = color
	name.Text = item.name
	name.Parent = tile

	if options.footer then
		local footer = Instance.new("TextLabel")
		footer.BackgroundTransparency = 1
		footer.Size = UDim2.fromScale(0.92, 0.18)
		footer.Position = UDim2.fromScale(0.04, 0.78)
		footer.Font = FONT_LIGHT
		footer.TextScaled = true
		footer.TextColor3 = if options.dimmed then Color3.fromRGB(255, 110, 110) else Color3.fromRGB(255, 220, 100)
		footer.Text = options.footer
		footer.Parent = tile
	end

	if options.dimmed then
		tile.BackgroundTransparency = 0.5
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
