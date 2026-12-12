--!strict
-- The junk spilling over a full vehicle (VehicleBuilder "Overflow" pieces, R6) rattles while the
-- vehicle moves: faster driving, bigger rattle. Every screen does it for every vehicle; it only
-- moves the pieces' welds locally. Off with the "EffectsOff" setting.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local STEP = 1 / 20 -- seconds between updates (cheap on weak devices)
local FULL_SPEED = 40 -- studs/s at which the rattle is strongest
local MAX_OFFSET = 0.14 -- studs
local MAX_TURN = math.rad(6)

local CargoShakeController = {}

local welds: { [Weld]: true } = {}

local function track(object: Instance)
	if object.Name == "OverflowWeld" and object:IsA("Weld") then
		welds[object] = true
	end
end

function CargoShakeController:Start()
	Workspace.DescendantAdded:Connect(track)
	Workspace.DescendantRemoving:Connect(function(object)
		if object:IsA("Weld") then
			welds[object] = nil
		end
	end)
	for _, object in Workspace:GetDescendants() do
		track(object)
	end

	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < STEP then
			return
		end
		waited = 0
		local off = player:GetAttribute("EffectsOff") == true
		for weld in welds do
			local base = weld:GetAttribute("BaseC0")
			local chassis = weld.Part0
			if typeof(base) == "CFrame" and chassis then
				local speed = chassis.AssemblyLinearVelocity.Magnitude
				local strength = if off then 0 else math.clamp(speed / FULL_SPEED, 0, 1)
				if strength < 0.05 then
					if weld.C0 ~= base then
						weld.C0 = base
					end
				else
					local function r(): number
						return math.random() * 2 - 1
					end
					weld.C0 = base
						* CFrame.new(
							r() * MAX_OFFSET * strength,
							math.abs(r()) * MAX_OFFSET * strength,
							r() * MAX_OFFSET * strength
						)
						* CFrame.Angles(r() * MAX_TURN * strength, r() * MAX_TURN * strength, r() * MAX_TURN * strength)
				end
			end
		end
	end)
end

return CargoShakeController
