--!strict
-- Studio-only shortcuts for testing late-game content. While playing, switch to the server view
-- and run in the command bar, e.g.:
--   game.Players:GetPlayers()[1]:SetAttribute("DebugCash", 100000000)
--   game.Players:GetPlayers()[1]:SetAttribute("DebugVehicle", "jaosuaTruck")
--   game.Players:GetPlayers()[1]:SetAttribute("DebugGiveItem", "can:5")   -- into the bag
--   game.Players:GetPlayers()[1]:SetAttribute("DebugMarkFound", "can,steelBar") -- book only
--   game.Players:GetPlayers()[1]:SetAttribute("DebugClearBag", true)
--   game.Players:GetPlayers()[1]:SetAttribute("DebugChase", "can")  -- you as your own thief
-- Live servers never listen to these.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Items = require(ReplicatedStorage:WaitForChild("Shared").Config.Items)
local Upgrades = require(ReplicatedStorage:WaitForChild("Shared").Config.Upgrades)

local CargoService = require(script.Parent.CargoService)

local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local StealService = require(script.Parent.StealService)
local VehicleService = require(script.Parent.VehicleService)

local StudioDebugService = {}

local function watch(player: Player)
	player:GetAttributeChangedSignal("DebugCash"):Connect(function()
		local data = DataService:Get(player)
		local cash = player:GetAttribute("DebugCash")
		if data and type(cash) == "number" and cash >= 0 then
			data.Cash = math.floor(cash)
			PlayerStateService:Refresh(player)
		end
	end)
	player:GetAttributeChangedSignal("DebugVehicle"):Connect(function()
		local data = DataService:Get(player)
		local id = player:GetAttribute("DebugVehicle")
		-- Upgrades.vehicle falls back to the first tier, so compare ids to reject typos.
		if data and type(id) == "string" and Upgrades.vehicle(id).id == id then
			data.Vehicle = id
			VehicleService:Rebuild(player)
			PlayerStateService:Refresh(player)
		end
	end)
	player:GetAttributeChangedSignal("DebugGiveItem"):Connect(function()
		local spec = player:GetAttribute("DebugGiveItem")
		player:SetAttribute("DebugGiveItem", nil)
		if type(spec) ~= "string" then
			return
		end
		local id, count = string.match(spec, "^(%w+):(%d+)$")
		if id and Items.byId[id] then
			for _ = 1, tonumber(count) or 1 do
				CargoService:AddToBag(player, id)
			end
			PlayerStateService:Refresh(player)
		end
	end)
	player:GetAttributeChangedSignal("DebugMarkFound"):Connect(function()
		local list = player:GetAttribute("DebugMarkFound")
		player:SetAttribute("DebugMarkFound", nil)
		if type(list) == "string" then
			for id in string.gmatch(list, "[^,]+") do
				CargoService:MarkFound(player, id)
			end
		end
	end)
	player:GetAttributeChangedSignal("DebugChase"):Connect(function()
		local itemId = player:GetAttribute("DebugChase")
		player:SetAttribute("DebugChase", nil)
		if type(itemId) == "string" then
			StealService:DebugChase(player, itemId)
		end
	end)
	player:GetAttributeChangedSignal("DebugClearBag"):Connect(function()
		local data = DataService:Get(player)
		if player:GetAttribute("DebugClearBag") and data then
			player:SetAttribute("DebugClearBag", nil)
			table.clear(data.Bag)
			PlayerStateService:Refresh(player)
		end
	end)
end

function StudioDebugService:Start()
	if not RunService:IsStudio() then
		return
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return StudioDebugService
