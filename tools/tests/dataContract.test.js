"use strict";

/*
	Source-level guards for src/data/Data.luau. That file needs Roblox (DataServiceTyped, RunService), so no
	Luau test can load it; these checks only make sure the one bug it once had can't come back unnoticed.
	The behaviour itself is covered by tests/specs/Migrations.spec.luau.
*/

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const source = fs.readFileSync(path.join(__dirname, "..", "..", "src", "data", "Data.luau"), "utf8");
const code = source
	.split("\n")
	.filter((line) => !line.trim().startsWith("--"))
	.join("\n");

test("Data.luau never overwrites a saved schemaVersion", () => {
	assert.doesNotMatch(
		code,
		/\.schemaVersion\s*=[^=]/,
		"assigning .schemaVersion on load erases the saved version, so old data can no longer be told from new",
	);
});

test("Data.luau migrates loaded data through Migrations.Migrate", () => {
	assert.match(code, /Migrations\.Migrate\(/);
});

test("the Template's schemaVersion comes from the migration steps, not a hard-coded number", () => {
	assert.match(code, /schemaVersion\s*=\s*Migrations\.CurrentVersion\(Steps\)/);
});
