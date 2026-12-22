--!strict
-- Roblox's emoji font stops at Unicode 12 (checked in Studio, December 2026): anything newer shows
-- as an empty box on every device. Scans every source file for emoji it cannot draw.
local fs = require("@lune/fs")

-- Emoji added in Unicode 13 and later, as code point ranges.
local MISSING = {
	{ 0x1F6D6, 0x1F6D8 },
	{ 0x1F6DC, 0x1F6DF },
	{ 0x1F6FB, 0x1F6FC },
	{ 0x1F7F0, 0x1F7F0 },
	{ 0x1F90C, 0x1F90C },
	{ 0x1F972, 0x1F972 },
	{ 0x1F977, 0x1F979 },
	{ 0x1F9A3, 0x1F9A4 },
	{ 0x1F9AB, 0x1F9AD },
	{ 0x1F9CB, 0x1F9CC },
	{ 0x1FA74, 0x1FA77 },
	{ 0x1FA7B, 0x1FA7F },
	{ 0x1FA83, 0x1FA8F },
	{ 0x1FA96, 0x1FAFF },
}

local function isMissing(code: number): boolean
	for _, range in MISSING do
		if code >= range[1] and code <= range[2] then
			return true
		end
	end
	return false
end

local found = {}
local function scan(path: string)
	for _, name in fs.readDir(path) do
		local full = path .. "/" .. name
		if fs.isDir(full) then
			scan(full)
		elseif string.match(name, "%.luau$") then
			for _, code in utf8.codes(fs.readFile(full)) do
				if isMissing(code) then
					table.insert(found, string.format("%s: %s (U+%X)", full, utf8.char(code), code))
				end
			end
		end
	end
end
scan("src")

assert(#found == 0, "Roblox cannot draw these emoji:\n" .. table.concat(found, "\n"))

return nil
