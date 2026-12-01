--!nonstrict

local ObjectPool = require("../../src/modules/ObjectPool")

-- Builds a pool of plain tables and records every factory/reset/destroy call.
local function makePool(maxSize)
	local log = { created = 0, resets = {}, destroyed = {} }

	local pool = ObjectPool.new(function()
		log.created += 1
		return { id = log.created }
	end, function(object)
		table.insert(log.resets, object)
	end, function(object)
		table.insert(log.destroyed, object)
	end, maxSize)

	return pool, log
end

return function(test, expect)
	test("Acquire creates an object when the pool is empty", function()
		local pool, log = makePool()
		local object = pool:Acquire()

		expect.equal(object.id, 1)
		expect.equal(log.created, 1)
		expect.equal(pool:AvailableCount(), 0)
	end)

	test("a released object is reused instead of creating a new one", function()
		local pool, log = makePool()
		local first = pool:Acquire()

		pool:Release(first)
		expect.equal(pool:AvailableCount(), 1)

		local second = pool:Acquire()
		expect.truthy(rawequal(first, second))
		expect.equal(log.created, 1)
		expect.equal(pool:AvailableCount(), 0)
	end)

	test("Reset runs on Release, not on Acquire", function()
		local pool, log = makePool()
		local object = pool:Acquire()
		expect.equal(#log.resets, 0)

		pool:Release(object)
		expect.equal(#log.resets, 1)
		expect.truthy(rawequal(log.resets[1], object))

		pool:Acquire()
		expect.equal(#log.resets, 1)
	end)

	test("releasing the same object twice errors", function()
		local pool = makePool()
		local object = pool:Acquire()
		pool:Release(object)

		expect.throws(function()
			pool:Release(object)
		end, "released twice")
	end)

	test("releasing an object the pool never created errors", function()
		local pool = makePool()

		expect.throws(function()
			pool:Release({})
		end, "does not belong")
	end)

	test("a failed Reset leaves the pool consistent and the object releasable", function()
		local shouldFail = true
		local pool = ObjectPool.new(function()
			return {}
		end, function()
			if shouldFail then
				error("reset failed")
			end
		end)

		local object = pool:Acquire()
		expect.throws(function()
			pool:Release(object)
		end, "reset failed")
		expect.equal(pool:AvailableCount(), 0)

		shouldFail = false
		pool:Release(object)
		expect.equal(pool:AvailableCount(), 1)
	end)

	test("MaxSize caps idle objects and destroys the extras", function()
		local pool, log = makePool(1)
		local a, b = pool:Acquire(), pool:Acquire()

		pool:Release(a)
		pool:Release(b)

		expect.equal(pool:AvailableCount(), 1)
		expect.equal(#log.destroyed, 1)
		expect.truthy(rawequal(log.destroyed[1], b))
	end)

	test("an object destroyed by overflow can't be released again", function()
		local pool = makePool(0)
		local object = pool:Acquire()
		pool:Release(object)

		expect.throws(function()
			pool:Release(object)
		end, "does not belong")
	end)

	test("MaxSize 0 destroys every released object", function()
		local pool, log = makePool(0)
		pool:Release(pool:Acquire())
		pool:Release(pool:Acquire())

		expect.equal(pool:AvailableCount(), 0)
		expect.equal(#log.destroyed, 2)
	end)

	test("Warm pre-creates idle objects without running Reset", function()
		local pool, log = makePool()
		pool:Warm(3)

		expect.equal(pool:AvailableCount(), 3)
		expect.equal(log.created, 3)
		expect.equal(#log.resets, 0)

		pool:Acquire()
		expect.equal(pool:AvailableCount(), 2)
		expect.equal(log.created, 3, "acquiring a warmed object must not create another")
	end)

	test("Warm respects MaxSize", function()
		local pool, log = makePool(2)
		pool:Warm(10)

		expect.equal(pool:AvailableCount(), 2)
		expect.equal(log.created, 2)
	end)

	test("Warm floors fractional counts and ignores negatives", function()
		local pool = makePool()

		pool:Warm(2.9)
		expect.equal(pool:AvailableCount(), 2)

		pool:Warm(-5)
		expect.equal(pool:AvailableCount(), 2)
	end)

	test("Destroy destroys idle objects but not checked-out ones", function()
		local pool, log = makePool()
		local checkedOut = pool:Acquire()
		pool:Release(pool:Acquire())

		pool:Destroy()

		expect.equal(#log.destroyed, 1)
		expect.falsy(rawequal(log.destroyed[1], checkedOut))
		expect.equal(pool:AvailableCount(), 0)
	end)

	test("a destroyed pool rejects Acquire, Release and Warm", function()
		local pool = makePool()
		local object = pool:Acquire()
		pool:Destroy()

		expect.throws(function()
			pool:Acquire()
		end, "destroyed")
		expect.throws(function()
			pool:Release(object)
		end, "destroyed")
		expect.throws(function()
			pool:Warm(1)
		end, "destroyed")
	end)

	test("Destroy twice does not destroy objects twice", function()
		local pool, log = makePool()
		pool:Release(pool:Acquire())

		pool:Destroy()
		pool:Destroy()

		expect.equal(#log.destroyed, 1)
	end)

	test("Reset and Destroy callbacks are optional", function()
		local pool = ObjectPool.new(function()
			return {}
		end, nil, nil, 1)

		local a, b = pool:Acquire(), pool:Acquire()
		pool:Release(a)
		pool:Release(b)
		pool:Destroy()

		expect.equal(pool:AvailableCount(), 0)
	end)

	test("the constructor rejects a negative MaxSize", function()
		expect.throws(function()
			ObjectPool.new(function()
				return {}
			end, nil, nil, -1)
		end, "MaxSize must be >= 0")
	end)

	test("a factory that returns nil gives a clear error", function()
		local pool = ObjectPool.new(function()
			return nil
		end)

		expect.throws(function()
			pool:Acquire()
		end, "returned nil")
	end)
end
