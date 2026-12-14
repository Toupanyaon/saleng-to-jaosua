--!strict
-- Story cutscenes (R3 S4): plays a scene from Config/Story on this client only. The server says
-- which scene (Net.StoryScene) and marks the player "InCutscene"; when the scene ends (or is
-- skipped, or runs past Story.MAX_SCENE_SECONDS) this tells the server "sceneDone".
--
-- While a scene plays: the player's controls are off, the HUD is hidden (only the dialog box and
-- the skip button stay), the camera is scripted. Actors are built here (UI/Characters, the
-- player's own clone, a few props) and destroyed after. A missing actor or marker skips that
-- command with a warning in Studio, so a broken scene never locks the game.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Story = require(Shared.Config.Story)
local StoryLogic = require(Shared.Story.StoryLogic)

local Characters = require(script.Parent.Parent.UI.Characters)
local Dialog = require(script.Parent.Parent.UI.Dialog)
local Sfx = require(script.Parent.Parent.UI.Sfx)
local Theme = require(script.Parent.Parent.UI.Theme)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StoryScene = Remotes:WaitForChild("StoryScene") :: RemoteEvent
local StoryAction = Remotes:WaitForChild("StoryAction") :: RemoteEvent

local player = Players.LocalPlayer

local CutsceneController = {}

local KEEP_GUIS = { Dialog = true, Cutscene = true }
local WALK_SPEED = 8 -- studs a second when a moveTo gives no time

type Actor = {
	model: Model,
	character: Characters.Character?, -- blocky people
	clone: boolean?, -- the player's own clone
	hip: number, -- body center above the ground
	at: CFrame, -- feet on the ground, facing
	pose: string,
	moving: boolean,
}

type Run = {
	id: string,
	actors: { [string]: Actor },
	markers: { [string]: CFrame },
	over: boolean,
	hidden: { ScreenGui },
	hiddenParts: { Instance }, -- the real player and villagers, hidden while their actors play
	hiddenLabels: { BillboardGui },
	connections: { RBXScriptConnection },
	started: number,
}

local running: Run? = nil
local gui: ScreenGui
local flash: Frame

local function warnStudio(message: string)
	if RunService:IsStudio() then
		warn("[Cutscene] " .. message)
	end
end

local function vec(offset: { number }?): Vector3
	if not offset then
		return Vector3.zero
	end
	return Vector3.new(offset[1] or 0, offset[2] or 0, offset[3] or 0)
end

-- Map markers (StoryMarker parts, on the ground) plus the plot markers the server sent.
local function collectMarkers(plotJson: string?): { [string]: CFrame }
	local markers: { [string]: CFrame } = {}
	for _, part in CollectionService:GetTagged("StoryMarker") do
		local name = part:GetAttribute("Name")
		if part:IsA("BasePart") and type(name) == "string" then
			markers[name] = part.CFrame * CFrame.new(0, -part.Size.Y / 2, 0)
		end
	end
	local ok, plot = pcall(HttpService.JSONDecode, HttpService, plotJson or "{}")
	if ok and type(plot) == "table" then
		for name, v in plot do
			local at = Vector3.new(v[1], v[2], v[3])
			markers[name] = CFrame.lookAt(at, at + Vector3.new(v[4], 0, v[5]))
		end
	end
	return markers
end

local function point(run: Run, marker: string?, offset: { number }?): Vector3?
	local base = marker and run.markers[marker]
	if not base then
		warnStudio("missing marker " .. tostring(marker))
		return nil
	end
	return (base * CFrame.new(vec(offset))).Position
end

-- Props -----------------------------------------------------------------------------------------

local function part(model: Model, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = model
	return p
end

-- A prop model with its pivot at its feet (y = 0).
local function buildProp(id: string): Model?
	local model = Instance.new("Model")
	model.Name = "Prop_" .. id
	local gold = Color3.fromRGB(240, 200, 70)
	if id == "siaCar" then
		local black = Color3.fromRGB(20, 20, 24)
		local body = part(model, Vector3.new(6, 1.8, 13), CFrame.new(0, 1.6, 0), black, Enum.Material.Metal)
		body.Reflectance = 0.25
		model.PrimaryPart = body
		part(model, Vector3.new(5.4, 1.5, 6), CFrame.new(0, 3.2, 0.5), Color3.fromRGB(40, 50, 60), Enum.Material.Glass).Transparency =
			0.3
		part(model, Vector3.new(6.1, 0.2, 13.1), CFrame.new(0, 2.2, 0), gold, Enum.Material.Neon)
		for _, x in { -2.8, 2.8 } do
			for _, z in { -4.2, 4.2 } do
				part(model, Vector3.new(0.8, 1.6, 1.6), CFrame.new(x, 0.8, z), Color3.fromRGB(30, 30, 30))
			end
		end
		part(
			model,
			Vector3.new(1, 0.5, 0.2),
			CFrame.new(-2, 1.6, -6.55),
			Color3.fromRGB(255, 250, 220),
			Enum.Material.Neon
		)
		part(
			model,
			Vector3.new(1, 0.5, 0.2),
			CFrame.new(2, 1.6, -6.55),
			Color3.fromRGB(255, 250, 220),
			Enum.Material.Neon
		)
	elseif id == "paper" or id == "mapPiece" then
		model.PrimaryPart =
			part(model, Vector3.new(1.4, 0.05, 1), CFrame.new(0, 0.03, 0), Color3.fromRGB(225, 205, 160))
		part(model, Vector3.new(0.9, 0.06, 0.08), CFrame.new(0, 0.04, 0.1), Color3.fromRGB(110, 70, 40))
	elseif id == "scroll" then
		local roll = part(model, Vector3.new(1.4, 0.35, 0.35), CFrame.new(0, 0.2, 0), Color3.fromRGB(225, 205, 160))
		roll.Shape = Enum.PartType.Cylinder
		model.PrimaryPart = roll
		part(model, Vector3.new(0.1, 0.4, 0.4), CFrame.new(0, 0.2, 0), Color3.fromRGB(180, 40, 40))
	elseif id == "neonSign" then
		model.PrimaryPart = part(
			model,
			Vector3.new(2.6, 1.2, 0.2),
			CFrame.new(0, 0.6, 0),
			Color3.fromRGB(255, 90, 170),
			Enum.Material.Neon
		)
	elseif id == "lamp" then
		model.PrimaryPart = part(model, Vector3.new(0.8, 0.2, 0.8), CFrame.new(0, 0.1, 0), gold, Enum.Material.Metal)
		part(
			model,
			Vector3.new(0.5, 0.8, 0.5),
			CFrame.new(0, 0.6, 0),
			Color3.fromRGB(255, 230, 150),
			Enum.Material.Neon
		)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 210, 120)
		light.Range = 14
		light.Brightness = 2
		light.Parent = model.PrimaryPart
	elseif id == "chest" then
		local brown = Color3.fromRGB(110, 64, 32)
		model.PrimaryPart = part(model, Vector3.new(3, 1.6, 2), CFrame.new(0, 0.8, 0), brown, Enum.Material.WoodPlanks)
		part(model, Vector3.new(3.1, 0.25, 2.1), CFrame.new(0, 1.2, 0), gold, Enum.Material.Metal)
		local lid = part(model, Vector3.new(3, 0.6, 2), CFrame.new(0, 1.9, 0), brown, Enum.Material.WoodPlanks)
		lid.Name = "Lid"
		local glow = part(model, Vector3.new(2.6, 0.2, 1.6), CFrame.new(0, 1.55, 0), gold, Enum.Material.Neon)
		glow.Name = "Gold"
		glow.Transparency = 1
	else
		model:Destroy()
		return nil
	end
	return model
end

-- Actors ----------------------------------------------------------------------------------------

local function buildActor(id: string): Actor?
	if id == "player" then
		local character = player.Character
		if not character then
			return nil
		end
		local archivable = character.Archivable
		character.Archivable = true
		local clone = character:Clone()
		character.Archivable = archivable
		for _, d in clone:GetDescendants() do
			if d:IsA("BaseScript") or d:IsA("Sound") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.LocalTransparencyModifier = 0 -- the real character is hidden meanwhile
			elseif d:IsA("Decal") then
				d.LocalTransparencyModifier = 0
			end
		end
		local humanoid = clone:FindFirstChildOfClass("Humanoid")
		local root = clone:FindFirstChild("HumanoidRootPart") :: BasePart?
		if humanoid then
			humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			humanoid.PlatformStand = true
		end
		clone.Name = "StoryPlayer"
		local hip = if humanoid
				and root
				and humanoid.RigType == Enum.HumanoidRigType.R15
			then humanoid.HipHeight + root.Size.Y / 2
			else 3
		return { model = clone, clone = true, hip = hip, at = CFrame.new(), pose = "idle", moving = false }
	end
	if Story.speakers[id] or id == "foreman" then
		local c = Characters.build(id)
		return {
			model = c.model,
			character = c,
			hip = Characters.hip(c),
			at = CFrame.new(),
			pose = "idle",
			moving = false,
		}
	end
	local prop = buildProp(id)
	if prop then
		return { model = prop, hip = 0, at = CFrame.new(), pose = "idle", moving = false }
	end
	return nil
end

-- Puts every actor where it stands, with its pose (each frame).
local function animate(run: Run)
	local t = os.clock()
	for _, actor in run.actors do
		local body = actor.at * CFrame.new(0, actor.hip, 0)
		local pose = if actor.moving and actor.pose == "idle" then "walk" else actor.pose
		if actor.character then
			Characters.pose(actor.character, body, pose, t)
		elseif actor.clone then
			local tilt = CFrame.new()
			if pose == "dig" then
				tilt = CFrame.Angles(-0.25 - (math.sin(t * 9) + 1) * 0.15, 0, 0)
			elseif pose == "laugh" then
				tilt = CFrame.new(0, math.abs(math.sin(t * 9)) * 0.3, 0)
			elseif pose == "shock" then
				tilt = CFrame.new(0, 0.3 + math.sin(t * 30) * 0.05, 0)
			elseif pose == "walk" or pose == "run" then
				tilt = CFrame.new(0, math.abs(math.sin(t * 12)) * 0.2, 0)
			end
			actor.model:PivotTo(body * tilt)
		else
			actor.model:PivotTo(body)
		end
	end
end

local function faceFrom(position: Vector3, target: Vector3?, fallback: CFrame): CFrame
	if target then
		local flat = Vector3.new(target.X, position.Y, target.Z)
		if (flat - position).Magnitude > 0.05 then
			return CFrame.lookAt(position, flat)
		end
	end
	return CFrame.new(position) * fallback.Rotation
end

-- Effects ---------------------------------------------------------------------------------------

local function shake(run: Run)
	if player:GetAttribute("ShakeOff") == true then
		return
	end
	local camera = Workspace.CurrentCamera
	local started = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - started
		if elapsed > 0.45 or run.over then
			connection:Disconnect()
			return
		end
		local s = 0.6 * (1 - elapsed / 0.45)
		camera.CFrame *= CFrame.new((math.random() - 0.5) * s, (math.random() - 0.5) * s, 0)
	end)
