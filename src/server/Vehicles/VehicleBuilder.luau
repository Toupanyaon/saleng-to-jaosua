--!strict
-- Builds each vehicle tier from simple parts, in code (blocky cartoon style).
--
-- Layout of every model:
--   Chassis      the one physics body: collides, low friction, holds the drive constraints
--   DriverSeat   VehicleSeat (CanTouch off: you get in with the prompt, not by bumping it)
--   PassengerSeat  seats for friends (also prompt only)
--   CargoPile    grows with how full the vehicle is (VehicleBuilder.setPile)
--   everything else is decoration welded to the chassis (massless)
--
-- Positions in the specs are studs relative to the chassis center; -Z is the front.
-- The chassis bottom sits on the ground, so wheels are placed with their bottom at that level.

export type Role = "paint" | "dark" | "metal" | "glass" | "light" | "gold"

-- How the paint parts look. pattern "thai" adds ornaments, "map" an old treasure map (R3 S4);
-- patternColor (default gold) and patternFade (0 solid .. 1 invisible) change how they're drawn.
export type Paint = {
	color: Color3,
	material: Enum.Material?,
	reflectance: number?,
	pattern: string?,
	patternColor: Color3?,
	patternFade: number?,
}

type PartSpec = { size: Vector3, pos: Vector3, role: Role, collide: boolean? }
type WheelSpec = { x: number, z: number, radius: number, width: number }
type PassengerSpec = { pos: Vector3, back: boolean? } -- back: sits facing backwards
type Spec = {
	chassis: Vector3,
	parts: { PartSpec },
	wheels: { WheelSpec },
	seat: Vector3,
	passengers: { PassengerSpec }?, -- as many as Config/Upgrades passengerSeats
	bedCenter: Vector3, -- floor center of the cargo area
	bedSize: Vector2, -- cargo area footprint (X, Z)
	bedMaxHeight: number,
}

local COLORS: { [Role]: Color3 } = {
	dark = Color3.fromRGB(45, 45, 50),
	metal = Color3.fromRGB(175, 175, 180),
	glass = Color3.fromRGB(160, 205, 235),
	light = Color3.fromRGB(255, 240, 190),
	gold = Color3.fromRGB(226, 179, 60),
	paint = Color3.new(1, 1, 1), -- replaced by the player's paint
}
local WHEEL_COLOR = Color3.fromRGB(25, 25, 28)
local PILE_COLOR = Color3.fromRGB(140, 110, 75)

local function P(
	sx: number,
	sy: number,
	sz: number,
	x: number,
	y: number,
	z: number,
	role: Role,
	collide: boolean?
): PartSpec
	return { size = Vector3.new(sx, sy, sz), pos = Vector3.new(x, y, z), role = role, collide = collide }
end

local function W(x: number, z: number, radius: number, width: number): WheelSpec
	return { x = x, z = z, radius = radius, width = width }
end

-- Two seats on top of the tailgate, facing backwards.
local function tailgate(x: number, y: number, z: number): { PassengerSpec }
	return { { pos = Vector3.new(-x, y, z), back = true }, { pos = Vector3.new(x, y, z), back = true } }
end

