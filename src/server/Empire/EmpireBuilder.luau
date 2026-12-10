--!strict
-- Builds what stands on a player's plot, in code (blocky cartoon style, like VehicleBuilder).
-- Positions are studs relative to the plot's ground center; -Z is the street side.
--
-- Every plot: the board (opens the empire window), the parking pad (calls the vehicle) and a name
-- sign. Level 1+ adds the loading bay. The building takes the back half of the plot.

local EmpireBuilder = {}

local RED = Color3.fromRGB(150, 22, 28)
local GOLD = Color3.fromRGB(226, 179, 60)
local WHITE = Color3.fromRGB(250, 245, 235)
local DARK = Color3.fromRGB(55, 55, 60)
local TIN = Color3.fromRGB(150, 155, 160)
local RUST = Color3.fromRGB(150, 95, 65)
local WOOD = Color3.fromRGB(130, 90, 55)

local PLASTIC = Enum.Material.SmoothPlastic
local METAL = Enum.Material.CorrodedMetal
local PLANKS = Enum.Material.WoodPlanks

type Put = (size: Vector3, pos: CFrame, color: Color3, material: Enum.Material?, collide: boolean?) -> Part

-- Parking pad and loading bay centers, for distance checks.
EmpireBuilder.PAD = CFrame.new(-3, 0, -13)
EmpireBuilder.BAY = CFrame.new(0, 0, -2)

local function text(gui: SurfaceGui | BillboardGui, message: string, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.BuilderSansBold
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = message
	label.Parent = gui
	return label
end

local function shack(put: Put)
	for _, x in { -5, 5 } do
		for _, z in { 5, 13 } do
			put(Vector3.new(0.6, 6, 0.6), CFrame.new(x, 3, z), WOOD, PLANKS)
		end
	end
	put(Vector3.new(11, 5, 0.4), CFrame.new(0, 2.5, 13.2), TIN, METAL)
	put(Vector3.new(0.4, 5, 8), CFrame.new(-5.4, 2.5, 9), RUST, METAL)
	put(Vector3.new(13, 0.3, 11), CFrame.new(0, 6.4, 9) * CFrame.Angles(math.rad(-8), 0, 0), TIN, METAL, false)
	put(Vector3.new(3, 1.4, 2), CFrame.new(2, 0.7, 11), WOOD, PLANKS)
end

local function fence(put: Put, color: Color3)
	for _, x in { -19, 19 } do
		put(Vector3.new(0.5, 3.5, 22), CFrame.new(x, 1.75, 8), color, METAL)
	end
	put(Vector3.new(38, 3.5, 0.5), CFrame.new(0, 1.75, 19), color, METAL)
end

local function yard(put: Put)
	fence(put, TIN)
	-- Weighing shed.
	for _, x in { -14, -4 } do
		for _, z in { 6, 14 } do
			put(Vector3.new(0.8, 7, 0.8), CFrame.new(x, 3.5, z), RED, PLASTIC)
		end
	end
	put(Vector3.new(14, 0.5, 12), CFrame.new(-9, 7.2, 10), RED, PLASTIC, false)
	put(Vector3.new(14.4, 0.3, 0.6), CFrame.new(-9, 7.3, 4), GOLD, PLASTIC, false)
	put(Vector3.new(8, 2.6, 2), CFrame.new(-9, 1.3, 7), WOOD, PLANKS)
	-- Sorted scrap heaps.
	for i, color in { RUST, Color3.fromRGB(150, 180, 200), Color3.fromRGB(190, 160, 110) } do
		local x = 2 + i * 4
		put(Vector3.new(3.4, 1.6, 3.4), CFrame.new(x, 0.8, 14) * CFrame.Angles(0, i, 0), color, Enum.Material.Ground)
		put(Vector3.new(2, 1.4, 2), CFrame.new(x, 2.2, 14) * CFrame.Angles(0, i * 2, 0), color, Enum.Material.Ground)
	end
end

-- Walls with a wide doorway toward the street, and a stepped gold-trimmed roof.
local function hall(put: Put, height: number, wall: Color3)
	put(Vector3.new(34, height, 0.8), CFrame.new(0, height / 2, 18.5), wall, PLASTIC)
	for _, side in { -1, 1 } do
		put(Vector3.new(0.8, height, 14), CFrame.new(side * 16.6, height / 2, 11.5), wall, PLASTIC)
		put(Vector3.new(9, height, 0.8), CFrame.new(side * 12.5, height / 2, 4.5), wall, PLASTIC)
	end
	put(Vector3.new(16, 2, 0.8), CFrame.new(0, height - 1, 4.5), wall, PLASTIC) -- lintel
	put(Vector3.new(36, 0.8, 16), CFrame.new(0, height + 0.4, 11.5), RED, PLASTIC)
	put(Vector3.new(36.4, 0.4, 16.4), CFrame.new(0, height + 0.9, 11.5), GOLD, PLASTIC)
	put(Vector3.new(26, 1.2, 11), CFrame.new(0, height + 1.6, 11.5), RED, PLASTIC)
	put(Vector3.new(14, 1.2, 6), CFrame.new(0, height + 2.8, 11.5), RED, PLASTIC)
end

local function warehouse(put: Put)
	fence(put, RED)
	hall(put, 9, WHITE)
	for i = 0, 2 do
		put(Vector3.new(3, 3, 3), CFrame.new(-13 + i * 3.4, 1.5, 15), WOOD, PLANKS)
	end
	put(Vector3.new(3, 3, 3), CFrame.new(-11.3, 4.5, 15) * CFrame.Angles(0, 0.3, 0), WOOD, PLANKS)
end

local function smoke(chimney: Part)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, chimney.Size.Y / 2, 0)
	top.Parent = chimney
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(235, 235, 235))
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	emitter.Rate = 4
	emitter.Lifetime = NumberRange.new(2, 3)
	emitter.Speed = NumberRange.new(3, 4)
	emitter.Parent = top
