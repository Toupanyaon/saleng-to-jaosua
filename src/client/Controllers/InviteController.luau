--!strict
-- The small "invite a friend" card that shows after a big moment (a legendary find, a new zone,
-- a bigger empire). Rarely: see the rules in mayShow.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tutorial = require(Shared:WaitForChild("Config"):WaitForChild("Tutorial"))

local ZoneUnlocked = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ZoneUnlocked") :: RemoteEvent

local UI = script.Parent.Parent:WaitForChild("UI")
local Invite = require(UI:WaitForChild("Invite"))
local Theme = require(UI:WaitForChild("Theme"))
local Window = require(UI:WaitForChild("Window"))

local player = Players.LocalPlayer

local COOLDOWN = 15 * 60
local ENOUGH_FRIENDS = 3 -- already playing with this many: don't ask
local SHOW_SECONDS = 12
local WAIT_FOR_WINDOWS = 30
local AFTER_ZONE, AFTER_EMPIRE = 5, 9 -- seconds, once the celebration is over

local InviteController = {}

local card: Frame
local lastShown = -math.huge
local pending = false

local function mayShow(): boolean
	local friends = player:GetAttribute("FriendCount")
	return os.clock() - lastShown >= COOLDOWN
		and player:GetAttribute("TutorialStep") == Tutorial.DONE_STEP
		and (type(friends) ~= "number" or friends < ENOUGH_FRIENDS)
end

-- Shows the card in `delay` seconds, if it is time for one.
function InviteController.Nudge(delay: number)
	if pending or not mayShow() then
		return
	end
	pending = true
	task.delay(delay, function()
		local deadline = os.clock() + WAIT_FOR_WINDOWS
		while Window.anyOpen() and os.clock() < deadline do
			task.wait(0.5)
		end
		pending = false
		if Window.anyOpen() or not mayShow() or not Invite.available() then
			return
		end
		lastShown = os.clock()
		local shown = lastShown
		card.Visible = true
		task.delay(SHOW_SECONDS, function()
			if lastShown == shown then
				card.Visible = false
			end
		end)
	end)
end

function InviteController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "InviteCard"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(1, 0.5)
	card.Position = UDim2.new(1, -12, 0.45, 0)
	card.Size = UDim2.fromOffset(260, 100)
	card.Visible = false
	card.Parent = gui
	Theme.panel(card)
	Theme.label({
		Size = UDim2.new(1, -20, 0, 30),
		Position = UDim2.fromOffset(10, 8),
		Text = "👫 ชวนเพื่อนมาช่วยขน?",
		TextXAlignment = Enum.TextXAlignment.Center,
	}, card)
	local yes = Theme.button("ชวนเพื่อน", "success", card)
	yes.Size = UDim2.new(0.62, -15, 0, 44)
	yes.Position = UDim2.new(0, 10, 1, -52)
	local no = Theme.button("ไว้ก่อน", "red", card)
	no.Size = UDim2.new(0.38, -15, 0, 44)
	no.Position = UDim2.new(0.62, 5, 1, -52)
	yes.Activated:Connect(function()
		card.Visible = false
		Invite.prompt()
	end)
	no.Activated:Connect(function()
		card.Visible = false
	end)
end

function InviteController:Start()
	ZoneUnlocked.OnClientEvent:Connect(function()
		InviteController.Nudge(AFTER_ZONE)
	end)
	local level = player:GetAttribute("EmpireLevel")
	player:GetAttributeChangedSignal("EmpireLevel"):Connect(function()
		local now = player:GetAttribute("EmpireLevel")
		if type(level) == "number" and type(now) == "number" and now > level then
			InviteController.Nudge(AFTER_EMPIRE)
		end
		level = now
	end)
end

return InviteController