local SPECS: { [string]: Spec } = {
	-- ซาเล้งถีบ: pedal tricycle, cargo box in front, rider behind.
	saleng = {
		chassis = Vector3.new(4, 0.8, 8),
		parts = {
			P(4, 2, 0.3, 0, 1.4, -3.6, "paint", true), -- box front
			P(0.3, 2, 4, -1.85, 1.4, -1.6, "paint", true), -- box left
			P(0.3, 2, 4, 1.85, 1.4, -1.6, "paint", true), -- box right
			P(4, 1.2, 0.3, 0, 1, 0.4, "paint", true), -- box back
			P(0.3, 2.4, 0.3, 0, 1.6, 1.4, "metal"), -- handlebar post
			P(2.2, 0.25, 0.25, 0, 2.8, 1.4, "metal"), -- handlebar
			P(0.4, 0.4, 3, 0, 0.8, 2.6, "dark"), -- frame to rear wheel
		},
		wheels = { W(-1.9, -1.6, 1, 0.4), W(1.9, -1.6, 1, 0.4), W(0, 3.3, 1, 0.4) },
		seat = Vector3.new(0, 1.3, 2.4),
		bedCenter = Vector3.new(0, 0.4, -1.6),
		bedSize = Vector2.new(3.2, 3.4),
		bedMaxHeight = 3,
	},
	-- ซาเล้งเครื่อง: motorbike on the left, sidecar cart on the right.
	motorSaleng = {
		chassis = Vector3.new(6, 0.8, 7),
		parts = {
			P(1.2, 1.4, 4, -1.6, 1.1, 0, "paint", true), -- bike body
			P(1, 0.4, 1.8, -1.6, 2, 0.8, "dark"), -- bike seat cushion
			P(0.3, 1.6, 0.3, -1.6, 2.2, -1.7, "metal"), -- fork
			P(2, 0.25, 0.25, -1.6, 3, -1.7, "metal"), -- handlebar
			P(0.6, 0.5, 0.3, -1.6, 2.1, -2.1, "light"), -- headlight
			P(0.3, 1.6, 5, 2.85, 1.2, 0, "paint", true), -- sidecar outer wall
			P(3, 1.6, 0.3, 1.35, 1.2, -2.35, "paint", true), -- sidecar front
			P(3, 1.6, 0.3, 1.35, 1.2, 2.35, "paint", true), -- sidecar back
		},
		wheels = { W(-1.6, -2.4, 1.1, 0.5), W(-1.6, 2.4, 1.1, 0.5), W(3.1, 0, 0.9, 0.5) },
		seat = Vector3.new(-1.6, 1.7, 0.8),
		passengers = { { pos = Vector3.new(-1.6, 1.9, 2.3) } },
		bedCenter = Vector3.new(1.35, 0.4, 0),
		bedSize = Vector2.new(2.6, 4.4),
		bedMaxHeight = 2.8,
	},
	-- กระบะ: pickup truck.
	pickup = {
		chassis = Vector3.new(6, 1.4, 13),
		parts = {
			P(6, 1.4, 2, 0, 1.4, -5.5, "paint", true), -- hood
			P(6, 3, 4, 0, 2.2, -2.5, "paint", true), -- cab
			P(5.4, 1.5, 0.2, 0, 2.9, -4.55, "glass"), -- windshield
			P(0.2, 1.4, 2.6, -3.05, 2.9, -2.6, "glass"), -- left window
			P(0.2, 1.4, 2.6, 3.05, 2.9, -2.6, "glass"), -- right window
			P(0.4, 1.6, 6, -2.8, 1.5, 3.3, "paint", true), -- bed left
			P(0.4, 1.6, 6, 2.8, 1.5, 3.3, "paint", true), -- bed right
			P(6, 1.6, 0.4, 0, 1.5, 6.3, "paint", true), -- tailgate
			P(6.2, 0.6, 0.5, 0, 0.6, -6.6, "dark", true), -- front bumper
			P(1, 0.6, 0.2, -2.2, 1.6, -6.55, "light"), -- headlight L
			P(1, 0.6, 0.2, 2.2, 1.6, -6.55, "light"), -- headlight R
		},
		wheels = { W(-3.1, -4.5, 1.3, 0.8), W(3.1, -4.5, 1.3, 0.8), W(-3.1, 4, 1.3, 0.8), W(3.1, 4, 1.3, 0.8) },
		seat = Vector3.new(-1.3, 1.4, -2.2),
		passengers = tailgate(1.4, 2.5, 6.3),
		bedCenter = Vector3.new(0, 0.7, 3.3),
		bedSize = Vector2.new(5, 5.6),
		bedMaxHeight = 4,
	},
	-- หกล้อ: medium truck with a box bed.
	sixWheeler = {
		chassis = Vector3.new(7, 1.6, 18),
		parts = {
			P(7, 4, 4.5, 0, 2.8, -6.75, "paint", true), -- cab
			P(6.4, 1.8, 0.2, 0, 3.6, -9.05, "glass"), -- windshield
			P(0.2, 1.6, 2.8, -3.55, 3.6, -6.8, "glass"),
			P(0.2, 1.6, 2.8, 3.55, 3.6, -6.8, "glass"),
			P(0.4, 3, 12.6, -3.3, 2.3, 2.5, "paint", true), -- bed left
			P(0.4, 3, 12.6, 3.3, 2.3, 2.5, "paint", true), -- bed right
			P(7, 3, 0.4, 0, 2.3, 8.8, "paint", true), -- bed back
			P(7, 3, 0.4, 0, 2.3, -4.2, "dark", true), -- bed front
			P(7.2, 0.7, 0.5, 0, 0.7, -9.2, "dark", true), -- bumper
			P(1.2, 0.7, 0.2, -2.6, 1.9, -9.1, "light"),
			P(1.2, 0.7, 0.2, 2.6, 1.9, -9.1, "light"),
		},
		wheels = {
			W(-3.5, -6.5, 1.5, 0.9),
			W(3.5, -6.5, 1.5, 0.9),
			W(-3.5, 3.5, 1.5, 0.9),
			W(3.5, 3.5, 1.5, 0.9),
			W(-3.5, 6.6, 1.5, 0.9),
			W(3.5, 6.6, 1.5, 0.9),
		},
		seat = Vector3.new(-1.5, 1.6, -6.5),
		passengers = tailgate(1.7, 4, 8.8),
		bedCenter = Vector3.new(0, 0.8, 2.3),
		bedSize = Vector2.new(6, 12.4),
		bedMaxHeight = 5.5,
	},
	-- รถเฮี๊ยบ: six-wheeler with a folding crane behind the cab.
	craneTruck = {
		chassis = Vector3.new(7.5, 1.6, 21),
		parts = {
			P(7.5, 4.2, 4.6, 0, 2.9, -8.2, "paint", true), -- cab
			P(6.8, 1.9, 0.2, 0, 3.8, -10.55, "glass"), -- windshield
			P(0.2, 1.7, 2.8, -3.8, 3.8, -8.3, "glass"),
			P(0.2, 1.7, 2.8, 3.8, 3.8, -8.3, "glass"),
			P(1.6, 6, 1.6, 0, 3.8, -4.6, "metal", true), -- crane column
			P(1, 1, 11, 0, 7.2, 0.2, "gold"), -- crane boom, over the bed
			P(0.2, 2, 0.2, 0, 5.8, 5.3, "dark"), -- cable
			P(0.8, 0.8, 0.8, 0, 4.6, 5.3, "metal"), -- hook
			P(0.4, 3, 13.4, -3.55, 2.3, 3.6, "paint", true), -- bed left
			P(0.4, 3, 13.4, 3.55, 2.3, 3.6, "paint", true), -- bed right
			P(7.5, 3, 0.4, 0, 2.3, 10.2, "paint", true), -- bed back
			P(7.5, 3, 0.4, 0, 2.3, -3.2, "dark", true), -- bed front
			P(7.7, 0.8, 0.6, 0, 0.8, -10.7, "dark", true), -- bumper
			P(1.3, 0.8, 0.2, -2.8, 2, -10.55, "light"),
			P(1.3, 0.8, 0.2, 2.8, 2, -10.55, "light"),
		},
		wheels = {
			W(-3.75, -7.6, 1.5, 0.9),
			W(3.75, -7.6, 1.5, 0.9),
			W(-3.75, 4.6, 1.5, 0.9),
			W(3.75, 4.6, 1.5, 0.9),
			W(-3.75, 7.8, 1.5, 0.9),
			W(3.75, 7.8, 1.5, 0.9),
		},
		seat = Vector3.new(-1.6, 1.7, -8),
		passengers = tailgate(1.8, 4, 10.2),
		bedCenter = Vector3.new(0, 0.8, 3.6),
		bedSize = Vector2.new(6.6, 13),
		bedMaxHeight = 4,
	},
	-- รถพ่วง: ten-wheeler pulling a second box (one rigid body, so it drives like the others).
	trailerTruck = {
		chassis = Vector3.new(8, 1.8, 30),
		parts = {
			P(8, 5, 5, 0, 3.4, -12.5, "paint", true), -- cab
			P(7.2, 2.2, 0.2, 0, 4.5, -15.05, "glass"), -- windshield
			P(0.2, 1.9, 3, -4.05, 4.5, -12.6, "glass"),
			P(0.2, 1.9, 3, 4.05, 4.5, -12.6, "glass"),
			P(8, 1, 4, 0, 6.4, -12, "paint"), -- roof deflector
			P(0.4, 4.2, 10.6, -3.8, 3, -4, "paint", true), -- front box left
			P(0.4, 4.2, 10.6, 3.8, 3, -4, "paint", true), -- front box right
			P(8, 4.2, 0.4, 0, 3, -9.3, "dark", true),
			P(8, 4.2, 0.4, 0, 3, 1.2, "dark", true),
			P(0.4, 4.2, 12, -3.8, 3, 8.8, "paint", true), -- rear box left
			P(0.4, 4.2, 12, 3.8, 3, 8.8, "paint", true), -- rear box right
			P(8, 4.2, 0.4, 0, 3, 2.8, "dark", true),
			P(8, 4.2, 0.4, 0, 3, 14.8, "paint", true),
			P(8.2, 0.9, 0.6, 0, 0.8, -15.3, "dark", true), -- bumper
			P(1.4, 0.9, 0.2, -3, 2.3, -15.15, "light"),
			P(1.4, 0.9, 0.2, 3, 2.3, -15.15, "light"),
			P(0.6, 4, 0.6, -3.4, 6, -9.8, "metal"), -- exhaust stacks
			P(0.6, 4, 0.6, 3.4, 6, -9.8, "metal"),
		},
		wheels = {
			W(-4, -12, 1.6, 1),
			W(4, -12, 1.6, 1),
			W(-4, -3.2, 1.6, 1),
			W(4, -3.2, 1.6, 1),
			W(-4, 0, 1.6, 1),
			W(4, 0, 1.6, 1),
			W(-4, 5.6, 1.6, 1),
			W(4, 5.6, 1.6, 1),
			W(-4, 9.4, 1.6, 1),
			W(4, 9.4, 1.6, 1),
			W(-4, 12.6, 1.6, 1),
			W(4, 12.6, 1.6, 1),
		},
		seat = Vector3.new(-1.8, 2, -12.3),
		passengers = tailgate(2, 5.3, 14.8),
		bedCenter = Vector3.new(0, 0.9, 2.8),
		bedSize = Vector2.new(7, 23.4),
		bedMaxHeight = 6.5,
	},
	-- รถเจ้าสัว: the last truck of version 1, gold from bumper to bed.
	jaosuaTruck = {
		chassis = Vector3.new(8.5, 1.8, 32),
		parts = {
			P(8.5, 5.6, 6, 0, 3.7, -13, "paint", true), -- cab
			P(8.7, 0.5, 6.2, 0, 6.7, -13, "gold"), -- roof trim
			P(3.4, 1.2, 3, 0, 7.5, -13, "paint"), -- roof crown
			P(1.6, 1, 1.6, 0, 8.6, -13, "gold"),
			P(7.6, 2.4, 0.2, 0, 4.8, -16.05, "glass"), -- windshield
			P(0.2, 2, 3.4, -4.3, 4.8, -13, "glass"),
			P(0.2, 2, 3.4, 4.3, 4.8, -13, "glass"),
			P(5, 1.8, 0.3, 0, 2.4, -16.1, "gold"), -- grille
			P(0.4, 4.6, 24.6, -4.05, 3.2, 3, "paint", true), -- bed left
			P(0.4, 4.6, 24.6, 4.05, 3.2, 3, "paint", true), -- bed right
			P(0.6, 0.5, 24.8, -4.05, 5.7, 3, "gold"),
			P(0.6, 0.5, 24.8, 4.05, 5.7, 3, "gold"),
			P(0.5, 0.5, 24.8, -4.1, 2, 3, "gold"),
			P(0.5, 0.5, 24.8, 4.1, 2, 3, "gold"),
			P(8.5, 4.6, 0.4, 0, 3.2, 15.4, "paint", true),
			P(8.5, 4.6, 0.4, 0, 3.2, -9.4, "dark", true),
			P(8.7, 1, 0.7, 0, 0.9, -16.3, "gold", true), -- bumper
			P(1.6, 1, 0.2, -3.2, 2.4, -16.15, "light"),
			P(1.6, 1, 0.2, 3.2, 2.4, -16.15, "light"),
			P(0.7, 5, 0.7, -3.6, 6.5, -9.8, "gold"), -- exhaust stacks
			P(0.7, 5, 0.7, 3.6, 6.5, -9.8, "gold"),
		},
		wheels = {
			W(-4.2, -12.6, 1.7, 1),
			W(4.2, -12.6, 1.7, 1),
			W(-4.2, -5, 1.7, 1),
			W(4.2, -5, 1.7, 1),
			W(-4.2, -1.4, 1.7, 1),
			W(4.2, -1.4, 1.7, 1),
			W(-4.2, 5, 1.7, 1),
			W(4.2, 5, 1.7, 1),
			W(-4.2, 8.6, 1.7, 1),
			W(4.2, 8.6, 1.7, 1),
			W(-4.2, 12.2, 1.7, 1),
			W(4.2, 12.2, 1.7, 1),
		},
		seat = Vector3.new(-1.9, 2.2, -12.8),
		passengers = tailgate(2, 5.7, 15.4),
		bedCenter = Vector3.new(0, 0.9, 3),
		bedSize = Vector2.new(7.4, 24),
		bedMaxHeight = 7,
	},
	-- สิบล้อ: big ten-wheel truck.
	tenWheeler = {
		chassis = Vector3.new(8, 1.8, 26),
		parts = {
			P(8, 4.6, 5, 0, 3.2, -10.5, "paint", true), -- cab
			P(7.2, 2, 0.2, 0, 4.2, -13.05, "glass"), -- windshield
			P(0.2, 1.8, 3, -4.05, 4.2, -10.6, "glass"),
			P(0.2, 1.8, 3, 4.05, 4.2, -10.6, "glass"),
			P(0.4, 3.4, 19.6, -3.8, 2.6, 2.6, "paint", true), -- bed left
			P(0.4, 3.4, 19.6, 3.8, 2.6, 2.6, "paint", true), -- bed right
			P(8, 3.4, 0.4, 0, 2.6, 12.8, "paint", true), -- bed back
			P(8, 3.4, 0.4, 0, 2.6, -7.6, "dark", true), -- bed front
			P(8.2, 0.8, 0.6, 0, 0.8, -13.3, "dark", true), -- bumper
			P(1.4, 0.8, 0.2, -3, 2.2, -13.15, "light"),
			P(1.4, 0.8, 0.2, 3, 2.2, -13.15, "light"),
			P(0.6, 3, 0.6, 3.4, 5.6, -8.4, "metal"), -- exhaust stack
		},
		wheels = {
			W(-4, -10, 1.6, 1),
			W(4, -10, 1.6, 1),
			W(-4, 1, 1.6, 1),
			W(4, 1, 1.6, 1),
			W(-4, 4.2, 1.6, 1),
			W(4, 4.2, 1.6, 1),
			W(-4, 7.4, 1.6, 1),
			W(4, 7.4, 1.6, 1),
			W(-4, 10.6, 1.6, 1),
			W(4, 10.6, 1.6, 1),
		},
		seat = Vector3.new(-1.8, 1.9, -10.3),
		passengers = tailgate(2, 4.5, 12.8),
		bedCenter = Vector3.new(0, 0.9, 2.6),
		bedSize = Vector2.new(7, 19.6),
		bedMaxHeight = 6,
	},
}

