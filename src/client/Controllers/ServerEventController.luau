--!strict
-- What the rotating server event looks like on this screen (ServerEventService runs the rules):
-- a banner in the left column with time left, and the downpour (rain around the camera, a darker
-- and greyer picture). Everything here is local to this player's screen.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ServerEventLogic = require(Shared:WaitForChild("Events"):WaitForChild("ServerEventLogic"))
local ServerEvents = require(Shared:WaitForChild("Config"):WaitForChild("ServerEvents"))

local UI = script.Parent.Parent:WaitForChild("UI")
local LeftColumn = require(UI:WaitForChild("LeftColumn"))
local Theme = require(UI:WaitForChild("Theme"))

local RAIN_HEIGHT = 12 -- studs above the camera
local RAIN_AREA = 60 -- studs wide around the camera

local ServerEventController = {}

local banner: Frame
local label: TextLabel
local rainPart: Part? = nil
local rainTint: ColorCorrectionEffect? = nil

local function clock(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function eventText(kind: string): string?
	if kind == "dealer" then
		local category = Workspace:GetAttribute("DealerCategory")
		if type(category) ~= "string" then
			return nil
		end
		return string.format(
			"🚐 เซียนเหมา%s x%d",
			ServerEvents.CATEGORY_NAMES[category] or category,
			ServerEvents.DEALER_MULT
		)
	elseif kind == "rain" then
		return string.format(
			"🌧️ ฝนตกห่าใหญ่ · โชค x%s",
			tostring(ServerEvents.RAIN_LUCK)
		)
	elseif kind == "truck" then
		return "🚛 รถขยะมาเทกอง"
	end
	return nil
end

local function startRain()
	if rainPart then
		return
	end
	local p = Instance.new("Part")
	p.Name = "RainCloud"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(RAIN_AREA, 1, RAIN_AREA)
	-- Tuned in Studio: thin grey-blue streaks close above the camera read as heavy rain.
	local drops = Instance.new("ParticleEmitter")
	drops.EmissionDirection = Enum.NormalId.Bottom
	drops.Rate = 1500 -- Roblox lowers it further on weak devices
	drops.Lifetime = NumberRange.new(0.6, 0.7)
	drops.Speed = NumberRange.new(50, 55)
	drops.Size = NumberSequence.new(0.2)
	drops.Squash = NumberSequence.new(3) -- tall thin streaks
	drops.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	drops.Color = ColorSequence.new(Color3.fromRGB(170, 185, 210))
	drops.Transparency = NumberSequence.new(0.2)
	drops.LightInfluence = 0
	drops.Parent = p
	p.Parent = Workspace.CurrentCamera
	rainPart = p

	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "RainTint"
	tint.Brightness = -0.08
	tint.Saturation = -0.3
	tint.TintColor = Color3.fromRGB(215, 225, 240)
	tint.Parent = Lighting
	rainTint = tint
end

local function stopRain()
	if rainPart then
		rainPart:Destroy()
		rainPart = nil
	end
	if rainTint then
		rainTint:Destroy()
		rainTint = nil
	end
end

local function refresh()
	local now = Workspace:GetServerTimeNow()
	if ServerEventLogic.active(Workspace:GetAttribute("RainEndsAt"), now) then
		startRain()
	else
		stopRain()
	end

	local kind = Workspace:GetAttribute("ServerEvent")
	local endsAt = Workspace:GetAttribute("ServerEventEndsAt")
	local text = if type(kind) == "string" then eventText(kind) else nil
	if text and type(endsAt) == "number" and now < endsAt then
		label.Text = string.format("%s · %s", text, clock(endsAt - now))
		banner.Visible = true
	else
		banner.Visible = false
	end
end

function ServerEventController:Init()
	banner = LeftColumn.add(34, 4)
	banner.Visible = false
	Theme.panel(banner, Theme.redDeep)
	label = Theme.label({
		Size = UDim2.new(1, -16, 1, -8),
		Position = UDim2.fromOffset(8, 4),
		TextColor3 = Theme.goldLight,
	}, banner)
end

function ServerEventController:Start()
	RunService.RenderStepped:Connect(function()
		local p = rainPart
		local camera = Workspace.CurrentCamera
		if p and camera then
			p.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, RAIN_HEIGHT, 0))
		end
	end)
	task.spawn(function()
		while true do
			refresh()
			task.wait(0.5)
		end
	end)
end

return ServerEventController
