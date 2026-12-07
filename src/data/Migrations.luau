--!strict
--!native

--[[
	Migrations
	----------
	Upgrades saved player data from the schema version it was saved with to the current one.

	A migration is one function per schema change. `Steps[n]` upgrades data from version n to n + 1, so
	the current version is always `#Steps + 1`. Steps mutate the table they are given and may error.

	Guarantees:
	  * Steps run in order, starting from the saved version (data already at the current version is untouched).
	  * Steps run on a copy. If any step errors, the live data is left exactly as it was, so a half-migrated
	    profile can never be saved.
	  * Data from a NEWER schema than this game understands is refused (never downgraded), e.g. after a rollback.
	  * An invalid schemaVersion is refused rather than guessed at.

	This module has no Roblox dependencies on purpose, so it can be tested with the plain `luau` CLI.
]]

export type Step = (Data: { [any]: any }) -> ()

const Migrations = {}

-- Plain recursive copy. Saved data is JSON-like (no cycles, no Instances), and this module must stay Roblox-free.
local function copyValue(Value: any): any
	if type(Value) ~= "table" then
		return Value
	end

	const Result = {}

	for Key, Child in Value do
		Result[Key] = copyValue(Child)
	end

	return Result
end

function Migrations.CurrentVersion(Steps: { Step }): number
	return #Steps + 1
end

-- Returns (true) on success, or (false, reason) if the data must not be used. On failure `Data` is unchanged.
function Migrations.Migrate(Data: { [any]: any }, Steps: { Step }): (boolean, string?)
	const Current = Migrations.CurrentVersion(Steps)
	const Version = Data.schemaVersion

	-- `Version % 1 ~= 0` also rejects NaN and infinity.
	if type(Version) ~= "number" or Version % 1 ~= 0 or Version < 1 then
		return false, `invalid schemaVersion {tostring(Version)}`
	end

	if Version > Current then
		return false, `saved data is schema v{Version}, but this game only understands up to v{Current}`
	end

	if Version == Current then
		return true, nil
	end

	const Working = copyValue(Data)

	for From = Version, Current - 1 do
		const Ok, Err = pcall(Steps[From], Working)

		if not Ok then
			return false, `migration v{From} -> v{From + 1} failed: {tostring(Err)}`
		end

		Working.schemaVersion = From + 1
	end

	-- Every step succeeded: apply the result to the live table in place (the table itself must stay the same).
	for Key in Data do
		if Working[Key] == nil then
			Data[Key] = nil
		end
	end

	for Key, Value in Working do
		Data[Key] = Value
	end

	return true, nil
end

return table.freeze(Migrations)
