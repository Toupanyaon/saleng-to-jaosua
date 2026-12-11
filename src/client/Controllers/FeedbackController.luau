--!strict
-- The small sounds and effects of everyday actions: button clicks, digging, loading, selling,
-- upgrades. Big moments have their own controllers (LootController, ZoneController...).
-- Everything here follows what the server already did; nothing is decided.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HttpService = game:GetService("HttpService")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent
local ZoneUnlocked = Remotes:WaitForChild("ZoneUnlocked") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local Sfx = require(UI:WaitForChild("Sfx"))
local Theme = require(UI:WaitForChild("Theme"))

local player = Players.LocalPlayer

local DIG_PROMPT = "DigPrompt"
local BIG_SALE = 1000 -- at least this much, and a tenth of what they had, is a big moment
local DIG_SOUND_EVERY = 0.35

local FeedbackController = {}

local function number(name: string): number?
	local value = player:GetAttribute(name)
	return if type(value) == "number" then value else nil
end

-- Calls back with (old, new) when a number attribute changes; not for the first value.
local function onNumber(name: string, callback: (number, number) -> ())
	local last = number(name)
	player:GetAttributeChangedSignal(name):Connect(function()
		local now = number(name)
		if last and now and now ~= last then
			callback(last, now)
		end
		last = now
	end)
end

local function sparkle(color: Color3, count: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local at = Instance.new("Attachment")
	at.Parent = root
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.7
	emitter.Rate = 0
	emitter.Speed = NumberRange.new(6, 12)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Lifetime = NumberRange.new(0.5, 1)
	emitter.Size = NumberSequence.new(0.5, 0)
	emitter.Parent = at
	emitter:Emit(count)
	Debris:AddItem(at, 2)
end

-- A puff of dust from the pile, and the pile squashes for a moment.
local function digPuff(part: BasePart)
	Sfx.play("dig", part)
	local at = Instance.new("Attachment")
	at.Position = Vector3.new(0, part.Size.Y / 2, 0)
	at.Parent = part
	local dust = Instance.new("ParticleEmitter")
	dust.Color = ColorSequence.new(part.Color)
	dust.Rate = 0
	dust.Speed = NumberRange.new(4, 9)
	dust.SpreadAngle = Vector2.new(70, 70)
	dust.EmissionDirection = Enum.NormalId.Top
	dust.Acceleration = Vector3.new(0, -18, 0)
	dust.Lifetime = NumberRange.new(0.4, 0.7)
	dust.Size = NumberSequence.new(0.5, 0.1)
	dust.Parent = at
	dust:Emit(8)
	Debris:AddItem(at, 1.5)
end

-- While the dig button is held: digging noises straight away, without waiting for the server.
local function watchDigging()
	local digging: ProximityPrompt? = nil
	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt, who)
		local part = prompt.Parent
		if who ~= player or prompt.Name ~= DIG_PROMPT or not part or not part:IsA("BasePart") then
			return
		end
		digging = prompt
		while digging == prompt and part.Parent do
			digPuff(part)
			task.wait(DIG_SOUND_EVERY)
		end
	end)
	ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt, who)
		if who == player and prompt == digging then
			digging = nil
		end
	end)
end

local function watchButton(object: Instance)
	if object:IsA("GuiButton") and object:FindFirstAncestorOfClass("ScreenGui") then
		object.Activated:Connect(function()
			Sfx.play("click")
		end)
	end
end

local function dailyClaimed(): boolean?
	local raw = player:GetAttribute("DailyState")
	if type(raw) ~= "string" then
		return nil
	end
	local ok, state = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok and type(state) == "table" then state.canClaim == false else nil
end

function FeedbackController:Start()
	local playerGui = player:WaitForChild("PlayerGui")
	playerGui.DescendantAdded:Connect(watchButton)
	for _, object in playerGui:GetDescendants() do
		watchButton(object)
	end
	watchDigging()

	onNumber("Cash", function(old, new)
		local gained = new - old
		if gained >= math.max(BIG_SALE, old * 0.1) then
			Sfx.play("bigCash")
			sparkle(Theme.gold, 25)
		elseif gained > 0 then
			Sfx.play("cash")
		end
	end)
	onNumber("CargoCount", function(old, new)
		if new > old then
			Sfx.play("load")
		end
	end)
	onNumber("EmpireLevel", function(old, new)
		if new > old then
			Sfx.play("unlock")
		end
	end)

	for _, name in { "VehicleId", "ToolId", "BagId" } do
		local last = player:GetAttribute(name)
		player:GetAttributeChangedSignal(name):Connect(function()
			local now = player:GetAttribute(name)
			if last ~= nil and now ~= last then
				Sfx.play("upgrade")
				sparkle(Theme.goldLight, 30)
			end
			last = now
		end)
	end

	local claimed = dailyClaimed()
	player:GetAttributeChangedSignal("DailyState"):Connect(function()
		local now = dailyClaimed()
		if claimed == false and now == true then
			Sfx.play("reward")
			sparkle(Theme.gold, 40)
		end
		claimed = now
	end)

	ZoneUnlocked.OnClientEvent:Connect(function()
		Sfx.play("unlock")
	end)
	Notify.OnClientEvent:Connect(function(_, kind)
		if kind == "Danger" then
			Sfx.play("stolen")
			-- A red flash at the edges of the screen: something was taken.
			local gui = Instance.new("ScreenGui")
			gui.IgnoreGuiInset = true
			local edge = Instance.new("Frame")
			edge.BackgroundTransparency = 1
			edge.Size = UDim2.fromScale(1, 1)
			edge.Parent = gui
			local stroke = Instance.new("UIStroke")
			stroke.Color = Theme.danger
			stroke.Thickness = 14
			stroke.LineJoinMode = Enum.LineJoinMode.Miter
			stroke.Parent = edge
			gui.Parent = playerGui
			TweenService:Create(stroke, TweenInfo.new(0.8), { Transparency = 1 }):Play()
			Debris:AddItem(gui, 1)
		end
	end)
end

return FeedbackController