end

local function goldFlash()
	flash.BackgroundTransparency = 0.15
	TweenService:Create(flash, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
end

local function dust(position: Vector3)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.Transparency = 1
	holder.Size = Vector3.one
	holder.Position = position + Vector3.new(0, 1, 0)
	holder.Parent = Workspace
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(170, 150, 120))
	emitter.Size = NumberSequence.new(1.2, 2.5)
	emitter.Transparency = NumberSequence.new(0.3, 1)
	emitter.Lifetime = NumberRange.new(0.8, 1.4)
	emitter.Speed = NumberRange.new(4, 8)
	emitter.SpreadAngle = Vector2.new(60, 60)
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(30)
	task.delay(2, function()
		holder:Destroy()
	end)
end

-- Commands --------------------------------------------------------------------------------------

local function shotCFrame(run: Run, shot: Story.Shot): CFrame?
	local from = point(run, shot.at, shot.offset)
	local look = point(run, shot.look or shot.at, shot.lookOffset)
	if not from or not look then
		return nil
	end
	return CFrame.lookAt(from, look)
end

local function say(run: Run, speaker: string, text: string)
	local name = Story.speakers[speaker] or speaker
	local portrait: Model? = nil
	local voice: Model? = nil -- a speaker with no body in this scene still shows a face
	local actor = run.actors[speaker]
	if actor then
		portrait = actor.model
	elseif speaker ~= "heng" and speaker ~= "player" then
		voice = Characters.build(speaker).model
		portrait = voice
	end
	local finished = false
	Dialog.show(
		{
			name = StoryLogic.fill(name, player.DisplayName),
			portrait = portrait,
			text = StoryLogic.fill(text, player.DisplayName),
		},
		nil,
		function()
			finished = true
		end
	)
	while not finished and not run.over do
		task.wait()
	end
	if voice then
		voice:Destroy()
	end
