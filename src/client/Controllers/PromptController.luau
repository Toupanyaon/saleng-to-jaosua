--!strict
-- Local-only prompt tweaks:
--   * dig prompts use this player's own tool time, so a better tool means a shorter full hold
--     (the server enforces the real cooldown)
--   * prompts with an "Audience" attribute appear only for the players they are for:
--       Owner   the owner of the vehicle or plot (drive, load)
--       Others  everyone else who isn't in the owner's crew (steal)
--       Crew    the owner's crew, while they have something in their bag (load onto it)
--       Riders  whoever may ride along: crew, friends, or anyone if the owner allows it
--       Chasers the robbed player (ChaseOwnerUserId) and their crew (reclaim from a thief, R5)
--     The server still checks who triggered every prompt.
--
-- The hold time must be set before a prompt appears: the default prompt UI reads HoldDuration
-- when it is shown, and a later change makes the bar finish only part-way.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DigLogic = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Dig"):WaitForChild("DigLogic"))

local player = Players.LocalPlayer

local DIG_PROMPT_NAME = "DigPrompt"

local PromptController = {}

local digPrompts: { [ProximityPrompt]: boolean } = {}

-- The tool's dig time divided by the digSpeed bonus (night is slower), like the server's cooldown.
local function currentDigTime(): number?
	local digTime = player:GetAttribute("DigTime")
	local speed = player:GetAttribute("DigSpeed")
	if type(digTime) ~= "number" then
		return nil
	end
	return DigLogic.digTime(digTime, if type(speed) == "number" then speed else 1)
end

local function applyDigTime(prompt: ProximityPrompt)
	local digTime = currentDigTime()
	if digTime and prompt.HoldDuration ~= digTime then
		prompt.HoldDuration = digTime
	end
end

local audiencePrompts: { [ProximityPrompt]: boolean } = {}

local function ownerIdOf(prompt: ProximityPrompt): number?
	local node: Instance? = prompt.Parent
	while node and node ~= Workspace do
		local owner = node:GetAttribute("OwnerUserId")
		if type(owner) == "number" then
			return owner
		end
		node = node.Parent
	end
	return nil
end

-- Whether this player is one of the people the prompt is for.
local function isForMe(prompt: ProximityPrompt): boolean
	if prompt:GetAttribute("Audience") == "Chasers" then
		local robbedId = prompt:GetAttribute("ChaseOwnerUserId")
		if robbedId == player.UserId then
			return true
		end
		local robbed = if type(robbedId) == "number" then Players:GetPlayerByUserId(robbedId) else nil
		local crewId = player:GetAttribute("CrewId")
		return robbed ~= nil and crewId ~= nil and robbed:GetAttribute("CrewId") == crewId
	end
	local ownerId = ownerIdOf(prompt)
	if not ownerId then
		return true
	end
	local audience = prompt:GetAttribute("Audience")
	local mine = ownerId == player.UserId
	if audience == "Owner" then
		return mine
	elseif mine then
		return false
	end
	local owner = Players:GetPlayerByUserId(ownerId)
	local crewId = player:GetAttribute("CrewId")
	local sameCrew = owner ~= nil and crewId ~= nil and owner:GetAttribute("CrewId") == crewId
	if audience == "Crew" then
		local bag = player:GetAttribute("BagCount")
		return sameCrew and type(bag) == "number" and bag > 0
	elseif audience == "Riders" then
		local friends = player:GetAttribute("FriendIds")
		return sameCrew
			or (owner ~= nil and owner:GetAttribute("SeatsOpen") == true)
			or (type(friends) == "string" and string.find(friends, "," .. ownerId .. ",", 1, true) ~= nil)
	end
	return not sameCrew -- "Others"
end

-- The server says when a prompt is useful ("Shown", see server/Prompts); this screen adds who for.
local function applyAudience(prompt: ProximityPrompt)
	local wanted = prompt:GetAttribute("Shown") ~= false and isForMe(prompt)
	if prompt.Enabled ~= wanted then
		prompt.Enabled = wanted
	end
end

local function applyAllAudiences()
	for prompt in audiencePrompts do
		applyAudience(prompt)
	end
end

local function watchPlayer(other: Player)
	other:GetAttributeChangedSignal("CrewId"):Connect(applyAllAudiences)
	if other == player then
		other:GetAttributeChangedSignal("FriendIds"):Connect(applyAllAudiences)
		other:GetAttributeChangedSignal("BagCount"):Connect(applyAllAudiences)
	else
		other:GetAttributeChangedSignal("SeatsOpen"):Connect(applyAllAudiences)
	end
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
	if instance:GetAttribute("Audience") ~= nil and not audiencePrompts[instance] then
		audiencePrompts[instance] = true
		applyAudience(instance)
		local function apply()
			applyAudience(instance)
		end
		instance:GetPropertyChangedSignal("Enabled"):Connect(apply)
		instance:GetAttributeChangedSignal("Shown"):Connect(apply)
		instance.Destroying:Connect(function()
			audiencePrompts[instance] = nil
		end)
	end
end

function PromptController:Start()
	for _, descendant in Workspace:GetDescendants() do
		track(descendant)
	end
	Workspace.DescendantAdded:Connect(track) -- new piles, vehicles, garbage-truck events

	Players.PlayerAdded:Connect(watchPlayer)
	for _, other in Players:GetPlayers() do
		watchPlayer(other)
	end

	local function applyAll()
		for prompt in digPrompts do
			applyDigTime(prompt)
		end
	end
	player:GetAttributeChangedSignal("DigTime"):Connect(applyAll)
	player:GetAttributeChangedSignal("DigSpeed"):Connect(applyAll)
end

return PromptController
