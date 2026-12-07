--!strict
--!native

-- Client half of the example. Exposes Ping() as a Promise so callers don't deal with packets.
-- Lives in ReplicatedStorage.Shared.Services. Other client code gets it with `bag:GetService(PingExampleClient)`.

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Promise = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Promise"))
const Network = require(ReplicatedStorage:WaitForChild("Network"):WaitForChild("PingExample"))

const TIMEOUT_SECONDS = 5

-- Everything this service owns. Declaring it lets the type checker catch typos like `self.Pendng`.
type Fields = {
	-- Pings still waiting for their Pong, keyed by packet Id.
	Pending: { [number]: (number) -> () },
	NextId: number,
	Destroyed: boolean,
}

const PingExampleClient = {}

type PingExampleClient = typeof(setmetatable({} :: Fields, { __index = PingExampleClient }))

function PingExampleClient.init(self: PingExampleClient)
	self.Pending = {}
	self.NextId = 0
	self.Destroyed = false
end

function PingExampleClient.start(self: PingExampleClient)
	Network.packets.Pong.listen(function(data)
		if self.Destroyed then
			return
		end

		const resolve = self.Pending[data.Id]

		if resolve then
			resolve(data.Count)
		end
	end)
end

-- Resolves with the server's ping count for this player, rejects if no Pong arrives in time.
function PingExampleClient.Ping(self: PingExampleClient): any
	self.NextId = (self.NextId + 1) % 65536 -- Id is a uint16 on the wire
	const id = self.NextId

	return Promise.new(function(resolve)
		self.Pending[id] = resolve
		Network.packets.Ping.send({ Id = id })
	end)
		:timeout(TIMEOUT_SECONDS)
		:finally(function()
			self.Pending[id] = nil
		end)
end

function PingExampleClient.destroy(self: PingExampleClient)
	self.Destroyed = true

	if self.Pending then
		table.clear(self.Pending)
	end
end

return table.freeze(PingExampleClient)
