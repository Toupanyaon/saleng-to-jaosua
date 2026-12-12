--!strict
-- The chase after a steal (Net.Stolen, R5): a red banner counting down "ไล่ทวงคืนภายใน N วิ" and a
-- red line from the robbed player to the thief, until time runs out or the thief's "🦹 ขโมย!"
-- sign is gone (reclaimed, sold or loaded). The alarm sound and red screen edge come from the
-- "Danger" toast the server sends with it (FeedbackController). Display only: the server decides.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))

local player = Players.LocalPlayer

local ChaseController = {}

local gui: ScreenGui
local banner: Frame
local label: TextLabel
local scale: UIScale
local token = 0

local function rootOf(who: Player): BasePart?
	local character = who.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function signOn(thief: Player): boolean
	local character = thief.Character
	local head = character and character:FindFirstChild("Head")
	return head ~= nil and head:FindFirstChild("ThiefSign") ~= nil
end

local function start(thief: Player, seconds: number)
	token += 1
	local mine = token
	local endsAt = os.clock() + seconds

	-- A red line from me to the thief, redrawn every frame (characters respawn).
	local holder = Instance.new("Folder")
	holder.Name = "ChaseLine"
	holder.Parent = Workspace.CurrentCamera
	local beam = Instance.new("Beam")
	beam.Color = ColorSequence.new(Color3.fromRGB(255, 60, 50))
	beam.Transparency = NumberSequence.new(0.15)
	beam.LightEmission = 1
	beam.FaceCamera = true
	beam.Width0 = 0.6
	beam.Width1 = 0.6
	beam.Segments = 1
	beam.Parent = holder

	banner.Visible = true
	scale.Scale = 0.4
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()

	local connection: RBXScriptConnection
	local function stop()
		connection:Disconnect()
		holder:Destroy()
		if token == mine then
			banner.Visible = false
		end
	end
	connection = RunService.RenderStepped:Connect(function()
		local left = endsAt - os.clock()
		if token ~= mine or left <= 0 or thief.Parent ~= Players or (left < seconds - 1 and not signOn(thief)) then
			stop()
			return
		end
		label.Text = string.format(
			"🚨 โดน %s ขโมย! ไล่ทวงคืนภายใน %d วิ",
			thief.DisplayName,
			math.ceil(left)
		)
		local myRoot, thiefRoot = rootOf(player), rootOf(thief)
		local a0 = myRoot and myRoot:FindFirstChild("ChaseFrom") :: Attachment?
		local a1 = thiefRoot and thiefRoot:FindFirstChild("ChaseTo") :: Attachment?
		if myRoot and not a0 then
			a0 = Instance.new("Attachment")
			a0.Name = "ChaseFrom"
			a0.Parent = myRoot
		end
		if thiefRoot and not a1 then
			a1 = Instance.new("Attachment")
			a1.Name = "ChaseTo"
			a1.Parent = thiefRoot
		end
		beam.Attachment0 = a0
		beam.Attachment1 = a1
	end)
end

function ChaseController:Init()
	gui = Instance.new("ScreenGui")
	gui.Name = "Chase"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 15
	gui.Parent = player:WaitForChild("PlayerGui")

	banner = Instance.new("Frame")
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, 210)
	banner.Size = UDim2.fromOffset(460, 52)
	banner.BackgroundColor3 = Color3.fromRGB(150, 20, 20)
	banner.Visible = false
	banner.Parent = gui
	Theme.corner(banner, 12)
	Theme.goldBorder(banner, 3)
	scale = Instance.new("UIScale")
	scale.Parent = banner
	label = Theme.label({
		Size = UDim2.new(1, -16, 1, -8),
		Position = UDim2.fromOffset(8, 4),
		TextColor3 = Theme.white,
	}, banner)
end

function ChaseController:Start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Stolen") :: RemoteEvent
	remote.OnClientEvent:Connect(function(thief: unknown, _itemId: unknown, seconds: unknown)
		if typeof(thief) == "Instance" and (thief :: Instance):IsA("Player") and type(seconds) == "number" then
			start(thief :: Player, seconds)
		end
	end)
end

return ChaseController
