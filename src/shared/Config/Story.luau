--!strict
-- The story (R3 S4): six chapters from the half map to เถ้าแก่เฮง's treasure, and the cutscenes
-- they play. Pure data (no Roblox APIs, no requires). Lines are word for word from
-- docs/plan/r3-claude-code-prompt.md section 6.3; "{player}" becomes the player's name.
-- Rules: docs/GAME_DESIGN.md "รอบ 3" S4.
--
-- Positions: a marker name (a StoryMarker part in the map, or PlotSign / PlotGate on the player's
-- plot) plus an offset { x, y, z } in the marker's own space (-z = the way the marker faces).

export type StepKind =
	"scene"
	| "talk"
	| "dig"
	| "deliver"
	| "find"
	| "chase"
	| "storyPile"
	| "deliverByVehicle"
	| "empire"
	| "workers"
	| "workerItems"

export type Step = {
	kind: StepKind,
	text: string, -- shown in the tracker and the story tab
	scene: string?, -- scene
	villager: string?, -- talk, deliver
	item: string?, -- deliver, find (one item), deliverByVehicle
	minRarity: string?, -- find: any item of this rarity or better
	count: number?, -- dig, deliver, storyPile, deliverByVehicle, empire, workers, workerItems
	night: boolean?, -- find: only finds at night count; talk: say so in the day
	dayText: string?, -- shown instead of `text` in the day (night-only steps)
	pityDigs: number?, -- find: night digs in `pityZone` after which the item is guaranteed
	pityZone: string?,
	marker: string?, -- storyPile: where the secret pile is
	pileType: string?, -- storyPile: whose loot table each dig rolls
	finalNote: string?, -- storyPile: said on the last dig
	buyer: string?, -- deliverByVehicle: the shop
}

export type Start = { kind: "tutorial" } | { kind: "zone", zone: string } | { kind: "empire", level: number }

export type Reward = { cash: number, title: string?, paint: string?, treasure: boolean? }

export type Chapter = {
	id: number,
	title: string,
	villager: string, -- gets the gold "!" while the chapter's first scene waits
	start: Start,
	startText: string, -- "starts when ..." in the story tab
	steps: { Step },
	reward: Reward,
}

export type Shot = { at: string, offset: { number }?, look: string?, lookOffset: { number }? }

-- One cutscene command (see CutsceneController): exactly one of cam / actor / say / wait / fx /
-- sound per entry.
export type Command = {
	cam: { from: Shot?, to: Shot, seconds: number }?,
	actor: string?,
	spawn: string?, -- marker
	moveTo: string?, -- marker
	offset: { number }?,
	face: string?, -- marker to look at
	faceOffset: { number }?,
	seconds: number?, -- moveTo
	async: boolean?, -- moveTo: don't wait for it
	pose: string?, -- "idle" | "point" | "laugh" | "shock" | "dig" | "run"
	remove: boolean?,
	say: string?, -- speaker id
	text: string?,
	wait: number?,
	fx: string?, -- "shake" | "goldFlash" | "dust"
	at: string?, -- fx marker
	sound: string?, -- Sounds track
}

export type Scene = { title: string, anchor: string, commands: { Command } }

local Story = {}

Story.MAX_SCENE_SECONDS = 90 -- a scene that runs longer ends itself
Story.CHASE_SECONDS = 45
Story.CHASE_SPEED_FACTOR = 0.9 -- ไอ้ตี๋ runs this much of the player's walk speed
Story.CHASE_HEAD_START = 30 -- studs ahead of the stall when the chase starts
Story.CHASE_ROUTE = { "S2_Stall", "S2_RunEnd", "S2_Turn", "S2_Back", "S2_Front" } -- a loop
Story.CHASE_RETRY_RANGE = 20 -- studs from S2_Stall to start again
Story.STORY_PILE_RANGE = 14 -- studs from the secret pile's marker
Story.FINAL_CHAPTER = 7 -- Story.Chapter after the last one

-- Speakers: who says a line (name shown in the box; the face comes from the actor builder).
Story.speakers = {
	player = "{player}",
	siaNong = "เสี่ยหน่อง",
	aiTee = "ไอ้ตี๋",
	foreman = "นายช่างใหญ่",
	heng = "เถ้าแก่เฮง",
	taPiak = "ตาเปี๊ยก",
	jeMuay = "เจ๊หมวย",
	uncleLek = "ลุงเหล็ก",
} :: { [string]: string }

