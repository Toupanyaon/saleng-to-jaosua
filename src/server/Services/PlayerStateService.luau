--!strict
-- Mirrors player data to things the client can see: Player attributes (HUD), leaderstats
-- (leaderboard) and the character's walk speed. Call Refresh(player) after changing data.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CargoLogic = require(Shared.Cargo.CargoLogic)
local CollectionLogic = require(Shared.Collection.CollectionLogic)
local Upgrades = require(Shared.Config.Upgrades)

local DataService = require(script.Parent.DataService)

local CASH_STAT_NAME = "เงิน"

local PlayerStateService = {}

local function applyWalkSpeed(player: Player, walkSpeed: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = walkSpeed
	end
end

function PlayerStateService:Refresh(player: Player)
	local data = DataService:Get(player)
	if not data then
		return
	end
	local vehicle = Upgrades.vehicle(data.Vehicle)
	local tool = Upgrades.tool(data.Tool)

	player:SetAttribute("Cash", data.Cash)
	player:SetAttribute("CargoCount", #data.Cargo)
	player:SetAttribute("CargoItems", CargoLogic.encodeCounts(data.Cargo)) -- for the inventory window
	player:SetAttribute("FoundItems", CollectionLogic.encode(data.Index)) -- for the collection book
	player:SetAttribute("CargoCapacity", vehicle.capacity)
	player:SetAttribute("VehicleId", vehicle.id)
	player:SetAttribute("ToolId", tool.id)
	player:SetAttribute("DigTime", tool.digTime)

	local leaderstats = player:FindFirstChild("leaderstats")
	local cashStat = leaderstats and leaderstats:FindFirstChild(CASH_STAT_NAME)
	if cashStat and cashStat:IsA("NumberValue") then
		cashStat.Value = data.Cash
	end

	applyWalkSpeed(player, vehicle.walkSpeed)
end

function PlayerStateService:Start()
	DataService:OnLoaded(function(player)
		local leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		local cashStat = Instance.new("NumberValue")
		cashStat.Name = CASH_STAT_NAME
		cashStat.Parent = leaderstats
		leaderstats.Parent = player

		PlayerStateService:Refresh(player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Humanoid")
			PlayerStateService:Refresh(player)
		end)
	end)

	Players.PlayerRemoving:Connect(function(player)
		local leaderstats = player:FindFirstChild("leaderstats")
		if leaderstats then
			leaderstats:Destroy()
		end
	end)
end

return PlayerStateService
