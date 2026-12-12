--!strict
-- Collection-book sets (phase R4, Config/CollectionSets). When a player's book completes a set:
-- the set is saved as done, its free title is given, the player gets the "เก็บครบชุด" scene
-- (Net.SetDone) and everyone in the server gets an announcement. The +10% sale bonus for the
-- set's items is read by CargoService:SaleMultiplier. Checked whenever an item is first written
-- in the book, and on join (sets finished before R4 are rewarded once).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CollectionSets = require(Shared.Config.CollectionSets)
local Events = require(Shared.Config.Events)
local SetLogic = require(Shared.Collection.SetLogic)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local Net = require(script.Parent.Parent.Net)

local sets = SetLogic.all(CollectionSets, Events.list)
local setOf = SetLogic.setOfItem(sets)

local CollectionSetService = {}

-- itemId -> set id, for the sale bonus.
function CollectionSetService:SetOf(itemId: string): string?
	return setOf[itemId]
end

function CollectionSetService:Check(player: Player)
	local data = DataService:Get(player)
	if not data then
		return
	end
	local fresh = SetLogic.newlyDone(sets, data.Index, data.EventItems, data.CollectionSets)
	if #fresh == 0 then
		return
	end
	for _, set in fresh do
		data.CollectionSets[set.id] = true
		local newTitle = not data.Cosmetics[set.title]
		data.Cosmetics[set.title] = true
		Net.SetDone:FireClient(player, set.id, if newTitle then set.title else nil)
		for _, other in Players:GetPlayers() do
			if other ~= player then
				Net.Notify:FireClient(
					other,
					string.format(
						"📖 %s เก็บครบชุด%s %s แล้ว!",
						player.DisplayName,
						set.name,
						set.icon
					),
					"Epic"
				)
			end
		end
	end
	PlayerStateService:Refresh(player)
end

function CollectionSetService:Start()
	DataService:OnLoaded(function(player)
		CollectionSetService:Check(player)
	end)
end

return CollectionSetService
