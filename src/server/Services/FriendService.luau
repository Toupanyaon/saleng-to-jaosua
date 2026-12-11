--!strict
-- Which players in this server are Roblox friends. Asked once per pair when someone joins and
-- remembered, because the check is a web call. Published as player attributes:
--   FriendCount   how many friends are here (the HUD, and the cash bonus in BonusService)
--   FriendIds     ",id,id," so the client can tell whose vehicle it may ride

local Players = game:GetService("Players")

local friends: { [Player]: { [Player]: boolean } } = {}

local FriendService = {}

function FriendService:AreFriends(a: Player, b: Player): boolean
	local list = friends[a]
	return list ~= nil and list[b] == true
end

function FriendService:Count(player: Player): number
	local count = 0
	for _ in friends[player] or {} do
		count += 1
	end
	return count
end

local function publish(player: Player)
	local ids = {}
	for friend in friends[player] or {} do
		table.insert(ids, tostring(friend.UserId))
	end
	player:SetAttribute("FriendCount", #ids)
	player:SetAttribute("FriendIds", "," .. table.concat(ids, ",") .. ",")
end

local function checkPair(a: Player, b: Player)
	local ok, areFriends = pcall(function()
		return a:IsFriendsWithAsync(b.UserId)
	end)
	-- Either one may have left during the call.
	if not ok or not areFriends or not friends[a] or not friends[b] then
		return
	end
	friends[a][b] = true
	friends[b][a] = true
	publish(a)
	publish(b)
end

local function onPlayerAdded(player: Player)
	if friends[player] then
		return
	end
	friends[player] = {}
	publish(player)
	for other in friends do
		if other ~= player then
			task.spawn(checkPair, player, other)
		end
	end
end

function FriendService:Start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		friends[player] = nil
		for other, list in friends do
			if list[player] then
				list[player] = nil
				publish(other)
			end
		end
	end)
end

return FriendService
