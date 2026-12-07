# newProject

Roblox game template: Rojo + Wally + Rokit, with a generated project tree, a module/service bootstrapper, and a small UI kit.

## Setup

```
rokit install        # installs rojo, wally, wally-package-types
wally install        # creates Packages/ (the project tree expects it)
npm run gen:rojo     # writes default.project.json from the contents of src/
npm run serve        # regenerates the tree and starts rojo serve
```

Or build a place file: `npm run build`. Before committing, run `npm run validate`.

While developing, run `npm run watch:rojo` (the VS Code build task does this) so
`default.project.json` follows files you add, remove or rename.

## How `src/` maps into the game

`default.project.json` is **generated**, never edit it by hand. See `tools/genRojoTree.js` for the rules.

| Source | Becomes |
| --- | --- |
| `src/network/Foo.luau` | `ReplicatedStorage.Network.Foo` |
| `src/modules/Foo.luau` | `ReplicatedStorage.Shared.Modules.Foo` |
| `src/config/Foo.luau` | `ReplicatedStorage.Shared.Config.Foo` |
| `src/data/Data.luau` | `ReplicatedStorage.Shared.Data.Data` |
| `src/services/Foo/Server.luau` | `ServerScriptService.Services.Foo.FooServer` |
| `src/services/Foo/Client.luau` | `ReplicatedStorage.Shared.Services.Foo.FooClient` |
| `src/ui/**` | `ReplicatedStorage.UI` (mapped as-is) |
| `src/startup/*` | the Server / Client entry scripts |

Every ModuleScript under `Services`, `Controllers` (shared) and `UI/Controllers` that exports `init` or `start` is a
**service**. `Bootstrapper` puts them in one `ServiceBag` per side and runs `init`, then `start`, and `destroy` on
shutdown, resolving dependencies between services for you (`bag:GetService(Other)`). New to this?
Read **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)** before adding a service.

## Example feature

`examples/PingExample/` is a complete worked feature (packet -> server service -> client service -> UI controller).
It is outside `src/` on purpose so it never ships by accident. Its README explains how to copy it in.

## Testing and validation

```
npm run validate                 # everything below, with a pass / fail / skipped report
npm run validate -- --require-all   # same, but a missing tool is a failure (this is what CI uses)
```

| Script | What it does | Needs |
| --- | --- | --- |
| `npm run test:gen` | tests for the Rojo tree generator | Node 22+ |
| `npm run test:luau` | tests for `ServiceBag`, `Bootstrapper`, `EconomyRules`, `Migrations`, `RateLimiter`, `ObjectPool`, `TableUtil`, `NumberUtil` | `luau` |
| `npm run typecheck` | strict-mode check of `src/` and `examples/` (see the caveat below) | `luau-analyze` |
| `npm test` | `test:gen` and `test:luau` | both of the above |
| `npm run validate` | tree freshness, both test suites, typecheck, and a Rojo build | whatever is installed |

`validate` never hides a missing tool: a step it can't run is reported as skipped with the reason, and only
`--require-all` turns that into a failure. Useful options: `--only=a,b`, `--skip=a,b`, `--list`.

**Installing `luau` and `luau-analyze`** (they ship in the same download): grab the zip for your OS from
https://github.com/luau-lang/luau/releases, unzip it, and put both binaries on your `PATH`
(on macOS you can also `brew install luau`). CI pins Luau `0.748`.

**What `typecheck` does and doesn't prove.** The standalone analyzer knows nothing about Roblox, so each file is
checked with the Roblox globals stubbed as `any`, and the diagnostics that exist only because of that are filtered
(`IGNORED` in `tools/typecheck.js`). A clean run means "no syntax or logic-level type errors", **not**
"type-correct against the real Roblox API". Use Studio's script analysis or `luau-lsp` with a Rojo sourcemap for that.

**Writing Luau tests.** Add `tests/specs/Thing.spec.luau` returning `function(test, expect) ... end`, then list it in
`tests/run.luau`. The framework is dependency-free and runs on the plain `luau` CLI, so it can only test modules that
don't touch Roblox APIs (anything that needs a clock takes one as a parameter, see `RateLimiter.new`).

**CI** (`.github/workflows/ci.yml`) runs two jobs: `checks` (everything except the build) and `build`
(installs the tools from `rokit.toml`, runs `wally install`, then builds with Rojo).

### Tooling notes

- The codebase uses Luau's `const` keyword. Current upstream Luau accepts it, but **selene (0.33.0) cannot parse it**,
  so `selene.toml` is not usable on this code and there is deliberately no lint step. If you need selene, switch back to `local`.
- All modules are `--!strict`. The two dynamic `require(variable)` calls (`ModuleLoader.load`, `RequireUtil.Require`)
  are written as `(require :: any)(...)`, because strict mode rejects `require` on a path it can't resolve statically.

## Starting a new game from this template

1. Rename `name` in `package.json` (it becomes the Rojo project name) and the Wally package in `wally.toml`.
2. Edit `src/config/GameConfig.luau` (store index, starting coins, mock data in Studio).
3. Edit the `Template` in `src/data/Data.luau` and add currencies to `src/config/EconomyConfig.luau`.
   **Changing the saved data shape later?** Never edit `schemaVersion` by hand. Update `PlayerData` and `Template`, then
   append one migration function to `Steps` in `Data.luau` (`Steps[1]` upgrades v1 to v2, and so on). Old saves are upgraded
   on load; if a step fails, or the save came from a newer game version, the player is kicked and their data is not modified.
4. Delete what you don't need, add services under `src/services/`.
