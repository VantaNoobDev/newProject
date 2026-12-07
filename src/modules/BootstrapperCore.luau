--!strict
--!native

--[[
	BootstrapperCore
	----------------
	The logic of Bootstrapper.Start, with Promise, ModuleLoader and ServiceBag passed in instead of required.
	Bootstrapper.luau wires in the real ones; the tests pass in fakes, which is what lets this run on the plain
	`luau` CLI. Read Bootstrapper.luau for what it does and why.

	Roots must already be a list of Instances (Bootstrapper.luau turns a single Instance into a list).
]]

export type Dependencies = {
	Promise: any,
	ModuleLoader: any,
	ServiceBag: any,
}

const BootstrapperCore = {}

-- Every ModuleScript under each root, sorted by full name within its root, roots in the order given.
const function collectModules(Roots: { Instance }): { ModuleScript }
	const Found: { ModuleScript } = {}

	for _, Root in Roots do
		const InRoot: { ModuleScript } = {}

		for _, Item in Root:GetDescendants() do
			if Item:IsA("ModuleScript") then
				table.insert(InRoot, Item)
			end
		end

		table.sort(InRoot, function(A: ModuleScript, B: ModuleScript)
			return A:GetFullName() < B:GetFullName()
		end)

		for _, Module in InRoot do
			table.insert(Found, Module)
		end
	end

	return Found
end

function BootstrapperCore.Start(Deps: Dependencies, Roots: { Instance }, Options: any?): any
	const Promise = Deps.Promise
	const ModuleLoader = Deps.ModuleLoader
	const ServiceBag = Deps.ServiceBag

	return Promise.new(function(resolve: (any) -> (), reject: (any) -> (), onCancel: (() -> ()) -> ())
		const Bag = ServiceBag.new(nil, Options)

		onCancel(function()
			Bag:Destroy()
		end)

		const Ok, Err = pcall(function()
			for _, Module in collectModules(Roots) do
				-- pcall returns (true, module) on success and (false, error message) on failure.
				const LoadedOk, Result = pcall(ModuleLoader.load, Module)

				if not LoadedOk then
					error(`{Module:GetFullName()}: {tostring(Result)}`, 0)
				end

				if ServiceBag.IsService(Result) then
					Bag:Register(Result, Module:GetFullName())
				end
			end

			Bag:Init()
			Bag:Start()
		end)

		if not Ok then
			Bag:Destroy()
			reject(Err)
			return
		end

		resolve(Bag)
	end)
end

return table.freeze(BootstrapperCore)
