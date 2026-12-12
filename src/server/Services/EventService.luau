--!strict
-- Limited-time events (Config/Events): special finds while digging, and flags around the
-- community's safe zone. Follows the game day, so it starts and ends by itself.
-- To try one in Studio, see Clock.luau (DebugDayOffset).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EventLogic = require(Shared.Events.EventLogic)
local Events = require(Shared.Config.Events)
local GameDay = require(Shared.Time.GameDay)
local NumberFormat = require(Shared.Economy.NumberFormat)
local WeightedTable = require(Shared.Loot.WeightedTable)

local Analytics = require(script.Parent.Parent.Analytics)
local Clock = require(script.Parent.Parent.Clock)
local CollectionSetService = require(script.Parent.CollectionSetService)
local DataService = require(script.Parent.DataService)
local Net = require(script.Parent.Parent.Net)
local PlayerStateService = require(script.Parent.PlayerStateService)
local ZoneService = require(script.Parent.ZoneService)

local SAFE_ZONE_TAG = "SafeZone"
local POLE_HEIGHT = 15 -- trucks fit underneath
local POLE_GAP = 18
local FLAG_GAP = 2.5
local RAINBOW = {
	Color3.fromRGB(255, 80, 80),
	Color3.fromRGB(255, 200, 60),
	Color3.fromRGB(90, 220, 110),
	Color3.fromRGB(80, 170, 255),
	Color3.fromRGB(210, 110, 255),
}

local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

local EventService = {}

local decorations: Folder? = nil
local decoratedFor: string? = nil

local function current(): Events.EventDef?
	return EventLogic.current(Events.list, Clock.today(), GameDay.fromDate)
end

-- Called for each dig of a normal pile. If the event gives something, pays it, writes it in the
-- collection book and returns its id; the dig then finds nothing else.
function EventService:TryFind(player: Player, data: DataService.PlayerData): string?
	local event = current()
	if not event then
		return nil
	end
	local item = EventLogic.roll(event.items, event.pileBonus, rand, WeightedTable.pick :: any)
	if not item then
		return nil
	end
	local isNew = not data.EventItems[item.id]
	data.EventItems[item.id] = true
	if isNew then
		task.defer(CollectionSetService.Check, CollectionSetService, player)
	end
	data.Cash += item.value
	Analytics.earned(player, item.value, data.Cash, "Gameplay", "event:" .. item.id)
	PlayerStateService:Refresh(player)
	Net.Notify:FireClient(
		player,
		string.format(
			"%s เจอ %s ได้ ฿%s%s",
			event.icon,
			item.name,
			NumberFormat.short(item.value),
			if isNew then " · บันทึกลงสมุดสะสมแล้ว" else ""
		),
		item.rarity
	)
	return item.id
end

local function block(size: Vector3, cframe: CFrame, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = parent
	return part
end

-- A string of flags between two pole tops, with a rainbow streamer hanging below it.
local function hang(from: Vector3, to: Vector3, colors: { { number } }, parent: Instance)
	local span = to - from
	local direction = span.Unit
	local count = math.floor(span.Magnitude / FLAG_GAP)
	for i = 1, count do
		local t = (i - 0.5) / count
		local sag = math.sin(t * math.pi) * 1.2
		local rgb = colors[(i - 1) % #colors + 1]
		local at = from:Lerp(to, t) - Vector3.new(0, sag + 0.6, 0)
		block(
			Vector3.new(0.1, 1.1, 1.4),
			CFrame.lookAlong(at, direction),
			Color3.fromRGB(rgb[1], rgb[2], rgb[3]),
			parent
		)
	end

	local anchor = block(Vector3.one, CFrame.new(from), Color3.new(), parent)
	anchor.Transparency = 1
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Parent, b.Parent = anchor, anchor
	b.Position = span
	a.Axis, b.Axis = -Vector3.yAxis, Vector3.yAxis -- bow downwards
	local keys = {}
	for i, color in RAINBOW do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#RAINBOW - 1), color))
	end
	local streamer = Instance.new("Beam")
	streamer.Attachment0, streamer.Attachment1 = a, b
	streamer.Color = ColorSequence.new(keys)
	streamer.CurveSize0, streamer.CurveSize1 = 4, 4
	streamer.Width0, streamer.Width1 = 0.5, 0.5
	streamer.FaceCamera = true
	streamer.LightEmission = 0.4
	streamer.Transparency = NumberSequence.new(0.1)
	streamer.Segments = 16
	streamer.Parent = anchor
end

-- Poles and flags all the way around one safe zone.
local function decorate(zone: BasePart, event: Events.EventDef, parent: Instance)
	local half = zone.Size / 2
	local corners = {
		Vector3.new(-half.X, -half.Y, -half.Z),
		Vector3.new(half.X, -half.Y, -half.Z),
		Vector3.new(half.X, -half.Y, half.Z),
		Vector3.new(-half.X, -half.Y, half.Z),
	}
	local poles = {}
	for i, corner in corners do
		local nextCorner = corners[i % 4 + 1]
		local steps = math.max(math.round((nextCorner - corner).Magnitude / POLE_GAP), 1)
		for s = 0, steps - 1 do
			table.insert(poles, zone.CFrame:PointToWorldSpace(corner:Lerp(nextCorner, s / steps)))
		end
	end
	for i, base in poles do
		block(
			Vector3.new(0.4, POLE_HEIGHT, 0.4),
			CFrame.new(base + Vector3.new(0, POLE_HEIGHT / 2, 0)),
			Color3.fromRGB(235, 225, 205),
			parent
		)
		local top = Vector3.new(0, POLE_HEIGHT, 0)
		hang(base + top, poles[i % #poles + 1] + top, event.flagColors, parent)
	end
end

local function refresh()
	local event = current()
	local id = if event then event.id else nil
	if id == decoratedFor then
		return
	end
	decoratedFor = id
	if decorations then
		decorations:Destroy()
		decorations = nil
	end
	if not event then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "EventDecorations"
	for _, zone in CollectionService:GetTagged(SAFE_ZONE_TAG) do
		-- Only the community's own safe zone, where everyone starts: not the empire plots' safe
		-- zones (eight more rings of flags, about 900 extra parts on every phone).
		if zone:IsA("BasePart") and zone.Name ~= "PlotSafeZone" and not ZoneService:ZoneAt(zone.Position) then
			decorate(zone, event, folder)
		end
	end
	folder.Parent = Workspace
	decorations = folder
end

function EventService:Start()
	Workspace:GetAttributeChangedSignal("GameDay"):Connect(refresh)
	task.defer(refresh) -- after the map is there
end

return EventService