end

local function moveActor(run: Run, actor: Actor, target: Vector3, seconds: number?)
	local start = actor.at.Position
	local goal = Vector3.new(target.X, target.Y, target.Z)
	local distance = (goal - start).Magnitude
	local duration = seconds or distance / WALK_SPEED
	if duration <= 0 or distance < 0.05 then
		actor.at = faceFrom(goal, nil, actor.at)
		return
	end
	local facing = faceFrom(start, goal, actor.at).Rotation
	actor.moving = true
	local began = os.clock()
	while not run.over do
		local f = math.min((os.clock() - began) / duration, 1)
		actor.at = CFrame.new(start:Lerp(goal, f)) * facing
		if f >= 1 then
			break
		end
		task.wait()
	end
	actor.moving = false
end

local function runCommand(run: Run, command: Story.Command)
	if command.cam then
		local camera = Workspace.CurrentCamera
		local to = shotCFrame(run, command.cam.to)
		if not to then
			return
		end
		if command.cam.from then
			local from = shotCFrame(run, command.cam.from)
			if from then
				camera.CFrame = from
			end
		end
		if command.cam.seconds <= 0 then
			camera.CFrame = to
		else
			TweenService:Create(camera, TweenInfo.new(command.cam.seconds, Enum.EasingStyle.Sine), { CFrame = to })
				:Play()
		end
	elseif command.actor then
		local id = command.actor
		if command.spawn then
			local at = point(run, command.spawn, command.offset)
			if not at then
				return
			end
			local actor = run.actors[id] or buildActor(id)
			if not actor then
				warnStudio("can't build actor " .. id)
				return
			end
			local face = command.face and point(run, command.face, command.faceOffset)
			actor.at = faceFrom(at, face, run.markers[command.spawn])
			actor.model.Parent = Workspace
			run.actors[id] = actor
			return
		end
		local actor = run.actors[id]
		if not actor then
			warnStudio("no actor " .. id)
			return
		end
		if command.remove then
			actor.model:Destroy()
			run.actors[id] = nil
		elseif command.moveTo then
			local target = point(run, command.moveTo, command.offset)
			if target then
				if command.async then
					task.spawn(moveActor, run, actor, target, command.seconds)
				else
					moveActor(run, actor, target, command.seconds)
				end
			end
		elseif command.face then
			local face = point(run, command.face, command.faceOffset)
			actor.at = faceFrom(actor.at.Position, face, actor.at)
		elseif command.pose then
			actor.pose = command.pose
			if command.pose == "open" then
				local lid = actor.model:FindFirstChild("Lid") :: BasePart?
				local gold = actor.model:FindFirstChild("Gold") :: BasePart?
				if lid then
					lid:Destroy()
				end
				if gold then
					gold.Transparency = 0
					local light = Instance.new("PointLight")
					light.Color = Color3.fromRGB(255, 210, 90)
					light.Range = 20
					light.Brightness = 4
					light.Parent = gold
				end
			end
		end
	elseif command.say then
		say(run, command.say, command.text or "")
	elseif command.wait then
		task.wait(command.wait)
	elseif command.fx then
		if command.fx == "shake" then
			shake(run)
		elseif command.fx == "goldFlash" then
			goldFlash()
		elseif command.fx == "dust" then
			local at = point(run, command.at, nil)
			if at then
				dust(at)
			end
		end
	elseif command.sound then
		Sfx.play(command.sound)
	end
