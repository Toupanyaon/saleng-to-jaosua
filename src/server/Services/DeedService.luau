--!strict
-- What players did that villagers remember (Data.Deeds, R4): steals, being robbed, Legendary finds,
-- digging at night. Other services report through PlayerEvents; only this service counts.
-- (Trains and fed dogs are counted where they happen.)

local DataService = require(script.Parent.DataService)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

local DeedService = {}

local function add(player: Player, deed: string)
	local data = DataService:Get(player)
	if data then
		local deeds = data.Deeds :: any
		deeds[deed] += 1
	end
end

function DeedService:Start()
	PlayerEvents.on("stole", function(thief: Player)
		add(thief, "StoleItems") -- one item per steal
	end)
	PlayerEvents.on("robbed", function(victim: Player)
		add(victim, "GotRobbed")
	end)
	PlayerEvents.on("legendary", function(player: Player)
		add(player, "LegendaryFound") -- dug up by the player or a worker
	end)
	PlayerEvents.on("stat", function(player: Player, stat: string)
		if stat == "nightDigs" then
			add(player, "NightDigs")
		end
	end)
end

return DeedService
