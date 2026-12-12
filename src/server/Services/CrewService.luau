--!strict
-- Crews of 2-4 players in the same server (Shared/Social/CrewLogic holds the rules). Members can
-- load each other's vehicles, can't steal from each other, and split what they sell
-- (CargoService:PaySale). Nothing is saved: leaving the server leaves the crew.
--
-- Published as player attributes: CrewId, CrewLeader, CrewColor (nil when not in a crew).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CrewLogic = require(Shared.Social.CrewLogic)
local Social = require(Shared.Config.Social)

local Net = require(script.Parent.Parent.Net)
local PlayerEvents = require(script.Parent.Parent.PlayerEvents)

local ACTION_COOLDOWN = 0.4
local TAG_NAME = "CrewTag"

local state = CrewLogic.new()
local lastAction: { [Player]: number } = {}

local CrewService = {}

function CrewService:SameCrew(a: Player, b: Player): boolean
	return CrewLogic.sameCrew(state, a.UserId, b.UserId)
end

-- Everyone in this player's crew, themself included (just them when not in a crew).
function CrewService:MembersOf(player: Player): { Player }
	local crew = CrewLogic.crewOf(state, player.UserId)
	local members = {}
	if crew then
		for _, userId in crew.members do
			local member = Players:GetPlayerByUserId(userId)
			if member then
				table.insert(members, member)
			end
		end
	end
	return if #members > 0 then members else { player }
end

local function crewColor(crew: CrewLogic.Crew): Color3
	local rgb = Social.CREW_COLORS[crew.color]
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

-- "👥 name" in the crew's colour above the head, in place of the normal name.
local function refreshTag(player: Player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not head or not humanoid then
		return
	end
	local crew = CrewLogic.crewOf(state, player.UserId)
	local old = head:FindFirstChild(TAG_NAME)
	if old then
		old:Destroy()
	end
	humanoid.DisplayDistanceType = if crew
		then Enum.HumanoidDisplayDistanceType.None
		else Enum.HumanoidDisplayDistanceType.Viewer
	if not crew then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = TAG_NAME
	gui.Size = UDim2.fromScale(5, 0.8)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 1.9, 0)
	gui.MaxDistance = 100
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.BuilderSansBold
	label.TextScaled = true
	label.TextColor3 = crewColor(crew)
	label.TextStrokeTransparency = 0.3
	label.Text = "👥 " .. player.DisplayName
	label.Parent = gui
	gui.Parent = head
end

local function publish(player: Player)
	local crew = CrewLogic.crewOf(state, player.UserId)
	player:SetAttribute("CrewId", if crew then crew.id else nil)
	player:SetAttribute("CrewLeader", if crew then crew.members[1] == player.UserId else nil)
	player:SetAttribute("CrewColor", if crew then crewColor(crew) else nil)
	refreshTag(player)
end

local function publishCrew(crew: CrewLogic.Crew)
	for _, userId in crew.members do
		local member = Players:GetPlayerByUserId(userId)
		if member then
			publish(member)
		end
	end
end

local function tell(crew: CrewLogic.Crew, text: string, except: Player?)
	for _, userId in crew.members do
		local member = Players:GetPlayerByUserId(userId)
		if member and member ~= except then
			Net.Notify:FireClient(member, text)
		end
	end
end

local function leave(player: Player)
	local crew = CrewLogic.leave(state, player.UserId)
	if not crew then
		return
	end
	publish(player)
	publishCrew(crew) -- the leader may have changed
	tell(crew, string.format("👥 %s ออกจากแก๊งแล้ว", player.DisplayName))
end

local function targetOf(userId: unknown): Player?
	if type(userId) ~= "number" then
		return nil
	end
	return Players:GetPlayerByUserId(userId)
end

local actions: { [string]: (Player, unknown) -> () } = {
	create = function(player)
		local crew = CrewLogic.create(state, player.UserId, #Social.CREW_COLORS)
		if crew then
			publish(player)
			PlayerEvents.fire("stat", player, "crews", 1)
			Net.Notify:FireClient(
				player,
				"👥 ตั้งแก๊งแล้ว! ชวนเพื่อนในเซิร์ฟเข้ามาได้เลย",
				"Uncommon"
			)
		end
	end,

	invite = function(player, arg)
		local target = targetOf(arg)
		if not target then
			return
		end
		local ok, reason = CrewLogic.invite(
			state,
			player.UserId,
			target.UserId,
			os.clock(),
			Social.CREW_MAX,
			Social.CREW_INVITE_SECONDS
		)
		if not ok then
			Net.Notify:FireClient(player, reason)
			return
		end
		local invite = state.invites[target.UserId]
		Net.CrewInvite:FireClient(target, invite.crewId, player.DisplayName)
		Net.Notify:FireClient(
			player,
			string.format("ส่งคำเชิญให้ %s แล้ว", target.DisplayName)
		)
	end,

	accept = function(player, arg)
		if type(arg) ~= "number" then
			return
		end
		local crew, reason = CrewLogic.accept(state, player.UserId, arg, os.clock(), Social.CREW_MAX)
		if not crew then
			Net.Notify:FireClient(player, reason)
			return
		end
		publishCrew(crew)
		tell(crew, string.format("👥 %s เข้าแก๊งแล้ว!", player.DisplayName), player)
		Net.Notify:FireClient(
			player,
			"👥 เข้าแก๊งแล้ว! ขายของแล้วแบ่งเงินเท่ากัน",
			"Uncommon"
		)
	end,

	decline = function(player)
		local from = targetOf(CrewLogic.decline(state, player.UserId))
		if from then
			Net.Notify:FireClient(from, string.format("%s ไม่เข้าแก๊ง", player.DisplayName))
		end
	end,

	leave = function(player)
		leave(player)
	end,

	kick = function(player, arg)
		local target = targetOf(arg)
		if target and CrewLogic.kick(state, player.UserId, target.UserId) then
			publish(target)
			Net.Notify:FireClient(target, "คุณถูกเอาออกจากแก๊ง", "Danger")
			local crew = CrewLogic.crewOf(state, player.UserId)
			if crew then
				tell(crew, string.format("👥 %s ออกจากแก๊งแล้ว", target.DisplayName))
			end
		end
	end,
}

local function onAction(player: Player, action: unknown, arg: unknown)
	local now = os.clock()
	if now - (lastAction[player] or 0) < ACTION_COOLDOWN then
		return
	end
	lastAction[player] = now
	local handler = if type(action) == "string" then actions[action] else nil
	if handler then
		handler(player, arg)
	end
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 10)
		character:WaitForChild("Humanoid", 10)
		if player.Character == character then
			refreshTag(player)
		end
	end)
end

function CrewService:Start()
	Net.CrewAction.OnServerEvent:Connect(onAction)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		CrewLogic.decline(state, player.UserId)
		leave(player)
		lastAction[player] = nil
	end)
end

return CrewService
