--!nonstrict

-- Entry point: `luau tests/run.luau` (or `npm run test:luau`). Exits non-zero if any test fails.
-- Add a new spec file under tests/specs/ and list it here.

local Framework = require("./framework")

local failed = Framework.run({
	{ name = "RateLimiter", spec = require("./specs/RateLimiter.spec") },
	{ name = "ObjectPool", spec = require("./specs/ObjectPool.spec") },
	{ name = "TableUtil", spec = require("./specs/TableUtil.spec") },
	{ name = "NumberUtil", spec = require("./specs/NumberUtil.spec") },
})

if failed > 0 then
	error(`{failed} test(s) failed`, 0)
end
