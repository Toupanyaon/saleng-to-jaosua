--!strict
-- Soft looping music for the zone the player is in (Config/Sounds.MUSIC), fading between zones.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Sounds"))

local ZoneController = require(script.Parent:WaitForChild("ZoneController"))

local player = Players.LocalPlayer

local CHECK_SECONDS = 1
local FADE_SECONDS = 2

local MusicController = {}

local playing: Sound? = nil
local playingId = ""

local function fadeOut(sound: Sound)
	local fade = TweenService:Create(sound, TweenInfo.new(FADE_SECONDS), { Volume = 0 })
	fade.Completed:Once(function()
		sound:Destroy()
	end)
	fade:Play()
end

local function play(id: string)
	if id == playingId then
		return
	end
	playingId = id
	if playing then
		fadeOut(playing)
		playing = nil
	end
	if id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = "Music"
	sound.SoundId = "rbxassetid://" .. id
	sound.Looped = true
	sound.Volume = 0
	sound.Parent = SoundService
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(FADE_SECONDS), { Volume = Sounds.MUSIC_VOLUME }):Play()
	playing = sound
end

function MusicController:Start()
	while true do
		local zone = ZoneController.Zone() or "community"
		local off = player:GetAttribute("MusicOff") == true
		play(if off then "" else Sounds.MUSIC[zone] or "")
		task.wait(CHECK_SECONDS)
	end
end

return MusicController
