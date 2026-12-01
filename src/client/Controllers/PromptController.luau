--!strict
-- Local-only prompt tweaks:
--   * dig prompts use this player's own tool time, so a better tool means a shorter full hold
--     (the server enforces the real cooldown)
--   * the player's own StealPrompt is hidden, so nobody sees "steal from yourself"
--
-- The hold time must be set before a prompt appears: the default prompt UI reads HoldDuration
-- when it is shown, and a later change makes the bar finish only part-way.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local DIG_PROMPT_NAME = "DigPrompt"

local PromptController = {}

local digPrompts: { [ProximityPrompt]: boolean } = {}

local function currentDigTime(): number?
	local digTime = player:GetAttribute("DigTime")
	return if type(digTime) == "number" then digTime else nil
end

local function applyDigTime(prompt: ProximityPrompt)
	local digTime = currentDigTime()
	if digTime and prompt.HoldDuration ~= digTime then
		prompt.HoldDuration = digTime
	end
end

local function track(instance: Instance)
	if instance:IsA("ProximityPrompt") and instance.Name == DIG_PROMPT_NAME and not digPrompts[instance] then
		digPrompts[instance] = true
		applyDigTime(instance)
		instance.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				digPrompts[instance] = nil
			end
		end)
	end
end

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
	for _, descendant in Workspace:GetDescendants() do
		track(descendant)
	end
	Workspace.DescendantAdded:Connect(track) -- new piles, e.g. garbage-truck events

	player:GetAttributeChangedSignal("DigTime"):Connect(function()
		for prompt in digPrompts do
			applyDigTime(prompt)
		end
	end)

	if player.Character then
		task.spawn(hideOwnStealPrompt, player.Character)
	end
	player.CharacterAdded:Connect(hideOwnStealPrompt)
end

return PromptController
