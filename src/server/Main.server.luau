--!strict
-- Server entry point. Every game rule lives in a ModuleScript under Services/.
-- Each service may expose Init() (set up state, no cross-service calls) and Start() (connect events).
-- All Init() calls finish before any Start() runs, so services can rely on each other in Start().

local servicesFolder = script.Parent:FindFirstChild("Services")
if not servicesFolder then
	return
end

type Service = { Init: ((Service) -> ())?, Start: ((Service) -> ())? }

local services: { Service } = {}
for _, child in servicesFolder:GetChildren() do
	if child:IsA("ModuleScript") then
		table.insert(services, (require :: any)(child) :: Service)
	end
end

for _, service in services do
	if service.Init then
		service:Init()
	end
end

for _, service in services do
	if service.Start then
		task.spawn(service.Start, service)
	end
end
