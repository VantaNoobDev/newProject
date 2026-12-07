# PingExample: one feature, end to end

Shows the whole pattern in four small files: **packet -> server service -> client service -> UI controller**,
using the service lifecycle (`init` / `start` / `destroy`) and `bag:GetService()` for dependencies.
See `docs/ARCHITECTURE.md`.

Press **P** in-game: the client sends a `Ping`, the server rate-limits it and answers with a `Pong`
(how many pings you've sent), and a notification shows the result.

## Use it

From the project root:

```
cp -r examples/PingExample/src/* src/
npm run gen:rojo
```

The generator picks the files up with no config changes. To remove it, delete the same four files.

## Where each file goes

| File | Becomes | Run by |
| --- | --- | --- |
| `network/PingExample.luau` | `ReplicatedStorage.Network.PingExample` | required at startup on both sides (server first) |
| `services/PingExample/Server.luau` | `ServerScriptService.Services.PingExample.PingExampleServer` | `Bootstrapper` on the server: `init` then `start` |
| `services/PingExample/Client.luau` | `ReplicatedStorage.Shared.Services.PingExample.PingExampleClient` | `Bootstrapper` on the client (same bag as the controller, so it can be a dependency) |
| `ui/Controllers/PingController.luau` | `ReplicatedStorage.UI.Controllers.PingController` | `Bootstrapper` on the client: gets `PingExampleClient` from the bag in `init` |

## Patterns worth copying

- **Never trust the client.** The server service rate-limits every incoming packet (`RateLimiter`) before doing any work.
- **Wrap packets in a service.** Callers use `PingExampleClient:Ping()` and get a Promise, they never touch packets.
- **State on `self`, cleanup in `destroy()`.** No module-level variables, so every bag gets an independent copy.
- **Keep ids within the wire type.** The packet `Id` is a `uint16`, so the counter wraps at 65536.
