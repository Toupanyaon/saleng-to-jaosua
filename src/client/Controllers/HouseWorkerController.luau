--!strict
-- Walking workers (R3, docs/plan/r3-claude-code-prompt.md 4.4). Looks only: what workers bring is
-- decided by a timer on the server (HouseService). For each Configuration in
-- Workspace.HouseWorkers the server gives a route (house door -> pile), a cycle start time and
-- whether they sleep. Every client builds its own model and works out where it is from the time,
-- so everyone sees about the same thing and the server never moves models.
--
-- One cycle: walk out, dig DIGS_PER_TRIP times, walk back with a sack, empty it, repeat.
-- At night (Sleeping) they walk back from wherever they are and stand by the door with 💤.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local House = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("House"))
local Sfx = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Sfx"))

local SPEED = House.WALK_SPEED
local DIG_TIME = House.DIG_SECONDS * House.DIGS_PER_TRIP
local HEAR_DISTANCE = 60 -- studs: the sack being emptied is a small sound
local VIEW_DISTANCE = 300 -- studs: farther workers are left where they are
local SKIN = Color3.fromRGB(225, 175, 130)
local STRAW = Color3.fromRGB(230, 200, 120)
local DARK = Color3.fromRGB(55, 55, 60)
local SACK = Color3.fromRGB(176, 140, 90)

type Walker = {
	config: Configuration,
	model: Model,
	sack: BasePart,
	tag: BillboardGui,
	zzz: BillboardGui,
	dust: ParticleEmitter,
	route: { Vector3 },
	along: { number }, -- distance from the door to each route point
	length: number,
	lastDig: number,
	phase: string,
}

local HouseWorkerController = {}

local walkers: { [Configuration]: Walker } = {}

local function part(model: Model, size: Vector3, at: Vector3, color: Color3, name: string?): Part
	local p = Instance.new("Part")
	p.Name = name or "Part"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = CFrame.new(at)
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = model
	return p
end

-- A worker in a straw hat and a shirt in the owner's vehicle color. Pivot: body center, 3 studs up.
local function build(color: Color3, ownerName: string): (Model, BasePart, BillboardGui, BillboardGui, ParticleEmitter)
	local model = Instance.new("Model")
	model.Name = "HouseWorker"
	local body = part(model, Vector3.new(2, 2, 1), Vector3.new(0, 3, 0), color, "Body")
	model.PrimaryPart = body
	part(model, Vector3.new(0.8, 2, 0.9), Vector3.new(-0.5, 1, 0), DARK)
	part(model, Vector3.new(0.8, 2, 0.9), Vector3.new(0.5, 1, 0), DARK)
	part(model, Vector3.new(0.6, 1.8, 0.8), Vector3.new(-1.3, 3.1, 0), SKIN)
	part(model, Vector3.new(0.6, 1.8, 0.8), Vector3.new(1.3, 3.1, 0), SKIN)
	local head = part(model, Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 4.6, 0), SKIN, "Head")
	part(model, Vector3.new(2.4, 0.3, 2.4), Vector3.new(0, 5.25, 0), STRAW)
	part(model, Vector3.new(1.2, 0.6, 1.2), Vector3.new(0, 5.6, 0), STRAW)
	local sack = part(model, Vector3.new(1.7, 2, 1.1), Vector3.new(0, 3.9, 1), SACK, "Sack")
	sack.Material = Enum.Material.Fabric
	sack.Transparency = 1

	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromScale(6, 0.9)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 1.8, 0)
	tag.MaxDistance = House.NAME_DISTANCE
	tag.Parent = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.BuilderSansBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(252, 224, 140)
	label.TextStrokeTransparency = 0.3
	label.Text = "ลูกน้องของ " .. ownerName
	label.Parent = tag

	local zzz = Instance.new("BillboardGui")
	zzz.Size = UDim2.fromScale(2, 2)
	zzz.StudsOffsetWorldSpace = Vector3.new(0.8, 3.4, 0)
	zzz.MaxDistance = 120
	zzz.Enabled = false
	zzz.Parent = head
	local z = label:Clone()
	z.Text = "💤"
	z.Parent = zzz

	local feet = Instance.new("Attachment")
	feet.Position = Vector3.new(0, -2.6, -1.4)
	feet.Parent = body
	local dust = Instance.new("ParticleEmitter")
	dust.Color = ColorSequence.new(Color3.fromRGB(190, 170, 140))
	dust.Size = NumberSequence.new(0.6, 1.6)
	dust.Transparency = NumberSequence.new(0.4, 1)
	dust.Lifetime = NumberRange.new(0.4, 0.8)
	dust.Speed = NumberRange.new(2, 4)
	dust.SpreadAngle = Vector2.new(60, 60)
	dust.Rate = 0
	dust.Parent = feet
	return model, sack, tag, zzz, dust
