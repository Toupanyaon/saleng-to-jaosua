--!strict
-- Cosmetics a player owns: wearing them, horns, exhaust smoke, and the title over their head
-- (the VIP pass shows there too). Paint itself is drawn by VehicleService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage:WaitForChild("Shared").Config.Cosmetics)

local BonusService = require(script.Parent.BonusService)
local DataService = require(script.Parent.DataService)
local Net = require(script.Parent.Parent.Net)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)
local PlayerStateService = require(script.Parent.PlayerStateService)
local VehicleService = require(script.Parent.VehicleService)

local EQUIP_COOLDOWN = 0.4
local TITLE_NAME = "TitleTag"
local SMOKE_NAME = "ExhaustSmoke"
local GOLD = Color3.fromRGB(255, 215, 70)

-- Which data field says what is worn, per kind.
local FIELD: { [string]: string } = {
	paint = "SpecialPaint",
	horn = "EquippedHorn",
	smoke = "EquippedSmoke",
	title = "EquippedTitle",
}

local lastEquip: { [Player]: number } = {}
local lastHorn: { [Player]: number } = {}

local CosmeticService = {}

-- What the player wears of one kind, if they really own it.
local function worn(data: DataService.PlayerData, kind: string): Cosmetics.Cosmetic?
	local id = (data :: any)[FIELD[kind]]
	local cosmetic = if type(id) == "string" then Cosmetics.byId[id] else nil
	if cosmetic and cosmetic.kind == kind and data.Cosmetics[cosmetic.id] then
		return cosmetic
	end
	return nil
end

function CosmeticService:Wear(data: DataService.PlayerData, cosmetic: Cosmetics.Cosmetic)
	(data :: any)[FIELD[cosmetic.kind]] = cosmetic.id
end

local function refreshTitle(player: Player)
	local data = DataService:Get(player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not data or not head then
		return
	end
	local old = head:FindFirstChild(TITLE_NAME)
	if old then
		old:Destroy()
	end
	local parts = {}
	if BonusService:Owns(player, "vip") then
		table.insert(parts, "⭐ VIP")
	end
	local title = worn(data, "title")
	if title then
		table.insert(parts, title.name)
	end
	if #parts == 0 then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = TITLE_NAME
	gui.Size = UDim2.fromScale(5, 0.8)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.9, 0) -- above the name and the เจ้าสัว title
	gui.MaxDistance = 80
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.BuilderSansBold
	label.TextScaled = true
	label.TextColor3 = GOLD
	label.TextStrokeTransparency = 0.2
	label.Text = table.concat(parts, " · ")
	label.Parent = gui
	gui.Parent = head
end

local function smokeColors(steps: { { number } }): ColorSequence
	local keys = {}
	for i, rgb in steps do
		local at = (i - 1) / math.max(#steps - 1, 1)
		table.insert(keys, ColorSequenceKeypoint.new(at, Color3.fromRGB(rgb[1], rgb[2], rgb[3])))
	end
	return ColorSequence.new(keys)
end

-- Smoke from the back of the vehicle while its owner drives.
local function refreshSmoke(player: Player)
	local data = DataService:Get(player)
	local model = VehicleService:Get(player)
	local chassis = model and model.PrimaryPart
	if not data or not model or not chassis then
		return
	end
	local old = chassis:FindFirstChild(SMOKE_NAME)
	if old then
		old:Destroy()
	end
	local smoke = worn(data, "smoke")
	if not smoke or not smoke.colors then
		return
	end
	local pipe = Instance.new("Attachment")
	pipe.Name = SMOKE_NAME
	pipe.Position = Vector3.new(chassis.Size.X * 0.3, 0, chassis.Size.Z / 2)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = smokeColors(smoke.colors)
	emitter.LightEmission = 0.4
	emitter.Rate = 22
	emitter.Lifetime = NumberRange.new(1, 1.8)
	emitter.Speed = NumberRange.new(4, 7)
	emitter.SpreadAngle = Vector2.new(15, 15)
	emitter.EmissionDirection = Enum.NormalId.Back
	emitter.Acceleration = Vector3.new(0, 4, 0)
	emitter.Size = NumberSequence.new(0.8, 3)
	emitter.Transparency = NumberSequence.new(0.2, 1)
	emitter.Enabled = VehicleService:IsDriving(player)
	emitter.Parent = pipe
	pipe.Parent = chassis
end

local function onVehicle(player: Player, model: Model)
	refreshSmoke(player)
	local seat = model:FindFirstChild("DriverSeat")
	local chassis = model.PrimaryPart
	if not seat or not chassis then
		return
	end
	seat:GetPropertyChangedSignal("Occupant" :: any):Connect(function()
		local pipe = chassis:FindFirstChild(SMOKE_NAME)
		local emitter = pipe and pipe:FindFirstChildOfClass("ParticleEmitter")
		if emitter then
			emitter.Enabled = VehicleService:IsDriving(player)
		end
	end)
end

-- Shows everything the player wears, after it changed.
function CosmeticService:Apply(player: Player)
	VehicleService:Repaint(player)
	refreshSmoke(player)
	refreshTitle(player)
	PlayerStateService:Refresh(player)
end

-- kind, and the id to wear ("" = take it off)
local function onEquip(player: Player, kind: unknown, id: unknown)
	if type(kind) ~= "string" or not FIELD[kind] or type(id) ~= "string" or #id > 40 then
		return
	end
	local now = os.clock()
	if now - (lastEquip[player] or 0) < EQUIP_COOLDOWN then
		return
	end
	lastEquip[player] = now
	local data = DataService:Get(player)
	if not data then
		return
	end
	if id == "" then
		(data :: any)[FIELD[kind]] = nil
	else
		local cosmetic = Cosmetics.byId[id]
		if not cosmetic or cosmetic.kind ~= kind or not data.Cosmetics[id] then
			return
		end
		CosmeticService:Wear(data, cosmetic)
	end
	CosmeticService:Apply(player)
end

local function onHorn(player: Player)
	local now = os.clock()
	if now - (lastHorn[player] or -math.huge) < Cosmetics.HORN_COOLDOWN then
		return
	end
	local data = DataService:Get(player)
	local horn = data and worn(data, "horn")
	local model = VehicleService:Get(player)
	if not horn or not model or not model.PrimaryPart or not VehicleService:IsDriving(player) then
		return
	end
	lastHorn[player] = now
	Net.HornPlayed:FireAllClients(model.PrimaryPart, horn.id)
end

function CosmeticService:Start()
	Net.EquipCosmetic.OnServerEvent:Connect(onEquip)
	Net.Horn.OnServerEvent:Connect(onHorn)
	VehicleService:OnSpawned(onVehicle)
	PlayerEvents.on("passes", refreshTitle) -- VIP
	DataService:OnLoaded(function(player)
		refreshTitle(player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Head", 10)
			refreshTitle(player)
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastEquip[player] = nil
		lastHorn[player] = nil
	end)
end

return CosmeticService
