--!strict
--!native

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")

const Modules = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules")

const ModuleLoader = require(Modules:WaitForChild("ModuleLoader"))
const Bootstrapper = require(Modules:WaitForChild("Bootstrapper"))

-- Packet namespaces must exist before any service touches them. Loading the whole
-- folder means new packet files are picked up without editing this script.
ModuleLoader.loadDescendants(ReplicatedStorage:WaitForChild("Network"))

-- Requires every ModuleScript under ServerScriptService.Services, then runs init() on every service among them,
-- then start(). Dependencies between services are resolved by the ServiceBag (see docs/ARCHITECTURE.md).
local Bag: any = nil

const Starting: any = Bootstrapper.Start(ServerScriptService:WaitForChild("Services"))

Starting:andThen(function(StartedBag: any)
	Bag = StartedBag
	print("Server services started")
end):catch(warn)

game:BindToClose(function()
	-- Still starting up? Cancelling destroys the half-built bag. Already running? Destroy it.
	-- Either way every service gets to run destroy() before the server shuts down.
	Starting:cancel()

	if Bag then
		Bag:Destroy()
	end
end)
