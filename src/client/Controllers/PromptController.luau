--!strict
-- Local-only prompt tweaks:
--   * dig prompts use this player's own tool time, so a better tool means a shorter full hold
--     (the server enforces the real cooldown)
--   * vehicle prompts carry an "Audience" attribute: "Owner" prompts (drive, load) are hidden on
--     other players' screens, "Others" prompts (steal) are hidden on the owner's screen.
--     The server still checks who triggered every prompt.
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

-- True when this player should not see the prompt at all.
local function hiddenForMe(prompt: ProximityPrompt): boolean
	local audience = prompt:GetAttribute("Audience")
	if audience ~= "Owner" and audience ~= "Others" then
		return false
	end
	local node: Instance? = prompt.Parent
	while node and node ~= Workspace do
		local owner = node:GetAttribute("OwnerUserId")
		if owner ~= nil then
			local mine = owner == player.UserId
			return if audience == "Owner" then not mine else mine
		end
		node = node.Parent
	end
	return false
end

local function track(instance: Instance)
	if not instance:IsA("ProximityPrompt") then
		return
	end
	if instance.Name == DIG_PROMPT_NAME and not digPrompts[instance] then
		digPrompts[instance] = true
		applyDigTime(instance)
		instance.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				digPrompts[instance] = nil
			end
		end)
	end
	if hiddenForMe(instance) then
		instance.Enabled = false
		-- The server may toggle Enabled for everyone; turn it back off locally each time.
		instance:GetPropertyChangedSignal("Enabled"):Connect(function()
			if instance.Enabled then
				instance.Enabled = false
			end
		end)
	end
end

function PromptController:Start()
	for _, descendant in Workspace:GetDescendants() do
		track(descendant)
	end
	Workspace.DescendantAdded:Connect(track) -- new piles, vehicles, garbage-truck events

	player:GetAttributeChangedSignal("DigTime"):Connect(function()
		for prompt in digPrompts do
			applyDigTime(prompt)
		end
	end)
end

return PromptController
