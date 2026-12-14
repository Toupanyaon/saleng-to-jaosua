--!strict
-- Blocky people built on this client only: the villagers (R3 S3) and the story's actors (S4).
-- Looks only, never touched by the server. Every part is anchored and placed each frame from the
-- body's CFrame, so walking is just a swing of the arms and legs.
--
--   local c = Characters.build("auntSri")
--   c.model.Parent = workspace
--   Characters.place(c, CFrame.new(x, groundY + Characters.HIP, z), walkPhase)

local Characters = {}

Characters.HIP = 3 -- body center above the ground

export type Character = {
	id: string,
	model: Model,
	body: BasePart,
	head: BasePart,
	parts: { { part: BasePart, offset: CFrame, swing: number } }, -- swing: 0 = rigid, +-1 = limbs
}

local SKIN = Color3.fromRGB(225, 175, 130)
local SKIN_DARK = Color3.fromRGB(196, 146, 104)
local HAIR = Color3.fromRGB(40, 32, 28)
local GREY_HAIR = Color3.fromRGB(205, 205, 200)

type Outfit = {
	shirt: Color3,
	pants: Color3,
	arms: Color3?, -- sleeves (default: shirt)
	skin: Color3?,
	width: number?, -- body width (default 2)
	height: number?, -- leg length (default 2)
	extras: ((add: (Vector3, Vector3, Color3, string?, number?) -> BasePart) -> ())?,
}

