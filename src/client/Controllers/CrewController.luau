--!strict
-- Playing with friends: the two buttons under the HUD stats (crew, invite), the crew window
-- (members, who may ride, players to invite) and the pop-up when someone invites you.
-- Everything shown comes from player attributes; buttons only send requests.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Social = require(Shared:WaitForChild("Config"):WaitForChild("Social"))
local SocialLogic = require(Shared:WaitForChild("Social"):WaitForChild("SocialLogic"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local CrewAction = Remotes:WaitForChild("CrewAction") :: RemoteEvent
local CrewInvite = Remotes:WaitForChild("CrewInvite") :: RemoteEvent
local SetSeatsOpen = Remotes:WaitForChild("SetSeatsOpen") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local Invite = require(UI:WaitForChild("Invite"))
local LeftColumn = require(UI:WaitForChild("LeftColumn"))
local Theme = require(UI:WaitForChild("Theme"))
local Window = require(UI:WaitForChild("Window"))

local HudController = require(script.Parent:WaitForChild("HudController"))

local player = Players.LocalPlayer

local CHIP_HEIGHT = 34

local CrewController = {}

local window: Window.Window
local mine: ScrollingFrame
local others: ScrollingFrame
local crewChip: TextButton
local friendChip: TextButton
local popup: Frame
local popupText: TextLabel
local popupCrewId = 0
local popupSerial = 0

-- How many of the crew are here, this player included (0 when not in a crew).
local function crewSize(): number
	local id = player:GetAttribute("CrewId")
	if id == nil then
		return 0
	end
	local count = 0
	for _, other in Players:GetPlayers() do
		if other:GetAttribute("CrewId") == id then
			count += 1
		end
	end
	return count
end

-- A name with a small button on its right, for the two lists.
local function row(content: Instance, text: string, color: Color3?): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, -8, 0, 40)
	frame.LayoutOrder = #content:GetChildren()
	frame.Parent = content
	Theme.label({
		Size = UDim2.new(1, -104, 0, 26),
		Position = UDim2.fromOffset(4, 7),
		Text = text,
		TextColor3 = color or Theme.white,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, frame)
	return frame
end

local function rowButton(frame: Frame, text: string, kind: Theme.ButtonKind, onClick: () -> ())
	local button = Theme.button(text, kind, frame)
	button.Size = UDim2.fromOffset(92, 34)
	button.Position = UDim2.new(1, -96, 0, 3)
	button.Activated:Connect(onClick)
end

local function wideButton(content: Instance, text: string, kind: Theme.ButtonKind, onClick: () -> ())
	local order = #content:GetChildren()
	local button = Theme.button(text, kind, content)
	button.Size = UDim2.new(1, -8, 0, 40)
	button.LayoutOrder = order
	button.Activated:Connect(onClick)
end

local function bonusPercent(): number
	local count = player:GetAttribute("FriendCount")
	local bonus = SocialLogic.friendBonus(
		if type(count) == "number" then count else 0,
		Social.FRIEND_BONUS,
		Social.FRIEND_BONUS_MAX
	)
	return math.floor(bonus * 100 + 0.5)
end

local function inviteFriends()
	task.spawn(function()
		if not Invite.prompt() then
			HudController.Toast("ตอนนี้ชวนเพื่อนไม่ได้")
		end
	end)
end

local function renderMine()
	Window.clearContent(mine)
	local id = player:GetAttribute("CrewId")
	local leader = player:GetAttribute("CrewLeader") == true
	if id == nil then
		Window.line(mine, "ยังไม่มีแก๊ง", { color = Theme.gold, size = 22 })
		Window.line(
			mine,
			"ขายของแล้วแบ่งเงินเท่ากัน เทของขึ้นรถกันได้ และขโมยกันเองไม่ได้",
			{ color = Theme.muted, size = 16, bold = false }
		)
		wideButton(mine, "ตั้งแก๊ง", "gold", function()
			CrewAction:FireServer("create")
		end)
	else
		Window.line(
			mine,
			string.format("แก๊งของคุณ %d/%d", crewSize(), Social.CREW_MAX),
			{ color = Theme.gold, size = 22 }
		)
		for _, member in Players:GetPlayers() do
			if member:GetAttribute("CrewId") == id then
				local crown = if member:GetAttribute("CrewLeader") == true then "👑 " else ""
				local color = member:GetAttribute("CrewColor")
				local frame = row(mine, crown .. member.DisplayName, if typeof(color) == "Color3" then color else nil)
				if leader and member ~= player then
					rowButton(frame, "เอาออก", "red", function()
						CrewAction:FireServer("kick", member.UserId)
					end)
				end
			end
		end
		wideButton(mine, "ออกจากแก๊ง", "red", function()
			CrewAction:FireServer("leave")
		end)
	end

	Window.line(mine, "ใครนั่งรถคุณได้", { color = Theme.goldLight })
	local open = player:GetAttribute("SeatsOpen") == true
	wideButton(
		mine,
		if open then "ทุกคน" else "เฉพาะแก๊งและเพื่อน",
		if open then "success" else "red",
		function()
			SetSeatsOpen:FireServer(not open)
		end
	)

	Window.line(
		mine,
		string.format(
			"👫 เพื่อนในเซิร์ฟ ได้เงินเพิ่ม +%d%%",
			bonusPercent()
		),
		{ color = Theme.goldLight }
	)
	wideButton(mine, "ชวนเพื่อนเข้าเกม", "gold", inviteFriends)
end

local function renderOthers()
	Window.clearContent(others)
	Window.line(others, "คนในเซิร์ฟ", { color = Theme.gold, size = 22 })
	local myId = player:GetAttribute("CrewId")
	local leader = player:GetAttribute("CrewLeader") == true
	local any = false
	for _, other in Players:GetPlayers() do
		local id = other:GetAttribute("CrewId")
		if other ~= player and (id == nil or id ~= myId) then
			any = true
			local frame =
				row(others, other.DisplayName .. (if id ~= nil then " (มีแก๊งแล้ว)" else ""))
			if leader and id == nil and crewSize() < Social.CREW_MAX then
				rowButton(frame, "เชิญ", "success", function()
					CrewAction:FireServer("invite", other.UserId)
				end)
			end
		end
	end
	if not any then
		Window.line(
			others,
			"ยังไม่มีใคร ชวนเพื่อนมาสิ!",
			{ color = Theme.muted, size = 16, bold = false }
		)
	elseif not leader then
		Window.line(
			others,
			if myId == nil
				then "ตั้งแก๊งก่อนถึงจะเชิญได้"
				else "หัวหน้าแก๊งเป็นคนเชิญ",
			{ color = Theme.muted, size = 16, bold = false }
		)
	end
end

local queued = false
local function refresh()
	-- Several attributes often change together: draw once.
	if queued then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		local size = crewSize()
		crewChip.Text = if size > 0
			then string.format("👥 แก๊ง %d/%d", size, Social.CREW_MAX)
			else "👥 แก๊ง"
		local percent = bonusPercent()
		friendChip.Text = if percent > 0
			then string.format("👫 เพื่อน +%d%%", percent)
			else "👫 ชวนเพื่อน"
		if window.frame.Visible then
			renderMine()
			renderOthers()
		end
	end)
end

local function showInvite(crewId: number, fromName: string)
	popupCrewId = crewId
	popupSerial += 1
	local serial = popupSerial
	popupText.Text = string.format("👥 %s ชวนคุณเข้าแก๊ง", fromName)
	popup.Visible = true
	task.delay(Social.CREW_INVITE_SECONDS, function()
		if popupSerial == serial then
			popup.Visible = false
		end
	end)
end

local function chip(row_: Instance, x: number, kind: Theme.ButtonKind): TextButton
	local button = Theme.button("", kind, row_)
	button.Size = UDim2.fromOffset(112, CHIP_HEIGHT)
	button.Position = UDim2.fromOffset(x, 0)
	Theme.goldBorder(button, 1.5)
	return button
end

function CrewController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Crew"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local chips = LeftColumn.add(CHIP_HEIGHT, 3)
	crewChip = chip(chips, 0, "red")
	friendChip = chip(chips, 118, "red")

	window = Window.create(gui, "👥 แก๊งและเพื่อน")
	mine = Window.sidePanel(window.body, UDim2.new(0.5, -6, 1, 0), UDim2.new())
	others = Window.sidePanel(window.body, UDim2.new(0.5, -6, 1, 0), UDim2.new(0.5, 6, 0, 0))

	crewChip.Activated:Connect(function()
		if window.frame.Visible then
			window.frame.Visible = false
		else
			Window.open(window)
			renderMine()
			renderOthers()
		end
	end)
	friendChip.Activated:Connect(inviteFriends)

	popup = Instance.new("Frame")
	popup.AnchorPoint = Vector2.new(1, 0.5)
	popup.Position = UDim2.new(1, -12, 0.45, 0)
	popup.Size = UDim2.fromOffset(280, 104)
	popup.Visible = false
	popup.Parent = gui
	Theme.panel(popup)
	popupText = Theme.label({
		Size = UDim2.new(1, -20, 0, 40),
		Position = UDim2.fromOffset(10, 8),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = true,
	}, popup)
	for i, spec in
		{ { "เข้าแก๊ง", "success", "accept" }, { "ไม่เข้า", "red", "decline" } }
	do
		local button = Theme.button(spec[1], spec[2] :: Theme.ButtonKind, popup)
		button.Size = UDim2.new(0.5, -15, 0, 40)
		button.Position = UDim2.new((i - 1) * 0.5, if i == 1 then 10 else 5, 1, -50)
		button.Activated:Connect(function()
			popup.Visible = false
			CrewAction:FireServer(spec[3], popupCrewId)
		end)
	end
end

local WATCHED = { "CrewId", "CrewLeader", "FriendCount", "SeatsOpen" }

local function watch(other: Player)
	for _, name in WATCHED do
		other:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
end

function CrewController:Start()
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh)
	end)
	for _, other in Players:GetPlayers() do
		watch(other)
	end
	refresh()
	CrewInvite.OnClientEvent:Connect(function(crewId: unknown, fromName: unknown)
		if type(crewId) == "number" and type(fromName) == "string" then
			showInvite(crewId, fromName)
		end
	end)
end

return CrewController
