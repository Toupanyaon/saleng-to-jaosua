--!strict
-- The reveal when a dig finds something. Feedback grows with rarity (see game-feel-juice):
-- Common = small pop, Rare = particles, Epic = a one-second burst of light and shake,
-- Legendary = the big scene: everything stops for 2.5 seconds, the camera moves in, gold light
-- shoots up, then a button to keep a picture. Old safes get a short "prying it open" beat first.
-- The server already decided what was found; this only animates it.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Events = require(Config:WaitForChild("Events"))
local Items = require(Config:WaitForChild("Items"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Capture = require(UI:WaitForChild("Capture"))
local Sfx = require(UI:WaitForChild("Sfx"))
local Theme = require(UI:WaitForChild("Theme"))

local HudController = require(script.Parent:WaitForChild("HudController"))
local InviteController = require(script.Parent:WaitForChild("InviteController"))
local VehicleController = require(script.Parent:WaitForChild("VehicleController"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local LootFound = Remotes:WaitForChild("LootFound") :: RemoteEvent

local player = Players.LocalPlayer

local FONT = Theme.font
local SAFE_SUSPENSE_SECONDS = 1.2
local POPUP_SECONDS = 1.6
local EPIC_SECONDS = 1
local EPIC_REVEAL = 0.5 -- the name waits this long (R6)
local SCENE_SECONDS = 2.5
local PHOTO_SECONDS = 8 -- how long the "keep a picture" button stays
local ZOOM_DISTANCE = 8 -- studs from the player's head
local SHAKE_NAME = "LootShake"
local SCENE_NAME = "LootScene"

type Item = Items.ItemDef | Events.EventItem

local LootController = {}

local popup: Frame
local popupName: TextLabel
local popupRarity: TextLabel
local popupScale: UIScale
local banner: Frame
local bannerName: TextLabel
local bannerPrice: TextLabel
local photo: TextButton
local flash: Frame
local popupToken = 0
local sceneToken = 0
local scenePlaying = false

local function rarityColor(rarity: Items.Rarity): Color3
	local rgb = Items.RARITY_COLOR[rarity]
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function showPopup(title: string, subtitle: string, color: Color3, holdSeconds: number)
	popupToken += 1
	local token = popupToken
	popupName.Text = title
	popupName.TextColor3 = color
	popupRarity.Text = subtitle
	popupRarity.TextColor3 = color
	popup.Visible = true
	popupScale.Scale = 0
	TweenService:Create(popupScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
	task.delay(holdSeconds, function()
		if token == popupToken then
			popup.Visible = false
		end
	end)
end

local function invisibleAnchor(position: Vector3, seconds: number): Part
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = position
	anchor.Parent = Workspace
	Debris:AddItem(anchor, seconds)
	return anchor
end

local function burstParticles(position: Vector3, color: Color3, count: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.8
	emitter.Rate = 0
	emitter.Speed = NumberRange.new(10, 18)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Size = NumberSequence.new(0.6, 0)
	emitter.Parent = invisibleAnchor(position + Vector3.new(0, 3, 0), 2)
	emitter:Emit(count)
end

-- A column of light shooting up from the ground, fading after `seconds`.
local function lightPillar(position: Vector3, color: Color3, width: number, seconds: number)
	local pillar = invisibleAnchor(position, seconds + 1.5)
	pillar.Shape = Enum.PartType.Cylinder
	pillar.Material = Enum.Material.Neon
	pillar.Color = color
	pillar.CastShadow = false
	pillar.Transparency = 0.45
	pillar.Size = Vector3.new(1, width, width)
	pillar.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 30
	light.Brightness = 4
	light.Parent = pillar
	local height = 70
	TweenService:Create(pillar, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(height, width, width),
		CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
	}):Play()
	task.delay(seconds, function()
		TweenService:Create(pillar, TweenInfo.new(0.8), {
			Transparency = 1,
			Size = Vector3.new(height, 0.1, 0.1),
		}):Play()
		TweenService:Create(light, TweenInfo.new(0.8), { Brightness = 0 }):Play()
	end)
end

local function shakeOffset(strength: number): CFrame
	return CFrame.new(Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * strength)
end

local function shakeCamera(strength: number, duration: number)
	if player:GetAttribute("ShakeOff") == true then
		return
	end
	local elapsed = 0
	RunService:UnbindFromRenderStep(SHAKE_NAME)
	RunService:BindToRenderStep(SHAKE_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
		elapsed += dt
		local camera = Workspace.CurrentCamera
		if elapsed >= duration or not camera then
			RunService:UnbindFromRenderStep(SHAKE_NAME)
			return
		end
		camera.CFrame *= shakeOffset(strength * (1 - elapsed / duration))
	end)
end

local function flashScreen(color: Color3)
	flash.BackgroundColor3 = color
	flash.BackgroundTransparency = 0.2
	flash.Visible = true
	local fade = TweenService:Create(flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 })
	fade:Play()
	fade.Completed:Once(function()
		flash.Visible = false
	end)
end

-- Epic (R6): the screen edges glow in the item's colour and fade, smaller than the legendary flash.
local function edgeGlow(color: Color3, seconds: number)
	if player:GetAttribute("EffectsOff") == true then
		return
	end
	local edge = Instance.new("Frame")
	edge.BackgroundTransparency = 1
	edge.Size = UDim2.fromScale(1, 1)
	edge.Parent = flash.Parent
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 28
	stroke.Transparency = 0.15
	stroke.Parent = edge
	TweenService:Create(stroke, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Transparency = 1,
		Thickness = 8,
	}):Play()
	Debris:AddItem(edge, seconds + 0.1)
end

-- Stops the player in place. On foot that is anchoring their own character (only their client
-- simulates it); in a vehicle the vehicle brakes instead, so it can't roll away.
local function freeze(seconds: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not humanoid or not root then
		return
	end
	if humanoid.SeatPart then
		VehicleController.Freeze(seconds)
		return
	end
	root.Anchored = true
	task.delay(seconds, function()
		root.Anchored = false
	end)
end

-- Moves the camera in on the player's face, shaking less and less, then gives it back.
local function zoomIn(seconds: number)
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not camera or not head or not head:IsA("BasePart") then
		return
	end
	local from = camera.CFrame
	local focus = head.Position
	local away = (from.Position - focus) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 0.5 then away.Unit else -head.CFrame.LookVector
	local goal = CFrame.lookAt(focus + away * ZOOM_DISTANCE + Vector3.new(0, 1.5, 0), focus)

	RunService:UnbindFromRenderStep(SHAKE_NAME)
	camera.CameraType = Enum.CameraType.Scriptable
	local elapsed = 0
	RunService:BindToRenderStep(SCENE_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
		elapsed += dt
		if elapsed >= seconds then
			RunService:UnbindFromRenderStep(SCENE_NAME)
			camera.CameraType = Enum.CameraType.Custom
			return
		end
		local t = TweenService:GetValue(math.min(elapsed / 0.5, 1), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local strength = if player:GetAttribute("ShakeOff") == true then 0 else 0.8
		camera.CFrame = from:Lerp(goal, t) * shakeOffset(strength * (1 - elapsed / seconds) ^ 2)
	end)
end

-- "📸 เก็บภาพ" for a few seconds. Roblox takes the picture and asks whether to keep it.
local function offerPhoto()
	sceneToken += 1
	local token = sceneToken
	photo.Visible = true
	-- Out of the way, but still in the picture.
	TweenService:Create(banner, TweenInfo.new(0.3), {
		Size = UDim2.fromScale(1, 0.13),
		Position = UDim2.fromScale(0.5, 0.15),
	}):Play()
	task.delay(PHOTO_SECONDS, function()
		if sceneToken == token then
			photo.Visible = false
			banner.Visible = false
			InviteController.Nudge(2)
		end
	end)
end

local function takePhoto()
	sceneToken += 1 -- the timer above no longer applies
	local token = sceneToken
	photo.Visible = false
	local function hideBanner()
		if sceneToken == token then
			banner.Visible = false
		end
	end
	task.delay(PHOTO_SECONDS, hideBanner)
	task.wait(0.1) -- let the button disappear from the picture
	Capture.take(function(ok)
		hideBanner()
		if not ok then
			HudController.Toast("ถ่ายภาพไม่ได้บนเครื่องนี้")
		end
		InviteController.Nudge(2)
	end)
end

local function legendaryScene(item: Item, position: Vector3, color: Color3)
	if scenePlaying then -- two at once: the first one keeps the stage
		showPopup(item.name, Items.RARITY_NAME[item.rarity], color, 3)
		return
	end
	scenePlaying = true
	sceneToken += 1
	photo.Visible = false
	popup.Visible = false

	freeze(SCENE_SECONDS)
	zoomIn(SCENE_SECONDS)
	flashScreen(Theme.goldLight)
	lightPillar(position, Theme.gold, 5, SCENE_SECONDS)
	burstParticles(position, Theme.goldLight, 90)
	task.delay(0.7, burstParticles, position, color, 60)

	bannerName.Text = item.name
	bannerName.TextColor3 = color
	bannerPrice.Text = if item.value > 0
		then string.format("%s · ฿%s", Items.RARITY_NAME[item.rarity], NumberFormat.short(item.value))
		else Items.RARITY_NAME[item.rarity]
	banner.Visible = true
	banner.Size = UDim2.fromScale(1, 0)
	banner.Position = UDim2.fromScale(0.5, 0.27)
	TweenService:Create(banner, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromScale(1, 0.24),
	}):Play()

	task.delay(SCENE_SECONDS, function()
		scenePlaying = false
		offerPhoto()
	end)
end

local function reveal(itemId: string, position: Vector3)
	local item: Item? = Items.byId[itemId] or Events.itemById[itemId]
	if not item then
		return
	end
	local rarity = item.rarity
	local order = Items.RARITY_ORDER[rarity]
	local color = rarityColor(rarity)
	Sfx.play(rarity)
	if rarity == "Legendary" then
		legendaryScene(item, position, color)
		return
	end
	if rarity == "Epic" then
		-- A short slow reveal: light and glow first, the name half a second later, a second burst.
		lightPillar(position, color, 2.5, EPIC_SECONDS + EPIC_REVEAL)
		edgeGlow(color, EPIC_SECONDS + EPIC_REVEAL)
		burstParticles(position, color, 15 * order)
		if not scenePlaying then
			shakeCamera(0.7, EPIC_SECONDS)
		end
		task.delay(EPIC_REVEAL, function()
			showPopup(item.name, Items.RARITY_NAME[rarity], color, POPUP_SECONDS + order * 0.3)
			burstParticles(position, Theme.goldLight, 40)
		end)
		return
	end
	showPopup(item.name, Items.RARITY_NAME[rarity], color, POPUP_SECONDS + order * 0.3)
	if order >= Items.RARITY_ORDER.Rare then
		burstParticles(position, color, 15 * order)
	end
end

function LootController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "LootReveal"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 6
	gui.Parent = player:WaitForChild("PlayerGui")

	flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Theme.goldLight
	flash.BackgroundTransparency = 1
	flash.Visible = false
	flash.Parent = gui

	popup = Instance.new("Frame")
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.Position = UDim2.fromScale(0.5, 0.32)
	popup.Size = UDim2.fromOffset(360, 110)
	popup.BackgroundColor3 = Theme.redDeep
	popup.BackgroundTransparency = 0.05
	Theme.goldBorder(popup, 3)
	popup.Visible = false
	popup.Parent = gui
	local popupCorner = Instance.new("UICorner")
	popupCorner.CornerRadius = UDim.new(0, 14)
	popupCorner.Parent = popup
	popupScale = Instance.new("UIScale")
	popupScale.Parent = popup

	popupName = Instance.new("TextLabel")
	popupName.Size = UDim2.new(1, -20, 0, 64)
	popupName.Position = UDim2.fromOffset(10, 8)
	popupName.BackgroundTransparency = 1
	popupName.Font = FONT
	popupName.TextScaled = true
	popupName.Parent = popup

	popupRarity = Instance.new("TextLabel")
	popupRarity.Size = UDim2.new(1, -20, 0, 28)
	popupRarity.Position = UDim2.fromOffset(10, 74)
	popupRarity.BackgroundTransparency = 1
	popupRarity.Font = FONT
	popupRarity.TextScaled = true
	popupRarity.Parent = popup

	-- Legendary: a dark band across the screen with the name and price.
	banner = Instance.new("Frame")
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.27)
	banner.Size = UDim2.fromScale(1, 0.24)
	banner.BackgroundColor3 = Color3.new(1, 1, 1)
	banner.BorderSizePixel = 0
	banner.Visible = false
	banner.Parent = gui
	local shade = Instance.new("UIGradient")
	shade.Color = ColorSequence.new(Theme.redDeep)
	shade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.15),
		NumberSequenceKeypoint.new(0.75, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	shade.Parent = banner
	bannerName = Theme.label({
		Size = UDim2.fromScale(0.8, 0.56),
		Position = UDim2.fromScale(0.1, 0.06),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
	}, banner)
	bannerPrice = Theme.label({
		Size = UDim2.fromScale(0.8, 0.28),
		Position = UDim2.fromScale(0.1, 0.64),
		TextColor3 = Theme.goldLight,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
	}, banner)

	photo = Theme.button("📸 เก็บภาพ", "gold", gui)
	photo.AnchorPoint = Vector2.new(0.5, 0)
	photo.Position = UDim2.fromScale(0.5, 0.24)
	photo.Size = UDim2.fromOffset(200, 52)
	photo.Visible = false
	Theme.goldBorder(photo, 3)
	photo.Activated:Connect(takePhoto)
end

function LootController:Start()
	LootFound.OnClientEvent:Connect(function(itemId: unknown, safeContentId: unknown, position: unknown)
		if type(itemId) ~= "string" or typeof(position) ~= "Vector3" then
			return
		end
		local where = position :: Vector3
		if itemId == Items.SAFE_ID and type(safeContentId) == "string" then
			local safeColor = rarityColor("Legendary")
			showPopup(
				Items.byId[Items.SAFE_ID].name .. "!",
				"กำลังงัดตู้...",
				safeColor,
				SAFE_SUSPENSE_SECONDS + 0.2
			)
			if not scenePlaying then
				shakeCamera(0.4, SAFE_SUSPENSE_SECONDS)
			end
			task.delay(SAFE_SUSPENSE_SECONDS, reveal, safeContentId, where)
		else
			reveal(itemId, where)
		end
	end)
end

return LootController
