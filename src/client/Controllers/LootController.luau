--!strict
-- The reveal when a dig finds something. Feedback grows with rarity (see game-feel-juice):
-- Common = small pop, Rare = particles, Epic = + camera shake, Legendary = + screen flash.
-- Old safes get a short "prying it open" beat before the contents show. The server already
-- decided what was found; this only animates it.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared:WaitForChild("Config"):WaitForChild("Items"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local LootFound = Remotes:WaitForChild("LootFound") :: RemoteEvent

local player = Players.LocalPlayer

local FONT = Theme.font
local SAFE_SUSPENSE_SECONDS = 1.2
local POPUP_SECONDS = 1.6

local LootController = {}

local gui: ScreenGui
local popup: Frame
local popupName: TextLabel
local popupRarity: TextLabel
local popupScale: UIScale
local flash: Frame
local popupToken = 0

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

local function burstParticles(position: Vector3, color: Color3, count: number)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = position + Vector3.new(0, 3, 0)
	anchor.Parent = Workspace

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.8
	emitter.Rate = 0
	emitter.Speed = NumberRange.new(10, 18)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Size = NumberSequence.new(0.6, 0)
	emitter.Parent = anchor
	emitter:Emit(count)
	Debris:AddItem(anchor, 2)
end

local function shakeCamera(strength: number, duration: number)
	local elapsed = 0
	local name = "LootShake"
	RunService:UnbindFromRenderStep(name)
	RunService:BindToRenderStep(name, Enum.RenderPriority.Camera.Value + 1, function(dt)
		elapsed += dt
		local camera = Workspace.CurrentCamera
		if elapsed >= duration or not camera then
			RunService:UnbindFromRenderStep(name)
			return
		end
		local falloff = 1 - elapsed / duration
		local offset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * strength * falloff
		camera.CFrame *= CFrame.new(offset)
	end)
end

local function flashScreen()
	flash.BackgroundTransparency = 0.2
	flash.Visible = true
	local fade = TweenService:Create(flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 })
	fade:Play()
	fade.Completed:Once(function()
		flash.Visible = false
	end)
end

local function reveal(itemId: string, position: Vector3)
	local item = Items.byId[itemId]
	if not item then
		return
	end
	local order = Items.RARITY_ORDER[item.rarity]
	local color = rarityColor(item.rarity)
	showPopup(item.name, Items.RARITY_NAME[item.rarity], color, POPUP_SECONDS + order * 0.3)

	if order >= Items.RARITY_ORDER.Rare then
		burstParticles(position, color, 15 * order)
	end
	if order >= Items.RARITY_ORDER.Epic then
		shakeCamera(if order >= Items.RARITY_ORDER.Legendary then 1.2 else 0.6, 0.4)
	end
	if order >= Items.RARITY_ORDER.Legendary then
		flashScreen()
	end
end

function LootController:Init()
	gui = Instance.new("ScreenGui")
	gui.Name = "LootReveal"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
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
			shakeCamera(0.4, SAFE_SUSPENSE_SECONDS)
			task.delay(SAFE_SUSPENSE_SECONDS, reveal, safeContentId, where)
		else
			reveal(itemId, where)
		end
	end)
end

return LootController
