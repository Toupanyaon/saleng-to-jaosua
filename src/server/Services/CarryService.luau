--!strict
-- What the player carries on their back changes with their bag tier (Config/Upgrades.bags):
-- a small sack, bigger sacks, two fertilizer sacks, a woven basket, and a hand cart pulled behind.
-- Built from plain parts, welded to the character, massless and without collisions, so it never
-- changes how anyone walks. Everyone sees it (made on the server).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Upgrades = require(Shared.Config.Upgrades)

local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)

local MODEL_NAME = "CarriedBag"
local BURLAP = Color3.fromRGB(160, 125, 80)
local BURLAP_DARK = Color3.fromRGB(120, 90, 55)
local PLASTIC = Color3.fromRGB(240, 240, 232)
local STRIPE = Color3.fromRGB(60, 150, 80)
local WICKER = Color3.fromRGB(170, 120, 60)
local METAL = Color3.fromRGB(90, 90, 95)
local TYRE = Color3.fromRGB(30, 30, 32)

local CarryService = {}

type Piece = {
	size: Vector3,
	offset: CFrame, -- from the attach point (torso back, or behind the root for the cart)
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
}

local function sack(size: Vector3, color: Color3): { Piece }
	return {
		{ size = size, offset = CFrame.new(0, 0, size.Z / 2), color = color, material = Enum.Material.Fabric },
		-- the tied neck on top
		{
			size = Vector3.new(size.X * 0.35, 0.3, size.Z * 0.35),
			offset = CFrame.new(0, size.Y / 2 + 0.15, size.Z / 2),
			color = BURLAP_DARK,
			material = Enum.Material.Fabric,
		},
	}
end

-- Pieces for each bag id. Unknown ids get the first bag's look.
local LOOKS: { [string]: { Piece } } = {
	sack = sack(Vector3.new(1.2, 1.4, 0.8), BURLAP),
	bigSack = sack(Vector3.new(1.6, 1.8, 1), BURLAP),
	giantSack = sack(Vector3.new(2, 2.4, 1.3), BURLAP_DARK),
	doubleSack = {
		{
			size = Vector3.new(1, 2, 1),
			offset = CFrame.new(-0.55, 0, 0.5),
			color = PLASTIC,
			material = Enum.Material.SmoothPlastic,
		},
		{
			size = Vector3.new(1, 2, 1),
			offset = CFrame.new(0.55, 0, 0.5),
			color = PLASTIC,
			material = Enum.Material.SmoothPlastic,
		},
		{
			size = Vector3.new(1.02, 0.3, 1.02),
			offset = CFrame.new(-0.55, 0.3, 0.5),
			color = STRIPE,
			material = Enum.Material.SmoothPlastic,
		},
		{
			size = Vector3.new(1.02, 0.3, 1.02),
			offset = CFrame.new(0.55, 0.3, 0.5),
			color = STRIPE,
			material = Enum.Material.SmoothPlastic,
		},
	},
	backBasket = {
		{
			size = Vector3.new(2.6, 1.8, 1.8),
			offset = CFrame.new(0, 0.2, 0.9) * CFrame.Angles(0, 0, math.rad(90)),
			color = WICKER,
			material = Enum.Material.Wood,
			shape = Enum.PartType.Cylinder,
		},
		{
			size = Vector3.new(0.2, 2, 0.2),
			offset = CFrame.new(-0.6, 0, -0.05),
			color = BURLAP_DARK,
			material = Enum.Material.Fabric,
		},
		{
			size = Vector3.new(0.2, 2, 0.2),
			offset = CFrame.new(0.6, 0, -0.05),
			color = BURLAP_DARK,
			material = Enum.Material.Fabric,
		},
	},
}

-- The hand cart rolls behind the player instead of sitting on the back.
local CART: { Piece } = {
	{
		size = Vector3.new(2.2, 0.2, 2.4),
		offset = CFrame.new(0, -1.8, 3),
		color = METAL,
		material = Enum.Material.Metal,
	},
	{
		size = Vector3.new(2.2, 1, 0.15),
		offset = CFrame.new(0, -1.3, 4.15),
		color = METAL,
		material = Enum.Material.Metal,
	},
	{
		size = Vector3.new(0.15, 1, 2.4),
		offset = CFrame.new(-1.05, -1.3, 3),
		color = METAL,
		material = Enum.Material.Metal,
	},
	{
		size = Vector3.new(0.15, 1, 2.4),
		offset = CFrame.new(1.05, -1.3, 3),
		color = METAL,
		material = Enum.Material.Metal,
	},
	{
		size = Vector3.new(1.6, 1, 1.6),
		offset = CFrame.new(0, -1.2, 3.1),
		color = BURLAP,
		material = Enum.Material.Fabric,
	},
	{
		size = Vector3.new(0.3, 1, 1),
		offset = CFrame.new(-1.25, -2.3, 3),
		color = TYRE,
		material = Enum.Material.Rubber,
		shape = Enum.PartType.Cylinder,
	},
	{
		size = Vector3.new(0.3, 1, 1),
		offset = CFrame.new(1.25, -2.3, 3),
		color = TYRE,
		material = Enum.Material.Rubber,
		shape = Enum.PartType.Cylinder,
	},
	-- the handle the player holds
	{
		size = Vector3.new(0.15, 0.15, 1.9),
		offset = CFrame.new(-0.9, -0.9, 1.1),
		color = METAL,
		material = Enum.Material.Metal,
	},
	{
		size = Vector3.new(0.15, 0.15, 1.9),
		offset = CFrame.new(0.9, -0.9, 1.1),
		color = METAL,
		material = Enum.Material.Metal,
	},
}

local function build(character: Model, bagId: string)
	local old = character:FindFirstChild(MODEL_NAME)
	if old then
		old:Destroy()
	end
	local onBack = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (onBack and onBack:IsA("BasePart") and root and root:IsA("BasePart")) then
		return
	end
	local isCart = bagId == "handCart"
	local anchor: BasePart = if isCart then root else onBack
	local pieces = if isCart then CART else (LOOKS[bagId] or LOOKS[Upgrades.bags[1].id])

	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	model:SetAttribute("BagId", bagId)
	-- The back of the torso faces +Z in its own space.
	local base = if isCart then anchor.CFrame else anchor.CFrame * CFrame.new(0, 0, anchor.Size.Z / 2)
	for _, piece in pieces do
		local part = Instance.new("Part")
		part.Size = piece.size
		part.Color = piece.color
		part.Material = piece.material
		if piece.shape then
			part.Shape = piece.shape
		end
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CastShadow = false
		part.CFrame = base * piece.offset
		part.Parent = model
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = anchor
		weld.Part1 = part
		weld.Parent = part
	end
	model.Parent = character
end

local function refresh(player: Player)
	local data = DataService:Get(player)
	local character = player.Character
	if not data or not character then
		return
	end
	local bagId = Upgrades.bag(data.BagTier).id
	local current = character:FindFirstChild(MODEL_NAME)
	if current and current:GetAttribute("BagId") == bagId then
		return
	end
	build(character, bagId)
end

function CarryService:Start()
	PlayerStateService:OnRefresh(function(player)
		refresh(player)
	end)
	local function watch(player: Player)
		player.CharacterAppearanceLoaded:Connect(function()
			refresh(player)
		end)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("HumanoidRootPart", 10)
			task.wait(0.5)
			refresh(player)
		end)
		if player.Character then
			refresh(player)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		task.spawn(watch, player)
	end
end

return CarryService
