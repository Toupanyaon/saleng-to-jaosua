--!strict
-- Who is in which crew. Players are user ids; a crew's members are in the order they joined and
-- the first one is the leader, so when the leader leaves the longest-standing member takes over.
-- Pure module (no Roblox APIs) so Lune can test it.

export type Crew = { id: number, color: number, members: { number } }
export type Invite = { crewId: number, from: number, expires: number }
export type State = {
	nextId: number,
	crews: { [number]: Crew },
	crewIdOf: { [number]: number },
	invites: { [number]: Invite }, -- by invited user
}

local CrewLogic = {}

function CrewLogic.new(): State
	return { nextId = 1, crews = {}, crewIdOf = {}, invites = {} }
end

function CrewLogic.crewOf(state: State, user: number): Crew?
	local id = state.crewIdOf[user]
	return if id then state.crews[id] else nil
end

function CrewLogic.sameCrew(state: State, a: number, b: number): boolean
	local id = state.crewIdOf[a]
	return id ~= nil and id == state.crewIdOf[b]
end

function CrewLogic.isLeader(state: State, user: number): boolean
	local crew = CrewLogic.crewOf(state, user)
	return crew ~= nil and crew.members[1] == user
end

-- The lowest colour no other crew is using.
local function freeColor(state: State, colorCount: number): number
	local used = {}
	for _, crew in state.crews do
		used[crew.color] = true
	end
	for color = 1, colorCount do
		if not used[color] then
			return color
		end
	end
	return 1
end

-- Starts a crew with one member. Nil when the player is already in one.
function CrewLogic.create(state: State, user: number, colorCount: number): Crew?
	if state.crewIdOf[user] then
		return nil
	end
	local crew: Crew = { id = state.nextId, color = freeColor(state, colorCount), members = { user } }
	state.nextId += 1
	state.crews[crew.id] = crew
	state.crewIdOf[user] = crew.id
	state.invites[user] = nil
	return crew
end

-- The leader invites someone. Returns (true, nil) or (false, reason in Thai).
function CrewLogic.invite(
	state: State,
	from: number,
	target: number,
	now: number,
	maxMembers: number,
	seconds: number
): (boolean, string?)
	local crew = CrewLogic.crewOf(state, from)
	if not crew then
		return false, "ตั้งแก๊งก่อนถึงจะเชิญได้"
	end
	if crew.members[1] ~= from then
		return false, "หัวหน้าแก๊งเท่านั้นที่เชิญได้"
	end
	if target == from then
		return false, "เชิญตัวเองไม่ได้"
	end
	if #crew.members >= maxMembers then
		return false, "แก๊งเต็มแล้ว"
	end
	if state.crewIdOf[target] then
		return false, "คนนี้มีแก๊งอยู่แล้ว"
	end
	local pending = state.invites[target]
	if pending and now < pending.expires then
		return false, "คนนี้มีคำเชิญค้างอยู่ รอสักครู่"
	end
	state.invites[target] = { crewId = crew.id, from = from, expires = now + seconds }
	return true, nil
end

-- Takes up the waiting invite to this crew. Returns the crew, or (nil, reason in Thai).
function CrewLogic.accept(state: State, user: number, crewId: number, now: number, maxMembers: number): (Crew?, string?)
	local invite = state.invites[user]
	if not invite or invite.crewId ~= crewId or now >= invite.expires then
		return nil, "คำเชิญหมดอายุแล้ว"
	end
	state.invites[user] = nil
	if state.crewIdOf[user] then
		return nil, "คุณมีแก๊งอยู่แล้ว"
	end
	local crew = state.crews[crewId]
	if not crew then
		return nil, "แก๊งนี้ไม่มีแล้ว"
	end
	if #crew.members >= maxMembers then
		return nil, "แก๊งเต็มแล้ว"
	end
	table.insert(crew.members, user)
	state.crewIdOf[user] = crew.id
	return crew, nil
end

-- Says no to a waiting invite. Returns who sent it.
function CrewLogic.decline(state: State, user: number): number?
	local invite = state.invites[user]
	state.invites[user] = nil
	return if invite then invite.from else nil
end

-- Leaves the crew (also when leaving the server). An empty crew is gone. Returns the crew left.
function CrewLogic.leave(state: State, user: number): Crew?
	local crew = CrewLogic.crewOf(state, user)
	if not crew then
		return nil
	end
	local index = table.find(crew.members, user)
	if index then
		table.remove(crew.members, index)
	end
	state.crewIdOf[user] = nil
	if #crew.members == 0 then
		state.crews[crew.id] = nil
	end
	return crew
end

-- The leader removes a member. Returns whether it happened.
function CrewLogic.kick(state: State, leader: number, target: number): boolean
	if leader == target or not CrewLogic.isLeader(state, leader) or not CrewLogic.sameCrew(state, leader, target) then
		return false
	end
	CrewLogic.leave(state, target)
	return true
end

-- A sale split evenly, rounded down; the seller keeps what rounding leaves over.
-- Returns (each other member's share, the seller's share).
function CrewLogic.split(total: number, members: number): (number, number)
	if members <= 1 then
		return 0, total
	end
	local each = math.floor(total / members)
	return each, total - each * (members - 1)
end

return CrewLogic
