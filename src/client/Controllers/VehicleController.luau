--!strict
-- Drives the player's own vehicle while they sit in its DriverSeat. The server hands physics
-- ownership to this client, so setting the Drive (LinearVelocity) and Upright (AlignOrientation)
-- targets here moves the vehicle smoothly. Arcade feel: accelerate, brake, steer more at speed,
-- never tip over. Input comes from the VehicleSeat (keyboard, thumbstick, gamepad).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ServerEventLogic = require(Shared:WaitForChild("Events"):WaitForChild("ServerEventLogic"))
local ServerEvents = require(Shared:WaitForChild("Config"):WaitForChild("ServerEvents"))

local player = Players.LocalPlayer

local REVERSE_FACTOR = 0.4 -- reverse top speed as a share of forward
local ACCELERATION = 0.9 -- share of top speed gained per second
local BRAKING = 2.4 -- share of top speed lost per second when braking or coasting
local FULL_STEER_AT = 0.35 -- share of top speed at which steering reaches full strength

local VehicleController = {}

local currentSeat: VehicleSeat? = nil
local drive: LinearVelocity? = nil
local upright: AlignOrientation? = nil
local yaw = 0
local speed = 0
local frozenUntil = 0

-- Ignores the driver for a while: the vehicle brakes to a stop and stays put.
function VehicleController.Freeze(seconds: number)
	frozenUntil = os.clock() + seconds
end

local function moveToward(value: number, target: number, step: number): number
	if value < target then
		return math.min(value + step, target)
	end
	return math.max(value - step, target)
end

local function ownSeat(): VehicleSeat?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if not seat or not seat:IsA("VehicleSeat") or seat.Name ~= "DriverSeat" then
		return nil
	end
	local model = seat.Parent
	if not model or model:GetAttribute("OwnerUserId") ~= player.UserId then
		return nil
	end
	return seat
end

local function step(dt: number)
	local seat = ownSeat()
	if seat ~= currentSeat then
		currentSeat = seat
		drive, upright, speed = nil, nil, 0
		local chassis = seat and (seat.Parent :: Model).PrimaryPart
		if chassis then
			local d = chassis:FindFirstChild("Drive")
			local u = chassis:FindFirstChild("Upright")
			drive = if d and d:IsA("LinearVelocity") then d else nil
			upright = if u and u:IsA("AlignOrientation") then u else nil
			local _, y, _ = chassis.CFrame:ToOrientation()
			yaw = y
		end
	end
	if not seat or not drive or not upright then
		return
	end

	local model = seat.Parent :: Model
	local maxSpeed = model:GetAttribute("MaxSpeed")
	local turnRate = model:GetAttribute("TurnRate")
	if type(maxSpeed) ~= "number" or type(turnRate) ~= "number" then
		return
	end
	if ServerEventLogic.active(Workspace:GetAttribute("RainEndsAt"), Workspace:GetServerTimeNow()) then
		maxSpeed *= ServerEvents.RAIN_SPEED -- the downpour slows every vehicle
	end

	local frozen = os.clock() < frozenUntil
	local throttle = if frozen then 0 else seat.ThrottleFloat
	local steer = if frozen then 0 else seat.SteerFloat
	local target = if throttle > 0
		then throttle * maxSpeed
		elseif throttle < 0 then throttle * maxSpeed * REVERSE_FACTOR
		else 0
	local speeding = target ~= 0 and (speed == 0 or math.sign(target) == math.sign(speed))
	local rate = if speeding then ACCELERATION else BRAKING
	speed = moveToward(speed, target, maxSpeed * rate * dt)

	-- Steering: none when standing still, full from FULL_STEER_AT of top speed; reversed in reverse.
	local turnFactor = math.clamp(math.abs(speed) / (maxSpeed * FULL_STEER_AT), 0, 1)
	local direction = if speed >= 0 then 1 else -1
	yaw -= steer * turnRate * turnFactor * direction * dt

	local facing = CFrame.fromOrientation(0, yaw, 0)
	upright.CFrame = facing
	local look = facing.LookVector
	drive.PlaneVelocity = Vector2.new(look.X * speed, look.Z * speed)
end

function VehicleController:Start()
	RunService.Heartbeat:Connect(step)
end

return VehicleController