end

local function factory(put: Put)
	fence(put, RED)
	hall(put, 12, Color3.fromRGB(235, 225, 205))
	for _, x in { 8, 13 } do
		local chimney = put(Vector3.new(2.4, 14, 2.4), CFrame.new(x, 19, 15), RUST, Enum.Material.Brick)
		put(Vector3.new(2.8, 0.8, 2.8), CFrame.new(x, 25.6, 15), GOLD, PLASTIC)
		smoke(chimney)
	end
	-- The recycling machine, seen through the doorway.
	put(Vector3.new(9, 4, 5), CFrame.new(0, 2, 14), DARK, Enum.Material.DiamondPlate)
	put(Vector3.new(3, 3, 3), CFrame.new(-2, 5.5, 14), RED, PLASTIC)
	put(Vector3.new(12, 0.6, 2), CFrame.new(0, 1, 9.5), DARK, PLASTIC)
	local lamp = put(Vector3.new(1, 1, 1), CFrame.new(3, 4.5, 12.5), GOLD, Enum.Material.Neon)
	lamp.Name = "MachineLamp"
end

-- Level 4: a taller factory with a silo on each side.
local function megaFactory(put: Put)
	factory(put)
	for _, side in { -1, 1 } do
		local silo =
			put(Vector3.new(16, 5, 5), CFrame.new(side * 14.5, 20, 8) * CFrame.Angles(0, 0, math.rad(90)), TIN, PLASTIC)
		silo.Shape = Enum.PartType.Cylinder
		put(Vector3.new(5.4, 0.8, 5.4), CFrame.new(side * 14.5, 28, 8), RED, PLASTIC)
	end
	put(Vector3.new(16, 3, 0.6), CFrame.new(0, 15, 5), RED, PLASTIC)
	put(Vector3.new(14, 2, 0.8), CFrame.new(0, 15, 5), GOLD, Enum.Material.Neon)
end

