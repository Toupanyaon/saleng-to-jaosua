--!strict
-- Mirrors player data to things the client can see: Player attributes (HUD, windows),
-- leaderstats (leaderboard) and walk speed. Call Refresh(player) after changing data.
-- Other services can react to every refresh with OnRefresh (e.g. the cargo pile on the vehicle).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CargoLogic = require(Shared.Cargo.CargoLogic)
local CollectionLogic = require(Shared.Collection.CollectionLogic)
local Upgrades = require(Shared.Config.Upgrades)
local ZoneLogic = require(Shared.Zones.ZoneLogic)

local BonusService = require(script.Parent.BonusService)
local DataService = require(script.Parent.DataService)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

local CASH_STAT_NAME = "เงิน"

local PlayerStateService = {}

local refreshCallbacks: { (Player, DataService.PlayerData) -> () } = {}

function PlayerStateService:OnRefresh(callback: (Player, DataService.PlayerData) -> ())
	table.insert(refreshCallbacks, callback)
end

function PlayerStateService:Refresh(player: Player)
	local data = DataService:Get(player)
	if not data then
		return
	end
	local vehicle = Upgrades.vehicle(data.Vehicle)
	local tool = Upgrades.tool(data.Tool)
	local bag = Upgrades.bag(data.BagTier)

	player:SetAttribute("Cash", data.Cash)
	-- Vehicle cargo
	player:SetAttribute("CargoCount", #data.Cargo)
	player:SetAttribute("CargoItems", CargoLogic.encodeCounts(data.Cargo))
	player:SetAttribute("CargoCapacity", vehicle.capacity)
	-- Bag carried on foot
	player:SetAttribute("BagCount", #data.Bag)
	player:SetAttribute("BagItems", CargoLogic.encodeCounts(data.Bag))
	player:SetAttribute("BagCapacity", BonusService:BagCapacity(player))
	player:SetAttribute("BagId", bag.id)
	-- Upgrades and collection
	player:SetAttribute("VehicleId", vehicle.id)
	player:SetAttribute("PaintIndex", Upgrades.paintIndex(data.PaintIndex))
	player:SetAttribute("SpecialPaint", data.SpecialPaint or "")
	local owned = {}
	for id, has in data.Cosmetics do
		if has then
			table.insert(owned, id)
		end
	end
	table.sort(owned)
	player:SetAttribute("Cosmetics", table.concat(owned, ","))
	player:SetAttribute("EquippedHorn", data.EquippedHorn or "")
	player:SetAttribute("EquippedSmoke", data.EquippedSmoke or "")
	player:SetAttribute("EquippedTitle", data.EquippedTitle or "")
	player:SetAttribute("EmpireLevel", data.Empire.Level)
	player:SetAttribute("ToolId", tool.id)
	player:SetAttribute("DigTime", tool.digTime)
	player:SetAttribute("FoundItems", CollectionLogic.encode(data.Index))
	player:SetAttribute("EventItems", CollectionLogic.encode(data.EventItems))
	player:SetAttribute("SetsDone", CollectionLogic.encode(data.CollectionSets))
	player:SetAttribute("UnlockedZones", ZoneLogic.encode(data.UnlockedZones))

	local leaderstats = player:FindFirstChild("leaderstats")
	local cashStat = leaderstats and leaderstats:FindFirstChild(CASH_STAT_NAME)
	if cashStat and cashStat:IsA("NumberValue") then
		cashStat.Value = data.Cash
	end

	for _, callback in refreshCallbacks do
		task.spawn(callback, player, data)
	end
end

function PlayerStateService:Start()
	PlayerEvents.on("passes", function(player)
		PlayerStateService:Refresh(player)
	end)
	DataService:OnLoaded(function(player)
		local leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		local cashStat = Instance.new("NumberValue")
		cashStat.Name = CASH_STAT_NAME
		cashStat.Parent = leaderstats
		leaderstats.Parent = player

		PlayerStateService:Refresh(player)
		local function setWalkSpeed(character: Model)
			local humanoid = character:WaitForChild("Humanoid", 10)
			if humanoid and humanoid:IsA("Humanoid") then
				humanoid.WalkSpeed = Upgrades.WALK_SPEED
			end
		end
		if player.Character then
			task.spawn(setWalkSpeed, player.Character)
		end
		player.CharacterAdded:Connect(setWalkSpeed)
	end)

	Players.PlayerRemoving:Connect(function(player)
		local leaderstats = player:FindFirstChild("leaderstats")
		if leaderstats then
			leaderstats:Destroy()
		end
	end)
end

return PlayerStateService
