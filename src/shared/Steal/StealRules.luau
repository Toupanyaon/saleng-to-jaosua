--!strict
-- When one player may steal from another. The server gathers the facts and calls check();
-- the answer and its Thai reason go straight to the thief as a toast.
-- Pure module (no Roblox APIs) so Lune can test every rule.

export type Facts = {
	now: number,
	sameUser: boolean,
	distance: number,
	thiefLastSteal: number?, -- os.clock() of the thief's last successful steal
	thiefBannedUntil: number?, -- os.clock() until which a caught thief may not steal (R5)
	victimProtectedUntil: number?, -- os.clock() until which the victim can't be robbed
	thiefPlaySeconds: number,
	victimPlaySeconds: number,
	thiefInSafeZone: boolean,
	victimInSafeZone: boolean,
	victimCargoCount: number, -- items on the victim's vehicle
	thiefFreeSpace: number, -- free slots in the thief's bag
	victimDriving: boolean, -- the owner is sitting in the vehicle
	victimInCutscene: boolean?, -- the owner is watching a story scene (R3 S4)
	vehicleGuarded: boolean, -- someone is riding in a passenger seat
	sameCrew: boolean, -- thief and victim are in the same crew
	heldSeconds: number, -- since the thief started holding the prompt, timed by the server
}

local StealRules = {
	RANGE = 10, -- studs
	HOLD_DURATION = 1.5, -- seconds the prompt must be held
	HOLD_TOLERANCE = 0.3, -- lag can make a full hold look a little shorter to the server
	HOLD_MAX = 5, -- a hold that began longer ago than this doesn't count
	THIEF_COOLDOWN = 20, -- seconds between a thief's steals
	VICTIM_PROTECTION = 30, -- seconds a robbed player is immune
	NEWBIE_SECONDS = 600, -- total play time before a player can steal or be robbed
}

-- Returns (true, nil) when the steal may happen, otherwise (false, reason in Thai).
function StealRules.check(f: Facts): (boolean, string?)
	if f.sameUser then
		return false, "ขโมยของตัวเองไม่ได้"
	end
	if f.sameCrew then
		return false, "ขโมยของแก๊งเดียวกันไม่ได้"
	end
	if f.distance > StealRules.RANGE + 2 then -- +2 tolerates movement during the hold
		return false, "อยู่ไกลเกินไป"
	end
	if f.heldSeconds < StealRules.HOLD_DURATION - StealRules.HOLD_TOLERANCE or f.heldSeconds > StealRules.HOLD_MAX then
		return false, "ต้องกดค้างให้ครบก่อน"
	end
	if f.thiefPlaySeconds < StealRules.NEWBIE_SECONDS then
		return false,
			"ต้องเล่นครบ 10 นาทีก่อนถึงจะขโมยได้"
	end
	if f.victimPlaySeconds < StealRules.NEWBIE_SECONDS then
		return false, "ผู้เล่นใหม่ยังโดนขโมยไม่ได้"
	end
	if f.victimDriving then
		return false, "เจ้าของนั่งอยู่บนรถ ขโมยไม่ได้"
	end
	if f.victimInCutscene then
		return false,
			"เจ้าของรถกำลังดูเนื้อเรื่องอยู่ ขโมยไม่ได้"
	end
	if f.vehicleGuarded then
		return false, "มีคนเฝ้ารถอยู่ ขโมยไม่ได้"
	end
	if f.thiefInSafeZone or f.victimInSafeZone then
		return false, "ห้ามขโมยในโซนปลอดภัย"
	end
	if f.thiefLastSteal and f.now - f.thiefLastSteal < StealRules.THIEF_COOLDOWN then
		local waitFor = math.ceil(StealRules.THIEF_COOLDOWN - (f.now - f.thiefLastSteal))
		return false, string.format("รออีก %d วินาที", waitFor)
	end
	if f.thiefBannedUntil and f.now < f.thiefBannedUntil then
		local waitFor = math.ceil(f.thiefBannedUntil - f.now)
		return false,
			string.format(
				"โดนทวงคืนมา ห้ามขโมยอีก %d วินาที",
				waitFor
			)
	end
	if f.victimProtectedUntil and f.now < f.victimProtectedUntil then
		return false, "คนนี้เพิ่งโดนขโมยไป รอสักพัก"
	end
	if f.victimCargoCount <= 0 then
		return false, "บนรถไม่มีของ"
	end
	if f.thiefFreeSpace <= 0 then
		return false, "กระสอบคุณเต็มแล้ว"
	end
	return true, nil
end

return StealRules
