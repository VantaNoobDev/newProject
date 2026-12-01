"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const { buildTree, render, generate, snapshot } = require("../genRojoTree");

const REPO_ROOT = path.join(__dirname, "..", "..");
const quiet = { warn() {} };
const created = [];

// Creates a throwaway project folder. `files` maps relative paths to contents (default: a valid module).
function makeProject(files = {}, { name = "demo", packageJson = true } = {}) {
	const root = fs.mkdtempSync(path.join(os.tmpdir(), "gen-rojo-test-"));
	created.push(root);

	fs.mkdirSync(path.join(root, "src"), { recursive: true });

	if (packageJson) {
		fs.writeFileSync(path.join(root, "package.json"), JSON.stringify({ name }));
	}

	for (const [relative, content] of Object.entries(files)) {
		const full = path.join(root, relative);
		fs.mkdirSync(path.dirname(full), { recursive: true });
		fs.writeFileSync(full, content ?? "return 1\n");
	}

	return root;
}

function treeOf(files, options) {
	return buildTree(makeProject(files, options), quiet).tree;
}

test.after(() => {
	for (const dir of created) {
		fs.rmSync(dir, { recursive: true, force: true });
	}
});

// ---------------------------------------------------------------- project

test("the project name comes from package.json", () => {
	assert.equal(buildTree(makeProject({}, { name: "my-game" }), quiet).name, "my-game");
});

test("without a package.json the project name falls back to the folder name", () => {
	const root = makeProject({}, { packageJson: false });
	assert.equal(buildTree(root, quiet).name, path.basename(root));
});

test("an empty src/ still produces the full skeleton", () => {
	const tree = treeOf({});

	assert.equal(tree.$className, "DataModel");
	assert.deepEqual(Object.keys(tree.ReplicatedStorage.Shared).filter((k) => !k.startsWith("$")).sort(), [
		"Classes",
		"Controllers",
		"Modules",
		"Services",
	]);
	assert.deepEqual(tree.ReplicatedStorage.Network, { $className: "Folder" });
	assert.deepEqual(tree.ReplicatedStorage.UI, { $path: "src/ui" });
	assert.deepEqual(tree.ReplicatedStorage.Packages, { $path: "Packages" });
	assert.deepEqual(tree.ServerScriptService.Server, { $path: "src/startup/Server.server.luau" });
	assert.deepEqual(tree.StarterPlayer.StarterPlayerScripts.Client, { $path: "src/startup/Client.client.luau" });
});

// ---------------------------------------------------------------- mapping

test("a module maps into Shared.Modules", () => {
	const tree = treeOf({ "src/modules/Foo.luau": null });
	assert.deepEqual(tree.ReplicatedStorage.Shared.Modules.Foo, { $path: "src/modules/Foo.luau" });
});

test("config and data folders are created on demand", () => {
	const tree = treeOf({ "src/config/GameConfig.luau": null, "src/data/Data.luau": null });

	assert.deepEqual(tree.ReplicatedStorage.Shared.Config.GameConfig, { $path: "src/config/GameConfig.luau" });
	assert.deepEqual(tree.ReplicatedStorage.Shared.Data.Data, { $path: "src/data/Data.luau" });
});

test("nested folders become PascalCase folders", () => {
	const tree = treeOf({ "src/modules/combat/melee/Sword.luau": null });
	assert.deepEqual(tree.ReplicatedStorage.Shared.Modules.Combat.Melee.Sword, {
		$path: "src/modules/combat/melee/Sword.luau",
	});
});

test("a file directly in src/ goes to Shared", () => {
	const tree = treeOf({ "src/Loose.luau": null });
	assert.deepEqual(tree.ReplicatedStorage.Shared.Loose, { $path: "src/Loose.luau" });
});

