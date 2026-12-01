"use strict";

/*
	One command that tells you whether the project is broken:  npm run validate

	Steps run in order. A step whose tool is not installed is SKIPPED with the reason, never
	silently passed; pass --require-all (CI does) to make skips count as failures.

	  tree             default.project.json matches what the generator would write from src/
	  generator-tests  node's built-in test runner on tools/tests (needs: node only)
	  luau-tests       luau tests/run.luau                           (needs: `luau`)
	  typecheck        tools/typecheck.js, strict-mode logic check   (needs: `luau-analyze`)
	  build            rojo build into a temp file                   (needs: `rojo` and Packages/)

	Options:
	  --require-all    treat skipped steps as failures
	  --only=a,b       run just these steps
	  --skip=a,b       leave these steps out entirely (they are not reported)
	  --list           print the step names and exit

	Linting is not a step: selene cannot parse the `const` keyword this codebase uses.
*/

const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const { render } = require("./genRojoTree");
const typecheck = require("./typecheck");

const ROOT = path.join(__dirname, "..");

function toolMissing(command, args = ["--help"]) {
	return spawnSync(command, args, { stdio: "ignore" }).error?.code === "ENOENT";
}

function execute(command, args) {
	const result = spawnSync(command, args, { cwd: ROOT, encoding: "utf8" });
	return { ok: result.status === 0, output: `${result.stdout ?? ""}${result.stderr ?? ""}`.trim(), error: result.error };
}

// The Luau test report lists every test; when something fails, show only the failures and the totals.
function onlyFailures(output) {
	const keep = output.split("\n").filter((line) => line.startsWith("  ✗") || line.startsWith("      ") || /tests passed|test\(s\) failed/.test(line));
	return keep.length > 0 ? keep.join("\n") : output;
}

const pass = (detail = "") => ({ status: "pass", detail });
const fail = (detail, output = "") => ({ status: "fail", detail, output });
const skip = (detail) => ({ status: "skip", detail });

const STEPS = [
	{
		name: "tree",
		run() {
			const file = path.join(ROOT, "default.project.json");

			if (!fs.existsSync(file)) {
				return fail("default.project.json is missing. Run `npm run gen:rojo`.");
			}

			let expected;

			try {
				expected = render(ROOT, { warn() {} });
			} catch (error) {
				return fail("the generator failed", error.message);
			}

			return fs.readFileSync(file, "utf8") === expected
				? pass("default.project.json is up to date")
				: fail("default.project.json is out of date. Run `npm run gen:rojo` and commit it.");
		},
	},

	{
		name: "generator-tests",
		run() {
			const result = execute(process.execPath, ["--test", "tools/tests/**/*.test.js"]);
			const passed = /^# pass (\d+)/m.exec(result.output)?.[1];

			return result.ok ? pass(`${passed ?? "?"} tests`) : fail("generator tests failed", result.output);
		},
	},

	{
		name: "luau-tests",
		run() {
			if (toolMissing("luau")) {
				return skip("`luau` not found on PATH (https://github.com/luau-lang/luau/releases)");
			}

			const result = execute("luau", ["tests/run.luau"]);
			const summary = /(\d+\/\d+) tests passed/.exec(result.output)?.[1];

			return result.ok ? pass(`${summary ?? "?"} tests`) : fail("Luau tests failed", onlyFailures(result.output));
		},
	},

	{
		name: "typecheck",
		run() {
			const analyzer = process.env.LUAU_ANALYZE || "luau-analyze";

			if (!typecheck.isAvailable(analyzer)) {
				return skip(`\`${analyzer}\` not found on PATH (ships in the same Luau release as \`luau\`)`);
			}

			let result;

			try {
				result = typecheck.run({ root: ROOT, analyzer });
			} catch (error) {
				return fail("the analyzer could not run", error.message);
			}

			if (result.problems.length === 0) {
				return pass(`${result.files} files`);
			}

			const lines = result.problems.map((p) => `${p.file}:${p.line}:${p.column} ${p.kind}: ${p.message}`);
			return fail(`${result.problems.length} problem(s)`, lines.join("\n"));
		},
	},

	{
		name: "build",
		run() {
			if (toolMissing("rojo", ["--version"])) {
				return skip("`rojo` not found on PATH (run `rokit install`)");
			}

			if (!fs.existsSync(path.join(ROOT, "Packages"))) {
				return skip("Packages/ is missing (run `wally install`)");
			}

			const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), "validate-build-"));

			try {
				const result = execute("rojo", ["build", "default.project.json", "-o", path.join(tempDir, "validate.rbxl")]);
				return result.ok ? pass("rojo build succeeded") : fail("rojo build failed", result.output);
			} finally {
				fs.rmSync(tempDir, { recursive: true, force: true });
			}
		},
	},
];

function parseList(argv, flag) {
	const arg = argv.find((a) => a.startsWith(`${flag}=`));
	return arg ? arg.slice(flag.length + 1).split(",").filter(Boolean) : null;
}

function main(argv) {
	const names = STEPS.map((step) => step.name);

	if (argv.includes("--list")) {
		console.log(names.join("\n"));
		return 0;
	}

	const only = parseList(argv, "--only");
	const skipped = parseList(argv, "--skip") ?? [];
	const requireAll = argv.includes("--require-all");

	for (const name of [...(only ?? []), ...skipped]) {
		if (!names.includes(name)) {
			console.error(`Unknown step "${name}". Steps: ${names.join(", ")}`);
			return 2;
		}
	}

	const selected = STEPS.filter((step) => (only ? only.includes(step.name) : true) && !skipped.includes(step.name));
	const width = Math.max(...selected.map((step) => step.name.length));
	const icons = { pass: "✅", fail: "❌", skip: "⏭️ " };
	const counts = { pass: 0, fail: 0, skip: 0 };
	const failures = [];

	console.log("validate\n");

	for (const step of selected) {
		const started = Date.now();
		const result = step.run();
		const effective = result.status === "skip" && requireAll ? "fail" : result.status;

		counts[effective] += 1;

		const note = result.status === "skip" && requireAll ? `${result.detail} (required by --require-all)` : result.detail;
		console.log(`  ${icons[effective]} ${step.name.padEnd(width)}  ${note} (${Date.now() - started}ms)`);

		if (effective === "fail") {
			failures.push({ name: step.name, output: result.output });
		}
	}

	for (const failure of failures) {
		if (failure.output) {
			console.log(`\n--- ${failure.name} ---`);
			console.log(failure.output.split("\n").slice(-60).join("\n"));
		}
	}

	console.log(`\n${counts.pass} passed, ${counts.fail} failed, ${counts.skip} skipped`);

	if (counts.skip > 0) {
		console.log("Skipped steps did not run, so this is not a full validation. Use --require-all to enforce them.");
	}

	return counts.fail > 0 ? 1 : 0;
}

process.exit(main(process.argv.slice(2)));