local OUTFITS: { [string]: Outfit } = {
	-- ลุงเหล็ก: blue work shirt, welding mask pushed up on the head.
	uncleLek = {
		shirt = Color3.fromRGB(46, 90, 170),
		pants = Color3.fromRGB(50, 50, 58),
		skin = SKIN_DARK,
		extras = function(add)
			add(Vector3.new(1.3, 0.3, 1.3), Vector3.new(0, 5.3, 0), HAIR)
			add(Vector3.new(1.3, 0.9, 0.25), Vector3.new(0, 5.55, -0.45), Color3.fromRGB(60, 62, 66))
			add(Vector3.new(0.8, 0.3, 0.05), Vector3.new(0, 5.6, -0.6), Color3.fromRGB(30, 90, 60), "Glass")
			add(Vector3.new(2.02, 0.25, 1.02), Vector3.new(0, 2.15, 0), Color3.fromRGB(35, 35, 40))
		end,
	},
	-- ป้าศรี: flower-print apron, a ladle in hand, hair in a bun.
	auntSri = {
		shirt = Color3.fromRGB(190, 140, 200),
		pants = Color3.fromRGB(120, 70, 60),
		extras = function(add)
			add(Vector3.new(1.3, 0.35, 1.3), Vector3.new(0, 5.3, 0), GREY_HAIR)
			add(Vector3.new(0.6, 0.6, 0.6), Vector3.new(0, 5.4, 0.6), GREY_HAIR)
			add(Vector3.new(1.7, 2.1, 0.1), Vector3.new(0, 2.6, -0.55), Color3.fromRGB(250, 235, 235))
			for _, at in { { -0.4, 3.1 }, { 0.45, 2.6 }, { -0.2, 2.0 }, { 0.3, 3.4 } } do
				add(Vector3.new(0.3, 0.3, 0.05), Vector3.new(at[1], at[2], -0.62), Color3.fromRGB(235, 90, 130))
			end
			add(Vector3.new(0.15, 1.6, 0.15), Vector3.new(1.3, 2.3, -0.5), Color3.fromRGB(170, 170, 175), nil, 1)
			add(Vector3.new(0.5, 0.25, 0.5), Vector3.new(1.3, 1.45, -0.5), Color3.fromRGB(170, 170, 175), nil, 1)
		end,
	},
	-- น้องบอล: yellow T-shirt, shorts, a bag of bottles on the back. A bit smaller.
	nongBall = {
		shirt = Color3.fromRGB(250, 210, 60),
		pants = Color3.fromRGB(60, 90, 160),
		arms = SKIN,
		height = 1.4,
		extras = function(add)
			add(Vector3.new(1.3, 0.3, 1.3), Vector3.new(0, 5.3, 0), HAIR)
			add(Vector3.new(1.4, 1.8, 0.9), Vector3.new(0, 2.9, 0.95), Color3.fromRGB(210, 235, 240), "Glass")
			for _, at in { { -0.35, 3.4 }, { 0.3, 3.6 }, { 0, 3.3 } } do
				add(Vector3.new(0.3, 0.9, 0.3), Vector3.new(at[1], at[2], 0.95), Color3.fromRGB(120, 210, 230))
			end
		end,
	},
	-- เจ๊หมวย: flower-print shirt, permed hair.
	jeMuay = {
		shirt = Color3.fromRGB(215, 60, 80),
		pants = Color3.fromRGB(30, 30, 36),
		extras = function(add)
			for _, at in
				{
					{ -0.45, 5.35, -0.2 },
					{ 0.45, 5.35, -0.2 },
					{ 0, 5.45, 0 },
					{ -0.45, 5.2, 0.4 },
					{ 0.45, 5.2, 0.4 },
					{ 0, 5.3, 0.5 },
				}
			do
				add(Vector3.new(0.65, 0.65, 0.65), Vector3.new(at[1], at[2], at[3]), Color3.fromRGB(70, 40, 30), "Ball")
			end
			for _, at in { { -0.5, 3.4 }, { 0.5, 2.8 }, { -0.3, 2.4 }, { 0.2, 3.6 } } do
				add(Vector3.new(0.4, 0.4, 0.05), Vector3.new(at[1], at[2], -0.52), Color3.fromRGB(255, 220, 90))
			end
		end,
	},
	-- ตาเปี๊ยก: indigo mor hom shirt, thick glasses, a walking stick, white hair.
	taPiak = {
		shirt = Color3.fromRGB(40, 50, 95),
		pants = Color3.fromRGB(40, 50, 95),
		extras = function(add)
			add(Vector3.new(1.3, 0.25, 1.3), Vector3.new(0, 5.25, 0), GREY_HAIR)
			add(Vector3.new(1.0, 0.35, 0.08), Vector3.new(0, 4.75, -0.63), Color3.fromRGB(20, 20, 20))
			add(Vector3.new(0.35, 0.25, 0.04), Vector3.new(-0.25, 4.75, -0.68), Color3.fromRGB(200, 230, 255), "Glass")
			add(Vector3.new(0.35, 0.25, 0.04), Vector3.new(0.25, 4.75, -0.68), Color3.fromRGB(200, 230, 255), "Glass")
			add(Vector3.new(0.2, 3.2, 0.2), Vector3.new(1.45, 1.6, -0.6), Color3.fromRGB(110, 70, 40), nil, 1)
		end,
	},
	-- เสี่ยหน่อง (S4): white suit, gold chain, dark glasses, big belly.
	siaNong = {
		shirt = Color3.fromRGB(245, 245, 240),
		pants = Color3.fromRGB(245, 245, 240),
		width = 2.8,
		extras = function(add)
			add(Vector3.new(1.3, 0.25, 1.3), Vector3.new(0, 5.25, 0), HAIR)
			add(Vector3.new(1.1, 0.3, 0.08), Vector3.new(0, 4.75, -0.63), Color3.fromRGB(15, 15, 15))
			add(Vector3.new(1.4, 0.15, 0.1), Vector3.new(0, 3.75, -0.75), Color3.fromRGB(240, 200, 60), "Neon")
			add(Vector3.new(2.6, 1.4, 0.4), Vector3.new(0, 2.7, -0.6), Color3.fromRGB(245, 245, 240))
			add(Vector3.new(0.3, 1.2, 0.06), Vector3.new(0, 3.3, -0.53), Color3.fromRGB(160, 30, 40))
		end,
	},
	-- ไอ้ตี๋ (S4): tank top, red headband, thin and tall.
	aiTee = {
		shirt = Color3.fromRGB(240, 240, 240),
		pants = Color3.fromRGB(90, 80, 70),
		arms = SKIN,
		width = 1.6,
		height = 2.5,
		extras = function(add)
			add(Vector3.new(1.3, 0.3, 1.3), Vector3.new(0, 5.8, 0), HAIR)
			add(Vector3.new(1.32, 0.25, 1.32), Vector3.new(0, 5.55, 0), Color3.fromRGB(210, 30, 40))
			add(Vector3.new(0.3, 0.6, 0.1), Vector3.new(0.3, 5.3, 0.7), Color3.fromRGB(210, 30, 40))
		end,
	},
	-- นายช่างใหญ่ (S4, the factory owner): yellow hard hat, orange safety vest.
	foreman = {
		shirt = Color3.fromRGB(70, 110, 150),
		pants = Color3.fromRGB(45, 55, 75),
		skin = SKIN_DARK,
		extras = function(add)
			add(Vector3.new(1.4, 0.45, 1.4), Vector3.new(0, 5.35, 0), Color3.fromRGB(250, 205, 40))
			add(Vector3.new(1.7, 0.12, 1.7), Vector3.new(0, 5.15, 0), Color3.fromRGB(250, 205, 40))
			add(Vector3.new(2.06, 1.6, 1.06), Vector3.new(0, 3.2, 0), Color3.fromRGB(245, 120, 30))
			add(Vector3.new(2.1, 0.2, 1.1), Vector3.new(0, 3.3, 0), Color3.fromRGB(230, 230, 220), "Neon")
		end,
	},
}