local VehicleBuilder = {}

function VehicleBuilder.hasSpec(vehicleId: string): boolean
	return SPECS[vehicleId] ~= nil
end

local function weldTo(chassis: BasePart, part: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = chassis
	weld.Part1 = part
	weld.Parent = part
end

local function decoration(model: Model, chassis: BasePart, size: Vector3, offset: CFrame): Part
	local part = Instance.new("Part")
	part.Size = size
	part.CFrame = chassis.CFrame * offset
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = model
	weldTo(chassis, part)
	return part
end

-- Builds the model at `pivot` (chassis center). Unknown ids fall back to the first tier.
function VehicleBuilder.build(vehicleId: string, paint: Paint, pivot: CFrame): Model
	local spec = SPECS[vehicleId] or SPECS.saleng

	local model = Instance.new("Model")
	model.Name = "Vehicle_" .. vehicleId

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = spec.chassis
	chassis.CFrame = pivot
	chassis.Color = COLORS.dark
	chassis.Material = Enum.Material.SmoothPlastic
	chassis.TopSurface = Enum.SurfaceType.Smooth
	chassis.BottomSurface = Enum.SurfaceType.Smooth
	-- Low friction so the drive constraint slides it; elasticity 0 so bumps don't bounce.
	chassis.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.05, 0, 100, 1)
	chassis.Parent = model
	model.PrimaryPart = chassis

	for _, spec_ in spec.parts do
		local part = decoration(model, chassis, spec_.size, CFrame.new(spec_.pos))
		part.CanCollide = spec_.collide == true
		if spec_.role == "paint" then
			part.Name = "Paint" -- colored by repaint
		elseif spec_.role == "glass" then
			part.Color = COLORS.glass
			part.Transparency = 0.45
			part.Material = Enum.Material.Glass
		elseif spec_.role == "light" then
			part.Color = COLORS.light
			part.Material = Enum.Material.Neon
		else
			part.Color = COLORS[spec_.role]
		end
	end

	local bottom = -spec.chassis.Y / 2
	for _, wheel in spec.wheels do
		local part = decoration(
			model,
			chassis,
			Vector3.new(wheel.width, wheel.radius * 2, wheel.radius * 2),
			CFrame.new(wheel.x, bottom + wheel.radius, wheel.z)
		)
		part.Name = "Wheel"
		part.Shape = Enum.PartType.Cylinder
		part.Color = WHEEL_COLOR
	end

	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = Vector3.new(2, 0.6, 2)
	seat.CFrame = chassis.CFrame * CFrame.new(spec.seat)
	seat.Color = COLORS.dark
	seat.Massless = true
	seat.CanTouch = false -- no sitting by bumping into it; the server seats the owner
	seat.CanCollide = false
	seat.HeadsUpDisplay = false
	seat.MaxSpeed = 0
	seat.Torque = 0
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.Parent = model
	weldTo(chassis, seat)

	for _, passenger in spec.passengers or {} do
		local passengerSeat = Instance.new("Seat")
		passengerSeat.Name = "PassengerSeat"
		passengerSeat.Size = Vector3.new(1.6, 0.4, 1.4)
		passengerSeat.CFrame = chassis.CFrame
			* CFrame.new(passenger.pos)
			* CFrame.Angles(0, if passenger.back then math.pi else 0, 0)
		passengerSeat.Color = COLORS.dark
		passengerSeat.Massless = true
		passengerSeat.CanTouch = false -- like the driver's: the server decides who sits
		passengerSeat.CanCollide = false
		passengerSeat.TopSurface = Enum.SurfaceType.Smooth
		passengerSeat.Parent = model
		weldTo(chassis, passengerSeat)
	end

	-- Cargo pile: resized by setPile, so it uses a Weld whose C0 can move.
	local pile = Instance.new("Part")
	pile.Name = "CargoPile"
	pile.Color = PILE_COLOR
	pile.Material = Enum.Material.Ground
	pile.Massless = true
	pile.CanCollide = false
	pile.CanQuery = false
	pile.Size = Vector3.new(spec.bedSize.X, 0.05, spec.bedSize.Y)
	pile.Transparency = 1
	pile.CFrame = chassis.CFrame * CFrame.new(spec.bedCenter)
	pile.Parent = model
	local pileWeld = Instance.new("Weld")
	pileWeld.Name = "PileWeld"
	pileWeld.Part0 = chassis
	pileWeld.Part1 = pile
	pileWeld.C0 = CFrame.new(spec.bedCenter)
	pileWeld.Parent = pile
	pile:SetAttribute("BedCenterY", spec.bedCenter.Y)
	pile:SetAttribute("MaxHeight", spec.bedMaxHeight)

	-- Drive constraints. The driver's client sets their targets while it owns the physics;
	-- with no driver they hold the vehicle still and upright.
	local root = Instance.new("Attachment")
	root.Name = "Root"
	root.Parent = chassis

	local linear = Instance.new("LinearVelocity")
	linear.Name = "Drive"
	linear.Attachment0 = root
	linear.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	linear.PrimaryTangentAxis = Vector3.xAxis
	linear.SecondaryTangentAxis = Vector3.zAxis
	linear.RelativeTo = Enum.ActuatorRelativeTo.World
	linear.PlaneVelocity = Vector2.zero
	linear.MaxForce = math.max(chassis:GetMass(), 1) * 160
	linear.Parent = chassis

	local align = Instance.new("AlignOrientation")
	align.Name = "Upright"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = root
	align.Responsiveness = 25
	align.MaxTorque = math.huge
	local _, yaw, _ = pivot:ToOrientation()
	align.CFrame = CFrame.fromOrientation(0, yaw, 0)
	align.Parent = chassis

	VehicleBuilder.repaint(model, paint)
	return model
