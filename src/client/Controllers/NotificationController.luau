--!strict
-- Asks once per visit whether Roblox may notify this player outside the game (the warehouse is
-- full, the login reward is waiting). Only after the tutorial and a while of playing. Roblox
-- shows its own prompt and never asks children or people it asked recently.

local ExperienceNotificationService = game:GetService("ExperienceNotificationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tutorial = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Tutorial"))
local Window = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Window"))

local player = Players.LocalPlayer

local PLAY_SECONDS = 15 * 60
local CHECK_SECONDS = 5

local NotificationController = {}

function NotificationController:Start()
	task.wait(PLAY_SECONDS)
	while player:GetAttribute("TutorialStep") ~= Tutorial.DONE_STEP or Window.anyOpen() do
		task.wait(CHECK_SECONDS)
	end
	local ok, canAsk = pcall(function()
		return ExperienceNotificationService:CanPromptOptInAsync()
	end)
	if ok and canAsk then
		pcall(function()
			ExperienceNotificationService:PromptOptIn()
		end)
	end
end

return NotificationController
