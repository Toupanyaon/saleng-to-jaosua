--!strict
-- Bought horns: H (or the on-screen button on phones) honks while driving, and everyone nearby
-- hears it. The server checks the horn and the cooldown.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Horn = Remotes:WaitForChild("Horn") :: RemoteEvent
local HornPlayed = Remotes:WaitForChild("HornPlayed") :: RemoteEvent

local Sfx = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Sfx"))

local ACTION = "Horn"

local player = Players.LocalPlayer

local HornController = {}

local driving = false
local bound = false

local function onAction(_: string, state: Enum.UserInputState): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		Horn:FireServer()
	end
	return Enum.ContextActionResult.Sink
end

local function refresh()
	local horn = player:GetAttribute("EquippedHorn")
	local want = driving and type(horn) == "string" and horn ~= ""
	if want == bound then
		return
	end
	bound = want
	if want then
		ContextActionService:BindAction(ACTION, onAction, true, Enum.KeyCode.H, Enum.KeyCode.ButtonL3)
		ContextActionService:SetTitle(ACTION, "📯")
	else
		ContextActionService:UnbindAction(ACTION)
	end
end

local function onCharacter(character: Model)
	driving = false
	refresh()
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.Seated:Connect(function(active, seat)
		driving = active and seat ~= nil and seat.Name == "DriverSeat"
		refresh()
	end)
	humanoid.Died:Connect(function()
		driving = false
		refresh()
	end)
end

function HornController:Start()
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	player:GetAttributeChangedSignal("EquippedHorn"):Connect(refresh)
	HornPlayed.OnClientEvent:Connect(function(chassis: unknown, horn: unknown)
		if typeof(chassis) == "Instance" and chassis:IsA("BasePart") and type(horn) == "string" then
			Sfx.play(horn, chassis)
		end
	end)
end

return HornController