end

-- A full vehicle spills over a little (R6): a few junk pieces stick out above and past the pile.
-- Each uses a Weld with a "BaseC0" attribute so the driver's screen can shake them while driving
-- (client CargoShakeController). Removed when the vehicle is no longer full.
local OVERFLOW = {
	-- size, offset from the pile's top centre as fractions of the pile (x, z), tilt (degrees)
	{
		size = Vector3.new(1.4, 0.5, 0.9),
		x = -0.45,
		z = 0.3,
		tilt = Vector3.new(0, 20, 25),
		color = Color3.fromRGB(120, 95, 70),
	},
	{
		size = Vector3.new(0.5, 0.5, 1.6),
		x = 0.4,
		z = -0.35,
		tilt = Vector3.new(30, 0, -15),
		color = Color3.fromRGB(110, 120, 130),
	},
	{
		size = Vector3.new(0.9, 0.9, 0.9),
		x = 0.05,
		z = 0.05,
		tilt = Vector3.new(15, 40, 10),
		color = Color3.fromRGB(160, 130, 80),
	},
}

local function setOverflow(model: Model, pile: BasePart, pileC0: CFrame, full: boolean)
	local existing = {}
	for _, child in model:GetChildren() do
		if child.Name == "Overflow" then
			table.insert(existing, child)
		end
	end
	local key = if full then string.format("%.2f", pile.Size.Y) else ""
	if model:GetAttribute("OverflowKey") == key then
		return
	end
	model:SetAttribute("OverflowKey", key)
	for _, child in existing do
		child:Destroy()
	end
	local chassis = model.PrimaryPart
	if not full or not chassis then
		return
	end
	for _, piece in OVERFLOW do
		local part = Instance.new("Part")
		part.Name = "Overflow"
		part.Size = piece.size
		part.Color = piece.color
		part.Material = Enum.Material.Ground
		part.Massless = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		local c0 = pileC0
			* CFrame.new(piece.x * pile.Size.X, pile.Size.Y / 2 + piece.size.Y * 0.3, piece.z * pile.Size.Z)
			* CFrame.Angles(math.rad(piece.tilt.X), math.rad(piece.tilt.Y), math.rad(piece.tilt.Z))
		part.CFrame = chassis.CFrame * c0
		part.Parent = model
		local weld = Instance.new("Weld")
		weld.Name = "OverflowWeld"
		weld.Part0 = chassis
		weld.Part1 = part
		weld.C0 = c0
		weld:SetAttribute("BaseC0", c0)
		weld.Parent = part
	end
