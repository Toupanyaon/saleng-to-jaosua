--!strict
-- The "🏆 สำเร็จ!" moment when an achievement is done (Net.AchievementDone): a gold banner pops in
-- under the top bar with the name and the cash, plus a fanfare and a burst of gold confetti. A new
-- free title gets its own line. Several at once are shown one after another.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Achievements = require(Config:WaitForChild("Achievements"))
local Cosmetics = require(Config:WaitForChild("Cosmetics"))
local NumberFormat = require(Shared:WaitForChild("Economy"):WaitForChild("NumberFormat"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Sfx = require(UI:WaitForChild("Sfx"))
local Theme = require(UI:WaitForChild("Theme"))

local player = Players.LocalPlayer

local SHOW_SECONDS = 3
local CONFETTI = 24

local AchievementController = {}

type Pending = { id: string, reward: number, title: string? }
local queue: { Pending } = {}
local showing = false
local gui: ScreenGui
local banner: Frame
local nameLabel: TextLabel
local extraLabel: TextLabel
local scale: UIScale

-- Gold squares that burst out of the banner and fall away.
local function confetti()
	if player:GetAttribute("EffectsOff") == true then
		return
	end
	for _ = 1, CONFETTI do
		local bit = Instance.new("Frame")
		bit.Size = UDim2.fromOffset(math.random(6, 11), math.random(6, 11))
		bit.AnchorPoint = Vector2.new(0.5, 0.5)
		bit.Position = UDim2.new(0.5, math.random(-160, 160), 0, 150)
		bit.BackgroundColor3 = if math.random() < 0.5 then Theme.gold else Theme.goldLight
		bit.BorderSizePixel = 0
		bit.Rotation = math.random(0, 90)
		bit.Parent = gui
		local fall = TweenService:Create(bit, TweenInfo.new(1.1 + math.random() * 0.6, Enum.EasingStyle.Quad), {
			Position = UDim2.new(0.5, math.random(-320, 320), 0, math.random(320, 520)),
			Rotation = math.random(180, 540),
			BackgroundTransparency = 1,
		})
		fall:Play()
		fall.Completed:Connect(function()
			bit:Destroy()
		end)
	end
end

local function showNext()
	local item = table.remove(queue, 1)
	if not item then
		showing = false
		return
	end
	showing = true
	local achievement = Achievements.byId[item.id]
	nameLabel.Text = if achievement then achievement.icon .. " " .. achievement.name else item.id
	local extra = if item.reward > 0 then "+฿" .. NumberFormat.short(item.reward) else ""
	local title = item.title and Cosmetics.byId[item.title]
	if title then
		extra ..= (if extra ~= "" then "  ·  " else "") .. "ได้ฉายาใหม่ " .. title.icon .. " " .. title.name
	end
	extraLabel.Text = extra
	banner.Visible = true
	scale.Scale = 0.3
	banner.BackgroundTransparency = 0
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	Sfx.play("achievement")
	confetti()
	task.delay(SHOW_SECONDS, function()
		local shrink = TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Scale = 0 })
		shrink:Play()
		shrink.Completed:Wait()
		banner.Visible = false
		showNext()
	end)
end

function AchievementController:Init()
	gui = Instance.new("ScreenGui")
	gui.Name = "Achievement"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.Parent = player:WaitForChild("PlayerGui")

	banner = Instance.new("Frame")
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, 96)
	banner.Size = UDim2.fromOffset(440, 104)
	banner.BackgroundColor3 = Theme.redDeep
	banner.Visible = false
	banner.Parent = gui
	Theme.corner(banner, 14)
	Theme.goldBorder(banner, 3)
	scale = Instance.new("UIScale")
	scale.Parent = banner

	Theme.label({
		Size = UDim2.new(1, -20, 0, 36),
		Position = UDim2.fromOffset(10, 4),
		Text = "🏆 สำเร็จ!",
		TextColor3 = Theme.gold,
	}, banner)
	nameLabel = Theme.label({
		Size = UDim2.new(1, -20, 0, 32),
		Position = UDim2.fromOffset(10, 40),
		TextColor3 = Theme.white,
	}, banner)
	extraLabel = Theme.label({
		Size = UDim2.new(1, -20, 0, 24),
		Position = UDim2.fromOffset(10, 74),
		TextColor3 = Theme.goldLight,
		TextScaled = false,
		TextSize = 18,
	}, banner)
end

function AchievementController:Start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AchievementDone") :: RemoteEvent
	remote.OnClientEvent:Connect(function(id: unknown, reward: unknown, title: unknown)
		if type(id) ~= "string" then
			return
		end
		table.insert(queue, {
			id = id,
			reward = if type(reward) == "number" then reward else 0,
			title = if type(title) == "string" then title else nil,
		})
		if not showing then
			showNext()
		end
	end)
end

return AchievementController
