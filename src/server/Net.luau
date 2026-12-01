--!strict
-- Creates every RemoteEvent once, in ReplicatedStorage.Remotes. Server code requires this module;
-- client code waits for the instances by name.
--
--   BuyUpgrade  client -> server  (kind: "Vehicle" | "Tool")      server picks the tier and price
--   LootFound   server -> client  (itemId, safeContentId?, position)
--   Notify      server -> client  (text, rarity?)                  toast message

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = ReplicatedStorage:FindFirstChild("Remotes")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	folder.Parent = ReplicatedStorage
end

local function event(name: string): RemoteEvent
	local existing = (folder :: Instance):FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

return {
	BuyUpgrade = event("BuyUpgrade"),
	LootFound = event("LootFound"),
	Notify = event("Notify"),
}
