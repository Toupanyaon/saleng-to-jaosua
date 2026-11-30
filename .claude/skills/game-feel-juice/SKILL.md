---
name: game-feel-juice
description: Use when adding or polishing a reward moment, item reveal, dig or pickup action, selling, level-up, purchase confirmation, UI popup, or anything that should feel satisfying or make a good clip in this Roblox game.
---

# Game Feel (Juice)

## Core principle

Every player action gets immediate feedback, and **feedback size scales with rarity**. The rare
reveal is the moment players and YouTubers clip, so it gets the biggest treatment. All of this is
client-side, triggered by the server's result remote; the client never decides the result.

## Feedback by rarity

| Rarity | Sound | Visual | Extra |
|---|---|---|---|
| Common | Short pickup sound, pitch random 0.9–1.1 | Item icon pops (scale 0 → 1.15 → 1) | — |
| Rare | Brighter sound | Popup + `ParticleEmitter:Emit(20)` | Small camera shake |
| Epic | Rising jingle | Screen-edge glow in rarity color | 0.5 s slow reveal |
| Legendary | Fanfare | Full-screen flash, big particles, slow reveal | Server-wide announcement (sent by the server) |

## Building blocks

```lua
-- Pop a GuiObject in: overshoot then settle.
local function pop(gui: GuiObject)
	local scale = gui:FindFirstChildOfClass("UIScale") or Instance.new("UIScale", gui)
	scale.Scale = 0
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- Same sound, slightly different every time, so repeats don't grate.
local function playVaried(sound: Sound)
	local s = sound:Clone()
	s.PlaybackSpeed = 0.9 + math.random() * 0.2
	s.Parent = SoundService
	s:Play()
	s.Ended:Once(function() s:Destroy() end)
end
```

- **Camera shake:** offset `Camera.CFrame` by a small random amount that decays over ~0.3 s in a
  `RenderStepped` connection; disconnect when done.
- **Number ticks:** tween a displayed cash value up to the new total instead of jumping.
- **Respect settings:** offer a toggle to reduce shake and flashes.

## Common mistakes

- Creating a new `Sound` or `ParticleEmitter` per event without destroying it.
- Waiting for the server before giving any feedback. Give instant input feedback (button press
  sound, dig swing), then reveal the result when the server replies.
- Equal fanfare for everything: if commons get fireworks, legendaries feel like nothing.
