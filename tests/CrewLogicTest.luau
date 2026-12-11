--!strict
local CrewLogic = require("../src/shared/Social/CrewLogic")
local Social = require("../src/shared/Config/Social")

local MAX, SECONDS, COLORS = Social.CREW_MAX, Social.CREW_INVITE_SECONDS, #Social.CREW_COLORS
local state = CrewLogic.new()

local function join(user: number, leader: number)
	assert(CrewLogic.invite(state, leader, user, 0, MAX, SECONDS))
	local crew = CrewLogic.crewOf(state, leader) :: CrewLogic.Crew
	assert(CrewLogic.accept(state, user, crew.id, 1, MAX))
end

-- Creating and inviting
assert(not CrewLogic.invite(state, 1, 2, 0, MAX, SECONDS), "no crew yet")
local crew = CrewLogic.create(state, 1, COLORS) :: CrewLogic.Crew
assert(crew and CrewLogic.isLeader(state, 1))
assert(CrewLogic.create(state, 1, COLORS) == nil, "one crew per player")
assert(not CrewLogic.invite(state, 1, 1, 0, MAX, SECONDS), "can't invite yourself")
assert(not CrewLogic.accept(state, 2, crew.id, 0, MAX), "not invited")
assert(CrewLogic.invite(state, 1, 2, 0, MAX, SECONDS))
assert(not CrewLogic.invite(state, 1, 2, 5, MAX, SECONDS), "no invite spam")
assert(not CrewLogic.accept(state, 2, crew.id + 1, 1, MAX), "another crew's id")
assert(not CrewLogic.accept(state, 2, crew.id, SECONDS, MAX), "expired")
assert(CrewLogic.accept(state, 2, crew.id, 1, MAX))
assert(CrewLogic.sameCrew(state, 1, 2) and not CrewLogic.sameCrew(state, 1, 3))
assert(not CrewLogic.sameCrew(state, 8, 9), "two players with no crew are not a crew")
assert(not CrewLogic.invite(state, 2, 3, 0, MAX, SECONDS), "only the leader invites")

-- Declining frees the player for another invite
assert(CrewLogic.invite(state, 1, 3, 0, MAX, SECONDS))
assert(CrewLogic.decline(state, 3) == 1 and CrewLogic.decline(state, 3) == nil)
join(3, 1)
join(4, 1)
assert(not CrewLogic.invite(state, 1, 5, 0, MAX, SECONDS), "full crew")

-- A crew that fills up before the invite is answered
local other = CrewLogic.create(state, 10, COLORS) :: CrewLogic.Crew
assert(other.color ~= crew.color, "crews get different colours")
for _, user in { 11, 12, 13, 14 } do
	assert(CrewLogic.invite(state, 10, user, 0, MAX, SECONDS))
end
for _, user in { 11, 12, 13 } do
	assert(CrewLogic.accept(state, user, other.id, 1, MAX))
end
assert(not CrewLogic.accept(state, 14, other.id, 1, MAX), "too late, full")
assert(not CrewLogic.invite(state, 10, 1, 0, MAX, SECONDS), "already in a crew")

-- Kicking and leaving
assert(not CrewLogic.kick(state, 2, 3), "only the leader kicks")
assert(not CrewLogic.kick(state, 1, 11), "not another crew's member")
assert(not CrewLogic.kick(state, 1, 1), "not yourself")
assert(CrewLogic.kick(state, 1, 3) and not CrewLogic.sameCrew(state, 1, 3))
CrewLogic.leave(state, 1)
assert(CrewLogic.isLeader(state, 2), "the longest-standing member takes over")
CrewLogic.leave(state, 2)
CrewLogic.leave(state, 4)
assert(state.crews[crew.id] == nil, "an empty crew is gone")
assert(CrewLogic.leave(state, 4) == nil)

-- Splitting a sale: nothing is lost or made up
for members = 1, MAX do
	for _, total in { 0, 1, 7, 100, 1234567 } do
		local each, seller = CrewLogic.split(total, members)
		assert(each * (members - 1) + seller == total, "split must add up")
		assert(seller >= each and each >= 0, "the remainder goes to the seller")
	end
end
local each, seller = CrewLogic.split(100, 3)
assert(each == 33 and seller == 34)

return nil
