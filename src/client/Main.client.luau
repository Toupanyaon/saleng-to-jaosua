--!strict
-- Client entry point. Controllers/ handle input, UI and effects only.
-- A controller never decides a reward: it sends an intent to the server and animates the result.

local controllersFolder = script.Parent:FindFirstChild("Controllers")
if not controllersFolder then
	return
end

type Controller = { Init: ((Controller) -> ())?, Start: ((Controller) -> ())? }

local controllers: { Controller } = {}
for _, child in controllersFolder:GetChildren() do
	if child:IsA("ModuleScript") then
		table.insert(controllers, (require :: any)(child) :: Controller)
	end
end

for _, controller in controllers do
	if controller.Init then
		controller:Init()
	end
end

for _, controller in controllers do
	if controller.Start then
		task.spawn(controller.Start, controller)
	end
end
