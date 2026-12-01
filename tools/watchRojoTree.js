"use strict";

/*
	Regenerates default.project.json whenever a .luau file under src/ is added, removed,
	renamed, or becomes empty/non-empty. Polls instead of using fs.watch so it behaves the
	same on Windows, macOS and Linux.
*/

const { generate, snapshot } = require("./genRojoTree");

const POLL_MS = 500;

let last = "";

function tick() {
	let current;

	try {
		current = snapshot();
	} catch (error) {
		console.error("⚠️  Could not scan src/:", error.message);
		return;
	}

	if (current === last) {
		return;
	}

	last = current;

	try {
		generate();
		console.log("✅ default.project.json regenerated.");
	} catch (error) {
		// Keep watching: e.g. a duplicate node error should not kill the watcher.
		console.error("❌ Generation failed:", error.message);
	}
}

console.log("Watching src/ for structure changes (Ctrl+C to stop)...");
tick();
setInterval(tick, POLL_MS);
