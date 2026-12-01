--!strict
--!native

-- Client half of the example. Exposes Ping() as a Promise so callers don't deal with packets.
-- Lives in ReplicatedStorage.Shared.Services, so Bootstrapper init()s it before any controller.

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Promise = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Promise"))
const Network = require(ReplicatedStorage:WaitForChild("Network"):WaitForChild("PingExample"))

const TIMEOUT_SECONDS = 5

-- Pings still waiting for their Pong, keyed by packet Id.
const Pending: { [number]: (number) -> () } = {}

local nextId = 0

const PingExampleClient = {}

function PingExampleClient.init()
	Network.packets.Pong.listen(function(data)
		const resolve = Pending[data.Id]

		if resolve then
			resolve(data.Count)
		end
	end)
end

-- Resolves with the server's ping count for this player, rejects if no Pong arrives in time.
function PingExampleClient.Ping(): any
	nextId = (nextId + 1) % 65536 -- Id is a uint16 on the wire
	const id = nextId

	return Promise.new(function(resolve)
		Pending[id] = resolve
		Network.packets.Ping.send({ Id = id })
	end)
		:timeout(TIMEOUT_SECONDS)
		:finally(function()
			Pending[id] = nil
		end)
end

return table.freeze(PingExampleClient)