end

-- Shows the cargo as a pile on the bed: `fraction` 0..1 of the vehicle's capacity.
-- `glow` adds a golden light when the cargo holds something legendary.
function VehicleBuilder.setPile(model: Model, fraction: number, glow: boolean)
	local pile = model:FindFirstChild("CargoPile")
	local weld = pile and pile:FindFirstChild("PileWeld")
	if not pile or not pile:IsA("BasePart") or not weld or not weld:IsA("Weld") then
		return
	end
	local maxHeight = pile:GetAttribute("MaxHeight")
	local bedY = pile:GetAttribute("BedCenterY")
	if type(maxHeight) ~= "number" or type(bedY) ~= "number" then
		return
	end
	local f = math.clamp(fraction, 0, 1)
	local height = math.max(maxHeight * f, 0.05)
	pile.Size = Vector3.new(pile.Size.X, height, pile.Size.Z)
	pile.Transparency = if f <= 0 then 1 else 0
	local c0 = weld.C0
	weld.C0 = CFrame.new(c0.Position.X, bedY + height / 2, c0.Position.Z)
	setOverflow(model, pile, weld.C0, f >= 1)

	local light = pile:FindFirstChildOfClass("PointLight")
	if glow and not light then
		local newLight = Instance.new("PointLight")
		newLight.Color = Color3.fromRGB(255, 210, 80)
		newLight.Range = 14
		newLight.Brightness = 3
		newLight.Parent = pile
	elseif not glow and light then
		light:Destroy()
	end
