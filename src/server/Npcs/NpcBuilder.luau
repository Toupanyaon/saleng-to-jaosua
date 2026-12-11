--!strict
-- Simple blocky people who stand in one place. Their pivot is on the ground, facing -Z.

local NpcBuilder = {}

local PLASTIC = Enum.Material.SmoothPlastic

local function add(model: Model, size: Vector3, at: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = CFrame.new(at)
	p.Color = color
	p.Material = PLASTIC
	p.Parent = model
	return p
end

-- ป้าแจ่ม: red apron, hair in a bun, a fan in one hand.
function NpcBuilder.auntie(name: string): Model
	local skin = Color3.fromRGB(225, 175, 130)
	local hair = Color3.fromRGB(70, 60, 58)
	local model = Instance.new("Model")

	local feet = add(model, Vector3.one * 0.2, Vector3.zero, skin)
	feet.Name = "Feet"
	feet.Transparency = 1
	model.PrimaryPart = feet

	add(model, Vector3.new(2, 2.2, 1.3), Vector3.new(0, 1.1, 0), Color3.fromRGB(90, 60, 120)) -- skirt
	add(model, Vector3.new(2, 2, 1.1), Vector3.new(0, 3.2, 0), Color3.fromRGB(250, 245, 230)) -- blouse
	add(model, Vector3.new(1.5, 2.6, 0.2), Vector3.new(0, 2.7, -0.65), Color3.fromRGB(190, 35, 40)) -- apron
	add(model, Vector3.new(0.7, 2, 0.9), Vector3.new(-1.35, 3.1, 0), skin)
	add(model, Vector3.new(0.7, 2, 0.9), Vector3.new(1.35, 3.1, -0.2), skin)
	add(model, Vector3.new(0.2, 1.4, 1.4), Vector3.new(1.35, 2.2, -1.1), Color3.fromRGB(226, 179, 60)) -- fan
	local head = add(model, Vector3.new(1.3, 1.3, 1.3), Vector3.new(0, 4.9, 0), skin)
	add(model, Vector3.new(1.45, 0.5, 1.45), Vector3.new(0, 5.5, 0.05), hair)
	add(model, Vector3.new(0.8, 0.8, 0.8), Vector3.new(0, 5.9, 0.4), hair)
	for _, x in { -0.3, 0.3 } do
		add(model, Vector3.new(0.18, 0.25, 0.1), Vector3.new(x, 5, -0.66), hair)
	end
	add(model, Vector3.new(0.5, 0.12, 0.1), Vector3.new(0, 4.6, -0.66), Color3.fromRGB(180, 50, 50))

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(5, 1.1)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0)
	gui.MaxDistance = 80
	gui.Parent = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.BuilderSansBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(252, 224, 140)
	label.TextStrokeTransparency = 0.3
	label.Text = name
	label.Parent = gui

	return model
end

return NpcBuilder