test("service files are named after their folder", () => {
	const tree = treeOf({
		"src/services/Economy/Server.luau": null,
		"src/services/Economy/Client.luau": null,
		"src/services/Economy/Utils.luau": null,
		"src/services/Economy/Types.luau": null,
	});

	assert.deepEqual(tree.ServerScriptService.Services.Economy.EconomyServer, {
		$path: "src/services/Economy/Server.luau",
	});

	const shared = tree.ReplicatedStorage.Shared.Services.Economy;
	assert.deepEqual(shared.EconomyClient, { $path: "src/services/Economy/Client.luau" });
	assert.deepEqual(shared.EconomyUtils, { $path: "src/services/Economy/Utils.luau" });
	assert.deepEqual(shared.EconomyTypes, { $path: "src/services/Economy/Types.luau" });
});

test("a file is server code only when it is named exactly Server", () => {
	const tree = treeOf({
		"src/services/Spy/Observer.luau": null,
		"src/services/Spy/Servers.luau": null,
	});

	assert.equal(tree.ServerScriptService.Services.Spy, undefined, "nothing should reach ServerScriptService");
	assert.ok(tree.ReplicatedStorage.Shared.Services.Spy.Observer);
	assert.ok(tree.ReplicatedStorage.Shared.Services.Spy.Servers);
});

test("special file names are matched case-insensitively", () => {
	const tree = treeOf({ "src/services/Economy/server.luau": null });
	assert.deepEqual(tree.ServerScriptService.Services.Economy.EconomyServer, {
		$path: "src/services/Economy/server.luau",
	});
});

// ---------------------------------------------------------------- network

test("network files map into ReplicatedStorage.Network", () => {
	const tree = treeOf({ "src/network/Packets.luau": null, "src/network/combat/Hit.luau": null });

	assert.deepEqual(tree.ReplicatedStorage.Network.Packets, { $path: "src/network/Packets.luau" });
	assert.deepEqual(tree.ReplicatedStorage.Network.Combat.Hit, { $path: "src/network/combat/Hit.luau" });
});

test("a network init.luau makes the folder itself the module", () => {
	const tree = treeOf({
		"src/network/Combat/init.luau": null,
		"src/network/Combat/Helper.luau": null,
	});

	assert.deepEqual(tree.ReplicatedStorage.Network.Combat, { $path: "src/network/Combat" });
});

// ---------------------------------------------------------------- init.luau

test("a folder with init.luau becomes one module and its other files are not added again", () => {
	const tree = treeOf({
		"src/modules/Foo/init.luau": null,
		"src/modules/Foo/Bar.luau": null,
		"src/modules/Foo/deep/Baz.luau": null,
	});

	assert.deepEqual(tree.ReplicatedStorage.Shared.Modules.Foo, { $path: "src/modules/Foo" });
});

test("init.luau works for a top-level src folder", () => {
	const tree = treeOf({ "src/foo/init.luau": null });
	assert.deepEqual(tree.ReplicatedStorage.Shared.Foo, { $path: "src/foo" });
});

test("init.luau directly in src/ is rejected with a clear error", () => {
	const root = makeProject({ "src/init.luau": null });
	assert.throws(() => buildTree(root, quiet), /init\.luau needs a folder/);
});

// ---------------------------------------------------------------- failures and skips

test("two files that map to the same node throw a duplicate error", () => {
	const root = makeProject({ "src/modules/Foo.luau": null, "src/modules/Foo/init.luau": null });
	assert.throws(() => buildTree(root, quiet), /Duplicate Rojo node "Foo"/);
});

test("a root-level Server.luau collides with the startup script instead of overwriting it", () => {
	const root = makeProject({ "src/Server.luau": null });
	assert.throws(() => buildTree(root, quiet), /Duplicate Rojo node "Server"/);
});

test("empty files are skipped with a warning, non-empty ones are kept", () => {
	const warnings = [];
	const root = makeProject({ "src/modules/Empty.luau": "", "src/modules/Full.luau": null });
	const tree = buildTree(root, { warn: (message) => warnings.push(message) }).tree;

	assert.equal(tree.ReplicatedStorage.Shared.Modules.Empty, undefined);
	assert.ok(tree.ReplicatedStorage.Shared.Modules.Full);
	assert.equal(warnings.length, 1);
	assert.match(warnings[0], /src\/modules\/Empty\.luau/);
});

