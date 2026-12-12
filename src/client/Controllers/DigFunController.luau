--!strict
-- The small surprises of digging (R2), all decided by the server (Net.DigBonus and the Combo /
-- ComboUntil attributes); this only shows them:
--   - a combo counter above your head, gold when the next dig is a big roll
--   - "ลุ้นใหญ่!" with a gold flash when the big roll happens
--   - "เบิ้ล!" when a dig gives a second item
--   - a stray cat bringing a coin, a crumpled ฿20 note, or pigeons bursting out of the pile,
--     each built from plain parts here on the client

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local DigFun = require(Config:WaitForChild("DigFun"))
local Items = require(Config:WaitForChild("Items"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local DigBonus = Remotes:WaitForChild("DigBonus") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local Sfx = require(UI:WaitForChild("Sfx"))
local Theme = require(UI:WaitForChild("Theme"))

local player = Players.LocalPlayer

local GOLD = Color3.fromRGB(255, 205, 60)
local TOAST_SECONDS = 2.2

local DigFunController = {}

local gui: ScreenGui
local toasts: Frame
local comboSign: BillboardGui
local comboLabel: TextLabel
local comboScale: UIScale

local function root(): BasePart?
	local character = player.Character
	local part = character and character:FindFirstChild("HumanoidRootPart")
	return if part and part:IsA("BasePart") then part else nil
end

-- A line of text that pops in under the loot popup and fades.
local function toast(text: string, color: Color3)
	local label = Theme.label({
		Size = UDim2.new(1, 0, 0, 40),
		Text = text,
		TextColor3 = color,
		TextStrokeTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, toasts)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = label
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(TOAST_SECONDS, function()
		local fade =
			TweenService:Create(label, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 })
		fade:Play()
		fade.Completed:Wait()
		label:Destroy()
	end)
end

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

-- Ground height under a point, so the cat walks on the floor.
local function groundAt(position: Vector3): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	local hit = Workspace:Raycast(position + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), params)
	return if hit then hit.Position.Y else position.Y - 2
end

-- A small orange cat made of blocks, facing +Z in its own space.
local function buildCat(): Model
	local model = Instance.new("Model")
	model.Name = "StrayCat"
	local fur = Color3.fromRGB(230, 140, 60)
	local body = part({ Name = "Body", Size = Vector3.new(1.1, 1, 2), Color = fur }, model)
	part({ Size = Vector3.new(1, 1, 0.9), Color = fur, CFrame = CFrame.new(0, 0.55, 1.25) }, model)
	part({ Size = Vector3.new(0.3, 0.35, 0.15), Color = fur, CFrame = CFrame.new(-0.3, 1.2, 1.25) }, model)
	part({ Size = Vector3.new(0.3, 0.35, 0.15), Color = fur, CFrame = CFrame.new(0.3, 1.2, 1.25) }, model)
	part(
		{ Size = Vector3.new(0.15, 0.15, 0.05), Color = Color3.new(0, 0, 0), CFrame = CFrame.new(-0.22, 0.7, 1.71) },
		model
	)
	part(
		{ Size = Vector3.new(0.15, 0.15, 0.05), Color = Color3.new(0, 0, 0), CFrame = CFrame.new(0.22, 0.7, 1.71) },
		model
	)
	part({
		Size = Vector3.new(0.25, 0.25, 1.4),
		Color = fur,
		CFrame = CFrame.new(0, 0.6, -1.3) * CFrame.Angles(math.rad(-40), 0, 0),
	}, model)
	for _, x in { -0.35, 0.35 } do
		for _, z in { -0.7, 0.7 } do
			part({ Size = Vector3.new(0.25, 0.6, 0.25), Color = fur, CFrame = CFrame.new(x, -0.75, z) }, model)
		end
	end
	part({
		Name = "Coin",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.15, 0.7, 0.7),
		Color = GOLD,
		Material = Enum.Material.Neon,
		CFrame = CFrame.new(0, 0.3, 1.75) * CFrame.Angles(0, math.rad(90), 0),
	}, model)
	model.PrimaryPart = body
	return model
end