-- Level 5: the tycoon's tower, red and white floors with gold roofs.
local function tower(put: Put)
	fence(put, GOLD)
	hall(put, 12, WHITE)
	local y = 15
	for floor = 1, 4 do
		local w = 26 - floor * 4
		local d = 13 - floor * 1.6
		put(Vector3.new(w, 7, d), CFrame.new(0, y + 3.5, 11.5), if floor % 2 == 1 then WHITE else RED, PLASTIC)
		put(
			Vector3.new(w - 2, 3, d + 0.2),
			CFrame.new(0, y + 3.5, 11.5),
			Color3.fromRGB(160, 205, 235),
			Enum.Material.Glass
		)
		put(Vector3.new(w + 4, 0.8, d + 4), CFrame.new(0, y + 7.2, 11.5), GOLD, PLASTIC)
		y += 7.6
	end
	local spire = put(Vector3.new(1.6, 9, 1.6), CFrame.new(0, y + 4.5, 11.5), GOLD, Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 40
	light.Brightness = 3
	light.Parent = spire
	for _, side in { -1, 1 } do
		put(Vector3.new(2, 10, 2), CFrame.new(side * 7, 5, 3.2), GOLD, PLASTIC)
	end
end

local BUILDINGS: { [number]: (Put) -> () } =
	{ [0] = shack, [1] = yard, [2] = warehouse, [3] = factory, [4] = megaFactory, [5] = tower }

-- `origin` is the plot's ground center. Parent the result after setting its attributes.
function EmpireBuilder.build(level: number, origin: CFrame, ownerName: string, levelName: string): Model
	local model = Instance.new("Model")
	model.Name = "Empire"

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

	local building = BUILDINGS[math.clamp(level, 0, 5)]
	building(put)

	-- Parking pad: thin and walk-through, so vehicles roll over it.
	local pad = put(Vector3.new(34, 0.1, 11), EmpireBuilder.PAD * CFrame.new(0, 0.06, 0), DARK, PLASTIC, false)
	pad.Name = "ParkingPad"
	for _, z in { -5.2, 5.2 } do
		put(Vector3.new(34, 0.12, 0.5), EmpireBuilder.PAD * CFrame.new(0, 0.07, z), GOLD, PLASTIC, false)
	end

	-- The button that calls the vehicle stands past the end of the pad, clear of where it parks.
	put(Vector3.new(0.6, 3, 0.6), CFrame.new(17, 1.5, -10), DARK)
	local post = put(Vector3.new(1.4, 1.4, 1.4), CFrame.new(17, 3.5, -10), GOLD, Enum.Material.Neon)
	post.Name = "SummonPost"

	if level >= 1 then
		local bay = put(Vector3.new(10, 0.1, 6), EmpireBuilder.BAY * CFrame.new(0, 0.06, 0), GOLD, PLASTIC, false)
		bay.Name = "LoadingBay"
		put(Vector3.new(9, 0.12, 5), EmpireBuilder.BAY * CFrame.new(0, 0.07, 0), RED, PLASTIC, false)
	end

	-- Board: two posts and a gold-framed panel facing the street.
	for _, x in { 13.5, 18.5 } do
		put(Vector3.new(0.5, 5, 0.5), CFrame.new(x, 2.5, -17), WOOD, PLANKS)
	end
	put(Vector3.new(6, 3.4, 0.4), CFrame.new(16, 4, -17), GOLD)
	local board = put(Vector3.new(5.6, 3, 0.6), CFrame.new(16, 4, -17), RED)
	board.Name = "EmpireBoard"
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.CanvasSize = Vector2.new(280, 150)
		gui.Parent = board
		text(gui, ownerName .. "\n" .. levelName, GOLD).TextWrapped = true
	end

	local sign = Instance.new("BillboardGui")
	sign.Name = "EmpireSign"
	sign.Size = UDim2.fromScale(22, 5)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 8, 0)
	sign.MaxDistance = 400
	sign.Adornee = board
	sign.Parent = board
	local label = text(sign, string.format("%s\n%s", ownerName, levelName), GOLD)
	label.TextStrokeTransparency = 0.2

	return model
end

-- Scaffolding shown while a new level is being built.
function EmpireBuilder.scaffold(origin: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "EmpireScaffold"
	for _, x in { -14, -5, 5, 14 } do
		for _, z in { 5, 17 } do
			local pole = Instance.new("Part")
			pole.Anchored = true
			pole.CanCollide = false
			pole.Size = Vector3.new(0.5, 11, 0.5)
			pole.CFrame = origin * CFrame.new(x, 5.5, z)
			pole.Color = WOOD
			pole.Material = PLANKS
			pole.Parent = model
		end
	end
	for _, y in { 4, 8 } do
		for _, z in { 5, 17 } do
			local plank = Instance.new("Part")
			plank.Anchored = true
			plank.CanCollide = false
			plank.Size = Vector3.new(30, 0.4, 1.4)
			plank.CFrame = origin * CFrame.new(0, y, z)
			plank.Color = WOOD
			plank.Material = PLANKS
			plank.Parent = model
			local dust = Instance.new("ParticleEmitter")
			dust.Color = ColorSequence.new(Color3.fromRGB(200, 180, 150))
			dust.Size = NumberSequence.new(3)
			dust.Transparency = NumberSequence.new(0.6, 1)
			dust.Rate = 25
			dust.Lifetime = NumberRange.new(0.6, 1.2)
			dust.Speed = NumberRange.new(2, 6)
			dust.SpreadAngle = Vector2.new(180, 180)
			dust.Parent = plank
		end
	end
	return model
end

-- A worker: red vest, straw hat. Anchored; each client walks it around (EmpireController).
function EmpireBuilder.worker(): Model
	local model = Instance.new("Model")
	model.Name = "EmpireWorker"
	local function add(size: Vector3, y: number, color: Color3): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Size = size
		p.CFrame = CFrame.new(0, y, 0)
		p.Color = color
		p.Material = PLASTIC
		p.Parent = model
		return p
	end
	local root = add(Vector3.new(2, 2, 1), 3, RED)
	root.Name = "Body"
	add(Vector3.new(0.8, 2, 0.9), 1, DARK).CFrame = CFrame.new(-0.5, 1, 0)
	add(Vector3.new(0.8, 2, 0.9), 1, DARK).CFrame = CFrame.new(0.5, 1, 0)
	add(Vector3.new(2.1, 0.3, 1.1), 3.4, GOLD) -- vest stripe
	add(Vector3.new(1.2, 1.2, 1.2), 4.6, Color3.fromRGB(225, 175, 130))
	add(Vector3.new(2.4, 0.3, 2.4), 5.2, Color3.fromRGB(230, 200, 120)) -- hat brim
	add(Vector3.new(1.2, 0.6, 1.2), 5.6, Color3.fromRGB(230, 200, 120))
	model.PrimaryPart = root
	return model
end

return EmpireBuilder
