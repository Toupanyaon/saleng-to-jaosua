--!strict
-- Local-only prompt tweaks:
--   * dig prompts show this player's own tool time (the server enforces the real cooldown)
--   * the player's own StealPrompt is hidden, so nobody sees "steal from yourself"

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local player = Players.LocalPlayer

local PromptController = {}

local function hideOwnStealPrompt(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local prompt = root and root:WaitForChild("StealPrompt", 10)
	if not prompt or not prompt:IsA("ProximityPrompt") then
		return
	end
	prompt.Enabled = false
	-- The server toggles Enabled for everyone else; turn it back off locally each time.
	prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
		if prompt.Enabled then
			prompt.Enabled = false
		end
	end)
end

function PromptController:Start()
	ProximityPromptService.PromptShown:Connect(function(prompt)
		if prompt.Name == "DigPrompt" then
			local digTime = player:GetAttribute("DigTime")
			if type(digTime) == "number" then
				prompt.HoldDuration = digTime
			end
		end
	end)

	if player.Character then
		task.spawn(hideOwnStealPrompt, player.Character)
	end
	player.CharacterAdded:Connect(hideOwnStealPrompt)
end

return PromptController