local function newPart(model: Model, size: Vector3, color: Color3, kind: string?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	if kind == "Glass" then
		p.Material = Enum.Material.Glass
		p.Transparency = 0.35
	elseif kind == "Neon" then
		p.Material = Enum.Material.Neon
	elseif kind == "Ball" then
		p.Shape = Enum.PartType.Ball
	end
	p.Parent = model
	return p
end

-- Builds a character by id (villager ids, "siaNong", "aiTee"); unknown ids get plain clothes.
function Characters.build(id: string): Character
	local outfit = OUTFITS[id] or { shirt = Color3.fromRGB(120, 120, 130), pants = Color3.fromRGB(60, 60, 70) }
	local model = Instance.new("Model")
	model.Name = "Character_" .. id
	local width = outfit.width or 2
	local legs = outfit.height or 2
	local skin = outfit.skin or SKIN
	-- Model space: feet at y = 0, body center at HIP (legs shorter or longer shift the top).
	local lift = legs - 2
	local parts = {}
	local body = newPart(model, Vector3.new(width, 2, 1), outfit.shirt)
	body.Name = "Body"
	model.PrimaryPart = body
	local bodyAt = CFrame.new(0, Characters.HIP + lift, 0)
	local function add(size: Vector3, at: Vector3, color: Color3, kind: string?, swing: number?): BasePart
		local p = newPart(model, size, color, kind)
		table.insert(
			parts,
			{ part = p, offset = bodyAt:Inverse() * CFrame.new(at + Vector3.new(0, lift, 0)), swing = swing or 0 }
		)
		return p
	end
	-- Legs hang from the hips, arms from the shoulders: their offsets are at the joint, and the
	-- part sits half its length below it (see Characters.place).
	local half = width / 2
	for _, side in { -1, 1 } do
		local leg = newPart(model, Vector3.new(0.8, legs, 0.9), outfit.pants)
		table.insert(
			parts,
			{
				part = leg,
				offset = CFrame.new(side * 0.5 * width / 2, -1, 0),
				swing = side,
				drop = legs / 2,
				limb = "leg",
				side = side,
			} :: any
		)
		local arm = newPart(model, Vector3.new(0.6, 1.8, 0.8), outfit.arms or outfit.shirt)
		table.insert(
			parts,
			{
				part = arm,
				offset = CFrame.new(side * (half + 0.3), 0.9, 0),
				swing = -side,
				drop = 0.8,
				limb = "arm",
				side = side,
			} :: any
		)
		local hand = newPart(model, Vector3.new(0.5, 0.3, 0.6), skin)
		table.insert(
			parts,
			{
				part = hand,
				offset = CFrame.new(side * (half + 0.3), 0.9, 0),
				swing = -side,
				drop = 1.75,
				limb = "arm",
				side = side,
			} :: any
		)
	end
	local head = add(Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 4.6, 0), skin)
	head.Name = "Head"
	add(Vector3.new(0.15, 0.15, 0.05), Vector3.new(-0.25, 4.7, -0.61), Color3.fromRGB(25, 25, 25))
	add(Vector3.new(0.15, 0.15, 0.05), Vector3.new(0.25, 4.7, -0.61), Color3.fromRGB(25, 25, 25))
	if outfit.extras then
		outfit.extras(add)
	end
	local character: Character = { id = id, model = model, body = body, head = head, parts = parts }
	Characters.place(character, CFrame.new(0, Characters.HIP + lift, 0), 0)
	return character
