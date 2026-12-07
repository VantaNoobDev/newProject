--!strict
--!native

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Shared = ReplicatedStorage:WaitForChild("Shared")
const Modules = Shared:WaitForChild("Modules")

const ModuleLoader = require(Modules:WaitForChild("ModuleLoader"))
const Bootstrapper = require(Modules:WaitForChild("Bootstrapper"))

-- Packet namespaces must exist before any service or controller touches them.
ModuleLoader.loadDescendants(ReplicatedStorage:WaitForChild("Network"))

-- One bag for services, shared controllers and UI controllers, so any of them can depend on any other with
-- bag:GetService() and the ServiceBag works out the order (dependencies first), whichever folder they live in.
Bootstrapper.Start({
	Shared:WaitForChild("Services"),
	Shared:WaitForChild("Controllers"),
	ReplicatedStorage:WaitForChild("UI"):WaitForChild("Controllers"),
}):andThen(function()
	print("Client started.")
end):catch(warn)