end

-- Brown "โรงงาน" crates on top of the pile while the vehicle carries factory goods, so everyone
-- can see a load worth stealing. One crate per 10 goods, 1 to MAX_CRATES.
local MAX_CRATES = 4
local CRATE_COLOR = Color3.fromRGB(150, 100, 55)

function VehicleBuilder.setCrates(model: Model, factoryGoods: number)
	local chassis = model.PrimaryPart
	local pile = model:FindFirstChild("CargoPile")
	local weld = pile and pile:FindFirstChild("PileWeld")
	if not chassis or not pile or not pile:IsA("BasePart") or not weld or not weld:IsA("Weld") then
		return
	end
	local count = if factoryGoods > 0 then math.clamp(math.ceil(factoryGoods / 10), 1, MAX_CRATES) else 0
	local size = math.clamp(math.min(pile.Size.X, pile.Size.Z / 2) * 0.45, 1, 2.6)
	local key = string.format("%d:%.2f", count, pile.Size.Y)
	if model:GetAttribute("CrateKey") == key then
		return
	end
	model:SetAttribute("CrateKey", key)
	for _, child in model:GetChildren() do
		if child.Name == "FactoryCrate" then
			child:Destroy()
		end
	end
	local top = weld.C0 * CFrame.new(0, pile.Size.Y / 2 + size / 2, 0)
	for i = 1, count do
		local x = if count == 1 then 0 else (if i % 2 == 1 then -0.55 else 0.55) * size
		local z = if count <= 2 then 0 else (if i <= 2 then -0.55 else 0.55) * size
		local crate = decoration(model, chassis, Vector3.one * size, top * CFrame.new(x, 0, z))
		crate.Name = "FactoryCrate"
		crate.Color = CRATE_COLOR
		crate.Material = Enum.Material.WoodPlanks
		for _, face in { Enum.NormalId.Left, Enum.NormalId.Right, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.CanvasSize = Vector2.new(100, 100)
			gui.Parent = crate
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(0.9, 0.4)
			label.Position = UDim2.fromScale(0.05, 0.3)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.BuilderSansBold
			label.TextScaled = true
			label.TextColor3 = Color3.fromRGB(66, 8, 12)
			label.Text = "โรงงาน"
			label.Parent = gui
		end
	end
end

local PATTERN_NAME = "PaintPattern"
local PATTERN_PIXELS = 24 -- per stud

local function patternGui(part: BasePart, face: Enum.NormalId): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = PATTERN_NAME
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PATTERN_PIXELS
	gui.MaxDistance = 150
	gui.Parent = part
	return gui
end

-- A frame and a row of ลายประจำยาม-style diamonds on one face.
local function thaiPattern(
	part: BasePart,
	face: Enum.NormalId,
	width: number,
	height: number,
	color: Color3,
	fade: number
)
	local gui = patternGui(part, face)

	local function outline(parent: Instance, thickness: number): Frame
		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		frame.Parent = parent
		local stroke = Instance.new("UIStroke")
		stroke.Color = color
		stroke.Transparency = fade
		stroke.Thickness = thickness
		stroke.Parent = frame
		return frame
	end
	outline(gui, 3).Size = UDim2.new(1, -14, 1, -14)

	local side = math.min(height * 0.4, 1.2) * PATTERN_PIXELS
	local count = math.clamp(math.floor(width / (height * 0.9)), 1, 10)
	for i = 1, count do
		local diamond = outline(gui, 3)
		diamond.Size = UDim2.fromOffset(side, side)
		diamond.Position = UDim2.fromScale((i - 0.5) / count, 0.5)
		diamond.Rotation = 45
		local heart = outline(diamond, 1)
		heart.Size = UDim2.fromScale(0.45, 0.45)
		heart.BackgroundTransparency = fade
		heart.BackgroundColor3 = color
		for _, x in { -0.2, 1.2 } do
			-- a small petal either side, along the diagonal
			local petal = outline(diamond, 1)
			petal.Size = UDim2.fromScale(0.22, 0.22)
			petal.Position = UDim2.fromScale(x, if x < 0 then 1.2 else -0.2)
			petal.BackgroundTransparency = fade
			petal.BackgroundColor3 = color
		end
	end
end

-- An old treasure map on one face: a dashed trail winding across, an X at its end, a ragged
-- border and a compass mark.
local function mapPattern(
	part: BasePart,
	face: Enum.NormalId,
	width: number,
	height: number,
	color: Color3,
	fade: number
)
	local gui = patternGui(part, face)
	local function dot(x: number, y: number, w: number, h: number, rotation: number?): Frame
		local frame = Instance.new("Frame")
		frame.BorderSizePixel = 0
		frame.BackgroundColor3 = color
		frame.BackgroundTransparency = fade
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(x, y)
		frame.Size = UDim2.fromOffset(w, h)
		frame.Rotation = rotation or 0
		frame.Parent = gui
		return frame
	end
	local border = Instance.new("UIStroke")
	border.Color = color
	border.Transparency = fade
	border.Thickness = 2
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.new(1, -10, 1, -10)
	frame.Parent = gui
	border.Parent = frame
	-- The trail: dashes along a wave.
	local dashes = math.clamp(math.floor(width * 2), 6, 40)
	for i = 0, dashes - 1 do
		local f = (i + 0.5) / dashes
		local x = 0.08 + f * 0.74
		local y = 0.5 + math.sin(f * math.pi * 2.5) * 0.25
		local slope = math.cos(f * math.pi * 2.5) * 0.25 * math.pi * 2.5 * height / (width * 0.74)
		dot(x, y, 5, 2, math.deg(math.atan(slope)))
	end
	-- The X.
	local xSize = math.min(height * 0.35, 1) * PATTERN_PIXELS
	dot(0.88, 0.5 + math.sin(math.pi * 2.5) * 0.25, xSize, 3, 45)
	dot(0.88, 0.5 + math.sin(math.pi * 2.5) * 0.25, xSize, 3, -45)
	-- A small compass at the start.
	if height >= 1.2 then
		dot(0.06, 0.25, 2, xSize * 0.8)
		dot(0.06, 0.25, xSize * 0.8, 2)
	end
end

local PATTERNS = { thai = thaiPattern, map = mapPattern }

-- The vehicle's paint parts take a new look.
function VehicleBuilder.repaint(model: Model, paint: Paint)
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and part.Name == "Paint" then
			part.Color = paint.color
			part.Material = paint.material or Enum.Material.SmoothPlastic
			part.Reflectance = paint.reflectance or 0
			for _, child in part:GetChildren() do
				if child.Name == PATTERN_NAME then
					child:Destroy()
				end
			end
			local draw = paint.pattern and PATTERNS[paint.pattern]
			if draw and part.Size.Y >= 1 then
				local color = paint.patternColor or COLORS.gold
				local fade = paint.patternFade or 0
				if part.Size.Z >= 1.5 then
					draw(part, Enum.NormalId.Left, part.Size.Z, part.Size.Y, color, fade)
					draw(part, Enum.NormalId.Right, part.Size.Z, part.Size.Y, color, fade)
				end
				if part.Size.X >= 1.5 then
					draw(part, Enum.NormalId.Front, part.Size.X, part.Size.Y, color, fade)
					draw(part, Enum.NormalId.Back, part.Size.X, part.Size.Y, color, fade)
				end
			end
		end
	end
end

-- Half the chassis length along the ground (for "how far from the vehicle" checks).
function VehicleBuilder.radius(model: Model): number
	local chassis = model.PrimaryPart
	if not chassis then
		return 0
	end
	return math.max(chassis.Size.X, chassis.Size.Z) / 2
end

return VehicleBuilder
