--!strict
--!native

-- Server half of the example: answers each Ping with a Pong carrying how many pings that player
-- has sent. Loaded and init()'d automatically by Bootstrapper (ServerScriptService.Services).

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Modules = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules")

const RateLimiter = require(Modules:WaitForChild("RateLimiter"))
const Network = require(ReplicatedStorage:WaitForChild("Network"):WaitForChild("PingExample"))

-- Burst of 5 pings, then 1 per second, per player.
const Limiter = RateLimiter.new(5, 1)

const Counts: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any

const PingExampleServer = {}

function PingExampleServer.init()
	Network.packets.Ping.listen(function(data, player)
		-- Never trust the client: every incoming packet is rate limited before it does any work.
		if not Limiter:Allow(player) then
			return
		end

		const count = (Counts[player] or 0) + 1
		Counts[player] = count

		Network.packets.Pong.sendTo({ Id = data.Id, Count = count }, player)
	end)
end

return table.freeze(PingExampleServer)