-- The cat trots from beside the pile to you, drops the coin, then wanders off and fades.
local function cat(position: Vector3, cash: number)
	local me = root()
	if not me then
		return
	end
	local model = buildCat()
	local y = groundAt(position) + 1.05
	local start = Vector3.new(position.X + 6, y, position.Z + 6)
	local target = Vector3.new(me.Position.X, y, me.Position.Z)
	local dir = target - start
	local stop = if dir.Magnitude > 3 then target - dir.Unit * 2.5 else start
	local facing = if (stop - start).Magnitude > 0.1 then CFrame.lookAt(start, stop).Rotation else CFrame.identity
	model:PivotTo(CFrame.new(start) * facing)
	model.Parent = Workspace
	Debris:AddItem(model, 6)
	Sfx.play("meow", model.PrimaryPart)
	local walk = 1.2
	local t0 = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local a = math.min((os.clock() - t0) / walk, 1)
		local bob = math.abs(math.sin(a * math.pi * 6)) * 0.25
		local at = start:Lerp(stop, a) + Vector3.new(0, bob, 0)
		model:PivotTo(CFrame.new(at) * facing)
		if a >= 1 then
			connection:Disconnect()
			local coin = model:FindFirstChild("Coin") :: BasePart?
			if coin then
				coin.Parent = Workspace
				TweenService:Create(coin, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					CFrame = CFrame.new(me.Position + Vector3.new(0, 1.5, 0)),
					Size = Vector3.new(0.05, 0.2, 0.2),
				}):Play()
				Debris:AddItem(coin, 0.5)
			end
			Sfx.play("cash")
			toast(
				string.format(
					"🐈 แมวจรคาบเหรียญมาให้! +฿%s",
					NumberFormat.short(cash)
				),
				GOLD
			)
			task.wait(0.8)
			for _, p in model:GetDescendants() do
				if p:IsA("BasePart") then
					TweenService:Create(p, TweenInfo.new(1), { Transparency = 1 }):Play()
				end
			end
		end
	end)
end

-- A green note pops out of the pile, flutters, and flies to you.
local function banknote(position: Vector3, cash: number)
	local note = part({
		Size = Vector3.new(1.6, 0.05, 0.8),
		Color = Color3.fromRGB(110, 170, 90),
		Material = Enum.Material.SmoothPlastic,
		CFrame = CFrame.new(position + Vector3.new(0, 2, 0)),
	}, Workspace)
	Debris:AddItem(note, 3)
	Sfx.play("flutter", note)
	TweenService:Create(note, TweenInfo.new(0.9, Enum.EasingStyle.Sine), {
		CFrame = CFrame.new(position + Vector3.new(0, 6, 0)) * CFrame.Angles(math.rad(30), math.rad(540), math.rad(20)),
	}):Play()
	task.delay(0.9, function()
		local me = root()
		if me then
			TweenService:Create(note, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				CFrame = CFrame.new(me.Position + Vector3.new(0, 1.5, 0)),
				Size = Vector3.new(0.3, 0.05, 0.15),
			}):Play()
		end
		Sfx.play("cash")
		toast(
			string.format("💵 เจอแบงก์ 20 ยับๆ +฿%s", NumberFormat.short(cash)),
			Color3.fromRGB(150, 230, 120)
		)
	end)
end

-- A few grey pigeons burst out of the pile and fly off, wings flapping.
local function pigeons(position: Vector3)
	Sfx.play("flutter")
	toast("🕊️ นกพิราบบินพรึ่บ!", Theme.white)
	for i = 1, 6 do
		local bird = Instance.new("Model")
		local grey = Color3.fromRGB(150, 150, 160)
		local body = part({ Size = Vector3.new(0.5, 0.5, 0.9), Color = grey }, bird)
		local head = part({ Size = Vector3.new(0.35, 0.35, 0.35), Color = Color3.fromRGB(90, 110, 120) }, bird)
		local left = part({ Size = Vector3.new(0.9, 0.08, 0.5), Color = grey }, bird)
		local right = part({ Size = Vector3.new(0.9, 0.08, 0.5), Color = grey }, bird)
		bird.Parent = Workspace
		Debris:AddItem(bird, 3)
		local angle = (i / 6) * math.pi * 2 + math.random()
		local from = position + Vector3.new(math.random() - 0.5, 1.5, math.random() - 0.5)
		local to = from + Vector3.new(math.cos(angle) * 30, 18 + math.random() * 10, math.sin(angle) * 30)
		local t0 = os.clock()
		local fly = 2.5
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local a = (os.clock() - t0) / fly
			if a >= 1 or not bird.Parent then
				connection:Disconnect()
				return
			end
			local at = from:Lerp(to, 1 - (1 - a) ^ 2)
			local look = CFrame.lookAt(at, to)
			local flap = math.sin((os.clock() - t0) * 30) * 0.7
			body.CFrame = look
			head.CFrame = look * CFrame.new(0, 0.25, -0.55)
			left.CFrame = look * CFrame.new(-0.65, 0, 0) * CFrame.Angles(0, 0, flap)
			right.CFrame = look * CFrame.new(0.65, 0, 0) * CFrame.Angles(0, 0, -flap)
			for _, p in { body, head, left, right } do
				p.Transparency = math.max(0, (a - 0.7) / 0.3)
			end
		end)
	end
