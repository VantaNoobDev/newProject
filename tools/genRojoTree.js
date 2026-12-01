"use strict";

/*
	Generates default.project.json from the contents of src/.

	src/network/Foo.luau              -> ReplicatedStorage.Network.Foo
	src/modules/Foo.luau              -> ReplicatedStorage.Shared.Modules.Foo
	src/services/Foo/Client.luau      -> ReplicatedStorage.Shared.Services.Foo.FooClient
	src/services/Foo/Server.luau      -> ServerScriptService.Services.Foo.FooServer
	src/services/Foo/Utils.luau       -> ReplicatedStorage.Shared.Services.Foo.FooUtils
	any folder with init.luau         -> the folder itself becomes the ModuleScript (Rojo handles its children)

	A file is treated as server code only when it is named exactly "Server".
	(The old substring check sent files like "Observer.luau" to ServerScriptService.)

	Every function takes the project root as a parameter (default: the repo this file lives in),
	so the tests can run the generator against throwaway project folders.
*/

const fs = require("fs");
const path = require("path");

const DEFAULT_ROOT = path.join(__dirname, "..");

const SPECIAL_FILE_NAMES = ["server", "client", "utils", "types"];

// Folders under src/ that are mapped as-is by the skeleton instead of being walked.
const SKIPPED_DIRS = ["ui", "startup"];

function toPosix(p) {
	return p.split(path.sep).join("/");
}

function toPascalCase(str) {
	return str.charAt(0).toUpperCase() + str.slice(1);
}

// Creates the folder node if needed and returns it.
function ensureFolder(parent, name) {
	if (!parent[name]) {
		parent[name] = { $className: "Folder" };
	}

	return parent[name];
}

// Adds a leaf node and refuses to silently overwrite an existing one.
function addLeaf(parent, name, node, source) {
	if (parent[name] !== undefined) {
		throw new Error(`Duplicate Rojo node "${name}" while adding ${source}`);
	}

	parent[name] = node;
}

function readProjectName(root) {
	try {
		const name = JSON.parse(fs.readFileSync(path.join(root, "package.json"), "utf8")).name;

		if (typeof name === "string" && name.length > 0) {
			return name;
		}
	} catch {
		// Fall through to the folder name.
	}

	return path.basename(path.resolve(root));
}

// True if any folder between src/ and the file (excluding the file itself) contains init.luau.
// Rojo already maps those folders as a single ModuleScript, so their other files must not be added again.
function isInsideInitFolder(baseDir, filepath) {
	let dir = path.dirname(filepath);

	while (dir.length > baseDir.length) {
		const initFile = path.join(dir, "init.luau");

		if (fs.existsSync(initFile) && initFile !== filepath) {
			return true;
		}

		dir = path.dirname(dir);
	}

	return false;
}

function getVirtualPath(baseDir, filepath) {
	const relativePath = path.relative(baseDir, filepath);
	const parts = relativePath.split(path.sep);

	const filename = path.basename(filepath, ".luau");
	const filenameLower = filename.toLowerCase();

	const folderName = parts.length > 1 ? toPascalCase(parts[parts.length - 2]) : "";

	let name;

	if (filename === "init") {
		name = folderName;
	} else if (SPECIAL_FILE_NAMES.includes(filenameLower)) {
		name = folderName + toPascalCase(filename);
	} else {
		name = filename;
	}

	return {
		isInit: filename === "init",
		isNetwork: parts[0]?.toLowerCase() === "network",

		target: filenameLower === "server" ? "ServerScriptService" : "ReplicatedStorage",

		folder: parts.slice(0, -1).map(toPascalCase),

		name,

		file: filename === "init"
			? toPosix(path.join("src", ...parts.slice(0, -1)))
			: toPosix(path.join("src", ...parts)),
	};
}

// The fixed part of the tree: containers, entry scripts and the folders that are mapped as-is.
function buildSkeleton(projectName) {
	return {
		name: projectName,

		tree: {
			$className: "DataModel",

			ReplicatedStorage: {
				Shared: {
					$className: "Folder",

					Services: { $className: "Folder" },
					Controllers: { $className: "Folder" },
					Classes: { $className: "Folder" },
					Modules: { $className: "Folder" },
				},

				Network: { $className: "Folder" },

				// Models live here (put them in Studio or sync an .rbxm). Rojo must not delete
				// them, and the folders must exist so services can fail with a clear message.
				Assets: {
					$className: "Folder",
					$ignoreUnknownInstances: true,
					Objects: {
						$className: "Folder",
						$ignoreUnknownInstances: true,
					},
				},

				Packages: { $path: "Packages" },

				UI: { $path: "src/ui" },
			},

			ServerScriptService: {
				Server: { $path: "src/startup/Server.server.luau" },

				Services: { $className: "Folder" },
				Classes: { $className: "Folder" },
				Modules: { $className: "Folder" },
			},

			StarterPlayer: {
				StarterPlayerScripts: {
					Client: { $path: "src/startup/Client.client.luau" },
				},
			},
		},
	};
}

