--!strict
-- Plays the sound effects of Config/Sounds. Every effect goes through one SoundGroup, so muting
-- is a single volume.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Sounds"))

local HEAR_DISTANCE = 120 -- studs, for sounds that come from a place

local Sfx = {}

local group = Instance.new("SoundGroup")
group.Name = "Effects"
group.Parent = SoundService

local function one(soundId: string, semitones: number, volume: number, parent: Instance)
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.PlaybackSpeed = 2 ^ (semitones / 12)
	sound.Volume = volume
	sound.RollOffMaxDistance = HEAR_DISTANCE
	sound.SoundGroup = group
	sound.Parent = parent
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
	task.delay(12, sound.Destroy, sound) -- in case it never loads
end

-- `at`: a part the sound comes from. Without it the sound plays everywhere, for this player only.
function Sfx.play(track: string, at: BasePart?)
	local parent: Instance = at or SoundService
	local custom = Sounds.CUSTOM[track]
	if custom and custom ~= "" then
		one("rbxassetid://" .. custom, 0, 0.6, parent)
		return
	end
	local notes = Sounds.tracks[track]
	if not notes then
		return
	end
	for _, note in notes do
		local soundId, semitones = note[1] :: string, note[2] :: number
		local start, volume = note[3] :: number, note[4] :: number
		if start <= 0 then
			one(soundId, semitones, volume, parent)
		else
			task.delay(start, one, soundId, semitones, volume, parent)
		end
	end
end

-- For sounds other code plays itself.
Sfx.group = group

function Sfx.setMuted(muted: boolean)
	group.Volume = if muted then 0 else 1
end

return Sfx