end

-- Gold flash around the pile for the big roll.
local function goldFlash(position: Vector3)
	local ring = part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 2, 2),
		Color = GOLD,
		Material = Enum.Material.Neon,
		Transparency = 0.2,
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
	}, Workspace)
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 25
	light.Brightness = 5
	light.Parent = ring
	Debris:AddItem(ring, 1)
	TweenService:Create(ring, TweenInfo.new(0.8, Enum.EasingStyle.Quad), {
		Size = Vector3.new(0.3, 18, 18),
		Transparency = 1,
	}):Play()
	TweenService:Create(light, TweenInfo.new(0.8), { Brightness = 0 }):Play()
end

local function updateCombo()
	local count = player:GetAttribute("Combo")
	local untilAt = player:GetAttribute("ComboUntil")
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local active = type(count) == "number"
		and count >= 2
		and type(untilAt) == "number"
		and Workspace:GetServerTimeNow() <= untilAt
		and head ~= nil
	comboSign.Enabled = active
	if not active then
		return
	end
	comboSign.Adornee = head :: BasePart
	local n = count :: number
	local ready = n % DigFun.COMBO_EVERY == 0
	comboLabel.Text = if ready
		then string.format("🔥 คอมโบ x%d · ครั้งต่อไปลุ้นใหญ่!", n)
		else string.format("🔥 คอมโบ x%d", n)
	comboLabel.TextColor3 = if ready then GOLD else Theme.white
end

function DigFunController:Init()
	gui = Instance.new("ScreenGui")
	gui.Name = "DigFun"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 15
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")

	toasts = Instance.new("Frame")
	toasts.Size = UDim2.fromOffset(520, 140)
	toasts.Position = UDim2.new(0.5, -260, 0.62, 0)
	toasts.BackgroundTransparency = 1
	toasts.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = toasts

	comboSign = Instance.new("BillboardGui")
	comboSign.Name = "ComboSign"
	comboSign.Size = UDim2.fromOffset(260, 36)
	comboSign.StudsOffset = Vector3.new(3.2, 0.8, 0) -- beside the head, clear of the loot popup
	comboSign.AlwaysOnTop = true
	comboSign.Enabled = false
	comboSign.ResetOnSpawn = false
	comboSign.Parent = gui.Parent -- a BillboardGui inside a ScreenGui is never drawn
	comboLabel = Theme.label({
		Size = UDim2.fromScale(1, 1),
		Text = "",
		TextStrokeTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, comboSign)
	comboScale = Instance.new("UIScale")
	comboScale.Parent = comboLabel
end

function DigFunController:Start()
	player:GetAttributeChangedSignal("Combo"):Connect(function()
		updateCombo()
		local count = player:GetAttribute("Combo")
		if type(count) == "number" and count >= 2 then
			comboScale.Scale = 1.35
			TweenService:Create(comboScale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
			if count % DigFun.COMBO_EVERY == 0 then
				Sfx.play("combo")
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			updateCombo()
		end
	end)

	DigBonus.OnClientEvent:Connect(function(kind: string, a: any, b: any, c: any)
		if kind == "big" then
			Sfx.play("bigRoll")
			if typeof(b) == "Vector3" then
				goldFlash(b)
			end
			toast(
				string.format(
					"🎰 ลุ้นใหญ่! คอมโบ %d · โชค x%g",
					tonumber(a) or 0,
					DigFun.COMBO_LUCK
				),
				GOLD
			)
		elseif kind == "double" then
			local item = Items.byId[a]
			local name = if item then item.icon .. " " .. item.name else ""
			Sfx.play("double")
			if type(b) == "number" and b > 0 then
				toast(
					string.format(
						"✌️ เบิ้ล! %s (กระสอบเต็ม ขายให้เลย +฿%s)",
						name,
						NumberFormat.short(b)
					),
					GOLD
				)
			else
				toast("✌️ เบิ้ล! ได้อีกชิ้น " .. name, GOLD)
			end
		elseif kind == "surprise" and typeof(c) == "Vector3" then
			local cash = if type(b) == "number" then b else 0
			if a == "cat" then
				cat(c, cash)
			elseif a == "banknote" then
				banknote(c, cash)
			elseif a == "pigeons" then
				pigeons(c)
			end
		end
	end)
end

return DigFunController