// Recursively walk all .luau files (sorted, so the output is identical on every OS).
function walk(baseDir, dir, callback) {
	if (SKIPPED_DIRS.some((skipped) => dir === path.join(baseDir, skipped))) {
		return;
	}

	const entries = fs
		.readdirSync(dir, { withFileTypes: true })
		.sort((a, b) => (a.name < b.name ? -1 : a.name > b.name ? 1 : 0));

	for (const entry of entries) {
		const full = path.join(dir, entry.name);

		if (entry.isDirectory()) {
			walk(baseDir, full, callback);
		} else if (entry.isFile() && entry.name.endsWith(".luau")) {
			callback(full);
		}
	}
}

// Builds the project object in memory. Reads the file system but never writes to it.
function buildTree(root = DEFAULT_ROOT, options = {}) {
	const warn = options.warn ?? console.warn;

	const baseDir = path.join(root, "src");
	const project = buildSkeleton(readProjectName(root));

	const sharedRoot = project.tree.ReplicatedStorage.Shared;
	const networkRoot = project.tree.ReplicatedStorage.Network;
	const serverRoot = project.tree.ServerScriptService;

	walk(baseDir, baseDir, (filepath) => {
		const source = toPosix(path.relative(root, filepath));

		// An empty ModuleScript errors on require ("did not return exactly one value"), so keep it out.
		if (fs.statSync(filepath).size === 0) {
			warn(`⚠️  Skipping empty file: ${source}`);
			return;
		}

		if (isInsideInitFolder(baseDir, filepath)) {
			return;
		}

		const { target, folder, name, file, isInit, isNetwork } = getVirtualPath(baseDir, filepath);

		if (isInit && folder.length === 0) {
			throw new Error(`${source}: init.luau needs a folder inside src/ (it would have no name)`);
		}

		// NETWORK: src/network/Foo.luau -> ReplicatedStorage.Network.Foo
		if (isNetwork) {
			const networkParts = path.relative(path.join(baseDir, "network"), filepath).split(path.sep);

			// network/Foo/init.luau makes Network.Foo itself the ModuleScript, like everywhere else.
			const folders = isInit ? networkParts.slice(0, -2) : networkParts.slice(0, -1);
			const leafName = isInit ? networkParts[networkParts.length - 2] : path.basename(filepath, ".luau");

			let current = networkRoot;

			for (const part of folders) {
				current = ensureFolder(current, toPascalCase(part));
			}

			addLeaf(current, isInit ? toPascalCase(leafName) : leafName, { $path: file }, source);
			return;
		}

		// SERVER / SHARED
		const container = target === "ServerScriptService" ? serverRoot : sharedRoot;

		if (isInit) {
			const parent = folder.slice(0, -1).reduce(ensureFolder, container);
			addLeaf(parent, name, { $path: file }, source);
			return;
		}

		let current = container;

		for (const part of folder) {
			current = ensureFolder(current, part);
		}

		addLeaf(current, name, { $path: file }, source);
	});

	return project;
}

// The exact text that generate() writes. validate uses it to check the committed file is up to date.
function render(root = DEFAULT_ROOT, options = {}) {
	return JSON.stringify(buildTree(root, options), null, 2) + "\n";
}

function generate(root = DEFAULT_ROOT, options = {}) {
	const text = render(root, options);

	fs.writeFileSync(path.join(root, "default.project.json"), text);

	return JSON.parse(text);
}

// Cheap fingerprint of everything the generator depends on: which .luau files exist and whether
// each is empty. Used by watchRojoTree.js to know when to regenerate.
function snapshot(root = DEFAULT_ROOT) {
	const baseDir = path.join(root, "src");
	const parts = [];

	walk(baseDir, baseDir, (filepath) => {
		parts.push(`${toPosix(path.relative(root, filepath))}:${fs.statSync(filepath).size === 0 ? 0 : 1}`);
	});

	return parts.join("|");
}

module.exports = { buildTree, render, generate, snapshot };

if (require.main === module) {
	generate();
	console.log("✅ default.project.json generated.");
}
