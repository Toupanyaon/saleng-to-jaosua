--!strict
-- Creates every RemoteEvent once, in ReplicatedStorage.Remotes. Server code requires this module;
-- client code waits for the instances by name.
--
--   BuyUpgrade  client -> server  (kind: "Vehicle" | "Tool" | "Bag")  server picks the tier and price
--   SummonVehicle client -> server ()                              spawn your vehicle next to you
--   SetPaint    client -> server  (index 1..8)                     free vehicle paint
--   SetSpecialPaint client -> server (paintId | "")               owned cosmetic paint, "" = none
--   ShowDaily   server -> client  ()                               open the login-streak window
--   ClaimDaily  client -> server  ()                               claim today's streak reward
--   ClaimQuest  client -> server  (index 1..3)                     claim a finished daily quest
--   DeliverQuest client -> server (index 1..3)                     hand in items for a delivery quest
--   OpenFreeSafe client -> server ()                               use one free old-safe opening
--   LootFound   server -> client  (itemId, safeContentId?, position)
--   Notify      server -> client  (text, rarity?)                  toast message
--   OpenShop    server -> client  (shop: BasePart, buyerId)        open the sell window
--   SellItems   client -> server  (shop: BasePart, { [itemId]: count })
--                                 server re-checks shop, distance, buyer and owned counts

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = ReplicatedStorage:FindFirstChild("Remotes")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	folder.Parent = ReplicatedStorage
end

local function event(name: string): RemoteEvent
	local existing = (folder :: Instance):FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

return {
	BuyUpgrade = event("BuyUpgrade"),
	LootFound = event("LootFound"),
	Notify = event("Notify"),
	OpenShop = event("OpenShop"),
	SellItems = event("SellItems"),
	SummonVehicle = event("SummonVehicle"),
	SetPaint = event("SetPaint"),
	SetSpecialPaint = event("SetSpecialPaint"),
	ShowDaily = event("ShowDaily"),
	ClaimDaily = event("ClaimDaily"),
	ClaimQuest = event("ClaimQuest"),
	DeliverQuest = event("DeliverQuest"),
	OpenFreeSafe = event("OpenFreeSafe"),
	-- Zones: server opens the unlock window at a gate; client asks to unlock; server confirms.
	OpenZoneGate = event("OpenZoneGate"),
	UnlockZone = event("UnlockZone"),
	ZoneUnlocked = event("ZoneUnlocked"),
	-- Empire: server opens the window at the plot's board; client sends an action; server tells
	-- the client about offline earnings and plays the construction scene for everyone.
	OpenEmpire = event("OpenEmpire"),
	EmpireAction = event("EmpireAction"),
	EmpireOffline = event("EmpireOffline"),
	EmpireBuilt = event("EmpireBuilt"),
	EmpireEnding = event("EmpireEnding"),
	-- R3 worker house (HouseService)
	OpenHouse = event("OpenHouse"),
	HouseAction = event("HouseAction"),
	-- R3 villagers (VillagerService): client -> server talk (villagerId) and dialog buttons
	-- (villagerId, "accept" | "handIn" | "cancel"); server -> client the dialog (JSON) and a
	-- finished request (villagerId, cash, level before, level after).
	VillagerTalk = event("VillagerTalk"),
	VillagerAction = event("VillagerAction"),
	VillagerDialog = event("VillagerDialog"),
	VillagerReward = event("VillagerReward"),
	-- R3 story (StoryService): client -> server (action, arg?): "play" | "replay" sceneId |
	-- "sceneDone" | "storyDig" | "chaseStart" | "catch"; server -> client a scene to play
	-- (sceneId, JSON of plot markers) and a banner (kind "start" | "done", chapter number).
	StoryAction = event("StoryAction"),
	StoryScene = event("StoryScene"),
	StoryBanner = event("StoryBanner"),
	-- Friends: client asks for a crew action ("create" | "invite" userId | "accept" crewId |
	-- "decline" | "leave" | "kick" userId); server shows an invite (crewId, inviter's name);
	-- client chooses who may ride their vehicle (true = anyone, false = crew and friends).
	CrewAction = event("CrewAction"),
	CrewInvite = event("CrewInvite"),
	SetSeatsOpen = event("SetSeatsOpen"),
	-- Tutorial: client -> server (), skip it for good.
	SkipTutorial = event("SkipTutorial"),
	-- Robux shop: client asks to buy (key); the server opens Roblox's purchase window.
	-- Cosmetics: client wears one (kind, id | "" to take off), or honks; the server tells everyone
	-- whose horn to play (chassis part, horn id).
	BuyRobux = event("BuyRobux"),
	EquipCosmetic = event("EquipCosmetic"),
	Horn = event("Horn"),
	HornPlayed = event("HornPlayed"),
	-- Settings: client turns one on or off ("MusicOff" | "EffectsOff" | "ShakeOff", boolean).
	SetSetting = event("SetSetting"),
	-- Achievements: server -> client (achievementId, cash reward, new free title id or nil).
	AchievementDone = event("AchievementDone"),
	-- Server -> client: (kind, ...) for combo big rolls, double digs and surprises (R2).
	DigBonus = event("DigBonus"),
	-- Server -> client: (setId, new free title id or nil) when a collection-book set is done (R4).
	SetDone = event("SetDone"),
	-- Server -> robbed player: (thief: Player, itemId, seconds to reclaim) to start the chase (R5).
	Stolen = event("Stolen"),
}