-- Markers on the player's plot, in the plot's space (front = -z, toward the lane).
Story.PLOT_MARKERS = {
	PlotSign = { 10, 0, -24 },
	PlotGate = { 0, 0, -30 },
} :: { [string]: { number } }

-- The book page of story items (shown once the story is over; never sold, never in the bag).
Story.treasure = {
	id = "hengTreasureChest",
	name = "หีบสมบัติเถ้าแก่เฮง",
	icon = "🧰",
	rarity = "Legendary",
}

Story.chapters = {
	{
		id = 1,
		title = "แผนที่ครึ่งแผ่น",
		villager = "taPiak",
		start = { kind = "tutorial" },
		startText = "เริ่มเมื่อเล่นบทสอนจบ",
		steps = {
			{ kind = "scene", scene = "s1_open", text = "ไปคุยกับตาเปี๊ยก" },
			{ kind = "dig", count = 30, text = "คุ้ยขยะ 30 ครั้ง" },
			{
				kind = "find",
				minRarity = "Rare",
				text = "หาของหายากขึ้นไป 1 ชิ้น",
			},
			{ kind = "talk", villager = "taPiak", text = "เอาไปให้ตาเปี๊ยกดู" },
			{ kind = "scene", scene = "s1_end", text = "ฟังตาเปี๊ยกเล่า" },
		},
		reward = { cash = 1000, title = "titleStory1" },
	},
	{
		id = 2,
		title = "เบาะแสใต้ไฟนีออน",
		villager = "jeMuay",
		start = { kind = "zone", zone = "nightMarket" },
		startText = "เริ่มเมื่อปลดล็อกตลาดกลางคืน",
		steps = {
			{
				kind = "talk",
				villager = "jeMuay",
				night = true,
				text = "ไปหาเจ๊หมวยที่ตลาดกลางคืน",
				dayText = "รอกลางคืนแล้วไปหาเจ๊หมวยที่ตลาด",
			},
			{ kind = "scene", scene = "s2_meet", text = "ฟังเจ๊หมวย" },
			{
				kind = "find",
				item = "neonSign",
				night = true,
				pityDigs = 25,
				pityZone = "nightMarket",
				text = "คุ้ยหาป้ายไฟนีออนเก่าตอนกลางคืน",
			},
			{
				kind = "deliver",
				villager = "jeMuay",
				item = "neonSign",
				count = 1,
				text = "เอาป้ายไฟนีออนไปให้เจ๊หมวย",
			},
			{ kind = "scene", scene = "s2_found", text = "ดูเจ๊หมวยแกะป้าย" },
			{
				kind = "chase",
				text = 'ไล่ไอ้ตี๋ให้ทัน แล้วกดค้าง "ทวงคืน"',
			},
			{ kind = "scene", scene = "s2_end", text = "ได้ชิ้นที่สองคืนมา" },
		},
		reward = { cash = 15000, title = "titleStory2" },
	},
	{
		id = 3,
		title = "หีบใต้ต้นจามจุรี",
		villager = "taPiak",
		start = { kind = "zone", zone = "temple" },
		startText = "เริ่มเมื่อปลดล็อกย่านวัด",
		steps = {
			{ kind = "talk", villager = "taPiak", text = "ไปคุยกับตาเปี๊ยก" },
			{ kind = "scene", scene = "s3_tree", text = "ฟังตาเปี๊ยก" },
			{
				kind = "storyPile",
				marker = "S3_Tree",
				pileType = "templeDistrict",
				count = 5,
				finalNote = "📜 เจอชิ้นแผนที่ชิ้นสุดท้ายแล้ว!",
				text = "คุ้ยโคนต้นจามจุรีในย่านวัด",
			},
			{
				kind = "deliver",
				villager = "taPiak",
				item = "brassLamp",
				count = 1,
				text = "ตาเปี๊ยกขอตะเกียงทองเหลืองไว้ส่องแผนที่",
			},
			{ kind = "scene", scene = "s3_end", text = "ต่อแผนที่ให้ครบ" },
		},
		reward = { cash = 100000, paint = "treasureMapPaint" },
	},
	{
		id = 4,
		title = "ลานแรกของเรา",
		villager = "uncleLek",
		start = { kind = "empire", level = 1 },
		startText = "เริ่มเมื่อมีลานรับซื้อ (อาณาจักรระดับ 1)",
		steps = {
			{ kind = "scene", scene = "s4_offer", text = "มีคนมาหาที่ลาน" },
			{ kind = "workers", count = 3, text = "จ้างลูกน้องให้ครบ 3 คน" },
			{
				kind = "workerItems",
				count = 200,
				text = "ให้ลูกน้องเก็บของ 200 ชิ้น",
			},
			{ kind = "talk", villager = "uncleLek", text = "ไปคุยกับลุงเหล็ก" },
			{ kind = "scene", scene = "s4_end", text = "ฟังลุงเหล็ก" },
		},
		reward = { cash = 500000, title = "titleStory4" },
	},
	{
		id = 5,
		title = "สงครามราคา",
		villager = "uncleLek",
		start = { kind = "empire", level = 3 },
		startText = "เริ่มเมื่ออาณาจักรระดับ 3",
		steps = {
			{
				kind = "scene",
				scene = "s5_war",
				text = "เสี่ยหน่องยึดโรงงานปลายทาง",
			},
			{
				kind = "deliverByVehicle",
				item = "copperCoil",
				count = 10,
				buyer = "factoryBuyer",
				text = "ขายม้วนทองแดง 10 ม้วนที่โรงงานปลายทางภายในวันนี้",
			},
			{ kind = "scene", scene = "s5_end", text = "นายช่างใหญ่ตัดสิน" },
		},
		reward = { cash = 2000000, title = "titleStory5" },
	},
	{
		id = 6,
		title = "สมบัติเถ้าแก่เฮง",
		villager = "taPiak",
		start = { kind = "empire", level = 5 },
		startText = "เริ่มเมื่อสร้างตึกเจ้าสัว",
		steps = {
			{ kind = "scene", scene = "s6_buy", text = "ไปที่ดินโรงงานเก่า" },
			{
				kind = "storyPile",
				marker = "S6_Dig",
				pileType = "household",
				count = 10,
				finalNote = "🧰 เจอหีบแล้ว!",
				text = "ขุดที่ดินโรงงานเก่า",
			},
			{ kind = "scene", scene = "s6_treasure", text = "เปิดหีบ" },
		},
		reward = { cash = 0, title = "titleStory6", paint = "ancientGoldPaint", treasure = true },
	},
} :: { Chapter }

