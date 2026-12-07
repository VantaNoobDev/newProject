# Architecture

How the template starts up, how services depend on each other, and who owns what. Read this before adding a service.

## The shape of a game built on this template

```
Server.server.luau / Client.client.luau      entry scripts (src/startup)
        |
   Bootstrapper.Start(folders)               finds modules, registers the services among them
        |
   ServiceBag                                one instance of each service; runs init, start, destroy
        |
   your services / controllers               small modules that own their own state
```

- A **service** is any module (under `Services`, `Controllers` or `UI/Controllers`) that returns a table with an
  `init` or `start` function. Modules without one are just loaded: types, config, helpers.
- Each side has **one bag**. The server's holds everything under `ServerScriptService.Services`. The client's holds
  shared services, shared controllers and UI controllers together, so any of them can depend on any other.

## Lifecycle

```
Discover -> Init (all services) -> Start (all services) -> Destroy (reverse order)
```

| Hook | Do here | Don't do here |
| --- | --- | --- |
| `init(self, bag)` | create your state (`self.Cache = {}`), get dependencies (`bag:GetService(Other)`) | connect events, start loops, touch other services' behaviour |
| `start(self, bag)` | connect events, start behaviour, handle players who are already in the game | block forever (start a loop with `task.spawn`) |
| `destroy(self)` | disconnect, cancel, clear caches: release everything this service owns | assume `init` or `start` finished (see below) |

All hooks are optional. They may yield. A hook may return a Promise, and the bag waits for it.

Guarantees (these are tested in `tests/specs/ServiceBag.spec.luau`):

- Every `init` finishes before any `start` begins.
- A dependency is always initialised before the service that asked for it, whatever folder each lives in, and a
  circular dependency is an error that names the cycle (`A -> B -> A`).
- If a hook errors, startup stops and the error names the service and the phase
  (`Economy failed during init(): ...`). The bag is then destroyed automatically.
- `destroy` runs newest-first (dependents before their dependencies), on every service that began `init`, **including
  the one that failed**, and never on services that were never reached. So write `destroy` defensively: it can run
  after a half-finished `init`.
- A `destroy` that errors is reported and skipped; the others still run.
- Two bags never share state.

## Writing a service

```lua
--!strict
local OtherService = require(...)          -- the definition: what that module returns

type Fields = { Other: any, Cache: { [Player]: number }, Trove: any }

local MyService = {}
type MyService = typeof(setmetatable({} :: Fields, { __index = MyService }))

function MyService.init(self: MyService, bag: any)
	self.Other = bag:GetService(OtherService)   -- the running instance, already initialised
	self.Cache = {}
	self.Trove = Trove.new()
end

function MyService.start(self: MyService)
	self.Trove:Connect(Players.PlayerAdded, function(player) ... end)
end

function MyService.destroy(self: MyService)
	if self.Trove then self.Trove:Clean() end
end

function MyService.DoThing(self: MyService, ...) end   -- public API

return table.freeze(MyService)
```

`EconomyService` and `PlayerDataService` are real examples. `examples/PingExample` shows a server service, a client
service and a controller working together.

Why the `Fields` type: the type checker cannot infer what you put on `self`, and declaring it catches typos like
`self.Casche` and fixes spurious arithmetic errors.

## Rules

- **A service owns its state, its dependencies and its cleanup.** State lives on `self`, never in module-level
  variables (module-level state is shared by every bag and can't be cleaned up per instance).
- **Whoever creates a Trove, connection or Promise cleans it up in `destroy`.** Whoever calls `Notification.new()`
  calls `:Destroy()`.
- **Get dependencies in `init`, use them in `start`.** If two services genuinely need each other, fetch one of them
  in `start` instead of `init` to break the cycle.
- **Talk to other services through the bag**, not by requiring their module and calling it directly. The `require`
  only fetches the definition to use as the `GetService` key.
- **Wrap external libraries in a service** (`PlayerDataService` wraps the Data library) so one place changes if the
  library does, and so a test can replace it.
- **Keep rules out of services where you can.** `EconomyRules` holds the pure balance rules so they can be unit-tested;
  `EconomyService` only applies them to players.
- **Async readiness is explicit.** The lifecycle guarantees phase order, not that a player's data has loaded.
  Expose a Promise for that (`EconomyService:WaitForPlayer`).

## Legacy single-instance modules

A module that keeps state in module-level variables and exposes plain functions (like `ModalController`) still works:
the bag calls its `init`/`start` as usual (ignoring the arguments it doesn't use). It just can't be instantiated twice
or cleaned up per instance, so prefer the pattern above for anything new.

## Errors and shutdown

- `Bootstrapper.Start` returns a Promise. It rejects if any module fails to load or any hook errors, and the partly
  started bag is destroyed first.
- The server cancels or destroys the bag in `game:BindToClose`, so every service's `destroy` runs on shutdown.
- Cancelling the Promise while startup is still running destroys the bag too.

## What is tested where

| Layer | Tests |
| --- | --- |
| `ServiceBag` | registration, ordering, dependencies, cycles, failure, destroy order |
| `Bootstrapper` (via `BootstrapperCore`) | discovery order, multiple roots, load/init/start failure, cancellation |
| `EconomyRules` | amount validation, balance limits |
| `Migrations` | upgrade order, rollback on failure, refusing newer data |
| Not tested | `EconomyService`, `PlayerDataService` and the startup scripts (they need Roblox); `StateMachine` |

`BootstrapperCore` takes `Promise`, `ModuleLoader` and `ServiceBag` as parameters purely so it can be tested with fakes;
`Bootstrapper.luau` only wires in the real ones.
