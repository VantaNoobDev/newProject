"use strict";

/*
	Best-effort Luau check of src/ and examples/ using the standalone `luau-analyze`.

	What it catches: syntax errors, undefined variables, wrong argument counts, return-type
	mismatches and other strict-mode type errors in your own logic.

	What it cannot do: the standalone analyzer knows nothing about Roblox. It cannot resolve
	`require(Instance paths)` or the Roblox API types. To make the files checkable anyway, each file is
	copied to a temp folder with a one-line prelude that stubs the Roblox globals and types as `any`,
	and the diagnostics that only exist because of those stubs are filtered out (see IGNORED below).

	So a clean run means "no syntax or logic-level type errors", NOT "type-correct against the real
	Roblox API". For that, use Studio's script analysis or luau-lsp with a Rojo sourcemap.
*/

const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const DEFAULT_ROOT = path.join(__dirname, "..");
const SCAN_DIRS = ["src", "examples"];

// One line, so line numbers in diagnostics stay identical to the real file.
const PRELUDE = [
	...["game", "task", "Instance", "Enum", "Color3", "UDim", "UDim2", "Vector2", "TweenInfo", "script", "workspace", "warn"].map(
		(name) => `local ${name}:any=nil::any`,
	),
	...[
		"Tween", "Player", "Frame", "CanvasGroup", "ScreenGui", "TextLabel", "GuiButton", "ModuleScript", "Folder", "Model",
		"RBXScriptConnection", "RBXScriptSignal", "Color3", "UDim", "UDim2", "TweenInfo", "Instance", "Enum", "Vector2",
	].map((name) => `type ${name}=any`),
].join(";");

// Diagnostics that exist only because the analyzer runs standalone with stubbed Roblox types.
const IGNORED = [
	/Unknown require: unsupported path/, // require(Instance path) cannot be resolved without Roblox
	/\*error-type\*/, // follow-on errors from a require that could not be resolved
	/Unknown type '(?:Enum\.\w+|\w+\.\w+)'/, // Enum.X and types exported by unresolved requires
	/Unknown type 'Instance'/, // typeof(x) == "Instance" refines to Roblox's Instance class, which only exists inside Roblox
];

const HOT_COMMENT = /^\s*--!(strict|nonstrict|nocheck|native)\b/;
const DIAGNOSTIC = /^.*?\((\d+),(\d+)\): (\w+): (.*)$/;

function findLuauFiles(dir, found = []) {
	if (!fs.existsSync(dir)) {
		return found;
	}

	for (const entry of fs.readdirSync(dir, { withFileTypes: true }).sort((a, b) => (a.name < b.name ? -1 : 1))) {
		const full = path.join(dir, entry.name);

		if (entry.isDirectory()) {
			findLuauFiles(full, found);
		} else if (entry.isFile() && entry.name.endsWith(".luau")) {
			found.push(full);
		}
	}

	return found;
}

function isAvailable(command) {
	return spawnSync(command, ["--help"], { stdio: "ignore" }).error?.code !== "ENOENT";
}

// Returns { files, problems: [{ file, line, column, kind, message }] }. Throws if the analyzer itself fails.
function run({ root = DEFAULT_ROOT, analyzer = "luau-analyze" } = {}) {
	const files = SCAN_DIRS.flatMap((dir) => findLuauFiles(path.join(root, dir)));
	const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), "luau-typecheck-"));
	const problems = [];

	try {
		for (const file of files) {
			const lines = fs.readFileSync(file, "utf8").split("\n");

			// Hot comments are blanked (not removed) and strict mode is forced, so every file is held to the same bar.
			const body = lines.map((line) => (HOT_COMMENT.test(line) ? "" : line));
			body[0] = `${PRELUDE};${body[0]}`;

			const tempFile = path.join(tempDir, "check.luau");
			fs.writeFileSync(tempFile, body.join("\n"));

			const result = spawnSync(analyzer, ["--mode=strict", tempFile], { encoding: "utf8" });

			if (result.error) {
				throw result.error;
			}

			const output = `${result.stdout}${result.stderr}`.split("\n").filter((line) => line.trim() !== "");
			const parsed = output.map((line) => ({ line, match: DIAGNOSTIC.exec(line) }));

			if (result.status !== 0 && parsed.every((entry) => !entry.match)) {
				throw new Error(`luau-analyze failed on ${path.relative(root, file)}:\n${output.join("\n")}`);
			}

			for (const { match } of parsed) {
				if (!match) {
					continue;
				}

				const [, lineNumber, column, kind, message] = match;

				// Line 1 also holds the stub prelude, whose own lints (unused locals) are not the file's problem.
				if (lineNumber === "1" && kind !== "SyntaxError") {
					continue;
				}

				if (IGNORED.some((pattern) => pattern.test(message))) {
					continue;
				}

				problems.push({
					file: path.relative(root, file).split(path.sep).join("/"),
					line: Number(lineNumber),
					// Line 1 carries the stub prelude, so shift its columns back to where they are in the real file.
					column: Number(column) - (lineNumber === "1" ? PRELUDE.length + 1 : 0),
					kind,
					message,
				});
			}
		}
	} finally {
		fs.rmSync(tempDir, { recursive: true, force: true });
	}

	return { files: files.length, problems };
}

module.exports = { run, isAvailable, IGNORED };

if (require.main === module) {
	const analyzer = process.env.LUAU_ANALYZE || "luau-analyze";

	if (!isAvailable(analyzer)) {
		console.error(`❌ \`${analyzer}\` not found on PATH. Install Luau from https://github.com/luau-lang/luau/releases`);
		process.exit(2);
	}

	const { files, problems } = run({ analyzer });

	for (const problem of problems) {
		console.error(`${problem.file}:${problem.line}:${problem.column} ${problem.kind}: ${problem.message}`);
	}

	if (problems.length > 0) {
		console.error(`\n❌ ${problems.length} problem(s) in ${files} file(s).`);
		process.exit(1);
	}

	console.log(`✅ ${files} file(s) checked, no problems.`);
}
