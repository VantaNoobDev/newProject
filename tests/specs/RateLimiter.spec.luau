--!nonstrict

local Framework = require("../framework")
local RateLimiter = require("../../src/modules/RateLimiter")

local function countBuckets(limiter)
	local count = 0
	for _ in limiter._buckets do
		count += 1
	end
	return count
end

return function(test, expect)
	test("allows up to capacity, then denies", function()
		local limiter = RateLimiter.new(3, 1, Framework.fakeClock().now)

		expect.truthy(limiter:Allow("a"))
		expect.truthy(limiter:Allow("a"))
		expect.truthy(limiter:Allow("a"))
		expect.falsy(limiter:Allow("a"))
	end)

	test("keys have independent buckets", function()
		local limiter = RateLimiter.new(1, 1, Framework.fakeClock().now)

		expect.truthy(limiter:Allow("a"))
		expect.falsy(limiter:Allow("a"))
		expect.truthy(limiter:Allow("b"))
	end)

	test("works with table keys", function()
		local limiter = RateLimiter.new(1, 1, Framework.fakeClock().now)
		local player = {}

		expect.truthy(limiter:Allow(player))
		expect.falsy(limiter:Allow(player))
		expect.truthy(limiter:Allow({}))
	end)

	test("refills over time", function()
		local clock = Framework.fakeClock()
		local limiter = RateLimiter.new(2, 1, clock.now)

		limiter:Allow("a")
		limiter:Allow("a")
		expect.falsy(limiter:Allow("a"))

		clock.advance(1)
		expect.truthy(limiter:Allow("a"), "one token should have refilled after 1s")
		expect.falsy(limiter:Allow("a"))
	end)

	test("keeps partial refill progress", function()
		local clock = Framework.fakeClock()
		local limiter = RateLimiter.new(1, 1, clock.now)

		limiter:Allow("a")

		clock.advance(0.5)
		expect.falsy(limiter:Allow("a"))

		clock.advance(0.5)
		expect.truthy(limiter:Allow("a"))
	end)

	test("never refills past capacity", function()
		local clock = Framework.fakeClock()
		local limiter = RateLimiter.new(2, 1, clock.now)

		limiter:Allow("a")
		limiter:Allow("a")

		clock.advance(100)
		expect.truthy(limiter:Allow("a"))
		expect.truthy(limiter:Allow("a"))
		expect.falsy(limiter:Allow("a"))
	end)

	test("Cost spends that many tokens", function()
		local limiter = RateLimiter.new(5, 1, Framework.fakeClock().now)

		expect.truthy(limiter:Allow("a", 3))
		expect.falsy(limiter:Allow("a", 3))
		expect.truthy(limiter:Allow("a", 2))
	end)

	test("a denied request spends nothing", function()
		local limiter = RateLimiter.new(2, 1, Framework.fakeClock().now)

		expect.falsy(limiter:Allow("a", 3))
		expect.truthy(limiter:Allow("a"))
		expect.truthy(limiter:Allow("a"))
	end)

	test("a Cost above capacity is never allowed, even after a long idle", function()
		local clock = Framework.fakeClock()
		local limiter = RateLimiter.new(2, 1, clock.now)

		expect.falsy(limiter:Allow("a", 3))
		clock.advance(1000)
		expect.falsy(limiter:Allow("a", 3))
	end)

	test("Remove gives that key a fresh full bucket", function()
		local limiter = RateLimiter.new(1, 1, Framework.fakeClock().now)

		limiter:Allow("a")
		expect.falsy(limiter:Allow("a"))

		limiter:Remove("a")
		expect.truthy(limiter:Allow("a"))
	end)

	test("Remove on an unknown key is harmless", function()
		local limiter = RateLimiter.new(1, 1, Framework.fakeClock().now)
		limiter:Remove("never-seen")
		expect.truthy(limiter:Allow("never-seen"))
	end)

	test("Clear resets every key", function()
		local limiter = RateLimiter.new(1, 1, Framework.fakeClock().now)

		limiter:Allow("a")
		limiter:Allow("b")
		limiter:Clear()

		expect.equal(countBuckets(limiter), 0)
		expect.truthy(limiter:Allow("a"))
		expect.truthy(limiter:Allow("b"))
	end)

	test("Prune drops only buckets that have fully refilled", function()
		local clock = Framework.fakeClock()
		local limiter = RateLimiter.new(2, 1, clock.now)

		limiter:Allow("drained")
		limiter:Allow("drained")
		limiter:Allow("partial")

		clock.advance(1)
		limiter:Prune()
		expect.equal(countBuckets(limiter), 1, "only the still-draining bucket should remain")

		clock.advance(1)
		limiter:Prune()
		expect.equal(countBuckets(limiter), 0)
	end)

	test("Prune is lossless: behaviour is the same as if it never ran", function()
		local clock = Framework.fakeClock()
		local limiter = RateLimiter.new(2, 1, clock.now)

		limiter:Allow("a")
		clock.advance(5)
		limiter:Prune()

		expect.truthy(limiter:Allow("a"))
		expect.truthy(limiter:Allow("a"))
		expect.falsy(limiter:Allow("a"))
	end)

	test("Allow prunes automatically every 30 seconds", function()
		local clock = Framework.fakeClock()
		local limiter = RateLimiter.new(1, 1, clock.now)

		limiter:Allow("stale")
		expect.equal(countBuckets(limiter), 1)

		clock.advance(31)
		limiter:Allow("fresh")
		expect.equal(countBuckets(limiter), 1, "the stale, fully refilled bucket should be gone")
	end)

	test("the constructor rejects non-positive values", function()
		expect.throws(function()
			RateLimiter.new(0, 1)
		end, "Capacity must be positive")

		expect.throws(function()
			RateLimiter.new(1, 0)
		end, "RefillPerSecond must be positive")
	end)

	test("defaults to os.clock when no clock is given", function()
		local limiter = RateLimiter.new(1, 1)
		expect.truthy(limiter:Allow("a"))
		expect.falsy(limiter:Allow("a"))
	end)
end
