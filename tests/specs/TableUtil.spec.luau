--!nonstrict

local TableUtil = require("../../src/modules/TableUtil")

return function(test, expect)
	--// DeepCopy
	test("DeepCopy returns primitives unchanged", function()
		expect.equal(TableUtil.DeepCopy(5), 5)
		expect.equal(TableUtil.DeepCopy("hi"), "hi")
		expect.equal(TableUtil.DeepCopy(nil), nil)
	end)

	test("DeepCopy produces an independent nested copy", function()
		local original = { a = { b = { c = 1 } }, list = { 1, 2, 3 } }
		local copy = TableUtil.DeepCopy(original)

		expect.deepEqual(copy, original)
		expect.notEqual(copy, original)
		expect.notEqual(copy.a, original.a)

		copy.a.b.c = 99
		copy.list[1] = 99
		expect.equal(original.a.b.c, 1)
		expect.equal(original.list[1], 1)
	end)

	test("DeepCopy keeps shared references shared inside the copy", function()
		local shared = { value = 1 }
		local copy = TableUtil.DeepCopy({ x = shared, y = shared })

		expect.truthy(rawequal(copy.x, copy.y))
		expect.falsy(rawequal(copy.x, shared))
	end)

	test("DeepCopy handles cyclic references", function()
		local original = { name = "loop" }
		original.self = original

		local copy = TableUtil.DeepCopy(original)
		expect.truthy(rawequal(copy.self, copy))
		expect.falsy(rawequal(copy, original))
	end)

	test("DeepCopy keeps the metatable so methods still work", function()
		local Class = {}
		Class.__index = Class
		function Class.Double(self)
			return self.value * 2
		end

		local copy = TableUtil.DeepCopy(setmetatable({ value = 21 }, Class))
		expect.truthy(rawequal(getmetatable(copy), Class))
		expect.equal(copy:Double(), 42)
	end)

	test("DeepCopy does not copy table keys (identity is kept)", function()
		local key = {}
		local copy = TableUtil.DeepCopy({ [key] = "value" })
		expect.equal(copy[key], "value")
	end)

	test("DeepCopy of a frozen table is mutable", function()
		local copy = TableUtil.DeepCopy(table.freeze({ nested = table.freeze({ n = 1 }) }))

		expect.falsy(table.isfrozen(copy))
		expect.falsy(table.isfrozen(copy.nested))
		copy.nested.n = 2
		expect.equal(copy.nested.n, 2)
	end)

	test("DeepCopy handles empty tables", function()
		local copy = TableUtil.DeepCopy({})
		expect.equal(next(copy), nil)
	end)

	--// ShallowCopy
	test("ShallowCopy copies the top level only", function()
		local nested = { n = 1 }
		local original = { a = 1, nested = nested }
		local copy = TableUtil.ShallowCopy(original)

		expect.notEqual(copy, original)
		expect.equal(copy.a, 1)
		expect.truthy(rawequal(copy.nested, nested))

		copy.a = 2
		expect.equal(original.a, 1)
	end)

	test("ShallowCopy of a frozen table is mutable", function()
		local copy = TableUtil.ShallowCopy(table.freeze({ a = 1 }))
		copy.a = 2
		expect.equal(copy.a, 2)
	end)

	--// DeepFreeze
	test("DeepFreeze freezes every nested table and returns the same table", function()
		local value = { a = { b = { c = 1 } } }
		local result = TableUtil.DeepFreeze(value)

		expect.truthy(rawequal(result, value))
		expect.truthy(table.isfrozen(value))
		expect.truthy(table.isfrozen(value.a))
		expect.truthy(table.isfrozen(value.a.b))

		expect.throws(function()
			value.a.b.c = 2
		end)
	end)

	test("DeepFreeze reaches unfrozen tables inside an already frozen parent", function()
		local child = { n = 1 }
		local parent = table.freeze({ child = child })

		TableUtil.DeepFreeze(parent)
		expect.truthy(table.isfrozen(child))
	end)

	test("DeepFreeze handles cyclic references", function()
		local value = {}
		value.self = value

		TableUtil.DeepFreeze(value)
		expect.truthy(table.isfrozen(value))
	end)

	test("DeepFreeze passes non-tables through", function()
		expect.equal(TableUtil.DeepFreeze(5), 5)
		expect.equal(TableUtil.DeepFreeze("x"), "x")
	end)

	--// Count
	test("Count counts dictionary entries", function()
		expect.equal(TableUtil.Count({}), 0)
		expect.equal(TableUtil.Count({ a = 1, b = 2, c = 3 }), 3)
		expect.equal(TableUtil.Count({ "x", "y" }), 2)
	end)
end
