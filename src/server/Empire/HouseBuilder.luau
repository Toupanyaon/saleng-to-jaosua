--!strict
-- Builds the worker house (R3, Config/House) in code, in the same blocky cartoon style as
-- EmpireBuilder. Positions are studs relative to the plot's ground center; -Z is the street side.
--
-- The house stands on the plot's front right (x 8.5..18.5, z -6.5..2): clear of the parking pad
-- (z < -7.5), the loading bay (x -5..5), the summon post and board (z <= -10), and every empire
-- building and fence (z >= 3 inside x = +-19). Windows are tagged NightLight so they glow at night.

local CollectionService = game:GetService("CollectionService")

local HouseBuilder = {}

local RED = Color3.fromRGB(150, 22, 28)
local GOLD = Color3.fromRGB(226, 179, 60)
local WHITE = Color3.fromRGB(250, 245, 235)
local CREAM = Color3.fromRGB(240, 226, 196)
local DARK = Color3.fromRGB(55, 55, 60)
local TIN = Color3.fromRGB(150, 155, 160)
local RUST = Color3.fromRGB(150, 95, 65)
local WOOD = Color3.fromRGB(130, 90, 55)
local DARK_WOOD = Color3.fromRGB(95, 62, 38)
local GLASS = Color3.fromRGB(160, 205, 235)
local CONCRETE = Color3.fromRGB(196, 192, 182)
local GREEN = Color3.fromRGB(70, 140, 70)

local PLASTIC = Enum.Material.SmoothPlastic
local METAL = Enum.Material.CorrodedMetal
local PLANKS = Enum.Material.WoodPlanks

-- The house's center on the ground, and where workers stand: the door, and a row in front of it.
HouseBuilder.CENTER = CFrame.new(13.5, 0, -2.25)
HouseBuilder.DOOR = CFrame.new(13.5, 0, -7.2)
HouseBuilder.SIGN = CFrame.new(9.4, 0, -7.6)
local WIDTH, DEPTH = 10, 8.5

type Put = (size: Vector3, pos: CFrame, color: Color3, material: Enum.Material?, collide: boolean?) -> Part

-- House-local positions: x across the front, z from the front wall (0) to the back (DEPTH).
local function at(x: number, y: number, z: number): CFrame
	return HouseBuilder.CENTER * CFrame.new(x, y, z - DEPTH / 2)
end

local function window(put: Put, x: number, y: number, z: number, w: number, h: number)
	local pane = put(Vector3.new(w, h, 0.3), at(x, y, z), GLASS, Enum.Material.Glass, false)
	pane.Name = "Window"
	CollectionService:AddTag(pane, "NightLight")
	pane:SetAttribute("NightKind", "window")
end

local function gable(put: Put, y: number, width: number, depth: number, color: Color3, material: Enum.Material)
	local half = width / 2 + 0.6
	local rise = math.rad(28)
	for _, side in { -1, 1 } do
		put(
			Vector3.new(half / math.cos(rise), 0.4, depth + 1.2),
			at(side * half / 2, y + math.tan(rise) * half / 2, depth / 2) * CFrame.Angles(0, 0, -side * rise),
			color,
			material
		)
	end
end

-- Level 0, เพิงสังกะสี: posts, tin on three sides, a sloped tin roof.
local function shack(put: Put)
	for _, x in { -4.5, 4.5 } do
		for _, z in { 0.3, 8 } do
			put(Vector3.new(0.6, 6, 0.6), at(x, 3, z), WOOD, PLANKS)
		end
	end
	put(Vector3.new(9.6, 5, 0.3), at(0, 2.5, 8.2), TIN, METAL)
	put(Vector3.new(0.3, 5, 8), at(-4.7, 2.5, 4.2), RUST, METAL)
	put(Vector3.new(0.3, 5, 8), at(4.7, 2.5, 4.2), TIN, METAL)
	put(Vector3.new(3.5, 5, 0.3), at(-3, 2.5, 0.2), RUST, METAL)
	put(Vector3.new(11, 0.3, 10), at(0, 6.3, 4.2) * CFrame.Angles(math.rad(-7), 0, 0), TIN, METAL, false)
	put(Vector3.new(2.4, 1.2, 1.6), at(2.6, 0.6, 6.5), WOOD, PLANKS) -- a crate
	put(Vector3.new(3.4, 0.5, 1.8), at(-2.2, 0.25, 6), Color3.fromRGB(80, 110, 150), PLASTIC) -- sleeping mat
end

