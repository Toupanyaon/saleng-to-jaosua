--!strict
-- Sends Roblox notifications to players who left (Config/Notifications). When someone leaves, what
-- to tell them and when goes into a shared MemoryStore queue; any running server sends what is due.
-- Coming back clears it. Does nothing until the message ids are set and Roblox's "OpenCloud"
-- package is in ServerScriptService (docs/plan/QUESTIONS.md, phase 7).

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Daily = require(Shared.Config.Daily)
local DayNightConfig = require(Shared.Config.DayNight)
local Empire = require(Shared.Config.Empire)
local House = require(Shared.Config.House)
local Events = require(Shared.Config.Events)
local GameDay = require(Shared.Time.GameDay)
local Notifications = require(Shared.Config.Notifications)

local Clock = require(script.Parent.Parent.Clock)

local QUEUE_NAME = "Notifications_v1"
local POLL_SECONDS = 60
local BATCH = 20
local KEEP_SECONDS = 9 * GameDay.SECONDS_PER_DAY
local HOUR = 3600

type Entry = { userId: number, kind: string, param: string?, claimedBy: string? }

local NotificationService = {}

local function thaiTime(day: number, hour: number): number
	return day * GameDay.SECONDS_PER_DAY - GameDay.UTC_OFFSET_SECONDS + hour * HOUR
end

local function enabled(kind: string): boolean
	local id = Notifications.messages[kind]
	return id ~= nil and id ~= ""
end

local function decode(player: Player, name: string): any
	local raw = player:GetAttribute(name)
	if type(raw) ~= "string" then
		return nil
	end
	local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok then value else nil
end

-- What to send this player and when: kind -> { unix time, text for the message's blank }.
local function plan(player: Player): { [string]: { at: number, param: string? } }
	local now = Clock.now()
	local today = GameDay.index(now)
	local result: { [string]: { at: number, param: string? } } = {}

	-- Worker finds fill the house, or the empire's warehouse once it has one (HouseService).
	local house = decode(player, "HouseState")
	local empire = decode(player, "EmpireState")
	if enabled("storageFull") and house and house.workers > 0 and house.offlinePerSecond > 0 then
		local space = if house.dest == "empire" and empire
			then Empire.level(empire.level).storage - empire.stored
			else house.capacity - house.stored
		-- Offline, workers work at half rate and only by day.
		local dayShare = DayNightConfig.DAY_SECONDS / DayNightConfig.CYCLE
		local seconds = space / (house.offlinePerSecond * House.OFFLINE_RATE * dayShare)
		-- Workers stop after the offline limit, so past it storage never fills up.
		if space > 0 and seconds <= House.OFFLINE_CAP_SECONDS then
			result.storageFull = { at = now + seconds }
		end
	end

	local daily = decode(player, "DailyState")
	if enabled("login") and daily then
		-- Claimed today: tomorrow is the next day of the streak. Not claimed: it starts over.
		local day = if daily.canClaim then 1 else daily.day % #Daily.REWARDS + 1
		result.login = { at = thaiTime(today + 1, Notifications.LOGIN_HOUR), param = tostring(day) }
	end

	if enabled("event") then
		for _, event in Events.list do
			local first = GameDay.fromDate(event.startDate[1], event.startDate[2], event.startDate[3])
			if first > today and first - today <= Notifications.EVENT_AHEAD_DAYS then
				result.event = { at = thaiTime(first, Notifications.EVENT_HOUR), param = event.name }
				break
			end
		end
	end

	for _, message in result do
		message.at = math.max(message.at, now + Notifications.MIN_DELAY)
	end
	return result
end

local function send(sender: any, entry: Entry)
	local parameters = if entry.param
		then { [if entry.kind == "login" then "day" else "event"] = { stringValue = entry.param } }
		else nil
	sender.createUserNotification(tostring(entry.userId), {
		payload = {
			messageId = Notifications.messages[entry.kind],
			type = "MOMENT",
			parameters = parameters,
			analyticsData = { category = entry.kind },
		},
	})
end

function NotificationService:Start()
	local any = false
	for kind in Notifications.messages do
		any = any or enabled(kind)
	end
	if not any then
		return
	end
	local package = ServerScriptService:FindFirstChild("OpenCloud")
	local v2 = package and package:FindFirstChild("V2")
	local module = v2 and v2:FindFirstChild("UserNotification")
	if not module then
		warn("[NotificationService] Add Roblox's OpenCloud package to ServerScriptService to send notifications")
		return
	end
	local loaded, sender = pcall(require :: any, module)
	if not loaded then
		warn("[NotificationService] OpenCloud package failed to load:", sender)
		return
	end
	local queue = MemoryStoreService:GetSortedMap(QUEUE_NAME)

	local function keyFor(userId: number, kind: string): string
		return userId .. ":" .. kind
	end

	local function clear(player: Player)
		for kind in Notifications.messages do
			pcall(queue.RemoveAsync, queue, keyFor(player.UserId, kind))
		end
	end
	Players.PlayerAdded:Connect(clear)
	for _, player in Players:GetPlayers() do
		task.spawn(clear, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		for kind, message in plan(player) do
			local entry: Entry = { userId = player.UserId, kind = kind, param = message.param }
			local key = keyFor(player.UserId, kind)
			pcall(queue.SetAsync, queue, key, entry, KEEP_SECONDS, math.floor(message.at))
		end
	end)

	while true do
		task.wait(POLL_SECONDS)
		local ok, due = pcall(
			queue.GetRangeAsync,
			queue,
			Enum.SortDirection.Ascending,
			BATCH,
			nil,
			{ sortKey = math.floor(os.time()) }
		)
		for _, item in if ok then due else {} do
			-- Only one server may send each message.
			local claimed, entry = pcall(queue.UpdateAsync, queue, item.key, function(value: any, sortKey: any)
				if value == nil or value.claimedBy ~= nil then
					return nil
				end
				value.claimedBy = game.JobId
				return value, sortKey
			end, KEEP_SECONDS)
			if claimed and entry ~= nil then
				local sent, err = pcall(send, sender, entry)
				if not sent then
					warn("[NotificationService]", err)
				end
				pcall(queue.RemoveAsync, queue, item.key)
			end
		end
	end
end

return NotificationService