end

-- Start and end ---------------------------------------------------------------------------------

-- The player's own character and the walking villagers would stand in the shot next to their
-- actors, so this client hides them (others still see them, with 🎬).
local function hideStandIns(run: Run)
	local models: { Instance } = {}
	if player.Character then
		table.insert(models, player.Character)
	end
	for _, child in Workspace:GetChildren() do
		if child:IsA("Model") and string.sub(child.Name, 1, 9) == "Villager_" then
			table.insert(models, child)
		end
	end
	for _, model in models do
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then
				table.insert(run.hiddenParts, d)
			elseif d:IsA("BillboardGui") and d.Enabled then
				d.Enabled = false
				table.insert(run.hiddenLabels, d)
			end
		end
	end
end

local function setHidden(run: Run, hidden: boolean)
	local value = if hidden then 1 else 0
	for _, d in run.hiddenParts do
		if d.Parent then
			(d :: any).LocalTransparencyModifier = value
		end
	end
end

-- Freezes the player's own character while a scene plays (this game has no PlayerModule to
-- disable): movement and jumping are client-owned, so zeroing them here is enough. The server
-- still checks distance on every action, so this is only for feel.
local savedMove: { walk: number, jump: number, humanoid: Humanoid }? = nil

local function setControls(enabled: boolean)
	if enabled then
		local saved = savedMove
		savedMove = nil
		if saved and saved.humanoid.Parent then
			saved.humanoid.WalkSpeed = saved.walk
			saved.humanoid.JumpHeight = saved.jump
		end
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and not savedMove then
		savedMove = { walk = humanoid.WalkSpeed, jump = humanoid.JumpHeight, humanoid = humanoid }
		humanoid.WalkSpeed = 0
		humanoid.JumpHeight = 0
		humanoid:Move(Vector3.zero)
	end