end

-- Puts the body at `cframe` (its center; facing = LookVector) and swings the limbs by `phase`
-- radians (0 = standing still). Parts with swing 1 in `extras` (a ladle, a stick) move with the
-- right arm.
function Characters.place(character: Character, cframe: CFrame, phase: number)
	character.body.CFrame = cframe
	local angle = math.sin(phase) * 0.6
	for _, entry in character.parts do
		local e = entry :: any
		if e.drop then
			e.part.CFrame = cframe * e.offset * CFrame.Angles(angle * e.swing, 0, 0) * CFrame.new(0, -e.drop, 0)
		elseif e.swing ~= 0 then
			-- A held thing: swings with the right arm around its shoulder.
			local shoulder = CFrame.new(1.3, 0.9, 0)
			e.part.CFrame = cframe * shoulder * CFrame.Angles(-angle, 0, 0) * shoulder:Inverse() * e.offset
		else
			e.part.CFrame = cframe * e.offset
		end
	end
end

-- Puts the body at `cframe` with each limb raised by its own angle (radians; + = forward/up).
-- Held things (extras with swing) follow the right arm.
function Characters.set(character: Character, cframe: CFrame, armL: number, armR: number, legL: number, legR: number)
	character.body.CFrame = cframe
	for _, entry in character.parts do
		local e = entry :: any
		if e.limb then
			local angle = if e.limb == "arm"
				then (if e.side < 0 then armL else armR)
				else (if e.side < 0 then legL else legR)
			e.part.CFrame = cframe * e.offset * CFrame.Angles(angle, 0, 0) * CFrame.new(0, -e.drop, 0)
		elseif e.swing ~= 0 then
			local shoulder = CFrame.new(1.3, 0.9, 0)
			e.part.CFrame = cframe * shoulder * CFrame.Angles(armR, 0, 0) * shoulder:Inverse() * e.offset
		else
			e.part.CFrame = cframe * e.offset
		end
	end
end

-- Story poses (S4), animated by `t` seconds: "idle", "point", "laugh", "shock", "dig", "run",
-- "walk". The body stands at `cframe` (laughing bobs it).
function Characters.pose(character: Character, cframe: CFrame, pose: string, t: number)
	if pose == "point" then
		Characters.set(character, cframe, 0, 1.55, 0, 0)
	elseif pose == "shock" then
		local shiver = math.sin(t * 30) * 0.05
		Characters.set(character, cframe, 2.7 + shiver, 2.7 - shiver, 0, 0)
	elseif pose == "laugh" then
		local bob = math.abs(math.sin(t * 9)) * 0.25
		Characters.set(character, cframe * CFrame.new(0, bob, 0) * CFrame.Angles(-0.15, 0, 0), 0.4, 0.4, 0, 0)
	elseif pose == "dig" then
		local swing = 0.4 + (math.sin(t * 9) + 1) * 0.5
		Characters.set(character, cframe * CFrame.Angles(-0.35, 0, 0), swing, swing, 0, 0)
	elseif pose == "run" then
		local a = math.sin(t * 16) * 1.1
		Characters.set(character, cframe * CFrame.Angles(-0.2, 0, 0), a, -a, -a, a)
	elseif pose == "walk" then
		local a = math.sin(t * 9) * 0.6
		Characters.set(character, cframe, a, -a, -a, a)
	else
		Characters.set(character, cframe, 0, 0, 0, 0)
	end
end

-- Body height above the feet for this character (taller legs sit higher).
function Characters.hip(character: Character): number
	local outfit = OUTFITS[character.id]
	return Characters.HIP + ((outfit and outfit.height) or 2) - 2
end

return Characters
