--!strict
-- Chasing a thief to take a stolen item back (round 2, phase R5). After a steal the owner (or a
-- member of the owner's crew) has CHASE_SECONDS to get within RANGE of the thief and hold
-- "ทวงคืน" for HOLD_DURATION. The item must still be in the thief's bag: once sold or loaded onto
-- a vehicle it is gone. The server gathers the facts and calls check(); where the item goes back
-- comes from returnTo(). Pure module (no Roblox APIs) so Lune can test every rule.
-- Rules: docs/GAME_DESIGN.md "โดนขโมยแล้วไล่ทวงคืนได้ R5".

export type Facts = {
	now: number,
	stolenAt: number, -- os.clock() of the steal
	isOwner: boolean, -- the claimer is the robbed player
	ownerCrew: boolean, -- the claimer is in the robbed player's crew
	distance: number, -- claimer to thief, studs
	heldSeconds: number, -- since the claimer started holding the prompt, timed by the server
	itemInBag: boolean, -- the thief still has the item in their bag
}

local ChaseRules = {
	CHASE_SECONDS = 15,
	RANGE = 8, -- studs
	HOLD_DURATION = 1, -- seconds the prompt must be held
	HOLD_TOLERANCE = 0.3, -- lag can make a full hold look a little shorter to the server
	HOLD_MAX = 5, -- a hold that began longer ago than this doesn't count
	THIEF_BAN = 60, -- seconds a caught thief may not steal
	ANNOUNCE_RADIUS = 50, -- studs around the thief that hear about it
}

-- Seconds left to reclaim (0 when over).
function ChaseRules.timeLeft(stolenAt: number, now: number): number
	return math.max(ChaseRules.CHASE_SECONDS - (now - stolenAt), 0)
end

-- Returns (true, nil) when the claim may happen, otherwise (false, reason in Thai).
function ChaseRules.check(f: Facts): (boolean, string?)
	if not f.isOwner and not f.ownerCrew then
		return false,
			"ทวงคืนได้เฉพาะเจ้าของกับแก๊งของเจ้าของ"
	end
	if ChaseRules.timeLeft(f.stolenAt, f.now) <= 0 then
		return false, "หมดเวลาทวงคืนแล้ว"
	end
	if f.distance > ChaseRules.RANGE + 2 then -- +2 tolerates movement during the hold
		return false, "อยู่ไกลเกินไป"
	end
	if f.heldSeconds < ChaseRules.HOLD_DURATION - ChaseRules.HOLD_TOLERANCE or f.heldSeconds > ChaseRules.HOLD_MAX then
		return false, "ต้องกดค้างให้ครบก่อน"
	end
	if not f.itemInBag then
		return false, "ขโมยเอาของไปแล้ว ทวงไม่ได้"
	end
	return true, nil
end

-- Where the item goes back: the owner's bag, else their vehicle, else cash at the first shop's price.
function ChaseRules.returnTo(bagFree: number, vehicleFree: number): "bag" | "vehicle" | "cash"
	if bagFree > 0 then
		return "bag"
	elseif vehicleFree > 0 then
		return "vehicle"
	end
	return "cash"
end

-- Seconds a caught thief must still wait (0 when free).
function ChaseRules.banLeft(bannedUntil: number?, now: number): number
	return if bannedUntil then math.max(bannedUntil - now, 0) else 0
end

return ChaseRules
