--!strict
-- Every sound effect, written as notes played on sounds that ship with Roblox itself (free for any
-- game to use; nothing to upload). To use a real recording instead, put its asset id in CUSTOM.
-- Pure data (no Roblox APIs, no requires). Played by client UI/Sfx.

-- [1] instrument, [2] semitones up or down, [3] seconds after the start, [4] volume
export type Note = { string | number }

local PLUCK = "rbxasset://sounds/volume_slider.ogg" -- a soft plucked note
local THUD = "rbxasset://sounds/action_jump_land.mp3"
local BOOM = "rbxasset://sounds/impact_explosion_03.mp3"
local RUSTLE = "rbxasset://sounds/action_get_up.mp3"

local function tune(instrument: string, gap: number, volume: number, steps: { number }): { Note }
	local notes = {}
	for i, step in steps do
		table.insert(notes, { instrument, step, (i - 1) * gap, volume })
	end
	return notes
end

local function with(...: { Note }): { Note }
	local all = {}
	for _, notes in { ... } do
		for _, note in notes do
			table.insert(all, note)
		end
	end
	return all
end

-- A held, buzzing note: the same pluck many times a second, with a fifth on top.
local function buzz(step: number, start: number, seconds: number): { Note }
	local notes: { Note } = {}
	for i = 0, math.floor(seconds / 0.04) do
		table.insert(notes, { PLUCK, step, start + i * 0.04, 0.5 })
		table.insert(notes, { PLUCK, step + 4, start + i * 0.04 + 0.02, 0.4 })
	end
	return notes
end

return {
	tracks = {
		click = tune(PLUCK, 0, 0.2, { 12 }),
		dig = { { THUD, 0, 0, 1.5 }, { RUSTLE, 4, 0.05, 2 } },
		load = { { THUD, -3, 0, 1.5 }, { THUD, 0, 0.12, 1.5 }, { THUD, 3, 0.24, 1.2 } },

		-- Finds, by rarity
		Common = tune(PLUCK, 0, 0.3, { 12 }),
		Uncommon = tune(PLUCK, 0.08, 0.35, { 12, 16 }),
		Rare = tune(PLUCK, 0.08, 0.4, { 12, 16, 19, 24 }),
		Epic = tune(PLUCK, 0.09, 0.5, { 7, 12, 16, 19, 24, 28 }),
		-- Boom, drum roll, then a pentatonic run like a ranat.
		Legendary = with(
			{ { BOOM, 5, 0, 0.35 } :: Note },
			tune(THUD, 0.11, 2.5, { -5, -5, 0, -5, -5, 0, 2, 4, 7 }),
			tune(PLUCK, 0.075, 0.6, { 0, 2, 4, 7, 9, 12, 9, 12, 14, 16, 19, 21, 24, 24, 24 })
		),

		cash = tune(PLUCK, 0.07, 0.4, { 19, 24 }),
		bigCash = tune(PLUCK, 0.06, 0.45, { 12, 16, 19, 24, 19, 24 }),
		upgrade = tune(PLUCK, 0.1, 0.45, { 7, 12, 16, 24 }),
		unlock = with({ { BOOM, 10, 0, 0.2 } :: Note }, tune(PLUCK, 0.1, 0.5, { 0, 4, 7, 12, 16, 19, 24 })),
		reward = tune(PLUCK, 0.08, 0.45, { 12, 14, 16, 19, 24 }),
		achievement = with(
			tune(PLUCK, 0.09, 0.5, { 12, 16, 19, 24 }),
			{ { PLUCK, 28, 0.42, 0.6 }, { PLUCK, 31, 0.42, 0.5 } } :: { Note }
		),
		-- R2: combo big roll, double dig and the small surprises.
		combo = tune(PLUCK, 0, 0.25, { 19 }),
		bigRoll = with({ { BOOM, 12, 0, 0.15 } :: Note }, tune(PLUCK, 0.06, 0.5, { 12, 16, 19, 24, 28, 31 })),
		double = tune(PLUCK, 0.1, 0.45, { 16, 16, 21 }),
		meow = tune(PLUCK, 0.07, 0.35, { 17, 20, 15 }),
		flutter = {
			{ RUSTLE, 8, 0, 1.5 },
			{ RUSTLE, 10, 0.08, 1.5 },
			{ RUSTLE, 12, 0.16, 1.2 },
			{ RUSTLE, 9, 0.24, 1 },
		},
		-- R3 day/night: a falling evening phrase, and a bright rising morning one.
		nightfall = tune(PLUCK, 0.16, 0.45, { 12, 9, 7, 4, 0 }),
		daybreak = tune(PLUCK, 0.1, 0.45, { 0, 4, 7, 12, 16, 19 }),
		stolen = tune(PLUCK, 0.12, 0.5, { 4, 1, -3 }),
		error = tune(PLUCK, 0.1, 0.35, { -2, -7 }),
		-- R3 villagers: a soft blip while dialog text types, and a friendship level up.
		talk = tune(PLUCK, 0, 0.12, { 19 }),
		friend = tune(PLUCK, 0.09, 0.5, { 12, 16, 19, 24, 28, 31 }),
		-- R3 house: a knock at the door and a hello for a new worker; a soft rustle and thump when a
		-- worker empties their sack (quiet: it happens all the time).
		hire = with(
			{ { THUD, 7, 0, 1.2 }, { THUD, 7, 0.13, 1.2 } } :: { Note },
			{
				{ PLUCK, 12, 0.3, 0.45 },
				{ PLUCK, 16, 0.38, 0.45 },
				{ PLUCK, 19, 0.46, 0.45 },
				{ PLUCK, 24, 0.6, 0.5 },
			} :: { Note }
		),
		dump = { { RUSTLE, -2, 0, 0.7 }, { THUD, -5, 0.2, 0.5 } },
		coffee = tune(PLUCK, 0.07, 0.45, { 12, 17, 21, 24, 29 }),

		-- Horns (Config/Cosmetics ids)
		hornTuktuk = with(buzz(-3, 0, 0.28), buzz(-3, 0.42, 0.28)),
		hornMarket = tune(PLUCK, 0.17, 0.7, { 7, 9, 12, 9, 7, 4, 7, 12 }),
	} :: { [string]: { Note } },

	-- Track name -> asset id (digits) of an uploaded sound that replaces it. "" keeps the notes.
	CUSTOM = {} :: { [string]: string },

	-- Looping background music per zone id -> asset id (digits). "" = no music in that zone.
	MUSIC = {
		community = "",
		nightMarket = "",
		temple = "",
	} :: { [string]: string },
	MUSIC_VOLUME = 0.25,
}