end

local function finish(run: Run)
	if run.over then
		return
	end
	run.over = true
	running = nil
	for _, connection in run.connections do
		connection:Disconnect()
	end
	for _, actor in run.actors do
		actor.model:Destroy()
	end
	setHidden(run, false)
	for _, label in run.hiddenLabels do
		label.Enabled = true
	end
	Dialog.hide()
	gui.Enabled = false
	for _, screen in run.hidden do
		screen.Enabled = true
	end
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
	setControls(true)
	StoryAction:FireServer("sceneDone")
end

local function play(sceneId: string, plotJson: string?)
	local scene = Story.scenes[sceneId]
	if not scene or running then
		return
	end
	local run: Run = {
		id = sceneId,
		actors = {},
		markers = collectMarkers(plotJson),
		over = false,
		hidden = {},
		hiddenParts = {},
		hiddenLabels = {},
		connections = {},
		started = os.clock(),
	}
	running = run
	setControls(false)
	for _, screen in player:WaitForChild("PlayerGui"):GetChildren() do
		if screen:IsA("ScreenGui") and screen.Enabled and not KEEP_GUIS[screen.Name] then
			screen.Enabled = false
			table.insert(run.hidden, screen)
		end
	end
	gui.Enabled = true
	hideStandIns(run)
	Workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
	table.insert(
		run.connections,
		RunService.RenderStepped:Connect(function()
			-- Other camera code (the default camera, a loot zoom) can't take the camera back mid-scene.
			local camera = Workspace.CurrentCamera
			if camera.CameraType ~= Enum.CameraType.Scriptable then
				camera.CameraType = Enum.CameraType.Scriptable
			end
			setHidden(run, true) -- the default camera resets this every frame
			animate(run)
			if os.clock() - run.started > Story.MAX_SCENE_SECONDS then
				finish(run)
			end
		end)
	)
	task.spawn(function()
		for _, command in scene.commands do
			if run.over then
				return
			end
			local ok, err = pcall(runCommand, run, command)
			if not ok then
				warnStudio(sceneId .. ": " .. tostring(err))
			end
		end
		task.wait(0.3)
		finish(run)
	end)
end

-- Plays a scene now (also used by the story tab's replay, through the server).
function CutsceneController:IsPlaying(): boolean
	return running ~= nil
end

function CutsceneController:Start()
	gui = Instance.new("ScreenGui")
	gui.Name = "Cutscene"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 19
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Letterbox bars.
	for _, top in { true, false } do
		local bar = Instance.new("Frame")
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.BorderSizePixel = 0
		bar.Size = UDim2.fromScale(1, 0.07)
		bar.AnchorPoint = Vector2.new(0, if top then 0 else 1)
		bar.Position = UDim2.fromScale(0, if top then 0 else 1)
		bar.Parent = gui
	end
	flash = Instance.new("Frame")
	flash.BackgroundColor3 = Color3.fromRGB(255, 215, 110)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Size = UDim2.fromScale(1, 1)
	flash.Parent = gui

	local skip = Theme.button("ข้าม ⏭", "red", gui)
	skip.Name = "Skip"
	skip.AnchorPoint = Vector2.new(1, 0)
	skip.Position = UDim2.new(1, -16, 0.07, 10)
	skip.Size = UDim2.fromOffset(110, 40)
	skip.Activated:Connect(function()
		if running then
			finish(running)
		end
	end)

	StoryScene.OnClientEvent:Connect(function(sceneId: unknown, plotJson: unknown)
		if type(sceneId) == "string" then
			play(sceneId, if type(plotJson) == "string" then plotJson else nil)
		end
	end)
	player.CharacterAdded:Connect(function()
		if running then
			finish(running)
		end
	end)
end

return CutsceneController
