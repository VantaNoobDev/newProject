--!strict
--!native

-- Server half of the example: answers each Ping with a Pong carrying how many pings that player
-- has sent. Found and run by Bootstrapper (ServerScriptService.Services):
--   init()     creates this service's own state
--   start()    begins listening for packets
--   destroy()  makes the service inert (ByteNetMax's listen() gives us nothing to disconnect, so the
--              listener checks `Destroyed` instead)

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Modules = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules")

const RateLimiter = require(Modules:WaitForChild("RateLimiter"))
const Network = require(ReplicatedStorage:WaitForChild("Network"):WaitForChild("PingExample"))

-- Everything this service owns. Declaring it lets the type checker catch typos like `self.Cuonts`.
type Fields = {
	Limiter: any,
	Counts: { [Player]: number },
	Destroyed: boolean,
}

const PingExampleServer = {}

type PingExampleServer = typeof(setmetatable({} :: Fields, { __index = PingExampleServer }))

function PingExampleServer.init(self: PingExampleServer)
	-- State lives on `self`, never at module level, so every ServiceBag gets its own copy.
	-- Burst of 5 pings, then 1 per second, per player.
	self.Limiter = RateLimiter.new(5, 1)
	self.Counts = setmetatable({}, { __mode = "k" }) :: any
	self.Destroyed = false
end

function PingExampleServer.start(self: PingExampleServer)
	Network.packets.Ping.listen(function(data, player)
		if self.Destroyed then
			return
		end

		-- Never trust the client: every incoming packet is rate limited before it does any work.
		if not self.Limiter:Allow(player) then
			return
		end

		const count = (self.Counts[player] or 0) + 1
		self.Counts[player] = count

		Network.packets.Pong.sendTo({ Id = data.Id, Count = count }, player)
	end)
end

function PingExampleServer.destroy(self: PingExampleServer)
	self.Destroyed = true
end

return table.freeze(PingExampleServer)
