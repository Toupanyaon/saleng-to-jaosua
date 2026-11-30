---
name: roblox-receipts-monetization
description: Use when adding Developer Products, Game Passes, Robux purchases, MarketplaceService.ProcessReceipt, a shop that sells for Robux, daily rewards, or premium currency in this Roblox game.
---

# Receipts and Monetization

## Core principle

`MarketplaceService.ProcessReceipt` is assigned **once**, in one service, and it is idempotent:
Roblox can call it more than once for the same purchase, and the player must get the item exactly
once and never lose it.

## ProcessReceipt contract

1. Find the player and their loaded profile. Missing → return `NotProcessedYet` (Roblox retries).
2. If `receiptInfo.PurchaseId` is already in `profile.Data.PurchaseIds` → return `PurchaseGranted`
   without granting again.
3. Look up the product handler by `ProductId`. Unknown product → `NotProcessedYet` and log it.
4. Grant the item and append the `PurchaseId` in the same synchronous block (no yield between).
   Trim `PurchaseIds` to the last ~50 entries.
5. Return `PurchaseGranted` only once the `PurchaseId` appears in `profile.LastSavedData.PurchaseIds`:
   loop while `profile:IsActive()`, call `profile:Save()`, wait on `profile.OnAfterSave` if
   `LastSavedData` did not change, re-check, `task.wait(10)` between attempts. If the session ends
   first, return `NotProcessedYet`. Full reference: "Caching PurchaseId's" in the ProfileStore docs
   (docs/devproducts in MadStudioRoblox/ProfileStore).
6. Any error inside → return `NotProcessedYet`, never `PurchaseGranted`.

```lua
local productHandlers: { [number]: (Player, any) -> () } = {
	[PRODUCT_ID_CASH_SMALL] = function(player, data) data.Cash += 1000 end,
}
```

## Game Passes

- Check ownership on the server with `MarketplaceService:UserOwnsGamePassAsync` (wrapped in
  `pcall`), cache it per session, and refresh on `PromptGamePassPurchaseFinished`.
- A pass's effect is a `Source` in `Multipliers`, not a special case in reward code.

## Design guardrails (keep the game from feeling pay-to-win)

| Do | Avoid |
|---|---|
| Sell time savers, cosmetics, luck boosts with shown odds | Selling the only way to reach endgame |
| Daily login rewards and free AFK income | Ads for passes on every screen |
| A soft-currency sink (upgrades, repairs) | Inflation with nothing to spend on |

## Common mistakes

- Granting in `PromptProductPurchaseFinished`. That event is for UI only and is not a receipt.
- Returning `PurchaseGranted` when the profile is not loaded. The player paid and gets nothing.
- Two scripts setting `ProcessReceipt`. The last one wins silently.
