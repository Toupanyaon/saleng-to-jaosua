--!strict
-- Studio-only shortcuts for testing late-game content. While playing, switch to the server view
-- and run in the command bar, e.g.:
--   game.Players:GetPlayers()[1]:SetAttribute("DebugCash", 100000000)
--   game.Players:GetPlayers()[1]:SetAttribute("DebugVehicle", "jaosuaTruck")
--   game.Players:GetPlayers()[1]:SetAttribute("DebugGiveItem", "can:5")   -- into the bag
--   game.Players:GetPlayers()[1]:SetAttribute("DebugMarkFound", "can,steelBar") -- book only
--   game.Players:GetPlayers()[1]:SetAttribute("DebugClearBag", true)
--   game.Players:GetPlayers()[1]:SetAttribute("DebugChase", "can")  -- you as your own thief
--   game.Players:GetPlayers()[1]:SetAttribute("DebugData", "House")  -- JSON into DebugDataOut
--   game.Players:GetPlayers()[1]:SetAttribute("DebugMigrate", 5)  -- pretend a v2 save with 5 workers
--   game.Players:GetPlayers()[1]:SetAttribute("DebugUnlockZone", "nightMarket")
--   game.Players:GetPlayers()[1]:SetAttribute("DebugVillager", "auntSri:15")   (or "auntSri:clear")
--   game.Players:GetPlayers()[1]:SetAttribute("DebugStory", "3:2")   -- chapter 3, step 2
--   game.Players:GetPlayers()[1]:SetAttribute("DebugEmpire", 5)   -- empire level (no cost)
--   game.Players:GetPlayers()[1]:SetAttribute("DebugPotion", "workerCoffee:5")   -- seconds left
--   game.Players:GetPlayers()[1]:SetAttribute("DebugStat", "nightDigs:499")   -- lifetime counter
-- Live servers never listen to these.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local House = require(ReplicatedStorage:WaitForChild("Shared").Config.House)
local Items = require(ReplicatedStorage:WaitForChild("Shared").Config.Items)
local Migrate = require(ReplicatedStorage:WaitForChild("Shared").Data.Migrate)
local Upgrades = require(ReplicatedStorage:WaitForChild("Shared").Config.Upgrades)

local CargoService = require(script.Parent.CargoService)

local DataService = require(script.Parent.DataService)
local EmpireService = require(script.Parent.EmpireService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local StealService = require(script.Parent.StealService)
local StoryService = require(script.Parent.StoryService)
local VehicleService = require(script.Parent.VehicleService)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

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
	player:GetAttributeChangedSignal("DebugData"):Connect(function()
		local key = player:GetAttribute("DebugData")
		local data = DataService:Get(player) :: any
		player:SetAttribute("DebugData", nil)
		if type(key) == "string" and data then
			local ok, json = pcall(HttpService.JSONEncode, HttpService, data[key])
			player:SetAttribute("DebugDataOut", if ok then json else "error: " .. tostring(json))
		end
	end)
	player:GetAttributeChangedSignal("DebugMigrate"):Connect(function()
		local workers = player:GetAttribute("DebugMigrate")
		local data = DataService:Get(player) :: any
		player:SetAttribute("DebugMigrate", nil)
		if type(workers) == "number" and data then
			data.DataVersion = 2
			data.Empire.Workers = workers
			data.House = { Level = 0, Workers = 0, Assign = {}, Storage = {}, LastSeen = 0 }
			data.Story = { Chapter = 0, Step = 1, Progress = 0, SeenScenes = {} }
			data.TutorialStep = 99
			Migrate.run(data, function()
				return 1
			end, House.roomsList(), DataService.isLegendary)
			PlayerStateService:Refresh(player)
		end
	end)
	player:GetAttributeChangedSignal("DebugUnlockZone"):Connect(function()
		local zoneId = player:GetAttribute("DebugUnlockZone")
		local data = DataService:Get(player)
		player:SetAttribute("DebugUnlockZone", nil)
		if type(zoneId) == "string" and data then
			data.UnlockedZones[zoneId] = true
			PlayerStateService:Refresh(player)
			PlayerEvents.fire("zone", player, zoneId)
		end
	end)
	-- "villagerId:points" sets friendship points; "villagerId:clear" ends the request cooldown.
	player:GetAttributeChangedSignal("DebugVillager"):Connect(function()
		local raw = player:GetAttribute("DebugVillager")
		local data = DataService:Get(player)
		player:SetAttribute("DebugVillager", nil)
		if type(raw) ~= "string" or not data then
			return
		end
		local id, value = string.match(raw, "^(%w+):(%w+)$")
		if not id then
			return
		end
		local state = data.Villagers[id] or { Points = 0, RequestProgress = 0, CooldownUntil = 0 }
		data.Villagers[id] = state
		if value == "clear" then
			state.CooldownUntil = 0
		elseif tonumber(value) then
			state.Points = tonumber(value) :: number
		end
		PlayerEvents.fire("zone", player, "")
		PlayerStateService:Refresh(player) -- the house's rate shows ลุงเหล็ก's perk
	end)
	player:GetAttributeChangedSignal("DebugEmpire"):Connect(function()
		local level = player:GetAttribute("DebugEmpire")
		player:SetAttribute("DebugEmpire", nil)
		if type(level) == "number" then
			EmpireService:DebugSetLevel(player, level)
		end
	end)
	player:GetAttributeChangedSignal("DebugStory"):Connect(function()
		local raw = player:GetAttribute("DebugStory")
		player:SetAttribute("DebugStory", nil)
		local chapter, step = string.match(type(raw) == "string" and raw or "", "^(%d+):(%d+)$")
		if chapter then
			StoryService:DebugJump(player, tonumber(chapter) :: number, tonumber(step) :: number)
		end
	end)
	player:GetAttributeChangedSignal("DebugPotion"):Connect(function()
		local raw = player:GetAttribute("DebugPotion")
		local data = DataService:Get(player) :: any
		player:SetAttribute("DebugPotion", nil)
		local id, seconds = string.match(type(raw) == "string" and raw or "", "^(%w+):(%d+)$")
		if id and data and data.Potions[id] then
			data.Potions[id] = tonumber(seconds)
			PlayerStateService:Refresh(player)
		end
	end)
	player:GetAttributeChangedSignal("DebugStat"):Connect(function()
		local raw = player:GetAttribute("DebugStat")
		local data = DataService:Get(player)
		player:SetAttribute("DebugStat", nil)
		local id, value = string.match(type(raw) == "string" and raw or "", "^(%w+):(%d+)$")
		if id and data then
			data.Stats[id] = tonumber(value) :: number
			PlayerStateService:Refresh(player)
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
