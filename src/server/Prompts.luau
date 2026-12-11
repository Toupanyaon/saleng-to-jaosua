--!strict
-- Prompts with an "Audience" attribute are hidden on some players' screens by PromptController,
-- which overrides Enabled locally. Turning one on or off goes through here so the client still
-- knows what the server wants (the "Shown" attribute) after it has hidden the prompt.

local Prompts = {}

function Prompts.setShown(prompt: ProximityPrompt, shown: boolean)
	prompt:SetAttribute("Shown", shown)
	prompt.Enabled = shown
end

return Prompts