-- Level 1, บ้านไม้: plank walls on short stilts, a gable roof, steps to the door.
local function woodHouse(put: Put)
	for _, x in { -4.6, 4.6 } do
		for _, z in { 0.5, 7.9 } do
			put(Vector3.new(0.8, 1.6, 0.8), at(x, 0.8, z), DARK_WOOD, PLANKS)
		end
	end
	put(Vector3.new(WIDTH, 0.4, DEPTH - 0.4), at(0, 1.8, DEPTH / 2), DARK_WOOD, PLANKS)
	put(Vector3.new(WIDTH, 5, 0.4), at(0, 4.5, DEPTH - 0.2), WOOD, PLANKS)
	for _, side in { -1, 1 } do
		put(Vector3.new(0.4, 5, DEPTH - 0.4), at(side * (WIDTH / 2 - 0.2), 4.5, DEPTH / 2), WOOD, PLANKS)
		put(Vector3.new(3.4, 5, 0.4), at(side * 3.3, 4.5, 0.2), WOOD, PLANKS)
	end
	put(Vector3.new(3.2, 1.2, 0.4), at(0, 6.4, 0.2), WOOD, PLANKS) -- over the door
	window(put, -3.3, 4.8, 0, 2, 1.6)
	window(put, 3.3, 4.8, 0, 2, 1.6)
	for i = 0, 2 do
		put(Vector3.new(3, 0.5, 0.8), at(0, 0.25 + i * 0.5, -1.4 + i * 0.6), DARK_WOOD, PLANKS)
	end
	gable(put, 7, WIDTH, DEPTH, RUST, PLANKS)
end

-- Level 2, ตึกแถว: two concrete floors, a metal shutter, a balcony and a red sign band.
local function shophouse(put: Put)
	put(Vector3.new(WIDTH, 12, DEPTH), at(0, 6, DEPTH / 2 + 0.3), CONCRETE, Enum.Material.Concrete)
	put(Vector3.new(6, 4.6, 0.3), at(0, 2.3, 0.1), TIN, Enum.Material.DiamondPlate) -- shutter, half up
	put(Vector3.new(6.4, 0.3, 0.6), at(0, 4.7, 0), DARK, PLASTIC)
	put(Vector3.new(WIDTH + 0.4, 1.4, 0.4), at(0, 5.8, 0), RED, PLASTIC) -- sign band
	put(Vector3.new(WIDTH + 0.4, 0.3, 0.5), at(0, 6.6, -0.05), GOLD, PLASTIC, false)
	put(Vector3.new(WIDTH, 0.4, 1.6), at(0, 7, -0.6), CONCRETE, Enum.Material.Concrete) -- balcony
	put(Vector3.new(WIDTH, 1, 0.2), at(0, 7.7, -1.3), DARK, PLASTIC, false)
	window(put, -2.6, 9.4, 0.15, 3, 2.4)
	window(put, 2.6, 9.4, 0.15, 3, 2.4)
	put(Vector3.new(WIDTH + 0.6, 0.6, DEPTH + 0.6), at(0, 12.3, DEPTH / 2 + 0.3), CREAM, PLASTIC)
	put(Vector3.new(1.2, 1.6, 1.6), at(3.4, 13.4, 5), WHITE, PLASTIC) -- water tank
end

-- Level 3, บ้านเดี่ยว: white walls, glass windows, a red gable roof and a little garden.
local function detachedHouse(put: Put)
	put(Vector3.new(WIDTH - 0.4, 9, DEPTH - 1), at(0, 4.5, DEPTH / 2 + 0.5), WHITE, PLASTIC)
	put(Vector3.new(2.2, 3.6, 0.3), at(0, 1.8, 0), DARK_WOOD, PLANKS) -- door
	put(Vector3.new(0.3, 0.3, 0.3), at(0.7, 1.8, -0.2), GOLD, Enum.Material.Neon, false)
	window(put, -3, 2.6, -0.05, 2.2, 2)
	window(put, 3, 2.6, -0.05, 2.2, 2)
	window(put, -2.4, 6.8, -0.05, 2.4, 2)
	window(put, 2.4, 6.8, -0.05, 2.4, 2)
	put(Vector3.new(WIDTH - 0.2, 0.3, 0.3), at(0, 4.7, -0.1), GOLD, PLASTIC, false)
	gable(put, 9, WIDTH - 0.4, DEPTH - 1, RED, PLASTIC)
	for _, x in { -4, 4 } do
		put(Vector3.new(1.6, 1.4, 1.6), at(x, 0.7, -0.9), GREEN, Enum.Material.Grass, false)
	end
end