end

local function decode(raw: string): { Vector3 }
	local points = {}
	for x, y, z in string.gmatch(raw, "(-?[%d%.]+),(-?[%d%.]+),(-?[%d%.]+)") do
		table.insert(points, Vector3.new(tonumber(x) :: number, tonumber(y) :: number, tonumber(z) :: number))
	end
	return points
end

-- Position and heading at `distance` along the route (0 = door).
local function along(walker: Walker, distance: number): (Vector3, Vector3)
	local route, marks = walker.route, walker.along
	local d = math.clamp(distance, 0, walker.length)
	for i = 2, #route do
		if marks[i] >= d then
			local span = marks[i] - marks[i - 1]
			local t = if span > 0 then (d - marks[i - 1]) / span else 0
			local a, b = route[i - 1], route[i]
			local direction = b - a
			return a:Lerp(b, t), if direction.Magnitude > 0.01 then direction else Vector3.new(0, 0, -1)
		end
	end
	local last = route[#route]
	return last, last - route[#route - 1]
end

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 0.01 then f.Unit else Vector3.new(0, 0, -1)
end

-- Where the worker is in its work cycle at `elapsed` seconds after the cycle start:
-- (distance along the route, heading sign: 1 = out / -1 = back, phase, seconds into the phase).
local function cycleAt(walker: Walker, elapsed: number): (number, number, string, number)
	local walk = walker.length / SPEED
	local cycle = 2 * walk + DIG_TIME + House.DUMP_SECONDS
	local t = elapsed % cycle
	if t < walk then
		return t * SPEED, 1, "out", t
	end
	t -= walk
	if t < DIG_TIME then
		return walker.length, 1, "dig", t
	end
	t -= DIG_TIME
	if t < walk then
		return walker.length - t * SPEED, -1, "back", t
	end
	return 0, -1, "dump", t - walk
end

local function update(walker: Walker, now: number, eye: Vector3)
	local config = walker.config
	local home = config:GetAttribute("Home")
	if typeof(home) ~= "Vector3" or (home - eye).Magnitude > VIEW_DISTANCE + walker.length then
		return
	end
	local start = config:GetAttribute("CycleStart")
	local sleepStart = config:GetAttribute("SleepStart")
	local slot = config:GetAttribute("Slot")
	if type(start) ~= "number" or type(sleepStart) ~= "number" or type(slot) ~= "number" then
		return
	end
	local distance, sign, phase, into
	local carrying = false
	if config:GetAttribute("Sleeping") == true then
		-- Walk home from where the cycle was when night fell, then stand by the door.
		local d0, _, phase0 = cycleAt(walker, math.max(sleepStart - start, 0))
		carrying = phase0 == "dig" or phase0 == "back"
		distance = math.max(d0 - (now - sleepStart) * SPEED, 0)
		sign, phase, into = -1, if distance > 0 then "home" else "sleep", now - sleepStart
	else
		distance, sign, phase, into = cycleAt(walker, math.max(now - start, 0))
		carrying = phase == "back" or (phase == "dump" and into < House.DUMP_SECONDS / 2)
	end

	local position, direction = along(walker, distance)
	local facing = flat(direction) * sign
	local tilt = 0
	local bob = 0
	if phase == "out" or phase == "back" or phase == "home" then
		bob = math.abs(math.sin(now * 9 + slot)) * 0.3
	elseif phase == "dig" then
		-- Bend down for each dig, with a little dust at the start of every one.
		local digIndex = math.floor(into / House.DIG_SECONDS)
		local t = (into % House.DIG_SECONDS) / House.DIG_SECONDS
		tilt = math.sin(math.min(t * 4, 1) * math.pi) * math.rad(40) + math.rad(10)
		if digIndex ~= walker.lastDig then
			walker.lastDig = digIndex
			walker.dust:Emit(8)
		end
		local pile = config:GetAttribute("Pile")
		facing = if typeof(pile) == "Vector3" then flat(pile - position) else flat(direction)
	elseif phase == "dump" then
		-- Tip the sack out at the door, with a soft thump for whoever stands near.
		tilt = math.sin(math.min(into / House.DUMP_SECONDS, 1) * math.pi) * math.rad(35)
		if walker.phase == "back" and (position - eye).Magnitude <= HEAR_DISTANCE then
			Sfx.play("dump", walker.sack)
			walker.dust:Emit(10)
		end
	elseif phase == "sleep" then
		position = (walker.route[1] :: Vector3) + Vector3.new((slot - 2) * 2.6, 0, 0)
		facing = flat(walker.route[2] - walker.route[1])
	end
	if phase ~= "dig" then
		walker.lastDig = -1
	end
	walker.phase = phase
	walker.sack.Transparency = if carrying then 0 else 1
	walker.zzz.Enabled = phase == "sleep"
	walker.tag.Enabled = phase ~= "sleep" -- three sleepers side by side: just the 💤
	local at = position + Vector3.new(0, bob, 0)
	walker.model:PivotTo(CFrame.lookAt(at, at + facing) * CFrame.Angles(-tilt, 0, 0))
end

local function add(config: Instance)
	if not config:IsA("Configuration") or walkers[config] then
		return
	end
	local route = decode(tostring(config:GetAttribute("Route") or ""))
	if #route < 2 then
		return
	end
	local marks = { 0 }
	for i = 2, #route do
		marks[i] = marks[i - 1] + (route[i] - route[i - 1]).Magnitude
	end
	local color = config:GetAttribute("Color")
	local model, sack, tag, zzz, dust = build(
		if typeof(color) == "Color3" then color else Color3.fromRGB(190, 35, 40),
		tostring(config:GetAttribute("OwnerName") or "")
	)
	walkers[config] = {
		config = config,
		model = model,
		sack = sack,
		tag = tag,
		zzz = zzz,
		dust = dust,
		route = route,
		along = marks,
		length = marks[#route],
		lastDig = -1,
		phase = "",
	}
	model:PivotTo(CFrame.new(route[1]))
	model.Parent = Workspace
	dust:Emit(16) -- a puff at the door: a worker just moved in, or set off for another pile
end

local function remove(config: Instance)
	local walker = walkers[config :: Configuration]
	if walker then
		walker.model:Destroy()
		walkers[config :: Configuration] = nil
	end
end

function HouseWorkerController:Start()
	local folder = Workspace:WaitForChild("HouseWorkers")
	for _, config in folder:GetChildren() do
		add(config)
	end
	folder.ChildAdded:Connect(add)
	folder.ChildRemoved:Connect(remove)
	RunService.Heartbeat:Connect(function()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local now = Workspace:GetServerTimeNow()
		for _, walker in walkers do
			update(walker, now, eye)
		end
	end)
	-- A worker's route changes when its pile changes: the server replaces the Configuration.
end

return HouseWorkerController
