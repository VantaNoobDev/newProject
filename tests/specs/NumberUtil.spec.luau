--!nonstrict

local NumberUtil = require("../../src/modules/NumberUtil")

return function(test, expect)
	--// IsFinite
	test("IsFinite accepts ordinary numbers", function()
		expect.truthy(NumberUtil.IsFinite(0))
		expect.truthy(NumberUtil.IsFinite(-5.5))
		expect.truthy(NumberUtil.IsFinite(1e300))
	end)

	test("IsFinite rejects infinities and NaN", function()
		expect.falsy(NumberUtil.IsFinite(math.huge))
		expect.falsy(NumberUtil.IsFinite(-math.huge))
		expect.falsy(NumberUtil.IsFinite(0 / 0))
	end)

	--// Approximately
	test("Approximately uses a small default epsilon", function()
		expect.truthy(NumberUtil.Approximately(1, 1 + 1e-6))
		expect.falsy(NumberUtil.Approximately(1, 1.001))
	end)

	test("Approximately accepts a custom epsilon", function()
		expect.truthy(NumberUtil.Approximately(1, 1.05, 0.1))
		expect.falsy(NumberUtil.Approximately(1, 1.2, 0.1))
	end)

	test("Approximately treats equal infinities as equal", function()
		expect.truthy(NumberUtil.Approximately(math.huge, math.huge))
		expect.truthy(NumberUtil.Approximately(-math.huge, -math.huge))
		expect.falsy(NumberUtil.Approximately(math.huge, -math.huge))
	end)

	test("Approximately is false when either side is NaN", function()
		expect.falsy(NumberUtil.Approximately(0 / 0, 1))
		expect.falsy(NumberUtil.Approximately(0 / 0, 0 / 0))
	end)

	--// Lerp
	test("Lerp interpolates and extrapolates", function()
		expect.equal(NumberUtil.Lerp(0, 10, 0), 0)
		expect.equal(NumberUtil.Lerp(0, 10, 0.5), 5)
		expect.equal(NumberUtil.Lerp(0, 10, 1), 10)
		expect.equal(NumberUtil.Lerp(0, 10, 2), 20)
		expect.equal(NumberUtil.Lerp(10, 0, 0.25), 7.5)
	end)

	--// MapRange
	test("MapRange maps between ranges", function()
		expect.equal(NumberUtil.MapRange(5, 0, 10, 0, 100), 50)
		expect.equal(NumberUtil.MapRange(0, 0, 10, 100, 200), 100)
		expect.equal(NumberUtil.MapRange(10, 0, 10, 100, 200), 200)
	end)

	test("MapRange supports reversed ranges", function()
		expect.equal(NumberUtil.MapRange(2.5, 0, 10, 100, 0), 75)
		expect.equal(NumberUtil.MapRange(7.5, 10, 0, 0, 100), 25)
	end)

	test("MapRange does not clamp (values outside the range extrapolate)", function()
		expect.equal(NumberUtil.MapRange(20, 0, 10, 0, 100), 200)
		expect.equal(NumberUtil.MapRange(-5, 0, 10, 0, 100), -50)
	end)

	test("MapRange rejects an empty input range", function()
		expect.throws(function()
			NumberUtil.MapRange(1, 5, 5, 0, 1)
		end, "InMin and InMax must be different")
	end)

	--// RoundTo
	test("RoundTo rounds to decimal places", function()
		expect.approx(NumberUtil.RoundTo(3.14159, 2), 3.14)
		expect.equal(NumberUtil.RoundTo(2.4, 0), 2)
		expect.equal(NumberUtil.RoundTo(1234, -2), 1200)
	end)

	test("RoundTo rounds halves away from zero", function()
		expect.equal(NumberUtil.RoundTo(2.5, 0), 3)
		expect.equal(NumberUtil.RoundTo(-2.5, 0), -3)
	end)

	test("RoundTo passes non-finite values through", function()
		expect.equal(NumberUtil.RoundTo(math.huge, 2), math.huge)
		expect.equal(NumberUtil.RoundTo(-math.huge, 2), -math.huge)

		local nan = NumberUtil.RoundTo(0 / 0, 2)
		expect.truthy(nan ~= nan, "NaN should stay NaN")
	end)

	--// FormatWithCommas
	test("FormatWithCommas groups thousands", function()
		expect.equal(NumberUtil.FormatWithCommas(0), "0")
		expect.equal(NumberUtil.FormatWithCommas(100), "100")
		expect.equal(NumberUtil.FormatWithCommas(999), "999")
		expect.equal(NumberUtil.FormatWithCommas(1000), "1,000")
		expect.equal(NumberUtil.FormatWithCommas(1234567), "1,234,567")
		expect.equal(NumberUtil.FormatWithCommas(1000000), "1,000,000")
	end)

	test("FormatWithCommas drops decimals and keeps the sign", function()
		expect.equal(NumberUtil.FormatWithCommas(1234567.89), "1,234,567")
		expect.equal(NumberUtil.FormatWithCommas(-1234567), "-1,234,567")
	end)

	test("FormatWithCommas never prints negative zero", function()
		expect.equal(NumberUtil.FormatWithCommas(-0.5), "0")
	end)

	test("FormatWithCommas handles numbers beyond 2^63 without overflowing", function()
		expect.equal(NumberUtil.FormatWithCommas(1e20), "100,000,000,000,000,000,000")
		expect.equal(NumberUtil.FormatWithCommas(-1e20), "-100,000,000,000,000,000,000")
	end)

	test("FormatWithCommas returns infinities as text", function()
		expect.equal(NumberUtil.FormatWithCommas(math.huge), tostring(math.huge))
		expect.equal(NumberUtil.FormatWithCommas(-math.huge), tostring(-math.huge))
	end)
end