-- Level 4, คฤหาสน์: three floors, gold trim, columns at the front, a stepped red roof.
local function mansion(put: Put)
	put(Vector3.new(WIDTH, 16, DEPTH - 1.6), at(0, 8, DEPTH / 2 + 0.8), CREAM, PLASTIC)
	for _, y in { 5.4, 10.8 } do
		put(Vector3.new(WIDTH + 0.4, 0.5, DEPTH - 1.2), at(0, y, DEPTH / 2 + 0.8), GOLD, PLASTIC)
	end
	for _, x in { -4.4, -1.5, 1.5, 4.4 } do
		put(Vector3.new(0.9, 10.6, 0.9), at(x, 5.3, -0.3), WHITE, Enum.Material.Marble)
	end
	put(Vector3.new(WIDTH + 0.4, 0.8, 2.2), at(0, 11, -0.3), WHITE, Enum.Material.Marble) -- portico roof
	put(Vector3.new(2.4, 4, 0.3), at(0, 2, 0.75), DARK_WOOD, PLANKS)
	for _, x in { -3, 3 } do
		window(put, x, 2.8, 0.7, 2, 2.4)
	end
	for _, y in { 8, 13.4 } do
		for _, x in { -3.3, 0, 3.3 } do
			window(put, x, y, 0.7, 2, 2.2)
		end
	end
	put(Vector3.new(WIDTH + 1, 0.8, DEPTH), at(0, 16.4, DEPTH / 2 + 0.8), RED, PLASTIC)
	put(Vector3.new(WIDTH - 2, 1.2, DEPTH - 3), at(0, 17.4, DEPTH / 2 + 0.8), RED, PLASTIC)
	put(Vector3.new(WIDTH - 5, 1.2, DEPTH - 5.5), at(0, 18.6, DEPTH / 2 + 0.8), GOLD, PLASTIC)
	local top = put(Vector3.new(0.8, 2.4, 0.8), at(0, 20.4, DEPTH / 2 + 0.8), GOLD, Enum.Material.Neon)
	top.Name = "MansionLamp"
	for i = 0, 1 do
		put(Vector3.new(WIDTH, 0.4, 0.8), at(0, 0.2 + i * 0.4, -1.6 + i * 0.6), WHITE, Enum.Material.Marble)
	end
end

local STYLES: { [number]: (Put) -> () } =
	{ [0] = shack, [1] = woodHouse, [2] = shophouse, [3] = detachedHouse, [4] = mansion }

-- `origin` is the plot's ground center. Returns the model and the sign part (for the prompt).
function HouseBuilder.build(level: number, origin: CFrame, ownerName: string, levelName: string): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "House"

	local function put(size: Vector3, pos: CFrame, color: Color3, material: Enum.Material?, collide: boolean?): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.Size = size
		p.CFrame = origin * pos
		p.Color = color
		p.Material = material or PLASTIC
		p.CanCollide = collide ~= false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	STYLES[math.clamp(level, 0, 4)](put)

	-- Sign by the door: a post and a small red board with the owner's name.
	put(Vector3.new(0.4, 4, 0.4), HouseBuilder.SIGN * CFrame.new(0, 2, 0), WOOD, PLANKS)
	local board = put(Vector3.new(3.4, 1.8, 0.3), HouseBuilder.SIGN * CFrame.new(0, 3.6, 0), RED, PLASTIC)
	board.Name = "HouseSign"
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.CanvasSize = Vector2.new(220, 116)
		gui.Parent = board
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.BuilderSansBold
		label.TextScaled = true
		label.TextWrapped = true
		label.TextColor3 = GOLD
		label.Text = "🏠 " .. levelName .. "\n" .. ownerName
		label.Parent = gui
	end
	model.PrimaryPart = board
	return model, board
end

-- Scaffolding around the house during the construction scene.
function HouseBuilder.scaffold(origin: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "HouseScaffold"
	local function pole(size: Vector3, pos: CFrame): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.Size = size
		p.CFrame = origin * pos
		p.Color = WOOD
		p.Material = PLANKS
		p.Parent = model
		return p
	end
	for _, x in { -WIDTH / 2 - 0.5, WIDTH / 2 + 0.5 } do
		for _, z in { -0.5, DEPTH + 0.5 } do
			pole(Vector3.new(0.4, 12, 0.4), at(x, 6, z))
		end
	end
	for _, y in { 3, 7, 11 } do
		local plank = pole(Vector3.new(WIDTH + 1.4, 0.3, 1), at(0, y, -0.5))
		local dust = Instance.new("ParticleEmitter")
		dust.Color = ColorSequence.new(Color3.fromRGB(200, 180, 150))
		dust.Size = NumberSequence.new(2)
		dust.Transparency = NumberSequence.new(0.6, 1)
		dust.Rate = 12
		dust.Lifetime = NumberRange.new(0.6, 1.2)
		dust.Speed = NumberRange.new(2, 5)
		dust.SpreadAngle = Vector2.new(180, 180)
		dust.Parent = plank
	end
	return model
end

return HouseBuilder
