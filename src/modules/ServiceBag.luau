--!strict
--!native

--[[
	ServiceBag
	----------
	Owns a group of services: creates one instance of each, runs their lifecycle in a fixed order, and cleans
	them up in reverse. A "service" is any table (usually a ModuleScript's return value) with some of these hooks:

		init(self, bag)     create state and look up dependencies. Nothing should be running yet.
		start(self, bag)    connect events and begin behaviour. Every init() has finished by now.
		destroy(self)       disconnect, cancel and release everything the service owns.

	All hooks are optional, are called with the service instance as `self`, and may yield. A hook may also
	return a Promise: the bag waits for it to settle before moving on, and a rejection counts as a failure.

	Lifecycle (each bag does these once, in this order):
		Register*  ->  Init()  ->  Start()  ->  Destroy()

	Dependencies: ask for another service inside init() with `bag:GetService(OtherDefinition)`, where the argument is
	the table the other module returned. If that service has not been initialised yet it is initialised right then,
	so dependencies are always ready before the services that use them. A circular dependency is an error that
	names the cycle. (If two services really need each other, fetch one of them in start() instead.)

	Instances: `GetService` returns an instance that inherits the definition's methods, so mutable state belongs on
	`self`, never in module-level variables. Two bags never share state.

	Failure: if init() or start() errors, Init()/Start() throws a message naming the service and the phase. The
	caller should then call Destroy(): it runs destroy() on every service that began initialising, newest first
	(including the one that failed), and never on services that were never reached.

	Destroy order: reverse of the order services finished init(), so dependents are destroyed before the services
	they depend on. A destroy() that errors is reported and skipped; it never stops the others from being destroyed.

	This module has no Roblox dependencies on purpose, so it can be tested with the plain `luau` CLI.
]]

--// Types
export type Definition = { [any]: any }

export type Options = {
	-- Called with a message when a destroy() hook errors. Defaults to warn.
	Warn: ((message: string) -> ())?,
}

export type ServiceBag = {
	-- Adds a service before Init(). Returns its instance. Name is used in error messages.
	Register: (self: ServiceBag, Definition: Definition, Name: string?) -> any,
	-- Returns the instance of a registered service. Inside init() this also initialises it first if needed.
	GetService: <T>(self: ServiceBag, Definition: T) -> T,
	Init: (self: ServiceBag) -> (),
	Start: (self: ServiceBag) -> (),
	Destroy: (self: ServiceBag) -> (),
	IsDestroyed: (self: ServiceBag) -> boolean,
}

type State = "registered" | "initializing" | "initialized" | "starting" | "started" | "failed" | "destroyed"
type Phase = "idle" | "initializing" | "initialized" | "starting" | "started" | "destroyed"

type Entry = {
	Definition: Definition,
	Instance: any,
	Name: string,
	State: State,
}

type ServiceBagInternal = ServiceBag & {
	_entries: { Entry }, -- registration order
	_byDefinition: { [any]: Entry },
	_order: { Entry }, -- order services finished init(), failed ones last. Start order; Destroy walks it backwards.
	_stack: { Entry }, -- services whose init() is running right now (outermost first), for cycle messages
	_phase: Phase,
	_warn: (message: string) -> (),
}

--// Errors raised while a hook is running are tables, so they pass through other services' own pcall
--// wrappers without being re-wrapped ("A failed: B failed: boom"). The public methods turn them into strings.
const BagError = {}
BagError.__index = BagError
BagError.__tostring = function(self: any): string
	return self.Message
end

const function isBagError(Value: any): boolean
	return getmetatable(Value) == BagError
end

const function newBagError(Message: string): any
	return setmetatable({ Message = Message }, BagError)
end

const function throw(self: ServiceBagInternal, Message: string): never
	if #self._stack > 0 then
		error(newBagError(Message), 0)
	end

	error(Message, 0)
end

-- Services may return a Promise from a hook; wait for it so the next step can rely on the work being done.
-- expect() yields until the Promise settles and re-throws a rejection.
const function awaitResult(Result: any)
	if type(Result) == "table" and type((Result :: any).expect) == "function" then
		(Result :: any):expect()
	end
end

const function runHook(self: ServiceBagInternal, Entry: Entry, HookName: string)
	const Hook = Entry.Definition[HookName]

	if type(Hook) ~= "function" then
		return
	end

	const Ok, Err = pcall(function()
		awaitResult(Hook(Entry.Instance, self))
	end)

	if Ok then
		return
	end

	if isBagError(Err) then
		error(Err, 0) -- already says what went wrong and where
	end

	error(newBagError(`{Entry.Name} failed during {HookName}(): {tostring(Err)}`), 0)
end

const function destroyEntry(self: ServiceBagInternal, Entry: Entry)
	if Entry.State == "destroyed" then
		return
	end

	Entry.State = "destroyed"

	const Hook = Entry.Definition.destroy

	if type(Hook) ~= "function" then
		return
	end

	const Ok, Err = pcall(Hook, Entry.Instance)

	if not Ok then
		self._warn(`[ServiceBag] {Entry.Name} failed during destroy(): {tostring(Err)}`)
	end
end

const function cycleMessage(self: ServiceBagInternal, Entry: Entry): string
	const Names: { string } = {}
	local Found = false

	for _, Running in self._stack do
		if Running == Entry then
			Found = true
		end

		if Found then
			table.insert(Names, Running.Name)
		end
	end

	table.insert(Names, Entry.Name)

	return `Circular service dependency: {table.concat(Names, " -> ")}`
end

-- Brings one service through init(). Called for every service by Init(), and on demand by GetService.
const function initEntry(self: ServiceBagInternal, Entry: Entry)
	if Entry.State == "initializing" then
		throw(self, cycleMessage(self, Entry))
	end

	if Entry.State == "failed" then
		throw(self, `{Entry.Name} failed to initialize earlier`)
	end

	if Entry.State ~= "registered" then
		return
	end

	Entry.State = "initializing"
	table.insert(self._stack, Entry)

	const Ok, Err = pcall(runHook, self, Entry, "init")

	table.remove(self._stack)

	if self._phase == "destroyed" then
		-- Destroy() ran while this init() was yielding. Destroy() could not see this service, so clean it up here.
		destroyEntry(self, Entry)
		throw(self, "ServiceBag was destroyed during startup")
	end

	if not Ok then
		Entry.State = "failed"
		table.insert(self._order, Entry)
		error(Err, 0)
	end

	Entry.State = "initialized"
	table.insert(self._order, Entry)
end

const ServiceBag = {}
ServiceBag.__index = ServiceBag

--// Static helpers

-- True for a module that should be treated as a service (it has an init or start hook).
function ServiceBag.IsService(Value: any): boolean
	return type(Value) == "table" and (type(Value.init) == "function" or type(Value.start) == "function")
end

--// Constructor
function ServiceBag.new(Definitions: { Definition }?, Options: Options?): ServiceBag
	const Warn: any = (Options and Options.Warn) or (warn :: any) or print

	const self: ServiceBagInternal = setmetatable({
		_entries = {},
		_byDefinition = {},
		_order = {},
		_stack = {},
		_phase = "idle",
		_warn = Warn,
	}, ServiceBag) :: any

	if Definitions then
		for _, Definition in Definitions do
			self:Register(Definition)
		end
	end

	return self
end

--// Registration
function ServiceBag.Register(self: ServiceBagInternal, Definition: Definition, Name: string?): any
	assert(self._phase == "idle", "Services must be registered before Init() is called")
	assert(type(Definition) == "table", "A service definition must be a table")
	assert(self._byDefinition[Definition] == nil, "This service definition is already registered")

	const Entry: Entry = {
		Definition = Definition,
		-- Inherits the definition's methods; state set on `self` stays on this instance.
		Instance = setmetatable({}, { __index = Definition }),
		Name = Name or tostring(Definition.ServiceName or "UnnamedService"),
		State = "registered",
	}

	self._byDefinition[Definition] = Entry
	table.insert(self._entries, Entry)

	return Entry.Instance
end

function ServiceBag.GetService<T>(self: ServiceBagInternal, Definition: T): T
	if self._phase == "destroyed" then
		throw(self, "ServiceBag has been destroyed")
	end

	const Entry = self._byDefinition[Definition]

	if not Entry then
		const Described = if type(Definition) == "table" and (Definition :: any).ServiceName
			then tostring((Definition :: any).ServiceName)
			else tostring(Definition)

		throw(self, `Service is not registered: {Described}`)
	end

	-- During Init(), asking for a service that is not ready yet initialises it now, so dependencies come first.
	if (Entry.State == "registered" and self._phase == "initializing") or Entry.State == "initializing" then
		initEntry(self, Entry)
	end

	return Entry.Instance
end

--// Lifecycle
function ServiceBag.Init(self: ServiceBagInternal)
	assert(self._phase ~= "destroyed", "ServiceBag has been destroyed")
	assert(self._phase == "idle", "ServiceBag:Init() was already called")

	self._phase = "initializing"

	const Ok, Err = pcall(function()
		for _, Entry in table.clone(self._entries) do
			initEntry(self, Entry)
		end
	end)

	if not Ok then
		error(tostring(Err), 0)
	end

	if self._phase == "destroyed" then
		error("ServiceBag was destroyed during startup", 0)
	end

	self._phase = "initialized"
end

function ServiceBag.Start(self: ServiceBagInternal)
	assert(self._phase ~= "destroyed", "ServiceBag has been destroyed")
	assert(self._phase == "initialized", "ServiceBag:Start() needs Init() to have completed first (and be called once)")

	self._phase = "starting"

	const Ok, Err = pcall(function()
		-- Completion order: every service starts after the services it depends on.
		for _, Entry in table.clone(self._order) do
			if self._phase == "destroyed" then
				throw(self, "ServiceBag was destroyed during startup")
			end

			if Entry.State == "initialized" then
				Entry.State = "starting"

				const HookOk, HookErr = pcall(runHook, self, Entry, "start")

				if self._phase == "destroyed" then
					throw(self, "ServiceBag was destroyed during startup")
				end

				if not HookOk then
					Entry.State = "failed"
					error(HookErr, 0)
				end

				Entry.State = "started"
			end
		end
	end)

	if not Ok then
		error(tostring(Err), 0)
	end

	if self._phase == "destroyed" then
		error("ServiceBag was destroyed during startup", 0)
	end

	self._phase = "started"
end

function ServiceBag.Destroy(self: ServiceBagInternal)
	if self._phase == "destroyed" then
		return
	end

	self._phase = "destroyed"

	-- Newest first. Iterate the real list and only clear it afterwards (clearing first would skip every service).
	for Index = #self._order, 1, -1 do
		destroyEntry(self, self._order[Index])
	end

	table.clear(self._order)
	table.clear(self._entries)
	table.clear(self._byDefinition)
end

function ServiceBag.IsDestroyed(self: ServiceBagInternal): boolean
	return self._phase == "destroyed"
end

return table.freeze(ServiceBag)
