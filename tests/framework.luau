--!nonstrict

--[[
	Tiny test framework for the plain `luau` CLI (no Roblox APIs, no dependencies).

	A spec file returns `function(test, expect) ... end`. Inside it, `test(name, fn)` registers a test
	and `expect` holds the assertions. Run everything with `npm run test:luau`.
]]

local Framework = {}

local function describe(value)
	if type(value) == "string" then
		return string.format("%q", value)
	end

	return tostring(value)
end

local function deepEqual(a, b)
	if a == b then
		return true
	end

	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end

	for key, value in a do
		if not deepEqual(value, b[key]) then
			return false
		end
	end

	for key in b do
		if a[key] == nil then
			return false
		end
	end

	return true
end

local Expect = {}

function Expect.equal(actual, expected, message)
	if actual ~= expected then
		error(`{message or "values differ"}: expected {describe(expected)}, got {describe(actual)}`, 2)
	end
end

function Expect.notEqual(actual, unexpected, message)
	if actual == unexpected then
		error(`{message or "values should differ"}: both are {describe(actual)}`, 2)
	end
end

function Expect.truthy(value, message)
	if not value then
		error(`{message or "expected a truthy value"}, got {describe(value)}`, 2)
	end
end

function Expect.falsy(value, message)
	if value then
		error(`{message or "expected a falsy value"}, got {describe(value)}`, 2)
	end
end

function Expect.deepEqual(actual, expected, message)
	if not deepEqual(actual, expected) then
		error(message or "tables are not deeply equal", 2)
	end
end

function Expect.approx(actual, expected, epsilon, message)
	if math.abs(actual - expected) > (epsilon or 1e-9) then
		error(`{message or "numbers differ"}: expected about {expected}, got {actual}`, 2)
	end
end

-- Passes if fn errors. With a pattern, the error message must also contain that plain text.
function Expect.throws(fn, pattern)
	local ok, err = pcall(fn)

	if ok then
		error("expected the function to throw, but it returned normally", 2)
	end

	if pattern and not string.find(tostring(err), pattern, 1, true) then
		error(`expected an error containing {describe(pattern)}, got {describe(tostring(err))}`, 2)
	end
end

-- A controllable clock for time-dependent code (pass `clock.now` where a time function is accepted).
function Framework.fakeClock(start)
	local time = start or 1000

	return {
		now = function()
			return time
		end,
		advance = function(seconds)
			time += seconds
		end,
	}
end

-- Runs every spec, prints a report, and returns the number of failed tests.
function Framework.run(specs)
	local total, failed = 0, 0

	for _, entry in specs do
		local tests = {}

		entry.spec(function(name, fn)
			table.insert(tests, { name = name, fn = fn })
		end, Expect)

		print(entry.name)

		for _, case in tests do
			total += 1

			local ok, err = pcall(case.fn)

			if ok then
				print(`  ✓ {case.name}`)
			else
				failed += 1
				print(`  ✗ {case.name}`)
				print(`      {tostring(err)}`)
			end
		end
	end

	print(`\n{total - failed}/{total} tests passed`)

	return failed
end

return Framework
