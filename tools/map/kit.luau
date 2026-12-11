--!nocheck
-- Building blocks for the map builder (tools/map/build.luau). Runs in Lune, not in Roblox.

local roblox = require("@lune/roblox")
local Instance, Vector3, CFrame, Color3 = roblox.Instance, roblox.Vector3, roblox.CFrame, roblox.Color3
local Enum, UDim2, Font = roblox.Enum, roblox.UDim2, roblox.Font

local Kit = {}

function Kit.rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local rgb = Kit.rgb
Kit.C = {
	red = rgb(168, 32, 38),
	redDark = rgb(105, 14, 20),
	gold = rgb(226, 179, 60),
	white = rgb(245, 240, 228),
	dark = rgb(55, 55, 60),
	gray = rgb(150, 150, 152),
	concrete = rgb(176, 172, 164),
	asphalt = rgb(82, 83, 88),
	tin = rgb(150, 155, 160),
	rust = rgb(150, 95, 65),
	wood = rgb(130, 90, 55),
	woodDark = rgb(92, 62, 40),
	woodLight = rgb(176, 128, 82),
	leaf = rgb(82, 140, 62),
	leafDark = rgb(58, 112, 52),
	leafLight = rgb(118, 168, 74),
	grass = rgb(106, 150, 78),
	dirt = rgb(150, 122, 88),
	glass = rgb(120, 160, 185),
	warm = rgb(255, 214, 140),
}

-- Small repeatable random numbers, so the map comes out the same every time.
local seed = 1
function Kit.seed(n)
	seed = n
end
function Kit.rand(a, b)
	seed = (seed * 16807) % 2147483647
	return a + (b - a) * (seed / 2147483647)
end
function Kit.pick(list)
	return list[math.floor(Kit.rand(0, #list - 1e-6)) + 1]
end

function Kit.yaw(degrees)
	return CFrame.Angles(0, math.rad(degrees), 0)
end

function Kit.mix(a, b, t)
	return Color3.new(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end

local Group = {}
Group.__index = Group

-- A Model whose parts are placed relative to `origin`.
function Kit.group(name, parent, origin)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return setmetatable({ model = model, origin = origin or CFrame.new() }, Group)
end

function Group:sub(name, x, z, yaw, y)
	return Kit.group(name, self.model, self.origin * CFrame.new(x, y or 0, z) * Kit.yaw(yaw or 0))
end

-- A box: size, then x / bottom height / z. Decoration unless opts.solid.
function Group:box(w, h, d, x, y, z, color, opts)
	opts = opts or {}
	local p = Instance.new(if opts.wedge then "WedgePart" else "Part")
	p.Anchored = true
	p.Size = Vector3.new(w, h, d)
	local cf = self.origin * CFrame.new(x, y + h / 2, z)
	p.CFrame = if opts.rot then cf * opts.rot else cf
	p.Color = color
	p.Material = Enum.Material[opts.mat or "SmoothPlastic"]
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Name = opts.name or "Part"
	p.Transparency = opts.transparency or 0
	local solid = opts.solid == true
	p.CanCollide = solid
	p.CanQuery = solid
	p.CanTouch = false
	p.CastShadow = not (math.max(w, h, d) < 3 or h < 0.4 or opts.transparency == 1)
	p.Parent = self.model
	return p
end

-- Two wedges forming a gable roof, ridge along X.
function Group:gable(w, h, d, x, y, z, color, opts)
	opts = table.clone(opts or {})
	opts.wedge = true
	self:box(w, h, d / 2, x, y, z - d / 4, color, opts)
	opts.rot = Kit.yaw(180)
	self:box(w, h, d / 2, x, y, z + d / 4, color, opts)
end

-- A board with text on its front (-Z) face.
function Group:sign(text, w, h, x, y, z, bg, fg, opts)
	opts = opts or {}
	local board = self:box(w, h, 0.5, x, y, z, bg, { name = "Sign" })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = if opts.glow then 0 else 1
	gui.MaxDistance = 250
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.94, 0.86)
	label.Position = UDim2.fromScale(0.03, 0.07)
	label.BackgroundTransparency = 1
	label.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
	label.TextScaled = true
	label.TextColor3 = fg
	label.Text = text
	label.Parent = gui
	return board
end

function Kit.light(part, color, range, brightness)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = part
end

-- A straight thin bar between two points (wires, spokes), in the group's own space.
function Group:bar(a, b, thick, color, opts)
	local from, to = Vector3.new(a[1], a[2], a[3]), Vector3.new(b[1], b[2], b[3])
	local mid, length = (from + to) / 2, (to - from).Magnitude
	local p = self:box(thick, thick, length, 0, 0, 0, color, opts)
	local dir = (to - from) / length
	local yaw = math.atan2(-dir.X, -dir.Z)
	local pitch = math.asin(dir.Y)
	p.CFrame = self.origin * CFrame.new(mid.X, mid.Y, mid.Z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	p.CastShadow = false
	return p
end

return Kit