test("ui/ and startup/ are not walked (the skeleton maps them directly)", () => {
	const tree = treeOf({
		"src/ui/Thing.luau": null,
		"src/ui/Nested/Other.luau": null,
		"src/startup/Extra.luau": null,
	});

	assert.deepEqual(tree.ReplicatedStorage.UI, { $path: "src/ui" });
	assert.equal(tree.ReplicatedStorage.Shared.Thing, undefined);
	assert.equal(tree.ReplicatedStorage.Shared.Extra, undefined);
});

test("files that are not .luau are ignored", () => {
	const tree = treeOf({ "src/modules/README.md": "# hi", "src/modules/Old.lua": "return 1", "src/modules/Real.luau": null });
	const modules = tree.ReplicatedStorage.Shared.Modules;

	assert.deepEqual(Object.keys(modules).filter((k) => !k.startsWith("$")), ["Real"]);
});

// ---------------------------------------------------------------- output

test("the output does not depend on the order files were created in", () => {
	const names = ["A", "B", "C", "D"];
	const forward = Object.fromEntries(names.map((n) => [`src/modules/${n}.luau`, null]));
	const backward = Object.fromEntries([...names].reverse().map((n) => [`src/modules/${n}.luau`, null]));

	assert.equal(render(makeProject(forward), quiet), render(makeProject(backward), quiet));
});

test("rendering twice gives identical output", () => {
	const root = makeProject({ "src/modules/Foo.luau": null, "src/services/X/Server.luau": null });
	assert.equal(render(root, quiet), render(root, quiet));
});

test("generate writes default.project.json with exactly what render returns", () => {
	const root = makeProject({ "src/modules/Foo.luau": null });
	const returned = generate(root, quiet);
	const onDisk = fs.readFileSync(path.join(root, "default.project.json"), "utf8");

	assert.equal(onDisk, render(root, quiet));
	assert.ok(onDisk.endsWith("\n"));
	assert.deepEqual(returned, JSON.parse(onDisk));
});

test("buildTree and render never write to disk", () => {
	const root = makeProject({ "src/modules/Foo.luau": null });
	render(root, quiet);
	assert.equal(fs.existsSync(path.join(root, "default.project.json")), false);
});

// ---------------------------------------------------------------- snapshot (used by the watcher)

test("snapshot is stable when nothing changes", () => {
	const root = makeProject({ "src/modules/Foo.luau": null });
	assert.equal(snapshot(root), snapshot(root));
});

test("snapshot changes when a file is added, renamed, removed or emptied", () => {
	const root = makeProject({ "src/modules/Foo.luau": null });
	const file = path.join(root, "src/modules/Foo.luau");
	const initial = snapshot(root);

	fs.writeFileSync(path.join(root, "src/modules/Bar.luau"), "return 1\n");
	const added = snapshot(root);
	assert.notEqual(added, initial);

	fs.renameSync(path.join(root, "src/modules/Bar.luau"), path.join(root, "src/modules/Baz.luau"));
	const renamed = snapshot(root);
	assert.notEqual(renamed, added);

	fs.writeFileSync(file, "");
	const emptied = snapshot(root);
	assert.notEqual(emptied, renamed);

	fs.rmSync(path.join(root, "src/modules/Baz.luau"));
	assert.notEqual(snapshot(root), emptied);
});

test("snapshot ignores edits to a file's contents", () => {
	const root = makeProject({ "src/modules/Foo.luau": null });
	const before = snapshot(root);

	fs.writeFileSync(path.join(root, "src/modules/Foo.luau"), "return 2 -- edited\n");
	assert.equal(snapshot(root), before);
});

// ---------------------------------------------------------------- this repo

test("the committed default.project.json is up to date with src/", () => {
	const committed = fs.readFileSync(path.join(REPO_ROOT, "default.project.json"), "utf8");
	assert.equal(committed, render(REPO_ROOT, quiet), "run `npm run gen:rojo` and commit the result");
});
