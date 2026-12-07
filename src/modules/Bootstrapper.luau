--!strict
--!native

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Packages = ReplicatedStorage:WaitForChild("Packages")
const Modules = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules")

const Promise = require(Packages:WaitForChild("Promise"))
const ModuleLoader = require(Modules:WaitForChild("ModuleLoader"))
const ServiceBag = require(Modules:WaitForChild("ServiceBag"))
const BootstrapperCore = require(Modules:WaitForChild("BootstrapperCore"))

--[[
	Bootstrapper
	------------
	Bootstrapper.Start(roots, options?) -> Promise<ServiceBag>

	Finds every ModuleScript under the given folder(s), requires them, registers the ones that are services
	(they export `init` or `start`; everything else is just loaded) in a new ServiceBag, then runs the bag's
	lifecycle: Init() on all of them, then Start() on all of them. See ServiceBag.luau for the contract.

	  * Discovery is deterministic: modules are sorted by full name within each root, and roots keep the order given.
	  * One bag can span several roots (the client passes services, controllers and UI controllers together), so any
	    of them can depend on any other with bag:GetService(). Dependencies are initialised first regardless of folder.
	  * The Promise resolves with the running bag. If anything fails to load, init or start, the bag is destroyed
	    (services that began initialising get their destroy() called) and the Promise rejects with a message naming the
	    module and the phase.
	  * Cancelling the Promise while startup is still running destroys the bag too.

	Keep the resolved bag if you need to shut down cleanly: bag:Destroy().

	The logic lives in BootstrapperCore.luau (so it can be tested with fakes); this file only wires in the real
	Promise, ModuleLoader and ServiceBag.
]]

const Bootstrapper = {}

const Dependencies = {
	Promise = Promise,
	ModuleLoader = ModuleLoader,
	ServiceBag = ServiceBag,
}

function Bootstrapper.Start(Roots: Instance | { Instance }, Options: any?): any
	const RootList: { Instance } = if typeof(Roots) == "Instance" then { Roots :: Instance } else Roots :: { Instance }

	return BootstrapperCore.Start(Dependencies, RootList, Options)
end

return table.freeze(Bootstrapper)
