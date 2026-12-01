--!strict
--!native

-- Shared packet definitions. Both server and client require this module (Server.server.luau and
-- Client.client.luau load everything under ReplicatedStorage.Network at startup, server first),
-- which is what ByteNetMax needs to register the packets on each side.

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const ByteNetMax = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("ByteNetMax"))

return ByteNetMax.defineNamespace("PingExample", function()
	return {
		packets = {
			-- Client -> server.
			Ping = ByteNetMax.definePacket({
				value = ByteNetMax.struct({
					Id = ByteNetMax.uint16,
				}),
			}),

			-- Server -> client.
			Pong = ByteNetMax.definePacket({
				value = ByteNetMax.struct({
					Id = ByteNetMax.uint16,
					Count = ByteNetMax.uint32,
				}),
			}),
		},

		queries = {},
	}
end)
