---
name: roblox-remote-security
description: Use when adding or changing any RemoteEvent, RemoteFunction, or client-to-server action in this Roblox game, or any code path that gives money, items, XP, or moves a player — including "quick" prototypes, UI buttons that buy or sell, and anything an exploiter could fire with their own arguments.
---

# Roblox Remote Security

## Core principle

Exploiters run their own code on the client and fire every remote with any arguments, at any rate,
from any position. **The client sends an intent. The server decides the outcome.**

## Checklist for every OnServerEvent / OnServerInvoke

Do all six, in this order, before touching player data:

1. **Type-check every argument** with `typeof`. Unknown or extra arguments are rejected.
2. **Look up the target on the server** (pile, shop item, vehicle) by id. Missing → reject.
3. **Ownership / state:** does this player own it, can they afford it, is it unlocked?
4. **Distance:** compare the player's `HumanoidRootPart` position with the target on the server.
5. **Cooldown + rate limit** per player, timed with `os.clock()` on the server.
6. **Compute the result on the server** (price, loot, reward), apply it, then `FireClient` only so
   the client can animate it.

```lua
-- Services/ScrapService.luau (shape to copy)
local DIG_RANGE = 12
local DIG_COOLDOWN = 0.75
local lastDig: { [Player]: number } = {}

digRemote.OnServerEvent:Connect(function(player: Player, pileId: unknown)
	if typeof(pileId) ~= "string" then return end                          -- 1 type
	local pile = piles[pileId]
	if not pile then return end                                             -- 2 exists
	if not canDig(player, pile) then return end                             -- 3 ownership/state
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or (root.Position - pile.Position).Magnitude > DIG_RANGE then return end -- 4 distance
	local now = os.clock()
	if now - (lastDig[player] or 0) < DIG_COOLDOWN then return end          -- 5 cooldown
	lastDig[player] = now
	local item = rollLoot(player, pile)                                     -- 6 server decides
	grantItem(player, item)
	digResultRemote:FireClient(player, item.id)
end)

Players.PlayerRemoving:Connect(function(player) lastDig[player] = nil end)
```

## Why teleport and speed hacks stop paying

Movement is client-owned, so an exploiter can teleport. Rule 4 (server distance check) plus rule 5
(cooldown) mean teleporting gives no extra loot or money, which removes the reason to do it.

## Red flags — stop and rewrite

| You are about to... | Instead |
|---|---|
| Accept `amount`, `price`, `reward`, `itemId to grant`, or `position` from the client | Send only an id; look up or compute the value on the server |
| Skip checks "because it's just a prototype" | Prototypes become the shipped game; add the six checks now |
| Trust a value because "the UI only lets them pick valid ones" | The exploiter is not using your UI |
| Use `RemoteFunction:InvokeClient` | Never: a client can hang or error the server thread |
| Put game rules in a LocalScript and "sync" the result | Rules live in `src/server/Services` |
| Store a cooldown on the client | Cooldowns live in a server table keyed by Player |

## Common mistakes

- Forgetting `PlayerRemoving` cleanup, so per-player tables leak.
- Checking distance against a position the client sent instead of the server's `HumanoidRootPart`.
- Granting before validating, then "rolling back" on failure. Validate first, grant once.