local function cam(at: string, offset: { number }, look: string?, lookOffset: { number }?, seconds: number?): Command
	return {
		cam = {
			to = { at = at, offset = offset, look = look or at, lookOffset = lookOffset or { 0, 3, 0 } },
			seconds = seconds or 0,
		},
	}
end

Story.scenes = {
	s1_open = {
		title = "บท 1: แผนที่ครึ่งแผ่น",
		anchor = "S1_Pile",
		commands = {
			{ actor = "player", spawn = "S1_Pile", offset = { -5, 0, 0 }, face = "S1_Pile" },
			cam("S1_Pile", { -16, 7, 14 }, "S1_Pile", { -4, 2, 0 }),
			cam("S1_Pile", { -11, 5, 9 }, "S1_Pile", { -3, 2, 0 }, 2.5),
			{ actor = "player", pose = "dig" },
			{ fx = "dust", at = "S1_Pile" },
			{ sound = "dig" },
			{ wait = 1.2 },
			{ actor = "paper", spawn = "S1_Pile", offset = { -1, 1, 0 } },
			{ actor = "paper", moveTo = "S1_Pile", offset = { -4, 4, 0 }, seconds = 0.8 },
			{ actor = "player", pose = "idle" },
			{
				say = "player",
				text = "เอ๊ะ... กระดาษอะไรเนี่ย เหมือนแผนที่เลย",
			},
			{
				actor = "siaCar",
				spawn = "S1_CarStop",
				offset = { 90, 0, 0 },
				face = "S1_CarStop",
				faceOffset = { -200, 0, 0 },
			},
			cam("S1_CarStop", { -10, 9, -30 }, "S1_CarStop", { 20, 2, 0 }),
			{ actor = "siaCar", moveTo = "S1_CarStop", seconds = 3 },
			{ sound = "hornMarket" },
			{ actor = "siaNong", spawn = "S1_CarStop", offset = { -2, 0, -6 }, face = "S1_Pile" },
			{ actor = "aiTee", spawn = "S1_CarStop", offset = { 3, 0, -6 }, face = "S1_Pile" },
			cam("S1_Pile", { -14, 7, 22 }, "S1_Pile", { -2, 3, 10 }),
			{ actor = "siaNong", moveTo = "S1_Pile", offset = { -3, 0, 9 }, seconds = 3, async = true },
			{ actor = "aiTee", moveTo = "S1_Pile", offset = { 1, 0, 10 }, seconds = 3 },
			{ actor = "siaNong", face = "S1_Pile", faceOffset = { -5, 0, 0 } },
			{ actor = "aiTee", face = "S1_Pile", faceOffset = { -5, 0, 0 } },
			{ actor = "player", face = "S1_Pile", faceOffset = { -3, 0, 9 } },
			{ actor = "siaNong", pose = "laugh" },
			{
				say = "siaNong",
				text = "ฮ่าๆ ซาเล้งคุ้ยขยะ ได้อะไรมาล่ะ ขยะก็คือขยะ",
			},
			{ actor = "siaNong", pose = "idle" },
			{ actor = "aiTee", pose = "point" },
			{ say = "aiTee", text = "เสี่ย! นั่นมันแผนที่นี่ครับ!" },
			{ actor = "aiTee", pose = "run" },
			{ actor = "aiTee", moveTo = "S1_Pile", offset = { -4, 0, 2 }, seconds = 0.6 },
			{ fx = "shake" },
			{ sound = "stolen" },
			{ actor = "paper", remove = true },
			{ actor = "aiTee", pose = "idle" },
			{ actor = "aiTee", moveTo = "S1_Pile", offset = { 1, 0, 9 }, seconds = 0.6 },
			{ actor = "player", pose = "shock" },
			{ actor = "siaNong", pose = "laugh" },
			{
				say = "siaNong",
				text = "ครึ่งนี้ฉันเก็บไว้ละกัน ส่วนแก... ไปเก็บขวดต่อเถอะ",
			},
			{ actor = "player", pose = "idle" },
			{ actor = "siaNong", pose = "idle" },
			{ actor = "siaNong", moveTo = "S1_CarStop", offset = { -2, 0, -6 }, seconds = 2.5, async = true },
			{ actor = "aiTee", moveTo = "S1_CarStop", offset = { 3, 0, -6 }, seconds = 2.5 },
			{ actor = "siaNong", remove = true },
			{ actor = "aiTee", remove = true },
			{ actor = "siaCar", moveTo = "S1_CarStop", offset = { -120, 0, 0 }, seconds = 3, async = true },
			{ wait = 1.5 },
			{ actor = "siaCar", remove = true },
			{ actor = "taPiak", spawn = "S1_TaPiak", offset = { -16, 0, 10 }, face = "S1_TaPiak" },
			cam("S1_TaPiak", { 4, 6, 18 }, "S1_TaPiak", { -2, 3, 0 }),
			{ actor = "taPiak", moveTo = "S1_TaPiak", seconds = 3 },
			{ actor = "player", face = "S1_TaPiak" },
			{ actor = "taPiak", face = "S1_Pile", faceOffset = { -5, 0, 0 } },
			{
				say = "taPiak",
				text = "ลายมือนี้... ของเถ้าแก่เฮง! เศรษฐีที่หายสาบสูญไปเมื่อห้าสิบปีก่อน",
			},
			{
				say = "taPiak",
				text = "ไอ้หนู ถ้าอยากรู้เรื่องนี้ ไปหาของดีๆ มาให้ตาดูก่อน ตาจะเล่าให้ฟัง",
			},
		},
	},
	s1_end = {
		title = "บท 1: ตาเปี๊ยกเล่า",
		anchor = "S1_TaPiak",
		commands = {
			{ actor = "taPiak", spawn = "S1_TaPiak", face = "S1_TaPiak", faceOffset = { -5, 0, 0 } },
			{ actor = "player", spawn = "S1_TaPiak", offset = { -5, 0, 0 }, face = "S1_TaPiak" },
			cam("S1_TaPiak", { -2, 5, 13 }, "S1_TaPiak", { -2.5, 3, 0 }),
			{
				say = "taPiak",
				text = "ตาดูออกแล้ว ครึ่งที่หนูได้บอกว่า แผนที่ถูกแบ่งซ่อนไว้สามที่",
			},
			{
				say = "taPiak",
				text = "ที่แรกอยู่ในตลาดกลางคืน ใต้แสงไฟที่ไม่เคยดับ",
			},
			{ actor = "player", pose = "point" },
			{
				say = "player",
				text = "งั้นต้องไปตลาดกลางคืนให้ได้!",
			},
		},
	},
	s2_meet = {
		title = "บท 2: เจ๊หมวย",
		anchor = "S2_Stall",
		commands = {
			{ actor = "jeMuay", spawn = "S2_Stall", face = "S2_Stall", faceOffset = { 0, 0, 6 } },
			{ actor = "player", spawn = "S2_Stall", offset = { 0, 0, 6 }, face = "S2_Stall" },
			cam("S2_Stall", { 9, 5, 4 }, "S2_Stall", { 0, 3, 3 }),
			{
				say = "jeMuay",
				text = "แผนที่เหรอ? ป้ายไฟนีออนเก่าๆ ในตลาดนี้ เจ๊เห็นคนเอามาทิ้งเยอะแยะ",
			},
			{
				say = "jeMuay",
				text = "ถ้าหาป้ายไฟนีออนมาได้ เจ๊จะช่วยแกะดูให้",
			},
		},
	},
	s2_found = {
		title = "บท 2: ชิ้นที่สอง",
		anchor = "S2_Stall",
		commands = {
			{ actor = "jeMuay", spawn = "S2_Stall", face = "S2_Stall", faceOffset = { 0, 0, 6 } },
			{ actor = "player", spawn = "S2_Stall", offset = { 0, 0, 6 }, face = "S2_Stall" },
			{ actor = "neonSign", spawn = "S2_Stall", offset = { 0, 2.5, 2 } },
			cam("S2_Stall", { 9, 5, 4 }, "S2_Stall", { 0, 3, 3 }),
			{ actor = "jeMuay", pose = "dig" },
			{ wait = 1.2 },
			{ actor = "jeMuay", pose = "idle" },
			{ actor = "scroll", spawn = "S2_Stall", offset = { 0, 2.5, 2 } },
			{ actor = "scroll", moveTo = "S2_Stall", offset = { 0, 0.3, 2.5 }, seconds = 0.5 },
			{ fx = "goldFlash" },
			{ sound = "Epic" },
			{ actor = "jeMuay", pose = "point" },
			{ say = "jeMuay", text = "นี่ไง! ชิ้นที่สอง!" },
			{ actor = "aiTee", spawn = "S2_Stall", offset = { -14, 0, 3 }, face = "S2_Stall" },
			{ actor = "aiTee", pose = "run" },
			{ actor = "aiTee", moveTo = "S2_Stall", offset = { -1, 0, 3 }, seconds = 0.8 },
			{ actor = "scroll", remove = true },
			{ actor = "jeMuay", pose = "shock" },
			{ actor = "aiTee", pose = "laugh" },
			{ say = "aiTee", text = "ขอบใจนะ! เสี่ยต้องชมฉันแน่!" },
			{ actor = "aiTee", pose = "run" },
			{ actor = "aiTee", moveTo = "S2_RunEnd", seconds = 3, async = true },
			cam("S2_Stall", { -4, 6, 12 }, "S2_RunEnd", { 0, 3, 0 }, 1.5),
			{ actor = "player", pose = "point" },
			{ say = "player", text = "เฮ้ย! เอาคืนมา!" },
		},
	},
	s2_end = {
		title = "บท 2: ทวงคืน",
		anchor = "S2_RunEnd",
		commands = {
			{ actor = "aiTee", spawn = "S2_RunEnd", face = "S2_RunEnd", faceOffset = { -5, 0, 0 } },
			{ actor = "player", spawn = "S2_RunEnd", offset = { -5, 0, 0 }, face = "S2_RunEnd" },
			cam("S2_RunEnd", { -2, 5, 12 }, "S2_RunEnd", { -2.5, 3, 0 }),
			{ actor = "aiTee", pose = "shock" },
			{ say = "aiTee", text = "โอ๊ย! ก็ได้ๆ เอาไปเลย!" },
			{ actor = "aiTee", pose = "run" },
			{ actor = "aiTee", moveTo = "S2_RunEnd", offset = { 30, 0, 0 }, seconds = 2, async = true },
			{ actor = "player", pose = "point" },
			{
				say = "player",
				text = "ชิ้นที่สองได้แล้ว เหลือชิ้นสุดท้าย",
			},
			{ actor = "aiTee", remove = true },
			{ actor = "player", pose = "idle" },
			cam("S2_RunEnd", { -12, 14, 14 }, "S2_RunEnd", { -5, 8, -10 }, 2),
			{
				say = "taPiak",
				text = "ชิ้นสุดท้าย... อยู่ใต้ต้นไม้ที่แก่ที่สุดในย่านวัด",
			},
		},
	},
	s3_tree = {
		title = "บท 3: ต้นจามจุรี",
		anchor = "S3_Tree",
		commands = {
			{ actor = "taPiak", spawn = "S3_Tree", offset = { 4, 0, -2 }, face = "S3_Tree" },
			{ actor = "player", spawn = "S3_Tree", offset = { -3, 0, -3 }, face = "S3_Tree" },
			cam("S3_Tree", { 2, 8, -20 }, "S3_Tree", { 0, 10, 8 }),
			cam("S3_Tree", { 0, 5, -12 }, "S3_Tree", { 0, 3, 0 }, 2.5),
			{ actor = "taPiak", pose = "point" },
			{
				say = "taPiak",
				text = "ต้นจามจุรีต้นนี้อายุร้อยกว่าปีแล้ว ลองคุ้ยดูตรงโคนต้น",
			},
		},
	},
	s3_end = {
		title = "บท 3: แผนที่ครบ",
		anchor = "S3_Tree",
		commands = {
			{
				actor = "taPiak",
				spawn = "S3_Tree",
				offset = { 2, 0, -4 },
				face = "S3_Tree",
				faceOffset = { -2, 0, -4 },
			},
			{
				actor = "player",
				spawn = "S3_Tree",
				offset = { -3, 0, -4 },
				face = "S3_Tree",
				faceOffset = { 2, 0, -4 },
			},
			{ actor = "lamp", spawn = "S3_Tree", offset = { -0.5, 0, -4 } },
			{ actor = "mapPiece", spawn = "S3_Tree", offset = { -0.5, 1.4, -4 } },
			cam("S3_Tree", { 0, 6, -13 }, "S3_Tree", { -0.5, 1.5, -4 }),
			{ wait = 0.8 },
			{ fx = "goldFlash" },
			{ sound = "Legendary" },
			{
				say = "taPiak",
				text = "ครบแล้ว... สมบัติของเถ้าแก่เฮงอยู่ใต้ที่ดินโรงงานเก่า",
			},
			{ actor = "player", pose = "shock" },
			{
				say = "player",
				text = "โรงงานเก่า? นั่นมันที่ของเสี่ยหน่องนี่!",
			},
			{ actor = "player", pose = "idle" },
			{ actor = "siaCar", spawn = "S3_CarStop", offset = { 70, 0, 0 }, face = "S3_CarStop" },
			cam("S3_Tree", { -16, 7, -26 }, "S3_CarStop", { 0, 2, 0 }),
			{ actor = "siaCar", moveTo = "S3_CarStop", seconds = 2.5 },
			{ sound = "hornMarket" },
			{ actor = "siaNong", spawn = "S3_CarStop", offset = { 0, 0, 5 }, face = "S3_Tree" },
			{ actor = "siaNong", moveTo = "S3_Tree", offset = { -6, 0, -14 }, seconds = 3 },
			{ actor = "siaNong", face = "S3_Tree", faceOffset = { -3, 0, -4 } },
			cam("S3_Tree", { -14, 6, -22 }, "S3_Tree", { -5, 3, -8 }),
			{ actor = "siaNong", pose = "point" },
			{
				say = "siaNong",
				text = "ใช่! และฉันไม่มีวันขายให้ซาเล้งอย่างแกหรอก!",
			},
			{ actor = "siaNong", pose = "laugh" },
			{
				say = "siaNong",
				text = "อยากได้ก็รวยให้ได้เท่าฉันก่อนสิ ฮ่าๆๆ",
			},
		},
	},
	s4_offer = {
		title = "บท 4: ข้อเสนอ",
		anchor = "PlotSign",
		commands = {
			{ actor = "player", spawn = "PlotSign", offset = { 0, 0, 4 }, face = "PlotGate" },
			{ actor = "siaNong", spawn = "PlotGate", offset = { 0, 0, -10 }, face = "PlotSign" },
			cam("PlotSign", { 10, 7, 8 }, "PlotGate", { 0, 3, 0 }),
			{ actor = "siaNong", moveTo = "PlotSign", offset = { -6, 0, -2 }, seconds = 3.5 },
			{ actor = "siaNong", face = "PlotSign", faceOffset = { 0, 0, 4 } },
			cam("PlotSign", { -12, 5, 4 }, "PlotSign", { -3, 3, 1 }, 1.5),
			{
				say = "siaNong",
				text = "หึ มีลานเป็นของตัวเองแล้วเหรอ ไม่เลวนี่",
			},
			{ actor = "siaNong", pose = "point" },
			{
				say = "siaNong",
				text = "ฉันให้ล้านนึง แลกกับแผนที่นั่น จบๆ กันไป",
			},
			{ actor = "siaNong", pose = "idle" },
			{
				say = "player",
				text = "ไม่ขายครับเสี่ย ผมจะได้สมบัตินั่นด้วยมือตัวเอง",
			},
			{ actor = "siaNong", pose = "shock" },
			{ say = "siaNong", text = "ปากดีนัก! คอยดูก็แล้วกัน" },
			{ actor = "siaNong", pose = "idle" },
			{ actor = "siaNong", moveTo = "PlotGate", offset = { 0, 0, -12 }, seconds = 3 },
			{ actor = "siaNong", remove = true },
		},
	},
	s4_end = {
		title = "บท 4: ทีมแข็งแรง",
		anchor = "PlotSign",
		commands = {
			{
				actor = "uncleLek",
				spawn = "PlotSign",
				offset = { -5, 0, 2 },
				face = "PlotSign",
				faceOffset = { 0, 0, 4 },
			},
			{
				actor = "player",
				spawn = "PlotSign",
				offset = { 0, 0, 4 },
				face = "PlotSign",
				faceOffset = { -5, 0, 2 },
			},
			cam("PlotSign", { -4, 5, -8 }, "PlotSign", { -2.5, 3, 3 }),
			{ actor = "uncleLek", pose = "laugh" },
			{
				say = "uncleLek",
				text = "ทีมเอ็งแข็งแรงดีนี่ เสี่ยหน่องเริ่มร้อนตัวแล้วล่ะ",
			},
		},
	},
	s5_war = {
		title = "บท 5: สงครามราคา",
		anchor = "S5_Factory",
		commands = {
			{
				actor = "siaNong",
				spawn = "S5_Factory",
				offset = { 0, 0, -4 },
				face = "S5_Factory",
				faceOffset = { 0, 0, 10 },
			},
			{ actor = "player", spawn = "S5_Factory", offset = { -3, 0, 8 }, face = "S5_Factory" },
			{ actor = "uncleLek", spawn = "S5_Factory", offset = { 3, 0, 9 }, face = "S5_Factory" },
			cam("S5_Factory", { 0, 9, 24 }, "S5_Factory", { 0, 4, -4 }),
			cam("S5_Factory", { 0, 5, 9 }, "S5_Factory", { 0, 3.5, -4 }, 2),
			{ actor = "siaNong", pose = "point" },
			{
				say = "siaNong",
				text = "ต่อไปนี้โรงงานปลายทางจะรับของจากฉันเจ้าเดียว!",
			},
			{ actor = "siaNong", pose = "laugh" },
			{ actor = "uncleLek", face = "S5_Factory", faceOffset = { -3, 0, 8 } },
			cam("S5_Factory", { 6, 5, 16 }, "S5_Factory", { 0, 3, 8 }, 1),
			{
				say = "uncleLek",
				text = "ถ้าเอ็งส่งม้วนทองแดง 10 ม้วนให้ทันภายในวันเดียว เจ้าของโรงงานบอกว่าจะเลือกเอ็ง",
			},
		},
	},
	s5_end = {
		title = "บท 5: นายช่างใหญ่ตัดสิน",
		anchor = "S5_Factory",
		commands = {
			{
				actor = "foreman",
				spawn = "S5_Factory",
				offset = { 0, 0, -3 },
				face = "S5_Factory",
				faceOffset = { 0, 0, 10 },
			},
			{ actor = "player", spawn = "S5_Factory", offset = { -3, 0, 6 }, face = "S5_Factory" },
			{ actor = "siaNong", spawn = "S5_Factory", offset = { 5, 0, 5 }, face = "S5_Factory" },
			cam("S5_Factory", { -6, 5, 14 }, "S5_Factory", { 0, 3, 0 }),
			{ actor = "foreman", pose = "point" },
			{ say = "foreman", text = "ของดี ส่งตรงเวลา ผมเลือกคุณ" },
			{ actor = "foreman", pose = "idle" },
			{ actor = "siaNong", pose = "shock" },
			cam("S5_Factory", { 9, 5, 10 }, "S5_Factory", { 5, 3, 5 }, 0.6),
			{ fx = "shake" },
			{
				say = "siaNong",
				text = "ไม่จริง! ฉันแพ้ซาเล้งเนี่ยนะ!",
			},
		},
	},
	s6_buy = {
		title = "บท 6: ที่ดินโรงงานเก่า",
		anchor = "S6_Dig",
		commands = {
			{ actor = "siaNong", spawn = "S6_Dig", offset = { 2, 0, -3 }, face = "S6_Dig", faceOffset = { -2, 0, 4 } },
			{ actor = "player", spawn = "S6_Dig", offset = { -2, 0, 4 }, face = "S6_Dig", faceOffset = { 2, 0, -3 } },
			cam("S6_Dig", { -10, 6, 12 }, "S6_Dig", { 0, 3, 0 }),
			{
				say = "siaNong",
				text = "บริษัทฉันเจ๊งแล้ว... แกชนะ ที่ดินนี้เป็นของแก",
			},
			{
				say = "player",
				text = "ผมไม่ได้อยากให้เสี่ยเจ๊งหรอกครับ ผมแค่อยากพิสูจน์ว่าซาเล้งก็ทำได้",
			},
		},
	},
	s6_treasure = {
		title = "บท 6: สมบัติเถ้าแก่เฮง",
		anchor = "S6_Dig",
		commands = {
			{ actor = "player", spawn = "S6_Dig", offset = { -3, 0, 3 }, face = "S6_Dig" },
			{ actor = "taPiak", spawn = "S6_Dig", offset = { 3, 0, 3 }, face = "S6_Dig" },
			{ actor = "siaNong", spawn = "S6_Dig", offset = { 7, 0, 3 }, face = "S6_Dig" },
			{ actor = "chest", spawn = "S6_Dig" },
			cam("S6_Dig", { 0, 6, 12 }, "S6_Dig", { 0, 1, 0 }),
			cam("S6_Dig", { 0, 7, -9 }, "S6_Dig", { 0, -0.5, 2 }, 2), -- past the chest, onto the faces
			{ actor = "chest", pose = "open" },
			{ fx = "goldFlash" },
			{ fx = "shake" },
			{ sound = "Legendary" },
			{ wait = 1 },
			{ actor = "taPiak", pose = "shock" },
			{ say = "taPiak", text = "นี่ไง... สมบัติของเถ้าแก่เฮง!" },
			{ actor = "taPiak", pose = "idle" },
			{
				say = "heng",
				text = "ใครที่หาเจอ แปลว่าเริ่มจากศูนย์ได้เหมือนฉัน",
			},
			{
				say = "heng",
				text = "จงใช้สมบัตินี้ดูแลคนที่ช่วยเราขึ้นมา",
			},
			cam("S6_Dig", { -7, 5, -6 }, "S6_Dig", { -2, 3, 3 }, 1.5),
			{
				say = "player",
				text = "ลูกน้อง ชาวบ้าน ทุกคน... นี่แหละสมบัติจริงๆ",
			},
			{ actor = "siaNong", face = "S6_Dig", faceOffset = { -3, 0, 3 } },
			{
				say = "siaNong",
				text = "...ถ้าแกจะเปิดโรงงานใหม่ ขาดคนงานอยู่คนนึงนะ",
			},
			{ actor = "player", pose = "laugh" },
			{ say = "player", text = "มาเลยครับเสี่ย!" },
		},
	},
} :: { [string]: Scene }

-- Where each map marker is: x, z on the ground and the way it faces (degrees, 0 = -z).
-- tools/map/build.luau places a StoryMarker part at each (checked clear of buildings).
Story.MAP_MARKERS = {
	S1_Pile = { 100, 16, 0 },
	S1_CarStop = { 100, 56, 0 },
	S1_TaPiak = { 86, 28, 0 },
	S2_Stall = { 62, 238, 180 }, -- faces เจ๊หมวย's stall row (+z)
	S2_RunEnd = { 160, 233, 0 },
	S2_Turn = { 160, 223, 0 },
	S2_Back = { 40, 223, 0 },
	S2_Front = { 40, 233, 0 },
	S3_Tree = { 0, 545, 0 },
	S3_CarStop = { 30, 513, 0 },
	S5_Factory = { -218, 122, 180 }, -- faces the factory (+z)
	S6_Dig = { -190, 100, 0 },
} :: { [string]: { number } }

return Story
