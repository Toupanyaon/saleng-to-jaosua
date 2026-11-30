---
name: profilestore-player-data
description: Use when saving or loading player data, adding a field to the player data template, giving or removing items or currency, building trading or gifting, or handling join, leave, teleport, and server shutdown in this Roblox game.
---

# Player Data with ProfileStore

## Core principle

Player data is loaded and saved **only** through ProfileStore, which session-locks each profile so
two servers can never write the same player at once. That lock is what prevents item duplication
and data loss when a player hops servers quickly. Never call `DataStoreService` for player data.

ProfileStore is a third-party module (MadStudioRoblox/ProfileStore, Apache-2.0, license in
`third_party/`). It lives at `src/server/Packages/ProfileStore.luau`; do not edit it. The calls below
(`New`, `StartSessionAsync`, `AddUserId`, `Reconcile`, `OnSessionEnd`, `EndSession`, `Save`,
`OnAfterSave`, `LastSavedData`, `IsActive`) match its docs/api.md. For anything else, read that file.

## Pattern

```lua
-- Services/DataService.luau
local ProfileStore = require(script.Parent.Parent.Packages.ProfileStore)

local TEMPLATE = {
	Cash = 0,
	Inventory = {} :: { [string]: number },   -- itemId -> count
	Pity = {} :: { [string]: number },        -- lootTableId -> rolls since last rare
	PurchaseIds = {} :: { string },           -- recent receipt ids, see roblox-receipts-monetization
	DataVersion = 1,
}

local store = ProfileStore.New("PlayerData_v1", TEMPLATE)
local profiles: { [Player]: any } = {}

local function onPlayerAdded(player: Player)
	local profile = store:StartSessionAsync(tostring(player.UserId), {
		Cancel = function() return player.Parent ~= Players end,
	})
	if not profile then
		player:Kick("Could not load your data. Please rejoin.")
		return
	end
	profile:AddUserId(player.UserId)  -- GDPR
	profile:Reconcile()               -- fills fields added to TEMPLATE since last save
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:Kick("Your data was loaded on another server. Please rejoin.")
	end)
	if player.Parent == Players then
		profiles[player] = profile
	else
		profile:EndSession()
	end
end

Players.PlayerRemoving:Connect(function(player)
	local profile = profiles[player]
	if profile then profile:EndSession() end
end)
```

Also loop over `Players:GetPlayers()` at start for players who joined before the service loaded.

## Rules

| Rule | Why |
|---|---|
| Every read/write goes through `profiles[player].Data` on the server | One source of truth |
| If `profiles[player]` is nil, refuse the action | Data not loaded yet or session ended |
| New fields go into `TEMPLATE`; never assume old saves have them | `Reconcile()` only fills missing keys |
| Renaming or changing a field's type needs a migration keyed on `DataVersion` | Old saves keep the old shape |
| Trades change both profiles in one synchronous block, after validating both | No yield between remove and add |
| Store numbers and plain tables only | No Instances, Vector3, or CFrame in saved data |

## Common mistakes

- Granting an item, then yielding (`task.wait`, remote call) before the matching removal elsewhere.
- Keeping a cached copy of cash in another service that drifts from `Data.Cash`.
- Testing only in Studio solo play, where session-lock conflicts never happen. Test two servers.
