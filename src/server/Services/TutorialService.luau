--!strict
-- The new-player tutorial: works out which step each new player is on (Shared/Tutorial) and
-- publishes it as the TutorialStep attribute; TutorialController shows the words and arrows.
-- Also builds ป้าแจ่ม next to the scrap shop.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buyers = require(Shared.Config.Buyers)
local Tutorial = require(Shared.Config.Tutorial)
local TutorialLogic = require(Shared.Tutorial.TutorialLogic)
local Upgrades = require(Shared.Config.Upgrades)

local Analytics = require(script.Parent.Parent.Analytics)
local DailyService = require(script.Parent.DailyService)
local DataService = require(script.Parent.DataService)
local Net = require(script.Parent.Parent.Net)
local NpcBuilder = require(script.Parent.Parent.Npcs.NpcBuilder)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)
local PlayerStateService = require(script.Parent.PlayerStateService)
local VehicleService = require(script.Parent.VehicleService)

local SHOP_TAG = "ScrapShop"

local TutorialService = {}

-- Done this session: not saved, because a saved step already says everything before it is done.
local loaded: { [Player]: boolean } = {}
local sold: { [Player]: boolean } = {}

local function publish(player: Player, step: number)
	player:SetAttribute("TutorialStep", step)
end

-- Out of the tutorial, one way or the other: whatever was waiting for it may show now.
local function leave(player: Player)
	publish(player, Tutorial.DONE_STEP)
	DailyService:OfferStreak(player)
end

local function finish(player: Player, data: DataService.PlayerData)
	data.TutorialStep = Tutorial.DONE_STEP
	data.Cash += Tutorial.REWARD
	Analytics.earned(player, Tutorial.REWARD, data.Cash, "Onboarding", "tutorial")
	publish(player, TutorialLogic.LAST_STEP)
	PlayerStateService:Refresh(player)
	Net.Notify:FireClient(
		player,
		string.format("🎁 รางวัลจากป้าแจ่ม ฿%d", Tutorial.REWARD),
		"Rare"
	)
	task.delay(Tutorial.FINISH_SECONDS, function()
		if player:GetAttribute("TutorialStep") == TutorialLogic.LAST_STEP then
			leave(player)
		end
	end)
end

local function update(player: Player)
	local data = DataService:Get(player)
	if not data or data.TutorialStep >= Tutorial.DONE_STEP then
		return
	end
	local before = data.TutorialStep
	local step = TutorialLogic.advance(before, {
		hasVehicle = VehicleService:Get(player) ~= nil,
		digs = data.TotalDigs,
		loaded = loaded[player] == true,
		sold = sold[player] == true,
		hasTool = data.Tool ~= Upgrades.tools[1].id,
	})
	if step == before then
		return
	end
	data.TutorialStep = step
	for done = math.max(before, 1), step - 1 do
		Analytics.tutorial(player, done, Tutorial.STEPS[done].id)
	end
	if step >= TutorialLogic.LAST_STEP then
		Analytics.tutorial(player, step, Tutorial.STEPS[step].id)
		finish(player, data)
	else
		publish(player, step)
	end
end

local function onSkip(player: Player)
	local data = DataService:Get(player)
	if not data then
		return
	end
	if data.TutorialStep < Tutorial.DONE_STEP then
		Analytics.custom(player, "TutorialSkipped", data.TutorialStep)
		data.TutorialStep = Tutorial.DONE_STEP
		leave(player)
		PlayerStateService:Refresh(player) -- the story's chapter 1 starts now
	elseif player:GetAttribute("TutorialStep") == TutorialLogic.LAST_STEP then
		leave(player) -- closing the last line early
	end
end

local function onLoaded(player: Player, data: DataService.PlayerData)
	-- Saves from before the tutorial existed: whoever has dug already knows the game.
	if data.TutorialStep == 0 and data.TotalDigs > 0 then
		data.TutorialStep = Tutorial.DONE_STEP
	end
	publish(player, math.max(data.TutorialStep, 1))
	update(player)
end

-- ป้าแจ่ม stands at the front corner of the scrap shop.
local function placeNpc(shop: Instance)
	if not shop:IsA("BasePart") or shop:FindFirstChild("Auntie") then
		return
	end
	local buyerId = shop:GetAttribute("BuyerId")
	if buyerId ~= nil and buyerId ~= Buyers.DEFAULT_ID then
		return
	end
	local feet = shop.CFrame * CFrame.new(shop.Size.X / 2 + 2.5, -shop.Size.Y / 2, -shop.Size.Z / 2 - 1)
	local npc = NpcBuilder.auntie(Tutorial.NPC_NAME)
	npc.Name = "Auntie"
	npc:PivotTo(feet)
	npc.Parent = shop
end

function TutorialService:Start()
	Net.SkipTutorial.OnServerEvent:Connect(onSkip)

	PlayerEvents.on("load", function(player)
		loaded[player] = true
		update(player)
	end)
	PlayerEvents.on("sell", function(player)
		sold[player] = true
		update(player)
	end)
	VehicleService:OnSpawned(function(player)
		update(player)
	end)
	PlayerStateService:OnRefresh(function(player)
		update(player) -- digs and upgrades
	end)
	DataService:OnLoaded(onLoaded)

	for _, shop in CollectionService:GetTagged(SHOP_TAG) do
		placeNpc(shop)
	end
	CollectionService:GetInstanceAddedSignal(SHOP_TAG):Connect(placeNpc)

	Players.PlayerRemoving:Connect(function(player)
		loaded[player] = nil
		sold[player] = nil
	end)
end

return TutorialService
